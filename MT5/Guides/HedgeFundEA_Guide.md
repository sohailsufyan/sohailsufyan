# Hedge Fund EA v1.00 (29 Nov 2026): Guide

Do EA hain: `GoldHedgeFundEA.mq5` (XAUUSD) aur `BTCHedgeFundEA.mq5` (BTCUSD). Dono ka niyam ek hi hai, sirf $ wali doori BTC ke hisaab se badi hai.

**Seedhi baat:** EA bade TF (H4 + H1) se trend dekhta hai, Fibonacci ke reaction ilaake (0.5 / 0.618 / 0.786) par M15 candle close + sustain par entry leta hai, aur 10 agent ke vote se faisla karta hai. Side-ways market me trade nahi leta.

---

## 1. Lagana

1. `GoldHedgeFundEA.mq5` aur `BTCHedgeFundEA.mq5` ko `MQL5/Experts` me daalo. MetaEditor me **F7** se compile karo.
2. XAUUSD chart par Gold wala, BTCUSD chart par BTC wala lagao. **Chart M15 rakho**, kyunki entry M15 par hoti hai aur Fib wahan saaf dikhta hai. EA H4, H1, M15 aur D khud padhta hai.
3. Inputs me **Load** dabao aur set file chuno (neeche dekho).
4. **Algo Trading** button ON rakho.
5. **Mobile alert:** MT5 mobile app me MetaQuotes ID dekho → PC par Tools → Options → Notifications me daalo aur ON karo.

---

## 2. Trend (H4 + H1)

| Agent | Kya dekhta hai |
|---|---|
| **H4** | EMA 50 > 200 aur close EMA 50 ke upar = UP (ulta = DOWN). EMA saaf na ho to H4 structure (HH + HL / LH + LL) |
| **H1** | Structure **close + sustain**: 2 H1 candle pichhle swing high ke upar close = UP (BOS). Swing low ke neeche 2 close = DOWN. Wick se trend nahi badalta. |
| **RSI 14 (H1)** | 60 ke upar = UP, 40 ke neeche = DOWN. Trend tab tak zinda jab tak RSI 50 ko paar na kare. |

Trade sirf **H1 trend ki taraf** hota hai.

## 3. Side-ways = trade nahi (veto)

Inme se ek bhi side-ways bataye to naya trade nahi (khule trade chalte rehte hain):

| Filter | Side-ways kab |
|---|---|
| ADX 14 (H1) | 20 se kam |
| Choppiness 14 (H1) | 61.8 se upar |
| Range box | Pichhli 12 H1 candles ka high-low 2 × ATR se kam |
| EMA whipsaw | M15 EMA 9/21 ne pichhli 20 candles me 3+ baar cross kiya |

Panel par likha aata hai: "SIDE-WAYS: ADX 17".

## 4. Fibonacci

- **H1 leg (main):** BUY me swing low (1.0) se swing high (0). Isi se entry, DCA, SL aur TP.
- **Reaction ilaake:** 0.5, 0.618, 0.786 (aur 0.886).
- **Confluence:** M15, H4 aur D ke 0.5 / 0.618 / 0.786 bhi chart par dotted line me. Reaction level ke $2 (BTC $100) ke andar doosre TF ka level ho, to wo mazboot ilaaka hai.

**Example (BUY):** L 3500 → H 3540

| Level | Bhav | Kaam |
|---|---|---|
| 0 | 3540 | TP1 |
| 0.5 / 0.618 / 0.786 | 3520 / 3515.3 / 3508.6 | Entry ka ilaaka, DCA |
| 0.886 | 3504.6 | Teesra DCA |
| 1.0 | 3500 | SL (H1 close + sustain) |
| 1.272 / 1.618 | 3550.9 / 3564.7 | TP2 / TP3 |

## 5. Entry: 4 group voting (har M15 candle close par)

| Group | Agent | Haan kab |
|---|---|---|
| **1 Trend** | H4, H1, RSI 14 | 3 me se 2 |
| **2 Jagah** | **Fib zone** (zaroori), Fib confluence, EMA 9/21 | Fib zone + (confluence ya EMA) |
| **3 Momentum** | RSI 7 divergence, Stoch RSI | 1 |
| **4 Flow** | Volume, Smart money (sweep / FVG) | 1 |

- **Trade = Trend + Jagah + (Momentum ya Flow)**, aur koi veto nahi.
- **Fib zone agent:** M15 candle 0.5 ya usse gehre level tak gayi (1.0 ke andar), trade ki taraf close hui, aur agli M15 candle bhi usi level ke upar close hui (close + sustain).
- **Grade:** 3 group = A, 4 group = A+, 4 group + saare 10 agent = A++.
- **Risk veto:** PAUSE, Max DD, spread zyada, ya TP1 tak jagah SL doori ke 0.8 guna se kam.
- **Checklist mode** (panel ka MODE button): H4 + H1 + RSI + Fib zone + EMA zaroori, aur baaki 5 me se 2.

## 6. Size

| Mode | Kaise |
|---|---|
| **AUTO** (default) | Ek trade ka kul margin = balance ka **10%**. Uska 50% entry me, baaki 50% DCA me barabar. |
| **FIXED** | Aapka **Entry lot** aur **DCA lot** (panel par −/+). |

AUTO me size apne aap badalta hai. FIXED me ye tabhi lagu hote hain jab `InpAdjustFixed = true` ho:
- **Grade:** A = 50%, A+ = 75%, A++ = 100%.
- **ATR tez:** ATR(H1) apne 20 din ke average ka 1.5 guna se zyada ho, to size kam.
- **Haar ka daur:** pichhle 10 trade ka kul loss me ho, to size aadha.

## 7. DCA

Fib **0.618, 0.786, 0.886** par, turant (entry se kam se kam $1 / BTC $50 gehra hona chahiye). TP1 ke baad ya trend exit ke baad DCA nahi.

## 8. Exit

| Step | Kab | Kya |
|---|---|---|
| **TP1** | Price Fib 0 (high) | 50% band, baaki ka SL breakeven (average + $0.50 / BTC $25) |
| **TP2** | Fib 1.272 (raaste me H4/D ka Fib ilaaka ho to usse pehle) | Bache ka 50% band, SL Fib 0 par |
| **Runner** | Har M15 close | SL pichhle M15 swing se 0.5 × ATR peeche. M15 candle **EMA 21 ke paar close + sustain** = band |
| **TP3** | Fib 1.618 | Broker par TP, sab band |
| **SL** | **H1 candle 1.0 ke paar close + agli H1 bhi** | Sab band |
| **Emergency SL** | Broker par, 1.0 se 1 × ATR(H1) paar | PC band / gap ke liye |
| **Trend exit** | Trend group (3 me se 2) ulta | Aadhi band + breakeven |

## 9. Suraksha

- **Max DD:** din ki shuruaat ki equity se itna % gira (default 60%), to EA apne saare trade band karega aur us din naya trade nahi lega. Agle din apne aap chalu. Panel par −/+ se 5% ke step me badlo.
- **PAUSE:** news se pehle dabao. Naye trade band, khule trade chalte rahenge.
- Max DD poore account ki equity dekhta hai (doosre EA ke trade bhi gine jaate hain).

## 10. Panel

- Trend (H4 / H1 / RSI / ADX), side-ways ya trend.
- Chaaron group ke agent ka vote (UP / DN / --) aur group HAAN / NA.
- Veto, signal, Fib leg, khula trade (stage: TP1 / TP2 / runner).
- Aaj ka DD.
- Buttons: PAUSE, MODE, CLOSE ALL, LOT AUTO/FIXED, SCORE. Rows: Max DD, Margin % ya Entry lot / DCA lot.
- **SCORE:** har agent ka "haan" ke baad kitne trade jeete. 30+ trade ke baad dekhna.

## 11. Set files (`Presets/HedgeFund/`)

| File | Kya |
|---|---|
| `*_1_Default` | AUTO 10% margin, group voting, Max DD 60% |
| `*_2_Fixed_Lot` | FIXED: entry 0.10, DCA 0.05 |
| `*_3_Checklist` | Checklist mode (tulna ke liye) |
| `*_4_Safe` | 5% margin, Max DD 20% |
| `*_5_Aggressive` | 15% margin, grade aur haar wala size-cut OFF, filter dheele (RSI 55/45, ADX 18, CHOP 65, range 1.5 ATR, whipsaw 4, chhota leg 0.7 ATR, TP1 jagah 0.6R, volume 1.3x, Stoch 25/75), Max DD 60% |

## 12. Test kaise karein

1. **Strategy Tester:** "Every tick based on real ticks", 12 mahine, `1_Default` aur `3_Checklist` dono chalao. Profit factor, win rate aur max DD dekho.
2. Phir **2 – 4 hafte demo** par.
3. Real paise par chhote size se, aur Max DD kam (jaise 10 – 20%).

## 13. Dhyan rakhna

- **10% margin + 3 DCA ka matlab hai ek bura trade lagbhag 20% account tak le ja sakta hai.** Max DD 60% demo ke liye hai.
- Trade kam aayenge (andaaza: Gold aur BTC dono me lagbhag 3 – 7 trade hafte me). Ye kam lekin chune hue trade lene ke liye bana hai.
- Compile maine yahan nahi kiya. F7 par koi error aaye to screenshot bhejna.
