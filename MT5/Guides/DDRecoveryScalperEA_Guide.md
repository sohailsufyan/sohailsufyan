# DDRecoveryScalperEA v1.03 – Guide (Hinglish)

Ye EA **alag chart** pe chalta hai, us symbol ke main EA (SMCTrendHedgeEA) ke saath. Kaam:
trend me scalping karke profit kamana, aur **har profit se sabse purane loss wale trade ko kaatna**.
**No SL, no TP.** Har close sirf profit me hota hai.

**v1.03 me naya:**
- **24 ghante trading** – 23:00 wala day close hata diya.
- **Friday rule** – Gold / Oil pe Friday 20:00 server ke baad naye scalp band, profit wale book (BTC / ETH 24/7 pe OFF).
- **Maths:** Kalman filter (trend ki speed), Hurst exponent (market trending hai ya ulta-palta), Kelly (lot kitna).
- **Trend Shield:** price net position ke against tezi se chale to DD ka wait kiye bina 60% shield.
- **4 trail level:** TIGHT / NORMAL / WIDE / SUPER.
- **Bahut saare naye zones aur setups** (Fibonacci, order block A, supply/demand, breaker, IFVG, QML, CRT,
  liquidity, trendline, volume profile, chart patterns, BOS / CHoCH, CISD, SMT, kill zones …).
- **AI ab 71 cheezein dekhta hai** (pehle 25). Inputs abhi bhi sirf 4.

> **Shart koi nahi:** koi indicator ya pattern trade ko **rokta nahi**. Trend ki direction me koi bhi **ek** setup
> kaafi hai. Baaki sab sirf (1) setup ke tag, (2) AI ke features aur (3) lot size ke liye hai.

---

## Install (4 symbol, 4 chart)
1. `DDRecoveryScalperEA.mq5` ko `MQL5/Experts` me daalo → MetaEditor me **F7**.
2. Har symbol ka **ek naya chart** kholo (koi bhi timeframe, M1 achha) – XAUUSD, BTCUSD, ETHUSD, USOUSD.
3. EA lagao → Inputs → **Load** → us symbol ki file:

| Symbol | Load file | Magic |
|---|---|---|
| Gold | `Presets/DDRecovery/DDRecovery_Gold.set` | 990100 |
| BTC | `Presets/DDRecovery/DDRecovery_BTC.set` | 990200 |
| ETH | `Presets/DDRecovery/DDRecovery_ETH.set` | 990300 |
| US Oil | `Presets/DDRecovery/DDRecovery_Oil.set` | 990400 |

4. Algo Trading ON. Hedging account chahiye. VPS best (laptop band = EA band).
5. **History:** Tools → Options → Charts → "Max bars in chart" kam se kam **100000** rakho (learning ko M1 ka
   ~30 din ka data chahiye).
6. **SMT ke liye (optional):** Gold chart ke liye **XAGUSD**, BTC ke liye **ETHUSD**, ETH ke liye **BTCUSD** Market Watch
   me ho (EA khud select karta hai; na mile to SMT bas OFF – kuch rukta nahi).

**Zaroori:** har chart ka magic alag ho (shield `magic+1` use karta hai). Main EA ke magic (770100 / 770200 …) se kabhi same mat rakhna.

## Inputs (sirf 4)
| Input | Default | Matlab |
|---|---|---|
| Lot | 1.00 | Har scalp ka base lot (1X) |
| High-probability multiplier | 5.0 | 5X rule poora **aur** learning se proven → Kelly ke hisaab se 1X se 5X tak |
| Max DD % | 0 (OFF) | Account DD itna hua → is EA ke trade band + EA ruk jayega (main EA ke trade nahi chhuta) |
| Magic | 990200 | Har chart pe alag (set file wala use karo) |

Baaki sab andar se ATR ke hisaab se chalta hai – har symbol pe khud adjust.

---

## 1. Trend (direction ka akela rule)
- **M5 EMA 9 / 21 / 50** stack: 9 > 21 > 50 = BUY, ulta = SELL.
- **H1 confirm:** H1 close EMA50 ke upar = buy side, neeche = sell side. M5 aur H1 alag → **NO TREND** (koi naya scalp nahi).
- **STRONG:** EMA21–EMA50 gap ≥ 1 × ATR(M5) **aur** M15 bhi usi side → 5X rule ke liye ready.
- Scalp **sirf trend ki direction** me. Ye rule wahi hai.

## 2. Maths (naya)
| Cheez | Kya hai | Kahan use |
|---|---|---|
| **Kalman** | M1 closes pe "local linear trend" filter – price ki asli speed (ATR(M1) per candle). ≥ 0.17 = direction, ≥ 0.30 = tez move | Trade ke against (≤ −0.17) → **half lot** + **tight trail jaldi start**. Shield ka trigger |
| **Hurst** | 1024 M1 closes, lag 4–64. ≥ 0.55 = trending, ≤ 0.45 = ulta-palta (mean reverting), beech = random | ≥ 0.55 → **wide trail**. ≤ 0.45 → **half lot** |
| **Spread** | Target 0.6 × ATR(M5) < 3 × spread | **Half lot** (spread profit kha jayega) |
| **Kelly** | Learning ke replay se W (average jeet) aur L (average haar) ATR me. f = p − (1 − p) / (W / L) | Lot ka faisla (section 6) |

## 3. Reaction zones
**Slow zones (har H1 bar pe):**
- H4 pichhli 5 candles, **D, 3D, W, 1M, 3M, 6M, Y** ka High / Low / Open / Close (jitna bada, utna weight).
- Sessions (Asia / London / NY – aaj + kal), M15 S/R.
- **H1 / H4 swing S/R** – 2+ reaction wale level. High aur low dono ek jagah = **S/R FLIP** (zyada weight).
- **H1 range** top / bottom (24 candles 3.5 ATR ke andar).
- **Fibonacci** 38.2 / 50 / 61.8 / 70.5 / 78.6 / 88.6 – H1 aur H4 ka aakhri leg + **3 mahine ki range**.
  38.2 kam weight, 61.8 achha, **70.5–88.6 bahut achha (OTE)**.
- **Order block** H1 / H4 – leg ki shuruaat wala **"A" OB** zyada weight, baad wale (B / C) kam. Edge + 50%.
- **Supply / Demand** H1 / H4 – base (1–3 chhoti candles) **RBR / DBR / DBD / RBD**. Fresh zone (kabhi test nahi hua) zyada weight.
- **Breaker** (edge / wick + 50%), **Inverse FVG**, H1 **FVG** (edge + 50%).
- **QML / MPL** (Quasimodo) – aakhri aur ek swing pehle wala (late retest).
- **EQH / EQL** – equal highs / lows = liquidity.
- **CRT** – pichhli H1 / H4 / D1 candle ka High / Low / 50%.
- **H1 trendlines** (2+ touch). Toot gayi to side badal leti hai (broken TL retest).
- **Volume profile** – kal ka **POC**, is hafte ka **POC + HVN** (tick volume).
- Har zone ka **touch count** (kitni baar price aaya) gina jata hai.

**Fast zones (har M5 bar pe):**
- M15 Fibonacci, M15 CRT, **broken structure** M5 / M15 (purana HH / LL jo toota aur hold hua → pullback zone).
- M15 EQH/EQL, QML, breaker, IFVG, FVG.
- **Chart patterns (M15):** double bottom / top (V twin / W / M), H&S + inverse, rectangle, ascending / descending
  triangle, symmetrical triangle / pennant, falling / rising wedge, flags / channels → neckline / boundary.
- Plus: daily VWAP, round numbers (Gold 10, BTC 1,000, ETH 50, Oil 1).

**Structure (har M5):** BOS M5 / M15, CHoCH, M5 FVG, M15 range ka fake-out, three drives, H4 sweep, H4 dealing range
(premium / discount), D1 trend (SMA20), din aur H4 candle ka OHLC / OLHC phase.

## 4. Entry setups (har closed M1 candle, sirf trend ki direction, **koi ek kaafi**)
| Tag | Setup |
|---|---|
| `PB` | M1 EMA9 tak pullback, phir trend ki taraf close |
| `BO` | Pichhli 5 candles ke paar strong close |
| `LVL` | Zone pe rejection (wick / engulfing / candle pattern / wicks / compression) |
| `SWP` | Liquidity sweep: zone ke paar wick, wapas andar close (POI pe = strong zone) |
| `BRT` | Zone ka break, phir retest aur paar close |
| `VWAP` `FVG` `OB` | VWAP / FVG / order block pe reaction |
| `FIB` | Fibonacci OTE (61.8–88.6) pe reaction |
| `SD` `BRK` `IFVG` `QM` `TL` `VP` `STR` `CRT` | Us type ke zone pe reaction / sweep |
| `PAT` `TRI` | Chart pattern / triangle ka breakout ya retest |
| `TBS` | Turtle body soup: CRT level ke paar body close, phir wapas andar |
| `CDL` | Candle pattern zone pe: grouped candles (2–3 candle mil ke pin bar), morning / evening star, tweezer, piercing |
| `WK` | Ek level pe 2+ wick rejection (2R / 2S) |
| `CP` | Compression: chhoti candles step-by-step zone ki taraf |
| `SRSI` | Stoch RSI oversold / overbought se cross |
| `SQZ` | Bollinger Keltner ke andar (squeeze), phir breakout |
| `BOS` | M5 / M15 break of structure trend ki taraf |
| `CISD` | Change in state of delivery (M1 / M5) |
| `RSITL` | RSI ki trendline break |
| `MAX` | SMA 10/20 cross ya SMA20 pullback, SMA200 ki sahi side |
| `FO` | M15 range ka fake-out |
| `3D` | Three drives ke baad palat |
| `ABS` | Volume absorption: bada volume par price aage nahi gaya, phir uske paar close |
| `HTF` | H4 sweep + M5 shift (BOS) + FVG |
| `+DIV` `+VOL` `+MACD` | Confirmation (RSI divergence / volume spike / MACD) |

- **A+** = sweep + BOS + FIB + OB/SD/breaker, ya `HTF` → 5X rule ka candidate.
- Saamne bilkul paas W-ya-bada HLOC zone ho to skip (BO / BRT breakout ho to nahi).
- Order comment: `DDR|HP|p81|LVL+SWP+FIB…` – `HP` = 1X se bada, `LO` = 1X se chhota, `p81` = probability 81%.

## 5. Learning + AI
EA load hone ke ~1 minute baad **background me** seekhta hai, phir **roz ek baar** (tester me hafte me).
- **Replay:** pichhle ~30 din ka M1 data, **wahi rules aur zones** jo us waqt the (Kalman / Hurst bhi wahi).
- **Har signal ka result EA ke tareeke se:** 0.6 ATR profit (trail shuru) pehle = **WIN**, 2 ATR against (hedge) pehle = **LOSS**.
  WIN wale ka trail bhi chala ke dekha jata hai kitna booked hota → **W**. Hedge = −2 ATR → **L**. Yahi Kelly me jata hai.
- Har tag ka win rate, 5X rule ka win rate.
- **AI (logistic regression, 71 features):** trend, candle, RSI (M1 + M5), Stoch RSI, MACD, squeeze, Kalman, Hurst,
  spread, zone weight / confluence / touch count, premium-discount, kill zone, macro time, SMT, SMA200, SMA cross,
  D1 trend, OHLC phase, H4 sweep, A+, aur saare 36 tags.
  Naye 20% data pe test – plain win rate se behtar tabhi **AI ON**. Live trades se bhi seekhta hai.
- **ONNX (optional):** `python MT5\Python\DDR_TrainONNX.py` (pip: `numpy pandas scikit-learn skl2onnx onnx`).
  Script ab features khud ginta hai (71). **Purana v1.02 ONNX model (25 features) v1.03 me nahi chalega** – script dobara
  chalao, warna EA khud built-in AI pe chalta hai (log me message aata hai).

## 6. Lot ka faisla (trade kabhi block nahi – sirf lot)
1. **Kelly:** f = p − (1 − p) / (W / L)
   - Learning abhi nahi hui → **1X**
   - f ≤ 0 → **0.5X**
   - f > 0 → **1X**; 5X rule + proven (5X rule ke 30+ signal, win rate ≥ normal) ho to 1X se **5X tak** (f = 0.20 pe poora 5X)
2. Phir ye **multiply** hote hain: Kalman against × 0.5, Hurst ≤ 0.45 × 0.5, spread bada × 0.5.
3. Kabhi **0.25X se kam nahi**.

## 7. News filter (MT5 economic calendar)
- USD (aur symbol ki currencies) ki **high-impact** news: 15 min pehle → 30 min baad naye scalp aur shield band.
- News se pehle profit wale scalp book. Hedge / recovery chalti rehti hai. Tester me calendar nahi → filter OFF.

## 8. Exit – sirf profit, 4 trail level
| Level | Kab | Distance |
|---|---|---|
| **TIGHT** | Trend ulta / gaya, Kalman against, CHoCH ya reversal pattern trade ke against (15 min) | 0.15 ATR (trail **0.25 ATR** pe hi start) |
| **NORMAL** | Default | 0.35 ATR ya peak ka 10% |
| **WIDE** | Strong trend **ya** Hurst ≥ 0.55 | 0.6 ATR ya peak ka 20% |
| **SUPER** | Strong + Hurst trending + Kalman saath | 0.9 ATR ya peak ka 30% |

- Trail **0.6 ATR** profit ke baad start. Chalu hone ke baad kam se kam **0.15 ATR** (peak ka max aadha) bachta hai.
- Profit **commission ke baad** gina jata hai.

## 9. Trend against jaye to
1. Profit me hai → tight trail, book.
2. 2 ATR (M5) ulta → **same lot hedge** (`DDRH<ticket>`), hedge profit me book → pool, re-hedge, group exit – v1.02 jaisa.
3. Naye scalp sirf naye trend ki direction me.

## 10. Recovery + Trend Shield
- **Pool:** har booked profit ka 100% → **sabse purane loss wale trade** ka utna hissa close (2% slippage bacha ke).
  Pool roz ka. Naya scalp kabhi nahi kata jata.
- **First-Last**, scalp hedge, group exit – v1.02 jaisa.
- **TREND SHIELD (naya, magic+1, comment `DDR|SHIELD`):** is symbol pe floating loss **aur** price net position ke
  against tez chal raha (**Kalman ≥ 0.30 + Hurst ≥ 0.55 + EMA trend** usi taraf) → net lot ka **60%** trend ki side,
  **DD ka wait nahi**. Account DD ≥ 15% pe bhi (trend side, comment `DDR|DDHEDGE`).
  - Ek time pe ek. Band hone ke baad **5 min cooldown**.
  - News / spike pause me naya shield nahi.
  - ATR(M15) pe trail, profit me book → pool.
- **Spike pause:** M1 candle > 3 × ATR → naye scalp / shield band. Volatility normal (aakhri 3 candles chhoti) hote hi
  khatam – **kam se kam 5, zyada se zyada 15 min**.

## 11. 24 ghante trading + Friday rule
- EA **24 ghante** chalta hai – raat ko koi stop nahi, koi zabardasti booking nahi. Har trade apne trail se band hota hai.
- Naye scalp sirf thodi der rukte hain: **news** (15 min pehle → 30 min baad) aur **spike pause** (5–15 min).
- Market band ho (Gold ka daily break, weekend) to broker ticks nahi deta – EA bas intezaar karta hai.

**Friday rule (weekend gap se bachav):**
- Sirf un symbols pe jo **weekend band** hote hain (Gold, Oil). EA khud check karta hai – jo symbol **Saturday ko bhi
  trade** hota hai (BTC, ETH 24/7) uspe Friday rule **OFF**, wo normal chalta rehta hai.
- **Friday 20:00 server** ke baad: **naye scalp band**, aur **profit wale scalp book** → pool (weekend gap profit na kha jaye).
- Loss wale scalp, hedge aur shield **khule rehte hain** (no SL rule – loss me kuch band nahi hota; hedge / shield
  weekend pe protection dete hain).
- Monday market khulte hi sab normal.
- Panel status: `FRIDAY 20:00+ : no new scalps, winners booked (weekend)`. EA load hone pe log me "Friday rule ON / OFF".
- Har close profit me + pool roz ka (00:00 server pe 0) → din ka booked P/L minus nahi hota (Max DD / badi slippage chhod ke).

## 12. Panel (18 line)
| Line | Kya dikhata hai |
|---|---|
| Trend | BUY / SELL / NO TREND, strong, trail level |
| **Maths** | Kalman slope (up / down / flat), Hurst (trending / random / mean-rev), reversal seen |
| Scalps / **Shield** / Main | lots, net; shield ready / cooldown |
| Pool / DD / Status | pool, aaj ka booked, recovered, DD, status |
| AI | learning % ya signals, win rate, AI ON / no edge, ONNX |
| **Kelly** | W / L, b, aakhri f, lot multiplier |
| Signal / Live / News | aakhri signal + lot ki wajah, live results, agli news |
| Above / Below / Last | nearest zone, aakhri action; footer me zones ki ginti aur SMT symbol |

## 13. v1.02 ke bug fix
- Algo Trading OFF ke time entry "pending" reh jati thi → ON karte hi purane candle pe entry. **Fix:** OFF pe pending clear.
- DD hedge book hote hi turant phir khul sakta tha. **Fix:** 5 min cooldown.
- DD hedge ke net lot me doosre DDRecovery chart ke trade bhi gine jate the. **Fix:** sirf apne + main EA ke.
- Learning ka indicator data adhoora ho to chup-chaap retry. **Fix:** log me ek baar message.
- H1 trendline / M15 pattern line weekend ya daily break ke baad seconds se aage khinch jati thi (galat level). **Fix:** line ab candle ke hisaab se chalti hai, gap ko nahi ginti.

---

## Risk (zaroor padho)
- **No SL.** Max DD 0 = OFF matlab koi rok nahi. Main EA + ye EA dono ke hedge / shield milke margin kha sakte hain.
- 5X lot BTC / Oil pe bahut bada hota hai – lot soch ke rakho.
- **Learning / AI / Kelly future ki guarantee nahi.** Sirf pichhle ~30 din ke data se lot chhota-bada hota hai.
- Chart patterns, QM, three drives, compression jaise setup code me **approximation** hain (insaan ki aankh jaisa perfect nahi).
- Ye EA main EA ke trade bhi close karta hai (recovery cut aur first-last, hamesha net profit me).
- Ek symbol pe sirf **ek** DDRecovery chart. Trade khule hon tab **Magic mat badlo**.
- Compile maine MetaEditor me nahi kiya (yahan MetaEditor nahi) – C++ checker se 0 error / 0 warning check kiya.
  F7 pe error aaye to screenshot bhejo. **Pehle demo.**
