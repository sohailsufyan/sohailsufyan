import unittest
from server import Board, channel_stats, parse_posts, parse_signal

T0 = 1_800_000_000


def page(*posts):
    return "".join(f'''<div class="tgme_widget_message_wrap"><div class="tgme_widget_message" data-post="{i}">
      <a class="tgme_widget_message_reply"><div class="tgme_widget_message_metatext js-message_reply_text">XAUUSD SELL 1 SL 2 TP 3</div></a>
      <div class="tgme_widget_message_text js-message_text" dir="auto">{t}</div>
      <time datetime="2027-01-15T08:00:00+00:00" class="time">08:00</time></div></div>''' for i, t in posts)


class Parse(unittest.TestCase):
    def check(self, text, symbol, side, entry, sl, tps, kind=None):
        s = parse_signal(text)
        self.assertIsNotNone(s, text)
        self.assertEqual((s["symbol"], s["side"], s["entry"], s["sl"], s["tps"]), (symbol, side, entry, sl, tps))
        if kind: self.assertEqual(s["kind"], kind)

    def test_real_formats(self):   # public channels ke asli format
        X = "XAU/USD"
        self.check("GOLD BUY NOW 3616 - 3611\nSL: 3601\nTP: 3620 - 3625 - 3630 - 3645", X, "BUY", [3611, 3616], 3601, [3620, 3625, 3630, 3645], "market")
        self.check("📈 GOLD (XAUUSD) BUY SIGNAL\nENTRY ZONE: 3629 – 3624\nSTOP LOSS: 3613\nTAKE PROFIT:\nTP1: 3634\nTP2: 3639", X, "BUY", [3624, 3629], 3613, [3634, 3639], "limit")
        self.check("SIGNAL 1\nXAUUSD: SELL AT THE PULLBACK\nEntry: 3580-3585\nSL: 3595\nTP1: 3570\nTP2: 3565", X, "SELL", [3580, 3585], 3595, [3570, 3565])
        self.check("Buy xauusd 4022 - 4020 area\nTarget 4033\nSL 4009.25", X, "BUY", [4020, 4022], 4009.25, [4033])
        self.check("XAU/USD BUY NOW @ 3891.8\n🔵 TP1 3898.3\n🔵 TP2 3901.3\n🔴 SL 3884.3", X, "BUY", [3891.8], 3884.3, [3898.3, 3901.3])
        self.check("XAUUSD BUY 3710\nTP¹ 3714\nTP² 3717\nSL. 3695\nUSE LOW LOTE SIZE", X, "BUY", [3710], 3695, [3714, 3717])
        self.check("✅ XAUUSD Gold sell 3605/3606\n📊 TP 1 3599\n📊 TP 2 3593\n🚨 SL 3611", X, "SELL", [3605, 3606], 3611, [3599, 3593])
        self.check("BTCUSD SELL 50000\nTP¹ 49700\nTP² 47600\nSL_50700", "BTC/USD", "SELL", [50000], 50700, [49700, 47600])
        self.check("XAUUSD BUY 3596\nTP 3602\nTP 3606\nSL.3585", X, "BUY", [3596], 3585, [3602, 3606])
        self.check("EURUSD BUY 1.0600\nTP1 1.0650\nSL 1.0570", "EUR/USD", "BUY", [1.06], 1.057, [1.065])
        self.check("Gold sell now 3,647-52 sl 3,657 tp 3,642", X, "SELL", [3647, 3652], 3657, [3642])

        self.check("Gold Short Zone:3545-3555\n\nStop: 3559\n\nTarget 1: 3541\nTarget 2: 3537", X, "SELL", [3545, 3555], 3559, [3541, 3537], "limit")
        self.check("XAUUSD BUY STOP: 3700\nSL 3690\nTP 3710", X, "BUY", [3700], 3690, [3710], "stop")

    def test_not_signals(self):
        for t in ["Gold Buy Now!", "Gold Buy Now @ 3596 - 3590 Sl: 3586 TP: 50/100PIPS",
                  "🔴 SELL XAUUSD\nEntry 3523.28\nSL 3563.19\nTP1 3515.30 +7.98 ✅\nTP2 3507.31",
                  "XAUUSD BUY 3700 SL 3690 TP1 3705 HIT", "XAUUSD BUY 3700 SL 3710 TP 3720", "JOIN VIP 90% win rate"]:
            self.assertIsNone(parse_signal(t), t)

    def test_page(self):
        p = parse_posts(page(("ch/5", "GOLD BUY<br/><b>3616</b> &amp; go")))
        self.assertEqual([(x["id"], x["text"]) for x in p], [("ch/5", "GOLD BUY\n3616 & go")])


class Warned(unittest.TestCase):
    def test_warning_never_good(self):
        base = {"win_rate": 70, "pf": 2, "trades": 300}
        self.assertTrue(channel_stats({"username": "a", "baseline": base}, [])["good"])
        self.assertFalse(channel_stats({"username": "a", "baseline": base, "warning": "x"}, [])["good"])


class Engine(unittest.TestCase):
    def setUp(self):
        self.b = Board([{"username": "ch", "name": "Ch"}], ":memory:")

    def tearDown(self):
        self.b.db.close()

    def post(self, n=1, text="XAUUSD BUY 3700 SL 3690 TP 3710 TP2 3720", ts=T0, now=T0 + 10):
        self.b.ingest("ch", [{"id": f"ch/{n}", "ts": ts, "text": text}], now)
        return self.b.signals.get(f"ch/{n}")

    def tick(self, bid, t, ask=None, qt=None):
        self.b.tick("XAU/USD", bid, ask or bid + .5, T0 + (t if qt is None else qt), T0 + t)

    def test_win_with_spread(self):
        s = self.post()
        self.tick(3705, 12); self.assertEqual(s["status"], "pending")
        self.tick(3699, 14); self.assertEqual((s["status"], s["fill"]), ("open", 3699.5))
        self.tick(3709.8, 16); self.assertEqual(s["status"], "open")   # ask pahunchi, bid nahi
        self.tick(3710.2, 18); self.assertEqual((s["status"], s["close"]), ("win", 3710))

    def test_loss_and_sell(self):
        s = self.post(text="XAUUSD SELL 3700 SL 3710 TP 3690")
        self.tick(3700, 12); self.assertEqual(s["fill"], 3700)
        self.tick(3709.6, 14); self.assertEqual(s["status"], "loss")     # sell ask par band
        self.assertLess(s["r"], -1)

    def test_market_slippage(self):
        s = self.post(text="XAUUSD BUY NOW 3700 SL 3690 TP 3710")
        self.tick(3703, 12); self.assertEqual(s["status"], "pending")
        self.tick(3701.5, 14); self.assertEqual((s["status"], s["fill"]), ("open", 3702))

    def test_missed_late_gap_stale(self):
        s = self.post(1); self.tick(3711, 12); self.assertEqual(s["status"], "missed")
        self.assertEqual(self.post(2, "XAUUSD BUY 3500 SL 3490 TP 3510", ts=T0 - 1000)["status"], "late")
        s = self.post(3, "XAUUSD BUY 3720 SL 3700 TP 3740", now=T0 + 20); self.tick(3719, 22); self.tick(3745, 1000)
        self.assertEqual(s["status"], "unsure")
        s = self.post(4, "XAUUSD BUY 3800 SL 3700 TP 3840", ts=T0 + 1000, now=T0 + 1001); self.tick(3850, 1010, qt=100)
        self.assertEqual(s["status"], "pending")

    def test_repost_edit_delete(self):
        s = self.post(1); self.assertIsNone(self.post(2))
        self.post(1, text="XAUUSD BUY 3700 SL 3650 TP 3710"); self.assertTrue(s["edited"]); self.assertEqual(s["sl"], 3690)
        s = self.post(5, "XAUUSD SELL 3700 SL 3710 TP 3690")
        for _ in range(3):
            self.b.ingest("ch", [{"id": f"ch/{n}", "ts": T0, "text": "hi"} for n in (4, 6)], T0 + 20)
        self.assertTrue(s["deleted"])

    def test_good_rule(self):
        ch = {"username": "ch", "baseline": {"win_rate": 70, "pf": 1.5, "trades": 200}}
        mk = lambda st, r, n: [{"channel": "ch", "status": st, "r": r}] * n
        self.assertTrue(channel_stats(ch, [])["good"])
        self.assertFalse(channel_stats({**ch, "baseline": {"win_rate": 70, "pf": .9, "trades": 200}}, [])["good"])
        x = channel_stats(ch, mk("win", .3, 14) + mk("loss", -1, 6))    # 70% win rate, phir bhi loss
        self.assertEqual((x["win_rate"], x["good"], x["basis"]), (70.0, False, "live"))


if __name__ == "__main__":
    unittest.main()
