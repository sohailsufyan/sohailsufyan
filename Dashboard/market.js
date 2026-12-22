// Live market store. Everything on the wall is read through the viewer's own Claude connectors:
// VT Markets (live 1-minute candles), TradingView MCP (candles as a fallback, open interest, exchanges), Crypto.com (order book, trades), TEXT TO QUANT (funding, liquidations, options).
const M = (() => {
  const TV = 'TradingView MCP', CC = 'Crypto.com', TQ = 'TEXT TO QUANT', VT = 'VT Markets Custome MCP';
  const OHLCV = 'mcp-tv-get-ohlcv', QUOTES = 'mcp-tv-get-symbol-data-batch';
  const ASSETS = {
    btc: {
      name: 'BTC', vt: 'BTCUSD', unit: 'BTC', spot: 'BINANCE:BTCUSDT', perp: 'BINANCE:BTCUSDT.P', book: 'BTCUSD-PERP', coin: 'BTC', dp: 1, home: 'BTC',
      venues: [['Binance', 'BINANCE:BTCUSDT', 'USDT'], ['Binance', 'BINANCE:BTCUSDC', 'USDC'], ['Bybit', 'BYBIT:BTCUSDT', 'USDT'], ['OKX', 'OKX:BTCUSDT', 'USDT'], ['Coinbase', 'COINBASE:BTCUSD', 'USD'], ['Kraken', 'KRAKEN:BTCUSD', 'USD'], ['Kraken', 'KRAKEN:BTCEUR', 'EUR'], ['Bitstamp', 'BITSTAMP:BTCUSD', 'USD'], ['Bitget', 'BITGET:BTCUSDT', 'USDT'], ['Gate', 'GATE:BTCUSDT', 'USDT'], ['Crypto.com', 'CRYPTOCOM:BTCUSD', 'USD'], ['KuCoin', 'KUCOIN:BTCUSDT', 'USDT']],
      share: [['Bitcoin', 'CRYPTOCAP:BTC.D'], ['Ethereum', 'CRYPTOCAP:ETH.D'], ['USDT', 'CRYPTOCAP:USDT.D'], ['USDC', 'CRYPTOCAP:USDC.D'], ['BNB', 'CRYPTOCAP:BNB.D']],
      routes: [['Direct', [['BINANCE:BTCUSDT', 1]]], ['ETH', [['BINANCE:ETHUSDT', 1], ['BINANCE:ETHBTC', -1]]], ['SOL', [['BINANCE:SOLUSDT', 1], ['BINANCE:SOLBTC', -1]]], ['BNB', [['BINANCE:BNBUSDT', 1], ['BINANCE:BNBBTC', -1]]]], routeTo: 'BTC',
    },
    gold: {
      name: 'Gold', vt: 'XAUUSD', unit: 'oz', spot: 'OANDA:XAUUSD', perp: 'BINANCE:XAUUSDT.P', book: 'XAUUSD-PERP', coin: 'PAXG', dp: 2, home: 'Gold',
      venues: [['Binance', 'BINANCE:XAUUSDT.P', 'Gold perp'], ['Bitget', 'BITGET:XAUUSDT.P', 'Gold perp'], ['Bybit', 'BYBIT:XAUUSDT.P', 'Gold perp'], ['Binance', 'BINANCE:XAUTUSDT', 'XAUT token'], ['OKX', 'OKX:XAUTUSDT', 'XAUT token'], ['Bybit', 'BYBIT:XAUTUSDT', 'XAUT token'], ['Bitfinex', 'BITFINEX:XAUTUSD', 'XAUT token'], ['Binance', 'BINANCE:PAXGUSDT', 'PAXG token'], ['Coinbase', 'COINBASE:PAXGUSD', 'PAXG token'], ['Kraken', 'KRAKEN:PAXGUSD', 'PAXG token']],
      share: [['GLD', 'AMEX:GLD'], ['GLDM', 'AMEX:GLDM'], ['IAU', 'AMEX:IAU'], ['SGOL', 'AMEX:SGOL']],
      routes: [['Direct', [['BINANCE:PAXGUSDT', 1]]], ['BTC', [['BINANCE:BTCUSDT', 1], ['BINANCE:PAXGBTC', 1]]]], routeTo: 'PAXG',
    },
  };
  const DAILY = [['BTC', 'BINANCE:BTCUSDT'], ['ETH', 'BINANCE:ETHUSDT'], ['SOL', 'BINANCE:SOLUSDT'], ['Gold', 'OANDA:XAUUSD'], ['Silver', 'OANDA:XAGUSD'], ['Oil', 'TVC:USOIL'], ['NDX', 'NASDAQ:NDX'], ['DXY', 'TVC:DXY'], ['XRP', 'BINANCE:XRPUSDT'], ['EUR', 'OANDA:EURUSD'], ['GBP', 'OANDA:GBPUSD'], ['JPY', 'OANDA:USDJPY']];
  const blank = () => ({ bars: [], trades: [], book: null, liq: [], spread: [], oi: [], basis: [], quotes: {}, funding: [], liqs: [], vol: [], hourly: [], src: '', vtAt: 0, tvAt: 0, flow: [], big: [], deep: null });
  const store = { btc: blank(), gold: blank() }, daily = {};
  const G = { asset: 'btc', news: [], rec: false, rev: 0, slow: 0, at: 0, errors: {} };
  const A = () => ASSETS[G.asset], D = () => store[G.asset];
  const touch = slow => { G.rev++; if (slow) G.slow++; };
  const nice = v => { const p = 10 ** Math.floor(Math.log10(v)), m = v / p; return (m < 1.5 ? 1 : m < 3.5 ? 2 : m < 7.5 ? 5 : 10) * p; };
  const num = v => v == null || v === '' || !isFinite(+v) ? null : +v;

  // ---- fetching ----
  let mcp = null;
  // TradingView allows only a limited number of calls a day, so its answers are cached and a used-up limit stops all its calls for a while
  let tvUntil = 0; try { tvUntil = +localStorage.tvUntil || 0; } catch {}
  const quota = () => ({ code: 'quota', message: 'TradingView call limit used up' });
  const call = async (server, tool, input, cache) => {
    if (server === TV && Date.now() < tvUntil) throw quota();
    const r = await mcp.callTool(server, tool, input, { cache: cache || { staleTime: 0, refresh: true } }).catch(e => {
      if (server !== TV || !(e?.code === 'rate_limited' || /quota|usage limit|cooldown/i.test(e?.message || ''))) throw e;
      tvUntil = Date.now() + 30 * 60e3; try { localStorage.tvUntil = tvUntil; } catch {}
      throw quota();
    });
    let p = r.payload;
    if (typeof p === 'string') p = JSON.parse(p);
    if (!p) throw { code: 'upstream_error', message: 'Empty answer' };
    return p;
  };
  const cols = p => { const b = p.bars; return b.t.map((time, i) => ({ time, o: +b.o[i], h: +b.h[i], l: +b.l[i], c: +b.c[i], v: +b.v[i] || 0 })); };
  const ohlcv = async (symbol, interval, count, cache) => cols(await call(TV, OHLCV, { symbol, interval, count, format: 'columns' }, cache));

  const FATAL = /needs_reauth|server_not_connected|blocked_by_policy|approval_required|not_in_manifest|selection_required|not_granted|capability|consent_required|server_not_found|self_only|user_changed/; // only the viewer can fix these
  const tab = x => (x?.rows || []).map(r => Object.fromEntries(x.columns.map((c, i) => [c, r[i]]))), PCT = [.1, .2, .5, 1, 2, 3, 4, 5];
  const jobs = {
    bars: [VT, 5e3, async (a, d) => {
      const last = d.bars[d.bars.length - 1], full = d.src !== 'vt' || Date.now() - d.vtAt > 180e3, symbols = [...new Set([a.vt, 'BTCUSD'])];
      const h = (await call(VT, 'get_price_history', { symbols, period: 1, size: full ? 300 : 5 })).histories || [], of = s => h.find(x => x.symbol === s)?.candles || [];
      const btc = of('BTCUSD'), raw = of(a.vt); if (!raw.length || !btc.length) throw { code: 'upstream_error', message: 'No candles' };
      // Candles are stamped in broker server time. Bitcoin never closes, so its newest candle shows how far that is from UTC
      const off = Math.round((btc[btc.length - 1].timestamp - Date.now() / 1000) / 1800) * 1800;
      const n = raw.map(b => ({ time: b.timestamp - off, o: +b.open, h: +b.high, l: +b.low, c: +b.close, v: +b.volume || 0 })).sort((x, y) => x.time - y.time);
      if (!full && n[0].time > last.time) { d.vtAt = 0; return; } // a gap: the next round loads everything again
      d.bars = full ? n : [...d.bars.filter(b => b.time < n[0].time), ...n].slice(-300);
      d.src = 'vt'; d.vtAt = G.at = Date.now();
    }],
    tvbars: [TV, 300e3, async (a, d) => { // only while the live candles are missing
      if (Date.now() - d.vtAt < 120e3) return;
      d.bars = await ohlcv(a.spot, '1m', 300, { staleTime: 240e3 }); d.src = 'tv'; d.tvAt = G.at = Date.now();
    }],
    quotes: [TV, 300e3, async (a, d) => {
      const symbols = [...new Set([a.spot, a.perp, ...a.venues.map(v => v[1]), ...a.share.map(s => s[1]), ...a.routes.flatMap(r => r[1].map(l => l[0])), 'OANDA:EURUSD'])];
      const p = await call(TV, QUOTES, { symbols, columns: ['close', 'bid', 'ask', 'volume', 'change'] }, { staleTime: 240e3 });
      d.quotes = p.data || {};
    }],
    book: [CC, 5e3, async (a, d) => {
      const p = await call(CC, 'get_book', { instrument_name: a.book, depth: 50 }), f = s => s.map(x => [+x.price, +x.qty]);
      d.book = { bids: f(p.bids), asks: f(p.asks) };
      if (!d.book.bids.length || !d.book.asks.length) { d.book = null; return; }
      const mid = (d.book.bids[0][0] + d.book.asks[0][0]) / 2;
      d.liq.push({ time: Math.floor(Date.now() / 1000), mid, v: [...d.book.bids, ...d.book.asks] }); if (d.liq.length > 120) d.liq.shift();
      d.live = mid; d.liveAt = Date.now();
      mark(d, d.book.bids[0][0], d.book.asks[0][0]);
    }],
    trades: [CC, 5e3, async (a, d) => {
      const p = await call(CC, 'get_trades', { instrument_name: a.book, count: 150 });
      const n = p.data.map(x => ({ time: Date.parse(x.timestamp) / 1000, p: +x.price, q: +x.qty, buy: String(x.side).toLowerCase() === 'buy' })).reverse();
      if (!n.length) return;
      const t0 = n[0].time, same = x => x.time === t0, old = d.trades.filter(same), fresh = n.filter(same); // no trade ids: a new batch replaces everything it covers
      d.trades = [...d.trades.filter(x => x.time < t0), ...(old.length > fresh.length ? old : fresh), ...n.filter(x => x.time > t0)].slice(-3000);
    }],
    oi: [TV, 900e3, async (a, d) => { d.oi = await ohlcv(a.perp + '_OI', '5m', 200, { staleTime: 840e3 }); }],
    basis: [TV, 900e3, async (a, d) => { d.basis = (await ohlcv(a.perp + '_PREMIUM', '1m', 240, { staleTime: 840e3 })).map(b => ({ time: b.time, v: b.c * 100 })); }],
    deriv: [TQ, 600e3, async (a, d) => {
      const from = new Date(Date.now() - 49 * 3600e3).toISOString().slice(0, 14) + '00:00Z', metrics = ['funding', 'liquidations', ...(a === ASSETS.btc ? ['vol_surface'] : [])];
      const p = await call(TQ, 'get_futures_data', { coin: a.coin, interval: '1h', metrics, from, now: false }, { staleTime: 540e3 }), m = p.metrics;
      d.funding = tab(m.funding).filter(r => r.weighted != null).map(r => ({ time: r.t / 1000, v: r.weighted * 100 }));
      d.liqs = tab(m.liquidations).map(r => ({ time: r.t / 1000, long: r.longs || 0, short: r.shorts || 0 }));
      d.vol = tab(m.vol_surface).filter(r => r.atm_30d != null);
      touch(true);
    }],
    // Recorded across exchanges and released once an hour, so it runs one to two hours behind
    taker: [TQ, 600e3, async (a, d) => {
      if (a !== ASSETS.btc) return;
      const ago = h => new Date(Math.floor(Date.now() / 3600e3 - h) * 3600e3).toISOString(), ask = (metrics, h) => call(TQ, 'get_futures_data', { coin: 'BTC', interval: '5m', metrics, from: ago(h), now: false }, { staleTime: 540e3 });
      const m = (await ask(['cvd', 'large_trades'], 13)).metrics;
      d.flow = tab(m.cvd).map(r => ({ time: r.t / 1000, v: r.delta })); d.big = tab(m.large_trades).map(r => ({ time: r.t / 1000, n: r.count, buy: r.buyUsd || 0, sell: r.sellUsd || 0 }));
      const S = Object.values((await ask(['orderbook'], 2)).metrics.orderbook?.series || {}).map(tab).filter(x => x.length), t = d3.max(S, x => x[x.length - 1].t), now = S.map(x => x[x.length - 1]).filter(r => t - r.t <= 600e3);
      // A book that does not reach a distance keeps its last known total, so far distances are minimums
      const sum = side => { const out = PCT.map(() => 0); for (const r of now) { let last = 0; PCT.forEach((p, i) => { last = r[side + String(p).replace('.', '')] ?? last; out[i] += last; }); } return out; };
      if (now.length) d.deep = { time: t / 1000, n: now.length, bid: sum('bid'), ask: sum('ask') };
      touch(true);
    }],
    news: [TQ, 21600e3, async () => {
      const p = await call(TQ, 'get_futures_data', { coin: 'BTC', interval: '1d', metrics: ['context'], from: new Date(Date.now() - 864e5).toISOString().slice(0, 10), now: false }, { staleTime: 21000e3, gcTime: 864e5 });
      G.news = (p.metrics.context?.macroCalendar?.upcoming || []).map(e => ({ type: e.type, title: String(e.title), at: Date.parse(e.at) })).filter(e => e.at);
    }],
    hourly: [TV, 21600e3, async (a, d) => { if (a === ASSETS.gold) { d.hourly = await ohlcv(a.spot, '1h', 1400, { staleTime: 21000e3, gcTime: 864e5 }); touch(true); } }],
    daily: [TV, 43200e3, async () => {
      let bad;
      for (let i = 0; i < DAILY.length; i += 3) await Promise.all(DAILY.slice(i, i + 3).map(async ([k, s]) => {
        try { daily[k] = (await ohlcv(s, '1D', 366, { staleTime: 43000e3, gcTime: 864e5 })).map(b => ({ day: new Date((b.time + 10800) * 1000).toISOString().slice(0, 10), c: b.c })); touch(true); } catch (e) { bad = e; }
      }));
      if (bad) throw bad;
    }],
  };
  const mark = (d, bid, ask) => { d.spread.push({ time: Math.floor(Date.now() / 1000), v: Math.max(0, (ask - bid) / ((ask + bid) / 2) * 1e4) }); if (d.spread.length > 600) d.spread.shift(); };

  let onChange = () => {}, epoch = 0, live = () => true;
  async function runner(name, asset, id) {
    const [server, every, job] = jobs[name], a = ASSETS[asset], d = store[asset]; let wait = every, retried = false;
    const alive = () => id === epoch, nap = ms => new Promise(r => setTimeout(r, ms));
    while (alive()) {
      if (!live()) { await nap(500); continue; }
      let ms = every;
      try {
        await job(a, d); wait = every; retried = false; delete G.errors[name];
        if (alive()) { touch(); onChange(); }
      } catch (e) {
        const code = e?.code || 'upstream_error'; console.warn(name, code, e?.message);
        G.errors[name] = { server, code };
        if (FATAL.test(code)) { if (alive()) onChange(); return; }
        wait = Math.min(120e3, wait * 2); ms = e?.retryable && !retried ? (e.retryAfterMs || 1500 + Math.random() * 1500) : code === 'quota' ? Math.max(1e3, tvUntil - Date.now()) : wait; retried = true;
        if (alive()) onChange();
      }
      const end = Date.now() + ms; while (alive() && Date.now() < end) await nap(Math.min(500, end - Date.now()));
    }
  }
  async function start() {
    const id = ++epoch, asset = G.asset; G.errors = {}; G.at = 0; touch(true); onChange();
    if (!mcp) { mcp = await window.claude?.use?.('mcp') ?? null; if (id !== epoch) return; }
    if (!mcp) { G.errors.page = { server: '', code: 'no_page_access' }; onChange(); return; }
    // The first call on each connector may ask the viewer for permission, so connectors start one after another
    const first = async n => {
      const server = jobs[n][0];
      try { await jobs[n][2](ASSETS[asset], store[asset]); if (id === epoch) { touch(); onChange(); } }
      catch (e) { if (id === epoch) { G.errors[n] = { server, code: e?.code || 'upstream_error' }; onChange(); } if (FATAL.test(e?.code)) return false; }
      return id === epoch;
    };
    const go = names => names.forEach(n => runner(n, asset, id));
    if (await first('bars')) go(['bars']);
    if (id === epoch && await first('book')) go(['book', 'trades']);
    if (id === epoch && await first('quotes')) go(['tvbars', 'quotes', 'oi', 'basis', 'daily', 'hourly']);
    if (id === epoch) go(['deriv', 'taker', 'news']);
  }

  // ---- derived series ----
  const memo = (f, slow) => { let key, v; return () => { const k = G.asset + (slow ? 's' + G.slow : 'r' + G.rev); return k === key ? v : (key = k, v = f()); }; };
  const uniq = a => { let last = 0; for (const x of a) { x.time = Math.max(x.time, last + 1); last = x.time; } return a; };
  const step = memo(() => nice((d3.median(D().bars, b => b.h - b.l) || 1) * 1.6));
  const path = b => b.c >= b.o ? [b.o, b.l, b.h, b.c] : [b.o, b.h, b.l, b.c];
  const heikin = memo(() => { let po, pc; return D().bars.map(b => { const c = (b.o + b.h + b.l + b.c) / 4, o = po === undefined ? (b.o + b.c) / 2 : (po + pc) / 2; po = o; pc = c; return { time: b.time, open: o, high: Math.max(b.h, o, c), low: Math.min(b.l, o, c), close: c }; }); });
  const renko = memo(() => {
    const out = [], bars = D().bars; if (!bars.length) return out;
    const B = step(); let top = Math.round(bars[0].o / B) * B, bot = top;
    for (const b of bars) for (const p of [b.c]) {
      while (p >= top + B) { out.push({ time: b.time, open: top, low: top, high: top + B, close: top + B }); bot = top; top += B; }
      while (p <= bot - B) { out.push({ time: b.time, open: bot, high: bot, low: bot - B, close: bot - B }); top = bot; bot -= B; }
    }
    return uniq(out);
  });
  const range = memo(() => {
    const out = []; if (!D().bars.length) return out; const R = step() * 1.5; let b = null;
    for (const x of D().bars) for (const p of path(x)) {
      if (!b) b = { time: x.time, open: p, high: p, low: p, close: p };
      while (p > b.low + R + 1e-9 || p < b.high - R - 1e-9) {
        const up = p > b.low + R, e = up ? b.low + R : b.high - R;
        if (up) b.high = e; else b.low = e; b.close = e; out.push(b);
        b = { time: x.time, open: e, high: e, low: e, close: e };
      }
      b.high = Math.max(b.high, p); b.low = Math.min(b.low, p); b.close = p;
    }
    out.push(b); return uniq(out);
  });
  const vwap = memo(() => { let pv = 0, v = 0; return D().bars.map(b => { pv += (b.h + b.l + b.c) / 3 * b.v; v += b.v; return v ? pv / v : b.c; }); });
  const boll = memo(() => { const B = D().bars; return B.map((b, i) => { if (i < 19) return null; const w = B.slice(i - 19, i + 1).map(x => x.c), m = d3.mean(w), s = Math.sqrt(d3.mean(w, x => (x - m) ** 2)); return { m, u: m + 2 * s, l: m - 2 * s }; }); });
  // Candle feeds carry no buy/sell split, so it is estimated from where each minute closed inside its range
  const buyShare = b => b.h > b.l ? (b.c - b.l) / (b.h - b.l) : .5;
  const delta = memo(() => D().bars.map(b => b.v * (2 * buyShare(b) - 1)));
  const taker = memo(() => { let s = 0; return D().flow.map(x => ({ ...x, sum: s += x.v })); });
  const cvd = memo(() => { let s = 0; return delta().map(v => s += v); });
  const profile = memo(() => {
    const bars = D().bars; if (!bars.length) return []; const lo = d3.min(bars, b => b.l), hi = d3.max(bars, b => b.h), S = nice(Math.max((hi - lo) / 32, 1e-6)), base = Math.floor(lo / S), n = Math.floor(hi / S) - base + 1, out = d3.range(n).map(i => ({ p: (base + i) * S, b: 0, s: 0 }));
    for (const b of bars) { const i0 = Math.floor(b.l / S) - base, i1 = Math.floor(b.h / S) - base, q = b.v / (i1 - i0 + 1), sh = buyShare(b); for (let i = i0; i <= i1; i++) { out[i].b += q * sh; out[i].s += q * (1 - sh); } }
    out.step = S; return out;
  });
  const ladder = memo(() => {
    const k = D().book; if (!k) return null; const mid = (k.bids[0][0] + k.asks[0][0]) / 2, span = Math.min(mid - k.bids[k.bids.length - 1][0], k.asks[k.asks.length - 1][0] - mid), S = nice(span / 18);
    const g = (a, dn) => { const base = dn ? Math.floor(a[0][0] / S) : Math.ceil(a[0][0] / S), out = d3.range(18).map(i => [(base + (dn ? -i : i)) * S, 0]); for (const [p, q] of a) { const i = dn ? base - Math.floor(p / S) : Math.ceil(p / S) - base; if (out[i]) out[i][1] += q; } return out; };
    return { bids: g(k.bids, true), asks: g(k.asks, false), step: S };
  });
  const cum = memo(() => { const k = D().book; if (!k) return null; const f = a => { let s = 0; return a.map(([p, q]) => [p, s += q]); }; return { bids: f(k.bids), asks: f(k.asks) }; });
  const shape = memo(() => { // resting size by distance from the mid price
    const k = D().book; if (!k) return []; const mid = (k.bids[0][0] + k.asks[0][0]) / 2, all = [...k.bids, ...k.asks].map(([p, q]) => [(p / mid - 1) * 1e4, q]), mx = Math.min(-d3.min(all, x => x[0]), d3.max(all, x => x[0])), S = nice(mx / 11), out = d3.range(-11, 12).map(i => ({ off: i * S, v: 0 }));
    for (const [o, q] of all) { const x = out[Math.round(o / S) + 11]; if (x) x.v += q; } return out;
  });
  const tstep = memo(() => { const t = D().trades; if (!t.length) return 1; return nice(Math.max((d3.quantile(t.map(x => x.p).sort(d3.ascending), .98) - d3.quantile(t.map(x => x.p).sort(d3.ascending), .02)) / 12, A().dp === 1 ? 1 : .05)); });
  const flow = memo(() => { const S = tstep(), m = new Map(); for (const t of D().trades) { const k = Math.floor(t.p / S); m.set(k, (m.get(k) || 0) + (t.buy ? t.q : -t.q)); } return [...m].sort((a, b) => a[0] - b[0]).map(([k, v]) => [k * S, v]); });
  const foot = memo(() => {
    const t = D().trades; if (!t.length) return { bars: [], step: 1, sec: 60 }; const S = tstep(), T = [15, 30, 60, 120, 300, 600, 1800, 3600, 14400], sec = T.find(s => (t[t.length - 1].time - t[0].time) / s <= 10) || 14400, m = new Map();
    for (const x of t) { const k = Math.floor(x.time / sec) * sec, p = Math.floor(x.p / S); if (!m.has(k)) m.set(k, { time: k, lv: new Map() }); const l = m.get(k).lv, v = l.get(p) || { b: 0, s: 0 }; v[x.buy ? 'b' : 's'] += x.q; l.set(p, v); }
    return { bars: [...m.values()], step: S, sec };
  });
  const whales = memo(() => { const t = D().trades; if (!t.length) return []; const cut = d3.quantile(t.map(x => x.q).sort(d3.ascending), Math.max(.7, 1 - 60 / t.length)); return t.filter(x => x.q >= cut).slice(-80); });
  const heat = memo(() => {
    const L = D().liq.slice(-60); if (!L.length) return null; const mids = L.map(l => l.mid), last = L[L.length - 1], ps = last.v.map(v => v[0]), w = (d3.max(ps) - d3.min(ps)) / 2, lo0 = Math.min(d3.min(mids), last.mid - w * .7), hi0 = Math.max(d3.max(mids), last.mid + w * .7), S = nice((hi0 - lo0) / 26), lo = Math.floor(lo0 / S) * S, n = Math.ceil((hi0 - lo) / S);
    const cells = [], sums = L.map(l => { const r = new Array(n).fill(0); for (const [p, q] of l.v) { const i = Math.floor((p - lo) / S); if (i >= 0 && i < n) r[i] += q; } return r; });
    sums.forEach((r, i) => r.forEach((q, j) => q && cells.push([i, j, q]))); const mx = d3.quantile(cells.map(c => c[2]).sort(d3.ascending), .97) || 1;
    return { L, lo, S, n, cells, mx };
  });
  const dollars = q => (num(q?.volume) || 0) * (num(q?.close) || 0);
  const venues = memo(() => { const q = D().quotes, eur = num(q['OANDA:EURUSD']?.close) || 1; return A().venues.filter(v => q[v[1]]).map(([name, sym, quote]) => ({ name, quote, v: dollars(q[sym]) * (quote === 'EUR' ? eur : 1) / 1e6 })).filter(v => v.v > 0); });
  const byVenue = memo(() => [...d3.rollup(venues(), g => d3.sum(g, x => x.v), x => x.name)].map(([name, v]) => ({ name, v })).sort((a, b) => b.v - a.v));
  const share = memo(() => {
    const q = D().quotes, s = A().share.filter(x => num(q[x[1]]?.close)); if (!s.length) return [];
    if (G.asset === 'btc') { const a = s.map(([n, k]) => [n, +q[k].close]); return [...a, ['Baaki sab', Math.max(0, 100 - d3.sum(a, x => x[1]))]]; }
    const a = s.map(([n, k]) => [n, dollars(q[k])]), t = d3.sum(a, x => x[1]); return t ? a.map(([n, v]) => [n, v / t * 100]) : [];
  });
  const routes = memo(() => {
    const q = D().quotes, r = A().routes.map(([via, legs]) => { let px = 1; for (const [s, dir] of legs) { const x = q[s], a = num(x?.ask), b = num(x?.bid); if (!a || !b) return null; px = dir > 0 ? px * a : px / b; } return { via, px }; }).filter(Boolean);
    if (r.length < 2) return []; const best = d3.min(r, x => x.px); return r.map(x => ({ ...x, cost: (x.px / best - 1) * 1e4, best: x.px === best }));
  });

  // ---- daily series ----
  const closes = memo(() => daily[A().home] || [], true);
  const strat = memo(() => { const c = closes(); return c.slice(1).map((x, i) => x.c / c[i].c - 1); }, true);
  const equity = memo(() => { const c = closes(); return c.map(x => x.c / c[0].c * 10000); }, true);
  const drawdown = memo(() => { let pk = 0; return equity().map(e => (pk = Math.max(pk, e), (e / pk - 1) * 100)); }, true);
  const perYear = () => G.asset === 'btc' ? 365 : 252;
  const rollVol = memo(() => { const s = strat(); return s.map((_, i) => i < 19 ? null : d3.deviation(s.slice(i - 19, i + 1)) * Math.sqrt(perYear()) * 100); }, true);
  const mc = memo(() => { const s = strat(); if (s.length < 60) return []; let seed = 7; const rnd = () => (seed = seed * 16807 % 2147483647) / 2147483647; return d3.range(60).map(() => { let e = 100; return [100, ...d3.range(60).map(() => e *= 1 + s[Math.floor(rnd() * s.length)])]; }); }, true);
  const corrAll = memo(() => {
    const names = DAILY.map(d => d[0]).filter(k => daily[k]?.length > 60); if (names.length < 3) return { names: [], m: [] };
    const maps = names.map(k => new Map(daily[k].map(x => [x.day, x.c]))), days = [...maps[0].keys()].filter(d => maps.every(m => m.has(d))).sort().slice(-181), R = maps.map(m => days.slice(1).map((d, i) => Math.log(m.get(d) / m.get(days[i])))), n = names.length;
    const c = (a, b) => { const ma = d3.mean(a), mb = d3.mean(b); return d3.mean(a, (v, i) => (v - ma) * (b[i] - mb)) / Math.sqrt(d3.mean(a, v => (v - ma) ** 2) * d3.mean(b, v => (v - mb) ** 2)); };
    return { names, m: d3.range(n).map(i => d3.range(n).map(j => i === j ? 1 : c(R[i], R[j]))), days: days.length - 1 };
  }, true);
  const corr = memo(() => { const { names, m } = corrAll(); return { names: names.slice(0, 8), m: m.slice(0, 8).map(r => r.slice(0, 8)) }; }, true);
  const graph = memo(() => {
    const { names, m } = corrAll(); if (!names.length) return null; const nodes = names.map((name, id) => ({ id, name, r: 1 })), links = [];
    m.forEach((r, i) => r.forEach((v, j) => { if (j > i && Math.abs(v) >= .25) { links.push({ source: i, target: j, v }); nodes[i].r++; nodes[j].r++; } }));
    let seed = 9; const f = d3.forceSimulation(nodes).randomSource(() => (seed = seed * 16807 % 2147483647) / 2147483647).force('l', d3.forceLink(links).distance(l => 60 - 40 * Math.abs(l.v))).force('c', d3.forceManyBody().strength(-60)).force('x', d3.forceX().strength(.12)).force('y', d3.forceY().strength(.12)).stop(); f.tick(300); return { nodes, links };
  }, true);

  // BTC: real option chain volatility. Gold has no options feed here, so it shows realised volatility.
  const smile = memo(() => {
    if (G.asset === 'btc') {
      const v = D().vol; if (!v.length) return null; const p = r => [r.atm_30d + r.bf25_30d - r.rr25_30d / 2, r.atm_30d, r.atm_30d + r.bf25_30d + r.rr25_30d / 2], at = h => v[Math.max(0, v.length - 1 - h)];
      return { x: ['25Δ put', 'ATM', '25Δ call'], s: [['Latest', p(at(0))], ['12 h pehle', p(at(12))], ['24 h pehle', p(at(24))]] };
    }
    const s = strat(); if (s.length < 130) return null; const W = [5, 10, 20, 30, 60, 90], V = W.map(w => d3.range(w, s.length + 1).map(i => d3.deviation(s.slice(i - w, i)) * Math.sqrt(252) * 100));
    return { x: W.map(w => w + ' din'), s: [['Abhi', V.map(v => v[v.length - 1])], ['Sabse zyada', V.map(v => d3.max(v))], ['Sabse kam', V.map(v => d3.min(v))]] };
  }, true);
  const surface = memo(() => {
    let z, labels;
    if (G.asset === 'btc') { const v = D().vol; if (v.length < 6) return null; z = ['atm_7d', 'atm_30d', 'atm_90d'].map(k => v.map(r => r[k])); if (z.flat().some(x => x == null)) return null; labels = [v.length - 1 + ' h pehle', 'Latest', '7 din', '90 din']; }
    else {
      const h = D().hourly; if (h.length < 200) return null; const m = d3.range(5).map(() => d3.range(24).map(() => []));
      for (const b of h) { const t = new Date(b.time * 1000), d = t.getUTCDay() - 1; if (d >= 0 && d < 5) m[d][t.getUTCHours()].push((b.h - b.l) / b.c * 1e4); }
      const all = d3.mean(m.flat(2)); z = m.map(r => r.map(x => x.length ? d3.mean(x) : null)); z = z.map(r => r.map((x, i) => x ?? r[i - 1] ?? r[i + 1] ?? all)); labels = ['00 UTC', '23 UTC', 'Mon', 'Fri'];
    }
    const lo = d3.min(z.flat()), hi = d3.max(z.flat()), at = (u, w) => { const x = u * (z[0].length - 1), y = w * (z.length - 1), i = Math.max(0, Math.min(z[0].length - 2, Math.floor(x))), j = Math.max(0, Math.min(z.length - 2, Math.floor(y))), a = x - i, b = y - j; return z[j][i] * (1 - a) * (1 - b) + z[j][i + 1] * a * (1 - b) + z[j + 1][i] * (1 - a) * b + z[j + 1][i + 1] * a * b; };
    return { at, lo, hi, labels, f: (u, w) => (at(u, w) - lo) / (hi - lo || 1) };
  }, true);

  return {
    G, A, D, start, step, heikin, renko, range, vwap, boll, delta, cvd, taker, PCT, profile, ladder, cum, shape, flow, foot, whales, heat, venues, byVenue, share, routes, closes, strat, equity, drawdown, rollVol, mc, corr, graph, smile, surface,
    // Best price available now: live candle, then the middle of the live order book, then TradingView
    price: () => {
      const d = D(), b = d.bars, now = Date.now(), c = b.length ? b[b.length - 1].c : null;
      if (d.src === 'vt' && now - d.vtAt < 60e3) return { v: c, from: 'VT Markets', at: d.vtAt };
      if (now - d.liveAt < 60e3) return { v: d.live, from: 'Crypto.com perp', at: d.liveAt };
      return { v: num(d.quotes[A().spot]?.close) ?? c, from: 'TradingView', at: d.tvAt };
    },
    change: () => num(D().quotes[A().spot]?.change),
    setAsset(a) { if (a !== G.asset) { G.asset = a; return start(); } },
    listen(f, isLive) { onChange = f; live = isLive; },
  };
})();
