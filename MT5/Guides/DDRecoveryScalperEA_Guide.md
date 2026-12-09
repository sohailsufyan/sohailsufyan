# DDRecoveryScalperEA v1.02 – Guide (Hinglish)

Ye EA **alag chart** pe chalta hai, us symbol ke main EA (SMCTrendHedgeEA) ke saath. Kaam:
trend me scalping karke profit kamana, aur **har profit se sabse purane loss wale trade ko kaatna**.
**No SL, no TP.** Har close sirf profit me hota hai.

**v1.02 me naya:** news filter (MT5 economic calendar), purane data se seekhna (replay), har setup ka score,
AI model (logistic regression) aur optional ONNX AI model (Python se). Inputs abhi bhi sirf 4.

---

## Install (4 symbol, 4 chart)
1. `DDRecoveryScalperEA.mq5` ko `MQL5/Experts` me daalo → MetaEditor me **F7**.
2. Har symbol ka **ek naya chart** kholo (koi bhi timeframe, M1 achha) – XAUUSD, BTCUSD, ETHUSD, USOUSD.
3. EA lagao → Inputs → **Load** → us symbol ki file:

| Symbol | Load file | Magic |
|---|---|---|
| Gold | `Presets/DDRecovery/DDRecovery_Gold.set` | 990100 |
| BTC | `Presets/DDRecovery/DDRecovery_BTC.set` | 990200 |
| ETH | `Presets/DDRecovery/DDRecovery_ETH.set` | 990300 |
| US Oil | `Presets/DDRecovery/DDRecovery_Oil.set` | 990400 |

4. Algo Trading ON. Hedging account chahiye. VPS best (laptop band = EA band).
5. **History:** Tools → Options → Charts → "Max bars in chart" kam se kam **100000** rakho (learning ko M1 ka
   ~30 din ka data chahiye). Load files v1.01 wali hi hain – values same.

**Zaroori:** har chart ka magic alag ho (DD hedge `magic+1` use karta hai). Main EA ke magic (770100 / 770200 …) se kabhi same mat rakhna.

## Inputs (sirf 4)
| Input | Default | Matlab |
|---|---|---|
| Lot | 1.00 | Har scalp ka lot |
| High-probability multiplier | 5.0 | 5X rule poora **aur** learning se setup proven → lot × 5 |
| Max DD % | 0 (OFF) | Account DD itna hua → is EA ke trade band + EA ruk jayega (main EA ke trade nahi chhuta) |
| Magic | 990200 | Har chart pe alag |

Baaki sab andar se ATR ke hisaab se chalta hai – har symbol pe khud adjust.

---

## 1. Trend
- **M5 EMA 9 / 21 / 50** stack: 9 > 21 > 50 = BUY, ulta = SELL.
- **H1 confirm:** H1 close EMA50 ke upar = buy side, neeche = sell side. M5 aur H1 alag → **NO TREND** (koi naya scalp nahi).
- **STRONG:** EMA21–EMA50 ka gap ≥ 1 × ATR(M5) **aur** M15 bhi usi side → 5X rule ke liye ready.

## 2. Reaction zones (har H1 bar pe naye banate hain)
- **H4 pichhli 5 candles** ka High / Low / Open / Close.
- **D, 3D, W, 1M, 3M, 6M, Y** ka High / Low / Open / Close (jitna bada, utna zyada weight).
- **Support / Resistance:** M15 ke swing jahan price 2+ baar ruka.
- **Session high / low:** Asia (1–9), London (9–15), NY (15–23) server time – aaj + kal.
- **Daily VWAP.**
- **Round numbers:** Gold 10 ($50 wale bade), BTC 1,000, ETH 50, Oil 1.

## 3. Entry (har closed M1 candle pe, sirf trend ki direction me, trades unlimited, spread shart nahi)
| Tag | Setup |
|---|---|
| `PB` | M1 EMA9 tak pullback, phir trend ki taraf close |
| `BO` | Pichhli 5 candles ke High (buy) / Low (sell) ke paar strong close |
| `LVL` | Zone pe rejection wick ya engulfing |
| `SWP` | Liquidity sweep: zone ke paar wick, wapas andar close |
| `BRT` | Zone ka break, phir retest aur paar close |
| `VWAP` | VWAP pe rejection |
| `FVG` | M5 fair value gap me reaction |
| `OB` | M15 order block me reaction |
| `+DIV` / `+VOL` | RSI divergence / volume spike (extra confirmation) |

- Saamne bilkul paas W ya bada zone ho to entry skip (BO / BRT breakout ho to nahi).
- **Lot kitna:** neeche section 4 (learning) dekho – 5X, 1X ya half.
- Order comment: `DDR|HP|p81|LVL+SWP+DIV` jaisa – `HP` = 5X, `LO` = half lot, `p81` = jeetne ki probability 81%.

## 4. Learning + AI – lot ka faisla (naya)
EA load hone ke ~1 minute baad **background me** seekhna shuru karta hai, aur phir **roz ek baar** (naya din aate hi)
dobara – taaki naye market ke hisaab se update rahe. Trading is dauran normal chalti rehti hai.

**a) Replay (backtest se seekhna)**
- Pichhle **~30 din ka M1 data** (Gold ~6 hafte) candle-by-candle dobara chalaya jata hai – **wahi rules, wahi zones**
  jo us waqt EA ke paas hote.
- Har signal ka result EA ke tareeke se dekha jata hai (spread ke saath):
  **WIN** = 0.6 ATR profit (trail shuru) **pehle** aaya, 2 ATR against (hedge) baad me / nahi aaya – 4 ghante ke andar.
  **LOSS** = pehle hedge wali halat aayi, ya 4 ghante me kuch nahi hua.

**b) Setup score**
- Har tag (PB, BO, LVL, SWP, …) ka apna win rate, aur **5X rule** ka win rate (kam se kam 30 signal hon tab).

**c) AI model (built-in, Python ki zarurat nahi)**
- Logistic regression – 25 cheezein dekhta hai: trend gap, H1 doori, candle body / wick / range, volatility,
  RSI, VWAP doori, zone ka weight, aage kitni jagah (room), volume, ghanta (session), aur saare tags.
- **Imaandaar test:** pehle purane 80% data pe seekhta hai, phir **naye 20%** (jo usne dekha hi nahi) pe test.
  Wahan plain win rate se behtar nikla tabhi **AI ON**, warna "AI no edge" → setup score use hota hai.
- **Live trade se bhi seekhta hai:** scalp bina hedge ke profit me book = win, hedge lagana pada = loss
  (model thoda sa us taraf adjust hota hai).

**d) Lot ka faisla (trade kabhi block nahi hota – sirf lot badalta hai)**
| Halat | Lot |
|---|---|
| 5X rule (strong trend + W-ya-bada zone + LVL/SWP/BRT) **+** 5X rule ka win rate ≥ normal **+** probability ≥ normal win rate + 8% (min 60%) | **5X** |
| Probability ≤ normal win rate − 15% (kamzor setup) | **Half lot** |
| Baaki sab | **1X** |
| Learning abhi poori nahi hui | 1X (5X proof ka intezaar karta hai) |

**e) ONNX AI model (optional, zyada powerful – Python se)**
1. PC / VPS pe Python 3.10+ install karo (python.org, "Add python.exe to PATH" tick).
2. Command Prompt: `pip install numpy pandas scikit-learn skl2onnx onnx`
3. EA har learning ke baad data save karta hai: `%APPDATA%\MetaQuotes\Terminal\Common\Files\DDR\<symbol>_samples.csv`
4. Chalao: `python MT5\Python\DDR_TrainONNX.py` (hafte me ek baar kaafi hai).
5. Script gradient-boosting model banata hai, naye 20% data pe test karta hai – **edge mila tabhi**
   `DDR\<symbol>_model.onnx` save karta hai (warna purana model hata deta hai).
6. EA agli daily learning ke baad (ya EA dobara lagane pe) model load karta hai → panel pe **ONNX ON**.
   Probability = built-in AI + ONNX ka average.

## 5. News filter (naya – MT5 economic calendar)
- **USD** (aur symbol ki currencies) ki **high-impact** news: NFP, CPI, FOMC, rate decision, …
- News se **15 min pehle → 30 min baad** tak naye scalp aur DD hedge band.
- News se pehle **profit wale scalp book** ho jate hain (news ka jhatka profit na kha jaye).
- Hedge (protection) aur recovery chalti rehti hai.
- Panel pe agli news aur kitni der me hai dikhta hai. Strategy Tester me calendar nahi milta → wahan filter OFF.

## 6. Exit – sirf profit, koi fixed $ nahi
- Trail **0.6 ATR** profit ke baad shuru. Trend trade ke **ulta palat gaya** to **0.25 ATR** pe hi shuru (chhota profit bhi bachta hai).
- **Strong trend:** wide trail = 0.6 ATR **ya peak ka 20%** (jo bada). Trend $50,000 tak chala to trade bhi chalega.
- **Normal trend:** 0.35 ATR ya peak ka 10%.
- **Trend palta / gaya:** **tight 0.15 ATR** – jo profit hai turant book ($500 ho tab bhi).
- Trail chalu hone ke baad kam se kam **0.15 ATR** (peak ka max aadha) profit bachta hai – trade 0 tak wapas nahi aata.
- Profit **commission ke baad** gina jata hai.

## 7. Trend against jaye to
1. Profit me hai → tight trail, book.
2. Loss me 2 ATR (M5) ulta → **same lot hedge** (comment `DDRH<scalp ticket>`). Loss wahin ruk jata hai.
3. Hedge bhi smart trail se **profit me** band → wo profit recovery pool me.
4. Price phir 2 ATR ulta → naya hedge (re-hedge).
5. Scalp + hedge ka net profit me aaya → **dono band** (group exit).
6. Pair loss me lock hai aur koi purana loser bacha nahi → pool se **dono taraf barabar lot** thoda-thoda band.
7. Naye scalp sirf naye trend ki direction me.

## 8. Recovery – sabse purane loss ki
- **Pool:** har booked profit ka **100%** pool me (asli deal ka result, commission ke baad). **Usi tick** pool se
  **sabse purane loss wale trade** ka utna hissa close hota hai jitna pool cover kare (min lot tak, 2% slippage ke liye bacha ke).
  Isliye har cut net zero/plus hai.
- **Kaun kata jata hai:** main EA / manual trade, DD hedge, ya wo scalp jiska hedge book ho chuka. **Naya scalp kabhi nahi** –
  use apna trail / hedge milta hai.
- **Pool roz ka hai:** raat 00:00 server pe 0. Kal ka bacha profit aaj ke loss me nahi lagta, isliye har din ka booked P/L ≥ 0.
- **Recovery ki speed lot pe hai:** jitna bada scalp profit, utna bada cut. Purane trade ka loss per lot bada ho
  (BTC) to ek cut me 0.01–0.1 lot hi katega – roz thoda-thoda.
- **First-Last:** main EA ka **sabse naya** trade profit me ho aur trend palte (uska trail hit) → wo book → pool →
  sabse purana loss kata.
- **DD hedge (dynamic partial):** account DD ≥ 15% **aur is symbol pe floating loss** → jis side lot zyada hai uske ulta
  **60%** ka hedge (magic+1), **sirf trend ki direction me**. Pullback pe profit me band → pool. DD phir bhi zyada → phir khulega.
- **Volatility pause:** M1 candle 3 × ATR se badi (BTC ka $1,000–2,000 spike) → 15 min naye scalp / DD hedge band.
  Hedge protection aur recovery chalti rehti hai.

## 9. Din profit me band
- Har close profit me hai (trail, group, pool se cut) aur pool roz ka hai → **din ka booked P/L minus nahi hota**
  (sirf Max DD pe, ya bahut badi slippage pe thoda ho sakta hai).
- **23:00 server** ke baad naye scalp band, profit wale scalp book → pool.
- Purane loss wale trade floating reh sakte hain – EA unhe loss me nahi kaatta, sirf profit se.

## 10. Panel (chart pe)
| Line | Kya dikhata hai |
|---|---|
| Trend | BUY / SELL / NO TREND, strong, trail mode |
| Scalps / DD hedge / Main | open lot, hedges, net |
| Pool | pool, aaj ka booked, recovered |
| DD / Status | DD %, Max DD, status (news pause / spike pause / no trend / day close / Algo Trading OFF) |
| **AI** | learning % ya: kitne signal, normal win rate, AI ON (test me kitna behtar, top picks ka win rate) / no edge, ONNX ON |
| **Signal** | aakhri signal: tags, probability (AI / ONNX / setup stats), faisla (5X proven / 1X / half) |
| **Live** | asli scalps: kitne clean booked / kitne hedge hue, best setup ka win rate, 5X rule ka win rate |
| **News** | agli high-impact news + kitni der me, ya PAUSE |
| Above / Below / Last | nearest zone, aakhri action |

## 11. Safety (andar se)
- Order ya close reject hua → 10 second ruk ke dobara (log spam nahi).
- Hedge ke liye margin pre-check nahi (hedge me margin kam lagta hai, broker khud decide karta hai). Naye scalp pe check hai.
- Hedge ka link chart variable ke saath order comment (`DDRH<ticket>`) me bhi hai – terminal crash ke baad bhi hedge pehchana jata hai.
- Learning chhote-chhote hisson me chalti hai (har 0.2 sec me 40 ms) – EA ticks miss nahi karta.

---

## Risk (zaroor padho)
- **No SL.** Max DD 0 = OFF matlab koi rok nahi. Main EA + ye EA dono ke hedge milke margin kha sakte hain.
- 5X lot BTC / Oil pe bahut bada hota hai – lot soch ke rakho.
- **Learning / AI future ki guarantee nahi.** Ye sirf pichhle ~30 din ke hisaab se achhe setup pe bada aur kamzor pe
  chhota lot lagata hai. Market badla to score bhi galat ho sakta hai (isliye roz dobara seekhta hai).
- News filter MT5 calendar pe chalta hai – broker / internet se calendar na mile to panel pe dikhega aur filter nahi lagega.
- Ye EA main EA ke trade bhi close karta hai (sirf recovery cut aur first-last, hamesha net profit me).
- Ek symbol pe sirf **ek** DDRecovery chart. Doosre DDRecovery chart ke trade ye EA nahi chhedta, panel pe WARNING aata hai.
- Trade khule hon tab **Magic mat badlo** – purane trade "doosre chart ke" maane jayenge aur manage nahi honge.
- Compile maine nahi kiya (yahan MetaEditor nahi). F7 pe error aaye to screenshot bhejo. Pehle demo.
