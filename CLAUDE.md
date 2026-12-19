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

## Replies
User writes in Hinglish; answer in Hinglish.
