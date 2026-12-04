# Strategy Ideas – notes (abhi build NAHI karna, jab bolenge tab)

---

## Idea 1: Daily Candle Open Zone (Power of 3 / AMD) – H1 entry  ⭐ user ko pasand

**Status: BUILT – GoldSwingBreakoutEA v1.02 (engine "PO3", InpUsePO3).**

Screenshots: `img/daily_po3_buy.png`, `img/daily_po3_sell.png`

### Concept
Daily candle teen hisso me banti hai:
1. **Accumulation** – din ke open ke paas sideways
2. **Manipulation** – open ke ULTE taraf jhootha move (wick banata hai, stops lete hai)
3. **Distribution** – asli move, din ke close / high (ya low) tak

Bullish din ka **low** aksar **open ke neeche** banta hai (lower wick),
bearish din ka **high** aksar **open ke upar** banta hai (upper wick).
Isliye entry wahi lena jahan din ki wick banti hai.

### BUY (bullish daily bias) – image 1
- Zone = **Daily Open se neeche** (Open → Low ke beech, "Buy Here" green box)
- H1 par price open ke neeche aaye (manipulation / stop hunt)
- Wahan **neeche se reversal confirm** ho → BUY
- Target: daily close area → daily high (pichle din ka high / range high)

### SELL (bearish daily bias) – image 2
- Zone = **Daily Open se upar** (Open → High ke beech, "Sell Here" red box)
- H1 par price open ke upar jaaye (jhootha pump)
- Upar **reversal confirm** ho → SELL
- Target: daily close area → daily low

### Build karte waqt decide / add karna hai (proposal)
1. **Daily bias kaise:** H4 + D1 market structure (HH/HL = buy din, LH/LL = sell din) –
   v1.01 wala structure code reuse; option: pichle din ka close / D1 EMA
2. **Daily open:** broker server midnight (Vantage) ya New York 00:00 / 17:00 – input
3. **Zone depth:** open se kitna door tak entry (e.g. 0.3–1.5 × D1 ATR ka hissa), bahut gehra gaya to bias cancel
4. **Confirmation (H1/M15):** zone me CHoCH (LH/LL ke baad HH/HL), ya sweep of
   previous H1 low + bullish engulfing / close back above, ya pichle din ke low ka sweep
5. **Time filter:** London / New York open (manipulation aksar Asia ke baad hoti hai)
6. **Ek din me max 1–2 trade per direction**
7. **Exit:** user rule – sirf profit me: partial at daily open wapas, BE, trailing; target daily high/low
8. **Recovery:** zone fail ho (H1 close zone ke neeche + structure tootey) → swing EA wala
   fast recovery (hedge 70%, hedge DCA, trend bank, cycle exit) reuse
9. **Alag magic** (e.g. 7007 / 7008), apne chart par; Recovery Manager me watch list se bahar
10. Chart par daily Open / High / Low lines + Buy/Sell zone box draw

Option: isko alag EA banana ya GoldSwingBreakoutEA me 3rd engine ("Daily PO3") ke roop me add karna.

---

## Idea 2: Liquidity Sweep + MSS + Order Block (ICT) – 3m / 5m, London & New York session

**Status: NOTE ONLY – build jab bolenge.** Screenshot: `img/liquidity_sweep_mss_ob_3m.png` (XAUUSD 3m, London)

### User ka use-case (important)
Ye screenshot **RETEST entry**, **CONTINUATION entry** aur **support se BOUNCE** ke liye hai:
- **Retest:** breakout / MSS ke baad price wapas toote level ya Order Block (support) par aaye →
  wahan chhota sweep (support ke thoda neeche wick) + M3/M5 par bullish MSS → BUY. Bearish me mirror (resistance retest).
- **Continuation:** trend chalte waqt har naya bullish OB / pullback low support banta hai
  ("bullish arrays respected") → har respect par add-on entry.
- **Support bounce:** support / demand zone par liquidity sweep + MSS = bounce confirmation.
- Isse **GoldSwingBreakoutEA ke RT (retest) aur CT (continuation) entries** ko sharpen kiya ja sakta hai:
  abhi RT = price level ke 0.3 ATR andar aaye to entry; future me = level/OB par M3/M5 sweep + MSS confirm ke baad entry
  (option: swing EA me upgrade ya alag scalper engine).

### Chart me kya hai
1. **Liquidity mark karo:**
   - **Buy Side Liquidity (BSL)** = pichle high / equal highs ke upar (buy stops)
   - **Sell Side Liquidity (SSL)** = pichle low / equal lows ke neeche (sell stops)
2. **Sweep:** price SSL ke neeche wick maarta hai (stops lekar wapas aata hai) – "U" curve wala hissa
3. **MSS (Market Structure Shift):** sweep ke baad strong (displacement) candle pichle
   lower high ke upar CLOSE karti hai → trend palta (yellow MSS line)
4. **Entry:** wapas **bullish Order Block** me retrace – OB = displacement se pehle ki aakhri
   down candle (pink box = OB, "OB High" pe limit buy)
5. **Bullish arrays respected:** upar jaate waqt har naye OB (OB Open, OB MT = 50% mean
   threshold, MB = mitigation block, IOFED) par price respect karta hai → continuation / add-on entries
6. **Target / draw on liquidity:** opposite side ki liquidity – pichla high (BSL, aankh wala nishaan)
7. SELL = mirror (BSL sweep → bearish MSS → bearish OB → target SSL)

### Build karte waqt (proposal)
- TF: M3 / M5 entry, bias H1/H4 structure (v1.01 wala HH/HL code) + optional PO3 daily bias
- Session window: London (approx 10–13 server) aur New York (15–18 server)
- Liquidity = last N swing highs/lows (fractal) + equal highs/lows (tolerance $0.3–0.5)
- Sweep = wick beyond liquidity, close wapas andar
- MSS = sweep ke baad body close last minor swing high ke upar, displacement candle >= 1.2 x ATR (FVG ho to bonus)
- OB = MSS se pehle ki aakhri opposite candle; entry OB High / 50% (MT) par limit ya touch + M1 confirm
- Continuation: har naye bullish OB par add-on (max N), sirf jab pehli trade BE par ho
- Exit: target BSL, partial, BE, trailing (sirf profit me); fail (OB ke neeche close / sweep low toota) → fast recovery hedge
- Alag magic, ek trade per sweep

---

## Idea 3: Order Flow (Bullish / Bearish / Neutral) – PD Arrays: FVG, IFVG, CISD / OB

**Status: NOTE ONLY – build jab bolenge.** Screenshots: `img/order_flow_bullish.png`, `img/order_flow_bearish.png`
(retest / continuation entries ke liye – Idea 2 ke saath)

### Bullish order flow
- Price **bullish PD arrays** (FVG, OB, IFVG) ko baar-baar respect karta hai (wahan se bounce)
- Price **displacement** (bade body wale candles) ke saath swing highs todta rehta hai (HH / HL)
- Sequence (image): sell-side sweep (pichla low) → **IFVG** (bearish FVG jisse price ne upar close karke
  tod diya = ab support) → **CISD / OB** (change in state of delivery: last down-candle series ka open
  upar close se toota) → displacement me naye **FVG** banate hue upar → har FVG / OB retest par continuation

### Bearish order flow (mirror)
- Price bearish PD arrays respect karta hai, displacement ke saath swing lows todta hai
- Sequence: buy-side sweep (pichla high) → **CISD / OB** neeche → displacement me **FVG** → retrace FVG / OB
  me (resistance) → aur neeche

### Neutral order flow
- Dono taraf ke arrays fail / respect mixed → range → trade nahi (ya sirf range edges) – chop filter idea se juda

### Definitions (build ke liye)
- **FVG (bullish):** 3 candles: candle1 high < candle3 low → gap = [c1 high, c3 low]. Bearish: c1 low > c3 high
- **IFVG:** FVG jisme price ne opposite side close kar diya → role flip (bearish FVG → support)
- **CISD:** last opposite-colour candle(s) ka OPEN body close se toota → delivery change (MSS ka fast version)
- **OB:** displacement se pehle ki aakhri opposite candle (High/Open/50% entry)
- **Displacement:** body >= 1.2–1.5 x ATR, chhoti wicks, FVG chhodta hai

### Build proposal
- Order flow state = structure (HH/HL v1.01) + last N PD arrays respected / failed → BULL / BEAR / NEUTRAL
- Entry: bullish flow me price latest bullish FVG / OB / IFVG me aaye + M1/M3 rejection → BUY (continuation / retest)
- NEUTRAL me koi naya trade / hedge nahi
- Chart par FVG / IFVG / OB boxes + CISD line draw

---

## Idea 4: Trend Break + Pullback + Multiple Wick Rejections

**Status: NOTE ONLY – build jab bolenge.** Screenshot: `img/trendbreak_pullback_wicks.png`
(reversal ke baad retest / continuation entries – Idea 2 / 3 ke saath)

### Rules
1. **Wait for a trend break** – downtrend line (ya LH/LL structure) price ne tod di (close upar).
   Uptrend me trendline / HL toote to sell side.
2. **Wait for a pullback** – break ke baad price wapas toote level / pichle swing ki taraf aaye.
3. **Enter on multiple wick rejections** – us level par 2–3 candles ki lambi wicks (neeche ki taraf buy me)
   = level hold ho raha hai → entry. Har naye step (higher low) par yahi pattern repeat → continuation entries.

### Build proposal
- Trend break = trendline (last 2–3 swing highs ko jodne wali line) ke upar close **ya** structure CHoCH (v1.01 code)
- Pullback level = break wala level / last swing high (ab support)
- Wick rejection = level ke ±(0.2 x ATR) zone me candle ki lower wick >= 50% of range aur close zone ke upar;
  **min 2–3 aisi candles** (InpMinWicks) → BUY
- TF: H1 / M15 setup, M5 / M1 wicks (input)
- Har naye higher-low step par same check → add-on (max N, pehla trade BE par ho)
- Exits / recovery: swing EA jaise (profit only, fail → hedge)
- Ye swing EA ke RT entry ka simple confirmation ban sakta hai: retest + 2–3 wick rejections

---

## Idea 5: Trendline Break → Failed Retest (Lower High) → Break of Low → Volume Sell

**Status: NOTE ONLY – build jab bolenge.** Screenshot: `img/trendline_retest_volume_sell.jpg`
(reversal / top pattern; BUY = mirror at the bottom)

### Steps (SELL)
1. Uptrend trendline (HL ko jodne wali line) – price ne trendline **tod di** (close neeche)
   → **breakout & new low level** banta hai (horizontal line)
2. Price wapas upar **trendline ka retest** karta hai aur **pichla high nahi tod pata** → Lower High (LH)
3. Price **pichla low (new low level) tod deta hai** → structure LL (bearish CHoCH / BOS)
4. Low ke paas thoda consolidation; **strong volume** aata hai lekin price upar push nahi kar pata
   (volume spike + chhota / bearish candle = absorption) → **SELL entry** – bade bearish candle ke saath neeche
5. BUY mirror: downtrend line break → retest fail to make lower low (HL) → break previous high → volume spike → BUY

### Build proposal
- Trendline = last 2–3 swing lows (uptrend) ko jodne wali line (v1.01 pivots se); break = close line ke neeche
- Retest = price line / break level tak wapas aaye, high pichle swing high se neeche (LH)
- Confirmation = close previous low ke neeche (structure DOWN – v1.01 code)
- **Volume filter:** tick volume >= 1.5–2 x average (20) **aur** candle body chhoti / bearish ya next candle bearish
  → "volume aaya par price push nahi hua" (gold CFD par tick volume)
- Entry: break-low ke retest par / volume candle ke baad bearish close par
- Exits / recovery: swing EA jaise (profit only, fail → hedge)
- Idea 4 (trend break + pullback + wicks) ka hi structured version + volume confirmation

---

## Idea 6: Pullback After Breakout (Resistance → Demand, pin-bar entry)

**Status: NOTE ONLY – build jab bolenge.** Screenshot: `img/pullback_after_breakout_demand.png`
(swing EA ke RT / retest entry ka seedha upgrade)

### Steps (BUY)
1. Price **resistance** ke neeche range (multiple touches) → strong candle se resistance **breakout**
2. Breakout ka base (resistance ke neeche wala consolidation) = **DEMAND zone**
3. Price upar jaata hai (naya high), phir **pullback** wapas resistance / demand tak
4. Demand me **rejection candle** – lambi lower wick (pin bar / hammer), close resistance level ke paas ya upar
   → **ENTRY** (agla bullish candle confirm)
5. **Initial target** = breakout ke baad wala high (dotted line), phir trailing
6. Stop-loss area = demand ke neeche → hamare system me SL nahi: demand ke neeche H1 close = **fail → hedge recovery**
7. SELL mirror: support break → supply zone → pullback → upper-wick rejection → SELL

### Build proposal (swing EA RT upgrade)
- Demand zone = breakout level (range high) se breakout candle ke base / range ke andar last consolidation low tak
  (ya level − 0.5 x ATR)
- Entry = price zone me aaye + **rejection candle** (M15/H1): lower wick >= 50–60% of range, close zone ke upar
  (Idea 4 ke "multiple wicks" ke saath: 1 strong pin bar **ya** 2–3 wick rejections)
- Initial target = post-breakout high → partial wahan, baaki trailing (abhi partial ATR based hai → option: high par partial)
- Fail = demand ke neeche close → existing fast recovery

---

## Idea 7: Reference library – ICT / SMC / price action (15 screenshots, `img/ref/`)

**Status: NOTE ONLY – build jab bolenge.** Ye sab retest / continuation / reversal entries ke confirmation hain.

| # | File | Kya sikhata hai | EA me kaise use |
|---|---|---|---|
| 01 | `01_high_prob_order_block.png` | **High-probability OB** = liquidity lene (sweep) ke baad bana OB jo **FVG** chhodta hai | OB valid tabhi jab: pehle sweep + displacement candle FVG ke saath |
| 02 | `02_bullish_ob_retest_types.jpg` | BOS ke baad demand retest ke 3 tareeke: **continuation channel**, **consolidation** (range ka low sweep), **BSL / PDL** sweep karke demand me | Demand me aane se pehle chhota range / channel ka liquidity sweep = strong retest |
| 03 | `03_entry_types.jpg` | 3 entries: **pending limit** zone par, **candle confirmation** (engulfing), **pullback structure** (chhota BOS ke baad naya mini zone) | Input: entry mode = Limit / Engulfing / Mini-BOS |
| 04 | `04_double_bottom_manipulation.jpg` | **Double bottom → neeche sweep (manipulation) → resistance break → bullish OB → resistance ab support → retest entry** | Reversal model: equal lows sweep + MSS + OB retest |
| 05 | `05_head_shoulders_exit.jpg` | H&S: head par dark-cloud, right shoulder par bearish engulfing, **neckline toote → longs exit** | Exit / fail signal: neckline (HL line) break = recovery / trailing tight |
| 06 | `06_pin_bar_strength.jpg` | Pin bar ki taakat: body ek end par, opposite wick na ho = **strongest**; dono taraf wick = indecisive | Pin score: wick >= 2x body, body upper 30% me (buy), opposite wick <= 10% |
| 07 | `07_bearish_candlesticks.jpg` | Bearish patterns: abandoned baby, evening star, gravestone doji, tweezer top, shooting star, falling three, bearish engulf, marubozu, separating / meeting lines, three black crows, hanging man | Candle-confirmation library (buy = mirror) |
| 08 | `08_bullish_buy_entries_uptrend.jpg` | Uptrend buy entries: **structure retest** (BOS level), **Fibonacci retest 0.5–0.618**, **demand retest**, **breaker block retest** | RT ke 4 zone types; fib 0.5–0.618 of last impulse |
| 09 | `09_broadening_diamond_wedge.jpg` | Broadening bottom/top, diamond top/bottom, ascending / descending broadening wedge – breakout direction | Pattern filter (later, complex) |
| 10 | `10_institutional_pa_cheatsheet.jpg` | **Quasimodo (QM / QML)**, QM late retest, re-entry, ignored QM, 2R/2S fakeout, flag limit, MPL stop hunt, fakeout V1–V3, compression, 3 drive, can-can | QM = H, HH, L, LL → entry at QML (left shoulder level) retest |
| 11 | `11_five_pillars.png` | 5 pillars: structure → HTF trend → setup (FVG / OB / sweep) → risk → patience; example: FVG me bullish rejection, RR 1:3 | Overall entry checklist (D1 bias → H1/M15 setup → M5 trigger) |
| 12 | `12_chart_patterns_cheatsheet.png` | Double top/bottom, (inverse) H&S, wedges, flags, triangles, pennants, rectangles – entry / stop / target | Target = pattern height projection |
| 13 | `13_internal_ssl_fvg.png` | Dealing range ke andar sab **internal**; internal sell-side liquidity sweep hoke **FVG** me entry | IRL sweep + FVG touch = continuation buy |
| 14 | `14_irl_to_erl.png` | **IRL → ERL**: price internal liquidity (FVG) se external liquidity (swing high/low) ki taraf jaata hai | Entry IRL (FVG) par, target ERL (range high / low) |
| 15 | `15_crt_htf_ltf.png` | **CRT (Candle Range Theory)**: HTF candle ka range (CRTH / CRTL / 50%); agli candle CRTH sweep karke wapas andar close → LTF par **TBS (Turtle Body Soup)** + Model #1 entry → target CRTL (ya ulta). Pairs: 1W→4H, 4H→5m, 1M→1D | PO3 jaisa engine: HTF candle high/low sweep + close back inside → LTF MSS entry, target opposite end |

### Sabko jod ke ek "Confluence Entry" engine (proposal)
1. **Bias:** D1 / H4 structure (v1.01) + CRT / PO3 (HTF candle range)
2. **Zone:** OB (sweep + FVG ke saath), FVG / IFVG, demand / supply, breaker, structure level, fib 0.5–0.618, QML
3. **Liquidity:** zone me aane se pehle internal liquidity sweep (equal lows / PDL / range low)
4. **Trigger (LTF):** pin bar (strength score), engulfing, 2–3 wick rejections, mini BOS / CISD / MSS
5. **Target:** ERL (opposite swing / range end / CRTL-CRTH), partial at first target, phir trailing
6. **Fail / exit:** neckline / HL break, zone ke paar close → recovery hedge (no SL)
7. Har confluence ka on/off input + score (e.g. min 3 confluences = entry)

---

## Idea 8: Liquidity + Supply/Demand LIMIT setup (video 2) – 5–15 min  ⭐ clear rules

**Status: NOTE ONLY – build jab bolenge.** Frames: `img/video/v2_01..04.jpg` (video ~6 min; video file repo me nahi, size bada)

### Basic setup (BUY; SELL mirror)
1. **BOS** – price pichla high todta hai (uptrend continuation)
2. **Demand zone** – jis base / last down-candle se BOS wala move shuru hua (= order block)
3. **Liquidity** – demand zone ke UPAR equal lows / double bottom / multiple wicks (**$$$** = stop losses)
4. **Entry** – jab price neeche aakar wo liquidity (equal lows) **sweep** kar de aur demand zone touch kare →
   **LIMIT BUY at demand**; SL demand ke neeche (hamare system me: demand ke neeche close = fail → hedge), target pichla high / naya high

### Advanced setup (minor + major demand)
- Impulse ke andar 2 zones: **minor demand** (upar, chhota pullback ka base) aur **major demand** (neeche, BOS ka origin)
- Retail minor zone se buy karta hai → uske stops ($$$) minor zone ke neeche = liquidity
- Wait karo price **minor zone tod de** (liquidity le) → **LIMIT LONG at major demand**
- SELL: minor supply (neeche) + major supply (upar), price minor supply tod ke upar aaye → **LIMIT SELL at major supply**
- Video claim: 5–15 min TF, stocks / crypto / forex (marketing – "$500/day" ignore)

### Build proposal
- Zones: BOS ke origin candle(s) = major zone; BOS ke baad ke pullback base = minor zone (M15 / M5)
- Liquidity = 2+ equal lows (tolerance 0.15 x ATR) ya minor zone, zone ke upar
- Trigger = liquidity swept (low ke neeche trade hua) → **pending BUY LIMIT** major zone ke top / 50% par, zone expiry N candles
- Ek zone = ek trade; zone ke neeche M15 close = fail → swing EA fast recovery
- Idea 2 / 6 / 7 ke saath "Confluence engine" me zone + liquidity layer ban sakta hai

---

## Video 1: "All trading strategies" overview (reference)

Frames: `img/video/v1_01..04.jpg`. Topics: Fibonacci retracement (key levels, wave 4 → 0.382), breakout patterns
(triangle, flag, rectangle, wedge), reversal patterns (H&S, double/triple top-bottom, cup & handle), Elliott wave
(5 waves, wave 3 longest), **Fair Value Gaps (magnet)**, candlestick patterns (hammer / shooting star), harmonic
patterns (bullish bat 0.382–0.5), support & resistance, trend lines, momentum (MACD, Parabolic SAR – trending),
oscillators (stochastic – sideways), divergence, volume / volume profile, **supply & demand = order blocks**,
**market structure, BOS, CHoCH** (HH/HL).
Hamare liye useful: FVG, S&D, structure/BOS/CHoCH (already v1.01), divergence + oscillator = **chop / range filter**
(oscillators sideways me kaam karte hain), volume profile (POC already TradingView indicator me).

---

## Idea 9: Dual-RSI (HTF RSI regime + LTF RSI 40/60 pullback) – video 3

**Status: NOTE ONLY.** Frames: `img/video/v3_*.jpg`
- RSI length **7**, bands **60 / 40**; ek RSI chart TF ka, doosra **HTF (1 day)** ka (orange, step line)
- **Regime:** HTF RSI > 60 = sirf BUY; HTF RSI < 40 = sirf SELL; beech me = no trade (chop filter!)
- **BUY:** LTF RSI 40 ke neeche jaaye (pullback) → wapas 40 ke upar aaye **aur** price support / breakout level ke paas
  → entry; SL level ke neeche (hamare system me fail → hedge)
- **SELL:** HTF RSI < 40, LTF RSI 60 ke upar jaaye → wapas neeche aaye + resistance retest → SELL
- Use: simple bias / regime filter for swing EA + **Manager chop filter** (HTF RSI 40–60 = range)

## Idea 10: FVG + Premium / Discount + liquidity sweep – video 4

**Status: NOTE ONLY.** Frames: `img/video/v4_*.jpg`
- FVG = 3 candle gap (candle 1 high se candle 3 low tak)
- **Dealing range** = last swing low → swing high; **50% line**: upar PREMIUM, neeche DISCOUNT
- BUY sirf **discount me bana bullish FVG**; pehle FVG ke neeche ki liquidity (chhota low) sweep ho
- Entry FVG par, invalidation sweep low ke neeche, target range high (premium) – RR ~1:3
- SELL mirror: premium me bearish FVG, upar ki liquidity sweep ke baad

## Idea 11: OB respect → liquidity ($$$) sweep → displacement → IFVG entry – video 5

**Status: NOTE ONLY.** Frames: `img/video/v5_*.jpg`
1. **+OB** (bullish OB = up-move se pehle ki last down candle) – baad me price wick se OB touch karke respect karta hai
2. **High + $$$** – equal highs (buy-side liquidity) sweep hote hain, phir girawat
3. **Displacement** – bade bearish candles
4. **IFVG** – bearish FVG ke upar bullish candle CLOSE (inversion) → bias flip → BUY (sweep low ke baad)
   (Bearish mirror: bullish FVG ke neeche close → SELL)

## Idea 12: FVG rules + 3 advanced FVG strategies – video 6

**Status: NOTE ONLY.** Frames: `img/video/v6_*.jpg`
**FVG quality rules**
1. FVG **unmitigated** ho (pehli baar touch) – pehle se fill / close-through hua = invalid
2. Kai FVG ho to **sabse bada (strong imbalance)** prefer karo; chhote / weak skip
3. FVG impulse ke **50% (Gann box 0.5) / 61.8%** ke paas ho = better
4. **Avoid:** FVG jab price kisi bade key level (major S/R, HTF high/low) ki taraf ja raha ho
5. **BOS ke baad bana FVG = GOLD** (FVG + break of structure)

**Advanced strategies**
- **#1 Inversion gap (IFVG):** FVG ke paar close → role flip, retest par entry; **sirf ek baar kaam karta hai** –
  price FVG ko baar-baar cross kare to invalid
- **#2 FVG + Fibonacci golden zone (61.8%)** – H4 impulse ka 0.618 aur FVG overlap = entry
- **#3 FVG + Multi-timeframe:** H4 trend (EMA neeche / LH-LL) + H4 FVG me price → **H1 par entry** (MACD cross
  confirmation), target pichla low

### Build note (Ideas 9–12)
- FVG detector + quality score (unmitigated, size >= x ATR, BOS ke baad, 50–61.8% zone, discount/premium) ek
  common module ban sakta hai → Confluence engine (Idea 7) ka "Zone" layer
- HTF RSI 40/60 regime → trend filter + **Manager chop filter** ka simplest version

---

## Idea 13: GoldSMC_ConfluenceEA – FINAL PLAN (Swing EA ko replace karega)  ⭐ SELECTED
**Status: ✅ BUILT – `Experts/GoldSMC_ConfluenceEA.mq5` v1.00** (preset `Presets/GoldSMC_Confluence_Default.set`). Ek hi EA, apna recovery,
GoldSwingBreakoutEA ki jagah chalega. Magic 8008 (trades) / 8009 (hedges).

### Core entry (Ideas 2–12 ka confluence)
- **Bias:** H4 market structure (HH/HL/LH/LL + BOS on close), D1 against nahi; MIXED = no trade
- **Daily RSI(7) regime:** default "not against" (BUY tab jab RSI > 40, SELL jab < 60); strict mode = 60/40 zaroori
- **Zone (M15):** FVG (size >= 0.3 ATR, displacement body >= 1 ATR) + OB extension, unmitigated, max 2 ATR tall
  - Score: BOS, liquidity SWEEP, BIG FVG, DISCOUNT/PREMIUM, FIB 0.5–0.79 → min score 2
  - Ek zone par sirf ek trade
- **Trigger (M5):** PIN bar / ENGULFING / multiple WICKS / CHoCH, price zone ke andar hold kare, chase <= 0.5 ATR
- **ATR har jagah:** zone size, chase, partial, BE, trailing, fail, hedge DCA

### Filters (sirf naye trade rokte hain, kuch close nahi karte)
1. **Chop filter** – ADX < 20, ATR(14)/ATR(100) < 0.75, range compression; 3 me se 2 vote = chop
   → koi naya trade nahi + hedge DCA nahi (RSI chop vote me NAHI, double count se bachne ke liye)
2. **News filter** – high-impact USD news (NFP / CPI / FOMC) ke ±30 min koi entry nahi (MT5 calendar; tester me nahi chalta)
3. Session 9–21 (server) | Friday 20:00 ke baad naya trade nahi (weekend gap)
4. Margin level guard | floating DD guard ($) | optional: account ki ek direction me total lots limit
5. Optional: Manager ka hedge (9010) khula ho to entry nahi
6. Recovery wali side me naya trade nahi (loser me averaging nahi)
7. Max 2 trade per direction, max 4 per day, spread limit

### Zyada trades kaise (quality ke saath) – USER NE SELECT KIYA ✅
1. ✅ **Swing EA ke setups module ban kar** – SMC zones + PO3 Daily Open + H1/H4 Breakout, har ek ON/OFF,
   recovery ek hi (sab ek magic / ek cycle)
2. ✅ **Do setup timeframes** – M15 zones + H1 zones (H1 = bade, reliable; M15 = zyada mauke)
3. ✅ **Asian range sweep** – Asia session high/low, London open par sweep + reversal trigger (roz ~1 mauka)
4. ✅ **Limit order at 50% FVG** – option: aadha lot limit (FVG 50%), aadha trigger candle par
5. ✅ **Pyramiding winners** – pehla trade BE par + trend chal raha ho → agle zone par ek aur entry
   (loser me add NAHI, sirf winner me)
6. ✅ **Aur zone types** – IFVG (sirf ek baar), breaker block, equal highs/lows (liquidity pool)

### Entry quality – USER NE SELECT KIYA ✅
1. ✅ **Key levels** – PDH/PDL, PWH/PWL, gold round numbers ($50 / $100)
   - liquidity sweep pehchanne me (in levels ka sweep = SWEEP score)
   - target (TP2 / ERL ke saath)
   - block: entry ke saamne $2–3 (ya 0.3 ATR) ke andar bada level ho → trade nahi
2. ✅ **Killzones** – London 10–13 + New York 15–18 (server time, input) → setup score +1
3. ✅ **Tick volume** – displacement candle ka tick volume > average (20) → score +1
4. ✅ **DXY filter** – broker symbol (DXY / USDX, input; na mile to auto OFF): DXY trend gold ke against
   (DXY UP → gold BUY) → score −1

### Exits – USER NE SELECT KIYA ✅ (sab server-side, no SL, sirf profit)
5. ✅ **Structure trailing** – BE ke baad SL = M15 ka last HL (BUY) / LH (SELL) − buffer; ATR trailing option /
   fallback (jab structure SL ATR trailing se kharab ho to better wala)
6. ✅ **3-step exit** – TP1 = 1.2 ATR par 40% close → TP2 = ERL / key level par 30% close → baaki 30% runner trailing ke saath
   (BE TP1 ke baad / 0.8 ATR par, +$1 lock)
7. ✅ **Re-entry** – trade BE / trailing par band hua, lekin zone + bias abhi valid → usi zone par ek aur entry
   (max 1 re-entry per zone)

### Recovery (Swing EA jaisa)
- Fail = setup TF close zone ke paar (0.2 ATR buffer) ya 1.5 ATR(H1) against → hedge 70% → hedge DCA
  (chop me nahi) → trend-aware hedge bank → cycle exit sab ek saath sirf profit me

### PRIORITY (user ne top list se chuna) – build me sabse pehle ⭐
1. ✅ Swing EA ke modules merge (SMC + PO3 + H1/H4 Breakout, ek recovery)
2. ✅ Score-based + risk-based lot (+ losing streak brake + volatility sizing)
3. ✅ Asian range sweep
4. ✅ Pyramiding winners
(baaki selected: M15+H1 zones, limit at 50% FVG, IFVG / breaker / EQH-EQL – saath me ya baad me)

### Risk management
- ✅ **Risk-based lot** – fail point (zone ke paar + buffer) tak ka loss = equity ka fixed % (default 0.5%),
  min / max lot cap ke saath
- ✅ **Score-based lot** – A+ setup (score 4–5) = full risk, B setup (score 2–3) = aadha risk
- ❌ (abhi nahi chuna) Daily loss limit / daily profit target → naye trade band
- ✅ **Losing streak brake** – lagatar 3 trade FAIL (recovery me gaye) → agle trades ka lot aadha;
  option: lot aadha ki jagah 4 ghante koi naya trade nahi. Ek trade profit me close hote hi reset
- ✅ **Volatility sizing** – ATR(H1) / uska normal (ATR 100) > 1.5 (news / spike day) → lot = lot ÷ ratio,
  lekin aadhe se kam nahi
- ✅ **Time stop** – trade 12 candle (setup TF) tak 0.5 ATR bhi na chale aur profit >= $X (min profit) ho → close.
  Loss me kabhi close nahi; recovery wale (FAIL) trades par lagu nahi
- ✅ **Built-in journal** – har closed trade (deal history, magic + comment se) → module (SMC/PO3/BO/ASIA),
  trigger (PIN/ENG/WICKS/CHOCH/LIMIT), score wise: trades, win %, net $. Panel me top lines + log me daily report
  + CSV file (MQL5/Files). Inputs se har trigger / module ON/OFF, taaki jo kaam na kare use band kar sako
- Recovery cycles per day limit

### Smart recovery + recovery safety – ✅ BUILT v1.00
- Staged hedge 50% → 70% (H1 confirm) → DCA (chop / news me nahi), max 30 hedge lots
- Trend back (H1 close) → hedge bank + loss netting → fib 0.5–0.618 re-entry (M5 trigger), TP fib 0.382 / 0.618 of A→B, runner to A
- Max 2 recovery cycles per day, losing streak brake, time stop, journal

### Switch karte waqt (user ke liye)
- Swing EA ke khule trades (5005/5006) band hone tak Swing EA chalne do, phir hatao
- RecoveryHedgeManager: `InpManageAll=false`, `InpWatchMagics=1001,2002,3003`

---

## Idea 14: Gold HTF Levels Swing EA – H4 trend/bias + H1 execution  📝 NOTED (abhi banana nahi – "jab bole tab")

Screenshots: `img/idea14_h4_ema_trend.jpg`, `img/idea14_h4_ema50_rejections_1.jpg`, `img/idea14_h4_ema50_rejections_2.jpg`
(XAUUSD H4, EMA 50 lal, EMA 200 neela. Price dono EMA ke neeche → downtrend. Har pullback EMA 50 tak aaya, wahan rejection,
phir naya low: -61, -78, -61, -134, -149 $ ki moves.)

### User ke rules
1. **Price action** (rejection wick, engulfing, structure)
2. **EMA 50 aur EMA 200**
3. **Y, 6M, 3M, M, W, 3D, D** ke **open / close / high / low** levels mark karna – ye support / resistance ki tarah kaam karenge
4. **Fibonacci – MAIN levels** (user: "Fibonacci mainly levels")
5. **RSI (7), MACD, RSI divergence**
6. **Pivot points – Standard (Classic)**
7. **Stochastic RSI, Volume, POC (Point of Control)**
8. **Daily kam se kam 1 trade**
9. **No SL, no TP** (broker par) → exit EA khud karega, sirf profit me
10. **Smart DCA + smart recovery + hedging**
11. **M1 trend se entry timing** (user: zyada trades chahiye, bade TF ka full alignment trades kam karega)
- **H4 = trend + bias**, **H1 = execution**

### Plan (draft)
**A. H4 bias**
- BUY bias: H4 close > EMA 50 > EMA 200, EMA 200 upar slope, H4 structure HH/HL
- SELL bias: H4 close < EMA 50 < EMA 200, EMA 200 neeche slope, structure LH/LL
- EMA 50 aur 200 ke beech price ho ya EMAs cross ho rahe hon → NO trade (ya sirf strong level + strong PA par, half risk)

**B. HTF levels (har naye din update)**
- Pichle Year, 6-Month (Jan–Jun / Jul–Dec), 3-Month (quarter), Month, Week, 3-Day, Day ke O / H / L / C + current period ka open
- MT5 me 3D aur 6M timeframe nahi hota → D1 / MN1 candles jod kar banayenge
- Weight: Y=7, 6M=6, 3M=5, M=4, W=3, 3D=2, D=1. Paas-paas ke levels ($3–5 ke andar) ek **zone** ban jaate hain → weight jodkar zone strength
- Chart par lines + label (jaise "PWH", "PMO", "Q-L")

**B2. Fibonacci (MAIN levels)**
- H4 ki aakhri impulse leg (swing high → swing low, ya ulta) par fib auto draw
- Entry zone: **0.5 – 0.618 – 0.705 (golden zone)**, 0.382 = shallow pullback (strong trend me), 0.786 = last chance
- TP: fib extension **-0.272 / -0.618** (aur leg ka 100% = pichla high/low)
- Fib HTF ranges par bhi: pichle W / M / Q ka high-low ka **50% (equilibrium)** aur 0.618
- Confluence: fib golden zone + EMA 50 + HTF level ek jagah = A+ setup (full risk)
- Nayi swing bane (BOS) to fib dobara draw; price 1.0 ke paar close kare to setup cancel

**B3. Pivot points – Standard (Classic)**
- P = (H + L + C) / 3, R1 = 2P − L, S1 = 2P − H, R2 = P + (H − L), S2 = P − (H − L), R3 = H + 2(P − L), S3 = L − 2(H − P)
- Daily (pichle din se), Weekly, Monthly pivots → HTF levels list me judenge (Monthly/Weekly pivot zyada weight)
- Sell bias me R1/R2/P = resistance entry zone; S1/S2 = TP. Buy me ulta

**B4. RSI (7) + MACD (confirmation, entry ke liye)**
- RSI period **7** (fast). H1 par:
  - **RSI divergence:** sell – price higher high / equal high, RSI lower high (bearish div); buy – price lower low, RSI higher low (bullish div). Hidden divergence = trend continuation (pullback me)
  - Overbought / oversold: sell zone me RSI 70+ se neeche aana, buy me 30 se upar aana
- MACD (12, 26, 9 standard – user confirm karega): histogram trend direction me palatna / signal cross = momentum confirmation
- H4 par MACD zero line ke upar/neeche = bias filter (optional)
- Score: RSI divergence +1 (HTF/fib zone par +2), MACD confirm +1

**B5. Stochastic RSI (timing)**
- Standard 14, 14, 3, 3 (ya RSI 7 ke saath fast – user confirm). H1 par:
  - Sell: StochRSI 80 ke upar se K/D cross neeche; Buy: 20 ke neeche se K/D cross upar
  - Sirf trend direction me use (counter-trend signal ignore) → pullback ka end pakadne ke liye
- Score +1

**B6. Volume + POC (Volume Profile)**
- Gold CFD me real volume nahi hota → MT5 **tick volume** use hoga
- Volume: trigger candle ka volume > 20-candle average x 1.3 = strong rejection / breakout (+1); breakout low volume par = fake mana jayega
- **POC** = jis price par sabse zyada volume trade hua. M5/M15 candles ka tick volume price bins ($1) me baant kar banayenge:
  - Pichle din, pichle hafte aur current H4 swing leg ka POC + **VAH / VAL** (70% value area)
  - POC / VAH / VAL = magnet + support/resistance → HTF levels list me judenge
  - Naked POC (jahan price wapas nahi aaya) = strong target / level
- ⭐ **User: "Sabse zyada trade kahan hua hai iska bhi dhyan rakhna hai" → POC = KEY level (fib ke barabar importance)**
  - POC periods: Day, Week, Month + current H4 swing leg (Monthly / Weekly POC zyada weight)
  - **HVN** (high volume nodes – POC ke alawa bhi bade volume wale price) = support / resistance, price yahan rukta hai
  - **LVN** (low volume nodes) = price yahan se tezi se nikalta hai → LVN me entry nahi, LVN ke paar target
  - Entry: fib golden zone / EMA 50 ke saath POC ya HVN ho = A+ setup
  - Entry block: trade ki direction me paas me strong POC / HVN ho (room kam) → entry nahi ya TP1 wahin
  - TP: agla POC / naked POC / HVN = natural target
  - Price POC ke upar accept (H1 close + hold) = buyers control, neeche = sellers control → H1 bias confirmation
- Score: POC / HVN entry zone par +2 (naked / Monthly POC +3), VAH / VAL +1

**C. H1 entry (sirf H4 bias ki direction me)**
- Setup 1 – **EMA 50 pullback:** price H4 EMA 50 tak aaye + H1 rejection (pin bar / engulfing / CHOCH wapas trend me)
- Setup 2 – **HTF level rejection:** sell bias me resistance level / zone par H1 rejection (buy me support)
- Setup 3 – **Break & retest:** level tootkar H1 close, phir retest par rejection (resistance → support flip)
- Setup 4 – **Fib pullback (main):** H4 leg ka 0.5–0.705 zone + H1 rejection / CHOCH
- Score: Fib golden zone +2, EMA 50 +1, HTF level/zone +1 (Y/6M/3M/M +2), pivot +1, RSI div +1/+2, MACD +1, StochRSI +1, volume +1, POC/HVN +2/+3, VAH/VAL +1; H1 PA trigger zaroori
- Best entry = Fib + EMA 50 + HTF zone ek jagah → full risk; kam confluence → half risk

**D. Exit**
- SL: rejection wick / zone ke paar + ATR buffer (risk-based lot)
- TP1: agla HTF level ya leg ka pichla high/low, TP2: fib extension -0.272 / agla level, runner: -0.618 tak H1 structure / EMA trail
- $ profit-lock caps (BE / TP1 / trail) – v1.01 jaisa

**C2. Timeframe roles + tiered alignment (zyada trades ke liye)**
- **H4** = sirf direction (kis taraf trade, kis taraf nahi) – har trade ke liye zaroori shart nahi
- **H1** = levels: fib, POC / HVN, HTF levels, pivots – price inke paas ho tabhi entry
- **M1** = entry timing: level par M1 trend palte (M1 CHOCH / M1 EMA cross) → entry, H1 close ka intezaar nahi
- Lot by alignment:
  | Kya align hai | Trade | Lot |
  |---|---|---|
  | H4 bias + H1 level/zone + M1 trend | A+ | Full |
  | H1 level/zone + M1 trend (H4 neutral) | B | Half |
  | Sirf M1 trend, koi level nahi | Nahi | – |
  | H4 bias ke ulta | Nahi (sirf recovery / hedge) | – |
- M1 noise se bachne ke liye: spread filter, M1 trigger sirf level/zone ke andar, ek zone par max 1–2 entries

**D2. Daily min 1 trade**
- Din me A/A+ setup na mile to fallback: London/NY session ke baad (jaise server 18:00 tak) best available setup (H4 bias + H1 PA trigger + kam se kam 1 level) **half lot** par
- Bias NONE / news / spread / DD limit ho to fallback bhi nahi (forced bad trade se bachne ke liye)

**D3. No SL / no TP (user rule)**
- Broker par SL/TP nahi lagega. EA andar se manage karega: TP1/TP2 partial close, BE-lock, trailing = sirf profit me (virtual)
- Loss me trade kabhi band nahi hoga – recovery sambhalegi; exit sirf profit me ya basket (trade + hedge + DCA) net profit me

**D4. Smart DCA + smart recovery + hedging**
- **Smart DCA** (trend ke saath, blind grid nahi): agla DCA sirf agle level par – fib 0.786 / HTF level / POC / HVN / pivot + H1 rejection; DCA lot = pehle trade ka 0.5–1x; max DCA count + max lots cap; chop / news me DCA nahi
- **Hedge:** price H4 bias ke against structure tod de (H1 close fib 1.0 ke paar ya H4 EMA 50 ke paar) → 50% hedge, H1 confirm par 70% (GoldSMC jaisa staged)
- **Smart recovery:** trend wapas aaye (H1 CHOCH) → hedge bank / trail, loss netting, fib 0.5–0.618 par re-entry (GoldSMC ka recovery engine reuse)
- Basket exit: sab (trade + DCA + hedge) milakar profit me → band
- Safety (zaroori kyunki SL nahi): max DCA levels, max total lots, max hedge lots, floating DD % par naya trade / DCA band, max recovery cycles per day

**D5. Manual control (user: "baaki hum manually bhi dekhenge EA ko")**
- Chart panel: bias, score breakdown, levels (fib / POC / HTF / pivot), basket P/L, DCA count, hedge status
- Buttons: Pause new trades, DCA on/off, Hedge on/off, Close basket (sirf profit me), Close all profit trades
- EA manual trades ko na chhede (alag magic); push / Telegram alert: entry, DCA, hedge, basket close

**E. Filters**
- News 15 min pehle / baad, spread, max trades/day, max floating DD %, agla strong level bahut paas ho (room nahi) to entry nahi

### Banane se pehle decide karna hai
- Alag EA (naya magic) ya GoldSMC_ConfluenceEA me naya module?
- Recovery: SMC jaisi smart recovery (50% hedge, exit sirf profit me) ya RecoveryHedgeManager ko de dein?
- Risk % aur max lots
- MACD setting: standard 12/26/9 ya fast (jaise RSI 7)?
- Pivots: Daily + Weekly + Monthly teeno ya sirf Daily?
- StochRSI setting: 14/14/3/3 ya fast? POC: Daily + Weekly + swing leg?
- Itne indicators me se kaunse **zaroori** (filter) aur kaunse sirf **score** (bonus)? – warna trade bahut kam aayenge

---

## Idea 15: M1 EMA Trend-Follow – sirf trend ki direction me trade  ✅ BUILT – GoldM1TrendEA v1.00 (magic 7007)

> Build notes: apna DCA / hedge NAHI – losing trade $3 against par RecoveryHedgeManager ko (user: "recovery manager me magic add kar denge"). Idea 14 se levels (H1 fib, POC/VAH/VAL, D/W/M OHLC, pivots) sirf HP setup ke liye; RSI / MACD / StochRSI abhi nahi. Normal lot = fixed input.

User: "Dekho 1 min hai. Sirf buy lo uptrend me, sirf sell lo downtrend me."
Screenshots: `img/idea15_m1_downtrend_ema50_pullback.jpg`, `img/idea15_m1_uptrend_ema50_pullback.jpg`, `img/idea15_m1_bear_flag_box.jpg`
(XAUUSD M1, EMA 50 lal, EMA 200 neela)

### Charts me kya dikha
1. **Downtrend (06:30–11:00):** upar range box → price box ke neeche toota, EMA 50 EMA 200 ke neeche cross → poora din price lal EMA ke neeche;
   har pullback lal EMA 50 tak (jaise 10:00) → rejection → naya low. ~$90 ki move
2. **Uptrend (15:00–19:30):** EMA 50 > EMA 200, pullbacks lal EMA tak (~17:00) → buy → naya high.
   End me price neele EMA 200 tak wapas aaya = trend kamzor (yahan naya buy nahi)
3. **Bear flag box (11:00–11:40):** tezi se girne ke baad EMA 50 ke neeche chhota range box → box ke neeche break = sell continuation

### Rules (draft)
- **EMAs:** 9, 21, 50, 200 (M1)
- **Trend (M1):** UP = EMA 50 > EMA 200, dono upar slope, price EMA 50 ke upar. DOWN = ulta. **Sirf trend direction me trade – counter-trend kabhi nahi**
- **No trade:** price EMA 50 aur 200 ke beech, EMAs flat / cross ho rahe, ya price EMA 200 tak wapas aa gaya (chart 2 ka end)
- **Entry 1 – EMA 50 pullback:** price EMA 50 tak aaye / touch kare + M1 rejection candle (trend direction me close) → entry
- **Entry 2 – Flag / box breakout:** trend me chhota consolidation box (N candles, range < ATR x k) → trend direction me box break close → entry
- **Entry 3 – Trend start:** range box toote + EMA 50/200 cross same direction (chart 1 ka start) → pehli entry (half lot)
- **HTF filter (user ne chuna – H1 filter, H4 sirf lot size):**
  | M1 trend | H1 | H4 | Trade | Lot |
  |---|---|---|---|---|
  | ✅ | same | same | ✅ | Full |
  | ✅ | same | neutral / against | ✅ | Half |
  | ✅ | against | – | ❌ | – |
  - Wajah: H4 + H1 dono zaroori karne se trade lagbhag aadhe (backtest se confirm karna) aur chart 2 jaisi H4-against ~$90 move chhoot jaati; H1 filter se wo half lot par pakdi jaati
  - H1 trend = H1 EMA 50 vs 200 + price side + H1 structure (HH/HL ya LH/LL)
- **Exit (no SL / no TP – user rule):** profit me trail EMA 50 ke peeche ya last M1 swing ke peeche; partial close $ caps (v1.01 jaisa);
  M1 EMA 50 ka against close = runner band (sirf profit me)
- **Smart DCA:** sirf trend zinda ho (EMA 50 > 200 abhi bhi) aur price EMA 200 zone tak pullback + rejection; max DCA + lot caps
- **Hedge / recovery:** EMA 50 EMA 200 ko against cross kare (trend palta) → 50% hedge → smart recovery (GoldSMC engine)
- **Trades kaafi aayenge** – max trades per hour/day, spread filter, news 15/15, ek pullback par sirf 1 entry

### EMA 9 / 21 – strong trend entries (user: "specially trend me trade lega")
- **Strong trend:** EMA 9 > 21 > 50 > 200 (buy) ya 9 < 21 < 50 < 200 (sell), sab same slope
- Strong trend me pullback EMA 50 tak aata hi nahi → **entry EMA 9 / 21 pullback par:** price EMA 9–21 zone tak aaye + M1 rejection candle trend direction me close
- EMA 9 / 21 cross trend direction me (50 / 200 ke saath) = trend restart → entry
- EMA 9 / 21 against cross = momentum khatam → naya entry nahi, runner trail EMA 21 ke peeche (sirf profit me)
- Normal trend (sirf 50 > 200) me entry EMA 50 pullback par hi (upar wale rules)

### High probability trade – lot aur legs user ke haath me (alag inputs)
- **High probability** = sab align: M1 strong trend (9>21>50>200) + H1 same + H4 same + level (fib / POC / HTF) + no chop
- Inputs (user khud set karega):
  - `InpHPLegs` – **legs = trades ki ginti** (user confirmed) – kitne trades kholne hain (jaise 1–5)
  - `InpHPLotPerLeg` – **har leg ka fixed lot, jo user bharega** (jaise 1.0 → har leg 1 lot; 3 legs x 1.0 = 3 lot total)
  - `InpHPLegStepUSD` – legs ke beech doori ($) – 0 = sab ek saath; > 0 = har leg agle pullback par (trend ke saath scale-in)
  - `InpHPMaxLots` – high probability setup ke total lots ka cap
- Normal setup = 1 leg, normal lot; half setup (H4 against / neutral) = 1 leg, half lot
- Har leg ka apna partial-close / trail; basket (sab legs) net profit me band ho sakta hai
- Panel par: "HP setup: 3 legs x 1.0 lot = 3.0 lot" jaisa dikhega

### Chop market me trade nahi (user: "chop market me trade ni – ye kaise hoga?")
Har vote = 1. **2 ya zyada votes = CHOP → naya trade aur DCA band** (khule trades ka trailing chalta rahega)
1. **EMA gap kam:** |EMA 50 − EMA 200| < ATR(M1) x 1.0 → EMAs aapas me chipke / uljhe
2. **EMA 50 flat:** pichle 10 candles me EMA 50 ka slope < ATR(M1) x 0.3
3. **Baar-baar cross:** pichle 30 candles me price EMA 50 ke aar-paar 4+ baar close
4. **ADX kam:** M5 ADX(14) < 20 (M1 ADX bahut noisy, isliye M5)
5. **Range chhota:** pichle 30 M1 candles ka high-low < ATR(M5) x 2 aur price EMA 50 ke dono taraf
6. **HTF chop (optional):** H1 chop filter (GoldSMC wala: ADX + ATR ratio + range compression)
- **Flag box vs chop:** trend ke andar chhota box (chart 3) chop nahi – EMAs abhi bhi door aur slope wale hon to box breakout allowed; EMAs paas aa jayein / flat ho jayein = chop
- **Chop khatam:** 3 M1 candles lagatar EMA 50 ke ek taraf close + EMA gap wapas bada → trading chalu
- Panel par: "CHOP: EMA gap + cross x5" jaisa reason dikhega

### Dhyan
- Gold_M1_HedgeFund_Scalper (1001/2002/3003) bhi M1 par hai – naya magic, aur dono milakar ek direction me lot cap
- Idea 14 ka **M1 entry engine** yahi ban sakta hai (H4 direction + H1 levels + M1 EMA trend entry), ya alag M1 trend EA – user decide karega

---

## Pending ideas (pichli baat-cheet se)
- **RecoveryHedgeManager chop filter** – range market (ADX kam / H1 range ke andar) me naya hedge / hedge DCA na khule (Strategy Book improvement #5)
- Scalper lot 7 ya kam rakhna (10–20 lot par range day me bada DD)

### ✅ v1.01 (user feedback: $3000 profit wapas gaya + trades nahi aa rahe)
- $ caps: BE $8, TP1 $12, TP2 $25, trail max $15 (ATR 29 par exits bahut door the).
- D1 against H4 → score -1 (B setup, half risk) instead of NONE bias; H4 mixed → H1 fallback bias.
- Looser zones/session: FVG 0.25 ATR, disp 0.7 ATR, touch 6, signal 3 bars, key block $2, session 0–24 (Friday cutoff off), Asia end 15, 10 trades/day.
- News filter 15 min before / 15 min after; max floating DD as % of balance (30%).
