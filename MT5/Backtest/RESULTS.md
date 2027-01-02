# GoldDCA_EA – 12 month backtest (TradingView Deep Backtesting)

- Symbol / TF: OANDA:XAUUSD, 15m (Intraday engine port: `GoldDCA_Intraday_BT.pine`)
- Period: 2025-11-19 → 2026-11-19, start capital $1,000, 0.01 lot per $1,000 (auto), cost $0.30/oz round trip
- Not included: Tick-M1 & Scalp-M5 engines, news filter, tick order-flow (neutral 4/15), swap, real broker spread/slippage

| Metric | Scanner ON (min score 75) | Scanner OFF |
|---|---|---|
| Net profit | **+$473 (+47.3%)** | +$822 (+82.2%) |
| Max drawdown | **$415 (26.6%)** | $1,080 (45.0%) |
| Profit factor | **1.31** | 1.13 |
| Win rate (per layer) | 64.5% | 62.8% |
| Avg win / avg loss | $10.91 / $15.13 | $10.49 / $15.72 |
| Trades (layer fills) | 282 | 1,095 |
| Longs net / PF | +$364 / 2.08 | +$611 / 1.23 |
| Shorts net / PF | +$109 / 1.09 | +$210 / 1.06 |
| Commission paid | $99 | $458 |
| Buy & hold same period | -11.4% | -10.9% |

Average ≈ 3.3% per month (compounded) with scanner ON.

## Run 2 – $20,000 account, fixed 0.1 lot per layer, $11 DCA (unlimited), 50% book + trailing, breakeven exit
Script: `GoldDCA_Fixed01_BT.pine` (OANDA:XAUUSD 15m, 2025-11-19 → 2026-11-19)

| Metric | Value |
|---|---|
| Net profit | **+$10,724 (+53.6%)** ≈ $894/month, ~3.6%/month compounded |
| Max drawdown | **$4,398 (15.5%)** |
| Profit factor | 2.53 |
| Win rate (per fill) | 74.7% |
| Avg win / avg loss | $53.09 / $62.03 |
| Largest single loss / win | $403 / $482 |
| Max position | 0.90 lot (9 layers ≈ $90-99 against) |
| Longs / Shorts net | +$3,162 (PF 1.84) / +$7,562 (PF 3.31) |
| Commission | $860 |
| Buy & hold | -11.7% |

Hard stop 15% vs 65%: identical result – the hard stop never triggered in these 12 months.

# GoldBreakoutFibEA – H1 breakout + Fibonacci (Python test, not the MT5 Strategy Tester)

- Data: Yahoo H1, COMEX gold futures GC=F, Aug 2024 → Dec 2026. Cost 0.01% of price per round trip. No swap.
- Rules: H4 EMA50 trend, first H1 close beyond a 3-bar pivot, leg ≥ 3 ATR, SL Fib 0.786 + 0.15 ATR, TP Fib 2.618

| Set | Trades | Win rate | PF | Total R | Max DD (R) |
|---|---|---|---|---|---|
| Gold, first 60% (settings chosen here) | 75 | 41.3% | 1.63 | – | 7.7 |
| Gold, last 40% (second look, not fully unseen) | 53 | 41.5% | 1.55 | +17.2 | 5.0 |
| Gold, full | 128 | 41.4% | 1.60 | +45.0 | 7.7 |
| BTC, full | 177 | 36.2% | 1.24 | +27.2 | 16.2 |
| BTC, last 40% | 62 | 29.0% | 0.92 | -3.5 | 16.2 |
| 7 other symbols pooled (ETH, SI, EURUSD, GBPUSD, USDJPY, CL, NQ) | 1,097 | 33.6% | 1.04 | – | – |

Rejected: Fib 0.5 pullback limit entry. Good on the first 60% (gold PF 1.27), losing on the unseen 40% (gold PF 0.80, BTC 0.87).

# PureSwingEA v1.05 (TradingView Deep Backtesting, virtual trades in Pine)

M15 candles, 1 Jan 2018 to 24 Dec 2026, split at 1 Jul 2022. OANDA:XAUUSD, BITSTAMP:BTCUSD. Cost 0.01% (gold) and 0.03% (BTC) of the price per round trip, no swap. Profit and drawdown (closed trades) in % of the price of one order, not of an account. Entries are filled at the touch of the limit price, adds at the close of the candle. Inside a candle the SL is checked first.

| | Trades | Win | PF | Profit | Max DD | Entries per trade |
|---|---|---|---|---|---|---|
| Gold, old half | 184 | 32% | 1.30 | 20% | 14% | 1.4 |
| Gold, new half | 188 | 35% | 1.32 | 25% | 11% | 1.4 |
| BTC, old half | 250 | 34% | 1.54 | 225% | 79% | 1.4 |
| BTC, new half | 299 | 23% | 1.54 | 140% | 40% | 1.4 |

**New in 1.05: liquidity sweep, BOS, FVG retest** (sweep of a level, close back beyond it with a break of structure on M15 within 30 candles, retest of an FVG made since the sweep within 32 candles). Three levels were tested, PF old / new (trades in both halves):

| Level swept | Alone, gold | Alone, BTC | Added to the 7, gold | Added to the 7, BTC |
|---|---|---|---|---|
| none (v1.04) | | | 1.29 / 1.37 (365) | 1.52 / 1.50 (532) |
| **Last H1 swing (in the EA)** | 1.73 / 1.37 (107) | 1.04 / 2.06 (179) | 1.30 / 1.32 (372) | 1.54 / 1.54 (549) |
| Last M15 swing | 1.45 / 1.60 (210) | 1.10 / 1.29 (352) | 1.29 / 1.31 (376) | 1.51 / 1.64 (558) |
| Previous day | 2.01 / 1.06 (42) | 1.13 / 0.99 (56) | 1.28 / 1.27 (373) | 1.51 / 1.51 (541) |

The effect on the whole EA is small and mixed: a little better on BTC, a little worse in the newer gold half. One trade is open at a time, so most of its signals fall into a trade that another setup opened. All three together: gold 1.30 / 1.21, BTC 1.50 / 1.63.

- t of the mean trade in units of the first SL: 1.73 on gold and 1.76 on BTC, so the edge is **not** proven. About 75 variants were looked at before this one.

Everything from here to the code check was measured with the 7 setups of v1.04 (gold 1.29 / 1.37, BTC 1.52 / 1.50) and not run again:

- Longest losing streak 10 (gold) and 23 (BTC). Worst trade -5.9% and -57.2% of the price of one order (several entries).
- Trades with 1 / 2 / 3 / 4 entries: gold 258 / 71 / 21 / 15, BTC 396 / 86 / 31 / 19.
- BUY only: gold 2.10 / 1.77, BTC 1.90 / 1.23. SELL only: gold **0.56 / 0.75**, BTC 1.18 / 2.08.

| PF old / new | Gold | BTC |
|---|---|---|
| Max 1 entry | 1.29 / 1.71 | 1.27 / 1.18 |
| Max 2 entries | 1.25 / 1.45 | 1.32 / 1.42 |
| Max 8 entries | 1.39 / 1.35 | 1.64 / 1.54 |
| SL 0.5% / 1% of the price | 1.53 / 1.09, 1.19 / 1.04 | 1.16 / 1.64, 1.37 / 1.54 |
| SL 1.5% / 2% | 1.33 / 1.31, 1.33 / 1.25 | 1.37 / 1.33, 1.20 / 1.30 |
| SL 3% / 5% | 1.11 / 1.34, 1.15 / 1.84 | 1.19 / 1.09, 1.67 / 1.14 |
| Breakeven at 0.5 / 1.5 / 2 x SL | 1.37 / 1.33, 1.19 / 1.21, 1.32 / 1.02 | 1.33 / 1.49, 1.71 / 1.47, 1.64 / 1.37 |
| TP 3 / 5 x SL | 1.10 / 1.30, 1.29 / 1.36 | 1.26 / 1.11, 1.34 / 1.27 |
| Trail from 2 x SL | 1.32 / 1.25 | 1.46 / 1.45 |

Without the D1 HH + HL rule (D1 and H4 break only, entry at once): gold 0.85 / 1.55, BTC 1.40 / 1.17.

**Code check:** version 1.05 compiles in the real MetaEditor with 0 errors and 0 warnings. Its trading was run in a C++ mock of MT5, not in the Strategy Tester. Against a separate Python version of the same rules, on M15 candles made from two years of real H1 candles, 273 of 286 first entries were the same, all with the same setup name. The rest are SL and entry inside one candle, or a value right at a limit.

For v1.05 the 24 stress cases, the deposit and timeout cases (both symbols), 20 runs with random manual changes and two memory-checked runs passed. In the mock the new setup opened trades on gold (5 first entries and 1 add in 20 weeks of M15 data).

**v1.01 to v1.04** change no trading rule (v1.04 only replaces the text panel by a dashboard box). In the mock the same runs give the same trades as v1.00 (24 stress cases x 2 symbols), except where a fix is meant to act: drawdown stop with broker credit, H1/H4/D1 candles that load late, terminal start before the connection is up, a deposit while the history loads, notes of an earlier run in the Strategy Tester, an order that was filled although its answer was lost (v1.02 could send it twice). Random runs with manual changes (SL removed or moved, legs closed, other trades open, inputs changed, deposits) found no further error.

# SmartSwingTrendEA v1.00 (mock of MT5 in C++, not the MT5 Strategy Tester)

Successor of SwingZonePullbackEA v2.09. Same data and costs as the v2.09 table below, max drawdown off.

| | Trades | Win | PF (halves) | Total | Max DD |
|---|---|---|---|---|---|
| Gold M5, SL 15, trail 30, max 20 | 619 | 31% | 2.02 (3.03 / **0.40**) | +$4,507 | $1,246 |
| Gold M15, SL 20, trail 30, max 10 | 151 | 25% | 1.83 (2.78 / **0.41**) | +$1,428 | $535 |
| BTC M5, SL 300, trail 500, max 20 | 856 | 31% | 2.21 (3.20 / 1.53) | +$1,574 | $160 |
| BTC M15, SL 500, trail 500, max 10 | 241 | 32% | 1.87 (1.75 / 2.05) | +$442 | $100 |

Two years, nine markets, H1 entries, SL 1.1 and trail 1.8 x the average H1 range of each market:

| | Trades | PF | Total | Max DD |
|---|---|---|---|---|
| Without the fast turn | 5,170 | 1.22 | +689R | 165R |
| Fast turn at 0.5 | 5,642 | 1.19 | +666R | 183R |
| Fast turn + half step after a turn (v1.00) | 5,642 | 1.19 | +669R | 183R |
| The same + 2 x step in a strong trend (rejected) | 5,642 | 1.19 | +689R | 177R |

With the SL from the setup and no trail, the fast turn gave PF 1.27 against 1.25 and +952R against +807R. It adds trades but no clear edge in the style of the presets. BUY and SELL trades were never open together in these runs. The wider trail lowered the M5 and M15 preset totals by 4 to 9%. Rejected too: breakeven at 1 x SL (gold H1, SL 15: +314R to +213R).

# SwingZonePullbackEA v2.09 (mock of MT5 in C++, not the MT5 Strategy Tester)

Yahoo data, gold from 18 Oct, BTC from 31 Oct, to 29 Dec 2026, 0.01 lot, spread 0.21 / 17 deducted, no slippage, commission or swap, max drawdown off. SL and trail were chosen on this same period. Halves split on 23 Nov.

| | Trades | Win | PF (halves) | Total | Max DD |
|---|---|---|---|---|---|
| Gold M5, SL 15, trail 30, max 20 | 601 | 29% | 1.86 (2.88 / **0.35**) | +$3,814 | $1,397 |
| Gold M15, SL 20, trail 30, max 10 | 130 | 23% | 1.94 (3.18 / **0.42**) | +$1,387 | $515 |
| BTC M5, SL 300, trail 500, max 20 | 844 | 31% | 2.24 (3.14 / 1.60) | +$1,580 | $141 |
| BTC M15, SL 500, trail 500, max 10 | 235 | 33% | 1.98 (1.77 / 2.36) | +$470 | $100 |

The gold profit comes from the first half only. With $1,000 and a 20% max drawdown both gold sets were stopped. No multi-year test of the new trail exists yet.

# SwingZoneScalperEA v1.01 – M1 (mock of MT5 in C++, not the MT5 Strategy Tester)

Yahoo M1 data, 1-29 Dec 2026, 0.01 lot, spread deducted, no slippage or commission, no risk or daily limit. SL and trail sizes were chosen on this same month.

| | Trades | Win | PF (halves) | Total | Max DD | Trending 5-minute windows with 3+ trades |
|---|---|---|---|---|---|---|
| Gold SL 5 / step 2, max 30, spread 0.21 | 3,706 | 37% | 1.05 (0.93 / 1.16) | +$264 | $579 | 99% |
| same, spread 0.28 | 3,706 | 37% | 1.04 (0.93 / 1.15) | +$242 | $592 | 99% |
| same, spread 0.35 | 3,706 | 37% | 0.98 (0.88 / 1.08) | -$95 | $740 | 99% |
| Gold, setups only (`InpMinTrades` 0) | 1,100 | 37% | 1.07 (0.99 / 1.14) | +$119 | $272 | 5% |
| BTC SL 200 / step 100, max 50, spread 17 | 6,533 | 34% | 1.16 (1.43 / 0.87) | +$741 | $541 | 99% |
| same, spread 25 | 6,529 | 33% | 1.08 (1.35 / 0.80) | +$386 | $721 | 99% |
| BTC, setups only | 1,923 | 32% | 1.12 (1.49 / 0.78) | +$157 | $259 | 5% |

Checks: every entry was compared with a separate Python calculation of the trend and sideways filters, 0 of them wrong. 22 fault and setting runs and 7 other symbols finished without a rule being broken. Positions of another magic number and manual positions stayed untouched; a copy of the EA without the magic filter failed that test, as it should.

# SwingZonePullbackEA v2.08 – D1/H4/H1 structure, breakout + pullback + ICT + CRT (TradingView)

## v2.08: three more setups on M15

VWAP retest, EMA 20-50 zone (ADX 14 > 25) and RSI 2 dip, used when the four setups give no entry. Same trend rule, sideways filter, fixed SL and trail. TradingView, OANDA:XAUUSD and BITSTAMP:BTCUSD, 15m, 2019-01-01 to Dec 2026, trend rule 0, SL 0.55% (gold) and 1% (BTC) of price, round trip cost 0.01% and 0.03%.

| | Trades (older / newer) | PF (older / newer) | Total R | Max DD (R) |
|---|---|---|---|---|
| Gold v2.07 | 1,950 / 1,519 | 1.42 / 1.55 | +761 | 93 |
| Gold + VWAP | 2,288 / 1,765 | 1.44 / 1.57 | +913 | 102 |
| Gold + VWAP + EMA zone | 2,445 / 1,863 | 1.43 / 1.53 | +936 | 118 |
| **Gold + all three (v2.08)** | 2,980 / 2,272 | **1.45 / 1.55** | **+1,171** | 138 |
| BTC v2.07 | 2,783 / 1,722 | 1.07 / 1.08 | +134 | 234 |
| BTC + VWAP | 3,240 / 1,989 | 1.06 / 1.12 | +176 | 247 |
| BTC + VWAP + EMA zone | 3,501 / 2,120 | 1.09 / 1.16 | +263 | 235 |
| **BTC + all three (v2.08)** | 4,098 / 2,553 | **1.07 / 1.15** | **+280** | 272 |

- About 50% more trades at the same quality. Drawdown rises too: 48% on gold, 16% on BTC.
- The test has no cap on open trades (the M15 presets allow 10) and no swap or news.
- The setups were chosen on these same years. On M5 they were not clearly better, so they are M15 only. The setup SL (`InpFixedSL = 0`) was not tested over the long period.

## v2.07: re-entries on M15
Same method, costs, halves and trail as in the v2.06 section below (M15 rule 0, M5 rule 2). Profit factor of the re-entries alone, older / newer half:

| | Gold M15 | BTC M15 | Gold M5 | BTC M5 |
|---|---|---|---|---|
| All re-entries (v2.06) | 1.62 / 1.43 | 0.96 / 1.11 | 0.95 / 1.35 | 1.06 / 1.04 |
| 07:00-20:00 UTC | 1.55 / 1.77 | 1.10 / 1.14 | 0.89 / 1.43 | 1.14 / 1.01 |
| Fib 0.382-0.79 | 1.53 / 1.52 | 1.03 / 1.15 | 0.98 / 1.37 | 1.02 / 1.03 |
| **Both (used on M15 only)** | **1.54 / 1.76** | **1.22 / 1.18** | 0.90 / 1.43 | 1.02 / 1.01 |
| Only if all open trades are at breakeven or better | 0.81 / 0.22 | 0.89 / 1.72 | 0.96 / 1.42 | 1.07 / 1.25 |
| Number of all / both | 2,195 / 959 | 3,529 / 1,394 | 7,209 / 3,113 | 7,589 / 3,161 |

All trades of the EA, before and with the rule:

| | Gold M15 | BTC M15 | Gold M5 (not used) | BTC M5 (not used) |
|---|---|---|---|---|
| PF before | 1.49 / 1.45 | 0.98 / 1.07 | 1.03 / 1.44 | 1.16 / 1.05 |
| PF with it | 1.42 / 1.55 | 1.07 / 1.08 | 1.05 / 1.51 | 1.19 / 1.05 |
| Total R before | 522 / 480 | -46 / 65 | 57 / 1,354 | 334 / 122 |
| Total R with it | 335 / 426 | 83 / 51 | 60 / 1,089 | 270 / 72 |

- BTC M15 gains. Gold M15 is mixed: better newer half, weaker older half, and a lower total from 26% fewer trades.
- Not used on M5: the re-entries did not improve there, and the median day fell from 12 to 8 trades on gold and 14 to 9 on BTC (60 days). M30 and H1 were not tested and are unchanged.
- The hours were picked on these same years, so a demo run is still the real check.

## v2.06: sideways filter and half booking
Every signal of the EA rules followed as its own trade: no cap on open trades, no swap, intrabar order SL first. Fixed SL, round-trip cost gold 0.01%, BTC 0.03%. Results are older / newer half.

| | Gold M15 | BTC M15 | Gold M5 | BTC M5 |
|---|---|---|---|---|
| Halves | 2019-23 / 2024-26 | 2019-23 / 2024-26 | 2022-06 to 2024-08 / to 2026-12 | 2023-06 to 2025-02 / to 2026-12 |
| SL, trail step (% of price) | 0.55, 1.4 | 1.0, 0.1 | 0.4, 1.4 | 0.6, 0.1 |

Filter, trend rule 2, no trail, profit factor:

| | Gold M15 | BTC M15 | Gold M5 | BTC M5 |
|---|---|---|---|---|
| No filter | 1.05 / 1.38 | 1.06 / 1.15 | 0.95 / 1.26 | 0.91 / 0.98 |
| H1 EMA 20/50/200 in line | 1.26 / 1.54 | 1.19 / 1.44 | 0.96 / 1.39 | 1.02 / 1.16 |
| **+ entry timeframe EMA 20/50 (used)** | **1.29 / 1.61** | **1.29 / 1.49** | **1.03 / 1.44** | **1.08 / 1.24** |
| Trades with it | 5,781 / 3,777 | 9,048 / 4,981 | 5,250 / 7,138 | 6,615 / 6,847 |
| ADX > 20 instead | 0.97 / 1.24 | 0.99 / 1.03 | 0.88 / 1.14 | – |

Exits with the filter and the EA's trail, win rate and profit factor (M15 rule 0, M5 rule 2):

| | Gold M15 | BTC M15 | Gold M5 | BTC M5 |
|---|---|---|---|---|
| One leg | 34/33%, 1.49 / 1.45 | 37/42%, 0.98 / 1.07 | 29/33%, 1.03 / 1.44 | 39/39%, 1.16 / 1.05 |
| Half closed at 1R | 43/44%, 1.37 / 1.37 | 43/48%, 0.96 / 1.11 | 32/40%, 0.97 / 1.31 | 43/44%, 1.07 / 1.03 |
| Half at 1R, rest to breakeven (used with 2+ legs) | – | 50/52%, 0.95 / 1.14 | 33/44%, 0.95 / 1.28 | – |
| One leg, no trail | 34/32%, 1.36 / 1.37 | 1.28 / 1.68 | 1.03 / 1.44 | 23/27%, 1.08 / 1.24 |

- Half booking raises the win rate and lowers the total on gold by 34 to 46% in the newer half.
- A trail step of 50 price units is small for BTC: on M15 it takes the profit factor from 1.28 / 1.68 to 0.98 / 1.07.
- The filter was picked on these same years, so a demo run is still the real check.

## v2.05 and earlier, without the sideways filter
- OANDA:XAUUSD and BITSTAMP:BTCUSD, fixed $1,000 risk per trade, so $1,000 = 1R. Commission 0.005% per side on gold, 0.015% on BTC. No swap.
- Up to 10 trades open in one direction. Trend rule 0 (two of three agree, none against) unless noted. The EA's risk cap and daily loss limit are not in this test, and neither are the SL trail and the tight re-entry stop.
- Setups were chosen on Oct – Dec 2026 data and earlier tests. M15 was preferred after the long test, so it still needs a demo run.

| Set | Trades | Win rate | PF | BUY PF | SELL PF | Total R | Max DD (R) |
|---|---|---|---|---|---|---|---|
| Gold M15, 2018-01 → 2026-12 | 7,680 | 23.3% | 1.31 | 1.48 | 1.06 | +1,712 | 362 |
| Gold M15, 2018-01 → 2021-12 | 3,334 | 21.5% | 1.22 | 1.35 | 1.05 | +541 | 362 |
| Gold M5, 2022-01 → 2026-12 | 10,462 | 25.8% | 1.13 | 1.31 | 0.86 | +933 | 567 |
| Gold M5, 2018-01 → 2022-12 | 10,264 | 23.1% | 1.00 | 1.04 | 0.95 | +28 | 946 |
| Gold M5, all three agree, 2022-01 → 2026-12 | 2,131 | 26.9% | 1.06 | 1.11 | 0.93 | +81 | 318 |
| BTC M15, 2018-01 → 2026-12 | 10,912 | 19.0% | 1.13 | 1.26 | 0.95 | +1,095 | 741 |
| BTC M5, 2022-01 → 2026-12 | 14,846 | 22.5% | 1.05 | 1.15 | 0.93 | +549 | 887 |

Trend rule 2 (last direction stays while mixed) and a fixed SL, M5, up to 20 trades, no trail. "Repriced" rows are calculated from the same run at a lower commission; their PF is approximate.

| Set | Round-trip cost | Trades | PF | Total R |
|---|---|---|---|---|
| Gold, rule 0, SL 0.4%, 2022-01 → 2026-12 | 0.03% | 12,743 | 1.12 | +605 |
| Gold, rule 0, repriced | 0.01% | 12,743 | 1.27 | +1,242 |
| Gold, rule 2, SL 0.4%, 2022-01 → 2026-12 | 0.03% | 38,885 | 0.99 | -96 |
| Gold, rule 2, repriced | 0.01% | 38,885 | 1.13 | +1,848 |
| Gold, rule 2, SL from the setup, 2022-01 → 2026-12 | 0.03% | 40,282 | 0.86 | -4,684 |
| BTC, rule 2, SL 0.6%, 2024-07 → 2026-12 | 0.03% | 30,661 | 0.93 | -991 |

## Setups from the user's images, H1 entries (Python, Yahoo data, Aug 2024 → Dec 2026)
PF as first 60% / last 40% of the data. "Others" = ETH, SI, EURUSD, GBPUSD, USDJPY, CL, NQ pooled over the full period.
About 200 variants were tried, so the good rows are partly luck.

| Setup | Gold | BTC | Others |
|---|---|---|---|
| Breakout + pullback into 3 of 4 zones, channel exit (v1 rules, H4 bias) | 1.78 / 1.65 | 1.60 / 1.74 | 1.01 |
| Donchian 20/10 breakout + H4 trend | 1.46 / 1.44 | 1.23 / 1.47 | 1.04 |
| EMA 9/21 pullback + H4 trend, 3R | 1.67 / 1.27 | 1.24 / 1.34 | 0.96 |
| W pattern break, 2R | 1.33 / 1.41 | 1.14 / 0.96 | 0.98 |
| 4H setup (sweep + BOS + FVG), 2R | 1.58 / 1.97 | 0.53 / 0.68 | 1.05 |
| Breakout retest | 1.65 / 1.47 | 0.65 / 0.89 | 0.83 |
| IFVG + CHoCH, 2R | 1.28 / 1.11 | 0.66 / 0.66 | 0.76 |
| Order block alone, 2R | 1.22 / 0.91 | 0.95 / 0.84 | 0.84 |
| Wyckoff spring | 1.18 / 0.76 | 1.25 / 1.05 | 1.14 |
| Breaker block alone | 0.98 / 0.82 | 1.03 / 0.86 | 0.88 |
| OTE 0.618-0.79 + candle | 0.83 / 1.66 | 1.11 / 1.22 | 0.78 |
| Fib 0.705 limit entry | 1.34 / 0.62 | 0.87 / 0.79 | 0.80 |
| Sweep + MSS + FVG | 0.87 / 0.26 | 0.77 / 0.89 | 0.95 |
| Liquidity sweep reversal, 2R | 0.87 / 0.70 | 1.07 / 0.89 | 0.96 |
| Engulfing, 2R | 0.83 / 0.80 | 0.96 / 1.29 | 0.95 |

Not tested: volume profile, cup and handle, wedges, VWAP, 1-minute scalp, pairs, mean reversion. Grid and martingale were left out on purpose.

# TrendCatcherEA 1.00 – 4H trend, virtual trades in Pine (TradingView Deep Backtesting, not the MT5 Strategy Tester)

- OANDA:XAUUSD 4h 2006-2026, BITSTAMP:BTCUSD 4h 2014-2026, cost 0.04% per entry + 4% a year holding, split 1 Jan 2020
- Sums in % of the value of one normal entry. Four ideas, each with its own BUY and SELL trade, lot x 2 on high probability, no SL at the entry, exit when the 4H trend turns
- Trail 3.5 ATR from 4 ATR profit on. "DCA 2/6/10" = steps in ATR

| Variant | Gold sum / largest drawdown | Gold PF before / after 2020 | BTC sum / largest drawdown | BTC PF before / after 2020 |
|---|---|---|---|---|
| Entries 1, lot x 1 | 368 / 121 | - | 2454 / 386 | - |
| 2 entries, DCA only | 940 / 393 | 1.13 / 1.45 | 5366 / 1166 | 1.77 / 1.38 |
| 4 entries, DCA only, 2/2/2 | 1036 / 612 | 1.10 / 1.47 | 5490 / 1931 | 1.49 / 1.39 |
| 4 entries, DCA 2/2/2 + pullback | 1555 / 668 | 1.12 / 1.42 | 9733 / 2831 | 1.70 / 1.39 |
| 4 entries, DCA 2/3/4 + pullback | 1753 / 487 | 1.16 / 1.48 | 10689 / 2366 | 1.75 / 1.55 |
| **4 entries, DCA 2/6/10 + pullback (default)** | **1640 / 495** | **1.16 / 1.45** | **12124 / 1615** | **2.35 / 1.51** |
| DCA 2/3/4, breakeven after 2 ATR, no pullback | 1608 / 240 | 1.59 / 1.55 | 5264 / 1559 | 2.13 / 1.26 |
| DCA 2/3/4, trail 1 ATR from 1 ATR, no pullback | 21 / 990 | 0.92 / 1.19 | 1239 / 2357 | 1.03 / 1.22 |

- Default by side, before / after 2020: gold BUY +1070 / +1016, SELL -348 / -97; BTC BUY +7131 / +3391, SELL +919 / +683
- Without any loss exit (no SL, no exit on the trend turn) the open loss on gold reached -2825: that is why the exit exists
- About 30 variants were compared, so the chosen values can be partly luck
