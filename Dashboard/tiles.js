// The 36 tiles: id, name, one-line meaning, where the data comes from, when it is ready, and a small canvas drawing.
// draw(c, w, h, t): t is seconds, for the moving ones. Name, meaning and source may differ by asset.
const C = { w: '#f4f2ef', g: '#8b8987', m: '#5b5a59', d: '#2c2c2e', p: '#f2b88d', pd: '#8c6a53' };
const HIST = () => { const r = M.strat(), s = d3.deviation(r), m = d3.mean(r), L = s * 4, b = d3.bin().domain([-L, L]).thresholds(d3.range(1, 22).map(i => -L + i * 2 * L / 22))(r); return { b, m, s, n: r.length, L }; };
const TILES = (() => {
  const TAU = Math.PI * 2;
  const sc = (vals, h, pad = 3) => { const [a, b] = d3.extent(vals.filter(v => v != null)); return d3.scaleLinear([a, b === a ? a + 1 : b], [h - pad, pad]); };
  const line = (c, pts, col = C.w, lw = 1.5) => { c.beginPath(); pts.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y)); c.strokeStyle = col; c.lineWidth = lw; c.lineJoin = 'round'; c.stroke(); };
  const area = (c, pts, base, col) => { c.beginPath(); c.moveTo(pts[0][0], base); pts.forEach(p => c.lineTo(...p)); c.lineTo(pts[pts.length - 1][0], base); c.closePath(); c.fillStyle = col; c.fill(); };
  const dot = (c, x, y, r = 2.2, col = C.w) => { c.beginPath(); c.arc(x, y, r, 0, TAU); c.fillStyle = col; c.fill(); };
  const xs = (n, w) => i => 2 + i * (w - 5) / (n - 1);
  const curve = (c, vals, w, h, col, lw, y = sc(vals, h)) => { const x = xs(vals.length, w), pts = vals.map((v, i) => [x(i), y(v)]); line(c, pts, col, lw); return pts; };
  const candles = (c, a, w, h) => {
    const y = sc(a.flatMap(b => [b.high, b.low]), h), st = w / a.length, bw = Math.max(2, st * .6);
    a.forEach((b, i) => { const x = i * st + st / 2, up = b.close >= b.open; c.fillStyle = up ? C.w : C.g; c.fillRect(x - .5, y(b.high), 1, y(b.low) - y(b.high)); c.fillRect(x - bw / 2, Math.min(y(b.open), y(b.close)), bw, Math.max(1, Math.abs(y(b.open) - y(b.close)))); });
  };
  const B = () => M.D().bars;
  const ohlc = n => B().slice(-n).map(b => ({ open: b.o, high: b.h, low: b.l, close: b.c }));
  const text = (c, s, x, y, col = C.w, size = 11, al = 'center') => { c.fillStyle = col; c.font = `600 ${size}px ui-monospace,Menlo,monospace`; c.textAlign = al; c.textBaseline = 'middle'; c.fillText(s, x, y); };
  const bars = (c, vals, w, h, colour, zero = false) => {
    const y = d3.scaleLinear(zero ? [Math.min(0, d3.min(vals)), Math.max(0, d3.max(vals))] : [0, d3.max(vals)], [h - 2, 2]), st = w / vals.length;
    vals.forEach((v, i) => { if (!v) return; c.fillStyle = colour(v, i); const a = y(v), b = y(0); c.fillRect(i * st + .75, Math.min(a, b), Math.max(1, st - 1.5), Math.max(1, Math.abs(a - b))); });
    return y;
  };
  const ladder = side => (c, w, h) => {
    const b = M.ladder()[side].slice(0, 9), mx = d3.max(b, x => x[1]), st = h / 9;
    b.forEach(([, q], i) => { const l = Math.sqrt(q / mx) * w * .95; c.fillStyle = C.d; c.fillRect(0, i * st, w, st - 2); c.fillStyle = side === 'bids' ? '#c9c7c4' : C.g; c.fillRect(side === 'bids' ? w - l : 0, i * st, l, st - 2); });
  };
  const btc = () => M.G.asset === 'btc', by = (a, b) => () => btc() ? a : b;
  const vt = () => M.D().src !== 'tv', PX = () => vt() ? `VT Markets ${M.A().vt}, live candles` : by('TradingView, Binance BTCUSDT', 'TradingView, OANDA XAUUSD')(), CDC = by('Crypto.com BTC perpetual', 'Crypto.com gold perpetual'), TVQ = () => 'TradingView', DAY = by('TradingView, Binance BTCUSDT daily', 'TradingView, OANDA XAUUSD daily'), DER = by('TextToQuant, kai exchanges ka data, har ghante', 'TextToQuant, PAXG gold token perps, har ghante');
  const bars30 = () => B().length > 30, trades = () => M.D().trades.length > 0, book = () => !!M.D().book, day = () => M.strat().length > 60, usd = () => '$' + d3.format(',~r')(+M.step().toPrecision(3));

  const rec = () => btc() && M.G.rec, FL = () => rec() ? 'TextToQuant, 15 exchanges, har ghante aata hai' : PX(), upto = t => new Date(t * 1000).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }), till = a => a.length ? ` Data ${upto(a[a.length - 1].time + 300)} tak ka hai, live nahi.` : '', flow = () => rec() ? M.taker().length > 1 : bars30();

  return [
    ['candles', 'Candles', '1-minute candles. White matlab close upar, grey matlab close neeche.', PX, bars30, (c, w, h) => candles(c, ohlc(18), w, h)],
    ['heikin-ashi', 'Heikin Ashi', 'Averaged candles jo noise kam karke trend saaf dikhate hain.', PX, bars30, (c, w, h) => candles(c, M.heikin().slice(-18), w, h)],
    ['renko', 'Renko', () => `Har brick ${usd()} ka move hai. Time ka asar nahi, sirf price ka.`, PX, () => bars30() && M.renko().length > 1, (c, w, h) => {
      const a = M.renko().slice(-14), y = sc(a.flatMap(b => [b.high, b.low]), h), st = w / 14;
      a.forEach((b, i) => { c.fillStyle = b.close > b.open ? C.w : C.m; c.fillRect(i * st, y(b.high), st - 1, Math.max(2, y(b.low) - y(b.high) - 1)); }); }],
    ['range-bars', 'Range Bars', () => `Har bar ka high-low $${d3.format(',~r')(+(M.step() * 1.5).toPrecision(3))} hota hai. Zyada bars matlab zyada movement.`, PX, bars30, (c, w, h) => {
      const a = M.range().slice(-16), y = sc(a.flatMap(b => [b.high, b.low]), h), st = w / 16;
      a.forEach((b, i) => { const x = i * st + st / 2; c.fillStyle = b.close >= b.open ? C.w : C.g; c.fillRect(x - .75, y(b.high), 1.5, y(b.low) - y(b.high)); c.fillRect(x - 3, y(b.open) - .75, 3, 1.5); c.fillRect(x, y(b.close) - .75, 3, 1.5); }); }],
    ['vwap', 'VWAP', 'Pichle 5 ghante ka volume-weighted average price. Price upar ho to buyers ka control.', PX, bars30, (c, w, h) => {
      const p = B().slice(-60).map(b => b.c), v = M.vwap().slice(-60), y = sc([...p, ...v], h); curve(c, v, w, h, C.g, 1.5, y); dot(c, ...curve(c, p, w, h, C.w, 1.5, y).pop()); }],
    ['bollinger', 'Bollinger', '20-bar average ke aas-paas 2 standard deviation ka band.', PX, () => B().length > 80, (c, w, h) => {
      const b = M.boll().slice(-60), p = B().slice(-60).map(x => x.c), y = sc([...b.flatMap(x => [x.u, x.l]), ...p], h), x = xs(60, w);
      c.beginPath(); b.forEach((v, i) => c.lineTo(x(i), y(v.u))); [...b].reverse().forEach((v, i) => c.lineTo(x(59 - i), y(v.l))); c.fillStyle = '#ffffff12'; c.fill();
      curve(c, b.map(v => v.u), w, h, C.g, 1, y); curve(c, b.map(v => v.l), w, h, C.g, 1, y); dot(c, ...curve(c, p, w, h, C.w, 1.5, y).pop()); }],

    ['bid-ladder', 'Bid Ladder', 'Current price ke neeche har level par waiting buy orders.', CDC, book, ladder('bids')],
    ['ask-ladder', 'Ask Ladder', 'Current price ke upar har level par waiting sell orders.', CDC, book, ladder('asks')],
    ['spread', 'Spread', 'Best bid aur best ask ka gap, basis points me. Kam gap matlab sasti entry. Page khulne ke baad se record hota hai.', CDC, () => M.D().spread.length > 0, (c, w, h) => {
      const s = M.D().spread.slice(-50).map(x => x.v); text(c, s[s.length - 1].toFixed(2) + ' bp', w / 2, 7); if (s.length < 2) return;
      const y = sc(s, h - 18, 5); c.save(); c.translate(0, 16); dot(c, ...curve(c, s, w, h, C.w, 1.5, y).pop()); c.restore(); }],
    ['depth', 'Depth', 'Top 50 bid aur ask orders ka cumulative total. Unchi deewar matlab mazboot level.', CDC, book, (c, w, h) => {
      const { bids, asks } = M.cum(), mid = (bids[0][0] + asks[0][0]) / 2, sp = Math.min(mid - bids[bids.length - 1][0], asks[asks.length - 1][0] - mid), x = d3.scaleLinear([mid - sp, mid + sp], [0, w]), a1 = bids.filter(b => b[0] >= mid - sp), a2 = asks.filter(b => b[0] <= mid + sp), y = d3.scaleLinear([0, d3.max([...a1, ...a2], v => v[1])], [h, 3]);
      const st = a => { const o = []; let q = 0; for (const [p, s] of a) { o.push([x(p), y(q)], [x(p), y(s)]); q = s; } o.push([a === a1 ? 0 : w, y(q)]); return o; };
      const l = st(a1), r = st(a2); area(c, l, h, '#ffffff1f'); area(c, r, h, '#ffffff10'); line(c, l); line(c, r, C.g); }],
    ['order-flow', 'Order Flow', 'Haal ke trades me har price par kaun aage tha: buyers daayen, sellers baayen.', CDC, trades, (c, w, h) => {
      const all = M.flow(), a = all.slice(-9), mx = d3.max(a, x => Math.abs(x[1])) || 1, st = h / 9;
      d3.range(9).forEach(i => { const y = h - (i + 1) * st, v = a[i]?.[1] || 0; c.fillStyle = C.d; c.fillRect(0, y, w, st - 2); c.fillStyle = v > 0 ? C.w : C.m; const l = Math.abs(v) / mx * w * .46; c.fillRect(v > 0 ? w / 2 : w / 2 - l, y, l, st - 2); }); c.fillStyle = C.g; c.fillRect(w / 2 - .5, 0, 1, h); }],
    ['liquidity', 'Liquidity', 'Order book ka heatmap. Safed jagah par bade orders pade hain. Page khulne ke baad se bharta jaata hai.', CDC, () => M.D().liq.length > 0, (c, w, h) => {
      const H = M.heat(), n = Math.max(24, H.L.length), st = w / n, off = n - H.L.length, rh = h / H.n, y = p => h - (p - H.lo) / H.S * rh;
      for (const [i, j, q] of H.cells) { c.fillStyle = `rgba(244,242,239,${.06 + .74 * Math.min(1, q / H.mx)})`; c.fillRect((off + i) * st, h - (j + 1) * rh, st + .5, rh + .3); }
      line(c, H.L.map((l, i) => [(off + i + .5) * st, y(l.mid)]), C.p); }],

    ['trade-tape', 'Trade Tape', 'Har naya trade: buy ya sell, time, price aur size.', CDC, trades, (c, w, h) => {
      M.D().trades.slice(-6).reverse().forEach((t, i) => { const y = (i + .5) * h / 6, k = t.buy ? C.p : C.g; text(c, t.buy ? 'B' : 'S', 2, y, k, 10, 'left'); text(c, t.p.toFixed(btc() ? 0 : 1), w / 2 - 3, y, C.w, 10); text(c, t.q.toFixed(3), w - 1, y, k, 10, 'right'); }); }],
    ['volume-profile', 'Volume Profile', () => `Kis price par kitna volume hua, pichle 5 ghante. ${vt() || !btc() ? 'Volume tick count hai (price kitni baar hila), aur buy/sell' : 'Buy/sell'} ka batwara candle ke close se andaaza hai.`, PX, bars30, (c, w, h) => {
      const a = M.profile(), mx = d3.max(a, x => x.b + x.s), st = h / a.length;
      a.forEach((r, i) => { const y = h - (i + 1) * st, k = w * .94 / mx, th = Math.max(1, st - .6); c.fillStyle = C.p; c.fillRect(0, y, r.b * k, th); c.fillStyle = C.m; c.fillRect(r.b * k, y, r.s * k, th); });
      const y = h - (B()[B().length - 1].c - a[0].p) / (a.length * a.step) * h; c.setLineDash([2, 2]); line(c, [[0, y], [w, y]], C.w, 1); c.setLineDash([]); }],
    ['delta', 'Delta', () => rec() ? 'Har 5 minute ka asli buy volume minus sell volume, 15 exchanges ke perpetuals.' + till(M.D().flow) : 'Har minute ka buy volume minus sell volume, live. Ye andaaza hai, candle ke close ki jagah se nikala gaya.', FL, flow, (c, w, h) => bars(c, (rec() ? M.taker().map(x => x.v) : M.delta()).slice(-20), w, h, v => v > 0 ? C.p : C.m, true)],
    ['cumulative-delta', 'Cumulative Δ', () => rec() ? 'Asli Delta ka running total, 15 exchanges. Price chadhe par ye gire to move kamzor hai.' + till(M.D().flow) : 'Delta ka running total (andaaza). Price chadhe par ye gire to move kamzor hai.', FL, flow, (c, w, h) => {
      const v = (rec() ? M.taker().map(x => x.sum) : M.cvd()).slice(-70), y = sc(v, h), z = y(v[0]), pts = curve(c, v, w, h, C.g, 1.5, y); c.save(); c.beginPath(); c.rect(0, 0, w, z); c.clip(); line(c, pts, C.p, 1.75); c.restore(); c.setLineDash([2, 2]); line(c, [[0, z], [w, z]], C.m, 1); c.setLineDash([]); dot(c, ...pts.pop()); }],
    ['whale-prints', 'Whale Prints', () => rec() ? '$100,000 se bade trades, har 5 minute me. Upar buy, neeche sell.' + till(M.D().big) : 'Haal ke trades me se sabse bade. Bada circle matlab bada order.', () => rec() ? 'TextToQuant, 14 exchanges, har ghante aata hai' : CDC(), () => rec() ? M.D().big.length > 1 : trades(), (c, w, h) => {
      if (rec()) { bars(c, M.D().big.slice(-16).flatMap(x => [x.buy, -x.sell]), w, h, v => v > 0 ? C.p : C.g, true); return; }
      const a = M.whales().slice(-24), y = sc(a.map(x => x.p), h, 9), e = d3.extent(a, t => t.time), x = d3.scaleLinear(e[0] === e[1] ? [e[0] - 1, e[1] + 1] : e, [9, w - 9]), r = d3.scaleSqrt([0, d3.max(a, t => t.q)], [1.5, 10]); a.forEach(t => { c.globalAlpha = .8; dot(c, x(t.time), y(t.p), r(t.q), t.buy ? C.p : C.g); c.globalAlpha = 1; }); }],
    ['footprint', 'Footprint', 'Har time block me har price par sell × buy ka farq.', CDC, trades, (c, w, h) => {
      const a = M.foot().bars.slice(-8), ks = a.flatMap(b => [...b.lv.keys()]), lo = d3.min(ks), n = Math.max(6, d3.max(ks) - lo + 1), sw = w / 8, sh = h / n, off = 8 - a.length;
      a.forEach((b, i) => { for (const [k, v] of b.lv) { const d = (v.b - v.s) / (v.b + v.s); c.globalAlpha = .3 + .7 * Math.abs(d); c.fillStyle = d > 0 ? C.p : C.g; c.fillRect((i + off) * sw, h - (k - lo + 1) * sh, sw - 1, Math.max(1, sh - 1)); } }); c.globalAlpha = 1; }],

    ['funding', 'Funding', 'Perpetual ki fee, 8 ghante ke hisaab se. Plus me longs pay karte hain, minus me shorts.', DER, () => M.D().funding.length > 1, (c, w, h) => { const f = M.D().funding, v = f[f.length - 1].v; text(c, (v > 0 ? '+' : '') + v.toFixed(4) + '%', w / 2, 7, C.g); c.save(); c.translate(0, 18); bars(c, f.slice(-14).map(x => x.v), w, h - 18, x => x > 0 ? C.p : C.m, true); c.restore(); }],
    ['open-interest', 'Open Interest', 'Kitne contracts khule hain. Price ke saath dekho: dono badhein to trend me naya paisa aa raha hai.', by('TradingView, Binance BTCUSDT perpetual', 'TradingView, Binance XAUUSDT perpetual'), () => M.D().oi.length > 22 && bars30(), (c, w, h) => {
      const s = M.D().oi.slice(-22), lo = d3.min(s, b => b.c), hi = d3.max(s, b => b.c); bars(c, s.map(b => .3 + .55 * (b.c - lo) / (hi - lo || 1)), w, h, () => C.pd); curve(c, B().slice(-110).filter((_, i) => i % 5 === 4).map(b => b.c), w, h * .7, C.w, 1.5); }],
    ['liquidations', 'Liquidations', 'Zabardasti band hui positions, dollar me. Upar shorts, neeche longs.', DER, () => M.D().liqs.length > 1, (c, w, h) => { const z = v => Math.sign(v) * Math.sqrt(Math.abs(v)), s = M.D().liqs.slice(-24).flatMap(b => [z(b.short), z(-b.long)]); bars(c, s, w, h, v => v > 0 ? C.p : C.g, true); }],
    ['basis', 'Basis', 'Perpetual aur spot index ka farq, basis points me.', by('TradingView, Binance BTCUSDT premium', 'TradingView, Binance XAUUSDT premium'), () => M.D().basis.length > 30, (c, w, h) => { const s = M.D().basis.slice(-60).map(b => b.v), y = sc(s, h, 6), m = s.map((v, i) => d3.mean(s.slice(Math.max(0, i - 9), i + 1))); curve(c, m, w, h, C.pd, 1.5, y); curve(c, s, w, h, C.w, 1.5, y); }],
    ['options-skew', by('Options Skew', 'Vol Cone'), by('30-din options ki implied volatility: put, ATM aur call. Put ooncha ho to market girne se dar raha hai.', 'Gold ki asli volatility alag-alag period par: abhi, aur 1 saal ka sabse zyada aur sabse kam.'), by('TextToQuant, Deribit options, har ghante', 'TradingView, OANDA XAUUSD daily'), () => !!M.smile(), (c, w, h) => {
      const { s } = M.smile(), y = sc(s.flatMap(x => x[1]), h, 5); [...s].reverse().forEach(([, v], i) => curve(c, v, w, h, [C.m, C.g, C.p][i], 1.5, y).forEach(p => dot(c, ...p, 2, [C.m, C.g, C.p][i]))); }],
    ['iv-surface', by('IV Surface', 'Hourly Range'), by('ATM implied volatility ka 3D naksha: expiry, time aur unchai me IV.', 'Gold kis din, kis ghante me kitna hilta hai. Unchai matlab average hourly range. Time UTC me.'), by('TextToQuant, Deribit options, har ghante', 'TradingView, OANDA XAUUSD hourly'), () => !!M.surface(), (c, w, h, t) => {
      const f = M.surface().f, nx = 12, nz = 8, a = .75 + Math.sin(t * .35) * .35, ca = Math.cos(a), sa = Math.sin(a), P = d3.range(nz + 1).map(j => d3.range(nx + 1).map(i => { const x = i / nx - .5, z = j / nz - .5; return [w / 2 + (x * ca - z * sa) * w * .7, h * .68 + (x * sa + z * ca) * h * .32 - f(i / nx, j / nz) * h * .42]; }));
      P.forEach((r, j) => line(c, r, j < 4 ? C.p : C.g, .9)); d3.range(nx + 1).forEach(i => line(c, P.map(r => r[i]), C.m, .8)); }, 1],

    ['asset-graph', 'Asset Graph', 'Kaun se assets ek saath chalte hain, pichle 180 trading din. White line saath, peach line ulta. Moti line matlab strong rishta.', TVQ, () => !!M.graph(), (c, w, h, t) => {
      const { nodes, links } = M.graph(), r = d3.max(nodes, n => Math.hypot(n.x, n.y)) || 1, k = Math.min(w, h) / 2 / r * .94, a = t * .12, P = n => [w / 2 + (n.x * Math.cos(a) - n.y * Math.sin(a)) * k, h / 2 + (n.x * Math.sin(a) + n.y * Math.cos(a)) * k];
      links.forEach(l => line(c, [P(l.source), P(l.target)], l.v < 0 ? C.pd : C.m, .5 + 1.5 * Math.abs(l.v))); nodes.forEach(n => dot(c, ...P(n), 1.6 + Math.min(3, n.r * .4), n.name === M.A().home ? C.p : n.r > 4 ? C.w : C.g)); }, 1],
    ['volume-flow', 'Volume Flow', by('24 ghante ka BTC volume: kis exchange se kis currency me.', '24 ghante ka crypto gold volume: kis exchange par kaun sa gold product.'), TVQ, () => M.venues().length > 2, (c, w, h, t) => {
      const v = M.venues(), L = M.byVenue().slice(0, 6).map(x => x.name), R = [...new Set(v.map(x => x.quote))], mx = d3.max(v, x => x.v), y = (i, n) => n < 2 ? h / 2 : 5 + i * (h - 10) / (n - 1);
      v.forEach((f, n) => { const i = L.indexOf(f.name); if (i < 0) return; const a = y(i, L.length), b = y(R.indexOf(f.quote), R.length); c.beginPath(); c.moveTo(6, a); c.bezierCurveTo(w / 2, a, w / 2, b, w - 6, b); c.strokeStyle = C.m; c.lineWidth = .6 + 3 * f.v / mx; c.stroke(); const u = (t * .25 + n * .37) % 1, e = u * u * (3 - 2 * u); dot(c, 6 + u * (w - 12), a + (b - a) * e, 1.6, C.p); });
      L.forEach((_, i) => dot(c, 5, y(i, L.length), 3)); R.forEach((_, i) => dot(c, w - 5, y(i, R.length), 3)); }, 1],
    ['exchange-volume', 'Exchange Volume', by('Har exchange par 24 ghante ka BTC volume.', 'Har exchange par 24 ghante ka gold perp aur gold token volume.'), TVQ, () => M.byVenue().length > 2, (c, w, h, t) => {
      const a0 = M.byVenue(), n = a0.length, R = Math.min(w, h) / 2 - 3, mx = a0[0].v; a0.forEach((f, i) => { const a = i / n * TAU, q = Math.sqrt(f.v / mx), r = R * (.62 + .38 * q), x = w / 2 + Math.cos(a) * r, y = h / 2 + Math.sin(a) * r; line(c, [[w / 2 + Math.cos(a) * 13, h / 2 + Math.sin(a) * 13], [x, y]], C.m, 1); dot(c, x, y, 1.6 + 2.2 * q, C.g); const u = 1 - (t * .5 + i * .29) % 1; dot(c, w / 2 + Math.cos(a) * (13 + (r - 13) * u), h / 2 + Math.sin(a) * (13 + (r - 13) * u), 1.4, C.p); });
      c.beginPath(); c.arc(w / 2, h / 2, 10, 0, TAU); c.strokeStyle = C.w; c.lineWidth = 1.5; c.stroke(); text(c, '$', w / 2, h / 2 + .5, C.w, 11); }, 1],
    ['share', by('Dominance', 'Gold ETFs'), by('Poore crypto market me kis coin ka kitna hissa hai.', 'US gold ETFs me aaj ka dollar volume kis ETF me kitna hai.'), TVQ, () => M.share().length > 0, (c, w, h) => { const R = Math.min(w, h) / 2 - 1, arc = d3.arc().innerRadius(R * .64).outerRadius(R).padAngle(.05).context(c), s = M.share(); c.save(); c.translate(w / 2, h / 2); d3.pie().value(d => d[1]).sort(null)(s).forEach((a, i) => { c.beginPath(); arc(a); c.fillStyle = [C.w, C.p, C.g, '#737170', C.m, '#444446'][i]; c.fill(); }); c.restore(); text(c, s[0][1].toFixed(0) + '%', w / 2, h / 2 + .5); }],
    ['book-shape', 'Book Shape', () => rec() ? `${M.D().deep?.n || 'Kai'} bade order books ka total: price se kitni doori tak kitne dollar ke orders. Baayen buy, daayen sell. Door wale level kam se kam itne hain.${M.D().deep ? ` ${upto(M.D().deep.time)} ka data, live nahi.` : ''}` : 'Current price se kitni door kitne orders pade hain. Beech me price, baayen buy, daayen sell.', () => rec() ? 'TextToQuant, Binance, Bybit, OKX, Bitget, KuCoin' : CDC(), () => rec() ? !!M.D().deep : book(), (c, w, h) => {
      if (rec()) { const { bid, ask } = M.D().deep, mx = d3.max([...bid, ...ask]); bars(c, [...bid].reverse().concat(ask).map(v => v / mx), w, h, (v, i) => i < 8 ? '#c9c7c4' : C.pd); return; }
      const s = M.shape(), mx = d3.max(s, p => p.v) || 1; bars(c, s.map(p => Math.sqrt(p.v / mx) + .02), w, h, (v, i) => i === 11 ? C.p : i < 11 ? '#c9c7c4' : C.m); }],
    ['price-routes', 'Price Routes', by('USDT se BTC kharidne ka sabse sasta raasta: seedha, ya kisi coin ke through. Fees shamil nahi.', 'USDT se PAXG (gold token) kharidne ka sabse sasta raasta: seedha, ya BTC ke through. Fees shamil nahi.'), () => 'TradingView, Binance bid/ask', () => M.routes().length > 1, (c, w, h, t) => {
      const R = M.routes(), n = R.length; R.forEach((r, i) => { const y = h * (n < 2 ? .5 : .12 + .76 * i / (n - 1)), pts = [[9, h / 2], [w * .32, y], [w * .68, y], [w - 9, h / 2]]; line(c, pts, r.best ? C.p : C.m, r.best ? 1.75 : 1); const u = (t * .3 + i * .33) % 1 * 3, s = Math.min(2, Math.floor(u)), f = u - s; dot(c, pts[s][0] + (pts[s + 1][0] - pts[s][0]) * f, pts[s][1] + (pts[s + 1][1] - pts[s][1]) * f, 1.8, C.p); if (r.via !== 'Direct') { dot(c, w / 2, y, 4, C.w); dot(c, w / 2, y, 2.4, '#141416'); } });
      [9, w - 9].forEach(x => { dot(c, x, h / 2, 8); dot(c, x, h / 2, 3.5, '#141416'); }); }, 1],

    ['equity', 'Equity', () => `1 saal pehle ${btc() ? 'BTC' : 'Gold'} me $10,000 lagakar hold karte to account kaisa dikhta.`, DAY, day, (c, w, h) => { const e = M.equity(), y = sc(e, h), x = xs(e.length, w), p = e.map((v, i) => [x(i), y(v)]); area(c, p, h, '#ffffff1c'); line(c, p); dot(c, ...p.pop()); }],
    ['drawdown', 'Drawdown', 'Us hold wale account ka apne top se kitna neeche jaana, percent me.', DAY, day, (c, w, h) => { const v = M.drawdown(), y = d3.scaleLinear([d3.min(v), 0], [h - 3, 4]), x = xs(v.length, w), p = v.map((q, i) => [x(i), y(q)]); area(c, p, 4, '#ffffff14'); line(c, p, C.g, 1.25); }],
    ['volatility', 'Volatility', '20 din ki rolling volatility, saalana hisaab se.', DAY, day, (c, w, h) => { const v = M.rollVol().filter(x => x != null), x = xs(v.length, w), y = d3.scaleLinear([0, d3.max(v)], [h, 4]), p = v.map((q, i) => [x(i), y(q)]); p.forEach((q, i) => { if (i % 10 === 0) line(c, [q, [q[0], h]], C.m, 1); }); line(c, p); }],
    ['returns', 'Returns', 'Pichle 1 saal ke rozana returns ka distribution, normal curve ke saath.', DAY, day, (c, w, h) => {
      const { b, m, s, n, L } = HIST(), mx = d3.max(b, x => x.length), pk = n * (b[1].x1 - b[1].x0) / s / Math.sqrt(TAU), top = Math.max(mx, pk); bars(c, b.map(x => x.length / top), w, h * mx / top, v => v > .55 * mx / top ? '#c9c7c4' : C.m);
      line(c, d3.range(41).map(i => { const r = -L + i * L / 20; return [i / 40 * w, h - 2 - Math.exp(-((r - m) ** 2) / 2 / s / s) * pk / top * (h - 5)]; }), C.w, 1.25); }],
    ['correlation', 'Correlation', 'Kaun sa asset kis ke saath chalta hai, 180 trading din. +1 saath, −1 ulta.', TVQ, () => M.corr().names.length > 2, (c, w, h) => { const { m } = M.corr(), n = m.length, s = Math.min(w, h) / n, ox = (w - s * n) / 2; m.forEach((r, i) => r.forEach((v, j) => { c.globalAlpha = .12 + .88 * Math.abs(v); c.fillStyle = v < 0 ? C.p : C.w; c.fillRect(ox + j * s, i * s, s - 1.5, s - 1.5); })); c.globalAlpha = 1; }],
    ['monte-carlo', 'Monte Carlo', 'Agle 60 din ke 60 possible raaste, pichle 1 saal ke asli daily returns ko shuffle karke. Ye prediction nahi hai.', DAY, () => M.mc().length > 0, (c, w, h) => { const a = M.mc(), y = sc(a.flat(), h); a.slice(0, 26).forEach(p => curve(c, p, w, h, '#8b898766', .8, y)); curve(c, d3.range(61).map(i => d3.median(a, p => p[i])), w, h, C.p, 1.75, y); }],
  ].map(([id, name, about, source, ready, draw, moving]) => { const f = v => typeof v === 'function' ? v : () => v; return { id, name: f(name), about: f(about), source: f(source), ready, draw, moving }; });
})();
