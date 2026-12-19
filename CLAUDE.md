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

## Multi-strategy combined indicator (requested next)
User will send 10-15 strategy prompts. Build ONE combined Pine v6 indicator:
- Chart timeframe: **1H**. Map each strategy's HTF/LTF to 1H (e.g. HTF = 4H/D, entry on 1H).
- Any strategy that gives a setup -> trade immediately (no waiting for others).
- One trade at a time: same-direction signal while in a trade is ignored; opposite signal = exit + reverse.
- Chart visuals ONLY: small-font BUY / SELL (with strategy number, e.g. "B3") and small EXIT mark. No zones, boxes, lines, LIQ, dashboard or labels covering candles. This overrides the trailing-line visual above (trailing still used internally for exits).
- Keep candles fully visible: tiny text, placed above/below bars.
- Alerts: buy, sell, exit (+ per-strategy if cheap).

## Replies
User writes in Hinglish; answer in Hinglish.
