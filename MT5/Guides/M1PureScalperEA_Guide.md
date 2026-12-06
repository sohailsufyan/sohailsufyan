# M1PureScalperEA — 1-Minute Pure Scalping EA (4 A+ triggers, OR logic)

> Educational / Strategy Tester use only. Not financial advice.

## Install
1. Copy `Experts/M1PureScalperEA.mq5` to `MQL5/Experts/`, open it in MetaEditor, press **F7**.
2. Attach to an **M1** chart (signals always use M1 data). Tester: *Every tick based on real ticks*.
3. On a live/demo chart the EA switches the chart to **M1** by itself (`InpAutoSwitchToM1`).
4. Killzones are in **GMT** (London 07-10, NY 12-15). Live/demo detects the broker GMT offset automatically. In the **Strategy Tester** set `InpServerGMTOffset` yourself (most brokers: 2 in winter, 3 in summer).
5. Presets in `Presets/M1Scalper/`: `0_All_Setups` plus one file per trigger (`1_..4_..Only`) for testing each setup separately (Tester -> Inputs -> Load).

## Any symbol (`InpAutoScale=true`)
All point-based distances are converted to fractions of M1 ATR, so the same settings work on Gold (2 or 3 digits), FX, indices, crypto and silver:
min SL 0.5 ATR, max SL 4 ATR, slippage 0.15 ATR, BE buffer 0.1 ATR, equal-highs tolerance 0.1 ATR, buffers 0.05 ATR.
Set `InpAutoScale=false` to use the manual point inputs instead.

## Auto spread limit (`InpAutoSpread=true`)
| Symbol | Max spread |
|---|---|
| Gold (XAU/GOLD) | 0.35 price units |
| Silver (XAG) | 0.035 |
| Forex | 1.5 pips |
| Crypto (BTC, ETH, ...) | 35% of M1 ATR (`InpCryptoSpreadATR`); killzone filter skipped (`InpCrypto24x7`) |
| Indices / others | 20% of M1 ATR (`InpOtherSpreadATR`) |
Set `InpAutoSpread=false` to use the manual `InpMaxSpreadPoints`.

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
- At `InpBE_R` (0.8R) SL moves to entry + `InpBECommissionPoints`. After that it trails every tick behind the last M1 candle low/high, 0.8x ATR (default; 0.5 = very tight), or the tighter of the two. If a fill slips more than `InpMaxSlippagePoints`, the trade is closed immediately (`InpCloseOnExcessSlip=true`).
- TP = `InpTargetRR` (default 1:2). Killzone filter, cooldown, one trade at a time, daily trade cap, optional time-stop.

## No-SL smart trailing + recovery hedge (`InpHedgeMode=true`, default)
Needs a **hedging** account.
- The signal trade opens with **no SL and no TP**, at `InpBaseLot`.
- If it moves `InpBE_R` x zone width into profit, SL goes to break-even and the micro trail takes over. No hedge is needed.
- Hedge lot size: with `InpSmartHedgeLot=true` (default), each hedge is sized so the whole basket reaches its target `InpRecoveryExitWidth` zone widths beyond the zone edge. Lots grow about 1.7x per level with the default 2.0.
- If price goes against it by one zone width (the signal's structural SL distance, at least `InpHedgeStepATR` x ATR), an opposite hedge opens with lot = previous x `InpHedgeLotMultiplier` (or `InpHedgeFixedLot`). If price comes back to the entry, a same-side order opens, and so on (zone recovery).
- The whole basket closes once net profit reaches the target (`InpBasketTargetMoney`, or auto = base lot over `InpBasketTargetR` zone widths). It keeps riding until `InpBasketGivebackPct` of the peak profit is given back.
- Caps: `InpMaxHedgeLevels` (0 = unlimited), `InpMaxTotalLots`, and `InpBasketMaxLossPct` as an emergency equity stop (0 = off).
- New signals only open when no basket is running. There is no daily trade limit (`InpMaxTradesPerDay=0`).
- **Risk:** with no SL, a long one-way move keeps adding bigger hedges. Loss can grow very large. Test on demo and the Strategy Tester only.

## Smart profit booking
- **Partial book** (`InpUsePartialBook`): when a single trade reaches break-even, `InpPartialBookPct` (50%) of its lot is closed in profit. The rest rides on BE + trail. The lot must be at least 2x the minimum lot (for example `InpBaseLot=0.02`).
- **Pair exit** (`InpUsePairClose`): inside a hedged basket, the biggest winner and the biggest loser close together as soon as winner + loser >= minimum net profit (auto = 25% of the basket target).
- **Partial pair** (`InpUsePartialPair`): if the winner can't cover the whole loser, the winner closes and pays for only a PART of the loser's lot. The loss is cut step by step.
- **Group exit**: the whole basket still closes at the net target with the giveback trail, or at the emergency `InpBasketMaxLossPct`.
- `InpPairMinWinnerMult` (2x) stops the EA from pairing tiny profits on every tick.

---

## Setup #5 — Strategy #25 "Mulham 1-Candle" (Fresh BOS + Engulfed Candle)

| Step | Logic in EA |
|---|---|
| 1. Fresh BOS (HTF, default M15) | HTF candle **body closes** through the latest swing high/low; 1–3 clean closes beyond it; price has never closed back through the level. |
| 2. Engulfed candle POI | Inside the impulse leg, a strong pro-trend candle (body ≥ 0.6× HTF ATR) engulfs 1–3 small opposite candles. Their High/Low = the zone (drawn as a rectangle). |
| 3. First tap only | Zone must be untouched since it formed. First tap marks it **TAPPED**; valid for `InpS5TapValidMins`. Used once, then deleted. An M1 close through the far side kills the zone. |
| 4. LTF trigger (M1) | **MSS**: first M1 body close through the latest counter swing, **or** **engulfing** M1 candle rejecting the zone. |
| Risk | SL beyond zone extreme + buffer; TP = `InpS5TargetRR` (3.0) in SL/TP mode; BE + trail handled by the normal smart management. Comment `Strat_25_Mulham_1Candle`. |

Preset: `M1Scalper_5_1Candle_BOS_Only.set`. Use M15 zones on an M1 chart (H1 zones for M5).

## Instant entry / no position limit

- `InpCooldownMinutes = 0`, `InpMaxPositions = 0` (no limit), `InpOneTradeAtATime = false`.
- Hedge mode: once a trade is **locked in profit** (SL moved to/through entry), it leaves the recovery basket and a **new setup can open immediately**. Only one *unlocked* (at-risk) basket exists at a time, so recovery math stays correct.

## Max Drawdown Guard

| Input | Meaning |
|---|---|
| `InpMaxDDPct` (30) | If equity falls X% below its peak → close all EA trades on this chart and stop new entries. 0 = off. |
| `InpMaxDDMoney` (0) | Same, in account currency. Whichever hits first. |
| `InpDDResumeNextDay` (true) | Resume next day with a fresh peak; false = stay stopped until the EA is reloaded. |

HUD shows current DD, limit, peak equity and `<<< STOPPED >>>` when triggered.
