# TrendCatcherEA v1.01 – Guide (4H trend, 4 setup)

**Pehle yeh padhein:** Is EA me entry par **SL nahi** lagta (aapne SL / TP mana kiya tha). Breakeven ya trailing shuru hone se pehle, trade ka loss sirf do cheezein rokti hain: 4H trend palatne par exit, aur Max Drawdown %. Terminal ya VPS band ho to tab tak kuch nahi rokta. Sirf demo par chalayein, chhote lot se.

## Trade kaise leti hai

1. **Har 4H candle band hote hi** 4 setup check hote hain. Chart ka timeframe koi bhi ho.
2. Setup bana to **turant market order**. Spread ki koi shart nahi.
3. **Har setup ki apni BUY aur apni SELL trade hai.** Purani trade loss me ho tab bhi doosra naya setup trade leta hai. BUY aur SELL ek saath khuli ho sakti hain.
4. Ek hi setup, ek hi taraf: pehle khuli trade me entry judti hai, doosri trade nahi khulti.

| Setup | BUY kab (SELL iska ulta) |
|---|---|
| Momentum | Pichhli 250 candle ki chaal apne normal utaar-chadhav se 0.5 guna zyada |
| Keltner | Close EMA40 se 2.5 average candle (ATR) upar, trend bhi upar |
| Supertrend | Supertrend (10, 3) upar palte, trend bhi upar |
| Donchian | Close pichhli 150 candle ke high ke upar |
| Re-entry (chaaron me) | Setup abhi bhi upar ho aur close pichhli 20 candle ke high ke upar |

"Trend upar" = close 100 candle pehle ke close se upar.

**High probability** = chaaron trend naap ek hi taraf, aur SMA300 bhi usi taraf. Tab pehli entry ka lot X guna hota hai.

## Ek trade me 4 entry

| Entry | Kab |
|---|---|
| 1 | Naya setup |
| 2, 3, 4: DCA | Price pichhli entry se ek DCA step **ulta** jaye, aur trade par abhi SL na laga ho |
| 2, 3, 4: Pullback / retracement | Trade **profit** me ho, price 3 candle ke andar EMA20 tak wapas aaye, phir 4H candle trend ki taraf pichhli candle ke paar band ho |

Dono milakar 4. Jo pehle bane, woh le leti hai.

## Exit

1. **Breakeven** (agar input diya): itne $ profit par SL average entry par.
2. **Trailing:** profit "Trailing start" tak pahunche to SL price ke peeche chalta hai, kabhi wapas nahi jaata.
3. **Recovery:** 4H trend palat jaye (4 me se 3 naap ulte + 20 candle ka high / low ulta toote) to trade band, loss me bhi. Naye trend ki trade wapas kamane ka kaam karti hai. Lot double nahi hota.
4. **Max Drawdown %:** is EA ki sab trades band, phir nayi trade nahi.

## 10 inputs

| Input | Default | Matlab |
|---|---|---|
| InpLots | 0.01 | Har order ka lot |
| InpLegs | 1 | Har entry par kitne orders (1-10) |
| InpHighX | 2 | High probability setup par lot kitna guna (1 = band) |
| InpEntries | 4 | Ek trade me zyada se zyada entry (1-10) |
| InpNextLots | 0 | Entry 2, 3, 4 (DCA aur pullback) ka lot. 0 = pehli entry jitna |
| InpDcaStep | 0 | Pehli DCA itne $ ulta jaane par. Step aur increment dono 0 = auto |
| InpDcaPlus | 0 | DCA increment: har agla step itne $ bada. Step 20, increment 10 = 20, 30, 40 |
| InpBreakeven | 0 | Itne $ move par SL entry par. 0 = band |
| InpTrailStart | 0 | Itne $ move par trailing shuru, SL itna hi peeche. 0 = auto |
| InpMaxDDPct | 20 | EA ke apne loss ki hadd, balance ka %. 0 = band |

- **"$" yahan price ki doori hai**, account ka $ nahi. Gold me 20 = 3650 se 3630.
- **Auto:** DCA step 2, 6, 10 average 4H candle; trailing 4 candle par shuru, 3.5 candle peeche.
- **Trailing start 60 (gold):** +60 par SL entry par, +100 par SL +40 par. Agar 3.5 average candle aapke $ se chhoti ho, to SL utna paas chalta hai.
- December 2026 me average 4H candle gold me lagbhag $28, BTC me $950 thi.

## Kitna risk hai (sabse zaroori)

TradingView ke daam par meri virtual test (gold 2006-2026, BTC 2014-2026; kharcha 0.04% + saal ka 4%). Yeh MT5 Strategy Tester nahi hai. % = **ek normal entry ki poori value** ka %.

| | Gold, default | BTC, default | Gold, halka (Entries 1, X 1) | BTC, halka |
|---|---|---|---|---|
| Trades | 1804 | 1493 | 1847 | 1561 |
| Win rate | 54% | 59% | 58% | 59% |
| Profit factor, 2020 se pehle / baad | 1.16 / 1.45 | 2.35 / 1.51 | - | - |
| Kul fayda | +1640% | +12124% | +368% | +2454% |
| Sabse badi girawat | 495% | 1615% | 121% | 386% |
| Khuli trades ka sabse bada loss | -173% | -734% | -39% | -107% |
| Ek saath sabse zyada orders | 28 | 32 | 7 | 8 |

**0.01 lot ka matlab paise me** (gold $3650, BTC $47,700, 1 lot = 100 oz ya 1 BTC; andaza):

| | Gold, default | BTC, default | Gold, halka | BTC, halka |
|---|---|---|---|---|
| Sabse badi girawat | $18,000 | $7,700 | $4,400 | $1,800 |
| Itni girawat 20% ho, uske liye balance | $90,000 | $38,500 | $22,000 | $9,200 |

- Chhote account me gold 0.01 lot par bhi Max DD 20% lag jaayega. Tab halka setting, cent account, ya sirf BTC lein.
- Lot 10, Legs 2 rakha to orders **2000 guna** bade hain 0.01 x 1 se. Upar ke paise bhi 2000 guna.
- **Gold ki SELL trades loss me rahi:** 2020 se pehle -348%, baad me -97%. BUY +1070% / +1016%. BTC me dono taraf profit.
- Chaaron setup aksar ek saath ek hi taraf trade lete hain. Trend palta to sab ek saath loss me band hote hain.
- **Pichhle 4 mahine (21 August se 28 December 2026, MT5 jaisa simulation, gold 0.01 lot):** band trades me -$2,300, beech ki sabse badi girawat lagbhag $18,000.
- Saal me lagbhag 85 (gold) aur 115 (BTC) nayi trade, upar se DCA aur pullback entry. Roz trade nahi aati.

**"Koi trend miss na ho":** test me gold ki 125 badi chaal (15 average candle ya zyada) me se 124 me kam se kam ek setup andar tha. Shuruaat ya poora trend nahi milta, kuch hissa milta hai.

**Bahut tight trailing na rakhein:** trailing 1 average candle par gold ka fayda lagbhag khatam ho gaya (+21%) aur girawat 990% hui. Gold me 55 se, BTC me 1900 se neeche na jayein.

## Sirf apna chart

- EA sirf apne symbol aur apne magic number (283000-283079) ki trades dekhti hai. Manual, doosri EA ya doosre symbol ki trades na chhooti hai, na loss me ginti hai.
- Har symbol par ek chart. Usi symbol ke doosre chart par lagayi to woh "NOT TRADING" dikhati hai.
- **Hedging account** chahiye. Netting par trade nahi leti.

## Dashboard

- **4H TREND aur STRENGTH:** trend ki taraf aur 4 me se kitne naap ek taraf.
- **Table:** har setup kis taraf hai, BUY / SELL ke lot, kitni entry hui, profit.
- **OPEN PROFIT, CLOSED TODAY, CLOSED TOTAL, DRAWDOWN:** sirf is EA ke.
- Neeche peeli line: EA abhi kya kar rahi hai ya kyun ruki hai.

## Lagana

1. `TrendCatcherEA.mq5` ko `MQL5/Experts` me daalein, MetaEditor me F7.
2. XAUUSD ya BTCUSD chart par lagayein, Algo Trading on, Inputs > Load se set file.
3. Lagate hi, agar aakhri band 4H candle par setup tha, to trade turant aa sakti hai. Warna agli 4H candle ka intezaar.
4. Max DD lag jaye to EA hatakar dobara lagayein: ginti naye sire se shuru hoti hai.

## Restart aur PC band hone par

- **Terminal khulte hi** EA pehle apni trades aur history poori load hone deti hai (kam se kam 5 second, dikkat ho to 60 second tak). Tab tak dashboard par "LOADING" rehta hai.
- **PC band rehte 4H trend palat gaya** aur abhi bhi ulta hai: wapas aate hi trade band hoti hai. Par band rehne ke dauran ka loss EA nahi rok sakti. VPS behtar hai.
- Band rehne ke dauran ke purane setup baad me nahi liye jaate, sirf aakhri band candle ka.
- Ek account par EA ek hi jagah chalayein (PC **ya** VPS), dono par nahi.

**v1.01 me theek hua** (trade ke niyam wahi hain): restart ke baad dobara entry, restart ke baad galat drawdown, crash ke baad "STOPPED" ka kho jaana, PC band rehte palte trend par trade khuli reh jaana, trailing ka adhura best price, broker data se pehle start hone par order type, dashboard ki lambi line.

## Jaanch

MetaEditor: 0 error, 0 warning. MT5 jaise simulation me 7 setting ke 913 orders ek alag Python program se bilkul mile. Restart, order fail, timeout, der se aane wali history, broker stop level, Max DD, netting, do chart aur 90 random chhed-chhaad test pass. Har 8 candle par restart, der se aane wali trades aur history ke saath bhi result wahi raha. MT5 Strategy Tester aur live account par nahi chalayi gayi. Yeh financial advice nahi hai.
