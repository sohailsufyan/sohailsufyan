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

# GoldSmartAssistantEA (`Experts/`) – XAUUSD assistant: smart hedging + trade management, v1.00, 1 Dec 2026
- Alag XAUUSD chart par; manual, ICTZoneScalperEA (2612010 / 2612011) aur apne one-click trades sambhalta hai (magic 2612020)
- Smart hedge: SL ka 50% ulta = 50% hedge, M15 fail = 100%; hedge SL entry par, TP agle zone se pehle, breakeven, M5 smart unlock, max 3 hedge
- Pair close (+$5), basket close (+$10), smart recovery (hedge profit se loss kaatna), basket max loss 2%
- One-click BUY / SELL, close buttons, manual SL / TP / breakeven / trailing, smart DCA (off), zones panel, risk panel, alerts, Friday close, daily report, CSV journal
- EA trades ka SL / TP nahi badalta; EA trade band karte waqt usi EA ka magic use karta hai
- Guide: `Guides/GoldSmartAssistantEA_Guide.md`

# ICTZoneScalperEA (`Experts/`) – XAUUSD / BTCUSD HTF zones + M1 sweep / BOS scalper, v1.20, 1 Dec 2026
- H1 trend (EMA21/34 + last H1 BOS, closed bars) decides BUY only / SELL only
- Zones: previous Y / 6M / Q / M / W / 3D / D OHLC + current opens (Y / 6M / Q from MN1, 3D from D1 blocks), EMA21/34 on H1 / H4 / D1, H1 Fib 50-61.8%, unfilled M15 / M5 FVGs; merged within 0.25 ATR(H1), weighted score
- Signal: M1 / M5 liquidity sweep inside a zone with score >= 4, then M1 BOS within 10 bars; arrow + alert + push
- Entry market or limit at the M1 FVG; SL beyond the sweep wick; TP at the next opposite zone (min R:R 2); 1R partial + breakeven + M1 swing trail
- Risk %, split above max lot, margin check, 1 trade per symbol, max trades / day, daily loss lock, equity stop, cooldown, one trade per zone, spread / session / news filters, dashboard, debug log
- v1.20 scalping default: FAST is the default strategy, entry every M1 candle or M1 EMA21 pullback, breakeven at 50% of TP, 1-minute time stop, scalping spread filter 0.3 x ATR(M1), max open trades input for ICT and FAST, 24 h default
- v1.10 FAST mode: every M1 candle in the H1 EMA trend, max 10 open, SL 1.5 / TP 1.0 x ATR(M1), risk 0.1%, optional candle / zone filters, magic 2612011 in its presets
- Guide: `Guides/ICTZoneScalperEA_Guide.md`, presets: `Presets/ICTZone/` (XAUUSD, BTCUSD, XAUUSD_Fast, BTCUSD_Fast)

# QuantDeskEA (`Experts/`) – XAUUSD + BTCUSD + ETHUSD + XAGUSD ek EA me, M1 quant desk, v1.30, 30 Nov 2026
- Ek hi chart par lagao, EA dono symbol khud trade karta hai (broker suffix khud dhoondhta hai)
- Har symbol ke 6 model (BUY / SELL x 5 / 10 / 20 min), har ek 220 stumps (11 feature x 20), spread kaat kar seekhte hain; Kalman smooth; live learning + har Saturday retraining
- Features: VWAP, volatility, H1 close tak minute, candle pressure, momentum, RSI, EMA 21 slope, EMA 200, session ghanta, pichhle din high / low, round number
- Edge proof har model ka (spread ke baad 52%+); entry p >= 0.56, edge >= 0.03R; teeno horizon ek taraf = grade A
- Ranking: fayda $ / (margin x expected minute); limit order entry (1 candle me na bhare to cancel)
- Exit: TP / SL barrier, breakeven, ulta model = band, time stop (horizon x 2); din ka loss 10%; USD guard (lot aadha)
- Manual trades: SL / TP na ho to lagaye, breakeven (model palta / time stop option)
- v1.30: tick order flow (2 feature), calibration (p bola vs jeeta), MT5 calendar news filter (USD high, 15 min), ETHUSD + XAGUSD, din ki report mobile par + REPORT button
- v1.20 dashboard (canvas): wallet, edge oscillator, fill arrival, stump ring, p bars + feature asar, ranked entries, live trades, Kalman graph, decision trace; HIDE / SHOW, SYMBOL button
- Guide: `Guides/QuantDeskEA_Guide.md`, set files: `Presets/QuantDesk/` (Default, Aggressive, Safe, Fixed lot)

# GoldHedgeFundEA / BTCHedgeFundEA (`Experts/`) – hedge fund style, 29 Nov 2026
- Trend H4 (EMA 50/200 ya structure) + H1 (structure close + sustain BOS) + RSI 14 H1 (60/40, 50 tak zinda); side-ways veto: ADX < 20, CHOP > 61.8, range box, M15 EMA whipsaw
- Fibonacci main: H1 leg ke 0.5 / 0.618 / 0.786 (+0.886) reaction ilaake, M15 / H4 / D Fib confluence
- Entry M15 close + sustain, 10 agent / 4 group voting (Trend + Jagah zaroori + Momentum ya Flow), ya Checklist mode; grade A / A+ / A++
- Size AUTO (balance ka 10% margin, 50% entry + DCA) ya FIXED lot; grade / ATR / haar ke daur se size
- DCA Fib 0.618 / 0.786 / 0.886; TP1 Fib 0 (50% + breakeven), TP2 1.272 (25%), runner trailing (M15 swing, EMA 21 close + sustain), TP3 1.618; SL H1 close + sustain Fib 1.0 ke paar + emergency SL; trend group ulta = aadhi band
- Max DD % (default 60%, panel se) par din band, PAUSE button, mobile alert, journal CSV, agent scorecard
- Guide: `Guides/HedgeFundEA_Guide.md`, set files: `Presets/HedgeFund/` (Default, Fixed lot, Checklist, Safe, Aggressive)

# GoldM1Scalper_25Nov / BTCM1Scalper_25Nov (`Experts/`) – M1 scalper, H1 Fib + SMC, 25 Nov 2026
- **Trend sirf H1 candle close par** (price action): HH + HL = UP, LH + LL = DOWN, warna SIDE; H1 close pichhle swing ke paar = BOS
- **Fibonacci (main):** H1 leg (BUY: swing low → high, SELL: high → low), levels 0 / 0.382 / 0.5 / 0.618 / 0.65 / 0.786 / 1 / 1.27 chart par, entry zone 0.5 – 0.65
- **Support / resistance:** H4, D, 3D, W, 1M, 3M, 6M, Y ki pichhli candle ka O / H / L / C (3M / 6M / Y calendar ke hisaab se)
- **Liquidity sweep:** M1 wick level / H1 swing / M15 equal highs-lows ke paar aur close wapas andar
- **Entry M1 par turant (v2.01):** har naya minute H1 UP = BUY, H1 DOWN = SELL, H1 SIDE = koi naya trade nahi (`InpSideBoth` ON = SIDE me sweep par dono); ek minute me ek side par ek trade, side me max 5 entry; Fib zone aur sweep par bhi entry; `InpEntryMode = sirf Fib zone + sweep` purana tareeka
- **Rokne wale filter:** TP ke raaste me ulta level, ulte sweep ke 15 min baad tak us side, M1 close Fib 1.0 ke paar = us side naya trade nahi (naye leg / trend tak), spread, news, session
- **Exit:** har trade TP (Gold +$1, BTC +$30), breakeven (Gold +$1.5 → +$0.50, BTC +$40 → +$20), pair close, net close; **koi SL / hedge / lock nahi**
- **DCA:** sabse kharab position se Gold $10 / BTC $300 ulta, pehle trade ke lot se, **unlimited** (`InpDCAMax = 0`), margin guard default off (`InpMinMarginLevel = 0`)
- **Liquidity heatmap andar:** swing highs/lows (equal = gehra rang, sweep ho chuke = dhundhle), FVG, levels, volume profile; panel se ON/OFF aur range 12H / 1D / 3D / 1W / 1M / ALL
- Default: FIXED lot 0.01, `InpManageManual = false` (GoldSMCFibEA bhi manual trades sambhalta hai), magic Gold 2511250 / BTC 2511251
- Set files: `Presets/M1Scalper_25Nov/` – 1_Default (plan jaisa, DCA unlimited, koi brake nahi), 2_Safe (DCA max 10, margin 300% guard), 3_Demo_0.10lot (bada demo account), 4_Aggressive (0.05 lot, side me 10 entry, room filter OFF, 24 ghante, sweep block 5 min, leg 0.5 ATR se)

# GoldM1Scalper (`Experts/GoldM1Scalper.mq5`) – M1 scalper, bina hedge
- GoldHedgeScalper **v1.22** jaisa hi: M1 entry (TREND / BOTH), har trade TP +$1, $3 DCA (max 5 per side), BE +$1.5 → +$0.50, pair close, net close, manual trades, panel
- **Hedge ka poora concept hataya:** recovery hedge, step hedge, Smart Hedge Kam, Auto LOCK, news LOCK, LOCK/UNLOCK buttons
- News filter bacha hai (`InpNewsFilter`): badi USD news ke 15 min pehle/baad naya trade aur DCA nahi
- Magic 777555 (GoldHedgeScalper wala hi): EA badalne par khule AUTO/DCA trade chalte rahenge. Purane HEDGE/LOCK trade ko ye EA nahi chhedta (panel par dikhte hain), unhe khud band karein
- Loss me koi auto close nahi: DCA ke baad trade retracement par TP / breakeven / pair close se hi nikalte hain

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

# GoldSMCFibEA (`Experts/GoldSMCFibEA.mq5`) – XAUUSD H1 swing (SMC + Fibonacci)
- Trend H1 = structure (HH/HL) + EMA 21/34/50/200; UP = sirf BUY, DOWN = sirf SELL, side-ways = no trade
- H1 BOS → impulse leg → 0.5–0.7 golden zone pullback → H1 close confirmation (0.618 ke paar close, 0.786 ke paar nahi)
- 10-point confluence grade (H4, D/3D, W/big levels, EMA, RSI(7) div, RSI zone, StochRSI, volume, sweep, MACD) → A / A+ / A++, min grade input
- SL Fib 1.0 − $1, TP 1.272 (strong trend 1.618) min $15, BE +$5 → +$0.50, DCA 3 × $5 (turant, 0.786 tak)
- Fakeout: H1 close 0.786 ke paar → fixed-lot hedge (SL 0.5 ke paar, TP ulta 1.272); main + hedge ≥ +$1 → group close
- Re-entry (BE ke baad) M15 close confirmation, max 2; limits: 7 trade/din, daily SL $, target, lagatar loss, weekly, equity stop
- Liquidity heatmap (12H/1D/3D/1W/1M/ALL), journal CSV, stats panel
- Guide: `Guides/GoldSMCFibEA_Guide.md`, presets: `Presets/GoldSMCFib/`
- **v1.01:** equal lows/highs (M15) ka sweep, point 11 = FVG golden zone me, Smart TP (liquidity se $0.50 pehle, min $15), manual trades isi strategy se (Fib SL/TP agar nahi, BE, 3 DCA, hedge), hedge me DCA OFF (sirf 1 position), group close default OFF
- **v1.02:** manual trades: SL $5–20 (Fib leg, ATR fallback), TP min $15 aur SL×1.5 (max $40), DCA/hedge line risk ke 0.786 par, BUY+SELL dono khule = sirf SL/TP/BE, aapka apna SL/TP EA nahi chhedta, purane manual SL/TP ek baar theek
- **v1.03:** manual trades bilkul EA jaisa: Fib SL (1.0 ± $1), Fib TP (1.272 / 1.618, min $15), DCA 3 × $5 aapke lot se aur BUY+SELL dono side, 0.786 hedge (SL 0.5 + $1, TP 1.272). $5–20 seema ab option (`InpManualLimits`, default OFF)
- **v1.04:** breakeven lock +$0.50 (pehle +$0.20): average se +$5 hote hi SL average + $0.50, EA, hedge aur manual sab trades par

---

# GoldBasketScalperEA – M1 XAUUSD basket scalper (no SL, group profit close)

- **Signals (closed M1 bar):** Close vs EMA200 for trend, EMA7/EMA21 order, pullback into the EMA7–21 zone,
  confirmation candle closing beyond EMA7, RSI(14) > 50 / < 50 or hidden divergence
- **Filters:** spread ≤ 25 pts, EMA7–21 gap ≥ 30 pts, ≤ 3 EMA21 crosses in 15 bars, StartHour–EndHour (server time)
- **Grid:** buys and sells can run together (hedging account), max 10 orders, new order only ≥ 150 pts against the last
  order on that side, fixed 0.01 lot or BaseLot × Multiplier^n
- **Exit:** whole basket closes in one loop when Buy net + Sell net (profit + swap + commission) ≥ $5; optional single-order
  close at $2 when no opposite order is in a loss; no stop-loss on any order
- **Protection:** emergency equity stop (off by default), no new orders above 20% floating DD, max total lots 1.0, close-all switch
- **Risk:** without the equity stop the downside is not capped – test on demo first

## SMCTrendHedgeEA (Gold + BTC + ETH + US Oil)
- **Note:** ScalpSwingMasterEA (below) is the new main EA – run only one main EA per symbol. Remove SMCTrendHedgeEA from every
  chart / VPS and keep its trades open: ScalpSwingMasterEA (v1.01+) takes them over
- **File:** `Experts/SMCTrendHedgeEA.mq5` – guide: `Guides/SMCTrendHedgeEA_Guide.md`
- **Engines:** scalp (H4/H1 bias → M1 entry) + swing (D1/H4 bias → H1 entry), separate magic numbers
- **Entries:** 8 SMC/price-action strategies (+6 tags in v1.12) (sweep+MSS, origin OB, FVG, Fib/OTE, breakout-retest, 3-candle,
  key level/volume profile, EMA 9/21/50), high-probability setups use lot × 5
- **Exit:** profit only – smart trailing, liquidity/level booking, group exit, pairing recovery; no SL/TP
- **Hedge:** same lot, Gold $3 / BTC $100 (scalp), H4 structure break (swing), one hedge per order; hedge trails the move, and after it is booked in profit a re-entry in the original direction is allowed (v1.04); v1.05 smart hedge: no lock, both sides open, trend followed with smart/tight hedge trail, loser managed by pairing / recovery / group exit
- **Protection:** Legs cap, Max DD % close-all + stop, spread filter
- **v1.12:** +5 strategies from the standalone EAs, each with its own tag and ON/OFF input: 1C (1-Candle), SESS (session sweep), ORB (8:00 NY break-retest), CCT (H4/M15/M1 rectangle), LQB (liquidity block), SBO (swing breakout) – all managed by the same hedge / recovery
- **v1.13 aggressive:** `InpAggressive` (more trades: 1C on first tap, SESS/CCT/LQB also in a NEUTRAL trend), `InpHPMinScore` 4, `InpHPWeakBias` – 5X needs micro trend + DXY on side for win rate

## 4 new strategy EAs (Gold) – guide: `Guides/NewStrategies_Guide.md`
| EA | Idea | Chart | Magic |
|---|---|---|---|
| `Experts/Mulham1CandleGoldEA.mq5` | HTF fresh BOS → engulfed candle zone → first tap → LTF MSS / engulfing | M1 (HTF M15) or M5 (HTF H1) | 880100 |
| `Experts/GoldSessionORBM1EA.mq5` | Untested Asia/London/NY levels + 8:00–8:15 AM EST opening range | M1 | 880200 |
| `Experts/CCTRectangleEA.mq5` | H4 direction candle → M15 weakness wick rectangle → M1 close-out | M1 | 880300 |
| `Experts/GoldLiquidityBlockEA.mq5` | No Man's Land filter + external sweep + liquidity block, liquidity targets | any (M15 analysis) | 880400 |

All use SL + TP, risk % or fixed lot, break-even at 1R and trailing, daily loss / equity stop. Presets in `Presets/NewStrategies/`.

## ScalpSwingMasterEA v1.02 (main EA, Gold + BTC + ETH + US Oil) – guide: `Guides/ScalpSwingMasterEA_Guide.md`
- **File:** `Experts/ScalpSwingMasterEA.mq5` – load files `Presets/ScalpSwingMaster/` (SSM_Gold / BTC / ETH / Oil); replaces SMCTrendHedgeEA
- **2 charts per symbol:** chart 1 ScalpSwingMasterEA, chart 2 DDRecoveryScalperEA v1.05 (same symbol, same terminal)

| Symbol | Chart 1 (main) | Chart 2 (recovery) |
|---|---|---|
| XAUUSD | `SSM_Gold.set` – magic automatic 73143112 | `DDRecovery_Gold.set` – magic 990100 |
| BTCUSD | `SSM_BTC.set` – magic automatic 73157290 | `DDRecovery_BTC.set` – magic 990200 |
| ETHUSD | `SSM_ETH.set` – magic automatic 73101447 | `DDRecovery_ETH.set` – magic 990300 |
| USOUSD | `SSM_Oil.set` – magic automatic 73194036 | `DDRecovery_Oil.set` – magic 990400 |

(The SSM magic comes from the symbol name – a suffix like `XAUUSDm` gives another number, shown on the panel.)
- **Inputs (11):** scalp lot, swing lot, 5X multiplier, 2X strong DCA leg, Max DD %, mode (scalp + swing / scalp / swing),
  day target % (lot halves after it), compounding, Telegram token + chat ID, SMCTrendHedgeEA magic (0 = its presets, -1 = off)
- **Scalps (M1 / M5, M5 + H1 trend):** the DDRecovery setup engine (zones, ~36 setups, learning AI, Kelly) + M5 EMA 9/21 system (`E921`)
- **Swings (H1 / H4 closes, H4 EMA21/50 + D1 EMA50 trend):** strong close + relative volume, H1 / H4 wick (closed + live), H1 EMA21/50
  pullback, Fibonacci cluster, H1 BOS, previous-day POC / VAH / VAL, H1 / H4 OB / supply-demand; 5X on sweep / strong close + volume
- **No SL / TP:** maths hedge (GARCH + Cornish-Fisher: scalp 30 min / 1.5-4 ATR M5, swing 1 day / 1.5-4 ATR H4, past a strong zone)
- **Smart DCA:** levels at the strongest zones / Fib clusters (0.40-0.85 of the hedge distance), leg on an M1 rejection with the trend,
  lot paid by pool + basket profit (floor 0.25X), 2X legs by trend score, LIFO, basket trails as one
- **Exits:** trend-score trail (scalp), ATR(H4) + H1 structure trail (swing), swing partials 1/3 at 1.272, 1/3 at 1.618, pullback harvest,
  group profit (scalps), pool pay-down of the oldest anchored loser, news / Friday booking
- **Manual trades** (magic 0, phone too) managed like its own; other EAs' trades never touched
- **v1.01 – old SMCTrendHedgeEA trades** (magic 770100 / 770200 / 770300 / 770400, swing +1) taken over like manual trades (hedge, trail,
  DCA, pool) once it runs nowhere: no chart of it on the symbol, none of its trades opened / closed by it for 30 min, first minute
  after start over. Its hedges stay with their trades (no 2nd hedge); while it runs, its trades and SSM's hedges / legs of them wait
- **v1.02 – fakeout re-entry (FR):** H1 + H4 trend together (EMA21 vs EMA50), the scalp trend (M5 EMAs + H1 close) not with it yet,
  a level swept and taken back within 30 M1 candles (M5 / M15 swing, period / session HLOC, equal highs / lows, CRT, QM, S/R; at most
  3 ATR M5 deep), then an M1 / M5 CISD -> scalps with the H1 / H4 trend for up to 1 hour (CISD candles only, one per M5 candle,
  never 5X, comment `SSM|S|FR|`). Meanwhile that side keeps its normal trail + DCA, the other side gets no new scalps, a tight
  trail and no DCA. Fails on an M1 close past the sweep extreme, an M5 close 0.25 ATR back past the level or a strong M5 trend
  against (then none that way for 30 min)
- **With DDRecovery v1.05:** heartbeats both ways (DDR off -> red panel + push), one new entry per M1 candle and direction for both,
  one DCA leg per M1 candle, busy lock during group closes, DDR's First-Last OFF while SSM runs
- **Broker safety:** volume step / min / max / limit, filling fallback, trade mode, permissions, sessions, retcode cooldowns, margin check
- **Panel buttons:** PAUSE new trades, CLOSE PROFIT, CLOSE ALL (2 clicks)
- **Risk:** no stop-loss – floating loss is capped only by Max DD (0 = off); DCA + 5X can make lots large. Demo first.

## DDRecoveryScalperEA (own chart next to the main EA) – guide: `Guides/DDRecoveryScalperEA_Guide.md`
- **File:** `Experts/DDRecoveryScalperEA.mq5` – load files `Presets/DDRecovery/` (Gold 990100, BTC 990200, ETH 990300, Oil 990400)
- **Inputs:** only Lot, 5X multiplier, Max DD %, Magic
- **Scalper:** M5 EMA trend + H1 confirm; entries at H4 last-5 / D / 3D / W / 1M / 3M / 6M / Y HLOC, S/R, sessions, VWAP,
  round numbers (rejection, sweep, break-retest), EMA pullback, 5-candle breakout, FVG, OB; 5X on strong trend + big zone
- **Exits:** profit only, trend-based smart trail (wide in a strong trend, tight when it turns), group exit; no SL/TP
- **Recovery:** 100% of every profit cuts the oldest losing trade on the symbol; first-last offset; scalp hedge after 2 ATR;
  DD partial hedge (60% of imbalance at 15% DD, trend side only); spike pause; day closes in profit
- **v1.01 (check pass):** fresh scalps are never cut by the pool; daily pool (a day's booked P/L stays >= 0);
  real deal results after commission; locked scalp+hedge pairs paid down in equal lots; trail starts at 0.25 ATR
  when the trend turns and keeps at least 0.15 ATR; DD hedge only when this symbol is in loss; hedge link backed up
  in the comment; 10 s wait after a rejected order; Algo Trading OFF and a second DDRecovery chart shown on the panel
- **v1.02 (learning + news):** MT5 economic calendar news filter (high-impact USD: no new scalps 15 min before to 30 min
  after, winners booked before the news); daily replay of the last ~30 days of M1 with the same rules -> win rate of
  every setup and of the 5X rule; built-in AI (logistic regression, 25 features, tested on the newest 20% and used only
  if it beats the plain win rate; live trades teach it too); optional ONNX model trained by `Python/DDR_TrainONNX.py`
  from the samples the EA saves in `Common\Files\DDR`; lot: 5X only when proven, half lot on weak setups, else 1X
- **v1.03 (maths + price action):** Kalman slope + Hurst exponent (half lot against / mean-reverting, wider trail when
  trending), Kelly lot from the replayed trail's W / L (0.5X when f <= 0, up to 5X only for the proven 5X rule, floor
  0.25X), spread check; 4 trail levels TIGHT / NORMAL / WIDE / SUPER (tight + early start on Kalman / CHoCH / reversal
  against); TREND SHIELD (60% of the net lot on the trend side when Kalman >= 0.30 + Hurst >= 0.55 move against the
  net position, or DD >= 15%; 5 min cooldown); spike pause ends when calm (5-15 min); zones: Fibonacci (M15/H1/H4 legs +
  3M range, OTE), H1/H4 swing S/R + flip, range, OB "A", supply / demand bases, breakers, IFVG, FVG, QML / MPL, EQH / EQL,
  CRT, trendlines, volume profile POC / HVN, chart patterns, broken structure, touch count + confluence; setups SRSI,
  SQZ, FIB, BOS, CISD, RSITL, MAX, PAT, TRI, TBS, CDL (grouped candles), WK, CP, FO, 3D, ABS, HTF and more (36 tags,
  none of them a condition); AI on 71 features (kill zones, macros, SMT, premium / discount, OHLC phase, D1 trend);
  fixes: no stale entry after Algo Trading OFF, shield cooldown, foreign trades out of the shield sum
- **24 hours:** the 23:00 day close (no new scalps, winners booked) is removed; only news / spike pauses stop new scalps
- **Friday rule:** on symbols that close for the weekend (Gold, Oil) no new scalps from Friday 20:00 server and winning
  scalps are booked before the weekend gap; symbols that trade on Saturday (BTC, ETH) keep trading
- **v1.04 (survival + DCA + maths hedge + profit engine):** maths hedge distance = Cornish-Fisher 95% tail quantile x
  GARCH(1,1) sigma of the next 30 min (M5, refitted hourly), 1.5-4 ATR, snapped just beyond a strong zone; auto DCA
  (3 equal-lot legs at 0.382 / 0.618 / 0.786 of the hedge distance, zone-snapped, only while the trend is still with it -
  stops at once when the trend / Kalman turns), basket trails as one on its average price; continuous trend-score trail
  (EMA gap + Kalman + Hurst + efficiency ratio + H4: the better the trend the wider the trail); group profit (scalps +
  hedges closed together after giving back 30% of the net peak); survival shield (shock / margin / stop-out triggers,
  works in spike + news pauses, 60-100% of the net lots, 3-layer ladder, half booked while the move runs); volatility
  targeting on the lot; spread lot rule removed (the replay still pays the real spread)
- **v1.05 (with ScalpSwingMasterEA):** heartbeat (GMT, every 5 s; stops on Max DD / Algo Trading off), First-Last OFF while
  ScalpSwingMasterEA runs (the pool still cuts the oldest losers, SSM's too), shared M1 entry / DCA claims, busy lock, broker
  safety layer (permissions, sessions, trade mode, retcode cooldowns, margin), partial-fill-safe closes, hedge re-send guard,
  Max DD close loop, max 5 closes per tick in a group close, account switch reset, GV cleanup at start; panel line `Main EA`


## XAUUSD StackFlip Compounder EA v1.06 (stack of 7, basket 1:2)
- **File:** `Experts/XAUUSD_StackFlip_Compounder_EA_v1_06.mq5` – hedging account, XAUUSD, any chart (signals read M1 / M15 / H1 themselves)
- **Same logic as v1.05:** N positions per stack, basket stop -1R (15% balance), target +2R (30%), profit trailing from +1R, HTF EMA filter, M1 EMA + RSI entry
- **New:** closed-candle signals, 2nd HTF (H1) must agree, over-extension block (1.5 ATR), RSI cross, cooldown 1 candle after win / 3 after loss,
  lots by ATR risk (capped by 35% free margin), breakeven lock after +1R, flip on opposite signal while in profit, ATR target mode (option),
  close retry lock, broker volume-limit check, no orders while the market is closed, netting warning, restart keeps the trail, panel fixed
- **Removed:** spread rule
- **Stop-out guard:** the stack stop is never more than SL% of the account as it is now (balance, or equity without this stack if lower).
  If other trades or manual losses shrink the account while a stack is open, the stack closes first (`STACK SL (account cap)`).
  In % modes the lots are sized on the lower of balance and equity. Fixed USD mode is unchanged.
- **Stop-out guard (`InpStopOutGuardAdd` = 50):** when the account margin level falls below the broker stop-out level + 50%
  (for example 30% + 50 = 80%), the EA closes its own stack itself, so the broker stop-out never closes EA positions.
  No new stack opens below 1.5x that level. 0 = off.
- **Small account (`InpFitLegsToRisk` = on):** in risk-ATR lot mode, when minimum lot x all legs is more than the planned risk,
  only the legs that fit open (at least 1). Trades never stop.
- **Friday late lots (`InpFridayLotFactor`, 1 = off):** last `InpFridayLateHours` hours of Friday (server time) lots are x factor
  (0.25-1). Target, stop and trail money scale the same way, so the price distances stay the same. Trades never stop.
- **Panel:** guard level, legs of the next stack, stacks today.
- **Presets:** `Presets/StackFlip/` Normal, Safe, SmallAccount, Aggressive (.set, load in the EA Inputs tab).
  Aggressive = 8 legs, stop 20% / target 40%, 50% margin: one losing stack can cost about 20% of balance.
- **BTCUSD:** same EA on a BTCUSD chart. Presets `StackFlip_v106_BTC_*.set` (Normal, Safe, SmallAccount, Aggressive) use Magic 202656
  so they never mix with the gold chart. Slippage is at least 2x the live spread. If the broker trades BTC at the weekend,
  the Friday lot factor is skipped (no weekend gap).
- **Optional (OFF):** rollover no-entry window, daily max loss %
- **Risk:** each losing stack costs about 15% of balance by default. Test on demo first.

## StackFlip Scalper X v2.00 (pure scalping, any symbol) – `Experts/StackFlip_Scalper_X_v2_00.mq5`

Sirf 2 inputs: **Lot size** (fixed) aur **Max daily DD %**. Baaki sab andar built-in hai.

- **Kahan chalta hai:** kisi bhi symbol pe (Gold, BTC, ETH, FX, oil, silver). Har symbol ka apna chart lagao. Magic number symbol ke naam se khud banta hai.
- **Ek symbol, ek chart:** usi symbol ka doosra chart standby me rehta hai.
- **Signal:** sirf band hui M1 candle pe, BUY aur SELL dono, hamesha trend ki direction me. Trend 3 me se 2 se tay hota hai: M5 EMA21/34, M15 EMA21/34, aur M1 close vs EMA50.
- **7 entry triggers:**
  - Holy Grail (ADX 25+)
  - Liquidity sweep + MSS
  - FVG 50% retest
  - Bollinger squeeze release
  - EMA20 pe engulfing
  - RSI-2 dip/rip
  - Inside-bar breakout
- **Anti-chase:** EMA20 se 1.5 ATR se door ho to entry nahi.
- **Pyramid:** wahi fixed lot, sirf running profit me. Break-even lock ke baad har 1 ATR(M5) pe ek add, max 8 adds.
- **Exit (virtual, broker SL/TP nahi):**
  - Phase 1: 2.5 ATR ka cushion, sirf M1 close pe check (wick ignore). Emergency stop 4 ATR pe.
  - Phase 2: 1.5 ATR profit ke baad line = average price + 0.3 ATR.
  - Phase 3: 2.5 ATR ke baad 2 ATR ka chandelier trail. Har add pe 0.15 tight hota hai, kam se kam 1 ATR.
  - Ulta signal aaye to flip.
  - 8 bar tak move na ho aur profit me ho to stagnation close.
- **Max daily DD:** account equity din ki shuruaat se itna % gire to is EA ki trades band hoti hain, aur agle server din tak nayi entry nahi.
- **Stop-out guard:** margin level broker stop-out + 50% se neeche jaye to basket band.
- **Lot account ke liye bahut bada ho** (guard turant close kar deta) to entry bheji hi nahi jati.
- **Kya nahi hai:** spread filter, news/session block, swing trades, sirf ek side wali strategies.
- **Kisi ko nahi chhedta:** doosre EA, manual ya doosre symbol ki trades kabhi close ya modify nahi karta. Netting account pe agar usi symbol pe doosri position khuli ho to trade nahi karta.

High risk hai, pyramiding ke saath. Gap ya spike pe nuksaan socha hua se zyada ho sakta hai. **Pehle demo pe chalao.**

## StackFlip HFT X v3.60 (har minute 3 trade, trend ke saath + 55 scalping setups)

File: `Experts/StackFlip_HFT_X_v3_60.mq5`. Inputs abhi bhi sirf 2: lot aur Max daily DD. Kisi bhi symbol pe chalta hai (gold, BTC, ETH, FX, indices).

- **Minute engine:** har M1 minute me kam se kam 3 asli trade, trend ki direction me, har 20 sec me ek (0-19 s, 20-39 s, 40-59 s). Usi minute me learned strategy ke order bhi gine jaate hain.
- **Trend kaise tay hota hai (4 vote):**
  - H1 trend.
  - M5 close vs M5 EMA21.
  - M5 structure: HH+HL ya LH+LL.
  - M1 close vs EMA20 (EMA20 upar ja raha ho ya neeche).
  - 2 ya zyada vote ek taraf hon to wo trend ka candidate hai. Trend tabhi palatta hai jab 2 band M1 candle lagataar haan kahein.
- **Trend palta to:**
  - Purani side ka basket profit me ho to band.
  - Loss me ho to lock lagta hai (hedge). Loss me band nahi hota.
- **Sabhi asli entry trend ke saath.** Paper learning dono side chalti hai.
- **55 scalping setups (sab M1):** v3.50 ke 20 setups, minute engine (TrendPulse), aur 34 naye:
  - EMA 8/21, triple EMA, Hull, Supertrend, ADX>25, Donchian 20.
  - NR7, failed breakout, ATR expansion, order block, double top/bottom.
  - RSI divergence, StochRSI, Connors, z-score, chop fade, MFI, Williams %R, RSI+BB, Fib 78.6%, climax volume.
  - London/NY overlap, London fix.
  - OB+FVG, breaker block, CHoCH, BOS golden zone, sweep+IOFED 25%, three-drive.
  - Judas swing (Power of 3), round number retest, value area 80%, Kalman snapback, EQH/EQL retest.
  - Swing wale, aur doosre symbol pe chalne wale setup (DXY, silver, funding, CVD) nahi liye.
- **Learned signal:** basket khula ho aur LIVE learned signal usi side aaye, to us signal ke orders basket me jud jaate hain (har strategy ke liye ek minute me ek baar).
- **Lot:**
  - Aapka lot × compounding × martingale step.
  - × volatility (ATR shaant ho to bada lot, tez ho to chhota; 0.5 se 1.5 guna).
  - × half Kelly (paper trades se; 0.5 se 1.5 guna).
- **Risk budget:** khule basket ka risk (2u stop pe) equity ke 3% se upar gaya to naya order chhote lot se khulta hai, broker ke min lot tak. Trade rukta nahi. Gold aur BTC dono chal rahe hon to ye 3% dono me bant jaata hai.
- **Smart DCA:** basket 0.5u se zyada loss me ho to minute wale trade min lot se lagte hain, aur learned signal 1 hi order jodta hai.
- **60/40 entry:** 3 ya zyada orders ka stack ho to 60% abhi lagta hai. Baaki 40% tab lagta hai jab price 0.3 ATR peeche aaye, ya 5 minute baad.
- **Exit:** v3.40/v3.50 jaise hi. Sirf profit me close: trail, profit lock aur time exit. Loss wala basket lock hota hai, pool se chukaya jaata hai, max 5 lock.
- **Panel:** `Trend BUY (votes +3/4) | this minute 2/3 trades`, lot factors, aur 55 me se top 16 strategy. Saari strategy CSV me milengi.
- **Restart:** 40% wala bacha order restart pe chhoot jaata hai. Purani side ka basket mile to trend rule use band ya lock karta hai.

**Seedhi baat (zaroor padho):**
- Har minute 3 trade matlab din me lagbhag 4300 trade, aur har trade pe spread katta hai.
- Gold pe 0.01 lot aur $0.20 spread ho to sirf spread lagbhag $860 roz banta hai. 0.1 lot pe lagbhag $8,600 roz.
- Simulator ke random market me v3.60 ka account v3.50 se kai guna tez gira, jaise $10k ka account 6 din me $2.3k. (Simulator ka P/L asli market ka andaaza nahi hai, ye sirf bug pakadne ke liye hai.)
- Pehle demo pe chalao. Lot 0.01 se shuru karo, Max DD 20-30% rakho. Profit ka koi promise nahi.

## StackFlip HFT X v3.50 (v3.40 + compounding lot)

File: `Experts/StackFlip_HFT_X_v3_50.mq5` (v3.40 ki jagah lagao, dono ek saath mat chalana). Inputs wahi 2.

- **Compounding (video wala tareeka):** lot account ke saath badhta aur ghatta hai.
  - Lot = `InpLotSize` × (abhi ka balance / shuru ka balance).
  - Balance aur equity me jo kam ho, wahi gina jaata hai. Isliye locked loss ya drawdown me lot apne aap chhota ho jaata hai.
  - Example: 0.10 lot, $10,000 se shuru. $15,000 pe 0.15, $20,000 pe 0.20, aur $8,000 pe 0.08.
  - Martingale isi lot ke upar lagta hai (1.5×, max 4 step).
  - 2% risk cap aur margin check pehle jaise lage rehte hain.
- **Shuru ka balance** global variable `HFX_<magic>_CB` me save hota hai. Dobara 1× se shuru karna ho to MT5 me F3 dabakar ye variable delete karo. Deposit ya withdrawal se bhi lot badalta hai.
- **Dashboard:** `Lot 0.10->0.15 next 0.22` (aapka lot → compounded lot → agla lot martingale ke saath).
- **Trade nahi rukta:** spread ka koi rule nahi hai (spread sirf exit ki doori tay karta hai). Badi M1 candle (spike) wala 3 min ka pause hata diya.
- **Entry ab sirf in cheezon pe rukti hai:**
  - Aapka Max DD.
  - News (aapne maanga tha).
  - Broker ka margin ya volume limit, kyunki wahan broker order reject kar deta.
  - 60 basket positions ki cap.
  - Har strategy pehle paper pe saabit hoti hai (learning).

**Video ke baare me seedhi baat:** $34 se $11,859, lagbhag 40 minute me. Isme margin level 226% dikh raha hai, yaani bahut bada risk. Aise promo video me aksar sirf jeetne wale din dikhaye jaate hain. Main uska code nahi dekh sakta, isliye sirf compounding wala tareeka joda hai. Compounding jeet ko bhi badhata hai aur haar ko bhi. Pehle demo. Profit ka koi promise nahi.

## StackFlip HFT X v3.40 (martingale + hedge lock + recovery + partial booking + smart trailing)

File: `Experts/StackFlip_HFT_X_v3_40.mq5` (v3.30 ki jagah lagao). Inputs wahi 2: `InpLotSize`, `InpMaxDailyDDPct`.

- **Profit me hi exit:** trailing, profit lock aur time exit sirf profit me band karte hain. Trail line ke neeche aakar basket loss me ho to EA rukta hai: profit me aaye to band, avg − 2u tak jaaye to lock.
- **Hedge lock:** 2u stop par (aur loss me H1 flip, news ya day lock par) basket band nahi hoti. Utne hi lot ka ulta order lag jaata hai, aur loss wahin ruk jaata hai. Max 5 lock. 6th loss par, ya netting account par, normal stop se band hota hai.
- **Recovery pool (naya profit se purana loss):** har profit wala close aur partial booking pool me jaata hai. Pool sabse purane lock ki losing leg aur uske hisse ka hedge saath me band karta hai. Sab lock saaf → pool 0, martingale 1×.
- **Partial booking:** +1u pe basket ka 30%, +2u pe 30% aur (har order se barabar hissa, average nahi bigadta). Baaki trailing pe.
- **Smart trailing:** H1 trend saath ho to trail pichhle 3 M1 candle ke swing low/high se 0.2u peeche (trend ko jagah). Max 3u. Warna 1u. Average + 0.3u se neeche kabhi nahi.
- **Martingale (limit ke saath):** loss ke baad agla lot 1.5×, max 4 step: 0.10 → 0.15 → 0.22 → 0.33 → 0.50. Har jeet pe ek step neeche, sab lock saaf hone pe 1×. Ek order equity ka 2% se zyada risk nahi karta (lot apne aap chhota ho jaata hai).
- **Max DD aur stop-out guard sab kuch band karte hain, locks bhi.** Max DD 0 mat rakhna, 20–30% rakho.
- **Dashboard:** Recovery line (locks, locked loss, pool), Martingale step, agla lot, aur basket ka booked profit.

**5-pass review ke fixes (same file, v3.40):**
- Lock wala ticket ab tabhi list se hatta hai jab history me uska close deal mile (ya EA ne khud band kiya ho). Connection kuch der toote to locks basket me wapas nahi aate.
- Profit ka hisaab poore trade ka: partial booking ka profit bhi gina jaata hai. Total profit me ho to close, total loss me ho tabhi lock.
- Locks wali positions ab 60-position cap me nahi ginti. Isliye locks khule hon tab bhi scalping chalti rehti hai. Broker ki limit sab positions pe lagti hai.
- Max DD ya stop-out guard lage to martingale wapas 1× ho jaata hai (agla din chhote lot se).
- Loss wala close pool ka paisa kam karta hai (hisaab sahi rehta hai).
- Partial booking ke baad usi tick ka purana P/L use nahi hota (double count fix).
- Netting account pe partial booking off.
- Doosra chart (standby) lock list ko nahi chhedta.
- Lock balance aur pay-back me broker ka min lot dhyan me rehta hai (reject nahi).

**Seedhi baat:** hedge lock loss ko rokta hai, mitata nahi. Locked loss equity me dikhta rehta hai aur swap lagta hai. Martingale ke baad lot bade hote hain, aur lambe ulte trend me nuksaan tez hota hai. Test me chhote account (2000) pe Max DD 20% roz hit hua. Pehle demo. Profit ka koi promise nahi.

## StackFlip HFT X v3.30 (v3.20 + news filter)

File: `Experts/StackFlip_HFT_X_v3_30.mq5` (v3.20 ki jagah lagao)

- **News (MT5 economic calendar, sirf high impact):** USD aur symbol ki currencies.
  - News se 30 min pehle se 30 min baad tak koi nayi asli entry nahi, stack ya pyramid add bhi nahi.
  - Khule trades news se 2 min pehle band ho jaate hain.
  - Paper learning chalti rehti hai.
  - Dashboard pe agli news aur PAUSE dikhta hai.
  - Strategy Tester me calendar nahi hota, isliye wahan news filter off rehta hai.
- **Doosre trades:** EA sirf apne symbol + apne magic wale trades ko chhoota hai. Manual, doosre EA ya doosre symbol ke trades ko nahi. DD aur guard bhi sirf apne trades ginte hain.
- **Lot 0.1:** gold pe ek order ka 2u stop lagbhag $10 hota hai (ATR pe nirbhar). 2% risk budget ki wajah se 10 orders ke liye kareeb $5,000 equity chahiye. Kam equity pe orders apne aap kam ho jaate hain.

## StackFlip HFT X v3.20 (H1 trend stack + money protection)

File: `Experts/StackFlip_HFT_X_v3_20.mq5` (v3.10 ki jagah lagao; dono ek saath mat chalana)

**Inputs (sirf 2):** `InpLotSize`, `InpMaxDailyDDPct`. Baaki sab andar bana hai.

**Nayi H1 trend strategies (17–19):**
- H1 trend ka matlab: chalti H1 candle aur H1 EMA21, dono ek taraf (bullish ho to sirf BUY).
- Strength 1/2/3 pichhli H1 candle aur H1 ADX (20/30) se tay hoti hai. Har strength alag strategy hai, aur learning dekhti hai kaun si kamaati hai.
- Entry: har M1 candle jo trend ki taraf close ho.
- Trade profit me trailing pe ho, to har nayi trend wali M1 candle pe aur orders lagte hain (stack).
- H1 trend ulta hote hi sab band.

**Asli ETH data ka test (pehle):** H1 trend + M1 entries spread 0.5 pe +0.08R, lekin 1.0 pe −0.21R. "Bahut strong trend" wale trades sabse zyada haare. Isliye orders trend ki taqat se nahi, **saboot se** badhte hain.

**Paisa bachane wali cheezein (sab andar, koi input nahi):**
- **Orders saboot se:** paper score 0.3/0.5/0.8 pe 3/6/10 orders, warna 1.
- **Risk budget:** ek entry ke saare orders ka stop pe loss equity ke 2% se zyada nahi. Ek stack add ka trailing line pe loss 1% se zyada nahi. Zyada ho to orders kam ho jaate hain (min 1).
- **Asli result ka check:** kisi strategy ke 3 asli loss lagatar → 60 min sirf paper. 10 asli trades ka average minus → 4 ghante sirf paper.
- **Din ka profit lock:** aaj ka apna profit 1% se upar jaake aadha wapas aaye → trade band, phir baaki din har signal pe sirf 1 order (scalping chalta rahega).
- **Spike guard:** M1 candle 3×ATR se badi ho → 3 min tak nayi asli entry nahi (paper chalta rahega).
- **Position cap:** max 60 positions (broker ki limit kam ho to usse kam).
- **Burst stop:** stack ka koi order fail ho (price badla ya broker busy) to baaki orders usi waqt ruk jaate hain.

**Dashboard:** H1 trend aur strength, Protect line (day lock, spike, kitni strategies paper pe rukin), aur pichhle stack me kitne orders lage.
**CSV:** asli trades ka hisaab bhi (real_trades_window, real_avg_R).

**Dhyan rahe:** 10 orders = 10 guna risk. Win rate orders ki ginti se nahi badhta. Pehle demo. Profit ka koi promise nahi.

## StackFlip HFT X v3.10 (17 scalping strategies + smarter learning)

File: `Experts/StackFlip_HFT_X_v3_10.mq5` (v3.00 ki jagah lagao; dono ek saath mat chalana)

**Inputs (sirf 2):** `InpLotSize` aur `InpMaxDailyDDPct` (0 = off). Koi spread rule nahi, koi session ya news block nahi.

**Playbook se sirf pure M1 scalping strategies li hain (swing wali sab hata di):**
- Pehle ki 8: TickBurst, HolyGrail, Sweep+MSS, FVG-CE, Squeeze, Engulf, RSI2, InsideBar
- Nayi 9:
  - ORB-Retest: London 08:00 aur NY 13:30 UTC ke pehle 15 min ka range, breakout ke baad edge ka retest
  - AsiaBreak: Asian range (00:00–07:00 UTC) ka pehla strong breakout
  - PDH/L-Sweep: pichhle din ka high/low wick se toda aur andar close
  - EQ-Raid: equal highs/lows (liquidity) ka raid aur andar close
  - SFP: 10-bar high/low ka swing failure
  - Pin@Level: key level pe pin bar. Levels: Y/6M/3M/M/W/3D/D ka OHLC aur round number
  - IFVG: inverse FVG ka retest
  - BB-Fade: Bollinger outer band se wapsi
  - VWAP-2SD: din ke VWAP ke 2-sigma band se wapsi

**Learning (koi shart nahi, sirf learning):**
- Har signal pehle **paper pe** trade hota hai, spread ke saath.
- Har strategy 4 haalat me alag seekhti hai (68 arms):
  - bada bias ke saath ya khilaaf (EMA21 on D1/3D/W1, 3 me se 2 vote)
  - market trend me ya chop me (M5 ADX + Choppiness)
- **LIVE (asli paise) sirf tab**, jab ye sab sach hon:
  - strategy ke 20+ aur us haalat ke 10+ paper trades ho chuke hon
  - poori history ka average +0.20R ya usse upar ho
  - proof test pass ho: average − 1 standard error > 0, yaani lucky streak se LIVE nahi hoga
  - haal ka score bhi positive ho
- Score girte hi strategy wapas TEST pe. v3.10 ki learning nayi shuru hoti hai.

**Dashboard:** Bias (D1/3D/W1), Regime (trend/chop, ADX, CHOP), aur har strategy ke paper trades, **jeet %**, avg R aur kitni haalat me LIVE.

**CSV report:** har 15 min me `MQL5/Files/HFX_<symbol>_<magic>.csv` banti hai. Usme har strategy ke trades, win %, avg R, haal ka R, total R, max DD aur har haalat ka hisaab hota hai.

**Exits, pyramid, DD aur safety** v3.00 jaise hi hain (neeche dekho). Naya: broker filling type mana kare (10030) to EA agla filling type try karta hai.

**Dhyan rahe**
- Session times UTC me hain. Strategy Tester me MT5 TimeGMT = server time deta hai, isliye tester me ORB aur Asia ka time broker offset jitna khisak sakta hai. Live me sahi hai.
- Asli data pe zyadatar M1 setups spread ke baad minus me the. Isliye EA tab tak asli trade nahi leta jab tak paper pe edge saabit na ho. Ho sakta hai pehle 1–2 din koi LIVE trade na aaye.
- Pehle demo. Profit ka koi promise nahi.

## StackFlip HFT X v3.00 (tick scalper + learning, any symbol)

File: `Experts/StackFlip_HFT_X_v3_00.mq5`

**Inputs (sirf 2):** `InpLotSize` (fix lot, har entry aur har pyramid add) aur `InpMaxDailyDDPct` (0 = off).
- DD sirf **is EA ke apne trades** ka hai: aaj band hue apne trades ka P/L + khule apne trades ka P/L, din ki shuru wali equity ke % me. Doosre EA ya manual trades ka loss nahi ginta.
- Stop-out guard bhi tabhi apne trades band karta hai jab margin kam ho **aur** apne trades loss me hon.

**Kaise chalta hai**
- Har tick padhta hai. 8 strategies, BUY aur SELL dono. Koi fix shart nahi (trend rule, ADX gate, anti-chase nahi).
  - 0 TickBurst (HFT): 5 sec me tick momentum + 20 sec ka micro breakout
  - 1 HolyGrail, 2 Sweep+MSS, 3 FVG-CE, 4 Squeeze, 5 Engulf@EMA20, 6 RSI-2, 7 InsideBar (M1 closed candle)
- Trade band hote hi 1 sec baad agla trade le sakta hai. Panel me "Signals seen" line batati hai kitne signal aaye aur live spread kitna hai.
- **Learning (shadow / paper):** har strategy ka har signal pehle **kaagaz pe** trade hota hai (bina paise), wahi exits aur spread ke saath. Har strategy ke 2 hisse hain: trend ke saath aur trend ke khilaaf (16 arms).
  - Asli trade sirf wahi arm leta hai jiske 20+ paper trades ho chuke hon aur score +0.20 ya usse upar ho: **LIVE**.
  - Score girte hi arm wapas **test** pe chala jaata hai. Paise sirf saabit hui strategy pe lagte hain.
  - 2 LIVE signal ek saath aayein to better score wala liya jaata hai. Score restart ke baad bhi yaad rehta hai.
  - Shuru me koi strategy LIVE nahi hoti, isliye pehle kuch ghante EA sirf paper pe seekhta hai. Dashboard pe "LEARNING ON PAPER" dikhega.
- **Profit exit (learned):** har arm yaad rakhta hai ki uske trade aam taur pe kitna chalte hain (MFE). Uske 80% pe trailing 0.5u tight ho jaati hai: "PROFIT LOCK".
- **Exits (virtual, har tick):**
  - stop 2u
  - +1u ke baad trailing 1u, kam se kam average + 0.3u lock
  - time stop: tick trade 90 s (agar +1u ho) / 180 s, M1 trade 6 min (agar +1u ho) / 10 min
  - flip sirf fresh trade pe, aur sirf better score wale arm pe
- **Pyramid:** trailing chalu ho to har 1.5u pe same lot add, max 5.
- **Dashboard:** chart pe rangeen panel: ACCOUNT (lot, aaj ka P/L, trades W/L, win %), MARKET (trend, spread, unit, signals), POSITION (side, lot, P/L, mode, line, strategy, status) aur LEARNING table (har strategy ke paper trades, score aur LIVE/test).
- **Safety:**
  - orders me 0.5 s gap; broker "too many requests" bole to 30 s ruk jaata hai
  - stop-out guard, margin check, max lot split, filling auto, market band ho to order nahi
  - 1 symbol = 1 chart, magic symbol se banta hai

**Dhyan rahe**
- Ye exchange wala HFT nahi hai. MT5 retail me 10–200 ms latency hoti hai.
- Har trade pe spread aur commission lagta hai, isliye result cost pe tika hai. Kam spread aur ECN wala account chahiye.
- Kuch broker seconds wale trades allow nahi karte aur profit cancel kar sakte hain. Apne broker ke rules dekho.
- Tester me "Every tick based on real ticks" hi use karo.
- Pehle demo. Profit ka koi promise nahi.
