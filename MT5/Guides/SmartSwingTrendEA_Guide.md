# SmartSwingTrendEA v1.00 – Guide (price action + sideways filter)

**Pehle yeh padhein:** EA sideways market me nayi trade nahi leta. M5 par aam din Gold me 12 aur BTC me 14 trades aati hain (filter se pehle 26 aur 40), M15 par kam. **v2.08 me naya: M15 par 3 aur setup (VWAP retest, EMA zone, RSI 2 dip), koi naya input nahi.** Sideways market me yeh bhi trade nahi lete. M5, M30 aur H1 me kuch nahi badla. Pehle demo par chalayein.

**Yeh EA kahan se aayi:** SwingZonePullbackEA v2.09 ka agla version, naye naam aur naye magic number ke saath. Guide me "v2.0x" wali baatein usi purani EA ke test hain. Purani EA ki khuli trades ko yeh nahi sambhalti; unhe purani EA se hi band hone dein. Dono ko ek symbol par saath na chalayein, risk double hoga.

**Is EA me naya**

- **Tez palatna:** H1 par saaf ulti chaal bane to EMA 200 ka intezaar kiye bina nayi taraf trade.
- **BUY aur SELL ek saath:** palatne ke baad nayi taraf ki trade, purani taraf ki khuli trades ke rehte bhi aa sakti hai (sirf hedging account).
- **Tight trail palatne par:** trend trade ke khilaf jaane lage to trail step aadha ho jaata hai, taaki profit jaldi book ho.
- Koi naya input nahi. Sideways ka rule, SL aur Max drawdown waise hi hain.

## Sideways filter (hamesha ON, koi input nahi)
BUY ke liye dono cheezein chahiye, SELL iska ulta:

1. **Market trend me ho:** H1 par EMA 20 > EMA 50 > EMA 200. Yeh line na bane to market SIDEWAYS = koi nayi trade nahi.
2. **Confirmation:** entry timeframe par EMA 20 > EMA 50, aur setup ki candle EMA 50 ke upar close ho.

Khuli trades par iska asar nahi: unka SL, trail aur exit chalta rehta hai.

**Tez palatna.** Trend ki taakat = H1 ki 24 candles me price seedha kitna chala ÷ kul kitna ghooma. 1 = seedhi chaal, 0 = sideways.

- Taakat 0.5 ya zyada, H1 me HH + HL, EMA 20 > EMA 50 aur close EMA 20 ke upar: BUY turant allow. SELL iska ulta.
- 0.5 se kam ho to upar wale do niyam hi chalte hain, yaani sideways me no trade.
- Panel par "FAST TURN UP" ya "FAST TURN DOWN" likha aata hai.

| 2 saal, 9 markets, H1 entry (nakli MT5) | Bina tez palatna | Tez palatna |
|---|---|---|
| Setup ka SL, trail nahi: PF, total | 1.25, +807R | 1.27, +952R |
| **Fixed SL + trail (set file jaisa): PF, total** | **1.22, +689R** | **1.19, +666R** |

Yaani set files ke tareeke me yeh trades badhata hai (5,170 se 5,642), par kul profit nahi badhata. 0.5 isi data se chuna gaya. 0.3 par nateeja saaf kharab tha.

**EMA kyun chuni?** Saare indicators ek hi trades par test kiye (TradingView, profit factor: purane saal / naye saal):

| | Gold M15 | BTC M15 | Gold M5 | BTC M5 |
|---|---|---|---|---|
| Koi filter nahi | 1.05 / 1.38 | 1.06 / 1.15 | 0.95 / 1.26 | 0.91 / 0.98 |
| **EMA 20/50/200 + confirmation** | **1.29 / 1.61** | **1.29 / 1.49** | **1.03 / 1.44** | **1.08 / 1.24** |
| Sirf sideways wali trades (ab band) | 0.85 / 1.03 | - | - | 0.67 / 0.76 |
| ADX > 20 | 0.97 / 1.24 | 0.99 / 1.03 | 0.88 / 1.14 | - |
| Bollinger width | 1.03 / 1.28 | - | - | - |
| RSI > 50 (H1) | 1.10 / 1.41 | - | - | - |
| Stochastic RSI | 1.02 / 1.39 | - | - | - |

- M15: 2019-23 / 2024-26. Gold M5: Jun 2022 - Aug 2024 / Sep 2024 - 2026. BTC M5: Jun 2023 - Feb 2025 / Mar 2025 - 2026.
- Trend rule 2, fixed SL (price ka 0.4-1%), trail, 20 trades ki hadd aur swap ke bina. "-" = nahi naapa.
- Fibonacci pullback setup ke andar pehle se hai.
- Filter inhi saalon ka data dekhkar chuna gaya, isliye asli saboot demo hoga.

## Win rate badhana: Legs 2 ya zyada
- **Legs 1:** poori trade chalti hai, koi TP nahi. Win rate kam, winners bade.
- **Legs 2 ya zyada (hedging account):** har doosri leg ka TP 1 x SL par. Gold SL $15 ho to +$15 par aadhi legs profit me band. Wahin baki legs ka SL entry par (breakeven) aa jaata hai, aur woh trail ke saath chalti hain. Legs 3 me 1 leg aur 5 me 2 legs book hoti hain.
- Yeh breakeven fixed SL aur $50 step se pehle bhi lag sakta hai.
- Netting account par saari legs ek position ban jaati hain, isliye wahan half booking nahi hoti.

| EA ke trail ke saath, purane / naye saal | Legs 1: win rate | PF | Legs 2: win rate | PF |
|---|---|---|---|---|
| Gold M15 (rule 0) | 34% / 33% | 1.49 / 1.45 | 43% / 44% * | 1.37 / 1.37 * |
| Gold M5 (rule 2) | 29% / 33% | 1.03 / 1.44 | 33% / 44% | 0.95 / 1.28 |
| BTC M15 (rule 0) | 37% / 42% | 0.98 / 1.07 | 50% / 52% | 0.95 / 1.14 |
| BTC M5 (rule 2) | 39% / 39% | 1.16 / 1.05 | 43% / 44% * | 1.07 / 1.03 * |

\* baki legs ke breakeven ke bina naapa.

- **Win rate badhta hai, par Gold me kul fayda 34-46% kam ho jaata hai** (naye saal, barabar risk par), kyunki bade winners aadhe reh jaate hain. Zyada win rate = zyada profit nahi.
- Strict entry (RSI 55, sirf breakout, H4 EMA, 3 me se 3 trend) se nateeja har symbol par behtar nahi hua, isliye nahi dali.

## BTC aur trail
BTC me $50 bahut chhoti chaal hai. BTC M15 ke usi test me $50 trail ke saath PF 0.98 / 1.07 raha, bina trail 1.28 / 1.68. Isliye BTC ki set files me ab trail **$500** hai.

## v2.05 ke purane numbers
Yahan se neeche ke saare test **sideways filter se pehle** ke hain. Trend rule 0:

| | M5 (zyada trades) | M15 (behtar nateeja) |
|---|---|---|
| Gold trades har din | 7-8 | 3 |
| BTC trades har din | 8-10 | 3-4 |
| Gold profit factor | 1.00 (2018-22), 1.13 (2022-26) | **1.31 (2018-26)** |
| BTC profit factor | 1.05 (2022-26) | 1.13 (2018-26) |

## Trend: sirf BUY ya sirf SELL
D1, H4 aur H1 par candles ke aakhri do swing high aur do swing low dekhe jaate hain:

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
2. **Pullback:** BOS ke baad price Fibonacci 0.382-0.79, FVG, order block ya breaker block me wapas aaye, phir engulfing ya hammer candle. SL = leg ke neeche. Nayi dip par re-entry milti hai, tight SL ke saath (M15 par time aur Fib ki shart, neeche dekhein).
3. **ICT:** swing low ka liquidity sweep, phir swing high ke upar close (MSS) FVG ke saath, phir us FVG me pehli dip jo tik jaye. SL = sweep ke neeche.
4. **CRT:** pichhli H1 ya H4 candle ka low sweep ho aur bullish candle wapas range ke neeche wale aadhe hisse me close ho. SL = sweep ke neeche.

## M15 ke 3 naye setup (v2.08, koi input nahi)
Sirf M15 par, aur sirf tab jab upar ke 4 setup me se koi entry na de. Trend, sideways filter aur EMA confirmation inpar bhi lagte hain, isliye **sideways market me inki bhi koi trade nahi**. BUY likha hai, SELL iska ulta:

1. **VWAP retest:** price din ke VWAP ke neeche jaye, candle wapas VWAP ke upar close ho, phir pehli bullish candle jiska low VWAP ko chhoo le.
2. **EMA zone:** ADX 14 25 se upar, candle ka low EMA 20 tak aaye, close EMA 50 ke upar, aur candle engulfing ya hammer ho. Do entry ke beech kam se kam 6 candles.
3. **RSI 2 dip:** 2 candle wala RSI 10 ke neeche gire (SELL me 90 ke upar jaye).

SL: fixed SL (set files me Gold $20, BTC $500). InpFixedSL = 0 ho to pichhli 10 candles ke low ke neeche. **Yeh 0 wala SL lambe test me nahi naapa gaya.**

TradingView, 2019 - Dec 2026, M15, trend rule 0, EA ke trail ke saath:

| | Trades | PF purane / naye saal | Total | Max drawdown |
|---|---|---|---|---|
| Gold v2.07 | 3,469 | 1.42 / 1.55 | +761R | 93R |
| Gold + VWAP | 4,053 | 1.44 / 1.57 | +913R | 102R |
| Gold + VWAP + EMA zone | 4,308 | 1.43 / 1.53 | +936R | 118R |
| **Gold v2.08 (teeno)** | **5,252** | **1.45 / 1.55** | **+1,171R** | **138R** |
| BTC v2.07 | 4,505 | 1.07 / 1.08 | +134R | 234R |
| BTC + VWAP | 5,229 | 1.06 / 1.12 | +176R | 247R |
| BTC + VWAP + EMA zone | 5,621 | 1.09 / 1.16 | +263R | 235R |
| **BTC v2.08 (teeno)** | **6,651** | **1.07 / 1.15** | **+280R** | **272R** |

- **Trades lagbhag 50% badhi:** Gold me din ki average 1.7 se 2.5, BTC me 1.5 se 2.3. Har trade ki quality lagbhag wahi rahi.
- **Drawdown bhi badha:** Gold me 48%, BTC me 16%. Lot usi hisaab se chhota rakhein.
- BTC ka fayda patla hai (PF 1.07 / 1.15). Spread zyada ho to khatam ho sakta hai.
- Test me ek saath khuli trades ki hadd nahi thi. Set files me 10 ki hadd hai, isliye EA ki trades kam hongi. Swap aur news shamil nahi.
- Teeno setup inhi saalon ka data dekhkar chune gaye. Asli saboot demo hoga.
- M5 par yeh setup saaf behtar nahi nikle, isliye wahan nahi lage. M30 aur H1 par test nahi hue.
- VWAP broker ke server din aur tick volume se banta hai, isliye TradingView se thoda alag ho sakta hai.

## Exit
- SL hamesha broker ke paas rehta hai.
- **Fixed SL (InpFixedSL):** entry se kitne $ peeche SL lage. Gold 15 = BUY 4000 par SL 3985. Har setup aur re-entry par yahi lagta hai. 0 = SL setup ke hisaab se (upar likha hua).
- Fixed SL tab tak nahi hilti jab tak price ek trail step aapke haq me na chale, ya H1 ka naya HL / LH na bane (woh bhi ek step ke baad). Bilkul na hile, iske liye `InpTrailStep = 0`.
- Legs 1 me TP nahi (Legs 2+ upar dekhein). Pichhli 40 candles (H1 entry par 20) ke low ke neeche candle close ho to saari khuli BUY trades band.
- 10 din ki candles poori hone par trade band.

## SL trail (Trail step $)
Do trail saath chalte hain, aur EA wahi SL rakhta hai jo **aapke liye behtar** ho.

**1. Step trail, hamesha.** Gold me step 30 aur BTC me 500 par:

| Gold: price kitna chala | BTC: price kitna chala | SL kahan |
|---|---|---|
| $30 | $500 | Entry par (breakeven) |
| $60 | $1,000 | Entry se 1 step profit par |
| $90 | $1,500 | 2 step profit par, aage bhi aise hi |

**2. H1 ka HL / LH.** H1 me HH + HL ho to BUY ka SL aakhri HL ke thoda neeche, LH + LL ho to SELL ka SL aakhri LH ke thoda upar. Yeh tabhi lagta hai jab step wale SL se behtar ho.

**3. Palatne par tight.** Taakat trade ke khilaf 0.25 ya zyada ho, ya EA ab ulti taraf trade le rahi ho, to step **aadha** (Gold 30 se 15, BTC 500 se 250). Trend theek rahe to poora step, yaani dheela trail.

- Isse bhi zyada dheela trail (1.5x aur 2x) test kiya: M5 aur M15 me profit 4-9% kam hua, isliye nahi dala.
- Tight trail ka asar chhota hai: M5 me kul +805R se +825R, 2 saal ke test me lagbhag barabar.
- Loss wali trade ko profit ke intezaar me nahi rokte: uski SL aur Max drawdown hamesha chalte hain.

$ ka hisaab:

- $ ka matlab **price ki chaal** hai, account ka profit nahi.
- Panel par "SL trail: steps of 30.00" likha aata hai. Input badalte hi yeh number badalna chahiye. Na badle to nayi file chart par nahi lagi.
- Step chhota karte hi khuli trades ki SL agle ticks me aage aati hai. Step bada karne par jo SL aage aa chuki hai woh wahin rehti hai: SL kabhi peeche nahi jaati.
- 0 = dono trail band. 40 candle wala exit phir bhi chalta hai; jo pehle aaye.

Step ka asar (nakli MT5, Oct - Dec 2026, M5, 0.01 lot, fixed SL Gold $15 / BTC $300):

| Gold step | Trades | Win | PF | Total | BTC step | Trades | Win | PF | Total |
|---|---|---|---|---|---|---|---|---|---|
| 5 | 671 | 38% | 1.09 | +$205 | 50 | 908 | 53% | 1.74 | +$342 |
| 10 | 671 | 30% | 1.22 | +$747 | 200 | 900 | 36% | 1.58 | +$538 |
| **30** | 601 | 29% | 1.86 | +$3,814 | 300 | 883 | 35% | 1.97 | +$1,029 |
| 50 | 582 | 31% | 1.97 | +$4,285 | **500** | 844 | 31% | 2.24 | +$1,580 |

Chhota step = zyada jeet par chhote profit. Bade winners kat jaate hain. Bahut chhote step (Gold 2 ya kam) ka nateeja is test se nahi bataya ja sakta, kyunki candle ke andar ke ticks andaza hain.

## Max drawdown (Max drawdown %)
Yeh EA ki **akeli loss ki hadd** hai. Default 20.

- **Naap:** EA lagne ke baad ka sabse bada balance, aur abhi ki equity (khuli trades ka loss mila kar). Farq 20% ho jaye to hadd poori.
- **Tab kya hota hai:** EA apni saari khuli trades band karti hai aur nayi trade nahi leti. Panel par "STOPPED: max drawdown" likha aata hai.
- **Phir kaise chalu ho:** EA ko chart se hata kar dobara lagayein (ginti naye sire se), ya % badha dein. MT5 restart ya input badalne se ginti nahi mitti.
- Poore **account** ki equity dekhi jaati hai. Gold aur BTC dono chart par EA ho, ya aap haath se trade karein, to sab ka loss ginti me aata hai. Band sirf EA apni trades karti hai.
- Paisa daalna ya nikaalna loss nahi gina jaata.
- Hadd par trades market price par band hoti hain, isliye gap ya tez market me loss 20% se thoda zyada ho sakta hai. Market band ho to khulne par hi trades band hongi.
- 0 = off. Tab loss par sirf har trade ki SL hai.

## Re-entry (tight SL)
InpFixedSL = 0 par tight SL lagta hai. Fixed SL ho to re-entry par bhi wahi fixed SL lagega. Ek hi leg me doosra pullback aaye aur confirm candle bane to EA dobara entry leta hai. Pehli entry ka SL poori leg ke neeche hota hai, **re-entry ka SL sirf us naye pullback ke low ke neeche**. Order comment me "SZ Re-entry" likha aata hai.

### M15 ki re-entry: time + Fibonacci (v2.07, koi input nahi)
M15 par re-entry tabhi milti hai jab dono baatein sahi hon:

1. Dip Fibonacci 0.382-0.79 me ho. Sirf FVG ya order block kaafi nahi.
2. Time 7:00 se 20:00 UTC ho, yaani India me 12:30 PM se 1:30 AM.

Pehla pullback, breakout, ICT aur CRT pehle jaise hain. Har test alag kiya gaya (TradingView, EA ke trail ke saath, PF purane / naye saal):

| Sirf re-entry trades | Gold M15 | BTC M15 | Gold M5 | BTC M5 |
|---|---|---|---|---|
| Har re-entry (v2.06) | 1.62 / 1.43 | 0.96 / 1.11 | 0.95 / 1.35 | 1.06 / 1.04 |
| Sirf 7-20 UTC | 1.55 / 1.77 | 1.10 / 1.14 | 0.89 / 1.43 | 1.14 / 1.01 |
| Sirf Fib zone | 1.53 / 1.52 | 1.03 / 1.15 | 0.98 / 1.37 | 1.02 / 1.03 |
| **Time + Fib** | **1.54 / 1.76** | **1.22 / 1.18** | 0.90 / 1.43 | 1.02 / 1.01 |
| Pichhli trades risk-free hon tabhi | 0.81 / 0.22 | 0.89 / 1.72 | 0.96 / 1.42 | 1.07 / 1.25 |

| Poori EA | Gold M15 | BTC M15 |
|---|---|---|
| v2.06: PF | 1.49 / 1.45 | 0.98 / 1.07 |
| **v2.07: PF** | **1.42 / 1.55** | **1.07 / 1.08** |
| v2.06: total | +522R / +480R | -46R / +65R |
| v2.07: total | +335R / +426R | +83R / +51R |

- **BTC M15 me fayda saaf hai. Gold M15 me mila-jula:** naye saal ka PF badha, purane ka ghata, aur trades 26% kam hone se kul R bhi kam hua.
- **M5 par rule nahi lagaya:** wahan re-entry behtar nahi hui, aur pichhle 60 din me aam din ki trades 12 se 8 (Gold) aur 14 se 9 (BTC) ho rahi thi.
- **"Pichhli trade risk-free" wala rule nahi dala:** Gold M15 me 2,195 me se sirf 50 re-entry bachi aur woh loss me rahi. BTC me PF kuch jagah behtar hua, par zyadatar re-entry chali gayi.
- M30 aur H1 par yeh rule test nahi hua, isliye wahan pehle jaisa hai.
- UTC time PC ki ghadi se nikalta hai, isliye PC ka time sahi rakhein. **Strategy Tester ko UTC ka pata nahi hota:** wahan 7-20 broker ke server time me gina jaata hai.

## Trail aur re-entry ka test
**Yeh table purane v2.03 ke trail ki hai** (H1 trend me step ruk jaata tha), trend rule 0, max 10 trades aur setup wale SL (InpFixedSL = 0) ki hai.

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

## 9 inputs
| Input | Default | Kaam |
|---|---|---|
| InpMagic | 281428 | EA ki pehchan, har chart ka alag |
| InpEntryTF | 5 | Entry timeframe: 5, 15, 30 ya 60 minute |
| InpTrendRule | 2 | 0 = 3 me se 2, 1 = teeno, 2 = 3 me se 2 aur mila-jula ho to pichhla trend |
| InpMaxTrades | 20 | Ek saath kitni trades khuli reh sakti hain (1-20). 0 = nayi trade band, khuli trades chalti rahengi |
| **InpLots** | 0.01 | Har leg ka lot |
| **InpLegs** | 1 | Har trade me kitni legs. 2 ya zyada = aadhi legs 1 x SL par profit me band |
| **InpMaxDDPct** | 20 | Max drawdown %: itna girne par EA ki sab trades band aur nayi trade nahi. 0 = off |
| **InpFixedSL** | 0 | Entry se kitne $ peeche SL. 0 = setup ka SL |
| InpTrailStep | 50 | Trail step, price me $. Set file: Gold 30, BTC 500. 0 = dono trail band |

## Set files
`Presets/SmartSwingTrend/` me 4 files hain:

| File | Magic | Fixed SL | Trail step | Trend rule | Max trades | Kab |
|---|---|---|---|---|---|---|
| SST_XAUUSD_M5.set | 281429 | $15 | $30 | 2 | 20 | Zyada trades |
| SST_XAUUSD_M15.set | 281428 | $20 | $30 | 0 | 10 | Behtar test nateeja |
| SST_BTCUSD_M5.set | 281439 | $300 | $500 | 2 | 20 | Zyada trades |
| SST_BTCUSD_M15.set | 281438 | $500 | $500 | 0 | 10 | Behtar test nateeja |

- Ek symbol par M5 **ya** M15 lagayein, dono nahi. Dono saath lagane se risk double hoga.
- Sab me lot 0.01, legs 1, max drawdown 20%. Price ke hisaab se: Gold lagbhag $3,565 par SL 0.4-0.6% aur trail 0.8%; BTC lagbhag $48,200 par SL 0.6-1% aur trail 1% (29 Dec 2026 ke price).
- Price bahut badal jaye (jaise Gold $5,000) to SL aur trail bhi usi hisaab se badhayein.
- Purani set files mat load karein: unme max drawdown nahi hai aur trail 50 hai.

## Risk aur balance
Fixed SL par hisaab seedha hai: 0.01 lot Gold, SL $15 = **$15 loss**. 0.01 lot BTC, SL $300 = **$3 loss**. 20 trades saath khuli hon to Gold me 20 x $15 = $300; $1,500 balance ka yeh 20% hai. Ek hi palat me EA ruk sakti hai, isliye Gold M5 par 20 trades ke liye **$3,000 ya zyada** rakhein, ya max trades ghatayein. BTC M5 me 20 x $3 = $60.

InpFixedSL = 0 par, Oct - Dec 2026 ke data me 0.01 lot ka SL loss:

| | Kam | Aam (median) | Zyada |
|---|---|---|---|
| Gold M5 (1 lot = 100 oz) | $2 | $11 | $55 |
| Gold M15 | $3 | $18.5 | $52 |
| BTC M5 (1 lot = 1 BTC) | $1 | $3 | $35 |
| BTC M15 | $1 | $5 | $37 |

- Yeh sab trades alag-alag SL ke saath khulti hain, zyadatar ek hi direction me. Trend palte to **saari ek saath** loss me ja sakti hain. Ab koi risk % trades ko nahi kaatta: 20 trades = 20 SL ka loss. Bachav sirf max drawdown hai.
- Set files ka test alag balance par (nakli MT5, Gold 18 Oct se, BTC 31 Oct se, 29 Dec 2026 tak, 0.01 lot, max drawdown 20%):

| Shuru ka balance | Gold M5 | Gold M15 | BTC M5 | BTC M15 |
|---|---|---|---|---|
| $1,000 | **20 Oct ko ruk gayi, $790** | **2 Nov ko ruk gayi, $798** | $2,574 | $1,442 |
| $3,000 | $7,507 | $4,428 | $4,574 | $3,442 |

- **Gold ka yeh profit pehle 5 hafton ka hai.** 23 Nov ke baad Gold loss me rahi: M5 PF 0.40, M15 PF 0.41. 4 December se $3,000 par chalane par Gold M5 20% hadd se ruk gayi ($2,399). BTC dono hisson me profit me rahi (M5 3.20 / 1.53).
- Rule 0 me 10 ya zyada trades wale din: Gold M5 par 51 me se 16, BTC M5 par 60 me se 31 ($20,000 balance).
- Test me sabse badi girawat bahut lambi thi: Gold M15 par 362R. Aaj ke median SL ($18.5) se 0.01 lot par yeh **lagbhag $6,700** banta hai (andaza). v2.09 me max drawdown ki hadd isse pehle EA ko rok degi. Isliye lot chhota rakhein.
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
- Yeh test har trade par barabar risk maanta hai, aur max drawdown ki hadd nahi lagata. EA ka nateeja alag hoga.
- M5 par spread ka asar bada hai. Broker ka spread zyada ho to M5 loss me ja sakta hai.

## Trade na le to
Chart ke panel me D1, H4, H1 ka trend aur wajah likhi hoti hai:

| Panel par | Matlab |
|---|---|
| FAST TURN UP / DOWN | Tez palatna: saaf ulti chaal mili |
| BUY tight / SELL tight | Us taraf ki trades ka trail step aadha |
| Open profit: BUY, SELL, total | Dono taraf ka mila hua khula profit. Trend strength: 0 = sideways, 1 = tez UP, -1 = tez DOWN |
| Market: SIDEWAYS / Sideways market, no trade | H1 EMA 20/50/200 line me nahi hain |
| H1 EMAs are against the trend, no trade | EMA aur structure ulti taraf hain |
| ... without EMA confirmation | Setup bana, par entry timeframe ki EMA saath nahi |
| re-entry outside Fibonacci ... | M15: dip Fib zone me nahi thi |
| re-entry only 07:00-20:00 UTC | M15: re-entry ka time nahi hai |
| Not enough H1 history for EMA 200 | H1 ka chart ek baar kholein, history load hogi |
| No clear trend, no trade | Structure mila-jula hai |
| Only BUY, waiting for a setup | Trend UP hai, setup ka intezaar |
| max open trades reached | Itni trades pehle se khuli hain |
| spread is high | Spread SL ke 15% se zyada hai |
| STOPPED: max drawdown ... reached | Hadd poori hui. EA hata kar dobara lagayein ya % badhayein |

## Install
1. File ko `MQL5/Experts/` me copy karein, MetaEditor me kholkar **F7** dabayein.
2. Kisi bhi timeframe ke chart par lagayein, Inputs > Load se set file chunein, Algo Trading ON karein.
3. Strategy Tester: "Every tick based on real ticks", apne broker ka data, jitne purane saal milein.
4. Phir 2-3 mahine demo.

## Bug check
Purani EA ka v2.00 asli MT5 par compile hokar demo me trades le chuka hai. **SmartSwingTrendEA v1.00 abhi asli MT5 me compile nahi hui** (MetaEditor me F7 dabayein). Yeh paanch checks nakli MT5 (C++) par hue:

1. **Entries ka hisaab:** 6 runs ki 3,168 entries ko Python me alag se jaancha: 3,104 purane rule se, 64 tez palatne se, **0 galat**.
2. **BUY + SELL saath (12 runs):** aam data me dono saath khuli hi nahi, isliye har 6 ghante par zabardasti palat kar jaancha. Ek taraf ka exit doosri taraf ki trade band nahi karta. Netting account me ulti trade nahi khulti.
3. **Max drawdown (7 runs):** hadd par sab band aur nayi trade nahi; restart, close fail, dobara lagana, paisa daalna / nikaalna. Doosri EA aur haath ki trades ko haath nahi lagaya.
4. **Fault tests (10) aur 6 symbols:** restart, order fail, adhoori legs, data late, EA band rehna, netting, chhoti history, sab ek saath. Crash, double trade ya peeche jaati SL nahi mili.
5. **Purani galti theek:** candles na milne par exit ki jaanch agli candle tak ruk jaati thi, ab agle tick par dobara hoti hai.

- Netting account par ek symbol par ek hi position hoti hai, isliye wahan ek time par ek hi trade chalegi. Hedging account behtar hai.

Grid, martingale, DCA aur hedge nahi hai. Profit ki guarantee nahi hai.
