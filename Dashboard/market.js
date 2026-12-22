// One simulated market. Every price, flow and book tile reads from here, so they agree with each other.
const M = (() => {
  let seed = 7;
  const rnd = () => { seed = (seed + 0x6D2B79F5) | 0; let x = Math.imul(seed ^ (seed >>> 15), 1 | seed); x = (x + Math.imul(x ^ (x >>> 7), 61 | x)) ^ x; return ((x ^ (x >>> 14)) >>> 0) / 4294967296; };
  const nrm = () => Math.sqrt(-2 * Math.log(1 - rnd())) * Math.cos(2 * Math.PI * rnd());
  const PER_BAR = 30, STEP = 2, BARS = 240, LVL = 20, BOOK = 10;
  const S = { rev: 0, bars: [], trades: [], ticks: [], liq: [], whales: [], price: 92000 };
  let time = Math.floor(Date.now() / 60000) * 60 - BARS * 60, vol = 1, mom = 0, oi = 84200, basis = 6, spr = 1.6, n = 0;

  const rest = new Map();
  const resting = b => { if (!rest.has(b)) rest.set(b, (0.5 + rnd() * 2.2) * (rnd() < 0.07 ? 3.5 : 1)); return rest.get(b); };

  function trade() {
    vol = Math.max(0.5, Math.min(2.6, vol + nrm() * 0.05 + (1 - vol) * 0.02));
    mom = mom * 0.97 + nrm() * 0.13;
    const move = (nrm() * 9 + mom) * vol + (92000 - S.price) * 0.0004;
    S.price = Math.round((S.price + move) * 10) / 10;
    const buy = rnd() < 0.5 + Math.max(-0.35, Math.min(0.35, move / 40)), q = Math.exp(nrm() * 1.15 - 1.5);
    if (n % PER_BAR === 0) {
      S.bars.push({ time, o: S.price, h: S.price, l: S.price, c: S.price, buy: 0, sell: 0, lv: new Map(), longLiq: 0, shortLiq: 0 });
      if (S.bars.length > BARS) S.bars.shift();
    }
    const b = S.bars[S.bars.length - 1], p = S.price, t = { time: time + (n % PER_BAR) * STEP, p, q, buy };
    b.h = Math.max(b.h, p); b.l = Math.min(b.l, p); b.c = p; b[buy ? 'buy' : 'sell'] += q;
    const k = Math.floor(p / LVL) * LVL, lv = b.lv.get(k) || { b: 0, s: 0 }; lv[buy ? 'b' : 's'] += q; b.lv.set(k, lv);
    oi += nrm() * 14 + (buy ? q : -q) * 6; basis += (6 - basis) * 0.01 + nrm() * 0.25; spr = Math.max(0.4, spr + (1.6 - spr) * 0.05 + nrm() * 0.12);
    b.oi = oi; b.basis = basis; b.spread = spr;
    S.trades.push(t); if (S.trades.length > 60) S.trades.shift();
    S.ticks.push(t); if (S.ticks.length > BARS * PER_BAR) S.ticks.shift();
    if (q > 2.2) { S.whales.push(t); if (S.whales.length > 160) S.whales.shift(); }
    const mid = Math.floor(p / BOOK) * BOOK;
    for (let i = -30; i <= 30; i++) { const key = mid + i * BOOK; rest.set(key, Math.max(0.15, resting(key) * (1 + nrm() * 0.05) + (1.6 - rest.get(key)) * 0.01)); }
    n++;
    if (n % PER_BAR === 0) {
      const r = (b.c - b.o) / b.o * 1e4;
      if (r < -9) b.longLiq = (-r - 7) * (0.2 + rnd() * 0.5); else if (r > 9) b.shortLiq = (r - 7) * (0.2 + rnd() * 0.5);
      const col = { time: b.time, mid: p, v: [] }, base = Math.floor(p / 40) * 40;
      for (let i = -14; i <= 14; i++) { let s = 0; for (let j = 0; j < 4; j++) s += resting(base + i * 40 + j * 10); col.v.push([base + i * 40, s]); }
      S.liq.push(col); if (S.liq.length > 80) S.liq.shift();
      time += 60;
    }
    S.rev++;
  }
  for (let i = 0; i < BARS * PER_BAR - 11; i++) trade();

  const memo = f => { let rev = -1, v; return () => rev === S.rev ? v : (rev = S.rev, v = f()); };
  const book = memo(() => {
    const p = S.price, half = S.bars[S.bars.length - 1].spread * p / 2e4, bids = [], asks = [];
    let k = Math.floor((p - half) / BOOK) * BOOK; for (let i = 0; i < 24; i++) bids.push([k - i * BOOK, resting(k - i * BOOK)]);
    k = Math.ceil((p + half) / BOOK) * BOOK; for (let i = 0; i < 24; i++) asks.push([k + i * BOOK, resting(k + i * BOOK)]);
    return { bids, asks };
  });
  const heikin = memo(() => { let po, pc; return S.bars.map(b => { const c = (b.o + b.h + b.l + b.c) / 4, o = po === undefined ? (b.o + b.c) / 2 : (po + pc) / 2; po = o; pc = c; return { time: b.time, open: o, high: Math.max(b.h, o, c), low: Math.min(b.l, o, c), close: c }; }); });
  const uniq = a => { let last = 0; for (const x of a) { x.time = Math.max(x.time, last + 1); last = x.time; } return a; };
  const renko = memo(() => {
    const B = 80, out = []; let top = Math.round(S.ticks[0].p / B) * B, bot = top;
    for (const t of S.ticks) {
      while (t.p >= top + B) { out.push({ time: t.time, open: top, low: top, high: top + B, close: top + B }); bot = top; top += B; }
      while (t.p <= bot - B) { out.push({ time: t.time, open: bot, high: bot, low: bot - B, close: bot - B }); top = bot; bot -= B; }
    }
    return uniq(out);
  });
  const range = memo(() => {
    const R = 120, out = []; let b = null;
    for (const t of S.ticks) {
      let p = t.p;
      if (!b) b = { time: t.time, open: p, high: p, low: p, close: p };
      while (p > b.low + R || p < b.high - R) {
        const up = p > b.low + R, e = up ? b.low + R : b.high - R;
        if (up) b.high = e; else b.low = e; b.close = e; out.push(b);
        b = { time: t.time, open: e, high: e, low: e, close: e };
      }
      b.high = Math.max(b.high, p); b.low = Math.min(b.low, p); b.close = p;
    }
    out.push(b); return uniq(out);
  });
  const vwap = memo(() => { let pv = 0, v = 0; return S.bars.map(b => { const q = b.buy + b.sell; pv += (b.h + b.l + b.c) / 3 * q; v += q; return pv / v; }); });
  const boll = memo(() => S.bars.map((b, i) => { if (i < 19) return null; const w = S.bars.slice(i - 19, i + 1).map(x => x.c), m = d3.mean(w), s = Math.sqrt(d3.mean(w, x => (x - m) ** 2)); return { m, u: m + 2 * s, l: m - 2 * s }; }));
  const cvd = memo(() => { let s = 0; return S.bars.map(b => s += b.buy - b.sell); });
  const profile = memo(() => {
    const m = new Map(); for (const b of S.bars.slice(-120)) for (const [k, v] of b.lv) { const x = Math.floor(k / 40) * 40, e = m.get(x) || { p: x, b: 0, s: 0 }; e.b += v.b; e.s += v.s; m.set(x, e); }
    return [...m.values()].sort((a, b) => a.p - b.p);
  });
  const flow = memo(() => {
    const m = new Map(); for (const b of S.bars.slice(-8)) for (const [k, v] of b.lv) m.set(k, (m.get(k) || 0) + v.b - v.s);
    return [...m].sort((a, b) => a[0] - b[0]);
  });

  // Slower data: fixed samples
  const walk = (len, start, pull, s) => { let x = start; return d3.range(len).map(() => x += (start - x) * pull + nrm() * s); };
  const funding = walk(42, 0.002, 0.25, 0.005);
  const strat = (() => { let v = 1; return d3.range(250).map(() => { v = Math.max(0.5, v + (1 - v) * 0.05 + nrm() * 0.13); return 0.0013 + nrm() * 0.011 * v; }); })();
  const equity = strat.reduce((a, r) => (a.push(a[a.length - 1] * (1 + r)), a), [10000]);
  let pk = 0; const drawdown = equity.map(e => (pk = Math.max(pk, e), (e / pk - 1) * 100));
  const rollVol = strat.map((_, i) => i < 19 ? null : d3.deviation(strat.slice(i - 19, i + 1)) * Math.sqrt(252) * 100);
  const mc = d3.range(60).map(() => { let e = 100; return [100, ...d3.range(60).map(() => e *= 1 + strat[Math.floor(rnd() * strat.length)])]; });
  const assets = ['BTC', 'ETH', 'SOL', 'XRP', 'Gold', 'Oil', 'NDX', 'DXY'];
  const corr = (() => {
    const load = [[.9, .1], [.85, .1], [.8, .05], [.65, 0], [.1, .75], [.15, .35], [.5, .15], [-.3, -.7]];
    const x = load.map(() => []);
    for (let i = 0; i < 180; i++) { const f = nrm(), g = nrm(); load.forEach(([a, b], j) => x[j].push(a * f + b * g + nrm() * Math.sqrt(1 - a * a - b * b))); }
    const c = (a, b) => { const ma = d3.mean(a), mb = d3.mean(b); return d3.mean(a, (v, i) => (v - ma) * (b[i] - mb)) / Math.sqrt(d3.mean(a, v => (v - ma) ** 2) * d3.mean(b, v => (v - mb) ** 2)); };
    return x.map(a => x.map(b => c(a, b)));
  })();
  const iv = (k, days, t = 0) => 42 + 9 / Math.sqrt(days / 7) + Math.sin(t * 0.5) * 1.2 - k * 34 / Math.sqrt(days / 14) + k * k * 260 / Math.sqrt(days / 14);
  const holders = [['Top 10 wallets', 34], ['Exchanges', 21], ['Funds', 17], ['Wallets above 100', 15], ['Everyone else', 13]];
  const wallets = (() => {
    const nodes = d3.range(38).map(i => ({ id: i, name: 'Wallet ' + (i + 1), r: 1 })), links = [];
    for (let i = 1; i < 38; i++) links.push({ source: i, target: Math.floor(rnd() ** 1.6 * i) });
    for (let i = 0; i < 26; i++) { const a = Math.floor(rnd() * 38), b = Math.floor(rnd() * 38); if (a !== b && !links.some(l => (l.source === a && l.target === b) || (l.source === b && l.target === a))) links.push({ source: a, target: b }); }
    for (const l of links) { nodes[l.source].r++; nodes[l.target].r++; }
    const f = d3.forceSimulation(nodes).randomSource(rnd).force('l', d3.forceLink(links).distance(22)).force('c', d3.forceManyBody().strength(-34)).force('x', d3.forceX().strength(.09)).force('y', d3.forceY().strength(.09)).stop();
    f.tick(260); return { nodes, links };
  })();
  const inflows = ['Binance', 'Coinbase', 'OKX', 'Bybit', 'Kraken', 'Bitstamp', 'Bitfinex', 'Gemini', 'KuCoin', 'Gate', 'HTX', 'Deribit'].map(name => ({ name, v: Math.round(4 + Math.exp(nrm() * 0.8 + 3)) }));
  const flowFrom = ['Miners', 'Funds', 'Whales', 'Retail', 'Bridges'], flowTo = ['Exchanges', 'Cold storage', 'DeFi pools', 'OTC desks', 'Lending'];
  const tokenFlow = flowFrom.flatMap(a => flowTo.map(b => ({ source: a, target: b, value: Math.round(5 + rnd() ** 2 * 90) })));
  const pool = d3.range(25).map(i => ({ off: (i - 12) * 0.5, v: 9.5 * Math.exp(-((i - 12.5) ** 2) / 42) * (0.88 + rnd() * 0.24) }));
  const routes = [{ share: 52, via: ['ETH', 'WBTC'] }, { share: 31, via: ['USDT', 'cbBTC'] }, { share: 17, via: ['DAI', 'tBTC'] }];
  return { S, trade, book, heikin, renko, range, vwap, boll, cvd, profile, flow, funding, strat, equity, drawdown, rollVol, mc, assets, corr, iv, holders, wallets, inflows, flowFrom, flowTo, tokenFlow, pool, routes, LVL };
})();
