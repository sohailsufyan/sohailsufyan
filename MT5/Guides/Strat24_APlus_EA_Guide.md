# Strat24_APlus_EA — Strategy #24 (Smart Risk 5-Filter A+ Setup + 3 Entry Models)

> Educational / Strategy Tester use only. Not financial advice.

## Install
1. Copy `Experts/Strat24_APlus_EA.mq5` to `MQL5/Experts/`, open it in MetaEditor, press **F7**.
2. Attach it to a chart whose timeframe is **lower** than `InpHTF`. For example, use an M5 or M15 chart with HTF = H4.
3. Strategy Tester: use *Every tick based on real ticks*. The Ultra mode reads M1 data.

## The 5 A+ filters (all must PASS)
| # | Filter | Logic in the code |
|---|---|---|
| F1 | HTF control | Last opposite candle before a displacement candle, with no closed HTF bar back inside it (fresh). |
| F2 | Sweep + BOS | The OB wick ran a prior swing low/high that was still intact, and within `InpBOSMaxBars` a candle **body** closed beyond the latest opposing structure swing. |
| F3 | FVG | Bullish `High[f+2] < Low[f]` (bearish `Low[f+2] > High[f]`) next to the OB, and no candle body has closed through the gap. |
| F4 | Premium / Discount | Dealing range = HTF high/low over `InpRangeBars`. Buys need price below the 50% EQ, sells above it. |
| F5 | HTF target | Unswept major HTF swing (or range extreme) must sit at least `InpMinRR` x risk away. With `InpStrictNearestTarget`, the **nearest** pool must clear it. |

## Entry modes
- **MODE_AGGRESSIVE**: sends a market order on the tick when Bid reaches the POI edge, or its 50% level if `InpUseMidpoint` is on.
- **MODE_CONSERVATIVE**: waits for the POI tap. Then, at a chart-timeframe bar close that is the first close through the last swing (CHoCH) with a new LTF order block, it sends a market order.
- **MODE_ULTRA_CONSERVATIVE**: POI tap → M15 CHoCH (creates an M15 OB zone) → price taps that zone → `InpLTF` (M1) CHoCH → market order.

## Risk & management
- SL goes beyond the POI extreme, plus `InpSLBufferPoints` and `InpSLBufferATR` x HTF ATR. Option: `InpUseLTFOBForSL` puts it beyond the LTF extreme instead.
- Lot size is either fixed or Risk % (calculated from SL distance using tick value and tick size). There is also a margin check and a max-spread filter.
- At `InpBE_RR` (1R), SL moves to entry + buffer. After that it trails behind the last chart-timeframe swing, an ATR distance, or the tighter of the two (Hybrid).
- TP is placed at the opposing liquidity pool (default) or at a fixed `InpMinRR`.
- Each POI can trade only once. Order comment: `Strat_24_A_Plus`.
