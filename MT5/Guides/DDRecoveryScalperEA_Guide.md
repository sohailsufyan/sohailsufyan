# DDRecoveryScalperEA – Guide (Hinglish)

Ye EA **alag chart** pe chalta hai, us symbol ke main EA (SMCTrendHedgeEA) ke saath. Kaam:
trend me scalping karke profit kamana, aur **har profit se sabse purane loss wale trade ko kaatna**.
**No SL, no TP.** Har close sirf profit me hota hai.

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

**Zaroori:** har chart ka magic alag ho (DD hedge `magic+1` use karta hai). Main EA ke magic (770100 / 770200 …) se kabhi same mat rakhna.

## Inputs (sirf 4)
| Input | Default | Matlab |
|---|---|---|
| Lot | 1.00 | Har scalp ka lot |
| High-probability multiplier | 5.0 | Strong trend + bada zone + rejection/sweep pe lot × 5 |
| Max DD % | 0 (OFF) | Account DD itna hua → is EA ke trade band + EA ruk jayega (main EA ke trade nahi chhuta) |
| Magic | 990200 | Har chart pe alag |

Baaki sab andar se ATR ke hisaab se chalta hai – har symbol pe khud adjust.

---

## 1. Trend
- **M5 EMA 9 / 21 / 50** stack: 9 > 21 > 50 = BUY, ulta = SELL.
- **H1 confirm:** H1 close EMA50 ke upar = buy side, neeche = sell side. M5 aur H1 alag → **NO TREND** (koi naya scalp nahi).
- **STRONG:** EMA21–EMA50 ka gap ≥ 1 × ATR(M5) **aur** M15 bhi usi side → 5X ke liye ready.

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
- **5X lot:** STRONG trend + W-ya-bada zone + LVL / SWP / BRT.
- Order comment: `DDR|HP|LVL+SWP+DIV` jaisa – kaun sa setup tha dikh jata hai.

## 4. Exit – sirf profit, koi fixed $ nahi
- Trail **0.6 ATR** profit ke baad shuru.
- **Strong trend:** wide trail = 0.6 ATR **ya peak ka 20%** (jo bada). Trend $50,000 tak chala to trade bhi chalega.
- **Normal trend:** 0.35 ATR ya peak ka 10%.
- **Trend palta / gaya:** **tight 0.15 ATR** – jo profit hai turant book ($500 ho tab bhi).

## 5. Trend against jaye to
1. Profit me hai → tight trail, book.
2. Loss me 2 ATR (M5) ulta → **same lot hedge** (comment `DDRH`). Loss wahin ruk jata hai.
3. Hedge bhi smart trail se **profit me** band → wo profit recovery pool me.
4. Price phir 2 ATR ulta → naya hedge (re-hedge).
5. Scalp + hedge ka net profit me aaya → **dono band** (group exit).
6. Naye scalp sirf naye trend ki direction me.

## 6. Recovery – sabse purane loss ki
- **Pool:** har booked profit ka **100%** pool me. **Usi tick** pool se **sabse purane loss wale trade** (main EA ka bhi)
  ka utna hissa close hota hai jitna pool cover kare (min lot tak). Isliye har cut net zero/plus hai.
- **First-Last:** main EA ka **sabse naya** trade profit me ho aur trend palte (uska trail hit) → wo book → pool →
  sabse purana loss kata.
- **DD hedge (dynamic partial):** account DD ≥ 15% → jis side lot zyada hai uske ulta **60%** ka hedge
  (magic+1), **sirf trend ki direction me**. Pullback pe profit me band → pool. DD phir bhi zyada → phir khulega.
- **Volatility pause:** M1 candle 3 × ATR se badi (BTC ka $1,000–2,000 spike) → 15 min naye scalp / DD hedge band.
  Hedge protection aur recovery chalti rehti hai.

## 7. Din profit me band
- Har close profit me hai (trail, group, pool se cut) → **din ka booked P/L minus nahi hota** (sirf Max DD pe ho sakta hai).
- **23:00 server** ke baad naye scalp band, profit wale scalp book → pool.
- Purane loss wale trade floating reh sakte hain – EA unhe loss me nahi kaatta, sirf profit se.

## 8. Panel (chart pe)
Trend + trail mode, scalps / hedges / net, DD hedge, main EA ke buy-sell lot aur net, pool + aaj ka booked + recovered,
DD %, status (spike pause / no trend / day close), upar-neeche ka nearest zone, last action, lot / 5X / magic.

---

## Risk (zaroor padho)
- **No SL.** Max DD 0 = OFF matlab koi rok nahi. Main EA + ye EA dono ke hedge milke margin kha sakte hain.
- 5X lot BTC / Oil pe bahut bada hota hai – lot soch ke rakho.
- Ye EA main EA ke trade bhi close karta hai (sirf recovery cut aur first-last, hamesha net profit me).
- Commission position profit me nahi dikhta – bahut chhote profit pe band hua trade commission ke baad thoda kam ho sakta hai.
- Compile maine nahi kiya (yahan MetaEditor nahi). F7 pe error aaye to screenshot bhejo. Pehle demo.
