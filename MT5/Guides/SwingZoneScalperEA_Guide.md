# SwingZoneScalperEA v1.01 – Guide (M1 scalper)

**Pehle yeh padhein:** 28 din ke test me spread kaatne ke baad Gold lagbhag barabari par raha (PF 1.05) aur BTC ka fayda do hafton se aaya (PF 1.16, baaki teen hafte loss). Yeh bahut chhota test hai. Pehle demo par chalayein.

Strategy wahi hai jo SwingZonePullbackEA ki hai, bas entry 1 minute par hoti hai. Yeh **alag EA hai**: purani EA ko nahi chhedti.

## v1.01 me kya badla
- **VWAP retest:** VWAP ab hamesha server din ki shuruaat se ginta hai. Pehle 10:00 ke baad sirf pichhle 10 ghante se ginta tha.
- **Paisa nikalna:** withdrawal ab daily loss nahi gina jaata. Pehle us minute nayi trade ruk jaati thi.
- **Log:** ek hi wajah (jaise "max trades") har minute baar-baar nahi likhi jaati. Wajah badle tabhi nayi line aati hai.
- **SL trail:** price SL ya TP ki freeze level ke andar ho to EA SL badalne ki koshish hi nahi karta. Kisi ek leg ka SL change fail ho to sirf wahi leg 5 second rukta hai, baaki legs ka trail chalta rehta hai.
- Strategy, inputs aur set files wahi hain. Neeche ke test v1.00 ke hain. VWAP fix se VWAP retest wali trades thodi alag ho sakti hain.

## Lagana
1. `SwingZoneScalperEA.mq5` ko `MQL5/Experts` me daalein, MetaEditor me kholkar **F7** dabayein.
2. Usi symbol ka **naya chart** kholein (M1 rakhein; EA har haal me M1 candles hi padhti hai).
3. EA lagayein, Inputs me **Load** se set file chunein: `XAUUSD_M1.set` ya `BTCUSD_M1.set`.
4. Algo Trading ON. Account **hedging** hona chahiye.

## Kab trade leti hai
1. **Trend:** D1, H4, H1 ki HH-HL ya LH-LL. UP = sirf BUY, DOWN = sirf SELL.
2. **Sideways me koi nayi trade nahi:** H1 par EMA 20/50/200 line me hon, aur M1 par EMA 20/50 wahi disha dikhaye.
3. **Setup:** breakout, Fibonacci pullback (FVG, order block, breaker), re-entry, ICT, CRT, VWAP retest, EMA zone, RSI 2 dip.
4. **Flow:** pichhle 5 minute me 3 se kam trades hui hon aur upar ke 1 aur 2 sahi hon, to candle band hote hi trade. Isi se 5 minute me 3 trades poori hoti hain.

**5 minute me 3 trades sirf trend me aati hain.** Test me market lagbhag 26% samay trend me tha; baaki samay EA chup rehti hai. Trend ke 99% waqt me 3 ya zyada trades aayi. Jab nahi aayi, wajah max trades ki hadd thi.

## SL aur trail
| | SL | Trail |
|---|---|---|
| Gold | entry se $5 peeche | +$2 par SL entry par, +$4 par SL +$2, +$6 par SL +$4 ... |
| BTC | entry se $200 peeche | +$100 par SL entry par, +$200 par SL +$100 ... |

- SL kabhi peeche nahi jaata, aur broker ke paas laga hota hai.
- Pichhli 40 candles ka low (SELL me high) toot kar candle band ho to saari trades band. 4 ghante ke baad bhi band.
- Legs 2 ya zyada: har doosri leg 1 x SL par profit book karti hai.
- `InpFixedSL = 0` karein to SL setup se banega.

## 10 inputs
| Input | Gold | BTC | Matlab |
|---|---|---|---|
| InpMagic | 281348 | 281358 | EA ki pehchaan. Doosri EA se alag rakhein |
| InpMinTrades | 3 | 3 | 5 minute me kam se kam itni trades (0 = sirf setups, max 5) |
| InpTrendRule | 2 | 2 | 0 = 3 me se 2, 1 = teeno, 2 = mixed me pichhla trend |
| InpMaxTrades | 30 | 50 | Ek saath kitni trades khuli |
| InpLots | 0.01 | 0.01 | Lot har leg ka |
| InpLegs | 1 | 1 | Ek trade me kitni legs |
| InpMaxRiskPct | 2 | 2 | Saari khuli trades ka SL par kul loss, % (0 = band) |
| InpDailyLossPct | 3 | 3 | Itna loss hua to us din nayi trade nahi (0 = band) |
| InpFixedSL | 5 | 200 | SL entry se kitne $ peeche |
| InpTrailStep | 2 | 100 | Trail ka step $ me (0 = band) |

Purani EA ke `InpEntryTF` ki jagah `InpMinTrades` hai, kyunki yahan timeframe hamesha M1 hai. Baaki 9 inputs wahi hain.

## Balance kitna ho (0.01 lot, 2% risk ki hadd)
Kam balance par risk ki hadd trades rok deti hai:

| Balance | Gold: trend me 3+ trades | BTC: trend me 3+ trades |
|---|---|---|
| $1,000 | 40% | 65% |
| $3,000 | 68% | 89% |
| $10,000 | 99% | 99% |

Risk % badhane se trades badhengi, par loss ki hadd bhi badhegi.

## Test: 1 se 29 Dec 2026, Yahoo M1 data, 0.01 lot, spread kaat kar
| | Gold (spread $0.21) | BTC (spread $17) |
|---|---|---|
| Trades | 3,706 | 6,533 |
| Trade wale din ki trades | 285 | 297 |
| Win / breakeven | 37% / 29% | 34% / 21% |
| Profit factor (pehla / doosra aadha) | 1.05 (0.93 / 1.16) | 1.16 (1.43 / 0.87) |
| Kul | +$264 | +$741 |
| Sabse bada drawdown | $579 | $541 |
| Hafte wise | -104, -263, +263, +368 | +818, -238, +433, -248, -24 |

- **Spread sab kuch hai.** Gold me spread $0.28 ho to PF 1.04, $0.35 ho to 0.98 (loss). BTC me $25 ho to 1.08. Commission wala account ho to commission bhi spread me jodein.
- Sirf setups (`InpMinTrades = 0`): Gold PF 1.07, BTC PF 1.12, trades ek-tihai se bhi kam, drawdown Gold me aadhe se kam ($272) aur BTC me $259. Flow trades sankhya badhati hain, quality nahi.
- SL aur trail ke size isi mahine ke data par chune gaye. Slippage nahi joda gaya. Candle ke andar price ka raasta maana gaya hai, asli tick par nateeja alag hoga.
- MT5 ke Strategy Tester me ise nahi chalaya gaya.

## Purani EA ke saath chalana
- Magic, panel aur memory alag hain. Test me doosri EA aur manual trades (dono disha) saath rakhe gaye: ek bhi nahi chhua gaya.
- **Risk judta hai.** Dono EA apni-apni 2% aur 3% ki hadd ginti hain, aur dono ek hi disha me ho sakti hain.
- Dono ki daily loss hadd account ki equity dekhti hai, isliye ek ka loss doosri ki nayi trades bhi rok sakta hai.
- Netting account par saath mat chalayein.
- Har din sainkdon orders aur SL changes jaate hain. Kuch broker aur prop firm isme hadd lagate hain; pehle pooch lein.

## Trade nahi aa rahi?
Chart ke panel ki teesri line me wajah likhi hoti hai: SIDEWAYS, spread zyada, max trades, risk ki hadd, daily loss ya margin. Spread SL ke 15% se zyada (Gold $0.75, BTC $30), ya trail step spread ke 2 guna se kam ho to EA nayi trade nahi leti.

> Yeh educational tool hai, financial advice nahi. Profit ki koi guarantee nahi.
