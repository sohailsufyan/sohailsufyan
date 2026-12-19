# Project conventions

## TradingView / Pine Script strategy indicators (user's standing rule)
Every strategy the user sends must be built with these chart elements by default, even if the prompt does not repeat them:
- **BUY / SELL** signal labels on the chart (with R:R, SL, TP in the label).
- **BUY EXIT / SELL EXIT** symbols when a trade closes (with reason: SL, BE/Trail, TP, Reverse, and result in R).
- **Trailing stop line** plotted while a trade is open (BE first, then ATR or swing trailing).
- `alertcondition()` for buy, sell, buy exit, sell exit.
- Non-repainting: HTF data only from closed bars, logic on `barstate.isconfirmed`.
- Pine Script v6, `overlay=true`, max boxes/lines/labels 500, old drawings cleaned up.

Reference implementation: `TradingView/XAU_Liquidity_Sweep_Scalper.pine`.

## Multi-strategy combined indicator (`TradingView/MultiStrategy_1H_Signals.pine`)
User will send 10-15 strategy prompts. Build ONE combined Pine v6 indicator:
- Chart timeframe: **1H**. Map each strategy's HTF/LTF to 1H (e.g. HTF = 4H/D, entry on 1H).
- Any strategy that gives a setup -> trade immediately (no waiting for others).
- User later asked for more signals: every setup is taken (`allowMulti` = true, several trades can be open); opposite signal closes the opposite trades. A BUY and a SELL setup on the same candle = conflict, take neither.
- Chart visuals ONLY: small "BUY n @ price" / "SELL n @ price" and "Buy Exit / Sell Exit price reason ±R" text on the candle wick (sells/buy-exits above the high, buys/sell-exits below the low), plus tiny markers. No zones, boxes, lines, LIQ or dashboard. This overrides the trailing-line visual above.
- Keep candles fully visible: small text, placed above/below bars.
- Exit labels show R and % ("+1.9R +1.9%"): account % = R x `riskPct` (default 1%), or price-move % via `pctMode`.
- Labels within `lblGap` (4) candles of the previous one are lifted above/below it by `lblStep` x ATR (max 3 levels) so they do not overlap.
- Pine keeps max 500 labels: price labels only for the last `lblDays` (120) days; older signals use plotshape with short text (B1/S1/X) so full history shows.
- Defaults are tuned by backtest on FX:XAGUSD and FX:XAUUSD 1H with spread cost (S1: Model D only, D + 4H trend filter, SL buffer 1.2 ATR, trailing OFF, liquidity target / 3R fallback). Before changing defaults, re-test on both symbols and report results honestly in R, including losing periods.
- The user's chart feed is FX:XAGUSD (FXCM); times on their chart are IST.
- `safeMode` input (default off): 1 trade per direction + fixed `safeRR` (2R) target; lower DD, positive on silver in every tested period, about breakeven/negative on gold.
- Alerts: buy, sell, exit (+ per-strategy if cheap).

## Replies
User writes in Hinglish; answer in Hinglish.
