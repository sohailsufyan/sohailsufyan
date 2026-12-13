# DDRecoveryScalperEA v1.05 – Guide (Hinglish)

Ye EA **alag chart** pe chalta hai, us symbol ke main EA ke saath – ab main EA **ScalpSwingMasterEA** hai
(guide: `Guides/ScalpSwingMasterEA_Guide.md`; SMCTrendHedgeEA ya manual trades ke saath bhi pehle jaisa chalta hai). Kaam:
trend me scalping karke profit kamana, aur **har profit se sabse purane loss wale trade ko kaatna**.
**No SL, no TP.** Har close sirf profit me hota hai.

**v1.05 me naya (ScalpSwingMasterEA ke saath + broker safety):**
- **Heartbeat:** har 5 s apna "main zinda hoon" signal (GMT time – DST change pe galat alarm nahi). Max DD stop ya Algo Trading OFF
  pe signal band → ScalpSwingMasterEA ka panel lal + push: "DDR OFF". DDR bhi SSM ka heartbeat dekhta hai (panel line `Main EA`).
- **SSM chal raha ho to First-Last OFF** (do EA ek hi kaam na karein). Pool phir bhi **sabse purana loser** kaatta hai – SSM ke trade bhi.
  SSM band / heartbeat nahi → First-Last apne aap ON (v1.04 jaisa).
- **Ek M1 candle me ek direction me ek hi nayi entry** (SSM + DDR milake) aur symbol pe **ek DCA leg** per M1 candle.
- **Busy lock:** koi bhi EA group / basket band kar raha ho to doosra naya scalp / DCA / pool cut nahi karta (10–120 s).
- **Broker safety (SSM se):** trade permission (terminal / account / EA), market session, trade mode (close-only, long-only …),
  retcode ke hisaab se cooldown, margin kam → trade skip + wajah. Broker ka message panel status pe (orange, 2 min).
- **Partial fill safe:** broker ne kam lot band kiya → bacha hissa apne link ke saath khula rehta hai (galat delete nahi).
- **Hedge double nahi:** hedge bhejne ke baad 10 s tak dobara nahi (trade list late update ho tab bhi).
- **Max DD:** is EA ke trade 10 per tick band, fail / partial hua to agle tick pe dobara – jab tak sab band na ho.
- **Group close:** ek tick me max 5 close (broker "too many requests" se bachav).
- **Account badla** (doosra login) → purana pool / din ka hisaab / shield reset. Start pe band trades ke purane GV saaf.
- Inputs abhi bhi **sirf 4**. ONNX model ka naam `_v104_` hi (features same).

**v1.05 bug fix (runtime test me mila):** pool (recovery cut) **naye shield ko nahi kaatta**. Shield khulte hi spread ki wajah
se thoda loss me hota hai – pehle pool use "sabse purana loser" maan ke turant kaat deta tha, phir shield dobara khulta
(loop: ek din me ~66 baar). Ab shield pool me tabhi aata hai jab **5 min purana** ho, uski taraf **shock na ho** aur
**margin danger na ho**. Is fix ke liye sirf `DDRecoveryScalperEA.mq5` dobara copy karke **F7** compile karo.

**v1.04 me naya (survival + DCA + maths hedge + profit):**
- **Maths hedge:** hedge ab fixed 2 ATR pe nahi – **GARCH(1,1)** volatility (agle 30 min) × **Cornish-Fisher** 95% tail
  quantile (skew + fat tail), 1.5–4 ATR, aur strong zone ke **just paar** snap. Zone pe bounce = hedge nahi, zone toota = hedge.
- **Auto DCA:** scalp against jaye to **3 equal-lot leg** (martingale nahi) hedge distance ke 0.382 / 0.618 / 0.786 pe,
  zone pe snap. **Trend palta (EMA / Kalman / reversal) → us side ka DCA turant band.** Basket ek trade ki tarah average price pe trail.
- **Trend-score trail:** jitna achha trend, utna chauda trail (move capture). 4 fixed level ki jagah ek score 0–1.
- **Group profit:** apne scalp + hedge (3+, ek loss wala) net profit me → peak track; 30% wapas gaya → **sab ek saath band**
  (naya profit purana loss turant cover).
- **Survival shield:** shock (tez move / spike), margin / stop-out danger pe bhi; **spike aur news pause me bhi chalta hai**;
  60% se **100% (full lock)** tak; 3 layer ladder; move chal raha ho to **aadha book**, baaki trail.
- **Volatility targeting:** volatility normal se zyada → lot chhota (max aadha). Kabhi bada nahi.
- **Spread rule hata diya** (lot pe ab spread ka koi asar nahi). Replay me asli spread cost ki tarah ab bhi gina jata hai.
- Inputs abhi bhi **sirf 4**. Trade ab bhi **sirf trend direction** me; koi indicator trade ko rokta nahi.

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
2. Har symbol ka **doosra chart** kholo (pehle chart pe ScalpSwingMasterEA; koi bhi timeframe, M1 achha) – XAUUSD, BTCUSD, ETHUSD, USOUSD.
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

**Zaroori:** har chart ka magic alag ho (shield `magic+1` use karta hai). ScalpSwingMasterEA ka magic automatic hai (73xxxxxx) –
kabhi same nahi hota. SMCTrendHedgeEA (770100 / 770200 …) ke saath bhi same mat rakhna.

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
| **GARCH(1,1)** (v1.04) | M5 log returns (2000 candles), har ghante refit, maximum likelihood. Volatility ka "memory" (beta) aur "jhatka" (alpha) | Agle 30 min ka sigma → **hedge distance**. Volatility ratio (abhi / normal) → **lot** + AI feature |
| **Cornish-Fisher** (v1.04) | Normal 95% quantile (1.645) ko skew aur fat tail (kurtosis) se sudhaarta hai | Buy aur sell ka hedge distance alag (gold me neeche ke jhatke bade ho to buy ka hedge door) |
| **Efficiency ratio** (v1.04) | M5 20 candles: seedha move / kul raasta. 1 = bilkul seedha | Trail score + shield trigger |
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
- **Har signal ka result EA ke tareeke se:** 0.6 ATR profit (trail shuru) pehle = **WIN**, **us signal ka apna maths hedge
  distance** (GARCH + Cornish-Fisher + zone, us waqt ke data se) against pehle = **LOSS**.
  WIN wale ka trail bhi chala ke dekha jata hai kitna booked hota → **W**. Hedge = −(hedge distance) → **L**. Yahi Kelly me jata hai.
- Har tag ka win rate, 5X rule ka win rate.
- **AI (logistic regression, 71 features):** trend, candle, RSI (M1 + M5), Stoch RSI, MACD, squeeze, Kalman, Hurst,
  volatility ratio (v1.04, spread ki jagah), zone weight / confluence / touch count, premium-discount, kill zone, macro time, SMT, SMA200, SMA cross,
  D1 trend, OHLC phase, H4 sweep, A+, aur saare 36 tags.
  Naye 20% data pe test – plain win rate se behtar tabhi **AI ON**. Live trades se bhi seekhta hai.
- **ONNX (optional):** `python MT5\Python\DDR_TrainONNX.py` (pip: `numpy pandas scikit-learn skl2onnx onnx`).
  Script ab features khud ginta hai (71). **Purana v1.02 ONNX model (25 features) v1.03 me nahi chalega** – script dobara
  chalao, warna EA khud built-in AI pe chalta hai (log me message aata hai).
  **v1.04:** feature 17 ab spread nahi, volatility ratio hai. EA ab `<symbol>_v104_samples.csv` likhta hai aur sirf
  `<symbol>_v104_model.onnx` load karta hai (purana model apne aap ignore). v1.04 ki pehli learning ke baad script **dobara chalao**.

## 6. Lot ka faisla (trade kabhi block nahi – sirf lot)
1. **Kelly:** f = p − (1 − p) / (W / L)
   - Learning abhi nahi hui → **1X**
   - f ≤ 0 → **0.5X**
   - f > 0 → **1X**; 5X rule + proven (5X rule ke 30+ signal, win rate ≥ normal) ho to 1X se **5X tak** (f = 0.20 pe poora 5X)
2. Phir ye **multiply** hote hain: Kalman against × 0.5, Hurst ≤ 0.45 × 0.5, **volatility targeting**
   × (normal / abhi ki volatility, 0.5 se 1 tak). Spread ka rule **ab nahi** (v1.04).
3. Kabhi **0.25X se kam nahi**. Trades ki koi limit nahi – risk engine sirf lot chhota-bada karta hai, trade kabhi nahi rokta.

## 7. News filter (MT5 economic calendar)
- USD (aur symbol ki currencies) ki **high-impact** news: 15 min pehle → 30 min baad naye scalp aur DCA leg band.
- News se pehle profit wale scalp (aur profit wala DCA basket) book. Hedge, recovery aur **shield chalte rehte hain**. Tester me calendar nahi → filter OFF.

## 8. Exit – sirf profit, trend-score trail (v1.04)
**Trend score T (0 se 1):** 0.30 × EMA21–50 gap + 0.25 × Kalman + 0.15 × Hurst + 0.15 × efficiency ratio + 0.15 × H4 side.
- Kuch bhi against (EMA trend ulta, Kalman against, CHoCH / reversal) → **TIGHT**: 0.15 ATR, trail **0.25 ATR** pe hi start.
- M5 palta par H1 abhi nahi → T × 0.6. Strong trend → T kam se kam 0.5.

| T | Panel naam | Trail start | Distance |
|---|---|---|---|
| 0 – 0.25 | NORMAL- | ~0.45 ATR | 0.20–0.40 ATR ya peak ka 8–14% |
| 0.25 – 0.5 | NORMAL | ~0.5 ATR | 0.40–0.60 ATR ya peak ka 14–20% |
| 0.5 – 0.75 | WIDE | ~0.55 ATR | 0.60–0.80 ATR ya peak ka 20–27% |
| 0.75 – 1 | SUPER | 0.6 ATR | 0.80–1.00 ATR ya peak ka 27–33% |

Formula: start = 0.45 + 0.15 × T ATR, distance = max((0.20 + 0.80 T) × ATR, (0.08 + 0.25 T) × peak).
Chalu hone ke baad kam se kam **0.15 ATR** (peak ka max aadha) bachta hai. Profit **commission ke baad**.

**Group profit (v1.04):** apne scalp + hedge (3 ya zyada, kam se kam ek loss me) ka **net** profit ≥ 0.10 ATR per lot →
peak track. Net peak ka **30% wapas** gaya (abhi bhi profit me) → **sab ek saath band** → pool. Naya profit purane loss
ko turant cover karta hai. Shield aur main EA ke trade isme nahi. Group badla (trade khula / band) → peak naye sire se.

## 9. Trend against jaye to – maths hedge + auto DCA (v1.04)
1. Profit me hai → tight trail, book.
2. **Maths hedge distance (har naye scalp pe entry ke time save):**
   - GARCH(1,1) se agle **30 min (6 M5 candle)** ka sigma × **Cornish-Fisher** 95% quantile (skew + fat tail ke saath).
   - 1.5 se 4 ATR(M5) ke beech. Model ready nahi → 2 ATR.
   - Is distance ke paas (0.7× se +0.6 ATR tak) koi **strong zone** (weight 3+: OB, SD, breaker, FIB, QM, liquidity, CRT,
     IFVG, FVG, HLOC, trendline) ho → hedge us zone ke **0.3 ATR paar** (max 4.5 ATR). Zone pe bounce = hedge ki zaroorat nahi.
   - Panel `Risk` line pe buy / sell ka hedge distance aur CF z dikhta hai.
3. **Auto DCA:** scalp against gaya aur **trend abhi bhi saath** (EMA trend, Kalman against nahi, reversal nahi):
   - Leg 1 / 2 / 3 hedge distance ke **0.382 / 0.618 / 0.786** pe (paas me zone ho to ±0.25 ATR me us pe snap).
   - Har leg **same lot** (Lot × volatility factor) – **martingale nahi**. Ek minute me max ek leg.
   - **Trend palta → us side ka DCA turant band.** Spike / news / Friday / group close me bhi DCA nahi.
   - Scalp + legs = **basket**: average price (VWAP) pe ek trade ki tarah trend-score trail; hit → pehle legs, phir scalp band.
   - Leg comment `DDRD<ticket>`.
4. Hedge distance (basket ke pehle scalp se) pahuncha → **har member ko same lot hedge** (`DDRH<ticket>`). Phir hedge profit
   me book → pool, re-hedge (live distance), group exit – pehle jaisa.
5. Naye scalp sirf naye trend ki direction me.

## 10. Recovery + Survival Shield (v1.04)
- **Pool:** har booked profit ka 100% → **sabse purane loss wale trade** ka utna hissa close (2% slippage bacha ke).
  Pool roz ka. Naya scalp / DCA basket kabhi nahi kata jata (hedge book hone ke baad hi).
- **First-Last**, scalp hedge, group exit – pehle jaisa. **v1.05:** ScalpSwingMasterEA chal raha ho to First-Last OFF (sirf pool cut).
- **SURVIVAL SHIELD (magic+1, comment `DDR|SHIELD<layer>|<wajah>`):** is symbol pe floating loss **aur** price net position ke
  against. Trigger (koi ek):
  - **MOVE:** M5 EMA stack + Kalman ≥ 0.30 + (Hurst ≥ 0.55 **ya** efficiency ≥ 0.5) – ab H1 ka wait nahi.
  - **SHOCK:** 30 min me 3 × ATR(M15) ka move, ya spike candle usi taraf, ya volatility 2× + Kalman.
  - **MARGIN:** margin level < 300% (0.5) / < 150% (1.0), ya stop-out sirf 6 / 3 ATR(M15) door.
  - **DD:** account DD ≥ 15% (move ki side).
- **Size:** net lot (shield chhod ke) ka **60%**, shock / margin danger me **100% tak** (full lock):
  ratio = 0.6 + 0.4 × max(shock, margin) + 0.2 × layer.
- **Ladder:** max 3 layer; agla layer pichhle se **1.5 × ATR(M15)** aur against jaane pe.
- **Spike aur news pause me bhi chalta hai** (bade move tabhi aate hain).
- ATR(M15) pe shield-trend-score trail. Trail hit par move abhi bhi chal raha (Kalman saath / shock) → **aadha book**, baaki
  naye peak se trail. Warna poora book → pool.
- **Cooldown:** band hone ke baad 5 min; shock me sirf 1 min; margin danger me koi cooldown nahi.
- Panel `Survival` line: margin level, **stop-out kitne ATR(M15) door**, SHOCK / MARGIN DANGER.
- **Spike pause:** M1 candle > 3 × ATR → naye scalp / DCA band (shield nahi). Volatility normal hote hi khatam – 5 se 15 min.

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

## 12. Panel (21 line)
| Line | Kya dikhata hai |
|---|---|
| **Main EA** (v1.05) | ScalpSwingMasterEA **ON** (uske trades, First-Last OFF / "closing a group" busy) · trades hain par heartbeat nahi (orange) · not running (First-Last ON) |
| Trend | BUY / SELL / NO TREND, strong, trail naam + **T score** + distance |
| **Maths** | Kalman slope, Hurst, **efficiency ratio**, **H4 side**, reversal seen |
| **Risk** | GARCH alpha / beta, 30 min sigma (ATR me), volatility × → lot ×, **hedge buy / sell distance** + CF z |
| Scalps | scalps, **DCA baskets (legs)**, hedges, net |
| **Shield** | layer / 3, lots, net ka kitna % lock; ready / cooldown |
| **Survival** | margin level, **stop-out kitne ATR(M15) door**, SHOCK / MARGIN DANGER |
| Main / Pool / DD / Status | main EA lots, pool, aaj ka booked, recovered (GROUP PROFIT CLOSE), DD, status (v1.05: `BROKER: …` orange, `NOTHING SENT: <wajah>` lal) |
| AI / Kelly / Signal / Live / News | learning, W / L, aakhri signal + lot ki wajah, live results, agli news |
| Above / Below / Last | nearest zone, aakhri action; footer me DCA legs, zones, SMT |

## 13. v1.02 ke bug fix
- Algo Trading OFF ke time entry "pending" reh jati thi → ON karte hi purane candle pe entry. **Fix:** OFF pe pending clear.
- DD hedge book hote hi turant phir khul sakta tha. **Fix:** 5 min cooldown.
- DD hedge ke net lot me doosre DDRecovery chart ke trade bhi gine jate the. **Fix:** sirf apne + main EA ke.
- Learning ka indicator data adhoora ho to chup-chaap retry. **Fix:** log me ek baar message.
- H1 trendline / M15 pattern line weekend ya daily break ke baad seconds se aage khinch jati thi (galat level). **Fix:** line ab candle ke hisaab se chalti hai, gap ko nahi ginti.

---

## Risk (zaroor padho)
- **No SL.** Max DD 0 = OFF matlab koi rok nahi. Main EA + ye EA dono ke hedge / shield milke margin kha sakte hain.
- **DCA risk badhata hai:** ek scalp + 3 leg = 4 guna lot hedge distance tak. Lot soch ke rakho. Hedge aur shield protection
  dete hain par **margin** lete hain – panel ki `Survival` line dekhte raho.
- GARCH / Cornish-Fisher **pichhle data** ka model hai – future ke jhatke (news gap, flash crash) isse bade ho sakte hain.
- 5X lot BTC / Oil pe bahut bada hota hai – lot soch ke rakho.
- **Learning / AI / Kelly future ki guarantee nahi.** Sirf pichhle ~30 din ke data se lot chhota-bada hota hai.
- Chart patterns, QM, three drives, compression jaise setup code me **approximation** hain (insaan ki aankh jaisa perfect nahi).
- Ye EA main EA ke trade bhi close karta hai (recovery cut aur first-last, hamesha net profit me). ScalpSwingMasterEA ke saath
  sirf pool cut (First-Last OFF).
- Ek symbol pe sirf **ek** DDRecovery chart. Trade khule hon tab **Magic mat badlo**.
- Compile maine MetaEditor me nahi kiya (yahan MetaEditor nahi) – C++ checker se 0 error / 0 warning check kiya.
  F7 pe error aaye to screenshot bhejo. **Pehle demo.**
