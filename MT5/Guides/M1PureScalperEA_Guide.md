# M1PureScalperEA — 1-Minute Pure Scalping EA (4 A+ triggers, OR logic)

> Educational / Strategy Tester use only. Not financial advice.

## Install
1. Copy `Experts/M1PureScalperEA.mq5` to `MQL5/Experts/`, open it in MetaEditor, press **F7**.
2. Attach to an **M1** chart (signals always use M1 data). Tester: *Every tick based on real ticks*.
3. Set `InpLondon*/InpNY*` hours in your broker's **server time**.

## Triggers (`#1 || #2 || #3 || #4`, each can be switched on/off)
| # | Setup | Fires when (on M1 bar close) |
|---|---|---|
| 1 | POI + IFVG | Price taps a fresh M15/M5 OB or FVG, then an M1 candle in the trade direction is the first body close through an opposing M1 FVG (inversion). |
| 2 | Sweep + CISD | Candle 2 or 3 bars back wicked past the 15-bar high/low or equal highs/lows, and the last bar closed strongly back across that candle's body. |
| 3 | IRS | 2–3 impulse candles (≥ 1.5 ATR), then a 3–6 bar range (≤ 1 ATR tall), then a wick sweep against the impulse, then a candle closing out of the range. |
| 4 | Volume + Engulf | Engulfing or marubozu candle with tick volume > 1.5x the 10-bar average, touching EMA20, daily VWAP or M15 swing S/R. |

## Risk engine
- Spread guard and slippage guard before every order; FOK → IOC → RETURN filling auto-detected.
- SL beyond the sweep wick / micro swing + buffer, clamped to `InpMinSLPoints` and `InpMaxSLPoints` (wider = skip).
- At `InpBE_R` (0.8R) SL moves to entry + `InpBECommissionPoints`. After that it trails every tick behind the last M1 candle low/high, 0.5x ATR, or the tighter of the two.
- TP = `InpTargetRR` (default 1:2). Killzone filter, cooldown, one trade at a time, daily trade cap, optional time-stop.
