# ICT Zone Scalper EA v1.10 — Guide

File: `MT5/Experts/ICTZoneScalperEA.mq5` (one EA, attach once on an XAUUSD chart and once on a BTCUSD chart).
Presets: `MT5/Presets/ICTZone/` — `ICTZone_XAUUSD.set`, `ICTZone_BTCUSD.set` (ICT), `ICTZone_XAUUSD_Fast.set`, `ICTZone_BTCUSD_Fast.set` (FAST).

## How it trades (short)

1. **H1 trend** (closed bars): EMA21 > EMA34 and the last H1 break of structure was up = BUY only. Mirror = SELL only. Otherwise no trades.
2. **Zones**: previous Y / 6M / Q / M / W / 3D / D high, low, open, close + current opens, EMA21/34 on H1 / H4 / D1, the H1 Fib 50–61.8% zone, unfilled M15 / M5 FVGs. Items closer than 0.25 × ATR(H1) merge. Score = sum of source weights (Y/6M 3, Q/M/W 2, 3D/D 1, EMA 2, Fib 2, FVG 1).
3. **Signal (BUY)**: an M1 or M5 candle wicks below the last swing low or a zone level and closes back above it, inside a zone with score ≥ 4. Then, within 10 M1 bars, an M1 candle closes above the last confirmed M1 swing high.
4. **Entry**: market, or a limit inside the M1 FVG left by the break. SL beyond the sweep wick + spread + 0.1 × ATR(M1). TP before the next opposite zone (score ≥ 2), or 2R if there is none. Skipped if R:R < 2.
5. **Management**: at 1R close 50%, SL to breakeven + buffer, then trail behind M1 swings.

## Self-audit (done before release)

| Check | Result |
|---|---|
| Repainting | Signals, sweeps, BOS, FVGs, EMAs and trend use closed bars only (index ≥ 1). A fractal needs its right side closed; swings used for a sweep or BOS must be finished before that candle. Levels use completed periods plus fixed opens. |
| Lot size on BTCUSD vs XAUUSD | Lot = risk money / (SL ÷ tick size × tick value loss). Rounded down to the volume step, checked against min / max / volume limit, split above max lot, reduced to 95% of free margin. |
| Magic + symbol | Every position, order and history deal loop checks both. |
| Stops / freeze level | SL and TP respect the stops level (market orders also add the spread). Modifications and limit cancels are skipped when price is inside the freeze level, then retried on the next tick. |
| Daily reset | Server time. Day-start balance / equity, lock flag and signal count are stored in terminal global variables, so a restart keeps them. |
| Duplicates | One signal per sweep, alerts once per bar, max 1 open trade or order per symbol, one trade per zone per day, a single pending entry with no retry loops. |

**Bugs found and fixed in the audit:**
1. A market BUY's SL is checked against bid (entry is ask), so a wide spread could put it inside the stops level. The minimum SL distance now includes the spread (mirror for SELL).
2. Indicator handles were not set to `INVALID_HANDLE` before creation, so a failed start could release handle 0.
3. If a split entry was partly filled and the 55-second entry window ran out, the zone was not marked as traded, so the EA could enter the same zone again.
4. Starting the terminal offline (server time = 1970) overwrote the stored day state. Day handling now waits for a real server time.

**Not verified here:** the file was not compiled (no MetaEditor in this environment). Static checks passed: balanced brackets, all `StringFormat` / `PrintFormat` arguments match, ASCII only, explicit casts. Press **F7** and send any error or warning.

**Known limits:**
- A limit order that is cancelled unfilled still uses up its zone for the day.
- The equity stop measures account-wide equity, so manual trades and other EAs count too. It only closes this EA's trades.
- Use a hedging account. On a netting account, other trades on the same symbol merge with this EA's position.

## FAST mode (v1.10)

Set **Strategy = FAST every M1 candle** (or load a `_Fast` preset).

| What | How |
|---|---|
| Direction | H1 EMA21 vs EMA34 only (input `Trend` can switch to strict EMA + structure) |
| Entry | Every closed M1 candle, market order, in the trend direction |
| Open at once | Max 10 trades on this symbol |
| SL / TP | 1.5 × ATR(M1) / 1.0 × ATR(M1) |
| Risk | 0.1% of balance per trade |
| Per day | Max 1000 trades, no cooldown |
| Optional filters | Candle must close in the trend direction; price must be inside a zone (score ≥ 2) |
| Still active | Daily loss 3%, equity stop 5%, spread, news, session (presets: 24 h) |

- The `_Fast` presets use **magic 2612011**, so FAST and ICT can run on two different charts of the same symbol without blocking each other.
- In FAST mode the 1R partial never triggers with the default TP (1.0 ATR) below 1R (1.5 ATR); trades end at TP or SL.
- Expect many trades and a large spread cost: gold spread ≈ 0.28 vs ATR(M1) ≈ 1.5, so about 19% of every TP goes to the spread. Test on demo first.
- 10 open trades × 0.1% = up to 1% open risk; the 3% daily loss lock can trigger in a bad hour.

## What to check on the chart first

1. Attach to an **XAUUSD M1** chart with **Mode = Signals only** and **Debug = true** for an hour.
2. Compare the labels with real candles: PDH / PDL = yesterday's D1 high / low, PWH / PWL = last week's, MO = this month's open.
3. The dashboard H1 trend should match what you see on H1 (EMA21 vs EMA34 and the last break).
4. The blue box is the Fib zone of the last H1 leg. Green / red boxes are zones (`Z5` = score 5), small boxes are FVGs.
5. Experts log: each minute shows the trend, the zone under the candle with its score breakdown, sweep yes/no, BOS yes/no and the reason for any rejection.
6. Then switch to **Auto trade** on demo.

## Inputs — suggested defaults

| Input | XAUUSD | BTCUSD | Note |
|---|---|---|---|
| Mode | Signals → Auto | Signals → Auto | Watch signals first |
| Asset type | Auto (Gold) | Auto (Crypto) | Picks the session filter |
| Min zone score | 4 | 4 | Higher = fewer, cleaner trades |
| Sweep on M5 / M1 | on / on | on / on | |
| BOS within bars | 10 | 10 | M1 bars after the sweep |
| Entry type | Market | Market | Try Limit at FVG once signals look right |
| SL buffer | 0.10 × ATR M1 | 0.10 × ATR M1 | + spread |
| Min / max SL | 1 / 12 × ATR M1 | 1 / 15 × ATR M1 | Skip outside |
| TP mode / min R:R | Zone / 2.0 | Zone / 2.0 | Fixed 2R if no zone |
| Partial at 1R | 50% | 50% | Needs volume ≥ 2 × min lot |
| Risk per trade | 1% | 1% | Lower on real money |
| Max trades / day | 5 | 5 | |
| Daily loss / equity stop | 3% / 5% | 3% / 5% | |
| Cooldown after loss | 15 min | 15 min | |
| Max spread | 0.6 × ATR M1 | 0.8 × ATR M1 | BTC spread is wider |
| Sessions | London 09:00–13:00, NY 15:00–20:00 (server) | 24/7, weekend off | Change if your server is not GMT+2/+3 |
| News | USD high impact ±30 min | USD high impact ±30 min | Off in the tester |

## Strategy Tester settings

- Expert: `ICTZoneScalperEA`, symbol XAUUSD (then BTCUSD separately), timeframe M1.
- Model: **Every tick based on real ticks**.
- Period: at least 3 months, for example 2026-06-01 to 2026-11-30. The tester needs the previous calendar year in MN1 history for Y / 6M levels; if it is missing, those levels are skipped (the log shows which levels exist).
- Deposit and leverage like your account. Load the matching preset.
- Use visual mode for one week first to check the drawings, then a normal run.
- The news filter is off in the tester, so results include news spikes.

## After a test

Paste the tester report and trade list. I will look for the 3 biggest weaknesses (filters, SL, TP, sessions, score threshold), suggest at most 3 input changes with reasons, and give a date range to re-test that was not used for the changes.
