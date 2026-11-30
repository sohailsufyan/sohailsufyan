# Quant Desk EA v1.00 (30 Nov 2026): Guide

Ek EA hai: `QuantDeskEA.mq5`. Ye **XAUUSD aur BTCUSD dono ek saath** trade karta hai, M1 par, chhote trades me (average hold lagbhag 5 – 10 minute).

**Seedhi baat:** har candle par EA ek model se poochta hai: "agle 10 minute me price pehle +1.5 ATR upar jayega ya -1.5 ATR neeche?" Jawab ek probability hai (p_UP). Jab p kaafi ooncha ya neecha ho, aur kharche (spread) ke baad bhi fayda bache, tab trade leta hai. Dono symbol ke signal me se jo **zyada fayda per minute** de, wo pehle.

---

## 1. Tweet wale desk se kya alag hai (imaandaari se)

| Tweet (Hyperliquid) | Ye EA (MT5, Vantage) |
|---|---|
| Order book data (book state) | MT5 par gold / BTC CFD ka order book nahi milta. Uski jagah **candle pressure** (volume ke saath candle body) |
| Post-only (maker) order, kam fees | MT5 CFD par market order, **spread hi kharcha** hai. EA har trade me spread ghata kar edge dekhta hai |
| $250 → $4,600 ek session me | Ye ek post ka daawa hai, verified nahi. Is EA se aisi umeed mat rakho |
| 148 trades / din | Yahan trade kam honge, kyunki EA bina proof ke trade nahi leta |

---

## 2. Lagana

1. `QuantDeskEA.mq5` ko `MQL5/Experts` me daalo. MetaEditor me **F7** se compile karo.
2. **Sirf ek chart par lagao** (koi bhi symbol, koi bhi TF). EA dono symbol khud trade karta hai. Do chart par lagaya to double trade ho sakte hain.
3. Inputs me **Load** → `Presets/QuantDesk/` se set file chuno.
4. **Algo Trading** ON.
5. Symbol ka naam: `InpSymbols = XAUUSD,BTCUSD`. Broker par naam me suffix ho (jaise `XAUUSD+`), to EA khud dhoondh leta hai. Na mile to panel par "symbol nahi mila" aayega, tab Market Watch wala exact naam likho.

Shuru me EA **30,000 M1 candle** ki history se seekhta hai (kuch second lagte hain). Panel par "history load ho rahi hai" dikhe to 1 – 2 minute ruko.

---

## 3. Model kaise kaam karta hai

**8 features** (har M1 candle close par):

| # | Feature | Matlab |
|---|---|---|
| 1 | VWAP se doori | Din ke average bhav se price kitna door (ATR me) |
| 2 | Volatility | ATR(14) / ATR(100): market tez ya shaant |
| 3 | H1 close tak minute | Ghante ke kis hisse me hain |
| 4 | Candle pressure | Pichhli 5 candle me kharidaar ya bechne wale (volume ke saath) |
| 5 | Momentum | 5 candle me kitna chala |
| 6 | RSI 14 | M1 RSI |
| 7 | EMA 21 slope | Chhota trend |
| 8 | EMA 200 se doori | Bada trend |

- **160 stumps** (8 feature × 20 threshold). Har stump chhota sa "agar feature X is level se neeche hai to +/−" ka niyam hai. Sab milkar: `logit = F0 + 0.10 × sum`.
- **Seekhna:** purane 80% data par training, baaki 20% par imtihaan (bina dekhe). Live me har candle ke baad bhi seekhta rehta hai (LEARN button se band kar sakte ho).
- **Kalman filter:** p ko smooth karta hai taaki ek candle ke noise se signal na palte.

---

## 4. Edge proof (sabse zaroori)

EA har prediction pehle likhta hai, aur 10 candle baad dekhta hai ki sahi tha ya galat. Sirf **confident** predictions (p ≥ 0.58 ya ≤ 0.42) gini jaati hain.

| Panel par | Matlab |
|---|---|
| `proof jama ho raha hai 12/30` | Abhi 30 confident predictions nahi hui. Trade nahi |
| `NO EDGE: hit 50.8% < 53.0%` | Model ka andaaza sikka uchhalne jaisa hai. **Trade nahi** |
| `proof 55.6% (n 180)` hara | Edge dikh raha hai, trade allowed |

Agar dono symbol par lambe samay tak NO EDGE aaye, to iska matlab hai is broker ke data par is model me fayda nahi hai. Tab `InpRequireEdge = false` mat karo, wo andhe trade lene jaisa hai.

---

## 5. Entry

Har M1 candle close par:
1. p_UP ≥ **0.58** = BUY, p_UP ≤ **0.42** = SELL.
2. Proof pass.
3. Spread ≤ 0.5 × ATR.
4. **Edge (R me)** = p × TP − (1 − p) × SL − spread, SL se bhaag. Kam se kam **0.05R**.
5. **Score** = fayda $ / (margin × expected minute). Dono symbol me jiska score zyada, wo pehle.
6. Limits: kul 4 khule, ek symbol par 2, ulti position khuli ho to nahi, ek symbol par entry ke beech 2 minute.

**Grade:** p ≥ 0.65 = **A** (bada lot), baaki **B**.

---

## 6. Size

| Mode | Kaise |
|---|---|
| **RISK %** (default) | SL lage to equity ka 0.5% jaye (grade A par 1%). Gold aur BTC dono par sahi size apne aap |
| **MARGIN %** | Equity ka 5% margin (A par 10%). Tweet wala tareeka |
| **FIXED** | Grade B 0.10, grade A 0.20 (dono symbol par same lot) |

`InpMaxLot = 20` se zyada lot nahi lagega, aur free margin ka 90% se zyada bhi nahi. Panel par lot kam dikhe to ye do limits dekho.

---

## 7. Exit

| Kab | Kya |
|---|---|
| **TP** (broker par) | Entry se 1.5 × ATR(M1) |
| **SL** (broker par) | Entry se 1.5 × ATR(M1) |
| **Breakeven** | TP ka 60% rasta = SL entry + spread par |
| **Model palta** | Trade ki taraf p 0.45 se neeche = band |
| **Time stop** | 20 minute baad band |
| **Din ka loss** | Din ki shuruaat ki equity se 10% gira = sab band, us din trade nahi |

Daily loss poore account ki equity dekhta hai (doosre EA ke trade bhi gine jaate hain).

---

## 8. Panel

- Upar: LIVE / PAUSED / DAY STOP, equity, aaj ka P/L, entries, win %, average hold, **turnover** (aaj kitni baar margin ghooma).
- Har symbol: **p_UP** bar, raw p, edge (R), score (% per minute), signal ya kyun nahi, khule trade, proof %.
- **Decision trace:** aakhri 6 faisle (entry, exit, kyun).
- Buttons: **PAUSE** (naye trade band), **CLOSE ALL**, **LEARN ON/OFF**.

---

## 9. Set files (`Presets/QuantDesk/`)

| File | Kya |
|---|---|
| `QuantDesk_1_Default` | Risk 0.5% (A 1%), p ≥ 0.58, proof 53%, din loss 10% |
| `QuantDesk_2_Aggressive` | Risk 1% (A 2%), p ≥ 0.56, proof 52%, 300 trade / din, din loss 15% |
| `QuantDesk_3_Safe` | Risk 0.25%, p ≥ 0.60, proof 55% (50 prediction), H1 trend filter ON, 2 khule trade, din loss 5% |
| `QuantDesk_4_Fixed_Lot` | Default jaisa, lekin FIXED lot 0.10 / 0.20 |

---

## 10. Test kaise karein

1. **Strategy Tester:** "Every tick based on real ticks", symbol XAUUSD (BTC EA khud padh lega), 1 – 3 mahine. Journal tab me har symbol ki line dekho: `proof (out-of-sample) hit ...%`.
2. Phir **1 – 2 hafte demo** par. Panel par proof % aur win % dekho.
3. Journal CSV: `MQL5/Files/QuantDesk_Journal.csv` (har entry aur exit).

---

## 11. Dhyan rakhna

- M1 par spread bada kharcha hai. Edge chhota hota hai, isliye EA ka proof check band mat karo.
- BTC par spread zyada ho to panel par "spread zyada" aayega. Tab `InpMaxSpreadATR` thoda badha sakte ho, lekin edge kam hoga.
- Weekend par gold band rehta hai, BTC chalta rehta hai.
- Compile maine yahan nahi kiya. F7 par koi error aaye to screenshot bhejna.
