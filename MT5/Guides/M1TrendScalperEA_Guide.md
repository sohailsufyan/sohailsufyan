# M1TrendScalperEA v1.10 – Poori Guide (Gold aur BTC)

**Pehle yeh padhein**
- Is EA me **SL nahi hai**. Loss wali trade ko DCA, martingale aur hedge se sambhalta hai. Ek taraf lamba move sab legs ko nuksaan deta hai. Martingale isko aur tez karta hai. Gap aaye to equity stop se neeche bhi ja sakta hai.
- Hedge loss ko rokta hai, khatam nahi karta.
- Profit ka koi promise nahi. **Pehle demo par chalayein.**
- Sirf **XAUUSD/GOLD** aur **BTCUSD** pe chalta hai, aur **hedging account** chahiye.

---

## 1. Lagana
1. `M1TrendScalperEA.mq5` ko `MQL5/Experts` me daalein, MetaEditor me kholkar **F7** dabayein (0 error aana chahiye).
2. XAUUSD ya BTCUSD ka chart kholein. Timeframe koi bhi chalega, EA khud M1 pe kaam karta hai.
3. EA chart pe lagayein. Common tab me "Allow Algo Trading" on karein, aur upar ka **Algo Trading** button bhi on karein.
4. Gold aur BTC dono chalane hain to dono ke alag chart pe EA lagayein. Magic number same rakh sakte hain, kyunki EA symbol se alag pehchanta hai.

---

## 2. Trade kab leta hai (entry)
**Trend (InpTrendMode = 1, default):**
- **H1 ka trend** side tay karta hai: BUY ya SELL.
  - H1 ka structure (HH/HL ya LH/LL) aur EMA 7/21 dono dekhe jaate hain.
  - Dono alag baat kahein to sirf EMA 7/21 maana jaata hai.
- Entry tab hoti hai jab **M1 ki EMA 7/21 bhi usi taraf** ho. Isse EA girte hue price me BUY nahi karta.
- Chart pe lagate hi, agar dono ek taraf hain, to pehle tick pe trade le leta hai.
- Purana sakht niyam (H1 + H4 + M1 structure) code me hai (`InpTrendMode = 0`), par ab input nahi hai.

**Dobara entry (re-entry)**, jab tak trend bana rahe:

| Tareeka | Kab |
|---|---|
| Candle break | price pichhli M1 candle ka high (BUY) / low (SELL) tode |
| EMA pullback | price EMA 7–21 tak wapas aake trend ki taraf band ho |
| Retracement | pichhle move ka 38–62% wapas aake palte |
| Rejection wick | zone, EMA 21 ya HL/LH pe lambi wick |
| VWAP / POC | VWAP ya POC pe rejection wick |

**Scalping setups (v1.05, andar fix ON):** aapki list ke 30 scalping setup ab trade bhi kholte hain, sirf seekhte nahi:

| Naam | Setup |
|---|---|
| MASTER | HLOC zone + sweep + FVG + MSS + rejection |
| S1 | EMA pullback continuation |
| S2 | Session liquidity sweep + reversal |
| S4 | VWAP mean reversion |
| S5 | Bollinger squeeze breakout |
| S6 | RSI divergence micro-reversal |
| S7 | RBS / SBR role reversal (M5) |
| S8 | ATR expansion momentum |
| S9 | H1 zone + M1 trigger (sniper) |
| S10 | Range extreme (capped basket) |
| I1–I20 | 20 institutional setup: Asian sweep, Judas swing, Silver Bullet FVG, CRT D/3D, Turtle Soup, 1M open, macro level, OTE, OB, IFVG, EQH/EQL, mitigation block, Power of 3, BPR, RBS/SBR, inside bar, SMT, NWOG, premium/discount |

- Setup sirf **H1 trend ki taraf** trade kholta hai (code me `InpStrat = 1`; 2 = dono taraf, 0 = sirf seekhna).
- Koi setup SL/TP nahi lagata. Exit wahi smart trailing / basket / recovery se.
- Ek setup ek side me 15 minute me ek hi trade kholta hai.
- **Learning:** har setup ki jeet-haar yaad rehti hai. 30 trade ke baad koi setup average se bahut kharab nikle to uska sirf har 10vaan signal test ke liye trade hota hai. Panel pe "Best tag" dikhta hai.
- Experts tab me likha aata hai: `BUY 0.01 T strategy S1 ...`.

**Seemayein:**
- Ek candle me ek side se ek hi trade.
- Ek side me zyada se zyada **3** trend trades (`InpMaxTrend`). Jin trades ka profit lock ho chuka hai, wo nahi gini jaati.
- Do trades ke beech kam se kam **1 × ATR (M1)** ki doori. Strong trend me aadhi.
- Kisi side me DCA ya hedge chal raha ho to us side nayi trend trade nahi.

**Zones:** pichhle saal, 6 mahine, 3 mahine, mahine, hafte, 3 din aur din ka High / Low / Open / Close.

---

## 3. Profit kaise book hota hai (exit)
### Single trade: smart trailing
- Entry pe SL aur TP nahi lagta.
- Trade **1.5 × ATR (M1)** (fast mode me **1.0 × ATR**) aur kam se kam **3 spread** jitne profit me aaye, tab broker pe SL lagta hai. Wo SL hamesha profit me rehta hai: entry + commission/swap + thoda aur.
- Phir SL price ke peeche chalta hai:

| Market | SL ki doori |
|---|---|
| Strong trend (M1 aur H1+H4 saath, EMA faasla badh raha) | 2 × ATR (`InpTrailLoose`) |
| Normal | 1.2 × ATR (`InpTrailNormal`) |
| Trend palatne laga | 0.4 × ATR (`InpTrailTight`) |
| Aage W / M / 3M / 6M / Y level paas ho (Gold $1.5, BTC $150) | 0.4 × ATR, taaki level pe palatne se pehle profit lock ho |

- Price palat ke SL chhuye to trade **profit me band**. Yahi booking hai.
- Partial booking (aadha lot pehle band karna) is EA me **nahi** hai.

### Basket (jab DCA ya hedge laga ho)
- Basket ka kul profit **1 × ATR (M5)** (fast mode me 0.7 ×) (× lot) tak aaye to profit ke peeche trail lagta hai. Peak se neeche aane pe **poora basket band** hota hai. Target ka kam se kam 30% bachta hai.
- Basket me **5 ya zyada legs** (fast mode me **3**) hon to target ka 20% profit aate hi band.

### Smart recovery
- 3 ya zyada legs (fast mode me **2**) hon, ya hedge laga ho, to band hui profit wali trades ka **50%** (fast mode me **100%**) jama hota hai.
- Hedge ka profit hamesha **100%** jama hota hai.
- Us jama paise se sabse purani loss wali leg poori ya thodi-thodi band hoti hai.

---

## 4. Loss wali trade ka kya hota hai
**DCA** (`InpDca`):
- EA chart pe lagte hi khud pehchanta hai ki Gold hai ya BTC, aur usi ka DCA step leta hai:
  - Gold: **$5** price move (`InpDcaGold`)
  - BTC: **$200** price move (`InpDcaBtc`)
  - 0 daalo to auto: 1 × ATR (M15), jo market ki chaal ke hisaab se badalta rehta hai.
- $ ka matlab price ka move hai, P/L nahi. Gold 2650 → 2645 = $5.
- Price aakhri leg se itna ulta jaaye aur M1 pe palatne wali candle bane, tab nayi leg lagti hai.
- Step kabhi 3 spread se kam nahi hota.
- Auto (0) me: zone, VWAP, POC ya session level pe turant, warna 2 step ke baad. $ step me har jagah 1 step pe.
- Panel pe `DCA step $5.00 (input GOLD) | ATR M15 $5.60` dikhta hai. ATR dekh ke step chhota-bada kar sakte ho. Step bahut chhota rakhoge to legs jaldi-jaldi khulengi aur risk badhega.
- Ek side me zyada se zyada **10 legs**. News filter on ho to news ke 15 min aas-paas DCA nahi.

**Martingale / DCA increment** (input 3, 4):
- **Increment 0 (default):** pehli DCA leg = DCA lot, doosri leg se 1.3 guna: 0.01 → 0.01 → 0.02 → 0.02 → 0.03 … Ek leg zyada se zyada 10 × DCA lot.
- **Increment > 0:** har leg pe utna lot judta hai, martingale band. Jaise DCA lot 0.01, increment 0.02 → 0.01, 0.03, 0.05, 0.07 …
- Dono me Max total lot (input 9) ke upar DCA nahi lagti.

**Hedge** (andar ON):
- Smart hedge. Price average se kam se kam 1 × ATR (M15) ulta ho, aur H1+H4 basket ke saath na hon, tab:

| Kab | Hedge size |
|---|---|
| H1 aur H4 dono basket ke ulta ho jaayein | basket ke lot ka 50% |
| M5 ki strong candle W / M / 3M / 6M / Y level ko basket ke ulta tod ke band ho | 60% |
| Account sabse oonche balance se 8% neeche (har agla freeze 2% aur girne pe) | 100% (freeze) |

- Hedge band hota hai jab:
  - trend wapas basket ki taraf aa jaaye, ya
  - hedge profit me ho aur M1 pe basket ki taraf palatne wali candle bane, ya
  - hedge profit me ho aur price kisi zone pe basket ki taraf wick de.
- Hedge ka poora profit recovery me jaata hai aur sabse purani loss wali leg kaat-ta hai.
- Hedge laga ho to DCA nahi hota. Hedge band hone ke baad 30 minute tak naya hedge nahi.

---

## 5. Suraksha (protection)

| Input | Default | Kya karta hai |
|---|---|---|
| `InpEqStop` | 20% | Equity sabse oonche balance se 20% gire to EA ki saari trades band aur EA ruk jaata hai. Deposit/withdrawal ko loss nahi maanta |
| `InpMaxDDMoney` | 0 (off) | Wahi, par $ me. Jaise 300 = equity sabse oonche balance se $300 neeche aaye to sab band. % aur $ dono on hon to jo pehle lage |
| (fix) | 24 ghante | Equity stop ke 24 ghante baad khud dobara shuru, ya pehle RESUME dabao |
| `InpMaxLots` | 0.20 | EA ke is symbol pe kul lot ki seema. Hedge isme nahi rukta |
| zone-loss check (fix) | on | DCA / doosri trade se pehle dekhta hai ki price agle zone tak ulta gaya to equity stop to nahi lagega. Pehli trade ko nahi rokta |

Panel buttons:
- **PAUSE**: nayi trade band / chalu. Khuli trades ko EA sambhalta rehta hai.
- **CLOSE ALL**: EA ki saari trades band aur EA ruk jaata hai.
- **RESUME**: equity stop ke baad dobara chalu.

PAUSE aur STOP restart ke baad bhi yaad rehte hain.

---

## 5b. M15 Trend + M1 Entry setups (v1.08, andar ON)
M15 se trend, M1 pe entry. Sab band (closed) candle pe check hote hain, repaint nahi.

| Tag | M15 trend | M1 entry (BUY; SELL ulta) |
|---|---|---|
| M15-1 | M15 close EMA 50 ke upar | M1 EMA 9 neeche se EMA 21 ko cross kare |
| M15-2 | M15 EMA 20 > EMA 50 | M1 candle EMA 20 ko chhuye aur green close ho, EMA 20 ke upar |
| M15-3 | M15 structure HH/HL (higher high) | M1 close pichhli 5 candles ke high ke upar (LL pe low ke neeche) |
| M15-4 | M15 ADX(14) > 22 aur +DI > −DI | M1 RSI(14) 35 ke neeche se upar nikle (downtrend: 65 ke upar se neeche) |
| M15-5 | M15 Bollinger khul rahe (3 candle se chauda) aur price upper half | M1 middle band (SMA 20) chhu ke green close, band ke upar |

- Ye M15 trend ke hisaab se trade lete hain. 30 setup wala H1 filter inpe nahi lagta.
- Ek setup ek side pe 15 minute me ek hi trade. Ek candle pe ek side se ek hi trade (baaki entry ke saath bhi).
- Learning: 30 trade ke baad jo setup loss de raha ho wo sirf har 10va signal leta hai. Experts tab me `setup M15-3` jaisa naam aata hai.
- Lot wahi trend lot; high probability (input 10) in pe bhi lagta hai. DCA, hedge, trailing, recovery sab pehle jaisa.
- Band karna ho to code me `InpM15 = false`.

## 5c. 20 Next-Level setups (v1.09) – duplicate hata ke 12 jode
**No repaint:** M5 / M15 / H1 ka har signal sirf band candle (shift 1) se. M1 entry bhi band candle pe.

| Tag | HTF trend (band candle) | M1 entry (BUY; SELL ulta) |
|---|---|---|
| N1 | H1 close EMA 50 ke upar | Pichhli 5 candles ka low sweep, candle andar close |
| N2 | M15 structure bullish break | Naye bullish FVG ke 50% se rejection green close |
| N3 | M15 demand order block, pehli dastak | Bullish engulfing |
| N8 | M15 ADX(14) > 22, +DI > −DI | Stoch RSI 20 ke upar cross (sell: 80 ke neeche) |
| N9 | M5 Supertrend (10, 3) green | 2 red ke baad green candle, phir uske high ke upar close |
| N10 | H1 MACD histogram 0 ke upar aur badh raha | VWAP chhu ke upar hold, upar close |
| N11 | Pichhli M15 candle ka low sweep (CRT) | M1 wapas range ke andar close |
| N14 | 3D / W HLOC level, 4 ghante me 1st–2nd touch | Rejection (pin ya engulfing) level se door (counter-scalp) |
| N16 | Pichhli H1 aur M15 dono green | 3 candle ka chhota flag, high ke upar close |
| N17 | M15 toota resistance ab support | Inside bar, mother bar ke high ke upar close |
| N19 | M15 double bottom (W) | Neckline ke upar close |
| N20 | H1 trend up | 10 candle box ka low fakeout, box ke beech ke upar green close |

**Duplicate jo nahi jode (EA me pehle se the):** #4 = I12 (EQH/EQL sweep), #5 = I9 (OTE), #6 = M15-2, #7 = M15-4 (RSI 35/65), #12 = I4 (PDH/PDL sweep), #13 = S7 (D Open role reversal), #15 = I1 (Asian sweep), #18 = S5 (Bollinger squeeze).

Sab setup ka niyam M15 setups jaisa: 15 minute me ek setup ek side pe ek trade, learning (loss wala setup har 10va signal), high probability lot bhi lagta hai. Document ka $ hedge / $ trailing engine abhi nahi joda (pichhla sawal dekho).

## 5d. Trend chalta rahe (v1.10)
- **Basket me DCA lagi ho** tab bhi, agar wo side H1 trend ki side hai, to nayi trend / setup trades lagti rehti hain. Sirf **hedge** laga ho ya side trend ke ulte ho tab rukti hain (`BASKET IN RECOVERY`).
- **Max 3 trend trades** me ab sirf **loss wali** trades gini jaati hain. Profit wali aur lock wali trades trend ko nahi rokti.
- Baaki rok wahi: 1 ATR faasla, ek candle ek trade, Max total lot, agle zone ka loss, Max DD.
- Dhyan: basket me nayi trades judne se us basket ka lot badhta hai. Max total lot isko rokta hai.

## 6. Inputs (12)
| # | Input | Default | Matlab |
|---|---|---|---|
| 1 | InpStartLot | 0.01 | Trend trade ka lot |
| 2 | InpMaxLegs | 10 | Ek side me zyada se zyada DCA legs |
| 3 | InpDcaLot | 0.01 | Pehli DCA leg ka lot (0 = trend lot jitna) |
| 4 | InpDcaAdd | 0.00 | Har agli DCA leg pe itna lot jodo. 0 = martingale ×1.3 (max 10 × DCA lot) |
| 5 | InpEqStop | 20 | Max DD %. Itna girne pe EA ki saari trades band (0 = off) |
| 6 | InpMaxDDMoney | 0 | Max DD $. Equity sabse oonche balance se itne $ neeche aaye to sab band (0 = off) |
| 7 | InpDcaGold | 5 | Gold pe DCA step, price move $ me (0 = auto ATR) |
| 8 | InpDcaBtc | 200 | BTC pe DCA step, price move $ me (0 = auto ATR) |
| 9 | InpMaxLots | 0.20 | EA ke kul khule lot ki seema. Isse upar DCA nahi lagti |
| 10 | InpHpMult | 1 | High probability pe lot × itna. 1 = off. Jaise 5 → 0.01 ki jagah 0.05 |
| 11 | InpHpScore | 90 | High probability ka kam se kam score (0–100) |
| 12 | InpMagic | 721000 | EA ki pehchan (trend +0, DCA +1, hedge +2) |

**High probability (input 10, 11):** trend ya setup trade bada lot tabhi leti hai jab teeno baatein ek saath hon:
1. score input 11 ya usse zyada ho (panel line 3 pe score dikhta hai)
2. H1 aur H4 dono same taraf hon (bias)
3. M1 structure (HH/HL ya LH/LL) bhi usi taraf ho

Tab lot = lot × input 10. Jaise lot 0.01, ×5 → 0.05. Zyada se zyada utna jitna Max total lot me jagah ho. Agle zone tak ka loss check bade lot pe bhi hota hai, pehli trade pe bhi. Bada lot kisi check me fail ho to normal lot lagti hai. DCA lot pe ye nahi lagta. Experts tab me aisi trade ke aage `HIGH PROBABILITY x5.0` likha aata hai. Panel line 9 pe `HP x5.0 at 90+` dikhta hai.

**Dhyan:** bada lot matlab loss bhi utna hi bada. ×5 pe ek galat trade 5 normal trades jitna nuksaan karti hai. Max total lot aur Max DD soch ke rakho.

**DCA lot example:** DCA lot 0.02, increment 0.01 → legs 0.02, 0.03, 0.04, 0.05 ... 10 legs ka kul lot = 0.65 + trend lot. Max total lot isse kam ho to DCA pehle ruk jaati hai. EA chart pe lagte hi Experts tab me poora hisaab likh deta hai: `DCA lots 0.02 0.03 ...` aur `NOTE, max total lot ...`. Panel ki line 4 me DCA lot aur increment dikhta hai.

**Andar fix (ON):** martingale (×1.3, max 10 × lot), smart hedge, 30 scalping setup (sirf H1 trend ki taraf), fast mode. News filter OFF. ATR aur ADX EA khud andar hi calculate karta hai, koi indicator lagana ya input nahi.

Max DD % aur $ dono 0 mat karna, warna loss ki koi seema nahi rahegi.

**Gold aur BTC dono:** same settings se dono chart pe EA laga do. EA khud symbol pehchan ke Gold pe `InpDcaGold` aur BTC pe `InpDcaBtc` lega. Experts tab me likhta hai: `GOLD detected, DCA step $5.00 (input)`. Galat lagta step ho (jaise BTC pe $5) to WARNING bhi likhta hai.

**Baaki sab andar fix hai** (purane default wahi):
- Trend mode 1 (H1 trend + M1 EMA), basket system CUSTOM.
- Saari re-entry on, ek side me 3 trend trades, spacing 1 × ATR.
- Trailing 1.5 / 2.0 / 1.2 / 0.4.
- DCA step 1 × ATR M15, basket target 1 × ATR M5, 5 legs pe thode profit me band.
- Hedge 50%, recovery 50%.
- Equity stop ke baad 24 ghante me khud shuru.
- Zone-loss check on, spread/weekend/score/sideways filter off.
- Alert on.

**Basket systems** (code me `InpSystem`, ab input nahi, default CUSTOM). Neeche sirf jaankari ke liye hai.

| # | Naam | Seedhi baat |
|---|---|---|
| CUSTOM | Zone DCA + smart trailing | Upar likha hua (default) |
| 1 | Fixed-dollar step DCA | Har $3 (BTC $250) pe nayi leg, 4 legs pe hedge |
| 2 | Dual-side straddle | BUY aur SELL ek saath |
| 3 | Zone recovery | Zone ke andar BUY/SELL badal-badal ke bada lot |
| 4 | Expanding gap + partial hedge | Step badhta jaata hai, 3 DCA ke baad 60% hedge |
| 5 | Profit-skim hedge | Ulte spike pe chhota hedge, profit lekar band |
| 6 | Candle-close confirmed DCA | Wick confirm hone pe hi DCA |
| 7 | Breakout lock + pullback adds | Range ulta toote to lock, pullback pe add |
| 8 | Split buy / sell baskets | Dono basket alag, dono ka profit mila ke band |
| 9 | Delta-neutral hedge | 4 lot hone pe poora lock |
| 10 | Micro step + account guard | Chhote step, 8% loss pe poora hedge |
| MASTER | HLOC level DCA + level hedge | Zone pe DCA, level toote to hedge |


---

## 7. Panel ka status (trade kyun nahi ho raha)
Trade nahi ho raha to Experts tab me `M1TS: status ...` line aati hai (zyada se zyada minute me ek baar).

| Status | Matlab / kya karein |
|---|---|
| WAITING: M1 EMA 7/21 AGAINST THE H1 TREND | M1 trend ke ulta hai. Kuch minute me khud lega |
| NO H1 TREND | H1 pe trend nahi (bahut kam hota hai) |
| MAX OPEN TREND TRADES | Ek side me 3 trend trades khuli hain |
| BASKET IN RECOVERY | Us side DCA/hedge chal raha hai |
| LOSS AT NEXT ZONE TOO BIG: NO ORDER | DCA/doosri trade balance ke hisaab se risky hai. Lot chhota karo ya balance badhao |
| MAX TOTAL LOT REACHED | `InpMaxLots` poora ho gaya |
| NOT ENOUGH MARGIN | Margin kam hai |
| ALGO TRADING IS OFF | Algo Trading button on karein |
| PAUSED | PAUSE (START) button dabayein |
| STOPPED BY EQUITY STOP | RESUME dabayein ya 24 ghante rukein |

---

## 8. v1.10 me kya badla
- 30 scalping setup (MASTER, S1–S10, I1–I20) ab trade kholte hain. Learning kharab setup ko kam chalati hai.
- Smart hedge: level toote to 60%, 8% DD pe 100% freeze, hedge ka profit poora recovery me.
- Smart trail: bade level ke paas tight.
- Fast mode.
- Recovery ab sirf asli loss wali leg kaat-ti hai (kam se kam 1 × ATR M1 ulta), naya trade jo sirf spread ka minus hai wo nahi.
- 10 input: lot, legs, DCA lot, DCA increment, max DD %, max DD $, DCA $ Gold, DCA $ BTC, max lot, magic.
- v1.06: DCA lot aur DCA increment input (increment 0 = purana martingale ×1.3).
- v1.07: high probability pe lot × input (input 10, 11). 1 = off.
- v1.08: 5 naye M15 trend + M1 entry setup (M15-1 … M15-5).
- v1.10: DCA wale basket me bhi H1 trend ki taraf nayi trades; max 3 me sirf loss wali trades ginti.
- v1.09: 20 next-level setup me se 12 naye (N1…N20), 8 duplicate apne aap hataye. Learning ke tag ab 57.
- Koi SL/TP nahi, pehle jaisa.

## v1.04 me kya badla tha
- Max DD **$ me** bhi (`InpMaxDDMoney`).
- DCA step **$ me**, Gold aur BTC ke alag input. EA chart dekh ke sahi wala khud leta hai. 0 = auto (ATR).
- Panel pe DCA step, ATR M15, aur DD $ + % dono dikhte hain.

## v1.03 me kya badla tha
- **Trend ki shart aasaan:** pehle H1 + H4 + M1 structure teeno chahiye the. Asli Gold data (23–31 Dec) pe kuch din ye 0–1% samay hi milta tha. Ab H1 trend + M1 EMA lagbhag har din 50% samay milta hai.
- Pehli trade zone-loss check se nahi rukti, isliye chhote account pe bhi trade khulti hai.
- Sideways block default me band hai.
- Equity stop ke 24 ghante baad khud shuru hota hai.
- Trade na hone ki wajah Experts tab me likhta hai.
- Kam inputs: lot, max DD, max lot, max legs, martingale, hedge, news, magic.
- **Bug fix:**
  - Algo Trading band ho to broker ko koi request nahi bhejta.
  - Hedge band na ho paaye to har tick pe log nahi likhta.
  - System 2 me SELL basket ka bina wajah band hona theek kiya.

## 9. Simulator check (bug ke liye, profit ke liye nahi)
- Gold aur BTC, 2–5 din, broker ke stops/freeze level, requote, partial fill, timeout aur restart ke saath chalaya. Saare 11 basket system aur $60–$10000 ke account bhi chalaye.
- EA ki galti se ek bhi broker reject nahi, aur crash ya memory ki koi galti nahi mili.
- Purane niyam (mode 0) pe nateeja v1.02 jaisa hi aaya.
- v1.04: DCA step 0 (auto) pe nateeja bilkul pehle jaisa. Gold $5 / $3, BTC $200 / $50 / auto chalaye. Max DD $150 aur $300 pe equity stop theek $150 pe laga aur sab trades band hui.
- v1.05: Gold aur BTC, $80 se $10000, setups 1 aur 2, fast on/off, restart aur partial fill ke saath chalaya. Setup trade khol rahe hain, smart hedge ke teeno tareeke chale. Ek level-touch setup har minute trade khol raha tha aur 8% freeze hedge baar-baar khul raha tha, dono theek kiye.
- Simulator ka market banawati hai, uska P/L kuch nahi batata.
