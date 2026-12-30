#!/usr/bin/env python3
"""Live Signal Board: public Telegram signals + live price = asli win rate.

Sirf Python standard library. Koi trade nahi lagata, sirf padhta aur naapta hai.
    python server.py                      -> http://localhost:8000 (sirf isi PC par)
    SITE_PASSWORD=xyz python server.py --public   -> network/mobile se bhi, password ke saath
"""
import argparse, base64, hmac, json, os, re, sqlite3, threading, time, unicodedata, urllib.request
from datetime import datetime
from html.parser import HTMLParser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HERE = Path(__file__).resolve().parent
POLL_CHANNEL = 10        # sec, har channel kitni der me check ho
POLL_PRICE = 2           # sec
LATE_AFTER = 180         # post itna purana ho to count nahi (uske beech ka price hamne nahi dekha)
PENDING_EXPIRY = 24 * 3600
MAX_HOLD = 5 * 24 * 3600
REPOST_WINDOW = 4 * 3600
STALE_QUOTE = 120        # sec, isse purane price par koi faisla nahi
GAP_LIMIT = 300          # price itni der na mile to trade ka result pakka nahi
GOOD_WR, GOOD_PF, GOOD_BASE_TRADES, GOOD_LIVE_TRADES = 60, 1.1, 100, 20
LIVE = ("pending", "open")

# ---------------------------------------------------------------- Telegram page
class PostParser(HTMLParser):
    """t.me/s/<channel> page se posts: {id, ts, text}."""
    VOID = {"br", "img", "meta", "link", "input", "hr", "source", "wbr"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.posts, self.cur, self.depth, self.text_depth = [], None, 0, None

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        cls = (a.get("class") or "").split()
        if tag not in self.VOID:
            self.depth += 1
        if a.get("data-post"):
            self.cur = {"id": a["data-post"], "ts": None, "text": "", "done": False}
            self.posts.append(self.cur)
        if not self.cur:
            return
        if tag == "br" and self.text_depth is not None:
            self.cur["text"] += "\n"
        elif "js-message_text" in cls and self.text_depth is None and not self.cur["done"]:
            self.text_depth = self.depth
        elif tag == "time" and a.get("datetime") and self.text_depth is None:
            self.cur["ts"] = datetime.fromisoformat(a["datetime"]).timestamp()

    def handle_endtag(self, tag):
        if tag in self.VOID:
            return
        if self.text_depth is not None and self.depth == self.text_depth:
            self.text_depth, self.cur["done"] = None, True
        self.depth -= 1

    def handle_data(self, data):
        if self.text_depth is not None:
            self.cur["text"] += data


def parse_posts(html):
    p = PostParser()
    p.feed(html)
    return [{k: x[k] for k in ("id", "ts", "text")} for x in p.posts if x["ts"]]


# ---------------------------------------------------------------- Signal text
CCY = "EUR|GBP|USD|JPY|CHF|CAD|AUD|NZD"
NUM = r"\d+(?:\.\d+)?"
SEP = r"[\s:@=._\-–—>|()\[\]]*"
TP_RE = re.compile(rf"\b(?:TAKE\s*PROFITS?|TARGETS?|TP)(?:\s*[1-9]\d?(?!\d|\.\d))?{SEP}({NUM}(?:\s*[-–/,|]\s*{NUM})*)(?!\s*PIPS)")
SL_RE = re.compile(rf"\b(?:STOP\s*LOSS|STOPLOSS|SL|(?<!BUY )(?<!SELL )STOP(?=\s*:)){SEP}({NUM})(?!\s*PIPS)")
DONE_RE = re.compile(rf"(?:TP\s*\d?|SL|TARGET\s*\d?|SIGNAL)[^\n]{{0,20}}\b(?:HIT|SMASHED|DONE|REACHED|SUCCESS\w*|CLOSED)\b|TP\s*\d?[\s:@]*{NUM}[^\n]{{0,12}}✅")


def find_symbol(t):
    if re.search(r"XAU|\bGOLD\b", t): return "XAU/USD"
    if re.search(r"XAG|\bSILVER\b", t): return "XAG/USD"
    if re.search(r"\bBTC|\bBITCOIN\b", t): return "BTC/USD"
    m = re.search(rf"\b({CCY})\s*/?\s*({CCY})\b", t)
    return f"{m[1]}/{m[2]}" if m and m[1] != m[2] else None


def parse_signal(text):
    """Post se signal nikalta hai. SL ya TP saaf na ho to None (andaza nahi lagata)."""
    t = unicodedata.normalize("NFKC", text).upper()
    t = re.sub(r"(?<=\d),(?=\d{3}(?:\D|$))", "", t)
    if DONE_RE.search(t):
        return None
    symbol, side = find_symbol(t), re.search(r"\b(BUY|SELL|LONG|SHORT)\b", t)
    sl = SL_RE.search(t)
    tps = list(TP_RE.finditer(t))
    if not (symbol and side and sl and tps):
        return None
    buy = side[1] in ("BUY", "LONG")
    sl_v = float(sl[1])
    if sl_v <= 0:
        return None
    head = t[: min(sl.start(), tps[0].start())]
    near = lambda v, pct: abs(v - sl_v) / sl_v <= pct
    entry = []
    for m in re.finditer(rf"(?<![\d.])({NUM})(?:\s*[-–/]\s*({NUM}))?(?![\d.]*\s*PIPS)", head):
        a = float(m[1])
        if not near(a, .05):
            continue
        entry = [a]
        if m[2]:
            b = m[2]
            if len(b) < len(m[1]) and "." not in m[1] + b:   # 3647-52 -> 3652
                b = m[1][: len(m[1]) - len(b)] + b
            if near(float(b), .05):
                entry.append(float(b))
        break
    sign = 1 if buy else -1
    ref = (min(entry) if buy else max(entry)) if entry else sl_v
    if entry and (ref - sl_v) * sign <= 0:
        return None
    far = max(entry, key=lambda v: v * sign) if entry else sl_v
    levels = {float(n) for m in tps for n in re.findall(NUM, m[1])}
    levels = sorted((v for v in levels if near(v, .2) and (v - far) * sign > 0), key=lambda v: v * sign)
    if not levels:
        return None
    kind = "limit"
    if re.search(r"\b(BUY|SELL)\s*STOP\b(?!\s*LOSS)", t): kind = "stop"
    elif not entry or re.search(r"\b(NOW|MARKET|INSTANT)\b", t): kind = "market"
    return {"symbol": symbol, "side": "BUY" if buy else "SELL", "entry": sorted(entry), "sl": sl_v, "tps": levels, "kind": kind}


# ---------------------------------------------------------------- Trade engine
def step(s, bid, ask, now):
    """Ek price tick lagao. BUY ask par khulta hai aur bid par band hota hai (spread shamil)."""
    sign = 1 if s["side"] == "BUY" else -1
    inp, out = (ask, bid) if sign == 1 else (bid, ask)
    tp, sl = s["tps"][0], s["sl"]
    if s["status"] in LIVE and now - s["last_tick"] > GAP_LIMIT:
        return finish(s, "unsure", now, None)
    s["last_tick"] = now
    if s["status"] == "pending":
        if (out - tp) * sign >= 0:
            return finish(s, "missed", now, None)
        if (inp - sl) * sign <= 0:
            return finish(s, "invalid", now, None)
        if now - s["seen"] > PENDING_EXPIRY:
            return finish(s, "expired", now, None)
        if s["entry"]:
            worst = max(s["entry"], key=lambda v: v * sign)
            slack = abs(worst - sl) * .25 if s["kind"] == "market" else 0
            ok = (inp - worst) * sign >= 0 if s["kind"] == "stop" else (inp - worst) * sign <= slack
        else:
            ok = True
        if ok:
            s.update(status="open", fill=inp, fill_ts=now)
    if s["status"] == "open":
        risk = abs(s["fill"] - sl)
        s["now"], s["r"] = out, round((out - s["fill"]) * sign / risk, 2)
        if (out - sl) * sign <= 0:
            finish(s, "loss", now, out)
        elif (out - tp) * sign >= 0:
            finish(s, "win", now, tp)
        elif now - s["fill_ts"] > MAX_HOLD:
            finish(s, "win" if s["r"] > 0 else "loss", now, out)


def finish(s, status, now, price):
    s.update(status=status, close_ts=now, close=price)
    if price is None:
        s["r"] = None
    else:
        sign = 1 if s["side"] == "BUY" else -1
        s["r"] = round((price - s["fill"]) * sign / abs(s["fill"] - s["sl"]), 2)


def channel_stats(ch, signals):
    done = [s for s in signals if s["channel"] == ch["username"] and s["status"] in ("win", "loss")]
    wins = sum(s["status"] == "win" for s in done)
    gain = sum(s["r"] for s in done if s["r"] > 0)
    lost = -sum(s["r"] for s in done if s["r"] < 0)
    n, base = len(done), ch.get("baseline")
    live = {"closed": n, "wins": wins, "win_rate": round(100 * wins / n, 1) if n else None,
            "pf": round(gain / lost, 2) if lost else None, "total_r": round(gain - lost, 2)}
    if n >= GOOD_LIVE_TRADES:
        good = live["win_rate"] >= GOOD_WR and gain >= GOOD_PF * lost
    else:
        good = bool(base and base["win_rate"] >= GOOD_WR and base["pf"] >= GOOD_PF and base["trades"] >= GOOD_BASE_TRADES)
    good = good and not ch.get("warning")
    return {**live, "good": good, "basis": "live" if n >= GOOD_LIVE_TRADES else "baseline"}


# ---------------------------------------------------------------- Board
def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=15) as r:
        return r.read().decode("utf-8", "replace")


def get_quote(sym):
    """(bid, ask, quote ka time)"""
    if sym == "BTC/USD":     # Swissquote BTC nahi deta; Yahoo sirf last price deta hai, spread nahi
        m = json.loads(fetch("https://query1.finance.yahoo.com/v8/finance/chart/BTC-USD?interval=1m&range=1d"))["chart"]["result"][0]["meta"]
        return m["regularMarketPrice"], m["regularMarketPrice"], m["regularMarketTime"]
    q = max(json.loads(fetch(f"https://forex-data-feed.swissquote.com/public-quotes/bboquotes/instrument/{sym}")), key=lambda d: d["ts"])
    p = min(q["spreadProfilePrices"], key=lambda x: x["ask"] - x["bid"])
    return p["bid"], p["ask"], q["ts"] / 1000


class Board:
    def __init__(self, channels, db_path):
        self.channels, self.lock = channels, threading.RLock()
        self.db = sqlite3.connect(db_path, check_same_thread=False)
        self.db.execute("CREATE TABLE IF NOT EXISTS signals (id TEXT PRIMARY KEY, data TEXT)")
        self.signals = {i: json.loads(d) for i, d in self.db.execute("SELECT id, data FROM signals")}
        self.quotes, self.health, self.missing = {}, {}, {}

    def save(self, s):
        with self.db:
            self.db.execute("REPLACE INTO signals VALUES (?,?)", (s["id"], json.dumps(s)))

    def ingest(self, username, posts, now):
        with self.lock:
            for p in sorted(posts, key=lambda p: p["ts"]):
                if p["id"] in self.signals:
                    s = self.signals[p["id"]]
                    if p["text"] != s["text"] and not s["edited"]:
                        s["edited"] = True          # original signal hi naapa jata hai
                        self.save(s)
                    continue
                sig = parse_signal(p["text"])
                if not sig or self.is_repost(username, sig, p["ts"]):
                    continue
                late = now - p["ts"] > LATE_AFTER
                s = {"id": p["id"], "channel": username, "ts": p["ts"], "seen": now, "text": p["text"][:1500], **sig,
                     "status": "late" if late else "pending", "last_tick": now, "edited": False, "deleted": False,
                     "fill": None, "fill_ts": None, "close": None, "close_ts": None, "now": None, "r": None}
                self.signals[s["id"]] = s
                self.save(s)
            self.check_deleted(username, posts)

    def is_repost(self, username, sig, ts):
        keys = ("symbol", "side", "entry", "sl")
        return any(s["channel"] == username and abs(ts - s["ts"]) < REPOST_WINDOW and all(s[k] == sig[k] for k in keys)
                   for s in self.signals.values())

    def check_deleted(self, username, posts):
        ids = {int(p["id"].split("/")[1]) for p in posts}
        if not ids:
            return
        for s in self.signals.values():
            if s["channel"] != username or s["deleted"]:
                continue
            n = int(s["id"].split("/")[1])
            if min(ids) < n < max(ids) and n not in ids:
                self.missing[s["id"]] = self.missing.get(s["id"], 0) + 1
                if self.missing[s["id"]] >= 3:
                    s["deleted"] = True
                    self.save(s)
            else:
                self.missing.pop(s["id"], None)

    def tick(self, symbol, bid, ask, quote_ts, now):
        with self.lock:
            fresh = now - quote_ts <= STALE_QUOTE
            self.quotes[symbol] = {"bid": bid, "ask": ask, "ts": quote_ts, "fresh": fresh}
            for s in self.signals.values():
                if s["symbol"] == symbol and s["status"] in LIVE:
                    if not fresh:           # market band: feed chalu hai, isliye ye gap nahi
                        s["last_tick"] = now
                        continue
                    before = s["status"]
                    step(s, bid, ask, now)
                    if s["status"] != before or now - s.get("saved", 0) > 30:
                        s["saved"] = now
                        self.save(s)

    def state(self):
        with self.lock:
            sigs = sorted(self.signals.values(), key=lambda s: -s["ts"])
            shown = [s for s in sigs if s["status"] in LIVE] + [s for s in sigs if s["status"] not in LIVE][:150]
            drop = ("text", "last_tick", "saved")
            return {"time": time.time(), "quotes": self.quotes,
                    "channels": [{**c, "stats": channel_stats(c, sigs), "health": self.health.get(c["username"])} for c in self.channels],
                    "signals": [{**{k: v for k, v in s.items() if k not in drop}, "text": s["text"][:600]} for s in shown]}

    # -- background loops
    def watch_channel(self, username):
        while True:
            try:
                posts = [p for p in parse_posts(fetch(f"https://t.me/s/{username}"))
                         if p["id"].lower().startswith(username.lower() + "/")]
                if not posts:
                    raise ValueError("public preview band hai")
                self.ingest(username, posts, time.time())
                self.health[username] = {"ok": True, "at": time.time(), "last_post": max(p["ts"] for p in posts)}
            except Exception as e:
                old = self.health.get(username) or {}
                self.health[username] = {**old, "ok": False, "error": str(e)[:120]}
            time.sleep(POLL_CHANNEL)

    def watch_prices(self):
        while True:
            with self.lock:
                symbols = {"XAU/USD"} | {s["symbol"] for s in self.signals.values() if s["status"] in LIVE}
            for sym in symbols:
                try:
                    self.tick(sym, *get_quote(sym), time.time())
                except Exception as e:
                    with self.lock:
                        self.quotes[sym] = {**self.quotes.get(sym, {}), "fresh": False, "error": str(e)[:120]}
            time.sleep(POLL_PRICE)

    def start(self):
        for c in self.channels:
            threading.Thread(target=self.watch_channel, args=(c["username"],), daemon=True).start()
        threading.Thread(target=self.watch_prices, daemon=True).start()


# ---------------------------------------------------------------- Web
def make_handler(board, password):
    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if password:
                try:
                    given = base64.b64decode(self.headers.get("Authorization", "")[6:]).decode().split(":", 1)[1]
                except Exception:
                    given = ""
                if not hmac.compare_digest(given.encode(), password.encode()):
                    return self.send(401, "text/plain; charset=utf-8", b"Password chahiye", {"WWW-Authenticate": 'Basic realm="Signal Board"'})
            path = self.path.split("?")[0]
            if path == "/":
                self.send(200, "text/html; charset=utf-8", (HERE / "index.html").read_bytes())
            elif path == "/api/state":
                self.send(200, "application/json", json.dumps(board.state()).encode())
            else:
                self.send(404, "text/plain", b"Not found")

        def send(self, code, ctype, body, extra=None):
            self.send_response(code)
            for k, v in {"Content-Type": ctype, "Content-Length": str(len(body)), "Cache-Control": "no-store", **(extra or {})}.items():
                self.send_header(k, v)
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *a):
            pass
    return Handler


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=8000)
    ap.add_argument("--public", action="store_true", help="doosre devices se bhi khule (SITE_PASSWORD zaroori)")
    ap.add_argument("--db", default=str(HERE / "signals.db"))
    a = ap.parse_args()
    password = os.environ.get("SITE_PASSWORD", "")
    if a.public and len(password) < 8:
        raise SystemExit("--public ke liye SITE_PASSWORD set karein (kam se kam 8 akshar).")
    board = Board(json.loads((HERE / "channels.json").read_text(encoding="utf-8"))["channels"], a.db)
    board.start()
    print(f"Live Signal Board chalu: http://localhost:{a.port}  (band karne ke liye Ctrl+C)", flush=True)
    ThreadingHTTPServer(("0.0.0.0" if a.public else "127.0.0.1", a.port), make_handler(board, password)).serve_forever()


if __name__ == "__main__":
    main()
