# PureSwingEA v1.05 – Guide (D1/H4 bias, SMC + ICT + CRT)

**Pehle yeh padhein:** Yeh swing EA hai. Gold me saal ki lagbhag 40 aur BTC me 60 trades aayi, yaani hafte me lagbhag 1. 24 ghante ka hisaab: ek symbol par ausatan 0.16 trade, yaani 6 din me 1; gold + BTC dono par 3 din me lagbhag 1. Kai din koi trade nahi aayegi, aur sideways market me nayi trade kabhi nahi. 9 saal ke test me 10 me se 7 trades loss ya breakeven par band hui; profit thode bade winners se aaya. Yeh test hai, guarantee nahi. Pehle demo par chalayein.

## Trade kaise leti hai

1. **Bias (D1 + H4).** D1 aur H4 dono ka aakhri structure break (BOS) upar ho, aur D1 HH + HL bana raha ho: sirf BUY. Ulta (LH + LL): sirf SELL. Baaki sab sideways = nayi trade nahi.
2. **Zone (H1, H4, D1) aur signal (M15).** Neeche ke 8 setup me se ek bane, band candle par.
3. **Entry.** EA signal par turant nahi ghusti. Price signal se aadhi average H1 candle wapas aaye, tab entry. 8 candle (2 ghante) me na aaye to trade chhod deti hai.
4. **Ek time par ek hi trade.** Us trade me 4 (input se 8) tak entry.
5. **Exit.** Pehle breakeven, phir H1 ke har naye HL (SELL me LH) ke peeche trail.

| Setup | Kya dekhta hai (BUY, SELL iska ulta) |
|---|---|
| OTE + FVG | H1 ki chaal ka Fibonacci 0.618-0.79 pullback, saath me FVG ya inverse FVG |
| Flag break | Tez chaal ke baad chhota pullback, girti trendline ke upar close |
| Breakout retest | Pichhli H4 ya D1 candle ke high ke upar taakatwar close, phir FVG par wapsi |
| Trendline + support | H1 ki chadhti trendline aur toota hua high ek hi jagah |
| Asia sweep | London Asia ka low todkar wapas upar aaye, BOS bane, phir FVG |
| CRT H4 | Pichhli H4 candle ka low sweep, phir M15 par BOS |
| CRT D1 | Kal ki candle ne parson ka low sweep kiya aur range me wapas band hui |
| **Sweep + BOS + FVG** (naya) | H1 ke pichhle swing low ke neeche ki liquidity sweep, price wapas upar, M15 par BOS, phir FVG par wapsi |

Aapki images aur videos se nikle 23 setup (kuch ek hi setup ke alag roop) alag-alag test kiye. Jo gold ke purane aur naye dono saalon me profit me nahi rahe, unhe nahi daala.

**v1.05 ka naya setup: liquidity sweep → BOS → FVG → trend.** BUY me kram yeh hai: (1) price H1 ke aakhri swing low ke neeche jaaye, (2) 30 candle (M15) ke andar us low ke upar band ho aur BOS de, (3) agli 32 candle me sweep ke baad bane FVG par wapas aaye aur confirmation candle de, (4) phir baaki setup ki tarah chhota pullback aur entry. Sirf D1/H4 trend ki taraf, SL sweep ke low ke peeche. Naya input nahi hai.

## 8 inputs

| Input | Default | Matlab |
|---|---|---|
| InpLots | 0.01 | Har order ka lot |
| InpLegs | 1 | Har entry par kitne orders (1-10) |
| InpMaxEntry | 4 | Ek trade me zyada se zyada entry (1-8) |
| InpSL | 0 | SL, pehli entry se itne $ door. 0 = swing ke peeche |
| InpTP | 0 | TP, average price se itne $ door. 0 = TP nahi, trail se exit |
| InpBreakeven | 0 | Itne $ profit par SL average entry par. 0 = SL jitni doori chalne par |
| InpTrailStart | 0 | Itne $ profit par trail shuru. 0 = breakeven ke turant baad |
| InpMaxDDPct | 20 | Sabse zyada balance se itna % neeche = EA apni trades band karke ruk jaati hai. 0 = band |

"$" yahan **price ki doori** hai: gold me 40 = 3600 se 3560. Account ka $ nahi.

## DCA aur pyramid

- **DCA (trade loss me):** nayi entry sirf naye signal par, bias wahi ho, aur price pichhli entry se kam se kam aadhi average H1 candle behtar ho.
- **Pyramid (trade profit me):** SL breakeven par aane ke baad hi. Nayi entry tabhi jab SL naye average ko bhi cover kare, yaani poori trade risk-free rahe (gap aur commission chhodkar).
- Lot kabhi nahi badhta: martingale, grid aur hedge nahi.
- **Sach:** 4-8 entries roz nahi milti. Test me 100 me se 73 trades sirf 1 entry par khatam hui, 4 entry sirf 4 me.

## Risk: lagane se pehle dekhein

Saari entries ka SL ek hi hai, isliye zyada entry = zyada loss. Example: gold, 0.01 lot, pehli entry se SL $40 door, har DCA $10 neeche, $3,000 account:

| | 1 entry | 4 entries |
|---|---|---|
| Legs 1 | $40 (1.3%) | $100 (3.3%) |
| Legs 2 | $80 (2.7%) | $200 (6.7%) |
| Legs 3 | $120 (4%) | $300 (10%) |

- **Auto SL market ke saath badalta hai.** Haal ke mahino ka andaaza: gold me aam taur par $26 (sabse bada $111), BTC me $627 (sabse bada $2,615). Loss $ me fix chahiye to InpSL khud daalein.
- BTC me 0.01 lot ka matlab aam taur par 0.01 BTC hota hai: $627 ka SL = $6.27. Broker ka contract size check karein.
- Test me sabse buri akeli trade (0.01 lot, aaj ke price par andaaza): gold -$210, BTC -$270. Yeh kai entries wali trades thi.

## Test ke results

TradingView, M15 candles, 2018 se 24 Dec 2026. Gold OANDA ka, BTC Bitstamp ka. Kharcha gold 0.01%, BTC 0.03% har round trip. **Swap nahi gina.** PF = kul profit ÷ kul loss; 1 se upar = profit.

| Default setting | Trades | Win rate | PF | Profit* | Sabse bada drawdown* |
|---|---|---|---|---|---|
| Gold 2018 - Jun 2022 | 184 | 32% | 1.30 | 20% | 14% |
| Gold Jul 2022 - 2026 | 188 | 35% | 1.32 | 25% | 11% |
| BTC 2018 - Jun 2022 | 250 | 34% | 1.54 | 225% | 79% |
| BTC Jul 2022 - 2026 | 299 | 23% | 1.54 | 140% | 40% |

\* Ek order ke price ka %, account ka % nahi. Drawdown band trades ka hai. Aaj ke price par 0.01 lot ka andaaza, poore 9 saal: gold lagbhag +$1,600 (drawdown $500), BTC +$1,700 (drawdown $370).

**Naye setup ka asar chhota hai.** Akele uska PF: gold 1.73 / 1.37, BTC 1.04 / 2.06 (9 saal me 107 aur 179 trades). Par EA ek time par ek hi trade leti hai, aur aksar doosre setup se trade pehle hi khuli hoti hai. Isliye kul sirf 7 (gold) aur 17 (BTC) trades badhi: BTC thoda behtar, gold ke naye saal thode kam (1.37 se 1.32).

Neeche ki dono tables 7 setup (v1.04) ke saath bani thi, naye setup ke saath dobara nahi chalayi.

| Saal | 18 | 19 | 20 | 21 | 22 | 23 | 24 | 25 | 26 |
|---|---|---|---|---|---|---|---|---|---|
| Gold % | -8 | 0 | 29 | 3 | -6 | 8 | -3 | 18 | 7 |
| BTC % | 33 | 98 | 1 | -17 | 68 | 20 | 31 | -14 | 120 |

| Kya badla (PF: purane / naye saal) | Gold | BTC |
|---|---|---|
| **Default, 7 setup** | **1.29 / 1.37** | **1.52 / 1.50** |
| Max entry 1 (na DCA, na pyramid) | 1.29 / 1.71 | 1.27 / 1.18 |
| Max entry 8 | 1.39 / 1.35 | 1.64 / 1.54 |
| SL price ka 1% (aaj gold $36, BTC $470) | 1.19 / 1.04 | 1.37 / 1.54 |
| SL price ka 1.5% (aaj gold $54, BTC $700) | 1.33 / 1.31 | 1.37 / 1.33 |
| SL price ka 2% (aaj gold $72, BTC $940) | 1.33 / 1.25 | 1.20 / 1.30 |
| Breakeven SL ki aadhi doori par | 1.37 / 1.33 | 1.33 / 1.49 |
| Breakeven SL ki dugni doori par | 1.32 / 1.02 | 1.64 / 1.37 |
| TP = 3 x SL | 1.10 / 1.30 | 1.26 / 1.11 |
| Trail 2 x SL ke baad shuru | 1.32 / 1.25 | 1.46 / 1.45 |
| **Sirf BUY** | 2.10 / 1.77 | 1.90 / 1.23 |
| **Sirf SELL** | **0.56 / 0.75** | 1.18 / 2.08 |

**Isse kya samajh aata hai**

- **Gold me SELL ne dono hisso me loss diya.** Gold 9 saal me zyada tar upar gaya, isliye BUY aage bhi itna achha chalega, yeh pakka nahi. EA me BUY / SELL chunne ka input nahi hai.
- **InpTP 0 rakhein.** Door ka TP bhi bade winners kaat deta hai.
- **Fixed SL chahiye to** gold 55, BTC 700 se shuru karein. BTC ki sabse buri trade -57% se -4% (ek order ke price ka) ho gayi, par PF bhi kam hua.
- **Gold me 1 entry ka result DCA + pyramid se behtar tha** (naye saalon me PF 1.71 aur 1.37), BTC me ulta.
- **Lagataar loss:** gold me 10, BTC me 23 trades tak lagataar loss me gayi.

**Test ki hadd**

- Edge statistics se pakka sabit nahi (t = 1.73 gold, 1.76 BTC; aam taur par 2 chahiye). 70 se zyada variant dekhkar yeh chune gaye, isliye asli result kamzor ho sakta hai.
- Entry us price par bhari maani jahan pullback ka level chhua; asli me spread aur slippage se thoda farak aayega.
- Aapke broker ki candles alag hongi, isliye trades bilkul same nahi aayengi.
- v1.05 asli MetaEditor me compile hui hai: 0 errors, 0 warnings. Trades ki jaanch MT5 ki nakal (C++ mock) me hui hai, asli Strategy Tester ya live chart par nahi.

## Lagane ka tareeka

1. `PureSwingEA.mq5` ko `MQL5/Experts` me daalein, MetaEditor me F7 dabayein. 0 errors hone chahiye; error aaye to screenshot bhejein.
2. XAUUSD ya BTCUSD ka chart kholein (koi bhi timeframe), EA lagayein, `PSE_XAU.set` ya `PSE_BTC.set` load karein, Algo Trading ON.
3. **Ek symbol par ek hi chart.** Do chart par lagayenge to dono ek hi trade ko sambhalenge.
4. Dusre symbol par bhi chalti hai (0 = automatic), par test sirf gold aur BTC ka hai.
5. Strategy Tester: "Every tick based on real ticks", kam se kam 3-5 saal.

**Dashboard (chart ke upar left me dark box, har 2 second me naya):** upar EA ka haal (RUNNING hara, ya laal me ALGO TRADING IS OFF / NO CONNECTION / STOPPED), phir bias, D1 aur H4 ka trend, khuli trade (lots, entry 2 of 4), average, SL aur wahan ka loss, abhi ka profit, drawdown, aur sabse neeche peele me EA abhi kis cheez ka intezaar kar rahi hai. "ALGO TRADING IS OFF" likha ho to EA order nahi bhej sakti: button ON karein. Mobile app me dashboard nahi dikhta, sirf computer ya VPS ke MT5 me.

**Dhyan rakhein**

- Max drawdown poore account ki equity dekhta hai: doosri EA ya manual trade ka loss bhi ginega, par band sirf is EA ki trades hongi. Dobara chalane ke liye EA hatakar phir lagayein. Broker ka credit / bonus balance me gina jaata hai.
- Weekend gap me SL se zyada loss ho sakta hai. Trades aam taur par 1 din khuli rehti hain, isliye swap lagega.
- Hedging aur netting dono account chalte hain. Netting me us symbol par pehle se koi trade ho to EA nayi trade nahi leti.
- **Trade nahi aa rahi?** Dashboard dekhein. "No clear bias" = sideways. "The spread is over 15% of the SL distance" = SL is symbol ke liye bahut chhota hai (BTC par $40 ka SL kaam nahi karega).
- Ek order ka SL hata denge to EA usse wapas laga degi. Par trade ke beech me InpTP ko 0 karenge to pehle se laga TP nahi hatega; use haath se hatayein.
- Strategy Tester me server time ko UTC maana jaata hai, isliye Asia sweep setup wahan 2-3 ghante khisak sakta hai. Live me sahi rehta hai.
