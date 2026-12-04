# GoldSwingEA – MT5 XAUUSD Swing Expert Advisor

## Strategy
- **Trend filter:** D1 close > D1 EMA50 (buy) / < (sell)
- **Signal TF (H4):** EMA21 > EMA50 > EMA200 (buy) / ulta (sell)
- **Entry:** Price pichle 5 candles me EMA21 tak pullback kare, phir trend direction me
  strong candle close ho + RSI 50–70 (buy) / 30–50 (sell)
- **SL:** 1.5 × ATR  |  **TP:** 3.5 × ATR  (~1:2.3 Risk:Reward)
- **Management:** 1R par 50% partial close, breakeven, ATR trailing stop

## Risk protection
| Feature | Default |
|---|---|
| Risk per trade | 2% equity (lot auto-calculate) |
| Max daily loss | 5% – us din aur trade nahi |
| Max drawdown (peak se) | 25% – sab close, EA halt |
| Monthly target lock | 50% – hit hote hi us mahine naye trade band |
| Margin cap | Free margin ka max 30% ek trade me |
| Spread / session / Friday filter | Haan |

## Install
1. `Experts/GoldSwingEA.mq5` ko `MQL5/Experts/` me copy karein
2. MetaEditor me open karke **F7** (compile)
3. XAUUSD **H4** chart par lagayein, *Algo Trading* ON
4. Preset: EA inputs → *Load* → `Presets/*.set`

## Leverage aur 50% monthly – sach
- 500x leverage **sirf margin** kam karti hai. Profit/loss lot size aur SL distance se aata hai.
- H4 swing par ~4–10 trades/mahina aate hain. 50% monthly ke liye har trade par ~5%+
  risk lagana padega – 5–6 consecutive losses (normal baat hai) = ~25–30% drawdown.
- **Realistic:** Safe 3–8%, Moderate 5–15%, Aggressive kabhi +30–50%, kabhi -30–40%.
- Isliye EA me monthly target lock + drawdown kill-switch diya hai.

## Testing (zaroori)
1. Strategy Tester → XAUUSD, H4, *Every tick based on real ticks*, kam se kam 2–3 saal
2. Apne broker ke hisaab se `InpMaxSpreadPoints` aur session hours (server time) adjust karein
3. Kam se kam 1 mahina demo, phir chhote real account se start

> Disclaimer: Ye educational tool hai, financial advice nahi. Past performance future ki guarantee nahi.

---

# GoldDCA_EA – Trend DCA EA (XAUUSD)

- **Entry:** H1 trend (EMA50/200) ki direction me, M15 par EMA9 > EMA21 + RSI confirm
- **DCA:** Price $7 against jaye to naya layer (lot x1.3, gap x1.2), max 6 layers
- **Confirm:** MACD (line > signal, histogram badh raha, zero line ke sahi side) + ATR filter (bahut volatile ya dead market me entry nahi)
- **Exit:** Average price se 0.5 x ATR (min $1.5) profit par poora basket close
- **Auto TP/SL:** Har layer par broker-side common TP (basket target) aur SL (hard stop price) lagta hai, har naye layer par update
- **Daily:** 5% target hit → naye basket band; 15% daily loss → sab close
- **Hard stop:** Basket loss equity ka 15% → sab close (isko OFF mat karein)
- **News:** High-impact USD news se 30 min pehle/baad naya trade/DCA nahi, pehle profit me ho to close
  (sirf live/demo me kaam karta hai, Strategy Tester me MT5 calendar nahi hota)
- **Account:** Hedging account zaroori
- **S/R Levels (v1.20):** Previous Year, Half-year, Quarter, Month, Week, 3-Day, Day aur last 5 H4 candles ke
  Open/High/Low/Close chart par draw hote hain (sab par zone box: bade levels ±$1, 3D/D/H4 ±$0.5). BUY ke thoda upar (ya SELL ke
  thoda neeche) Week ya usse bada level ho to naya basket skip hota hai.

## GoldDCA_EA v2.00 – Scalp + Intraday (dono saath)
| | Scalp | Intraday |
|---|---|---|
| Signal / Trend TF | M5 / M15 | M15 / H1 |
| DCA step | $4 | $7 |
| Max layers | 4 (lot x1.2) | 6 (lot x1.3) |
| TP | 0.6 x ATR (min $0.8) | 0.5 x ATR (min $1.5) |
| Basket hard stop | 6% equity | 12% equity |
| Magic | base + 1 | base + 2 |

- Dono engine **H1 master trend** ki direction me hi entry lete hain (UP = sirf BUY, DOWN = sirf SELL, sideways = no entry)
- Ek engine BUY basket me ho to doosra SELL nahi kholta (`InpNoOpposite`)
- Daily target 5% / daily loss 15% poore account par (dono engine milake)
- Sirf ek chahiye to `InpScOn` ya `InpInOn` = false

## v2.10 – naye features
- **Basket trailing:** TP level aate hi basket close nahi hota, TP ka 50% lock hokar trailing SL chalta hai (broker SL bhi update)
- **Fixed Add lot:** layer lot = pehla lot + pehla lot x 0.5 x N (multiplier ki jagah seedha badhna)
- **New candle gate:** ek signal-TF candle me max 1 DCA layer
- **Cutloss $:** dono engine ka floating loss X $ ho to sab close, 30 min cooldown ke baad resume (ya din band)
- **Manual trades:** magic 0 wale manual trade Intraday engine ke basket me aa jaate hain, unpar DCA/TP/SL lagta hai

## v2.20 – TICK M1 Scalp engine (3rd engine, magic base + 3)
- Har tick par check hota hai (bar close ka wait nahi)
- Entry: H1 master + M5 trend same, M1 EMA9/21 + RSI aligned, aur **pichle 5 sec me trend direction me $0.30+ ka tick burst** (min 5 ticks)
- $2+ ka jhatka (spike/news) = entry nahi; spread 30 points se zyada = entry nahi
- DCA step $2 (gap x1.3), max 3 layers, TP 0.8 x M1 ATR (min $0.40), hard stop 4%, cooldown 30 sec
- Ek M1 candle me max 1 naya basket aur max 1 DCA layer
- Strategy Tester me **"Every tick based on real ticks"** mode zaroori hai

## v2.30 – Market Scanner (sirf high probability entry)
Har naye basket se pehle 0-100 score banta hai; default **75+ (HIGH)** par hi entry:
| Part | Max | Kya check |
|---|---|---|
| MTF alignment | 25 | M5, M15, H1, H4, D1 par EMA50/200 trend same direction |
| Momentum | 15 | H1 RSI zone, M15 MACD histogram, H1 ADX >= 20 + DI |
| Volatility | 10 | M15 ATR apne 50-bar average ka 0.8x-2x |
| Session | 10 | London+NY overlap 10, London/NY 7, Asia 3 (`InpServerGMTOffset` set karein) |
| Liquidity | 15 | PDH/PDL ya swing high/low ka stop-hunt sweep = 15, warna aage S/R tak jagah |
| Order flow | 15 | Last 60s uptick/downtick pressure + M5 tick volume surge |
| Cross-asset | 10 | EURUSD (Dollar ulta) + XAGUSD (Silver saath); symbol na mile to neutral |
- ELITE (85+) par lot x `InpEliteLotMult` (default 1.0)
- Panel par live score + breakdown; Experts log me har entry/skip ka score

## v2.40 – Signal Panel + $7 DCA sab engines + 50% booking
- **Signal Panel (chart par):** status badge, account tiles (Balance/Equity/Floating/Margin), drawdown bar,
  BUY/SELL/WAIT signal card + score /100 + tier, trade plan (Entry, TP1 = 50% book, TP2 = trailing, DCA levels, hard stop),
  7-part score breakdown bars, session + agla session (IST), news status, teeno engine cards, aaj ka P/L
- **Alerts:** naya HIGH signal par MT5 popup + phone push (MT5 app me MetaQuotes ID set karein)
- **DCA:** Scalp, Intraday, Tick-M1 – teeno me har $11 against par naya layer (step growth 1.0), layers unlimited (0); rok sirf hard stop / cutloss / trend-flip / margin / `InpMaxTotalLots`
- **50% booking:** basket TP level aate hi 50% volume close, baaki trailing SL par (`InpBookPct`)

## v2.60 – Customised settings (preset: `Presets/GoldDCA_Recommended.set`)
- Lot: 0.01 per $2,000 balance (fixed-add 0.5) | DCA $11, unlimited layers
- Hard stop: Scalp 10%, Intraday 15%, Tick 8% equity
- **Breakeven exit:** 3+ layers ke baad price average + $0.50 par aaye to poora basket close

## v2.70 – Chart control buttons (panel ke neeche)
- **SCALP / INTRADAY / TICK-M1 ON-OFF:** engine band karne par naye trade nahi, chalu basket ka TP/SL/trailing chalta rahega
- **Direction:** BUY + SELL → BUY ONLY → SELL ONLY (click se badlta hai)
- **PAUSE / RESUME:** naye basket aur DCA band, exits chalte rahenge
- **DCA − / +:** sab engines ka DCA gap $1 kam/zyada
- **Lot − / +:** lot 0.5x se 10x (0.5 ke step me)
- **CLOSE ALL EA TRADES:** confirm ke baad saare EA baskets close
- Button settings restart ke baad bhi yaad rehti hain

## v2.80 – Hard stop 80% (customisable)
- Default hard stop: Scalp / Intraday / Tick = **80% equity**, daily loss limit = **80%**
- Panel buttons: **Hard SL − / +** (5% step, sab engines) aur **Day loss − / +** (5% step); restart ke baad bhi yaad
- WARNING: 80% par ek bura basket account ka 80% le sakta hai

## v2.90 – Hedge mode (BUY + SELL dono)
- `InpHedgeMode = true` (default): har engine ka **BUY basket aur SELL basket alag-alag** chal sakte hain (SCALP-BUY / SCALP-SELL, INTRADAY-BUY / -SELL, TICK-M1-BUY / -SELL)
- Dono side apna DCA ($11), TP, 50% book, trailing, breakeven aur hard stop alag rakhte hain
- Naya basket ab bhi trend ki direction me hi khulta hai; trend palatne par purana basket chalta rehta hai (uska DCA ruk jata hai) aur nayi direction ka basket khul jata hai
- Panel par 6 engine rows (BUY hara, SELL laal); ON/OFF button dono side ek saath
- v2.91: `InpAddOnlyInTrend = false` (default) – BUY aur SELL dono side ka DCA hamesha chalu, chahe basket EA ne khola ho ya manual trade ho
- v2.92: retracement exit – DCA wala basket (2+ layers) BUY ho ya SELL, average + $0.50 profit aate hi poora close (`InpBEMinLayers = 2`)

## v3.00 – Fixed $ exit (default, BUY aur SELL dono basket par)
- Average se **+$3** → SL **+$1** par lock, trailing shuru
- Trailing SL price ke **$2 peeche** chalta hai
- Average se **+$5** → poora basket close (broker TP bhi +$5 par)
- Inputs: `InpFxTrigger`, `InpFxLock`, `InpFxTrailDist`, `InpFxTP`, `InpFxBookPct` (trigger par % book, default 0)
- `InpFxExit = false` karne par purana ATR TP + 50% book + $0.50 breakeven tareeka
- v3.10: **Backup exit** – price average se +$2 tak aaye (lekin +$3 na chhue) aur wapas +$0.50 par aaye to poora basket profit me close (`InpFxBackup`, `InpFxBackupArm`, `InpFxBackupExit`)

## v3.20 – Institutional: Structure (BOS/CHoCH) + Liquidity Sweep + VWAP
- **Market structure (M15):** fractal swing high/low; close swing ke paar = **BOS** (trend jaari) ya **CHoCH** (trend badla). Naya basket sirf structure ki direction me (`InpUseStructure`)
- **Liquidity sweep:** swing ya pichle din ke high/low ke paar wick, phir wapas andar close = stop-hunt. `InpRequireSweep = true` karne par entry sirf sweep ke baad
- **VWAP (aaj ka):** BUY sirf VWAP ke upar, SELL sirf neeche (`InpUseVWAP`). `InpVWAPDCA = true`: DCA layer sirf VWAP band ke bahar (discount/premium zone)
- Chart: VWAP + bands (neela), swing levels (orange), BOS/CHoCH level, sweep arrow. Panel me Structure / Sweep / VWAP row

## v3.30 – Smart DCA pause + Net profit close
- **DCA pause:** basket ke khilaf high probability reversal (ulta master trend + ulti direction ka scanner score 75+, ya structure ka ulta CHoCH) aaye to us basket ka DCA ruk jata hai; reversal hatne par phir chalu. Panel: "DCA PAUSED (reversal)"
- **Net profit close:** 2 ya zyada basket khule hon aur koi loss me ho, to jab saare baskets ka total P/L ≥ max($5, $50 × kul lot) ho jaye, sab positions ek saath profit me close
- Panel me NET row: kitne baskets, kul lot, net P/L, kis $ par sab close hoga
- v3.50: Early Escape hata diya (v3.30 + baaki sab features)

## v3.60 – Weekend protection + Margin/Lot limit + Telegram
- **Friday:** 20:00 (server) ke baad basket profit me ho (ya `InpFriMaxLossUSD` tak loss) to close; naye DCA layers band. `InpFriForceClose` = 22:00 par sab band
- **Limit:** `InpMaxAllLots` (saare baskets ka kul lot), `InpMinMarginLevel` 150% se kam par naya basket/layer nahi
- **Telegram:** naya basket, DCA layer, basket close (P/L), net close, cutloss, daily loss, daily report.
  Setup: BotFather se token, @userinfobot se chat ID; MT5 Tools > Options > Expert Advisors > Allow WebRequest: `https://api.telegram.org`
- v3.70: **Hedge ko limit se chhoot** – jo naya basket ya layer net lot ghatata hai (ulti side ka hedge), wo margin level / kul lot / free margin limit lagne par bhi khul sakta hai; risk badhane wale layer band rehte hain

## v3.80 – Recovery Hedge (kam risk wala hedge)
- Basket phansa ho (3+ layers ya loss equity ka 3%+) **aur** trend ulta ho (H1 master trend palta ya DCA pause) → usi engine ki ulti side me **turant chhota hedge basket** (phanse lot ka 50%)
- Martingale nahi: hedge lot kabhi double nahi hota; ek waqt me ek hi hedge; band hone ke baad 15 min cooldown
- Hedge basket ka apna exit ($3 lock / $5 TP) + **net close** dono basket ko saath profit me nikalta hai
- Hedge margin/lot limit se chhoot paata hai (net lot ghatata hai)
- v3.81: panel engine row me **agla DCA price** aur **DCA kyun nahi juda** ka kaaran (waiting $11, reversal pause, spread, next candle, margin/lot limit, Friday late, trailing ...)
- v3.82: fix – SL/TP price ke paas ho to SL kabhi 0 nahi hota (purana SL rehta hai), broker freeze level ka dhyan, already-closed position par close error nahi
- DCA step default ab $3 (demo testing)

## v3.90 – Scalping special (Scalp M5 + Tick M1), Intraday same
- Scalp exit: +$1.5 par +$0.5 lock, $0.8 trailing, +$2.5 par close; backup +$1 → +$0.3
- Scalp entry sirf London + New York session (`InpSxSessionOnly`)
- Optional time exit: basket `InpSxMaxMinutes` se purana to +$0.2 par bahar (default off)
- Intraday ke exit pehle jaise: +$3 / +$1 / $2 / +$5
- v3.91: pehla order **6 lot**, har DCA layer par **+0.1 lot** (6.0, 6.1, 6.2 ...) – `InpFixedLot`, `InpLotAddLots`; max lot per layer 100

# GoldDCA_Assistant – manual trade DCA helper (`Experts/GoldDCA_Assistant.mq5`)
- Aap manually BUY/SELL kholo (magic 0); Assistant khud entry nahi leta
- Price har **$5** against jaye to usi side ka naya layer (BUY/SELL alag, dono saath chal sakte)
- Lot: pehle trade jaisa (ya fixed / +0.1 / multiplier)
- Average se **+$3** jaate hi poori side ka **SL breakeven** (average price) par; **+$5** par close; backup +$2 → +$0.5
- Net close (BUY + SELL mila kar profit), panel + Close BUY / Close SELL / Close ALL / Pause DCA buttons
- Main GoldDCA_EA ke saath same symbol par chalana ho to us EA me `InpManageManual = false` rakhein
- Assistant v1.10: panel par **TP − / +** ($0.5 step, 0 = TP OFF), **Breakeven − / +**, **DCA − / +** buttons; restart ke baad yaad
- Fix (EA v3.92 / Assistant v1.11): spread ab cents me ($0.01 = 1) – 3-digit broker (Exness) par spread filter galti se DCA/entry rok raha tha. Assistant lot default: aakhri trade jitna (LOT_SAME_AS_LAST)
- Assistant v1.20: breakeven trigger **+$2**, SL average + **$0.20** (loss na ho); Inputs me nayi value di to purani panel value ki jagah wahi lagti hai
- Assistant v1.21: breakeven trigger **+$1**, lock +$0.20, side ki sab positions par
- Assistant v1.22: fix – breakeven ke baad nayi position judne par purana SL hata kar naye average se breakeven; panel me struct copy hataya (compile safe)

# GoldHedgeScalper (`Experts/GoldHedgeScalper.mq5`) – M1 hedge scalper
- Har naye M1 candle par entry: **TREND** mode (EMA 21/50 + H1 EMA50) ya **BOTH** mode (BUY + SELL dono)
- Har position ka apna **TP +$1** (turant profit), side me 2+ positions aur +$1.5 move → sab ka SL **average + $0.50**
- **$3 DCA** (side ki sabse kharab position se), max 5 per side
- Loss me auto-close nahi; **net close** BUY+SELL ≥ $5; **LOCK / UNLOCK** buttons
- Margin guard: margin level < 300% ya free margin < 30% → naye trade/DCA band
- Panel buttons: AUTO, MODE, LOCK, UNLOCK, Close BUY/SELL/ALL, TP / DCA / Lot / Max −/+
- GoldHedgeScalper v1.10: **Lot AUTO** (capital ke hisaab se: har $1000 par 0.01, panel −/+ se $100 step) ya FIXED; panel button "LOT: AUTO/FIXED"
- **v1.20 (Gold + BTC dono):**
  - **Pair Close:** phansa trade (1 DCA step against) + 1–3 sabse profit wale trades, total ≥ +$0.20 tabhi saath band
  - **Recovery Hedge:** side me 3+ positions (ya loss ≥ 3% balance) + trend ulta → ulti side 50% lot ka HEDGE (panel −/+ 10%, max 100%, ek side ka ek hi hedge, lot kabhi double nahi). Hedge ke time us side ka DCA/entry/TP ruka; side + hedge total ≥ +$1 → dono band; trend wapas + hedge profit me → sirf hedge band
  - **Auto LOCK:** margin level < 200% ya USD high-impact news (±15 min) → net lot 0. News se pehle sab profit me ho to lock ki jagah sab band. LOCK ke time sab freeze (TP hata, DCA/entry/pair band)
  - **Smart UNLOCK:** LOCK (+ zarurat ho to original side ke profit wale trades) ka total ≥ +$0.20 tabhi; auto unlock 15 min baad, trend wapas aaye / news khatam, aur unlock ke baad margin ≥ 250%. Manual LOCK = manual UNLOCK (loss me ho to confirm poochega)
  - **Har group close total profit me:** breakeven, pair, hedge group, unlock, net close
  - **Manual trades:** apna TP/SL waisa hi rahe (TP nahi hai to panel TP lagega), breakeven SL sirf profit ki taraf; pehle se khule trades bhi manage
  - Panel: HEDGE / PAIR / A-LOCK ON-OFF buttons, Hedge % −/+, hedge aur lock status line
  - Fix: FIXED lot mode me CurLot() khud ko call karta tha (recursion) – theek kiya
- **v1.21 (Gold + BTC):** Hedge ab H1 ka intezaar nahi karta
  - Hedge trend = sirf **M1 EMA 21/50** (`InpHedgeFastTrend`), entry ka trend filter (H1) waisa hi
  - **Loss bada:** side ka loss ≥ 5% balance (`InpRecHardPct`) aur M1 side ke favour me nahi → hedge turant
  - **Hedge profit lock:** hedge +BE trigger chala (Gold $1.5 / BTC $40), wapas +lock (Gold $0.50 / BTC $20) par aaya → hedge profit me band
  - Panel: `Trend: UP (M1 DOWN)` aur hedge par `LOCK` dikhata hai
- **v1.22 (Gold + BTC):** hedge ka risk kam, profit nahi ghatta
  - **Step Hedge** (`InpHedgeSteps`): pehle target ka aadha (50% → 25%), price hedge se 1 DCA step aur ulta gaya to baaki
  - **Smart Hedge Kam** (`InpHedgeReduce`): price wapas side ke favour me aur hedge loss me → side ka sabse profit wala trade + hedge ka utna hissa (partial close) jitna wo cover kare, total ≥ +$0.20. Hedge dheere-dheere chhota, recovery point neeche
  - Panel: hedge line me lot/positions count
- **v1.23 (Gold + BTC): Entry filters** (TREND mode, panel button FILTER ON/OFF)
  - **Pullback:** price EMA21 se max 1×ATR(14) door ho tabhi entry (bhaagte price / top par nahi)
  - **RSI(14):** RSI ≥ 70 = BUY nahi, RSI ≤ 30 = SELL nahi
  - **ADX(14, M15):** ADX < 20 (side-ways) = entry nahi
  - **Gap:** ek side me 2 AUTO entry ke beech min 3 minute (BOTH mode me bhi)
  - Panel line `Entry:` batati hai trade khula ya kyun ruka (trend SIDE, RSI, ADX, gap, spread, margin, news, max, hedge)
- **v1.24 (Gold + BTC): High-probability lot boost + profit legs** (TREND mode; DCA/Hedge same)
  - **HP score 0–5:** H4 EMA50 trend same, ADX(M15) ≥ 25, EMA21 se ≤ 0.5 ATR (gehra pullback), RSI momentum zone (BUY 45–65 / SELL 35–55), London–NY overlap 12–16 UTC
  - **Lot boost:** score 4 → lot ×1.5, score 5 → ×2 (sirf AUTO entry, DCA base lot hi)
  - **Profit legs:** side profit me + trend same + score ≥ 4 + price sabse achhi entry se 0.5×TP aage → naya leg (base lot), max 2 legs, har leg ka apna TP
  - **DD guard:** account DD ≥ 3% → boost aur legs band; hedge lagi side par legs nahi
  - Panel: HP LOT BOOST / PROFIT LEGS ON-OFF, `Entry:` line me `HP 4/5 lot x1.5` / `LEG khula`

# BTCHedgeScalper (`Experts/BTCHedgeScalper.mq5`) – same as GoldHedgeScalper, BTCUSD ke liye
- TP +$30 har trade, DCA $150, breakeven +$40 → average + $20, max spread $30, session filter OFF (24/7), magic 777666
- Panel steps: TP ±$5, DCA ±$25; lot AUTO (0.01 / $1000) ya FIXED

---

# GoldBreakoutEA – Asian Range Breakout (XAUUSD)

- **Range:** Server time 00:00–07:00 ke M5 bars ka High/Low (chart par box draw hota hai)
- **Filter:** Range $3–$25 ke beech ho tabhi us din trade; optional H1 EMA200 trend filter
- **Entry (08:00–16:00):** Candle close range high + $0.50 ke upar → BUY, range low − $0.50 ke neeche → SELL.
  Din me max 1 buy + 1 sell (total max 2)
- **SL:** Range size × 0.5 (min $3, max $15) | **TP:** SL × 2
- **Management:** 1R par breakeven (+$0.30 lock), optional trailing, 22:00 par sab close (overnight nahi)
- **Lot:** Balance ka 1% risk (ya fixed lot). Risk lot broker minimum se kam ho to trade skip
- **Protection:** Daily loss 3% → us din naye trade band; Equity stop 6% → sab close; max lots, spread, Friday 14:00 ke baad entry nahi, Close-All switch
- **Koi martingale / grid / DCA / hedge nahi.** Har order par SL lagta hai.

**Install:** `Experts/GoldBreakoutEA.mq5` → `MQL5/Experts/`, MetaEditor me F7, XAUUSD **M15** chart par lagayein.
Apne broker ka server time check karke range/session hours adjust karein (defaults GMT+2/+3 broker ke liye).
Strategy Tester: *Every tick based on real ticks*, 2–3 saal, phir demo.

---

# GoldInstitutionalEA – Scalp + Swing, DCA basket, Smart Hedge (XAUUSD / BTCUSD)

- **Symbol:** XAUUSD ya BTCUSD (input), broker suffix/override support
- **Scalp (M1):** EMA9/21 cross + EMA200 side + RSI band + MACD histogram + ATR filter + momentum candle
- **Swing (H1):** EMA50/200 trend, last impulse ka **Golden zone (0.5–0.618) rejection**
- **Confluence score (har ek ON/OFF):** EMA ribbon 9/21/34/50, Stoch RSI, Volume spike, 10-TF trend
  (M1…MN1 + 3D), Daily pivot, SMC/ICT (Sweep, BOS, FVG, OB), CRT (H4), Order book (agar broker de)
- **DCA:** Fixed lot, last leg se step ($5 gold / $400 BTC) against → naya leg, **unlimited, NO SL**
- **Exit:** Side basket profit ≥ $50 → poora basket close
- **Hedge:** Basket loss ≥ $100 (ya % balance) → opposite hedge, lots = main × ratio (loss ke saath badhta, 0.3–1.0).
  Hedge active: main+hedge ≥ $20 par dono close; price reverse ho to hedge profit lock karke band, main recover kare
- **ManualManagement ON:** Aapke manual trades bhi basket me manage
- **Alerts + Push:** DCA, Hedge, Basket close
- **Chart:** Panel (lot, DCA levels, avg, lots, P/L, MODE) + H/L/O/C levels: D, 3D, W, M, 3M, 6M, Y, last 3 H4 candles,
  Pivots, Fibo, Support/Resistance
- **Protection:** Equity stop, Max DCA, Max lots – sab **default OFF** (aap manually dekhoge)

> ⚠️ NO STOP LOSS + unlimited DCA = account poora ja sakta hai. Hedging account zaroori. Pehle demo.

---

# TurtleScalperEA – Donchian Breakout Scalper (XAUUSD / BTCUSD)

- **Entry:** Donchian Channel (default M5, 20 bars, sirf closed bars) – Ask upper band ke upar → BUY, Bid lower band ke neeche → SELL
- **Signal check:** Har tick / har M1 bar / har Donchian bar (input)
- **Exit (v1.10: sab $ price move me – gold 5.0 = $5, BTC 150 = $150):** SL hamesha, TP optional, trailing (start, distance, step) $ me
- **Lot:** Fixed lot ya fixed $ risk per trade
- **Filters:** Max spread $, SL ≥ 3× spread, session hours, Friday cut-off, max trades/day, daily loss 3%
- Opposite breakout par position close (ON/OFF). Koi DCA / grid / hedge nahi.

**Install:** `MQL5/Experts/` → F7 → XAUUSD ya BTCUSD chart par lagayein (har symbol par alag magic).
Tester: *Every tick based on real ticks* – tight trailing ka asli test isi se hota hai.

---

# TrendMAEA – MA Breakout (Once / Non-Stop) + Top-ups (XAUUSD / BTCUSD)

- **Entry:** MA (type/period/TF input, default H1 EMA50) – sirf candle close par
  - **Once:** fresh breakout par ek trade, phir opposite breakout ka wait
  - **Non-Stop:** har candle close par MA ke upar BUY / neeche SELL
- **Risk:** Fixed lot, SL/TP **$ price distance** me (gold 5.0 = $5, BTC 400 = $400), Close on opposite, Hedging ON/OFF
- **Top-ups:** last trade se distance against → naya trade (lot × multiplier), max legs
- **Close at floating loss $** (default $200) – top-ups bina SL ke ho to ye zaroori, warna EA start nahi hoga
- **Basket profit $** (optional), Alerts / Push / Email / Screenshot, chart panel
- Koi license, email ya DLL nahi.

---

# GoldSwingBreakoutEA – H1/H4 Breakout Swing + Fast Recovery (XAUUSD)

- **Trend (v1.01):** market structure – swing high/low (3 candle fractal) par **HH / HL / LH / LL** label chart par;
  candle close last swing high ke upar = UP (BOS), last swing low ke neeche = DOWN; warna HH+HL = UP, LH+LL = DOWN, baaki MIXED
- **Entry:** H1 (24-candle range) aur H4 (30-candle range) breakout, closed candle par. Breakout 6 candle tak **armed** rehta hai:
  strong candle = turant entry; spike/weak candle = continuation close ya level ka **retest** par entry.
  TF structure trade ke saath, H1 ke liye H4 ulta na ho, level se 2 ATR se zyada door chase nahi, spread wide ho to retry.
  Har skip/wait ka kaaran Experts log me. Comment: `SW H1 B 3684.20 BO|CT|RT`
- **Daily Open Zone / Power of 3 (v1.02):** D1 structure se din ka bias. BUY din: price daily open se
  D1 ATR×0.1 neeche jaaye (zone green, D1 ATR×0.6 tak), phir H1 bullish candle pichle H1 high ke upar close → BUY
  (open se D1 ATR×0.25 se zyada upar nahi). SELL din mirror (open ke upar red zone). Zone ke paar H1 close = us din
  wo side band. Window 9–20 server time, 1 trade/side/din. Comment `SW PO3 B <sweep low>`; exits + recovery swing jaise
- **Exit:** 1.5 ATR par 50% partial, 1 ATR par server-side breakeven, phir ATR×2 trailing (sab profit me)
- **Fast recovery:** fake breakout (candle wapas range me) ya 2 ATR ulta → turant 70% hedge, ATR step par hedge DCA (max 100%),
  trend-aware hedge bank, cycle exit (swing + hedge + band hue deals milakar profit me hi sab band)
- Magic 5005 (swing) / 5006 (hedge). Scalper ke Recovery Manager me InpManageAll=false, InpWatchMagics=1001,2002,3003

---

# GoldSMC_ConfluenceEA v1.01 – SMC Confluence + Smart Recovery (XAUUSD) – GoldSwingBreakoutEA ki jagah

File: `Experts/GoldSMC_ConfluenceEA.mq5` | Preset: `Presets/GoldSMC_Confluence_Default.set` | Magic 8008 (trades) / 8009 (hedges)

**v1.01 update (profit lock + zyada trades):**
- **$ profit-lock caps** – ATR(H1) bada hone par exits bahut door the. Ab: BE max $8 move par (`InpBECapUSD`), TP1 max $12 (`InpTP1CapUSD`), TP2 max $25 (`InpTP2CapUSD`), ATR trail distance max $15 (`InpTrailCapUSD`).
- **D1 against H4 = penalty, block nahi** (`InpD1AgainstMode = D1_PENALTY`) – score -1 (B setup = half risk). Purana behaviour: `D1_BLOCK`.
- **H1 fallback bias** (`InpH1FallbackBias = true`) – H4 mixed ho to H1 trend use (D1 against ho to phir bhi NONE). Score -1 jab H4 same direction me nahi.
- **Zyada setups:** FVG min 0.25 ATR, displacement 0.7 ATR, zone 6 touch-candles, signal 3 candles valid, key-level block $2, session poora din (0–24, Friday cutoff off), Asia trade window 15 tak, max 10 trades/day.
- **News filter:** high-impact USD news se 15 min pehle aur 15 min baad tak naya trade nahi.
- **Max floating DD % me:** `InpMaxFloatDDPct = 30` (balance ka %).

Kisi bhi XAUUSD chart par lagao (chart ka TF farak nahi padta). Hedging account zaroori.

## Modules (har ek ON/OFF)
| Module | Comment | Entry |
|---|---|---|
| SMC zones M15 / H1 | `SMC Z15` / `SMC Z60` | FVG + displacement + OB, IFVG / breaker flip; M5 trigger PIN / ENG / WICKS / CHOCH; option LIMIT at 50% FVG (`LIM`) |
| Asian range sweep | `SMC AS` | London window (9–13) me Asia high/low sweep + M5 trigger wapas range ke andar |
| PO3 daily open | `SMC PO3` | Swing EA wala Power of 3 (H1 reversal) |
| H1 / H4 breakout | `SMC BO1` / `SMC BO4` | Swing EA wala armed breakout (BO / CT / RT) |
| Smart re-entry | `SMC RE` | Recovery me trend wapas aane par fib 0.5–0.618 + M5 trigger |

**Bias:** H4 structure (HH/HL/LH/LL + BOS), D1 against nahi, Daily RSI(7) not-against (strict mode = 60/40).
**Score:** BOS, SWEEP, EQL/EQH, LIQ (PDH/PDL/PWH/PWL/round number sweep), BIG, DISC/PREM, FIB, VOL, +1 killzone, −1 DXY against.
Score >= 5 = A+ (full risk), 2–4 = B (aadha risk), 2 se kam = no trade.

## Lot (risk management)
- Lot = equity × 0.5% ÷ (entry se fail point ki doori × $100/lot) → min 0.5, max 10 lot
- B setup × 0.5 | high volatility (ATR H1 / ATR100 > 1.5) → lot ÷ ratio (min aadha) | 3 fail lagatar → lot aadha (ya pause mode)

## Filters (sirf naye trade rokte hain)
Session 9–21, Friday 20:00 cutoff, **chop** (ADX < 20 / ATR ratio < 0.75 / range compression – 2 votes), **news** (high-impact USD ±30 min,
live only), margin level < 500%, account floating loss > $30k, optional total lots / other magics, recovery wali side, max 2 open per side
(+2 pyramid jab baaki BE par), max 4 trades/day, **max 2 recovery cycles/day**, spread, key level $3 ke andar saamne.

## Exits (server-side, kabhi loss me nahi)
TP1 1.2 ATR par 40% → TP2 ERL / key level par 30% → runner. BE 0.8 ATR ya TP1 ke baad (+$1), phir trailing = best of
M15 structure (last HL / LH) aur 1.5 ATR. Time stop: 12 M15 candle tak 0.5 ATR bhi na chale + profit >= $100 → close.

## Smart recovery (no SL)
1. Fail = zone TF ka close fail level ke paar ya 1.5 ATR(H1) against → **hedge 50%**; H1 close move confirm kare → **70%**; DCA har 1 ATR
   +15% (max 100%, max 30 hedge lots; chop / news me DCA nahi)
2. **Trend back:** H1 close pichle H1 high ke upar (BUY side) → hedge profit me ho to bank, aur **loss netting** (bank profit ka 80% se losing
   trade ka hissa band – pair hamesha ≥ 0)
3. **Re-entry:** B→C bounce ka 0.5–0.618 + M5 trigger → RE trade (failed lots × 0.5), TP fib 0.382 / 0.618 of A→B, runner A tak; max 2
4. H1 close B ke paar = turn failed → hedge wapas
5. Hedge bank (trend-aware trailing / trend flip / key level) + cycle exit – sab ek saath sirf profit me

## Journal
Panel par module + trigger wise trades / win % / fail % / net $. Experts log me roz report. CSV: `MQL5/Files/SMC_Journal_8008.csv`.
2–3 hafte baad jo trigger / module kharab ho use inputs se OFF karo.

## Switch karte waqt
- Swing EA (5005/5006) ke khule trades band hone tak use chalne do, phir hatao. Naya EA purane trades manage nahi karta.
- RecoveryHedgeManager: `InpManageAll=false`, `InpWatchMagics=1001,2002,3003`.
- MetaEditor me compile karo (F7). Error aaye to screenshot bhejo.
- Strategy Tester: "Every tick based on real ticks". News filter aur DXY tester me OFF rehte hain.

---

# GoldM1TrendEA v1.01 – M1 EMA trend SCALPER (XAUUSD) – Idea 15

File: `Experts/GoldM1TrendEA.mq5` | Preset: `Presets/GoldM1Trend_Default.set` | Magic **7007**

**v1.01 – PURE SCALPING (user: "pure scalping ye strategy par", ~30 trades/hour target – rule nahi):**
- Naya **SC** entry: EMA 9 > 21 > 50, candle EMA 9 tak dip karke trend direction me close → har M1 close par entry ho sakti hai
- Quick exits (virtual, sirf profit me): BE $0.8 (+$0.1), trailing $1 ke baad $0.5 (momentum khatam → $0.3), partial off
- `InpScalpTPUSD` – fixed quick profit close ($ move, virtual), default 0 = off
- 1 candle gap, 60 trades/hour, trades/day limit off, 30 open, 30 lots, spread 40 pts, handover $2, daily-min-1-trade off
- HP setup (legs x lot) same

**Kya karta hai:** sirf M1 trend ki direction me trade – uptrend me sirf BUY, downtrend me sirf SELL.
- **M1 trend:** EMA 50 > EMA 200 + EMA 50 upar jhuka = UP (ulta = DOWN). **Strong:** EMA 9 > 21 > 50 > 200
- **Entries (M1 candle close par):** P21 (strong trend me EMA 9–21 pullback), X921 (EMA 9/21 cross trend me), P50 (EMA 50 pullback + rejection), BOX (flag box breakout), TS (range break + naya EMA 50/200 cross, half lot)
- **H1 filter:** H1 trend same hona zaroori. **H4:** same = full lot, warna half lot
- **Chop filter:** EMA gap kam, EMA 50 flat, baar-baar cross, M5 ADX < 20, chhota range – 2+ votes = naya trade nahi
- **HP setup:** strong M1 + H1 + H4 same + no chop + level (H1 fib 0.5–0.705, pichle din ka POC/VAH/VAL, D/W/M O-H-L-C, daily pivots) → `InpHPLegs` trades x `InpHPLotPerLeg` lot (aap bharoge)
- **Din me kam se kam 1 trade:** 16:00 (server) tak trade nahi hua → H1 neutral par bhi half lot
- **No SL / no TP. Loss me kabhi close nahi.** Profit me virtual smart trailing: BE $3 par (+$0.5 lock), partial 40% $5 par, trail $3 (EMA 9/21 ulta cross ho to $1.5)
- **Losing trade:** $3 against jaate hi EA use chhod deta hai → **RecoveryHedgeManager** sambhalega. Us side naya trade nahi
- **Buttons:** Pause/Resume, Close profit trades, Close all (sirf net profit me)
- **Limits:** spread, news 15/15, max 10 open, max 20 lots, 20 trades/day, 4/hour, floating DD 30%, margin level 300%

**Setup:**
1. RecoveryHedgeManager me `InpWatchMagics` me `7007` jodo (jaise `1001,2002,3003,0,7007`) – ya `InpManageAll = true` rakho
2. XAUUSD kisi bhi chart TF par lagao (EA khud M1/M5/H1/H4 padhta hai), preset load karo
3. Pehle demo / Strategy Tester (every tick based on real ticks) – no SL wala system hai, downside EA limit nahi karta
