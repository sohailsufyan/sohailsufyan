# 4 Naye Strategy EA – Guide (Hinglish)

Ye 4 EA aapke bheje prompts (Setups_Reference section 18a–18d) se bane hain. Har EA **alag** hai,
apna magic number, apna comment. SMCTrendHedgeEA me abhi mix **nahi** kiye (Rule 2: pehle Strategy
Tester me alag test, achhe nikle tabhi jodenge).

**Sab EA me common:**
- SL + TP har trade pe (ye SMCTrendHedgeEA jaise bina SL wale nahi hain).
- Lot: Risk % (default 1% balance) ya Fixed lot.
- 1R profit pe SL break-even + commission buffer, phir trailing.
- Protection: max positions (1), max spread, daily loss 3%, equity stop 10%, close-all switch, margin check.
- Martingale / grid / hedge nahi.
- Compile: `MQL5/Experts` me daalo → MetaEditor me F7. Load file: Inputs tab → Load.
- Test: Strategy Tester, XAUUSD, "Every tick based on real ticks", kuch mahine ka data. Phir demo.

| EA | File | Chart | Magic | Comment | Load file |
|---|---|---|---|---|---|
| 1-Candle | `Mulham1CandleGoldEA.mq5` | M1 (HTF M15) ya M5 (HTF H1) | 880100 / 880101 | `Mulham_1Candle_Gold` | `1Candle_Gold_M1chart.set`, `1Candle_Gold_M5chart.set` |
| Session ORB | `GoldSessionORBM1EA.mq5` | M1 | 880200 | `M1_Gold_Session_ORB` | `SessionORB_Gold_M1.set` |
| CCT Rectangle | `CCTRectangleEA.mq5` | M1 | 880300 | `CCT_Rectangle_EA` | `CCTRectangle_Gold.set` |
| Liquidity Block | `GoldLiquidityBlockEA.mq5` | koi bhi (analysis M15) | 880400 | `IE_Gold_LiquidityBlock` | `LiquidityBlock_Gold_M15.set` |

Load files `Presets/NewStrategies/` me hain.

---

## 1. 1-Candle Gold (`Mulham1CandleGoldEA`)
1. HTF (M15/H1) pe **fresh BOS**: clean body wali candle pehli baar last swing ke paar close (wick se nahi).
2. BOS leg me **engulfed candle zone**: 1–3 chhoti ulti candles ko strong candle engulf kare → chhoti candles ka High–Low = zone.
3. Price pehli baar zone me aaye (**first tap**) → zone mitigated.
4. Chart TF pe **MSS** (swing ke paar body close) **ya engulfing** → turant market order.
- SL zone ke paar (+30 points), TP 3R. 1R pe BE, phir LTF swing / ATR trail.
- Chart pe zone rectangle (green buy / red sell, tap ke baad grey).

## 2. Session ORB M1 (`GoldSessionORBM1EA`)
- Levels: Asia / London / NY session High–Low (untested), 8:00–8:15 AM EST box (High, Low, 50%).
- **Vantage (GMT+2/+3) pe default hours sahi hain:** Asia 1–9, London 9–15, NY 15–23, ORB 15:00 server.
  Doosra broker ho to hour inputs badlo.
- **A:** untested session low sweep → M1 wapas upar close → BUY.
- **B:** untested session high sweep → M1 wapas neeche close → SELL.
- **C:** ORB box breakout → edge / 50% retest → rejection candle box ke bahar close → breakout side me trade.
- M5 body level ke 50 points paar close → level mitigated (line hat jati hai).
- SL level / sweep ke paar 150 points, TP 3R (ya saamne wala untested level agar paas ho). 1R pe BE, phir har pura R pe SL aage.

## 3. CCT Rectangle (`CCTRectangleEA`)
1. **H4 direction candle:** pichhli candle ka Low sweep + uske High ke upar close = bullish (ulta = bearish).
   Close = reference line (dashed), High/Low = target. "HP" = retracement agli hi H4 candle me.
2. **M15 rectangle:** price line ke sahi side aaye, M15 candle swing ko wick se sweep kare aur wapas andar close →
   wick zone = rectangle. "FVG" log = swing unfilled FVG ke andar.
3. **M1 entry:** M1 body rectangle ke upar (buy) / neeche (sell) close → turant order. Har rectangle ek baar.
- SL wick extreme ke paar, TP = H4 candle ka High/Low (agar 1.5R se kam ho to 4R). 1R pe BE, phir M1 swing / ATR trail.

## 4. Liquidity Block (`GoldLiquidityBlockEA`)
1. M15 external range: bada swing high (BSL) aur swing low (SSL). Beech me **No Man's Land** – yahan entry nahi
   (chart ke upar left me state likha aata hai).
2. Internal liquidity: peeche chhode intact lower highs / higher lows = targets (dotted rays).
3. **Long:** price external low sweep karke uske neeche ke untouched **bullish liquidity block** (rally se pehle ki
   last bearish candles) me aaye → turant BUY. **Short:** mirror.
   `InpUseConfirm = true` karoge to M5 rejection candle ka wait karega.
4. SL block ke paar, final TP = saamne ka external extreme (2R se kam ho to trade skip).
   TP1 (pehla internal level) sweep ya 1.5R → 50% close + BE. Phir M5 swings ke peeche trail.
- Optional H4 EMA50 filter (`InpUseHTFFilter`).

---

**Zaroori:** ye EA maine compile nahi kiye (yahan MetaEditor nahi hai). F7 pe error / warning aaye to screenshot
bhejo. Koi bhi strategy profit ki guarantee nahi – pehle tester + demo.
