# SwingZonePullbackEA v2.05 – Guide (pure price action)

**Pehle yeh padhein:** M5 ki set files ab trend rule 2 par hain: aam din BTC me 40 aur Gold me 26 trades. 20 ki guarantee nahi hai. Zyada trades me har trade ka fayda kam ho jaata hai aur BTC lambe test me loss me raha. M15 behtar raha. Pehle demo par chalayein.

Neeche ki table trend rule 0 ki hai:

| | M5 (zyada trades) | M15 (behtar nateeja) |
|---|---|---|
| Gold trades har din | 7-8 | 3 |
| BTC trades har din | 8-10 | 3-4 |
| Gold profit factor | 1.00 (2018-22), 1.13 (2022-26) | **1.31 (2018-26)** |
| BTC profit factor | 1.05 (2022-26) | 1.13 (2018-26) |

## Trend: sirf BUY ya sirf SELL
Koi indicator nahi. D1, H4 aur H1 par candles ke aakhri do swing high aur do swing low dekhe jaate hain:

- **HH + HL = UP**
- **LH + LL = DOWN**
- Mila-jula = trend nahi

Swing = beech ki candle, jiske dono taraf 3-3 candles usse neeche (high) ya upar (low) hon.

| InpTrendRule | Matlab | Kitni baar milta hai |
|---|---|---|
| 0 | 3 me se kam se kam 2 UP hon aur koi DOWN na ho = sirf BUY. Ulta = sirf SELL | lagbhag 33% samay |
| 1 | Teeno UP = sirf BUY, teeno DOWN = sirf SELL | lagbhag 10% samay |

Rule 1 me Gold M5 par din ki sirf 1-2 trades bani aur PF 1.06 raha.

**Rule 2 (default, sabse zyada trades):** rule 0 jaisa, par trend mila-jula ho jaye to EA **pichhla saaf trend pakde rakhta hai**. Isse bina trade wale din lagbhag khatam ho jaate hain.

| M5, 60 din, max 20 trades, fixed SL | Aam din | 20+ trades wale din | 0 trade wale din | PF |
|---|---|---|---|---|
| BTC rule 0 | 15 | 57 me se 23 | 13 | 1.27 |
| **BTC rule 2** | **40** | **57 me se 55** | 0 | 1.08 |
| Gold rule 0 | 4 | 48 me se 9 | 17 | 1.69 |
| **Gold rule 2** | **26** | **48 me se 38** | 1 | 1.71 |

Lamba test (TradingView, fixed SL = price ka %, max 20 trades, trail ke bina):

| M5 | Kharcha (round trip) | Trades | PF | Total |
|---|---|---|---|---|
| Gold rule 0, SL 0.4%, 2022-26 | 0.01% | 12,743 | 1.27 (hisaab se) | +1,242R |
| Gold rule 2, SL 0.4%, 2022-26 | 0.01% | 38,885 | 1.13 (hisaab se) | +1,848R |
| Gold rule 0, SL 0.4%, 2022-26 | 0.03% | 12,743 | 1.12 | +605R |
| **Gold rule 2, SL 0.4%, 2022-26** | 0.03% | 38,885 | **0.99** | -96R |
| **BTC rule 2, SL 0.6%, Jul 2024 - Dec 2026** | 0.03% | 30,661 | **0.93** | -991R |

Yaani zyada trades tabhi theek hain jab spread kam ho, aur BTC me rule 2 lambe test me **loss** me raha. Behtar trades chahiye to `InpTrendRule = 0`.

## 4 setups (BUY likha hai, SELL iska ulta)
Har setup candle CLOSE hone par hi banta hai.

1. **Breakout (BOS):** swing high ke upar pehla strong close, leg average range ka 3 guna ya zyada. SL = leg ke Fib 0.786 ke neeche.
2. **Pullback:** BOS ke baad price Fibonacci 0.382-0.79, FVG, order block ya breaker block me wapas aaye, phir engulfing ya hammer candle. SL = leg ke neeche. Nayi dip par re-entry milti hai, tight SL ke saath.
3. **ICT:** swing low ka liquidity sweep, phir swing high ke upar close (MSS) FVG ke saath, phir us FVG me pehli dip jo tik jaye. SL = sweep ke neeche.
4. **CRT:** pichhli H1 ya H4 candle ka low sweep ho aur bullish candle wapas range ke neeche wale aadhe hisse me close ho. SL = sweep ke neeche.

## Exit
- SL hamesha broker ke paas rehta hai.
- **Fixed SL (InpFixedSL):** entry se kitne $ peeche SL lage. Gold 15 = BUY 4000 par SL 3985. Har setup aur re-entry par yahi lagta hai. 0 = SL setup ke hisaab se (upar likha hua).
- Fixed SL tab tak nahi hilti jab tak price ek trail step ($50) aapke haq me na chale. Bilkul na hile, iske liye `InpTrailStep = 0`.
- Fixed TP nahi. Pichhli 40 candles (H1 entry par 20) ke low ke neeche candle close ho to saari khuli BUY trades band.
- 10 din ki candles poori hone par trade band.

## SL trail (InpTrailStep)
EA khud chunta hai ki kaunsa trail lagega. Panel par "SL trail" line me likha hota hai.

**1. Market achha ho:** H1 trade ki taraf structure bana raha ho.

- BUY: H1 me HH + HL ho to SL aakhri HL ke thoda neeche.
- SELL: H1 me LH + LL ho to SL aakhri LH ke thoda upar.
- Naya HL ya LH bante hi SL aage badhti hai. Is waqt $50 wale steps ruk jaate hain, isliye $50 par breakeven bhi nahi hota.

**2. Baki waqt:** step trail. `InpTrailStep = 50` par:

| Price kitna chala | SL kahan |
|---|---|
| $50 | Entry par (breakeven) |
| $100 | Entry se $50 profit par |
| $150 | $100 profit par, aage bhi har $50 par |

- $50 ka matlab **price ki chaal** hai, account ka profit nahi.
- SL kabhi peeche nahi jaati. `InpTrailStep = 0` dono trail band karta hai.
- 40 candle wala exit bhi chalta rehta hai; jo pehle aaye.

## Re-entry (tight SL)
InpFixedSL = 0 par tight SL lagta hai. Fixed SL ho to re-entry par bhi wahi fixed SL lagega. Ek hi leg me doosra pullback aaye aur confirm candle bane to EA dobara entry leta hai. Pehli entry ka SL poori leg ke neeche hota hai, **re-entry ka SL sirf us naye pullback ke low ke neeche**. Order comment me "SZ Re-entry" likha aata hai.

## Trail aur re-entry ka test
Yeh table trend rule 0, max 10 trades aur setup wale SL (InpFixedSL = 0) ki hai.

60 din (Oct - Dec 2026, Yahoo data), total $ price me, 1 unit:

| | BTC M5 | BTC M15 | Gold M5 | Gold M15 |
|---|---|---|---|---|
| Koi trail nahi | +59,144 | +152,044 | +697 | +135 |
| Sirf step 50 | +9,523 | +26,126 | +792 | +626 |
| Step 50 + H1 HL/LH | +25,546 | +96,127 | +627 | +618 |
| **Step 50 + H1 + tight re-entry (v2.03)** | **+35,990** | **+64,765** | **+718** | **+649** |

- BTC me $50 chhoti chaal hai (M5 ka aam SL $274 door), isliye step 50 bade winners jaldi kaat deta hai. BTC me 500 try karne layak hai.
- Gold me $50 badi chaal hai, wahan step kam hi lagta hai.
- Tight re-entry se win rate 3-8% kam hota hai, kyunki SL jaldi lagti hai. BTC M15 me total bhi kam hua.
- Baki 7 symbols par bina trail ke tight re-entry se M5 thoda kharab hua (PF 1.02 se 0.96), M15 barabar raha. Yaani fayda pakka nahi hai.
- Sirf 60 din hain, aur candle ke andar price ka raasta andaza hai.

## 10 inputs
| Input | Default | Kaam |
|---|---|---|
| InpMagic | 281328 | EA ki pehchan, har chart ka alag |
| InpEntryTF | 5 | Entry timeframe: 5, 15, 30 ya 60 minute |
| InpTrendRule | 2 | 0 = 3 me se 2, 1 = teeno, 2 = 3 me se 2 aur mila-jula ho to pichhla trend |
| InpMaxTrades | 20 | Ek saath kitni trades khuli reh sakti hain (1-20). 0 = nayi trade band, khuli trades chalti rahengi |
| **InpLots** | 0.01 | Har leg ka lot |
| **InpLegs** | 1 | Har trade me kitni legs |
| InpMaxRiskPct | 2.0 | **Saari khuli trades** ka milakar SL par max loss, balance ka % (0 se 100). 0 = limit band |
| InpDailyLossPct | 3 | Din ke shuru ki equity se itna % loss = us din nayi trade nahi. Khuli trades band nahi hoti. 0 = off |
| **InpFixedSL** | 0 | Entry se kitne $ peeche SL. 0 = setup ka SL |
| InpTrailStep | 50 | Step trail, price me $. 0 = dono trail band |

## Set files
`Presets/SwingZonePullback/` me 4 files hain:

| File | Magic | Fixed SL | Trend rule | Max trades | Kab |
|---|---|---|---|---|---|
| XAUUSD_M5.set | 281329 | $15 | 2 | 20 | Zyada trades |
| XAUUSD_M15.set | 281328 | $20 | 0 | 10 | Behtar test nateeja |
| BTCUSD_M5.set | 281339 | $300 | 2 | 20 | Zyada trades |
| BTCUSD_M15.set | 281338 | $500 | 0 | 10 | Behtar test nateeja |

- Ek symbol par M5 **ya** M15 lagayein, dono nahi. Dono saath lagane se risk double hoga.
- v1.00 chal raha ho to pehle uski trades band karein, phir yeh version lagayein. v1.00 ki set files isme mat load karein.

## Risk aur balance
Fixed SL par hisaab seedha hai: 0.01 lot Gold, SL $15 = **$15 loss**. 0.01 lot BTC, SL $300 = **$3 loss**. 20 trades saath khuli hon to Gold me 20 x $15 = $300; 2% ki hadd par iske liye $15,000 balance chahiye, warna trades kam aayengi.

InpFixedSL = 0 par, Oct - Dec 2026 ke data me 0.01 lot ka SL loss:

| | Kam | Aam (median) | Zyada |
|---|---|---|---|
| Gold M5 (1 lot = 100 oz) | $2 | $11 | $55 |
| Gold M15 | $3 | $18.5 | $52 |
| BTC M5 (1 lot = 1 BTC) | $1 | $3 | $35 |
| BTC M15 | $1 | $5 | $37 |

- Yeh sab trades alag-alag SL ke saath khulti hain, par ek hi direction me. Trend palte to **saari ek saath** loss me ja sakti hain. `InpMaxRiskPct` isi kul loss ki hadd hai.
- Balance chhota ho to yeh hadd trades kaat deti hai. Usi data me v2.00 (rule 0) ke saath Gold M5: $1,000 par din ki 1.4 trades, $5,000 par 6, $20,000 par 7.2. BTC M5: $1,000 par 6.5, $5,000 par 10.4.
- Rule 0 me 10 ya zyada trades wale din: Gold M5 par 51 me se 16, BTC M5 par 60 me se 31 ($20,000 balance).
- Test me sabse badi girawat bahut lambi thi: Gold M15 par 362R. Aaj ke median SL ($18.5) se 0.01 lot par yeh **lagbhag $6,700** banta hai (andaza). EA me kul drawdown ki hadd **nahi** hai: har naye din trade phir shuru hoti hai. Isliye lot chhota rakhein aur daily loss ki hadd band na karein.
- SL ke paar gap aaye to loss socha hua se zyada ho sakta hai.

## Test ka sach
TradingView Strategy Tester, OANDA XAUUSD aur Bitstamp BTCUSD. Trend rule 0, max 10 trades. 1R = ek trade ka risk. Kharcha Gold 0.01%, BTC 0.03% per round trip. Swap shamil nahi.

| Symbol, TF | Period | Trades | Win rate | PF | BUY PF | SELL PF | Total | Max drawdown |
|---|---|---|---|---|---|---|---|---|
| **Gold M15** | 2018 - 2026 | 7,680 | 23% | **1.31** | 1.48 | 1.06 | +1,712R | 362R |
| Gold M15 | sirf 2018 - 2021 | 3,334 | 21% | 1.22 | 1.35 | 1.05 | +541R | 362R |
| Gold M5 | 2022 - 2026 | 10,462 | 26% | 1.13 | 1.31 | 0.86 | +933R | 567R |
| **Gold M5** | 2018 - 2022 | 10,264 | 23% | **1.00** | 1.04 | 0.95 | +28R | 946R |
| Gold M5, rule 1 | 2022 - 2026 | 2,131 | 27% | 1.06 | 1.11 | 0.93 | +81R | 318R |
| BTC M15 | 2018 - 2026 | 10,912 | 19% | 1.13 | 1.26 | 0.95 | +1,095R | 741R |
| BTC M5 | 2022 - 2026 | 14,846 | 22% | 1.05 | 1.15 | 0.93 | +549R | 887R |

- **Har 4 me se 3 ya zyada trades loss hoti hain (BTC M15 me 5 me se 4).** Kamai kam par bade winners se aati hai, isliye winner ko haath se jaldi band na karein.
- SELL har jagah kamzor raha.
- **Yeh lamba test SL trail aur tight re-entry ke bina hai.**
- Setups aur settings 60 din ke data (Oct - Dec 2026) aur pehle ke tests dekhkar chune gaye. M15 ko behtar maine lambe test ke baad kaha, isliye asli saboot aapka demo hoga.
- Yeh test har trade par barabar risk maanta hai, aur risk % ya daily loss ki hadd nahi lagata. EA ka nateeja alag hoga.
- M5 par spread ka asar bada hai. Broker ka spread zyada ho to M5 loss me ja sakta hai.

## Trade na le to
Chart ke panel me D1, H4, H1 ka trend aur wajah likhi hoti hai:

| Panel par | Matlab |
|---|---|
| No clear trend, no trade | Structure mila-jula hai |
| Only BUY, waiting for a setup | Trend UP hai, setup ka intezaar |
| one leg risks ... limit is | Balance ke hisaab se risk zyada, trade skip |
| max open trades reached | Itni trades pehle se khuli hain |
| spread is high | Spread SL ke 15% se zyada hai |
| Daily loss limit reached | Agle din tak ruka hai |

## Install
1. File ko `MQL5/Experts/` me copy karein, MetaEditor me kholkar **F7** dabayein.
2. Kisi bhi timeframe ke chart par lagayein, Inputs > Load se set file chunein, Algo Trading ON karein.
3. Strategy Tester: "Every tick based on real ticks", apne broker ka data, jitne purane saal milein.
4. Phir 2-3 mahine demo.

## Bug check
- v2.00 asli MT5 par compile hokar demo me trades le chuka hai. v2.05 (trail, tight re-entry, fixed SL, rule 2) abhi sirf nakli MT5 (C++) me chala hai. Purane rule par Gold aur BTC ki saari 1,239 entries Python test se match hui. Rule 2 + fixed SL par 3,578 me se 3,512; baaki me se zyadatar isliye ki EA me 20 trades ki hadd bhari thi.
- 18 tarah ke tests: har candle par restart, order fail, adhoori legs, close fail, data late, EA band rehna, netting account, bada spread, withdrawal, SL change fail. Crash, double trade, hedge ya risk ki hadd todna nahi mila.
- Netting account par ek symbol par ek hi position hoti hai, isliye wahan ek time par ek hi trade chalegi. Hedging account behtar hai.

Grid, martingale, DCA aur hedge nahi hai. Profit ki guarantee nahi hai.
