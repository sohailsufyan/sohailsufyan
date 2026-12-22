// The 36 tiles: id, name, one-line meaning, and a small canvas drawing. draw(c, w, h, t): t is seconds, for the moving ones.
const C = { w: '#f4f2ef', g: '#8b8987', m: '#5b5a59', d: '#2c2c2e', p: '#f2b88d', pd: '#8c6a53' };
const TILES = (() => {
  const S = M.S, TAU = Math.PI * 2;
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
  const ohlc = n => S.bars.slice(-n).map(b => ({ open: b.o, high: b.h, low: b.l, close: b.c }));
  const text = (c, s, x, y, col = C.w, size = 11, al = 'center') => { c.fillStyle = col; c.font = `600 ${size}px ui-monospace,Menlo,monospace`; c.textAlign = al; c.textBaseline = 'middle'; c.fillText(s, x, y); };
  const bars = (c, vals, w, h, colour, zero = false) => {
    const y = d3.scaleLinear(zero ? [Math.min(0, d3.min(vals)), Math.max(0, d3.max(vals))] : [0, d3.max(vals)], [h - 2, 2]), st = w / vals.length;
    vals.forEach((v, i) => { if (!v) return; c.fillStyle = colour(v, i); const a = y(v), b = y(0); c.fillRect(i * st + .75, Math.min(a, b), Math.max(1, st - 1.5), Math.max(1, Math.abs(a - b))); });
    return y;
  };
  const ladder = side => (c, w, h) => {
    const b = M.book()[side].slice(0, 9), mx = d3.max(b, x => x[1]), st = h / 9;
    b.forEach(([, q], i) => { const l = q / mx * w * .95; c.fillStyle = C.d; c.fillRect(0, i * st, w, st - 2); c.fillStyle = side === 'bids' ? '#c9c7c4' : C.g; c.fillRect(side === 'bids' ? w - l : 0, i * st, l, st - 2); });
  };
  const surf = (() => { const K = d3.range(-6, 7).map(i => i * .05), D = [7, 14, 21, 30, 45, 60, 75, 90, 120]; return { K, D }; })();

  return [
    ['candles', 'Candles', '1-minute candles. White matlab close upar, grey matlab close neeche.', (c, w, h) => candles(c, ohlc(18), w, h)],
    ['heikin-ashi', 'Heikin Ashi', 'Averaged candles jo noise kam karke trend saaf dikhate hain.', (c, w, h) => candles(c, M.heikin().slice(-18), w, h)],
    ['renko', 'Renko', 'Har brick $80 ka move hai. Time ka asar nahi, sirf price ka.', (c, w, h) => {
      const a = M.renko().slice(-14), y = sc(a.flatMap(b => [b.high, b.low]), h), st = w / a.length;
      a.forEach((b, i) => { c.fillStyle = b.close > b.open ? C.w : C.m; c.fillRect(i * st, y(b.high), st - 1, Math.max(2, y(b.low) - y(b.high) - 1)); }); }],
    ['range-bars', 'Range Bars', 'Har bar ka high-low $120 hota hai. Zyada bars matlab zyada movement.', (c, w, h) => {
      const a = M.range().slice(-16), y = sc(a.flatMap(b => [b.high, b.low]), h), st = w / a.length;
      a.forEach((b, i) => { const x = i * st + st / 2; c.fillStyle = b.close >= b.open ? C.w : C.g; c.fillRect(x - .75, y(b.high), 1.5, y(b.low) - y(b.high)); c.fillRect(x - 3, y(b.open) - .75, 3, 1.5); c.fillRect(x, y(b.close) - .75, 3, 1.5); }); }],
    ['vwap', 'VWAP', 'Volume ke hisaab se average price. Price upar ho to buyers ka control.', (c, w, h) => {
      const p = S.bars.slice(-60).map(b => b.c), v = M.vwap().slice(-60), y = sc([...p, ...v], h); curve(c, v, w, h, C.g, 1.5, y); dot(c, ...curve(c, p, w, h, C.w, 1.5, y).pop()); }],
    ['bollinger', 'Bollinger', '20-bar average ke aas-paas 2 standard deviation ka band.', (c, w, h) => {
      const b = M.boll().slice(-60), p = S.bars.slice(-60).map(x => x.c), y = sc([...b.flatMap(x => [x.u, x.l]), ...p], h), x = xs(60, w);
      c.beginPath(); b.forEach((v, i) => c.lineTo(x(i), y(v.u))); [...b].reverse().forEach((v, i) => c.lineTo(x(59 - i), y(v.l))); c.fillStyle = '#ffffff12'; c.fill();
      curve(c, b.map(v => v.u), w, h, C.g, 1, y); curve(c, b.map(v => v.l), w, h, C.g, 1, y); dot(c, ...curve(c, p, w, h, C.w, 1.5, y).pop()); }],

    ['bid-ladder', 'Bid Ladder', 'Current price ke neeche har level par waiting buy orders.', ladder('bids')],
    ['ask-ladder', 'Ask Ladder', 'Current price ke upar har level par waiting sell orders.', ladder('asks')],
    ['spread', 'Spread', 'Best bid aur best ask ka gap, basis points me. Kam gap matlab sasti entry.', (c, w, h) => {
      const s = S.bars.slice(-50), y0 = sc(s.map(b => b.spread), h - 18), x = xs(50, w); text(c, s[49].spread.toFixed(1) + ' bp', w / 2, 7);
      line(c, s.map((b, i) => [x(i), 16 + y0(b.spread)])); line(c, s.map((b, i) => [x(i), 16 + y0(b.spread * .5 + d3.mean(s, q => q.spread) * .5) + 5]), C.m); }],
    ['depth', 'Depth', 'Bid aur ask orders ka cumulative total. Unchi deewar matlab mazboot level.', (c, w, h) => {
      const { bids, asks } = M.book(), cb = [...d3.cumsum(bids, d => d[1])], ca = [...d3.cumsum(asks, d => d[1])], y = d3.scaleLinear([0, Math.max(cb[23], ca[23])], [h, 3]), st = (w / 2 - 3) / 24;
      const step = (a, dir) => a.flatMap((v, i) => [[w / 2 + dir * (3 + i * st), y(v)], [w / 2 + dir * (3 + (i + 1) * st), y(v)]]);
      const l = step(cb, -1), r = step(ca, 1); area(c, l, h, '#ffffff1f'); area(c, r, h, '#ffffff10'); line(c, l); line(c, r, C.g); }],
    ['order-flow', 'Order Flow', 'Pichle 8 bars me har price par kaun aage tha: buyers daayen, sellers baayen.', (c, w, h) => {
      const a = M.flow().slice(-9), mx = d3.max(a, x => Math.abs(x[1])) || 1, st = h / 9;
      a.forEach(([, v], i) => { const y = h - (i + 1) * st; c.fillStyle = C.d; c.fillRect(0, y, w, st - 2); c.fillStyle = v > 0 ? C.w : C.m; const l = Math.abs(v) / mx * w * .46; c.fillRect(v > 0 ? w / 2 : w / 2 - l, y, l, st - 2); }); c.fillStyle = C.g; c.fillRect(w / 2 - .5, 0, 1, h); }],
    ['liquidity', 'Liquidity', 'Order book ka heatmap time ke saath. Safed jagah par bade orders pade hain.', (c, w, h) => {
      const L = S.liq.slice(-28), m = L.length, all = L.map(l => l.mid), mid = d3.mean(all), lo = Math.floor(Math.min(d3.min(all), mid - 160) / 40) * 40, hi = Math.max(d3.max(all), mid + 160) + 40, y = d3.scaleLinear([lo, hi], [h, 0]), st = w / m;
      L.forEach((l, i) => l.v.forEach(([p, s]) => { if (p < lo || p >= hi) return; c.fillStyle = `rgba(244,242,239,${Math.min(.8, .03 + ((s - 4) / 14) ** 2)})`; c.fillRect(i * st, y(p + 40), st + .5, y(p) - y(p + 40) + .5); }));
      line(c, L.map((l, i) => [i * st + st / 2, y(l.mid)])); }],

    ['trade-tape', 'Trade Tape', 'Har naya trade: B buy, S sell, phir price aur size.', (c, w, h) => {
      S.trades.slice(-6).reverse().forEach((t, i) => { const y = (i + .5) * h / 6, k = t.buy ? C.p : C.g; text(c, t.buy ? 'B' : 'S', 2, y, k, 10, 'left'); text(c, t.p.toFixed(0), w / 2, y, C.w, 10); text(c, t.q.toFixed(2), w - 1, y, k, 10, 'right'); }); }],
    ['volume-profile', 'Volume Profile', 'Kis price par kitna volume hua. Sabse lambi row point of control hai.', (c, w, h) => {
      const a = M.profile(), mx = d3.max(a, x => x.b + x.s), st = h / a.length;
      a.forEach((r, i) => { const y = h - (i + 1) * st, k = w * .94 / mx, th = Math.max(1, st - .6); c.fillStyle = C.p; c.fillRect(0, y, r.b * k, th); c.fillStyle = C.m; c.fillRect(r.b * k, y, r.s * k, th); });
      const y = h - (S.price - a[0].p) / (a.length * 40) * h; c.setLineDash([2, 2]); line(c, [[0, y], [w, y]], C.w, 1); c.setLineDash([]); }],
    ['delta', 'Delta', 'Har bar me buy volume minus sell volume.', (c, w, h) => bars(c, S.bars.slice(-20).map(b => b.buy - b.sell), w, h, v => v > 0 ? C.p : C.m, true)],
    ['cumulative-delta', 'Cumulative Δ', 'Delta ka running total. Price chadhe par ye gire to move kamzor hai.', (c, w, h) => {
      const v = M.cvd().slice(-70), y = sc(v, h), z = y(v[0]), pts = curve(c, v, w, h, C.g, 1.5, y); c.save(); c.beginPath(); c.rect(0, 0, w, z); c.clip(); line(c, pts, C.p, 1.75); c.restore(); c.setLineDash([2, 2]); line(c, [[0, z], [w, z]], C.m, 1); c.setLineDash([]); dot(c, ...pts.pop()); }],
    ['whale-prints', 'Whale Prints', '2.2 BTC se bade trades. Bada circle matlab bada order.', (c, w, h) => {
      const a = S.whales.slice(-18), y = sc(a.map(x => x.p), h, 9), x = d3.scaleLinear(d3.extent(a, t => t.time), [8, w - 8]); a.forEach(t => { c.globalAlpha = .8; dot(c, x(t.time), y(t.p), Math.min(10, 1.5 + (t.q - 2) * 1.4), t.buy ? C.p : C.m); c.globalAlpha = 1; }); }],
    ['footprint', 'Footprint', 'Candle ke andar har price par buyers aur sellers ka farq.', (c, w, h) => {
      const a = S.bars.slice(-8), ks = a.flatMap(b => [...b.lv.keys()]), lo = d3.min(ks), n = (d3.max(ks) - lo) / M.LVL + 1, sw = w / 8, sh = h / n;
      a.forEach((b, i) => { for (const [k, v] of b.lv) { const d = (v.b - v.s) / (v.b + v.s); c.globalAlpha = .3 + .7 * Math.abs(d); c.fillStyle = d > 0 ? C.p : C.g; c.fillRect(i * sw, h - ((k - lo) / M.LVL + 1) * sh, sw - 1, Math.max(1, sh - 1)); } }); c.globalAlpha = 1; }],

    ['funding', 'Funding', 'Perpetual ki 8-ghante wali fee. Plus me longs pay karte hain, minus me shorts.', (c, w, h) => { const f = M.funding, v = f[f.length - 1]; text(c, (v > 0 ? '+' : '') + v.toFixed(3) + '%', w / 2, 7, C.g); c.save(); c.translate(0, 18); bars(c, f.slice(-14), w, h - 18, x => x > 0 ? C.p : C.m, true); c.restore(); }],
    ['open-interest', 'Open Interest', 'Kitne contracts khule hain. Price ke saath dekho: dono badhein to trend me naya paisa aa raha hai.', (c, w, h) => {
      const s = S.bars.slice(-22), lo = d3.min(s, b => b.oi), hi = d3.max(s, b => b.oi); bars(c, s.map(b => .3 + .55 * (b.oi - lo) / (hi - lo || 1)), w, h, () => C.pd); curve(c, s.map(b => b.c), w, h * .7, C.w, 1.5); }],
    ['liquidations', 'Liquidations', 'Zabardasti band hui positions. Upar shorts, neeche longs.', (c, w, h) => { const s = S.bars.slice(-70); bars(c, s.map(b => b.shortLiq - b.longLiq), w, h, v => v > 0 ? C.p : C.g, true); }],
    ['basis', 'Basis', 'Futures aur spot ka farq, basis points me.', (c, w, h) => { const s = S.bars.slice(-60).map(b => b.basis), y = sc([...s, 6], h, 6); line(c, [[0, y(6)], [w, y(6)]], C.d, 1); curve(c, s.map((v, i) => d3.mean(s.slice(Math.max(0, i - 9), i + 1))), w, h, C.pd, 1.5, y); curve(c, s, w, h, C.w, 1.5, y); }],
    ['options-skew', 'Options Skew', 'Alag strikes ki implied volatility, teen expiry ke liye. Baayi taraf puts.', (c, w, h) => {
      const K = d3.range(-12, 13).map(i => i * .02), set = [7, 30, 90].map(D => K.map(k => M.iv(k, D))), y = sc(set.flat(), h); set.forEach((s, i) => { const p = curve(c, s, w, h, [C.w, C.p, C.m][i], 1.5, y); for (let j = 0; j < 25; j += 8) dot(c, ...p[j], 1.8, [C.w, C.p, C.m][i]); }); }],
    ['iv-surface', 'IV Surface', 'Implied volatility ka 3D naksha: strike, expiry aur unchai me IV.', (c, w, h, t) => {
      const { K, D } = surf, a = .75 + Math.sin(t * .35) * .35, ca = Math.cos(a), sa = Math.sin(a), P = D.map((d, j) => K.map((k, i) => { const x = i / 12 - .5, z = j / 8 - .5; return [w / 2 + (x * ca - z * sa) * w * .72, h * .7 + (x * sa + z * ca) * h * .32 - (M.iv(k, d, t) - 46) * h * .010]; }));
      P.forEach((r, j) => line(c, r, j < 4 ? C.p : C.g, .9)); K.forEach((_, i) => line(c, P.map(r => r[i]), C.m, .8)); }, 1],

    ['wallet-graph', 'Wallet Graph', 'Wallets ke beech transfers. Bada dot matlab zyada connections.', (c, w, h, t) => {
      const { nodes, links } = M.wallets, r = d3.max(nodes, n => Math.hypot(n.x, n.y)), k = Math.min(w, h) / 2 / r * .94, a = t * .12, P = n => [w / 2 + (n.x * Math.cos(a) - n.y * Math.sin(a)) * k, h / 2 + (n.x * Math.sin(a) + n.y * Math.cos(a)) * k];
      links.forEach(l => line(c, [P(l.source), P(l.target)], C.m, .6)); nodes.forEach(n => dot(c, ...P(n), 1 + Math.min(3, n.r * .35), n.r > 5 ? C.w : C.g)); }, 1],
    ['token-flow', 'Token Flow', 'Token kahan se kahan ja rahe hain. Moti line matlab bada flow.', (c, w, h, t) => {
      const y = i => 5 + i * (h - 10) / 4; M.tokenFlow.forEach((f, n) => { if (f.value < 22) return; const a = y(M.flowFrom.indexOf(f.source)), b = y(M.flowTo.indexOf(f.target)); c.beginPath(); c.moveTo(6, a); c.bezierCurveTo(w / 2, a, w / 2, b, w - 6, b); c.strokeStyle = C.m; c.lineWidth = .5 + f.value / 50; c.stroke(); const u = (t * .25 + n * .37) % 1, e = u * u * (3 - 2 * u); dot(c, 6 + u * (w - 12), a + (b - a) * e, 1.6, C.p); });
      d3.range(5).forEach(i => { dot(c, 5, y(i), 3); dot(c, w - 5, y(i), 3); }); }, 1],
    ['inflows', 'Inflows', 'Exchanges me aane wala BTC. Zyada inflow aksar selling ka ishara hota hai.', (c, w, h, t) => {
      const R = Math.min(w, h) / 2 - 3, mx = d3.max(M.inflows, x => x.v); M.inflows.forEach((f, i) => { const a = i / 12 * TAU, r = R * (.62 + .38 * f.v / mx), x = w / 2 + Math.cos(a) * r, y = h / 2 + Math.sin(a) * r; line(c, [[w / 2 + Math.cos(a) * 13, h / 2 + Math.sin(a) * 13], [x, y]], C.m, 1); dot(c, x, y, 1.6 + 1.8 * f.v / mx, C.g); const u = 1 - (t * .5 + i * .29) % 1; dot(c, w / 2 + Math.cos(a) * (13 + (r - 13) * u), h / 2 + Math.sin(a) * (13 + (r - 13) * u), 1.4, C.p); });
      c.beginPath(); c.arc(w / 2, h / 2, 10, 0, TAU); c.strokeStyle = C.w; c.lineWidth = 1.5; c.stroke(); text(c, '$', w / 2, h / 2 + .5, C.w, 11); }, 1],
    ['holders', 'Holders', 'Supply kis ke paas hai.', (c, w, h) => { const R = Math.min(w, h) / 2 - 1, arc = d3.arc().innerRadius(R * .64).outerRadius(R).padAngle(.05).context(c); c.save(); c.translate(w / 2, h / 2); d3.pie().value(d => d[1]).sort(null)(M.holders).forEach((a, i) => { c.beginPath(); arc(a); c.fillStyle = [C.w, C.g, '#737170', C.m, '#444446'][i]; c.fill(); }); c.restore(); text(c, M.holders[0][1] + '%', w / 2, h / 2 + .5); }],
    ['pool-depth', 'Pool Depth', 'DEX pool me har price ke paas kitni liquidity hai.', (c, w, h) => bars(c, M.pool.map(p => p.v), w, h, (v, i) => i === 12 ? C.p : Math.abs(i - 12) < 5 ? '#c9c7c4' : C.m)],
    ['swap-routes', 'Swap Routes', 'Ek swap teen raaston me kaise banta hai, best price ke liye.', (c, w, h, t) => {
      const y = [h * .14, h / 2, h * .86]; M.routes.forEach((r, i) => { const pts = [[9, h / 2], [w * .36, y[i]], [w * .64, y[i]], [w - 9, h / 2]]; line(c, pts, i ? C.m : C.g, i ? 1 : 1.75); const u = (t * .3 + i * .33) % 1 * 3, s = Math.min(2, Math.floor(u)), f = u - s; dot(c, pts[s][0] + (pts[s + 1][0] - pts[s][0]) * f, pts[s][1] + (pts[s + 1][1] - pts[s][1]) * f, 1.8, C.p); [1, 2].forEach(k => { dot(c, ...pts[k], 4, C.w); dot(c, ...pts[k], 2.4, '#141416'); }); });
      [9, w - 9].forEach(x => { dot(c, x, h / 2, 8); dot(c, x, h / 2, 3.5, '#141416'); }); }, 1],

    ['equity', 'Equity', 'Sample strategy ka account: 10,000 se shuru, 250 trading din.', (c, w, h) => { const y = sc(M.equity, h), x = xs(M.equity.length, w), p = M.equity.map((v, i) => [x(i), y(v)]); area(c, p, h, '#ffffff1c'); line(c, p); dot(c, ...p.pop()); }],
    ['drawdown', 'Drawdown', 'Apne top se account kitna neeche gaya, percent me.', (c, w, h) => { const y = d3.scaleLinear([d3.min(M.drawdown), 0], [h - 3, 4]), x = xs(M.drawdown.length, w), p = M.drawdown.map((v, i) => [x(i), y(v)]); area(c, p, 4, '#ffffff14'); line(c, p, C.g, 1.25); }],
    ['volatility', 'Volatility', '20 din ki rolling volatility, saalana hisaab se.', (c, w, h) => { const v = M.rollVol.filter(x => x != null), x = xs(v.length, w), y = d3.scaleLinear([0, d3.max(v)], [h, 4]), p = v.map((q, i) => [x(i), y(q)]); p.forEach((q, i) => { if (i % 8 === 0) line(c, [q, [q[0], h]], C.m, 1); }); line(c, p); }],
    ['returns', 'Returns', 'Rozana returns ka distribution, normal curve ke saath.', (c, w, h) => {
      const b = d3.bin().domain([-.04, .04]).thresholds(20)(M.strat), mx = d3.max(b, x => x.length), s = d3.deviation(M.strat), m = d3.mean(M.strat), pk = 250 * (b[1].x1 - b[1].x0) / s / Math.sqrt(TAU), top = Math.max(mx, pk); bars(c, b.map(x => x.length / top), w, h * mx / top, v => v > .55 ? '#c9c7c4' : C.m);
      line(c, d3.range(41).map(i => { const r = -.04 + i * .002; return [i / 40 * w, h - 2 - Math.exp(-((r - m) ** 2) / 2 / s / s) * pk / top * (h - 5)]; }), C.w, 1.25); }],
    ['correlation', 'Correlation', 'Kaun sa asset kis ke saath chalta hai. +1 saath, −1 ulta.', (c, w, h) => { const s = Math.min(w, h) / 8, ox = (w - s * 8) / 2; M.corr.forEach((r, i) => r.forEach((v, j) => { c.globalAlpha = .12 + .88 * Math.abs(v); c.fillStyle = v < 0 ? C.p : C.w; c.fillRect(ox + j * s, i * s, s - 1.5, s - 1.5); })); c.globalAlpha = 1; }],
    ['monte-carlo', 'Monte Carlo', '60 possible raaste, strategy ke apne returns ko shuffle karke.', (c, w, h) => { const y = sc(M.mc.flat(), h); M.mc.slice(0, 26).forEach(p => curve(c, p, w, h, '#8b898766', .8, y)); curve(c, d3.range(61).map(i => d3.median(M.mc, p => p[i])), w, h, C.p, 1.75, y); }],
  ].map(([id, name, about, draw, moving]) => ({ id, name, about, draw, moving }));
})();
