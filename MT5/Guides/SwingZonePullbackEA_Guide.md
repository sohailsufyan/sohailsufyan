# SwingZonePullbackEA – Guide (H1/H4 bias, M15/M30 entry)

**Pehle yeh padhein:** Gold par yeh rules 2018 se July 2024 tak loss ya zero rahe. Fayda sirf uske baad ke tez trend me aaya. Isliye pehle sirf demo par chalayein.

## 10 inputs
| Input | Default | Kaam |
|---|---|---|
| InpMagic | 281328 (BTC 281338) | EA ki pehchan |
| InpMode | 0 | 0 = normal, 1 = trades band karke ruk jao, 2 = drawdown ginti dobara shuru |
| InpEntryTF | 15 | Entry timeframe: 15 = M15, 30 = M30, 60 = H1 |
| InpSetup | 0 | 0 = dono, 1 = sirf breakout, 2 = sirf pullback |
| InpSide | 0 | 0 = BUY + SELL, 1 = sirf BUY, 2 = sirf SELL |
| **InpLots** | 0.01 | Har leg ka lot |
| **InpLegs** | 2 | Ek signal par kitni trades khulengi |
| InpMaxRiskPct | 1.0 | Saari legs ka milakar SL par max loss (balance ka %) |
| InpDailyLossPct | 3 | Itna loss = us din nayi trade nahi |
| InpMaxDDPct | 20 | Itna drawdown = nayi trade band |

Set files: `Presets/SwingZonePullback/XAUUSD_M15.set` aur `BTCUSD_M15.set`.
Chart ka timeframe koi bhi ho, EA andar se `InpEntryTF` hi use karta hai.

## Lots aur Legs
- Total lot = InpLots x InpLegs. Saari legs ek hi entry, ek hi SL, ek hi exit par.
- Legs DCA nahi hain: loss me nayi leg nahi khulti.
- Total risk `InpMaxRiskPct` se zyada ho to EA legs kam kar deta hai. Ek leg bhi fit na ho to trade skip.
- Netting account par saari legs ek hi order me jaati hain.

## Trade kaise leta hai (BUY; SELL ulta)
1. **Bias:** H4 aur H1 dono me close EMA50 ke upar aur EMA50 upar ja raha ho. Dono alag bolein to trade nahi.
2. **Swing aur BOS:** 3-3 candles wala swing high, uske upar pehla CLOSE.
3. **Breakout entry:** leg 3 ATR ya zyada, strong close, aur leg me FVG ho. SL = Fib 0.786 ke neeche.
4. **Pullback entry:** BOS ke baad 48 candles ke andar price wapas aaye aur in 4 me se **kam se kam 3** zone chhue:
   Fibonacci 0.382-0.79, FVG, order block, breaker block. Phir engulfing ya hammer candle close ho. SL = leg ke shuru ke neeche.
5. **Exit:** SL broker ke paas. Fixed TP nahi. Pichhli 40 candles (H1 par 20) ke low ke neeche candle close ho to exit, ya 10 din ki candles poori hone par.

Ek time par ek hi signal. DCA, grid, martingale, hedge nahi. Doosri trades ko haath nahi lagata.

## Test ka sach
TradingView Strategy Tester, bid data, OANDA XAUUSD / Bitstamp BTCUSD. 1R = ek trade ka risk. Swap shamil nahi.

| Symbol, TF | Period | Trades | Win rate | Profit factor | Total | Max drawdown |
|---|---|---|---|---|---|---|
| Gold M15 | Jan 2022 – Dec 2026 | 958 | 26% | **1.30** | +189R | 31R |
| Gold M30 | Jan 2022 – Dec 2026 | 507 | 26% | 1.19 | +64R | 28R |
| **Gold M15** | **Jan 2018 – July 2024** | 1,302 | 24% | **0.99** | **-7R** | **102R** |
| **Gold M30** | **Jan 2018 – July 2024** | 706 | 23% | **0.95** | **-25R** | 77R |
| **Gold H1** | **Jan 2018 – July 2024** | 482 | 26% | **0.89** | **-31R** | 57R |
| BTC M15 | Jan 2022 – Dec 2026 | 1,479 | 24% | 1.17 | +178R | 71R |

- Rules Aug 2024 – Dec 2026 ke data par chune gaye. 2018 – July 2024 wale saal hi asli "unseen" test hain, aur wahan fayda nahi mila.
- **Win rate sirf 24-26% hai.** 4 me se 3 trades loss hoti hain; kamai kabhi-kabhi ke bade winners se aati hai. BTC me ek hi trade +66R thi, yaani total ka ek-tihai se zyada.
- Gold par SELL kamzor raha: M15 PF 1.07 (2022-26) aur 0.97 (2018-24). BUY 1.49 aur 1.01. Chahein to `InpSide = 1`.
- Kharcha: Gold 0.01% aur BTC 0.03% per round trip mana gaya. Broker ka spread zyada ho to nateeja kharab hoga.
- Kareeb 4 trades har hafte (Gold M15), roz pakki trade nahi.

## Risk aur balance
Oct – Dec 2026 ke M15 data me 0.01 lot ka SL loss:

| Symbol | Kam | Aam (median) | Zyada |
|---|---|---|---|
| Gold (1 lot = 100 oz) | $10 | $22 | $61 |
| BTC (1 lot = 1 BTC) | $1.6 | $5.5 | $12.6 |

- Gold, 0.01 x 2 legs, 1% risk: lagbhag **$4,400 balance** chahiye. $1,000 par zyada-tar Gold trades skip hongi.
- Drawdown 100R tak dekha gaya. 1% risk par yeh account ka bada hissa kha sakta hai, isliye `InpMaxDDPct` band na karein. Live me 0.25-0.5% behtar hai.
- Gold aur BTC saath chalayein to dono ka risk judta hai.
- SL ke paar gap aaye to loss 1R se zyada ho sakta hai (Gold me 1.75R tak, BTC me 2.6R tak dekha gaya).

## Trade na le to
Chart ke upar panel me wajah likhi hoti hai, jaise "H1 and H4 do not agree on a trend", "one leg risks 2.03% of the balance", "spread is high" ya "Daily loss limit reached".

## Install
1. File ko `MQL5/Experts/` me copy karein, MetaEditor me kholkar **F7** dabayein.
2. Chart par lagayein, Inputs > Load se set file chunein, Algo Trading ON karein.
3. Strategy Tester: "Every tick based on real ticks", apne broker ka data, jitne purane saal milein.
4. Phir 2-3 mahine demo.

## Bug check
- Code asli MetaEditor me compile nahi hua. Ek nakli MT5 (C++) me compile karke chalaya gaya. F7 par error aaye to woh line bhej dein.
- 4 symbols x 3 timeframes: EA ki 1,002 me se 993 entries Python test se usi candle aur usi direction me mili. Farq data ke shuru ya aakhir ka hai, ya data ke gap ka.
- Restart har candle par, order fail, adhoori legs, close fail, data late, EA band rehna, netting account, bada spread aur withdrawal: sab chalaye, double trade ya crash nahi hua.

Profit ki guarantee nahi hai.
