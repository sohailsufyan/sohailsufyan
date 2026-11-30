# Quant Desk EA v1.30 (30 Nov 2026): Guide

Ek EA hai: `QuantDeskEA.mq5`. Ye **XAUUSD, BTCUSD, ETHUSD aur XAGUSD ek saath** trade karta hai, M1 par, chhote trades me (5 se 40 minute).

**Seedhi baat:** har candle par EA 6 model se poochta hai: "BUY kiya to spread dene ke baad TP pehle lagega ya SL?" aur yahi SELL ke liye, 5 / 10 / 20 minute ke hisaab se. Jis model ki probability (p) kaafi oonchi ho, jiska pichhla record (proof) achha ho, aur kharche ke baad fayda bache, us par trade. Dono symbol me jo **zyada fayda per minute** de, wo pehle.

---

## 0. v1.30 me kya naya

| # | Naya | Kaise kaam karta hai |
|---|---|---|
| 1 | **Tick order flow** (2 naye feature, `tk1` / `tk5`) | Har M1 candle me bid kitni baar upar gaya aur kitni baar neeche, uska farq. Ek candle ka aur 5 candle ka. Order book ke sabse kareeb yahi milta hai |
| 2 | **Calibration** | Model ne p 0.60 bola tha to sach me kitna jeeta? EA har p ilaake (0.30 – 0.70, 0.05 ke hisse) ka record rakhta hai aur p ko sach ki taraf sudhaarta hai. Trade isi sudhri hui p se hota hai |
| 3 | **News filter** (MT5 ka apna economic calendar) | USD ke high impact news se 15 min pehle aur 15 min baad tak naya trade nahi, aur limit orders cancel. Khule trades apne SL / TP par chalte hain |
| 4 | **ETHUSD aur XAGUSD** | Ab 4 symbol. Ranking sab me se best chunti hai. Kisi symbol ka naam broker par na mile to sirf wo chhoot jata hai |
| 5 | **Din ki report mobile par** | Din badalne par push: P/L, trade, win %, har symbol ka P/L, sabse achha aur sabse bura model. **REPORT** button se kabhi bhi |

**Dhyan do:**
- Tick data shuru me load hota hai (har symbol ka max 90 second). 90% candles ka tick data na mile to us symbol ka tick flow OFF rehta hai, aur model bina uske chalta hai. Dashboard ki NEWS box me neeche dikhta hai: `TICK FLOW: XAU ON 98%`.
- Strategy Tester me calendar nahi milta, isliye wahan news filter kaam nahi karta. Pichhla tick data bhi aksar nahi milta, to tick flow OFF ho sakta hai.
- Mobile report ke liye MT5 me MetaQuotes ID set honi chahiye: Tools → Options → Notifications.

---

## 1. v1.10 me kya naya

| # | Naya | Fayda |
|---|---|---|
| 1 | Model spread kaat kar seekhta hai | Jo trade kaagaz par achha lekin spread ke baad ghaate ka ho, wo nahi lega |
| 2 | **Limit order se entry** (BUY bid par, SELL ask par), 1 candle me na bhare to cancel | Spread ka kharcha kam |
| 3 | 3 naye feature: session ka ghanta, pichhle din ka high / low, round number | Gold M1 alag-alag session me alag chalta hai |
| 4 | **5 / 10 / 20 minute ke model**, teeno ek taraf = grade A | Zyada trade, aur strong signal par bada lot |
| 5 | Har Saturday poori retraining | Model purana nahi padta |
| 6 | **USD guard** | Gold aur BTC dono ek hi dollar direction me hon to doosre ka lot aadha |
| 7 | **Manual trades** sambhalta hai | SL / TP na ho to lagata hai, breakeven bhi |
| 8 | **Zyada trade** | 3 horizon, p 0.56, edge 0.03R, 6 khule trade, 300 order / din |
| 9 | **Dashboard (v1.20)** | Tweet jaisa graphics panel (neeche section 10) |

---

## 2. Tweet wale desk se kya alag hai (imaandaari se)

| Tweet (Hyperliquid) | Ye EA (MT5, Vantage) |
|---|---|
| Order book data | MT5 par gold / BTC CFD ka order book nahi milta. Uski jagah **candle pressure** |
| Post-only (maker) order | Limit order se entry, lekin spread phir bhi lagta hai |
| $250 → $4,600 ek session me | Ye ek post ka daawa hai, verified nahi. Is EA se aisi umeed mat rakho |

---

## 3. Lagana

1. `QuantDeskEA.mq5` ko `MQL5/Experts` me daalo. MetaEditor me **F7** se compile karo.
2. **Sirf ek chart par lagao** (koi bhi symbol, koi bhi TF). EA dono symbol khud trade karta hai.
3. Inputs me **Load** → `Presets/QuantDesk/` se set file chuno.
4. **Algo Trading** ON.
5. Symbol ka naam: `InpSymbols = XAUUSD,BTCUSD`. Broker par suffix ho (jaise `XAUUSD+`), to EA khud dhoondh leta hai.

Shuru me EA **30,000 M1 candle** se 12 model seekhta hai (har symbol ke 6). Isme kuch second lagte hain. Panel par "training ho rahi hai" ya "history load ho rahi hai" dikhe to 1 – 2 minute ruko.

---

## 4. Model

**11 features** (har M1 candle close par): VWAP se doori, volatility (ATR 14 / ATR 100), H1 close tak minute, candle pressure (5 candle, volume ke saath), 5 candle momentum, RSI 14, EMA 21 slope, EMA 200 se doori, **session ka ghanta**, **pichhle din ke high / low me jagah**, **round number se doori** (gold $50, BTC $500).

**6 model har symbol par:**

| Model | Sawal | TP / SL |
|---|---|---|
| BUY 5 / 10 / 20 | Ask par BUY kiya to TP pehle lagega? | 1.06 / 1.5 / 2.12 × ATR |
| SELL 5 / 10 / 20 | Bid par SELL kiya to TP pehle lagega? | 1.06 / 1.5 / 2.12 × ATR |

Har model 220 stumps (11 × 20) se banta hai. Purane 80% data par training hoti hai aur baaki 20% par bina dekhe imtihaan. Live me bhi seekhta rehta hai (LEARN button), aur har Saturday poori retraining hoti hai.

---

## 5. Edge proof (sabse zaroori)

Har model ki prediction pehle likhi jaati hai, aur nateeja baad me dekha jaata hai. Sirf **confident** predictions (p ≥ 0.56) gini jaati hain. Spread ke baad bhi 52% se zyada sahi = proof pass.

Panel par: `proof BUY 54/55/-- SELL 49/51/53 %`
- `--` = abhi 30 confident predictions nahi hui
- Hara = koi model pass hai
- Pila = abhi jama ho raha hai
- Laal = sab fail (trade nahi)

Jo model fail hai, wo trade nahi deta. Doosre model de sakte hain.

---

## 6. Entry

Har M1 candle close par, har model ke liye:
1. p ≥ **0.56**
2. Proof pass
3. Spread ≤ 0.5 × ATR
4. Edge (R me) ≥ **0.03R**
5. Score = fayda $ / (margin × expected minute)

Sab models aur dono symbols me se sabse achha score pehle. **Grade A:** teeno horizon (5 / 10 / 20) us taraf 0.55 se upar, ya p ≥ 0.63.

**Limit order:** BUY bid par, SELL ask par. 1 minute me na bhare to cancel. Broker limit order na le to market order lag jata hai.

**Limits:** kul 6 khule trade (limit order bhi gine jaate hain), ek symbol par 3, ulti position khuli ho to nahi, ek symbol par entry ke beech 1 minute, din me 300 order.

---

## 7. Size

| Mode | Kaise |
|---|---|
| **RISK %** (default) | SL lage to equity ka 0.5% jaye (grade A par 1%) |
| **MARGIN %** | Equity ka 5% margin (A par 10%) |
| **FIXED** | Grade B 0.10, grade A 0.20 |

**USD guard:** gold BUY khula ho aur BTC BUY aaye (dono dollar ke khilaaf), to BTC ka lot aadha. Max lot 20, aur free margin ka 90% se zyada nahi.

---

## 8. Exit

| Kab | Kya |
|---|---|
| **TP / SL** (broker par) | Us model ka barrier (5 min: 1.06 ATR, 10 min: 1.5 ATR, 20 min: 2.12 ATR) |
| **Breakeven** | TP ka 60% rasta = SL entry + spread par |
| **Model palta** | Ulti taraf ka 10 min model 0.55 se upar = band (limit order bhi cancel) |
| **Time stop** | Horizon × 2 (5 min trade = 10 min, 10 = 20, 20 = 40) |
| **Din ka loss** | Din ki shuruaat se 10% gira = EA ke sab trade band, us din trade nahi |

---

## 9. Manual trades

Sirf desk ke symbols (gold, BTC) par aur magic 0 wale (haath se khole) trades:

| Setting | Default | Kya |
|---|---|---|
| `InpManageManual` | ON | Manual trades sambhale |
| `InpManualSLTP` | ON | SL ya TP na ho to 1.5 ATR wala lagaye. Price pehle hi us level ke paar ho, to abhi ke bhav se lagata hai |
| `InpManualBE` | ON | TP ka 60% rasta = breakeven |
| `InpManualFlip` | OFF | Model palte to manual trade band |
| `InpManualTimeStop` | OFF | 20 minute baad band |

Doosre EA ke trades (jinka magic number alag hai) ko ye nahi chhoota. CLOSE ALL button bhi manual trade band nahi karta.

---

## 10. Dashboard (v1.20)

Chart par ek bada dark dashboard (1000 x 760) aata hai, tweet wale jaisa:

| Hissa | Kya dikhata hai |
|---|---|
| **Upar ki patti** | LIVE / PAUSED / DAY STOP, abhi ka best signal (symbol, model, p, edge), turnover, server time |
| **WALLET** | Aaj ka P/L (bade number me), equity, order / bhare / band, win %, hold, khule trade, din ke loss limit ka kitna hissa use hua (bar) |
| **EDGE OSCILLATOR** | Har symbol ki line: p(BUY 10) − p(SELL 10), aakhri 120 candle. Upar = BUY ki taraf, neeche = SELL |
| **FILL ARRIVAL** | Aakhri 40 order ke dabbe: hara = limit bhara, narangi = market, grey = cancel. Fill rate % |
| **STUMP RING** | 220 stumps ki line, gol ghere me. Narangi = p badha raha, laal = p ghata raha. Beech me logit aur p |
| **p BUY vs p SELL** | 6 model ki p bar (peeli line = 0.56), saath me proof %. Daayein: 11 feature ka asar |
| **RANKED ENTRIES** | Saare model score ke hisaab se: p, proof, edge, %/min, status (OK / proof.. / NO EDGE / edge kam / p kam). #1 OK ho to narangi dabba |
| **LIVE TRADES** | Har khula trade: symbol, side, lot, entry, P/L, umar / time stop, tag (A10, B5, MAN). Limit order: "bhar raha" |
| **KALMAN** | BUY 10 ki raw p (dhundhli), Kalman BUY (narangi), Kalman SELL (laal), peeli dotted = 0.56 |
| **DECISION TRACE** | Aakhri 6 faisle |
| **CALIBRATION** (v1.30) | Graph: model ne jo p bola (x) vs sach me kitna jeeta (y). Line = bilkul sahi. Saath me raw p aur sudhri p |
| **NEWS FILTER** (v1.30) | Abhi band hai ya nahi, agle 4 bade news, aur har symbol ka tick flow status |

**Buttons** (dashboard ke neeche):
- **HIDE / SHOW:** dashboard chhupao, chart saaf dikhe.
- **PAUSE**
- **CLOSE ALL:** EA ke trade aur limit order band.
- **LEARN ON/OFF**
- **SYMBOL:** ring, feature, Kalman aur calibration graph kis symbol ke dikhen.
- **REPORT:** aaj ki report abhi mobile par bhejo.

Chhoti screen par dashboard chart dhak leta hai. HIDE dabao, ya `InpDashboard = false` rakho. `InpPanelX` / `InpPanelY` se jagah badlo.

## 11. Set files (`Presets/QuantDesk/`)

| File | Kya |
|---|---|
| `QuantDesk_1_Default` | Zyada trade: 3 horizon, limit entry, risk 0.5% (A 1%), p ≥ 0.56, proof 52%, 6 khule, din loss 10% |
| `QuantDesk_2_Aggressive` | Risk 1% (A 2%), p ≥ 0.55, edge 0.02R, 8 khule (4 / symbol), 500 order / din, din loss 15% |
| `QuantDesk_3_Safe` | Risk 0.25%, p ≥ 0.60, proof 55% (n 50), H1 trend filter, 2 khule, din loss 5% |
| `QuantDesk_4_Fixed_Lot` | Default jaisa, lekin FIXED lot 0.10 / 0.20 |

---

## 12. Test kaise karein

1. **Strategy Tester:** "Every tick based on real ticks", symbol XAUUSD, 1 – 3 mahine. Journal tab me har symbol ki line dekho: `proof BUY ../../.. SELL ../../..`.
2. Phir **1 – 2 hafte demo**. Panel par proof aur win % dekho.
3. Journal CSV: `MQL5/Files/QuantDesk_Journal.csv`.

---

## 13. Dhyan rakhna

- Zyada trade ka matlab hai har trade ka edge thoda kam. Proof check band mat karna (`InpRequireEdge`).
- `InpTPMult` aur `InpSLMult` ko 1 rakho, kyunki model isi par seekha hai.
- BTC par spread zyada ho to "spread zyada" dikhega.
- Daily loss poore account ki equity dekhta hai (manual aur doosre EA bhi gine jaate hain).
- Compile maine yahan nahi kiya. F7 par error aaye to screenshot bhejna.
