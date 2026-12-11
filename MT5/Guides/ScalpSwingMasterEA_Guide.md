# ScalpSwingMasterEA v1.02 – Guide (Hinglish)

Ye symbol ka **MAIN EA** hai (SMCTrendHedgeEA ki jagah). Har symbol ke **2 chart**:
- **Chart 1:** `ScalpSwingMasterEA` – trade kholta hai (scalp + swing), hedge, smart DCA, trail, booking.
- **Chart 2:** `DDRecoveryScalperEA` **v1.05** – apne scalp + survival shield + har profit se sabse purane loss ko kaatna.

Dono ek doosre ko **heartbeat** se dekhte hain aur aapas me takraate nahi (neeche section 10).
**No SL, no TP, no spread rule, no margin rule, trades ki koi limit nahi.** Har close sirf profit me (ya pool se paid).

> **Shart koi nahi:** koi indicator / pattern trade ko **rokta nahi**. Trend ki direction me koi bhi **ek** setup kaafi hai.
> Indicators sirf (1) setup ke tag, (2) AI ke features aur (3) lot chhota-bada karne ke liye hain – lot kabhi **0.25X se kam nahi**.

---

## Install (har symbol: 2 chart)
1. `ScalpSwingMasterEA.mq5` aur `DDRecoveryScalperEA.mq5` (v1.05) dono `MQL5/Experts` me daalo → MetaEditor me dono pe **F7**.
2. Us symbol se **SMCTrendHedgeEA hatao** (SSM uski jagah hai) – uske **khule trade band mat karo**. v1.01 se SSM unhe
   manual trade ki tarah **khud le leta hai** (hedge, trail, DCA, pool se kaatna) – section 9. DDRecovery bhi unhe pool se kaatta hai.
3. Har symbol ke **do chart** kholo (M1 achha, koi bhi TF chalega):

| Symbol | Chart 1: ScalpSwingMasterEA | Chart 2: DDRecoveryScalperEA v1.05 |
|---|---|---|
| Gold | `Presets/ScalpSwingMaster/SSM_Gold.set` | `Presets/DDRecovery/DDRecovery_Gold.set` (magic 990100) |
| BTC | `Presets/ScalpSwingMaster/SSM_BTC.set` | `Presets/DDRecovery/DDRecovery_BTC.set` (magic 990200) |
| ETH | `Presets/ScalpSwingMaster/SSM_ETH.set` | `Presets/DDRecovery/DDRecovery_ETH.set` (magic 990300) |
| US Oil | `Presets/ScalpSwingMaster/SSM_Oil.set` | `Presets/DDRecovery/DDRecovery_Oil.set` (magic 990400) |

4. Algo Trading ON. **Hedging account** chahiye. VPS best (laptop band = EA band).
5. Tools → Options → Charts → "Max bars in chart" kam se kam **100000** (learning ko ~30 din ka M1 chahiye).
6. Tools → Options → Expert Advisors → **"Allow WebRequest"** me `https://api.telegram.org` (sirf Telegram chahiye to).
7. Phone push: MT5 → Tools → Options → Notifications → MetaQuotes ID (optional).

**Magic number automatic hai** (symbol ke naam se, panel ki aakhri line pe dikhta hai). Input nahi hai – galti ka chance nahi.

| Symbol (naam broker pe) | SSM magic |
|---|---|
| XAUUSD | 73143112 |
| BTCUSD | 73157290 |
| ETHUSD | 73101447 |
| USOUSD | 73194036 |

Naam me suffix ho (`XAUUSDm`, `XAUUSD.`) to number alag hoga – panel pe dekho. DDRecovery ke magic (990100 … +1 shield) se kabhi
same nahi hota. **Ek symbol pe sirf ek SSM chart** – doosra chart khud **STANDBY** ho jata hai (kuch nahi karta, pehla band ho to khud
sambhal leta hai).

## Inputs (sirf 11)
| Input | Default | Matlab |
|---|---|---|
| Scalp lot | 1.00 | Har scalp ka base lot (1X) |
| Swing lot | 1.00 | Har swing ka base lot (1X) |
| High-probability multiplier | 5.0 | 5X setup + learning se proven → 1X se 5X tak (scalp + swing) |
| Strong DCA leg multiplier | 2.0 | Strong DCA leg (2X) – sirf jab sab saath ho (section 7) |
| Max DD % | 0 (OFF) | Account DD itna → **is EA ke** trade band + EA ruk jata hai (manual trade nahi chhuta) |
| Mode | Scalp + Swing | Scalp + Swing / Scalp only / Swing only |
| Day target % | 3.0 | Aaj ka booked net balance ka 3% → **baaki din lot aadha** (trading band nahi). 0 = OFF |
| Compounding | false | ON → lot × (balance / start balance), 0.25× se 100× tak |
| Telegram token / chat ID | blank | Dono bhare → swing / hedge / bade close / alerts Telegram pe (section 15). Blank = OFF |
| SMCTrendHedgeEA magic | 0 | Purane SMC trade lene ke liye (section 9). **0** = uske presets (770100 / 770200 / 770300 / 770400, swing +1), apna magic diya tha to wo likho, **-1** = OFF (SMC trade kabhi nahi chhuta) |

Baaki sab andar se ATR ke hisaab se – har symbol pe khud adjust.

---

## 1. Trend
| | Scalp trend | Swing trend |
|---|---|---|
| Direction | M5 EMA 9 / 21 / 50 stack + H1 close EMA50 ki usi side | **H4 EMA21 vs EMA50 + D1 close vs EMA50** dono same side |
| Strong | EMA21–50 gap ≥ 1 ATR(M5) + M15 saath | H4 EMA21–50 gap ≥ 0.8 ATR(H4) + H1 EMA21/50 bhi saath |
| Alag ho to | NO TREND → naya scalp nahi | NO SWING TREND → naya swing nahi |

Naya trade **sirf trend ki direction** me. Trend palta → us side ka DCA turant band.
**v1.02:** scalp trend thodi der ke liye palta / mixed ho par **H1 + H4 trend wahi** ho, aur fakeout (sweep + level wapas + CISD)
dikhe → **fakeout re-entry** (section 2).

## 2. Scalp entries (har naya M1 candle, koi ek setup kaafi)
- **DDRecovery ka poora setup engine** (wahi zones + ~36 setups): `PB BO LVL SWP BRT VWAP FVG OB FIB BOS QM TL VP IFVG BRK
  CDL CISD TRI CRT TBS RSITL MAX PAT FO WK CP 3D SD STR ABS HTF SRSI SQZ` + confirmations `DIV VOL MACD`.
- **`E921` (naya):** M5 EMA 9/21 system – M5 candle close pe EMA 9–21 band me pullback aur EMA9 ke paar close, ya EMA9 ka
  EMA21 ko trend ki taraf dobara cross. Strong trend me E921 ka lot × 1.25.
- E921 scalp ka exit alag bhi: entry ke baad wala M5 candle EMA21 (strong trend) / EMA9 (normal) ke against close → profit book.
- Comment: `SSM|S|HP|p81|LVL+SWP…` (`HP` = 1X se bada, `LO` = chhota, `p81` = probability 81%).

### Fakeout re-entry – FR (v1.02)
Trend me price ek level tod ke (stop hunt) wapas aa jaye aur M5 EMA thodi der palat jaye – tab bhi trend ki taraf scalp:
- **H1 + H4 trend ek side:** dono pe EMA21 vs EMA50 same side. Scalp trend (M5 EMA + H1 close) abhi saath **nahi** (palta ya
  mixed; M5 ka **strong** ulta trend ho to nahi).
- **Sweep + level wapas:** pichhle **30 M1 candle** me price kisi level ke paar gaya aur ab **wapas level ke andar close**. Level:
  M5 / M15 swing low / high, din / 3 din / hafta / mahina / session ka high-low-open-close, equal highs / lows, candle range (CRT),
  QM, support / resistance. Sweep max **3 ATR(M5)** gehra, aur sweep se pehle price level ki trend wali side pe tha.
- **CISD:** abhi band hui M1 candle trend ki taraf + **M1 ya M5 CISD** (ulti candles ki series ke open ke paar close).
- Tab **FR shuru** (max **1 ghanta**): scalp **H1 / H4 trend ki taraf** – sirf **CISD wali candle** pe, ek **M5 candle me max ek**,
  lot normal (**5X kabhi nahi**; Kalman ulta ho to ×0.5, min 0.25X). Comment `SSM|S|FR|…`, log / panel me `FAKEOUT RE-ENTRY`.
- **FR ke dauraan:** us side ke scalp ka trail **normal** (tight nahi, T ≥ 0.35) aur **DCA chalu**; ulti side (fakeout wali) ke
  naye scalp **band**, uske scalp / hedge ka trail **tight** aur DCA band.
- **Khatam:** scalp trend wapas aa gaya (phir normal mode), 1 ghanta pura, ya H1 / H4 alag ho gaye.
  **Fail:** M1 close sweep ke extreme ke paar / M5 close level se 0.25 ATR(M5) paar / M5 ka strong ulta trend → **30 min** us side
  FR nahi.
- Dip ke **dauraan** (level wapas lene se pehle) jeet-ta scalp tight trail se profit lock kar leta hai – EA pehle se nahi jaan sakta
  ki ye fakeout hai. Level wapas + CISD ke baad FR dobara entry deta hai.

## 3. Swing entries (har naya H1 candle, sirf swing trend ki direction)
| Tag | Setup |
|---|---|
| `HTFC` | **Strong H1 / H4 close**: body ≥ 60% range, close top / bottom 25% me, pichhle high / low ke paar |
| `RV` | Upar wala + **relative volume** ≥ 1.5 (same ghante ka 20 din ka average) |
| `WICK` / `WSWP` | H1 / H4 **wick setup** (wick ≥ 40%, close trend side 30% me); `WSWP` = pichhli candle ka high / low sweep karke |
| `WKL` | **Live wick** – H1 candle ke andar hi (har M5 close pe): pichhla H1 low / high sweep, 40% wick, M5 BOS |
| `EPB` | H1 **EMA21 / EMA50 pullback**, close EMA21 ke paar |
| `FIBZ` / `FIBC` | Fibonacci 50 / 61.8 / 70.5 / 78.6 (H4 / D1 / 3M legs) pe rejection; `FIBC` = 2+ level ka **cluster** |
| `BOSH` | H1 break of structure |
| `VPZ` | Kal ka **POC / VAH / VAL** pe rejection |
| `OBZ` | H1 / H4 **order block / supply-demand** pe rejection |

- **Swing 5X:** (sweep wick + volume ≥ 1.5 + H4 saath) **ya** (strong close + volume ≥ 1.5 + strong swing trend + `FIBC` / `OBZ`).
- Ek H1 candle me max ek swing. News me naya swing nahi. Comment `SSM|W|…`.

## 4. Lot ka faisla (trade kabhi block nahi – sirf lot)
1. **5X** sirf 5X setup **aur** learning se proven (Kelly) → 1X se 5X tak. Learning nahi hui → 1X. Kelly f ≤ 0 → 0.5X.
   **FR scalp kabhi 5X nahi.**
2. × Kalman against 0.5, × Hurst ≤ 0.45 → 0.5, × **volatility targeting** (0.5–1).
3. × **context:** strong H1 / H4 close + volume saath ×1.25, quiet market (RVOL < 0.7) ×0.75, buy / sell imbalance ±10%.
4. × **scale:** compounding × day target (hit → ×0.5) × **DD scale** (5% DD tak 1, 25% DD pe 0.5).
5. **Kabhi 0.25X se kam nahi.** Trades ki koi limit nahi.

## 5. Exit – sirf profit
- **Scalp:** DDRecovery jaisa **trend-score trail** (T 0–1: EMA gap + Kalman + Hurst + efficiency + H4; jitna achha trend, utna
  chauda trail; kuch against → TIGHT). E921 scalp ka EMA exit bhi (section 2). FR chal raha ho to us side ka trail normal,
  ulti side TIGHT (section 2).
- **Swing:** ATR(H4) trend-score trail **+ H1 structure trail** (strong trend me door, weak me paas).
- **Swing partials:** **1/3** pehle zone / liquidity / **1.272** extension pe, **1/3** **1.618** pe, baaki chalta hai.
- **Pullback harvest:** jeet-ta swing apne impulse (≥ 1.5 ATR H1) ka **50–78.6%** wapas aaye + M5 rejection → ek leg, jo impulse
  ke high / low pe book hota hai (comment `SSMP…`). Har impulse pe ek.
- **Group profit (sirf scalp family):** scalps + unke hedge (3+, ek loss me) net profit me → peak track; **30% wapas** → sab ek saath
  band. Swing kabhi isme nahi.
- Profit **commission ke baad** gina jata hai.

## 6. Maths hedge (no SL)
- **Scalp:** GARCH(1,1) se agle **30 min** ka sigma × **Cornish-Fisher** 95% tail (skew + fat tail), **1.5–4 ATR(M5)**, paas ke strong
  zone ke just paar (max 4.5).
- **Swing:** wahi maths **1 din** ke liye, **1.5–4 ATR(H4)**, H4 / D1 zones.
- Distance pahuncha → **same lot ka ek hedge** (`SSMH<ticket>`). Manual trade ka hedge uske apne lot ka.
- DCA basket ek price pe poora hedge hota hai (pehle trade ke distance se).
- DDRecovery ka **shield khula ho** to hedge tab tak rukta hai jab tak wo symbol ka net zero ke paar na palte (**over-hedge nahi**).
- Hedge pe koi rate limit nahi. Hedge trail karke profit me book hota hai:
  - strong zone pe book + trend abhi bhi trade ke saath → uska profit **ek DCA leg** fund karta hai (lock DCA);
  - trend palat gaya → trade pool ke pay-down me **pehle** aata hai.

## 7. Smart DCA (scalp + swing)
- **Levels:** hedge distance ke **0.40–0.85** ke beech 3 sabse strong zone / Fibonacci cluster (aapas me ≥ 0.15 door), warna
  0.5 / 0.618 / 0.786; low-volume node se bahar shift.
- **Leg tabhi:** M1 rejection ya micro BOS **aur** trend abhi bhi saath (trend palta = us side DCA OFF; **FR** chal raha ho to FR
  wali side ON, ulti side OFF). Ek M1 candle me symbol pe
  max **ek** leg (DDRecovery ke saath shared).
- **Lot:** jitna pool + basket profit hedge level tak **pay down** kar sake (min 0.25X), DD ke saath chhota. **Martingale nahi.**
- **2X leg** sirf: trend + Kalman + strong zone + rejection + calm volatility (≤ 1.5×) + learning positive + pool. Kitne – trend
  score T se: T < 0.4 → 0, < 0.7 → 1, < 0.85 → 2, warna 3.
- **LIFO:** sabse naya leg profit me ho aur price pichhle leg tak wapas aaye → wo leg book (level dobara use ho sakta hai).
- Basket (trade + legs) **average price** pe ek trade ki tarah trail. Leg comment `SSMD<ticket>`. Live max 3 legs, kul 9.

## 8. Recovery
- **Pool:** har booked result (profit +, loss −) pool me; pool **roz ka** (00:00 server pe 0), kabhi minus nahi.
- **Pay-down:** pool se **sabse purana anchored loser** (ya trend-palta hedge wala trade) ka utna hissa close (2% slippage bacha ke).
- **Group exit:** trade + hedge net profit me → dono band. Loss me lock → bacha pool dono legs se same lot kaatta hai (profit leg pehle).
- **Lock even:** trade aur hedge ke lot alag ho gaye (DDRecovery ne ek side kaata, manual part close, volume limit) aur bada leg
  profit me → extra lot book → lock phir barabar.

## 9. Manual trades (phone se bhi)
- **Magic 0** wale trade (aapke haath ke) EA **apna** maanta hai: family H4 trend se, hedge distance unke open se, DCA / trail / hedge
  sab. Pehle se hedge distance ke paar ho → abhi ki price pe anchor (hedge ko naya move chahiye).
- **Max DD manual trade band nahi karta.** CLOSE PROFIT / CLOSE ALL button manual trade bhi band karte hain.
- Doosre EA ke trade (koi aur magic) → **kabhi nahi chhuta** (panel pe gine jaate hain). Sirf SMCTrendHedgeEA ke trade alag (neeche).

### SMCTrendHedgeEA ke purane trade (v1.01)
- SSM unhe **manual trade ki tarah** sambhalta hai: hedge, trail, DCA, pool se kaatna. Swing magic (770101, 770201 …) → **swing**,
  baaki → H4 trend se scalp / swing. **Max DD unhe band nahi karta.** CLOSE PROFIT / CLOSE ALL button unhe bhi band karte hain.
- SMC ne jo **hedge** lagaya tha (comment `H<ticket>`) wo apne trade se **juda rehta hai** – SSM doosra hedge nahi lagata.
  Hedge pehle se hai → trade "keeps its hedge"; trade pehle se hedge distance ke paar → abhi ki price pe anchor.
- SSM unhe **tab tak nahi chhuta** jab tak:
  1. is terminal ke kisi chart pe us symbol pe SMCTrendHedgeEA **chal raha ho** (panel: "remove it");
  2. SMC ne **30 min** ke andar apna koi trade khola / band kiya ho (VPS / doosra terminal) – 30 min shaant ke baad hi;
  3. EA start hone ke baad **pehla 1 min** (check).
  Is beech SSM ke apne hedge / DCA leg (un SMC trade ke) bhi **ruke** rehte hain – link nahi tootta.
- **Do EA ek trade pe kabhi nahi:** SMC kisi VPS / doosre terminal pe bhi chal raha ho to wahan bhi band karo.
- Status ek baar log + Telegram pe aata hai (restart pe dobara nahi). Panel ki `Manual` line pe `SMC wait: N (lots) – wajah`
  ya `(SMC N)` dikhta hai.
- **Dhyan do:** in trades ka loss bada ho sakta hai. Aage aur bigde to SSM **same lot ka hedge** lagata hai – uske liye
  **margin** chahiye. Pool unka loss dheere-dheere kaatta hai (DDR bhi) – isse aaj ka booked net minus dikh sakta hai.

## 10. DDRecoveryScalperEA v1.05 ke saath (same terminal, chart 2)
- **Heartbeat** dono taraf (har 5 s, GMT time – DST se galat alarm nahi). 30 s heartbeat nahi → **DDR OFF**: panel lal + phone push +
  Telegram. Wajah: DDR load nahi, Max DD stop, ya uska Algo Trading off → shield + pay-down **nahi chal rahe**.
- **Ek trade ka ek malik** – SSM `DDR…` trade nahi chhuta, DDR `SSM…` trade ko sirf pool se kaatta hai.
- **Ek M1 candle me ek direction me ek hi nayi entry** dono EAs milake; ek M1 candle me symbol pe **ek DCA leg**.
- **Busy lock:** ek EA group / basket band kar raha ho to doosra naya trade / DCA / pay-down nahi karta (10–120 s, apne aap khatam).
- SSM chal raha ho to DDR ka **First-Last OFF** (pool phir bhi sabse purana loser kaatta hai, SSM ke trade bhi).
- DDR ke shield ke time SSM ka hedge over-hedge nahi karta (section 6).

## 11. News, spike, Friday
- **News** (MT5 calendar, high-impact USD + symbol currencies): 15 min pehle → 30 min baad **naya trade / DCA band**;
  pehle jeet-te scalp book. Swing news me chalta rehta hai. Tester me calendar nahi → OFF.
- **Spike pause:** M1 candle > 3 ATR → naya trade / DCA band, calm hote hi khatam (5–15 min). Hedge chalte rehte hain.
- **Friday 20:00 server** (sirf weekend-band symbol: Gold, Oil; BTC / ETH 24/7 pe OFF): naya trade nahi, jeet-te scalp book,
  jeet-te swing pe **locked trail** (best profit ka aadha), haarte swing ka **poora hedge**.

## 12. Broker safety (reject se bachav)
- Volume step / min / max / **limit**, filling mode fallback (FOK → IOC → RETURN), trade mode (close-only, long-only …),
  terminal / account / EA permission, market session check.
- Retcode ke hisaab se cooldown (market closed, too many requests, no money …) – tight retry loop nahi.
- Partial close kabhi minimum lot se neeche nahi; partial fill ka bacha hissa link ke saath khula rehta hai.
- Comment ≤ 31 character; naye trade pe margin pre-check (kam margin → wajah panel + log me, trade skip).
- Broker ka message panel ki `Broker` line pe (orange).

## 13. Panel (24 line) + buttons
| Line | Kya |
|---|---|
| Scalp / Swing | trend, strong / normal, `FAKEOUT RE-ENTRY` (level, M5 EMA, minute bache), trail naam, swing score, strong H1 / H4 close + RVOL, value area, dPOC |
| Maths / Risk | Kalman, Hurst, efficiency M5 / H1, H4 side, RVOL; GARCH, sigma 30 min / 1 din, hedge distance buy / sell |
| Scalps / Swings / Manual | open, lots, DCA baskets (legs), pullback legs, hedges, net; Manual line pe `(SMC N)` ya `SMC wait: N – wajah` |
| **DDR** | ON (uske trade, shield lots) / checking / **OFF (lal)**; doosre EA ke trade; hedge wait |
| Pool / DD / Status | pool, aaj booked / recovered / net, day target; DD, Max DD, lot scale; status |
| AI / Kelly / Live / Signal | learning, W / L, live results, best setup, aakhri scalp / swing signal + lot ki wajah |
| News / Above / Below / Last / Broker / Lots | agli news, nearest zones, aakhri action, broker, inputs + **magic** |

**Buttons:** `PAUSE new trades` (hedge + exit chalte rehte hain) · `CLOSE PROFIT` · `CLOSE ALL` – Close wale button **5 s ke andar
do baar** click (galti se na dabe). Ye is EA + manual trade band karte hain (DDR ke nahi), max 2 min tak. SSM ne jo
SMCTrendHedgeEA ke trade le liye hain wo bhi (manual jaise); jo SMC trade abhi ruke hain (`SMC wait`) unhe nahi chhute.

## 14. Learning + AI
- Load ke ~1 min baad background me, phir **roz ek baar**: ~30 din ka M1 replay, wahi rules → har setup ka win rate, 5X rule, Kelly W / L.
- **AI:** logistic regression **72 features** (DDR ke 71 + E921). Naye 20% pe test – plain win rate se behtar tabhi ON. Live trades se bhi seekhta.
- **ONNX (optional):** `python MT5\Python\DDR_TrainONNX.py` – ab **DDR aur SSM dono folder** ek saath train karta hai
  (`Common\Files\SSM\<symbol>_v100_samples.csv` → `<symbol>_v100_model.onnx`). pip: `numpy pandas scikit-learn skl2onnx onnx`.

## 15. Alerts
- **Telegram** (token + chat ID): EA start, har swing entry / partial / trail close, har hedge, group profit close, DCA basket close,
  day target, din ka summary, Max DD, DDR OFF / wapas ON, SMCTrendHedgeEA trade lene ka status (sirf badlne pe). Scalp entries Telegram pe nahi (bahut zyada hote hain) – wo log + panel me.
- **Phone push** (MetaQuotes ID): day target, Max DD, **DDR OFF**. Har 7 s me max ek (MT5 ki limit se bachav).
- Fakeout re-entry ka start / end sirf log + panel (`Last` line) me – Telegram nahi.
- Har action ka CSV log: `MQL5\Files\SSM_logs` (symbol + din wise).

---

## Risk (zaroor padho)
- **No SL.** Max DD 0 = OFF matlab koi rok nahi. Floating loss sirf Max DD se capped hai.
- **DCA + 5X + 2X legs** lot bahut bada kar sakte hain. Hedge protection deta hai par **margin** leta hai. Dono EA (SSM + DDR) ke
  hedge / shield milke margin kha sakte hain – DD aur margin level dekhte raho.
- **Oil:** aksar 1 lot = 1000 barrel → $1 move = $1000 per lot. BTC 5X = 5 BTC. Lot soch ke rakho.
- GARCH / Cornish-Fisher / Kelly / AI **pichhle data** pe hain – future ke jhatke (news gap, flash crash) bade ho sakte hain.
- Chart patterns, QM, three drives jaise setup code me **approximation** hain.
- **Fakeout re-entry** M5 trend ke ulta entry hai (H1 / H4 ke saath) – fakeout asli reversal nikla to wo scalp loss / hedge me ja
  sakta hai. Fail rule (sweep extreme / level ke paar close) FR band karta hai + 30 min rok; trade pe hedge hamesha.
- Trade khule hon tab symbol ka naam (magic) ya DDR ka magic **mat badlo**.
- SMCTrendHedgeEA ke purane trade SSM leta hai (v1.01): unka hedge bhi **margin** leta hai, aur SMC kahin aur (VPS) chal raha ho to
  dono EA ek trade pe ladenge – SMC ko **har jagah se hatao** (trade khule rehne do).
- Compile maine MetaEditor me nahi kiya (yahan MetaEditor nahi) – C++ checker se **0 error / 0 warning** check kiya.
  F7 pe error aaye to screenshot bhejo. **Pehle demo** – koi profit ki guarantee nahi.
