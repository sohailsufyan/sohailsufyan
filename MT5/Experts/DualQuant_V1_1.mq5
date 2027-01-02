//+------------------------------------------------------------------+
//|                            DualQuant_V1_1.mq5                   |
//|   v18.24 Fix Build (on top of v18.23)                            |
//|   FIX1 PANIC regime = ATR spike ratio (was inverted on gold)     |
//|   FIX2 Prune / Cross-Rescue never break an active 1:1 lock       |
//|   FIX3 Freeze lock exempt from gross-lot cap (it cuts risk)      |
//|   FIX4 Peak-DD halt: daily reset option + RESET HALT button      |
//|   FIX5 Auto lot = real risk % using ATR SL distance + tick value |
//|   v18.25: spread filter removed (no max-spread input)            |
//|   v18.26: ATR-adaptive recovery step, trail arm and Kalman buffer|
//|   v18.27: Order Flow suite: footprint, tick volume profile,      |
//|           liquidity heatmap (Binance / DOM), big-trade bubbles,  |
//|           estimated stop-liquidity (BSL/SSL) map                 |
//|   v18.28: News & Macro: calendar blackout + US data (IST), Fed,  |
//|           DXY, BTC futures                                       |
//|           (funding, OI, L/S, taker), whales, Fear & Greed        |
//|   v18.29: Scalp fixes: smart cut on trend flip (no hedge/DCA     |
//|           into a reversal), spread-cost entry guard, stricter    |
//|           M1 pullback (M5 aligned, not stretched from EMA21)     |
//|   v18.30: Bug fixes: relock guard no longer re-freezes at once,  |
//|           DXY retry, Friday no-new-risk window, one entry per    |
//|           bar, no scalp against a flipped trend, struct ternary, |
//|           halt-close retry throttle                              |
//|   v18.31: NEVER closes in loss: smart cut removed, DD halt now   |
//|           locks 1:1 (no close), cross-rescue off. Only profit    |
//|           exits, net-positive harvest/prune, or manual CLOSE ALL |
//|   v18.32: widening DCA grid (1.0/1.3/1.7/2.2/2.8 x step), DCA    |
//|           waits for exhaustion (M5 wick / RSI / flow), staged    |
//|           2-step unlock of the 1:1 lock, setup learning saved    |
//|   v18.33: Scalp BRK_BOOM: level -> breakout -> sustain -> boom   |
//|           candle -> entry on 50% pullback; failed breakout never |
//|           gets DCA (hedge only); M1 pullback only in trend       |
//|   v18.34: Strong swing runner: loose 3xATR trail, 50% giveback   |
//|   v18.35: Smart martingale DCA + trend-only profit exits         |
//|   v18.36: trail peak survives restart, marti x on DCA status     |
//|   v18.37: never miss a trend: re-entry, missed-move catcher,     |
//|           runner pyramiding, scalps follow the swing runner,    |
//|           easier swing in strong trend, missed-move report      |
//|   v18.38: built-in Trading Mode (DUAL / SCALP ONLY / SWING ONLY) |
//|           + v18.37 review fixes                                 |
//|   v18.39: runner partial profit, weak setups auto-off,          |
//|           compounding base lot                                  |
//|   v18.40: partial works on small lots, partial profit counted   |
//|           in setup stats, probe day kept across restarts        |
//|   v18.41: all former fixed settings are now inputs (8-15)       |
//|   v18.42: SMC setup pack (10 setups), every setup can trade,     |
//|           high probability lot (many setups agree), session /    |
//|           regime learning, trail self-tune, day profit lock      |
//|   v18.43: D1/3D/W1 bias (trade only with it), swing needs H1+H4, |
//|           no spread condition, profit pays oldest losing leg,    |
//|           trend room (ADR + liquidity) tunes trail / partial,    |
//|           liquidity partial, session scaling, equity guard,      |
//|           phone alerts                                           |
//|   v18.44: no entry blocks / no lot or DD limits, DCA only in a   |
//|           clear trend (HMM TREND + 7 of 10 TFs), else hedge      |
//|   v18.45: basket slots: a hedged / locked basket is parked and   |
//|           keeps its own DCA, hedge, harvest, lock and trail;     |
//|           new signals open in a free slot (magic + 2k), so new   |
//|           trades never stop. Only 9 main inputs, rest built in.  |
//|           Profit of closed baskets (50%) pays parked losers (pair |
//|           close keeps the lock even); account loss >= 25% -> a    |
//|           losing basket locks 1:1 instead of adding legs.         |
//|           High probability: lot x and extra legs are inputs; the  |
//|           HP trade adds legs on 0.5 ATR steps, no partials; exit  |
//|           = price trail 2 ATR (3 in a trend, 1 after an opposite  |
//|           HP signal), profit only. HP signal adds the HP lot to a |
//|           same-side basket in profit; with a losing, hedged or    |
//|           opposite basket the HP trade opens in a new slot.       |
//|           DCA (one-sided basket, any leg) runs until the latest   |
//|           HP signal since the basket opened is against it, then   |
//|           hedge; an HP signal its way turns DCA back on.          |
//|           Faster unlock: step 1 on an M5 turn (M1 too when HMM is |
//|           TREND), step 2 on M5 (was M15); a fresh HP signal the   |
//|           other way banks the whole winning side at once.         |
//|           HP probability: each closed HP trade (win = profit with |
//|           no DCA/hedge/lock) updates a learned chance per engine  |
//|           and trend/range; after 10 HP trades the HP lot follows  |
//|           it (2x at 45% or less, full lot at 75% or more).        |
//|           HP split entry: 60% at once, 40% on a 0.3 ATR pullback  |
//|           or at market after 5 min.                               |
//|           Intermarket vote: gold DXY (else EURUSD), BTC ETHUSD    |
//|           (else Nasdaq); joins a side that already has a setup.   |
//|           Fixes: freeze-lock legs and DCA grid count only entry + |
//|           DCA/hedge/lock legs (not HP legs, rest leg, adds, split |
//|           pieces); no profit-pays-loser / prune on a one-sided HP |
//|           basket before its first DCA/hedge; bank keeps a debt    |
//|           while a pair close is half done; no HP rest leg after   |
//|           an opposite HP signal. Panel header shows SIDE: BOTH /  |
//|           BUY ONLY / SELL ONLY (BOTH is the default).             |
//|           Inputs: new Max DD % (account lock, default 25, 0 off); |
//|           Compounding (off) and Trend Trail % (50) now built in.  |
//|   v18.47: HP lot is a fixed lot input (default 5, 0 = HP off),    |
//|           not base lot x N; HP legs default 5 (each half the HP   |
//|           lot). The HP chance (P%) is shown on the panel only.    |
//|           Scalp / Swing Min Profit inputs removed: trail arm,     |
//|           scalp->swing promotion and pyramid gate follow ATR x    |
//|           lots (min 2x spread). 9 main inputs.                    |
//|           Lock recovery (built in): AVERAGE - unwound basket gets |
//|           up to 3 legs the way the market turned, relock pulled   |
//|           in so the worst case never grows; FAST - while a basket |
//|           is locked, one base-lot trend trade in a free slot, all |
//|           its profit pays locked losers, locks at 1 step, not at  |
//|           Max DD.                                                 |
//|   v18.48: built-in strategies: SQZ_BRK (M15 squeeze breakout      |
//|           vote, only when nothing votes against), structure trail |
//|           (trend ride exit behind the last swing, close on a      |
//|           break), VWAP_RV (range reversion at                     |
//|           VWAP +/- 2 SD when nothing else votes), DCA step wider  |
//|           in volatility spikes and crypto weekends.               |
//|           News engine: 1-second calendar reader (USD data         |
//|           surprise -> vote, DCA against held) and a tick          |
//|           price-shock detector (3 s move -> DCA against held,     |
//|           votes after a 5 s hold). DCA paused / held / widened    |
//|           -> lock still at the normal grid distance.              |
//|   v18.49: DCA trend rule: DCA stops only on a confirmed turn      |
//|           against the basket (H1 + H4 structure, HP signal,       |
//|           confirmed news; with D1/W1/3D on the basket's side both |
//|           are needed) -> hedge; only a confirmation back turns it |
//|           on again. Swing: H1 + H4 structure both its way, entry  |
//|           only at an H1 close (panel side wins). Inputs: DCA Step |
//|           ($) and Lot Increment (11 main inputs). Lock: broker    |
//|           relock stop order, lock peel (net >= 0), unwind on M5 / |
//|           M15 structure, bank pays locked baskets first.          |
//|   v18.50: Bollinger (20, 2) + volatility every minute (closed M1  |
//|           candles), confirmation and learning only: expansion     |
//|           with price on the band settles a setup conflict,        |
//|           squeeze / shrinking bands stop pyramids, win rate per   |
//|           band state on the panel. Scalp fast mode: TICK_MOM vote |
//|           (10 s burst held 2.5 s, M5 structure agrees).           |
//|   v18.51: third engine FAST (panel button, default ON): own slots |
//|           and magic, tick burst / M5 level stop order / re-entry, |
//|           whole basket closed the moment it is in profit after    |
//|           costs, never in loss (loser = scalp recovery and lock). |
//|           Learning tags N, O, 20A-C, 21-27, VWAP, POC: win rate   |
//|           on the panel and in the journal, no vote, no block.     |
//|   v18.52: FAST: own fixed lot input (every FAST trade and DCA),   |
//|           at most 20 FAST trades open (all legs, one lock order   |
//|           kept free per basket) instead of 3 locked baskets; the  |
//|           FAST $ total counts harvest / trims / pair closes, the  |
//|           FAST profit check counts broker swap. 12 main inputs.   |
//|   v18.53: locked FAST baskets do not count in the 20 trades; new   |
//|           input FAST Max DD % (default 15): FAST's own open loss   |
//|           at this % of balance -> no new FAST trade, a losing FAST |
//|           basket locks 1:1. FAST uses at most 20 of the 30 slots,  |
//|           so the scalp engine always has room. 13 main inputs.     |
//|   v18.54: 4 more learning tags: price above / below EMA50 and     |
//|           EMA200 on H1 and H4 (no vote, no block, no new input).  |
//|           Panel fix: MT5 shows 63 characters per label, the rest  |
//|           of a longer line (ACC DD LOCK, Status, Room, macro) was |
//|           cut; it is drawn in a second label now. Another symbol  |
//|           on the same chart starts with its own learning counts.  |
//|   v18.55: Max DD % now stops EVERY engine: no new scalp / swing    |
//|           trade, signal add, HP leg, pyramid, hand-over or DCA     |
//|           while the account loss is at Max DD % (before, only FAST  |
//|           stopped). Open baskets keep hedge, lock, unwind, trail.   |
//|           Martingale input now also limits Lot Increment: a DCA leg |
//|           is never above base lot x this. HP lot default 5 -> 0.01. |
//|   v18.56: New options, all off = as before: Fixed SL, Fixed TP,    |
//|           Breakeven, Trail start (price distance), DCA on / off,   |
//|           Hedge on / off. With a Fixed SL every trade has its own  |
//|           broker SL and the 1:1 lock is not used.                  |
//|   v18.57: Risk maths, all off = as before: lot from risk %, limit  |
//|           for the loss all open trades can still make (with the    |
//|           1-in-1000 M5 jolt from extreme value theory), daily loss |
//|           limit, chance of a big drawdown (Monte Carlo on the      |
//|           account's own hourly results). FAST: off / no re-entry   |
//|   1. Partial Liquidation / Hedge Harvesting (DD Chipping)        |
//|   2. Exact Math-Based Hedge Sizing (No Blind Martingale)         |
//|   3. Anti-Whipsaw Structure Hedge + Choppy Zone Auto-Expansion   |
//|   4. Emergency 1:1 Freeze Lock + Smart Reversal Unwind & Re-Lock |
//|   5. Scalp-to-Swing Cross-Rescue Profit Bank                     |
//|   + 10-TF EMA21 Matrix (M1->3D->W1) & Scalp-to-Swing Promotion   |
//|   + Multi-TF Wick-Range Strong Trend + EMA21 Confluence          |
//|   + Volume Master Suite: CVD, Buy/Sell %, Tick Tape, sPOC, nPOC, |
//|     VWAP, CMF-20, MFI-14, OBV, Stacked Imbalance, L2 DOM         |
//|   + 5 Quant Equations (Kalman, GARCH, HMM, Monte Carlo, Bayes)   |
//|   + SMC/ICT/Playbook/PA + Adaptive Weight Pruning + Auto-Calib   |
//|   + Equity Auto-Throttle + VPS Self-Healing + OnTester()         |
//|   + Spread Guard + Friday Guard + HUD Buttons + CSV Journal      |
//|   + Unlimited Trend Profit Runner (No Fixed SL / No Fixed TP)    |
//+------------------------------------------------------------------+
#property copyright "AI Quant Team"
#property link      "https://www.mql5.com"
#property version   "1.13"
#property description "V.1.1 Dual Quant (scalp + swing) - XAUUSD / BTCUSD"

#include <Trade\Trade.mqh>

//--- Enums ---
enum ENUM_HMM_REGIME
{
   HMM_RANGING = 0,
   HMM_TRENDING = 1,
   HMM_PANIC = 2
};

enum ENUM_TRADE_MODE
{
   TM_DUAL       = 0, // Scalp + Swing (dual)
   TM_SCALP_ONLY = 1, // Pure scalping (no swing, no promotion)
   TM_SWING_ONLY = 2  // Swing only
};

enum ENUM_FAST_MODE
{
   FM_OFF        = 0, // OFF
   FM_NO_REENTRY = 1, // ON, without re-entry trades
   FM_ALL        = 2  // ON, with re-entry trades
};

enum ENUM_RECOVERY_MODE
{
   REC_HYBRID_DCA_HEDGE = 0,
   REC_HEDGE_ONLY       = 1,
   REC_DCA_ONLY         = 2,
   REC_OFF              = 3  // v18.56: no DCA and no hedge
};

//--- Structs ---
struct BasketInfo
{
   int      totalCount;
   int      buyCount;
   int      sellCount;
   double   buyLots;
   double   sellLots;
   double   netPL;
   double   lastLot;
   int      lastDir;
   double   lastOpenPrice;
   double   lastBuyPx;      // v18.43 open price of the newest buy leg
   double   lastSellPx;     // v18.43 open price of the newest sell leg
   datetime lastBuyTime;
   datetime lastSellTime;
   datetime firstOpenTime;
   datetime lastOpenTime;
   double   avgBuyPrice;
   double   avgSellPrice;
};

struct BasketState
{
   ulong    magic;
   string   tag;
   bool     isScalp;
   bool     promotedToSwing;
   bool     trailArmed;
   double   peakProfit;
   double   peakKalmanBuy;
   double   peakKalmanSell;
   double   zoneUpper;
   double   zoneLower;
   int      zoneInitDir;
   bool     pruneArmed;
   double   prunePeakNet;
   datetime lastEntryTime;
   datetime lastCloseTime;
   datetime lastRecoveryTime;
   datetime lastPyramidTime;
   string   entryTag;
   string   statusText;
};

#define TAG_MAX 35   // v18.42: number of tracked setups (v18.48: + SQZ_BRK, VWAP_RV, NEWS_CAL, NEWS_SHK; v18.50: + TICK_MOM)
#define SLOT_MAX 30  // v18.45: baskets per engine (slot k magic = engine magic + 2k)

struct TagStat
{
   string   name;
   int      wins;
   int      losses;
   double   weight;
};

//+------------------------------------------------------------------+
//| INPUT PARAMETERS                                                 |
//+------------------------------------------------------------------+
input group "=== MAIN SETTINGS (everything else is built in) ==="
input ENUM_TRADE_MODE    InpTradeMode            = TM_DUAL; // Trading Mode: Dual / Pure Scalping / Swing Only
const bool               InpEnableScalpEngine    = true  ; // Enable M1 Fast Scalp Engine
const bool               InpEnableSwingEngine    = true  ; // Enable Swing Quant Engine
const ulong              InpMagicScalp           = 182001; // Magic Number: Scalp Engine
const ulong              InpMagicSwing           = 182002; // Magic Number: Swing Engine

input double             InpScalpBaseLot         = 0.01  ; // Scalp Base Lot (0 = Auto Risk)
input double             InpSwingBaseLot         = 0.01  ; // Swing Base Lot (0 = Auto Risk)
input double             InpFastLot              = 0.01  ; // FAST Scalp Lot: fixed lot of every FAST trade (0 = same as Scalp Base Lot)
input ENUM_FAST_MODE     InpFastMode             = FM_ALL; // FAST Scalper: OFF / ON without re-entry / ON with re-entry
input double             InpRiskPct              = 0.0   ; // Risk % per basket: lot is worked out so that a full losing basket costs this % (0 = the fixed lots above)
input double             InpMaxTotalRiskPct      = 0.0   ; // Max Total Risk %: no new trade when all open trades together could still lose this % (0 = off)
const double             InpAutoRiskPct          = 0.50  ; // Auto Lot Risk % (when BaseLot = 0)
const double             InpMaxSingleLot         = 0.0   ; // FIXED (hidden): Hard Max Lot Per Order (0 = no EA cap: broker max per order, bigger lots split)
const double             InpMaxBasketLots        = 0.0   ; // FIXED (hidden): Gross-lot cap per engine basket (0 = unlimited)
const double             InpMaxCombinedLots      = 0.0   ; // FIXED (hidden): Gross-lot cap for both EA engines on this symbol (0 = unlimited)
const bool               InpCompoundLots         = false ; // FIXED (hidden): Compounding off: the base lot stays as set
const double             InpCompoundMaxX         = 3.0   ; // Compounding: max lot multiple (min is 0.5x)
const double             InpCompoundStartBal     = 0.0   ; // Compounding: start balance (0 = balance at first run)

// v18.47: no $ min-profit inputs: the trail arms at an ATR(M15) move on the open lots (scalp 0.5 ATR,
// swing 1 ATR), at least 2x the spread cost (ArmUsd). No TP: the trail closes only in profit.
input double             InpFastMaxDDPct         = 15.0  ; // FAST Max DD %: open loss of FAST trades at this % of balance -> no new FAST trade (0 = off)
input double             InpProfitRetracePct     = 32.0  ; // Trail Retrace % from Peak Profit
const double             InpRunnerPartialPct     = 30.0  ; // Runner partial: book this % of lots once (0 = off, profit only)
const double             InpRunnerPartialAtr     = 2.0   ; // Runner partial at this x ATR from average (swing M15, scalp M5)
const bool               InpTagAutoOff           = true  ; // FIXED (hidden): Switch off a weak setup (1 probe trade per day)
const int                InpTagOffMinTrades      = 30    ; // FIXED (hidden): Weak setup: min trades before judging
const double             InpTagOffWinPct         = 35.0  ; // FIXED (hidden): Weak setup: win rate % below this = off

// v18.56 exits and recovery switches. Distances are price moves from each trade's own entry (gold 15 = $15 move).
input double             InpFixedSL              = 0.0   ; // Fixed SL: price distance from entry, on every trade (0 = off; on = no 1:1 lock)
input double             InpFixedTP              = 0.0   ; // Fixed TP: price distance from entry, on every trade (0 = off)
input double             InpBreakeven            = 0.0   ; // Breakeven: SL moves to entry after this price move in profit (0 = off)
input double             InpTrailStart           = 0.0   ; // Trail Start: price move in profit that starts the trail (0 = auto ATR, -1 = trail off, needs Fixed TP)
input bool               InpUseDCA               = true  ; // DCA ON / OFF
input bool               InpUseHedge             = true  ; // Hedge ON / OFF (OFF without a Fixed SL: the 1:1 lock stays as protection)
const int                InpScalpStepPts         = 220   ; // Scalp MIN Recovery Step (Points); real step = 0.8 x ATR(M15)
const int                InpSwingStepPts         = 450   ; // Swing MIN Recovery Step (Points); real step = 1.6 x ATR(M15)
const double             InpDcaMultiplier        = 1.25  ; // DCA Multiplier (used when Smart Martingale is OFF)
const bool               InpUseSmartMarti        = true  ; // Smart Martingale: DCA lot multiplier from setup strength
const double             InpMartiMinMult         = 1.10  ; // Smart Martingale: multiplier on a weak setup
input double             InpMartiMaxMult         = 1.80  ; // Martingale limit: max DCA leg = base lot x this (Lot Increment 0: multiplier on a strong setup)
input double             InpDcaStepUsd           = 0.0   ; // DCA Step ($): price move to the next DCA leg (e.g. BTC 200, Gold 5; 0 = auto ATR)
input double             InpLotIncrement         = 0.0   ; // Lot Increment: lots added per DCA leg, 1st DCA = base lot, up to the martingale limit (0 = auto multiplier)
const int                InpMartiSlowAfterLegs   = 4     ; // Smart Martingale: halve the extra size from this leg on
const double             InpMartiMaxLegX         = 0.0   ; // FIXED (hidden): Smart Martingale: max one DCA leg = base lot x this (0 = no cap)
const int                InpMaxDcaCount          = 0     ; // Max legs per basket (0 = unlimited)
const bool               InpUseFreezeLock        = true  ; // Emergency 1:1 Freeze Lock + Unwind
input int                InpFreezeTriggerLegs    = 4     ; // Trigger 1:1 Freeze at N Open Legs
input double             InpMaxDDPct             = 25.0  ; // Max DD %: account loss at this % of balance -> no new trades or DCA, a losing basket locks 1:1 (0 = off)

input double             InpMaxDailyDDPct        = 0.0   ; // Daily Loss %: day's loss reaches this % -> no new trade until the next server day (0 = off)
const double             InpMaxPeakDDPct         = 0.0   ; // FIXED (hidden): Peak-equity drawdown halt % (0 = off)
const double             InpThrottleDDPct        = 4.0   ; // FIXED (hidden): Drawdown % to Trigger Auto-Throttle
const bool               InpPeakDDResetDaily     = true  ; // FIXED (hidden): Reset peak equity at each new server day
const bool               InpFridayCloseGuard     = true  ; // Friday Guard: no new entries/DCA late Friday (Gold/FX Only)
const bool               InpFridayProfitClose    = false ; // Friday Guard also closes baskets in profit (off = trend trail only)
const bool               InpStagnationExit       = false ; // Scalp stagnation profit exit in a range (off = trend trail only)

const bool               InpShowHUD              = true  ; // Show On-Chart Quant Dashboard
const bool               InpShowOrderFlow        = true  ; // Footprint + Volume Profile + Liquidity Heatmap
const bool               InpUseBinanceCrypto     = true  ; // Crypto: real order book + trades from Binance (WebRequest)

const bool               InpUseNewsFilter        = true  ; // Pause new entries around high-impact news
const bool               InpUseMacroBias         = true  ; // Block entries against strong Dollar/DXY/Fed/crypto bias

//+------------------------------------------------------------------+
//| ADVANCED SETTINGS (v18.41: all shown as inputs, groups 8-15)    |
//+------------------------------------------------------------------+
// v18.26 ATR adaptation (ATR14 on M15). Step inputs above act as the MINIMUM step.
// v18.27 Order flow settings
#define OF_PB 4000                          // tick-profile price bins
const int    OF_FP_BARS       = 8;          // footprint on last N chart bars
const int    OF_FP_ROWS_MAX   = 14;         // max price rows per footprint bar
const double OF_IMBAL_RATIO   = 3.0;        // diagonal imbalance ratio (green/red text)
const int    OF_PROFILE_BINS  = 60;         // drawn rows of the session profile
const int    OF_HEAT_MAX      = 40;         // max heatmap bands
const int    OF_LIQ_MAX       = 30;         // max estimated liquidity bands
const int    OF_BOOK_SEC      = 4;          // order book refresh (seconds)
const double OF_BIG_TRADE_X   = 20.0;       // big trade = this x average trade size
const int    OF_BUBBLES_MAX   = 60;
const string OF_HOST1         = "https://data-api.binance.vision";
const string OF_HOST2         = "https://api.binance.com";

// v18.28 News & macro settings
#define MX_LIST_MAX 8
const int    MX_NEWS_BEFORE_MIN    = 15;     // blackout minutes before a high-impact event
const int    MX_NEWS_AFTER_MIN     = 15;     // blackout minutes after
const double MX_BIAS_BLOCK         = 0.50;   // FIXED (hidden): block entries when bias against trade >= this
const bool   MX_POPUP_ALERTS       = true;   // MT5 alert window for big news
const bool   MX_PUSH_ALERTS        = true;   // phone push (if MetaQuotes ID is set)
const string MX_FAPI               = "https://fapi.binance.com";

const double ATR_STEP_MULT_SCALP  = 0.80;  // Recovery step = 0.80 x ATR (scalp)
const double ATR_STEP_MULT_SWING  = 1.60;  // Recovery step = 1.60 x ATR (swing)
const double ATR_ARM_MULT_SCALP   = 0.50;  // Trail arms at 0.50 x ATR move on open lots (scalp)
const double ATR_ARM_MULT_SWING   = 1.00;  // Trail arms at 1.00 x ATR move on open lots (swing)
const double ATR_RIDE_MULT_SCALP  = 0.30;  // Kalman flip buffer = 0.30 x ATR (scalp)
const double ATR_RIDE_MULT_SWING  = 0.45;  // Kalman flip buffer = 0.45 x ATR (swing)
// v18.29 Scalp fixes
const int    SCALP_CUT_FLIP_COUNT   = 6;     // FIXED (hidden): no scalp entry when >= this many of 10 TFs are against it
const double SCALP_SPREAD_MAX_SHARE = 0.0;   // FIXED (hidden): skip scalp if spread cost > this share of scalp min profit (0 = off)
const double SCALP_PULL_MAX_ATR     = 1.20;  // M1 pullback: close must be within 1.2 x ATR(M1) of EMA21
// v18.32 recovery upgrades
const double STEP_GROW_LIN          = 0.30;  // step x (1 + 0.30(n-1) + 0.05(n-1)(n-2)): 1.0,1.3,1.7,2.2,2.8
const double STEP_GROW_QUAD         = 0.05;
const double DCA_FORCE_STEP_MULT    = 2.00;  // DCA without exhaustion only after 2 x step against
const double DCA_RSI_LOW            = 30.0;  // M5 RSI exhaustion for a buy DCA
const double DCA_RSI_HIGH           = 70.0;  // M5 RSI exhaustion for a sell DCA
const double DCA_FLOW_PCT           = 58.0;  // 2-min buy% (sell% for sells) that shows the turn
const double UNWIND_STAGE1_FRAC     = 0.50;  // staged unlock: bank this share of the winning side first
// v18.37 Trend capture (re-entry, missed-move catcher, runner pyramiding)
const int    RE_SWING_MIN         = 240;   // swing re-entry window after a profitable close (min)
const int    RE_SCALP_MIN         = 30;    // scalp re-entry window after a profitable close (min)
const double MISS_MOVE_ATR        = 2.0;   // missed move = 2 x ATR(M15) within MISS_BARS M5 bars
const int    MISS_BARS            = 12;    // M5 bars looked back (1 hour)
const int    MISS_WINDOW_MIN      = 60;    // catcher stays armed this long
const int    MISS_MIN_MTF         = 7;     // catcher needs this many of 10 TFs in direction
const int    SW_PYR_MAX           = 3;     // strong runner: max pyramid adds
const double SW_PYR_STEP_ATR      = 1.0;   // add only after price moved 1 x ATR(M15) beyond the last leg
const double SW_PYR_CUSHION_ATR   = 1.0;   // new average must stay 1 x ATR(M15) inside profit
const double SIG_ADD_CUSHION_ATR  = 0.5;   // signal add: new average must stay this x ATR(M15) inside profit
const double SW_PYR_LOT_FRAC      = 0.50;  // pyramid lot = base lot x this
const double SW_TREND_BAYES_EASE  = 0.07;  // strong trend: swing Bayes threshold lowered by this (min 0.50)

// v18.34 Strong swing runner (loose trail, profit only)
const double SW_STRONG_BAYES      = 0.75;  // Bayes score at entry that marks a strong swing
const int    SW_STRONG_MTF        = 8;     // or HMM trending + this many of 10 TFs in direction
const double SW_RUN_ATR_MULT      = 3.0;   // chandelier trail = peak price -/+ 3 x ATR(M15)
const double SW_RUN_GIVEBACK      = 50.0;  // % of peak profit given back before exit
const double SW_RUN_FLIP_GIVEBACK = 25.0;  // % give-back once M15 + H1 both close against EMA21

// v18.33 Breakout -> Sustain -> Boom candle scalp (BRK_BOOM)
const int    BB_RANGE_BARS          = 16;    // M5 bars that form the consolidation range
const double BB_RANGE_MAX_ATR       = 1.50;  // range is "tight" when height <= this x ATR(M15)
const double BB_BREAK_ATR           = 0.10;  // breakout close beyond the level by this x ATR(M5)
const double BB_BREAK_BODY          = 0.60;  // breakout candle body >= 60% of its range
const double BB_BREAK_RVOL          = 1.30;  // breakout candle volume >= 1.3 x average
const double BB_BOOM_RANGE_X        = 1.50;  // boom candle range >= 1.5 x average M1 range
const double BB_BOOM_BODY           = 0.70;  // boom candle body >= 70% of its range
const double BB_BOOM_VOL_X          = 1.50;  // boom candle volume >= 1.5 x average
const double BB_PULLBACK            = 0.50;  // entry at 50% of the boom candle
const int    BB_EXPIRY_BARS         = 5;     // M1 bars to wait for that pullback
const bool               InpAutoCalibrateAsset   = true  ; // Auto-Calibrate Gold / Crypto / FX
const bool               InpSwapFreeMode         = true  ; // Ignore Broker Swap in Net P/L
const bool               InpDrawSignalArrows     = true  ; // Draw Buy/Sell Signal Arrows
const bool               InpLogCsvJournal        = true  ; // Log Closed Trades to CSV Journal
const double             InpTightFlipRetracePct  = 12.0  ; // Tight Profit-Only SL % on Trend Flip
const int                InpKalmanRidePts        = 180   ; // Kalman Pullback Buffer (Points)
const bool               InpUseSpikeAndStag      = true  ; // M1 Spike Lock + Stagnation Profit Exit
const int                InpStagnationSec        = 420   ; // Scalp Stagnation Exit Time (Sec)
const bool               InpPromoteScalpToSwg    = true  ; // Promote Sustained Scalp -> Swing Ride
const bool               InpScalpPlusSwingDual   = true  ; // Open Companion Swing on Strong Sustain

const bool               InpUseTrendPyramiding   = true  ; // Safe Trend Pyramiding on Strong Runners
const int                InpMaxPyramidAdds       = 2     ; // Max Pyramid Adds per Runner
const double             InpHedgeMultiplier      = 1.50  ; // Fallback Hedge Multiplier
const bool               InpSpreadAdaptiveRec    = true  ; // Spread-Adaptive Recovery Step
const bool               InpUsePartialPrune      = true  ; // Dynamic Partial DD Pruning
const bool               InpUseHedgeHarvest      = true  ; // 1. Partial Liquidation / Hedge Harvesting
const double             InpHarvestMinProfitUsd  = 6.0   ; // Min Winning Leg ($) to Trigger Harvest
const double             InpHarvestKeepPct       = 25.0  ; // Guaranteed Net Profit % Kept per Harvest
const int                InpHarvestCooldownSec   = 0     ; // Wait (sec) between partial harvests (0 = no wait)
const bool               InpUseMathHedgeSize     = true  ; // 2. Exact Math-Based Hedge Sizing
const double             InpMathTargetAtrMult    = 1.50  ; // Target Recovery Distance (x M15 ATR)
const double             InpMathNetProfitUsd     = 5.0   ; // Target Net Profit ($) for Math Sizing
const double             InpMathMaxMultCap       = 2.20  ; // Safety Max Multiplier Cap Over Base Lot
const bool               InpUseStructHedge       = true  ; // 3. Anti-Whipsaw Structure Hedge Filter
const bool               InpUseChopZoneExpand    = true  ; // Dynamic Zone Expansion in Choppy Regime
const double             InpChopZoneExpandMult   = 1.45  ; // Zone Width Expansion Mult in Chop
const double             InpFreezeTriggerDDPct   = 0.0   ; // FIXED (hidden): OR Trigger Freeze at Basket DD % Equity (0 = off, legs trigger only)
const double             InpUnwindMinProfitUsd   = 10.0  ; // Min Profit ($) on Win Side to Unwind
const double             InpUnwindRelockAtrMult  = 0.85  ; // Protective Re-Lock Distance (x M15 ATR)
const bool               InpUseCrossRescue       = false ; // 5. Scalp-to-Swing Cross-Rescue Bank
const double             InpCrossRescuePct       = 50.0  ; // % of Closed Scalp Profit to Rescue Bank
const double             InpCrossRescueMinUsd    = 5.0   ; // Min Rescue Bank ($) to Trim Swing Loser
const bool               InpUseEma21Scalp        = true  ; // Enable EMA21 Near + Structure Scalping
const double             InpEma21TouchAtrMult    = 0.45  ; // Max Distance to EMA21 (x ATR)
const bool               InpUseWickRangeTrend    = true  ; // Enable Wick Rejection -> Range Trend
const double             InpMinWickRatioPct      = 38.0  ; // Min Dominant Wick % of Candle Range
const double             InpMaxOppWickPct        = 28.0  ; // Max Opposite Wick % of Candle Range
const bool               InpUseVolumeSuite       = true  ; // Enable CVD, Buy/Sell %, sPOC, nPOC, CMF/MFI
const bool               InpUseTickTapeFilter    = true  ; // FIXED (hidden): Enable Live 60-Tick Tape Pressure Filter
const bool               InpVwapScalpFilter      = true  ; // FIXED (hidden): Enable VWAP Alignment Filter for M1 Scalp
const bool               InpUseDomOrderbook      = true  ; // Enable Broker L2 DOM Liquidity Walls
const double             InpMinRvolThreshold     = 1.05  ; // Min Relative Volume (RVOL) Confirmation
const bool               InpDrawPocLines         = true  ; // Draw Session POC & Prev Day nPOC Lines
const double             InpSwingBayesThreshold  = 0.62  ; // Min Bayesian Score for Swing Entry (0-1)
const double             InpMcMinWinProb         = 0.52  ; // Min Monte Carlo Win Probability (0-1)
const bool               InpUseSmcObFvg          = true  ; // Enable Order Block + FVG + BPR
const bool               InpUseCrtTrap           = true  ; // Enable CRT / C2-C3 / Stop-Hunt Traps
const bool               InpUseClassicPA         = true  ; // Enable Pinbar, Engulfing, DT/DB
const bool               InpUseTrendline3rd      = true  ; // Enable Trendline 3rd Touch (TL3)
const bool               InpUseTrendlineBreak    = true  ; // Enable Trendline Breakout (TLB)
const bool               InpUseAdaptiveWeights   = true  ; // Self-Learning Adaptive Tag Weight Pruning
const double             InpMinFreeMarginPct     = 35.0  ; // Multi-Chart Free Margin Floor (%)
const bool               InpUseEquityThrottle    = false ; // FIXED (hidden): Auto-Throttle Lots & Grade-B on DD (default off)
const int                InpFridayGuardHourUTC   = 20    ; // Friday Guard Start Hour (UTC)
const bool               InpPersistStateGV       = true  ; // VPS Restart Self-Healing (GlobalVars)
const double             InpPanicAtrRatio        = 1.80  ; // PANIC if ATR14(M15) > this x ATR100(M15)
const double             InpAutoSLAtrMult        = 1.50  ; // Auto lot: assumed SL = this x ATR14(M15)

// v18.42 SMC setup pack: every setup enters with NO SL and NO TP (normal trail / recovery manage it)
const bool   InpUseSmcPack        = true;  // SMC pack master switch
const bool   InpSmcSwpPoi         = true;  // SWP_POI: H1+M15 aligned, M15 OB/FVG tap + M5 CISD (swing)
const bool   InpSmcSesSweep       = true;  // SES_SWP: killzone sweep of Asian/London range + CISD (scalp)
const bool   InpSmcSilverBullet   = true;  // SLV_BLT: PDH/PDL sweep -> M1 CISD -> M1 FVG tap (scalp)
const bool   InpSmcNyOrb          = true;  // NY_ORB: NY 9:30 first M15 range, breakout + retest (scalp)
const bool   InpSmcLdnOrb         = true;  // LDN_ORB: London open first M15 range, breakout + retest (scalp)
const bool   InpSmcOte            = true;  // OTE_FIB: 0.618-0.786 retrace + engulfing/wick (swing)
const bool   InpSmcEqTrap         = true;  // EQL_EQH: equal lows/highs swept into an FVG (scalp)
const bool   InpSmcH1Crt          = true;  // H1C3: H1 3-candle range sweep + M5 CISD (swing)
const bool   InpSmcIfvg           = true;  // IFVG_M1: M15 OB/FVG tap + M1 inversion FVG (scalp)
const bool   InpSmcNewsCont       = true;  // NEWS_CONT: news spike, then first M1 pullback (scalp)
const bool   InpSmcNeedHtfAlign   = true;  // SWP_POI needs H1 and M15 structure in trade direction
const bool   InpSmcSesNeedH1      = false; // SES_SWP needs H1 structure in trade direction
const bool   InpSmcUsePD          = true;  // Buy only in discount, sell only in premium (M15 60-bar range)
const int    InpSmcMinScore       = 2;     // Reversal score needed 0-4 (V-recovery, CISD, double sweep, volume)
const int    InpSmcFractal        = 2;     // Swing point = N bars on each side
const int    InpSmcPoiBars        = 40;    // M15 bars searched for OB + FVG
const int    InpSmcObMaxAge       = 40;    // M15 OB older than this many bars is stale
const double InpSmcFvgMinAtr      = 0.05;  // Min FVG size x ATR
const int    InpSmcMaxPerSession  = 2;     // FIXED (hidden): Max trades per SMC setup per session (0 = no cap)
const int    InpKillzoneMin       = 180;   // Killzone length (min): from London open / from 1h before NY open
const int    InpOrbWindowMin      = 180;   // ORB setup active this long after the open (min)
const double InpOrbBodyAtr        = 1.3;   // ORB breakout M5 body >= this x ATR(M5)
const double InpOteMinLegAtr      = 2.0;   // OTE impulse leg >= this x ATR(M15)
const double InpEqTolAtr          = 0.10;  // Equal highs/lows tolerance x ATR(M15)
const int    InpNewsContWinMin    = 90;    // NEWS_CONT window after the release (min)
const double InpNewsSpikeAtr      = 1.5;   // News spike: first 15 min move >= this x ATR(M15)

const int    InpHighProbMinSetups  = 3;    // High probability = this many setups agree on one direction
input double InpHighProbLot        = 0.01; // High probability: fixed lot of an HP trade (0 = HP off)
input int    InpHighProbLegs       = 5;    // High probability: extra legs added while the trade runs in profit (0 = off)
const double HP_ADD_LOT_FRAC       = 0.50; // v18.45: each extra leg = half the high-probability lot
const double HP_ADD_STEP_ATR       = 0.50; // next leg only after a fresh 0.5 ATR extension (scalp ATR M5, swing ATR M15)
const double HP_TRAIL_ATR          = 2.0;  // v18.45 HP exit: price comes back this x ATR from its best -> close (profit only)
const double HP_TRAIL_TREND_ATR    = 3.0;  // while the trend rides (looser)
const double HP_TRAIL_FLIP_ATR     = 1.0;  // after an opposite high-probability signal (tight)
const bool   InpHighProbNoOpp      = true; // High probability only when no setup points the other way
const bool   InpLrnSession         = true; // Learn each setup's win rate per session (Asia / London / NY)
const bool   InpLrnRegime          = true; // Learn each setup's win rate per regime (trend / range)
const int    InpLrnMinTrades       = 15;   // Learning: min trades in that session/regime before judging
const double InpLrnOffWinPct       = 35.0; // FIXED (hidden): Learning: win rate % below this = setup off there
const double InpLrnHalfLotWinPct   = 45.0; // Learning: win rate % below this = half lot there
const bool   InpTrailSelfTune      = true; // Trail self-tune: trail % adapts to what price did after exits
const double InpTrailTuneMin       = 20.0; // Trail self-tune: min trail %
const double InpTrailTuneMax       = 45.0; // Trail self-tune: max trail %
const bool   InpSignalAddWinner    = true; // Same-side signal while the basket is protected in profit: add one leg (base lot, no 5x)
const bool   InpPromoHandover      = true; // Promoted scalp: book it, same lots continue as a swing runner (scalp engine free again)
const bool   InpNoEntryBlocks      = true; // FIXED (hidden): No entry filters: only the setups / votes decide (false = old filters: panic, Friday, news/macro, MTF, VWAP, tape, flow, walls, RVOL, H1+H4, ADR, learning off, vs runner)
const double InpDailyProfitLockPct = 0.0;  // Day profit lock: no new entries after +X% trading profit today (0 = off, default)
const double InpTesterGmtOffsetH   = 2.0;  // Strategy Tester only, FALLBACK: used only if auto-detect fails (winter GMT offset, hours)
const bool   InpTesterUsDstShift   = true; // Strategy Tester only, FALLBACK: +1h while US summer time

const int    InpMaxSpreadPts       = 0;     // FIXED (hidden): Emergency spread cap in points (0 = off: no spread condition)
const bool   InpUseHtfBias         = false;  // D1/3D/W1 bias filter (default off: the panel BUY ONLY / SELL ONLY / BOTH buttons decide)
const int    InpBiasMinAgree       = 2;     // Bias = this many of D1, 3D, W1 on one side (2 or 3)
const bool   InpBiasUseStructure   = true;  // D1 / W1 structure against its EMA21 side = that TF counts as neutral
const bool   InpBiasNoDcaAgainst   = true;  // Basket against the bias: no DCA (hedge / lock only)
const int    InpScalpWaitSec       = 0;     // Scalp wait after a close (sec, 0 = no wait)
const int    InpSwingWaitSec       = 0;     // Swing wait after a close (sec, 0 = no wait; was 60)
const bool   InpSwingOnePerM15     = false; // Only one swing entry per M15 candle (false = no limit)
const bool   InpTrendLooseTrail    = true;  // Trending market: loose trail, tight only when the trend flips
const double InpTrendTrailPct      = 50.0;  // FIXED (hidden): Trending market: trail gives back at least this % of the peak profit (self-tuned 30..85)
const int    InpTrendMinMtf        = 7;     // Trending = HMM TREND and at least this many of 10 TFs on the trade side
const bool   InpTrendNoPartial     = true;  // Trending market: no partial profit (whole runner rides)
const int    InpTrendReleaseMin    = 15;    // Trend ride ends when the trend is gone this many minutes in a row (0 = only a confirmed flip ends it)
const bool   InpTrendConfirmFlip   = true;  // Trending market: tighten only on a confirmed flip (Kalman flip + M15 close against EMA21)
const bool   InpTrendTrailTune     = true;  // Trend trail learns its own give-back % from what price did after trend exits
const bool   InpLrnBias            = true;  // Learn each setup's win rate with the bias / mixed bias / against the bias
const bool   InpScalpOnePerM1      = false; // Only one scalp entry per M1 candle (false = no limit)
const int    InpPyrWaitSec         = 0;     // Wait between two pyramid adds (sec, 0 = no wait; was 180)
const int    InpRunPyrWaitSec      = 0;     // Wait between two strong-runner pyramid adds (sec, 0 = no wait; was 300)
const double InpPyrStepAtr         = 0.5;   // Pyramid add only when price is this x M15 ATR beyond the last open (0 = off)
const int    InpBiasScalpCoolSec   = 0;     // Scalp wait after a close while a bias is set (sec, 0 = no wait)
const double InpBiasReScalpMult    = 2.0;   // Scalp re-entry window x this after a profitable close with the bias
const bool   InpSwingNeedH1H4      = true;  // FIXED (hidden): Swing entry needs H1 and H4 (EMA21) in the trade direction
const bool   InpUseProfitPaysLoser = true;  // Profit of winning legs closes the oldest losing leg (only net plus)
const double InpPplMinNetUsd       = 1.0;   // Profit pays loser: $ that must stay in plus after the close
const bool   InpPplCrossEngine     = true;  // Scalp basket profit may pay the swing's oldest losing leg
const int    InpPplCooldownSec     = 0;     // Profit pays loser: wait between two actions (sec, 0 = no wait)
const bool   InpUseTrendRoom       = true;  // Trend room (ADR + next liquidity) adapts trail and partial
const int    InpAdrDays            = 10;    // Trend room: ADR days
const double InpRoomNoEntryAdrPct  = 90.0;  // FIXED (hidden): No new entry chasing the day's move once this % of ADR is used (0 = off)
const double InpRoomTightAtr       = 0.5;   // Room left below this x ATR(M15) = tight trail
const double InpRoomWideAtr        = 2.0;   // Room left above this x ATR(M15) = loose trail, ATR partial waits
const double InpRoomTrailStep      = 10.0;  // Trail % points changed by the room (tight -, loose +)
const bool   InpLiqPartial         = true;  // Book a partial at the next liquidity level (PDH/PDL, PWH/PWL, H4/D1 swing)
const double InpLiqPartialPct      = 30.0;  // Liquidity partial: % of the open lots (profitable legs only)
const double InpLiqTolAtr          = 0.15;  // Liquidity partial: "at the level" = within this x ATR(M15)
const bool   InpSessionScale       = true;  // Session strength: more scalping in London / NY first 2 h, less in Asia
const double InpSesPrimeLotMult    = 1.25;  // London / NY first 2 hours: scalp lot x this, wait halved
const double InpSesAsiaLotMult     = 0.60;  // Asia: scalp lot x this, wait doubled
const bool   InpUseEquityGuard     = true;  // Equity curve guard: many losing trades -> smaller lot
const int    InpEqgLookback        = 10;    // Equity guard: last N closed trades (max 50)
const int    InpEqgMaxLosses       = 7;     // Equity guard: this many losses in the last N -> lot x InpEqgLotMult
const double InpEqgLotMult         = 0.5;   // Equity guard: lot multiplier while active
const bool   InpMobileAlerts       = true;  // Phone push + journal: HP trade, lock, day lock, recovery, bias flip
const bool   InpEqgCountLocked     = true;  // Equity guard: a basket that reached the 1:1 freeze lock also counts as a loss
const bool   InpOnePartialOnly     = true;  // One partial per basket: liquidity partial OR ATR partial (false = both)
const int    InpPplPartHoldSec     = 0;     // Profit pays loser (part mode): no new DCA for this long after it acts (0 = no wait)

// v18.38 Trading Mode switches
bool ScalpOn()      { return InpEnableScalpEngine && InpTradeMode != TM_SWING_ONLY; }
bool SwingOn()      { return InpEnableSwingEngine && InpTradeMode != TM_SCALP_ONLY; }
bool PureScalping() { return InpTradeMode == TM_SCALP_ONLY; }

//+------------------------------------------------------------------+
//| GLOBAL VARIABLES                                                 |
//+------------------------------------------------------------------+
CTrade      trade;
BasketState gScalp;
BasketState gSwing;

//--- Account & Asset Calibration ---
bool        gIsCrypto           = false;
bool        gIsGold             = false;
bool        gIsHedgingAccount   = true;
bool        gTradingPaused      = false;
int         gSideMode           = 0;     // v18.43 panel: 0 both, 1 buy only, -1 sell only (new trades)
datetime    gSideDay            = 0;     // v18.43 server day the side button was pressed (resets to BOTH at the daily close)
string      gAssetProfile       = "FOREX";
int         gEffScalpStepPts    = 220;
int         gEffSwingStepPts    = 450;
int         gEffKalmanRidePts   = 180;
double      gEffMinRvol         = 1.05;
double      gAtrM15             = 0.0;   // v18.26 cached ATR14(M15), refreshed each new M5 bar

//--- Equity & Daily Risk Tracking ---
double      gDayStartEquity     = 0.0;
double      gPeakEquity         = 0.0;
int         gLastDayKey         = 0;
bool        gDailyHalted        = false;
datetime    gDayStartTime       = 0;     // v18.43: when gDayStartEquity was taken
double      gDayDepSeen         = 0.0;   // v18.43: deposits/withdrawals/credit since then (already in gDayStartEquity)
double      gDepLastBal         = -1.0;  // v18.43: balance+credit at the last deposit scan
datetime    gDepLastScan        = 0;
bool        gEquityThrottled    = false;

//--- Fast Basket Cache ---
bool        gBasketCacheValid   = false;
BasketInfo  gCacheSc[SLOT_MAX];   // v18.45: one cache entry per scalp slot
BasketInfo  gCacheSw[SLOT_MAX];   // one per swing slot

//--- v18.45 basket slots: a hedged / locked basket is parked in its slot and keeps being
//--- managed (DCA, hedge, harvest, profit pays loser, lock, unwind, trail); new signals
//--- open in the next free slot, so new trades never wait for a stuck basket.
struct SlotCtx
{
   bool        used;
   BasketState st;
   bool        frz;  double rlPx; int rlDir; int uwSt;
   double      pcl;  datetime harvT;
   bool        partDone; double partBk; int closeDir;
   double      brkLvl; int brkDir;
   bool        strong; double peakPx;
   int         entSes, entReg, entBia, entSesStr;
   int         entBol;   // v18.50 Bollinger state at entry (learning)
   int         entLx;    // v18.51 learning tag states at entry
   double      entRoom, lastTrl;
   bool        hp, liqDone, wasLock, rcv;
   int         rideDir; datetime rideOff;
   datetime    pplLastT, pplDcaHold;
};
SlotCtx     gScPark[SLOT_MAX];
SlotCtx     gSwPark[SLOT_MAX];
int         gScAct = 0, gSwAct = 0;   // slot the engine opens new trades in
//--- v18.45 account care: profit pays parked losers + account-wide 1:1 lock (built in)
const double SLOT_PAY_PCT    = 50.0;  // share of every profitable basket close that pays parked losers
// v18.47 lock recovery (built in, no inputs)
const int    AVG_MAX_LEGS     = 3;     // average recovery: legs per basket
const double AVG_GAP_ATR      = 0.5;   // average recovery: min gap to the last average leg (x ATR M15)
const double AVG_GUARD_ATR    = 0.5;   // average recovery: relock guard pulled to this far behind the new leg
const int    AVG_HP_FRESH_SEC = 300;   // average recovery: an HP signal this fresh confirms the turn
const int    FRC_HP_FRESH_SEC = 120;   // fast recovery: an HP signal this fresh gives the direction
// v18.48 built-in strategies (no inputs)
const int    SQZ_LOOK         = 8;     // squeeze breakout: bars (M15) checked before the breakout bar
const int    SQZ_MIN_BARS     = 6;     // ... of which at least this many were squeezed (BB(20,2) inside KC(20,1.5 ATR))
const double SQZ_KC_MULT      = 1.5;
const int    SQZ_VALID_MIN    = 45;    // the breakout votes for this long (or until it is used)
const double SQZ_CHASE_ATR    = 1.5;   // no vote once price is this x ATR(M15) past the range edge
const double STRUCT_RIDE_GIVE = 70.0;  // trend ride with structure intact: give back up to this % of the peak
const double STRUCT_STOP_ATR  = 0.2;   // runner stop at least this x ATR beyond the protected swing
const int    STRUCT_LOOK      = 60;    // bars searched for the protected swing
const double VR_SD_MULT       = 2.0;   // range reversion: VWAP +/- 2 standard deviations
const double VR_MIN_ROOM_ATR  = 1.0;   // ... and at least 1 x ATR(M5) of room back to the VWAP
const double VOL_SPIKE_RATIO  = 1.3;   // DCA step: last hour's M1 range vs the day's M1 range above this -> wider step (v18.50: every minute)
const double VOL_STEP_MAX     = 2.0;   // ... at most 2x
const double VOL_WEEKEND_MULT = 1.25;  // crypto weekend (thin market): step x1.25
int      gSqzDir = 0;   datetime gSqzExp = 0, gSqzBarT = 0, gSqzSigT = 0; double gSqzEdge = 0.0;
int      gVrDir  = 0;   datetime gVrExp  = 0;
double   gVwapSd = 0.0;
double   gVolStepMult = 1.0;
double   gStructPx[4];  datetime gStructT[4]; // protected swing cache: M15 low/high, M5 low/high
// v18.48 NEWS ENGINE (no inputs): 1-second calendar reader + tick price-shock detector
const int    NC_VALID_MIN     = 15;    // a data surprise votes this long after it is read
const int    NC_HOLD_MIN      = 30;    // DCA against the surprise is held this long (ends early if price rejects it)
const int    NC_FRESH_SEC     = 600;   // only releases this fresh count (late revisions are ignored)
const double NC_CONFIRM_ATR   = 0.25;  // vote once price moved this x ATR(M5) the surprise way from the release price
const double NC_CHASE_ATR     = 3.0;   // no news vote once price is this x ATR(M15) past the start of the move
const double NC_REJECT_ATR    = 1.0;   // price this x ATR(M5) the other way past the release price = rejected
const int    SHK_WIN_MS       = 3000;  // price shock: a move inside 3 seconds...
const double SHK_ATR_M1       = 1.5;   // ... of at least 1.5 x ATR(M1)
const double SHK_MIN_ATR15    = 0.35;  // ... and at least 0.35 x ATR(M15)
const int    SHK_CONFIRM_SEC  = 5;     // the shock must hold 5 seconds before it votes
const double SHK_KEEP_FRAC    = 0.5;   // ... keeping at least half of its move
const double SHK_FADE_FRAC    = 0.6;   // 60% of the move given back = faded (no vote, DCA hold ends)
const int    SHK_VALID_MIN    = 10;    // a confirmed shock votes this long
const int    SHK_HOLD_MIN     = 15;    // DCA against a shock is held this long at most
const double NEWS_SPREAD_MAX  = 3.0;   // news votes wait while the spread is above 3 x its normal
#define SHK_BUF 512
ulong    gNcChangeId = 0;  bool gNcReady = false;
int      gNcDir = 0;       datetime gNcRelT = 0, gNcT = 0;  double gNcPx = 0.0, gNcScore = 0.0;  string gNcTxt = "";
ulong    gNcSeen[16];      int gNcSeenN = 0;
long     gShkMs[SHK_BUF];  double gShkBid[SHK_BUF], gShkAsk[SHK_BUF];  int gShkHead = 0, gShkCnt = 0;
int      gShkDir = 0, gShkLastDir = 0;  datetime gShkT = 0, gShkConfT = 0;  double gShkPx0 = 0.0, gShkPeak = 0.0;  bool gShkConf = false;
double   gShkAtr1 = 0.0;   datetime gShkAtrT = 0;
double   gSpdNorm = 0.0;   datetime gSpdT = 0;
// v18.49 DCA TREND RULE + SWING STRUCTURE + LOCK CARE (built in)
const int    SW_H1_WIN_SEC    = 180;   // swing orders only in the first 3 min after an H1 candle closes
const int    RLK_WAIT_SEC     = 3;     // EA market relock waits this long for the broker relock order to fill
const string RLK_TAG          = "_RLK_";
int      gTsH1 = 0, gTsH4 = 0, gTsMid = 0, gTsBig = 0;  // structure H1, H4, last H1+H4 agreement, D1/W1/3D majority
datetime gTsMidT[2];               // last time H1 + H4 structure both turned down [0] / up [1]
datetime gTsBar = 0;
datetime gSwH1Done = 0;            // H1 bar of the last swing order
int      gShkEvDir = 0, gNcEvDir = 0;  datetime gShkEvT = 0, gNcEvT = 0;   // last confirmed news events
datetime gStcBar[6];  int gStcDir[6];  // structure cache: M5, M15, H1, H4, D1, W1
datetime gRlkT[60], gRlkBreachT[60];  datetime gRlkCleanT = 0;
// v18.50 BOLLINGER + VOLATILITY every 1 min (confirmation and learning only) and SCALP FAST MODE (built in)
const int    BOL_LEN       = 20;     // Bollinger 20, 2
const double BOL_K         = 2.0;
const int    BOL_HIST      = 50;     // band width compared with its own last 50 bars
const double BOL_SQZ_FRAC  = 0.75;   // width <= 0.75 x its average -> squeeze
const double BOL_EXP_FRAC  = 1.25;   // width >= 1.25 x its average and rising -> expansion
const double BOL_RIDE_SD   = 0.5;    // close within 0.5 SD of the outer band = price walks the band
const int    TM_WIN_MS     = 10000;  // tick momentum: a move inside the last 10 s
const double TM_ATR_M1     = 0.8;    // ... of at least 0.8 x ATR(M1)
const double TM_MIN_ATR15  = 0.15;   // ... and at least 0.15 x ATR(M15)
const int    TM_HOLD_MS    = 2500;   // the move must hold 2.5 s
const double TM_KEEP_FRAC  = 0.6;    // ... keeping 60% of it
const int    TM_VALID_SEC  = 60;     // signal valid 60 s, one trade per signal
const double TM_CHASE_ATR  = 0.6;    // no vote once price ran 0.6 x ATR(M15) past the move's peak
int      gBolSt[2], gBolDir[2], gBolRide[2];  // [0] M5 (scalp), [1] M15 (swing): -1 squeeze / 0 normal / 1 expansion
bool     gBolShrink[2];
double   gBolWid[2], gBolAvg[2];
int      gScEntBol = -1, gSwEntBol = -1;      // Bollinger state at entry: 0 squeeze, 1 normal, 2 expansion
int      gBolLW[6], gBolLL[6];                // wins / losses: engine (0 scalp, 1 swing) x 3 + state
int      gTmCand = 0, gTmDir = 0;
long     gTmCandMs = 0, gTmSigMs = 0;
double   gTmPx0 = 0.0, gTmPeak = 0.0, gTmSigPx0 = 0.0, gTmSigPeak = 0.0;
datetime gTmT = 0;
// v18.51 LEARNING TAGS (no vote, no block, no lot change)
#define LX_N 18                       // N O 20A 20B 20C 21 22 23 24 25 27 26 VWAP POC, v18.54: EMA50 H1 / H4, EMA200 H1 / H4
#define LX_EMA 14                     // first EMA tag
#define LX_ALL 42                     // cell "all trades" (stays where v18.51 - v18.53 saved it)
#define LX_CELLS 55                   // 18 tags x silent / with / against + all trades
const int    LX_VALID_SEC  = 900;     // a tag's signal counts for 15 min
int      gLxSig[LX_N];                // last signal direction
datetime gLxT[LX_N];
int      gLxW[LX_CELLS], gLxL[LX_CELLS];
double   gLxEma[4];                   // v18.54: EMA50 H1, EMA50 H4, EMA200 H1, EMA200 H4 (0 = history too short)
datetime gLxEmaBar[4];
int      gScEntLx = -1, gSwEntLx = -1; // tag states at entry (packed), -1 = no snapshot
// v18.51 THIRD ENGINE: FAST SCALPER (built in)
#define FS_LOG 120
const double FS_ATR_M1     = 0.5;     // burst: 0.5 x ATR(M1) inside 10 s
const double FS_MIN_ATR15  = 0.10;    // ... and at least 0.10 x ATR(M15), never below the spread
const double FS_SES_FAC    = 0.8;     // London / New York: 20% smaller burst is enough
const int    FS_HOLD_MS    = 1500;    // the burst must hold 1.5 s
const double FS_TAPE       = 55.0;    // tape buy % that counts as buyers (45 = sellers)
const double FS_CUSHION    = 0.5;     // close once net >= exit commission + 0.5 x spread cost
const int    FS_RE_SEC     = 120;     // re-entry only within 2 min of a quick win
const double FS_PB_ATR     = 0.2;     // re-entry waits for a 0.2 x ATR(M1) pullback ...
const int    FS_PB_MS      = 15000;   // ... at most 15 s, then market
const double FS_SPR_X      = 2.0;     // spread above 2 x normal ...
const int    FS_SPR_MS     = 5000;    // ... waits at most 5 s, then market
const int    FS_SIG_MS     = 30000;   // a signal is dropped after 30 s
const int    FS_FAIL_SEC   = 3;       // after a rejected order
const double FS_LVL_NEAR   = 0.30;    // level order placed within 0.30 x ATR(M5) of the price
const double FS_LVL_BUF    = 0.05;    // ... 0.05 x ATR(M5) past the level
const int    FS_PEND_SEC   = 300;     // level order checked again after one M5 candle
const int    FS_QUICK_SEC  = 300;     // statistics: a quick win closes within 5 min, no recovery
const int    FS_MAX_TRADES = 20;      // v18.52: FAST trades open at the same time (v18.53: locked baskets not counted)
const int    FS_SLOTS      = 20;      // v18.53: FAST uses at most 20 of the 30 slots, the rest stay free for scalps
bool     gFastOn = true;              // panel button
int      gFsDir = 0, gFsSetup = 0;    // waiting signal: 0 burst, 1 level, 2 re-entry
bool     gFsPb = false;
long     gFsMs = 0, gFsSprMs = 0;
double   gFsPx = 0.0;
int      gFbCand = 0;  long gFbCandMs = 0, gFbMs = 0;  double gFbPx0 = 0.0, gFbPeak = 0.0;
double   gFsLv = 0.0, gFsLvDone = 0.0, gFsAtr5 = 0.0;  int gFsLvDir = 0;
int      gFsPendSlot = -1, gFsPendDir = 0;  datetime gFsPendT = 0;  double gFsPendLv = 0.0;
int      gFsWinDir = 0;  datetime gFsWinT = 0, gFsFailT = 0, gFsScanT = 0;
int      gFsN[3], gFsQ[3], gFsOpens = 0;  // closed trades / quick wins per setup, trades opened
double   gFsHold = 0.0, gFsSpr = 0.0, gFsBooked = 0.0;
double   gFsPartUsd = 0.0, gFsPartKey = 0.0;  datetime gFsPartT = 0; // v18.52: booked in open FAST baskets
datetime gFsLog[FS_LOG];  int gFsLogH = 0;
string   gFsTxt = "READY";
// v18.46: the account lock % is now the input InpMaxDDPct (default 25, 0 = off)
double      gSlotPayBank = 0.0;       // $ from profitable closes waiting to pay parked losers
datetime    gSlotPayT    = 0;
ulong       gPayFixTk = 0, gPayFixMagic = 0; // second half of a pair close still to do
double      gPayFixLots = 0.0;
int         gPayFixTries = 0;
datetime    gHpSigTimeB = 0, gHpSigTimeS = 0; // v18.45: last high-probability BUY / SELL signal (either engine)
// v18.46 A: HP probability learned from the EA's own HP trades (win = profit with no DCA / hedge / lock)
const double HPP_PRIOR_W   = 3.0;   // prior: 3 wins out of 5 (60%) until real trades come in
const double HPP_PRIOR_N   = 5.0;
const double HPP_DECAY     = 0.97;  // older trades count less (about the last 30 trades)
// v18.47: the HP lot is a fixed lot (InpHighProbLot); the chance is shown on the panel only
double      gHppW[4], gHppN[4];     // 0 scalp range, 1 scalp trend, 2 swing range, 3 swing trend
// v18.46 B: HP entry 60% now, 40% on a 0.3 ATR pullback (or at market after 5 minutes)
const double HPB_NOW_FRAC  = 0.60;
const double HPB_PULL_ATR  = 0.30;
const int    HPB_WAIT_SEC  = 300;
int         gPbDir[2];               // 0 scalp, 1 swing
double      gPbLot[2], gPbPx[2];
datetime    gPbExp[2];
// v18.46 C: intermarket vote (gold: DXY, else EURUSD; BTC: ETHUSD, else Nasdaq)
string      gImSym = "", gImName = "";
int         gImSign = 0, gImDir = 0;
datetime    gImCalcT = 0;

//--- 5 Quant Equations State ---
double      gKalmanPrice        = 0.0;
double      gKalmanVar          = 1.0;
double      gKalmanVel          = 0.0;
double      gGarchVol           = 0.0;
ENUM_HMM_REGIME gHmmState       = HMM_RANGING;
double      gMcWinProbBuy       = 0.50;
double      gMcWinProbSell      = 0.50;
double      gLastBayesBuy       = 0.0;
double      gLastBayesSell      = 0.0;

//--- Volume & Order Flow Master Suite State ---
double      gBuyVolPct          = 50.0;
double      gSellVolPct         = 50.0;
double      gNetBarDelta        = 0.0;
double      gCvdValue           = 0.0;
int         gCvdDivDir          = 0;
double      gSessionVwap        = 0.0;
double      gSessionPoc         = 0.0;
double      gSessionVah         = 0.0;
double      gSessionVal         = 0.0;
double      gPrevDayNpoc        = 0.0;
double      gLvnPrice           = 0.0;
double      gCmf20              = 0.0;
double      gMfi14              = 50.0;
int         gObvTrendDir        = 0;
int         gStackedImbalDir    = 0;
double      gCurrentRvol        = 1.0;

//--- Live 60-Tick Tape Ring Buffer ---
int         gTickDirs[60];
int         gTickHead           = 0;
int         gTickCount          = 0;
double      gLastTickBid        = 0.0;
double      gTapeBuyPct         = 50.0;

//--- L2 DOM Orderbook State ---
bool        gDomSubscribed      = false;
bool        gDomAvailable       = false;
double      gDomImbalance       = 0.0; // -1.0 (Ask wall) to +1.0 (Bid wall)
int         gDomWallDir         = 0;

//--- Sessions & Ranges ---
double      gAsianHigh          = 0.0;
double      gAsianLow           = 0.0;
double      gPrevDayHigh        = 0.0;
double      gPrevDayLow         = 0.0;
string      gCurrentSession     = "OFF";

//--- 10-TF EMA21 Matrix (M1,M3,M5,M15,M30,H1,H4,D1,3D,W1) ---
int         gMtfEmaDir[10];
int         gMtfBullCount       = 0;
int         gMtfBearCount       = 0;

//--- 8-TF Wick-Range Trend Matrix (M1,M3,M5,M15,M30,H1,H4,D1) ---
int         gWickTfDir[8];
bool        gWickTfAtEma21[8];
int         gWickConsensusDir   = 0;
bool        gWickEma21Confl     = false;

//--- Adaptive Self-Learning Tag Weights ---
TagStat     gTagStats[TAG_MAX];
int         gTagStatCount       = 0;
string      gTopSetupText       = "LEARNING...";

//--- v18.22 Advanced Institutional Hedging Globals (VPS-Persisted) ---
bool        gScalpFreezeLocked     = false;
bool        gSwingFreezeLocked     = false;
double      gScalpFreezeRelockPx   = 0.0;
double      gSwingFreezeRelockPx   = 0.0;
int         gScalpFreezeRelockDir  = 0;
int         gSwingFreezeRelockDir  = 0;
int         gScalpUnwindStage      = 0;   // v18.32: 0 none/locked, 1 half unwound, 2 fully unwound
int         gSwingUnwindStage      = 0;
double      gScalpRescueBank       = 0.0;
double      gHarvestNetBank        = 0.0;
double      gPendingClosePLScalp   = 0.0;
double      gLastCloseRealized     = 0.0;   // v18.43: realized $ of the last fully closed basket (from deal history)
double      gPendingClosePLSwing   = 0.0;
datetime    gLastHarvestScalpTime  = 0;
datetime    gLastHarvestSwingTime  = 0;
datetime    gLastRescueTime        = 0;
datetime    gLastOrderFailTime     = 0;

//--- UI & Timing ---
datetime    gLastM1BarTime      = 0;
datetime    gLastM5BarTime      = 0;
datetime    gLastUiUpdate       = 0;
string      gStatusText         = "Initializing v18.24...";
string      gPrefix             = "UQ1823_";
int         gPanRight           = 0;    // v18.54: right edge of the longest panel line
int         gArrowCounter       = 0;

//--- v18.27 Order Flow state ---
struct OfHeatLvl { double price; double qty; double heat; datetime since; int side; };
struct OfBubble  { datetime t; double px; double q; int side; };
struct OfLiqLvl  { double price; double w; int side; };
double      gOfPBuy[OF_PB];
double      gOfPSell[OF_PB];
double      gOfBin = 0.0, gOfBase = 0.0, gOfPrevMid = 0.0;
int         gOfLastSide = 0;
ulong       gOfLastMsc = 0;
datetime    gOfDayStart = 0;
bool        gOfProfileReady = false;
double      gOfPoc = 0.0, gOfVah = 0.0, gOfVal = 0.0;
double      gOfDayDelta = 0.0, gOfDelta2m = 0.0, gOfBuyPct2m = 50.0;
string      gOfBnSym = "";
int         gOfHostIdx = 0;
bool        gOfWebWarned = false;
double      gOfBnOffset = 0.0;
double      gOfRealDelta = 0.0, gOfRealBuyPct = 50.0;
datetime    gOfRealTime = 0;
long        gOfLastAggId = 0, gOfMaxIdSeen = 0;
OfHeatLvl   gOfHeat[];
int         gOfHeatN = 0;
double      gOfHeatBucket = 0.0;
datetime    gOfBookTime = 0;
string      gOfBookSrc = "NONE";
double      gOfAskWallPx = 0.0, gOfBidWallPx = 0.0;
OfBubble    gOfBub[];
int         gOfBubN = 0;
OfLiqLvl    gOfLiq[];
int         gOfLiqN = 0;
double      gOfNearBSL = 0.0, gOfNearSSL = 0.0;
int         gTimerSec = 0;

//--- v18.39 state ---
bool        gScPartDone = false, gSwPartDone = false; // runner partial booked for the open basket
double      gScPartBooked = 0.0, gSwPartBooked = 0.0; // v18.40: $ booked by the partial (for setup stats)
double      gCmpStartBal = 0.0;                       // compounding start balance
int         gTagProbeDay[TAG_MAX];                         // last day a switched-off setup took its probe trade

//--- v18.37 trend capture state ---
int         gScCloseDir = 0, gSwCloseDir = 0; // v18.38: basket direction kept across close retries
int         gSwReDir = 0, gScReDir = 0;       // re-entry direction after a profitable close
datetime    gSwReExp = 0, gScReExp = 0;
int         gMissDir = 0;                     // armed missed-move catcher direction
datetime    gMissExp = 0;
int         gMissCount = 0, gMissDayKey = 0;
string      gMissText = "MISSED: none";
string      gLastBlockWhy = "";
datetime    gLastBlockTime = 0;

//--- v18.34 strong swing runner state ---
bool        gSwingStrong = false;
double      gSwingPeakPx = 0.0;

//--- v18.33 BRK_BOOM state ---
int         gBbDir = 0;                      // pending setup direction (0 = none)
double      gBbLevel = 0.0, gBbEntryPx = 0.0;
datetime    gBbExpiry = 0;
double      gScalpBrkLevel = 0.0;            // level of the open BRK_BOOM scalp
int         gScalpBrkDir = 0;

//--- v18.28 News & Macro state ---
string      gMxWarned = "";
bool        gMxNewsBlock = false, gMxBlock = false;
string      gMxNewsWhy = "", gMxBlockWhy = "", gMxNextEvent = "";
double      gMxCalUsd = 0.0, gMxUsdBias = 0.0, gMxSymBias = 0.0;
int         gMxCalRuns = 0;
ulong       gMxLastRelId = 0;
datetime    gMxUpT[MX_LIST_MAX];
string      gMxUpS[MX_LIST_MAX];
int         gMxUpN = 0;
datetime    gMxRelT[MX_LIST_MAX];
string      gMxRelS[MX_LIST_MAX];
int         gMxRelN = 0;
int         gMxFedStance = 0;
double      gMxFedRate = 0.0;
datetime    gMxFedLastT = 0, gMxFedNextT = 0;
string      gMxDxySym = "";
string      gMxComp[6];
double      gMxCompW[6];
int         gMxCompN = 0;
double      gMxDxyScore = 0.0, gMxDxyChg4h = 0.0, gMxDxyChg24h = 0.0;
double      gMxFunding = 0.0, gMxOiChg = 0.0, gMxLsRatio = 0.0, gMxTaker = 0.0, gMxWhaleNet = 0.0, gMxCryptoScore = 0.0;
datetime    gMxCryptoTime = 0;
int         gMxFng = 0;
string      gMxFngTxt = "";

//--- v18.42 SMC setup pack, learning & high probability state ---
struct SmcArm { int dir; int stage; double lvl; datetime exp; datetime bar; };
struct SmcOrb { int day; double hi; double lo; int brk; datetime brkTime; bool used; datetime openSrv; };
int      gSmcH1Dir = 0, gSmcM15Dir = 0, gSmcScoreB = 0, gSmcScoreS = 0;
int      gSmcScB = 0, gSmcScS = 0, gSmcSwB = 0, gSmcSwS = 0;
string   gSmcScTagB = "", gSmcScTagS = "", gSmcSwTagB = "", gSmcSwTagS = "";
string   gSmcListB = "", gSmcListS = "";
SmcArm   gArmSes, gArmSb;
SmcOrb   gOrbNy, gOrbLdn;
datetime gMxLastHiT = 0, gNewsUsedT = 0;          // last released high-impact event / last one traded
int      gScSigB = 0, gScSigS = 0;                 // classic scalp signals on the last scan
datetime gScSigTime = 0;
string   gHpText = "";                             // last high-probability decision (HUD)
int      gCtxW[TAG_MAX][8], gCtxL[TAG_MAX][8];     // wins/losses per setup: 0 Asia 1 London 2 NY 3 trend 4 range 5 with bias 6 mixed 7 against
int      gSesCapKey[TAG_MAX], gSesCapCnt[TAG_MAX]; // trades per setup per session
int      gScEntSes = -1, gScEntReg = -1, gSwEntSes = -1, gSwEntReg = -1;
double   gTrailAdj = 0.0, gTrailAdjSc = 0.0;       // trail self-tune offset (% points): swing / scalp
int      gTtDir[3];                                // pending after-exit checks: [0] scalp, [1] swing, [2] trend ride
double   gTtPx[3], gTtAtr[3];
datetime gTtT[3];
double   gTrailAdjTr = 0.0;                        // v18.43 trend trail self-tune offset (% points)
int      gScEntBia = -1, gSwEntBia = -1;           // v18.43 bias context at entry (5 with, 6 mixed, 7 against)
double   gEntRoom[2];                              // trend room at entry (journal)
int      gEntSesStr[2];                            // session strength at entry (journal)
double   gLastTrailPct[2];                         // last trail % used (journal)
bool     gDayProfitLocked = false;
double   gDayLockPct      = 0.0;                   // v18.43: the lock % in force when the day lock was set
bool     gScHp = false, gSwHp = false;             // basket opened with the high-probability lot
datetime gLastBayesTime = 0;                       // last Bayes evaluation
//--- v18.43 HTF bias, trend room, profit pays loser, equity guard ---
int      gHtfBias = 0, gBiasD1 = 0, gBias3D = 0, gBiasW1 = 0;
bool     gHtfBiasInit = false;
datetime gBiasFlipTime = 0;
double   gAdr = 0.0, gAdrUsedPct = 0.0, gDayHi = 0.0, gDayLo = 0.0;
double   gRoomB = -1.0, gRoomS = -1.0;            // room left in ATR(M15) units (-1 = unknown)
double   gLiqB = 0.0, gLiqS = 0.0;                // next liquidity above / below price
string   gLiqNameB = "", gLiqNameS = "";
bool     gScLiqDone = false, gSwLiqDone = false;  // liquidity partial booked for the open basket
int      gScRideDir = 0, gSwRideDir = 0;          // v18.43 trend ride latch: stays loose until a confirmed flip
datetime gScRideOff = 0, gSwRideOff = 0;          // v18.43 since when the trend is gone while latched
datetime gPplLastT[2];
double   gPplBooked = 0.0;                        // $ net booked by profit-pays-loser
long     gEqgBits = 0;                            // last closed trades, bit = 1 loss (newest = bit 0)
int      gEqgN = 0;
bool     gEqgWasOn = false;
string   gNotifyLast = "";
bool     gScWasLock = false, gSwWasLock = false;  // basket reached the freeze lock (equity guard)
bool     gScRcv = false, gSwRcv = false;          // v18.46: basket opened a DCA / hedge leg (HP record)
datetime gPplDcaHold[2];                          // no DCA until this time after a part-mode pay
datetime gNotifyLastT = 0;

//--- Forward Declarations ---
double RiskLot();                                 // v18.57 risk maths
double RiskNowPct();
bool   RiskCapFull();
double RiskBaseLot();
void   RnSimulate();
bool   LockAllowed(ulong magic);
double StSL(int dir, double px = 0.0);            // v18.56 fixed SL / TP price of a new order
double StTP(int dir, double px = 0.0);
bool   StFlat(BasketState &st);
bool   StopsOn();
bool   StTotal(const BasketState &st, double &tot);
double FstBookedOf(ulong magic, datetime from, bool &ok);
void   CloseBasketSafe(BasketState &st, string reason);
void   EqgRecord(double netPL, bool wasLocked);   // v18.43
int    SesStrength();
string BiasName(int d);
void   EaNotify(string msg);
int    ActiveBias();
void   SaveCoreStateGV();
void   LoadCoreStateGV();
void   SaveAdvHedgeStateGV();
void   LoadAdvHedgeStateGV();
void   SetBasketFreezeLock(const BasketState &st, bool locked, double relockPx = 0.0, int relockDir = 0);
bool   IsBasketFreezeLocked(const BasketState &st);
void   RecordTagOutcome(string tag, double netPL);
void   UpdateTopSetupLabel();
void   UpdatePanel(bool force = false);
string SlotSummary(); // v18.45
bool   SlotParkNow(bool sc, string why); // v18.45
void   SaveSlotBankGV(); // v18.45
double StructLevel(int dir, ENUM_TIMEFRAMES tf);              // v18.48
bool   StructBroken(int dir, ENUM_TIMEFRAMES tf, double lvl); // v18.48
int    NewsLiveDir();                                          // v18.48 news engine
int    StructDirC(ENUM_TIMEFRAMES tf);                         // v18.49
int    RlkIx(ulong magic);                                     // v18.49
int    RlkPendCount(ulong magic);                              // v18.49
void   RlkPendDelete(ulong magic);                             // v18.49
void   RlkPendSync(const BasketState &st, const BasketInfo &b, double px, int rdir); // v18.49
bool   BolPyrOk(int i, int d);                                 // v18.50
void   BolLearnAdd(int e, int st, bool win);                   // v18.50
int    LxPack(int dir);                                        // v18.51 learning tags
void   LxLearnAdd(int p, bool win);                            // v18.51
void   LxLoad();                                               // v18.51
string LxEntryTxt(int p);                                      // v18.51
string LxPanelTxt(int from, int to);                           // v18.51
string LxPct(int ix);                                          // v18.51
int    LxCell(int i, int st);                                  // v18.54
string LxEmaTxt();                                             // v18.54
int    FstIx(string tag);                                      // v18.51 third engine
string FstTag(int s);                                          // v18.51
bool   FstIs(const BasketState &st);                           // v18.51
int    FstSetupOf(ulong magic);                                // v18.51
bool   FstQuickClose(BasketState &st, const BasketInfo &b);    // v18.51
void   FstOnClose(const BasketState &st, string reason, double pl, int dir, datetime openT); // v18.51
void   FstPendDelete();                                        // v18.51
void   FstSaveGV();                                            // v18.51
void   FstInit();                                              // v18.51
string FstPanel1();                                            // v18.51
string FstPanel2();                                            // v18.51
double FstLot();                                               // v18.52 fixed FAST lot
bool   FstLegRoom(double lot);                                 // v18.52 room under the 20-trade limit
double FstDDPct();                                             // v18.53 FAST's own open loss, % of balance
bool   FstDDHit();                                             // v18.53
void   HppRecord(bool sc, int entReg, bool win); // v18.46
void   DrawSignalArrow(string tag, int dir, double price);
double CalcFastAtr(ENUM_TIMEFRAMES tf, int period);
int    StrongTrendDir();
void   NoteBlock(string why);
double OfTickVol(const MqlTick &tk);
int OfTickSide(const MqlTick &tk, double &prevMid, int &lastSide);
string OfFmtVol(double v);
color OfBlend(color c1, color c2, double t);
void OfRect(string nm, datetime t1, double p1, datetime t2, double p2, color clr, bool fill);
void OfText(string nm, datetime t, double p, string txt, color clr, int fs, ENUM_ANCHOR_POINT anc);
double OfTickSize();
void OfDrawFootprint();
void OfUpdateProfile();
void OfDrawProfile(int lo, int hi, int poc, int vaDn, int vaUp);
string OfBinanceSymbol();
bool OfHttpGet(string path, string &out);
int OfParseLevels(const string &js, string key, double &px[], double &qty[]);
string OfJsonStr(const string &o, string k);
string OfJsonRaw(const string &o, string k);
void OfFeedBook(const double &px[], const double &qty[], const int &side[], int n);
bool OfFetchBinanceBook();
bool OfFetchBrokerBook();
bool OfFetchBinanceTrades();
void OfDrawHeat();
void OfAddLiq(double price, double w, int side);
void OfCollectSwings(ENUM_TIMEFRAMES tf, int lookback, double wt);
void OfDrawLiquidityEst();
void OfOnTimer(int sec);
bool MxHttpGet(string url, string &out);
string MxIst(datetime srv, bool withDate = false);
string MxVal(long v, int digits);
void MxUpdateCalendar();
void MxNotify(string msg);
void MxUpdateFed();
string MxSuffix();
bool MxSymReady(string s);
void MxInitDxy();
double MxDxyLogChange(int bars);
void MxUpdateDxy();
string MxJsonVal(const string &js, string key);
string MxJsonLast(const string &js, string key);
void MxUpdateCryptoDerivs();
void MxUpdateFearGreed();
void MxCombine();
bool MxBlocksEntry(int dir);
void MxOnTimer(int sec);
void MxDrawPanel();

//+------------------------------------------------------------------+
//| HELPERS: AUTO-FILLING, LOT NORMALIZATION, MARGIN, SPREAD         |
//+------------------------------------------------------------------+

bool TradeRetcodeSuccessful()
{
   uint rc = trade.ResultRetcode();
   return (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL);
}

void SetAutoFilling(string sym)
{
   long fillMode = SymbolInfoInteger(sym, SYMBOL_FILLING_MODE);
   if((fillMode & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      trade.SetTypeFilling(ORDER_FILLING_FOK);
   else if((fillMode & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      trade.SetTypeFilling(ORDER_FILLING_IOC);
   else
      trade.SetTypeFilling(ORDER_FILLING_RETURN);
}

int GetLotDigits()
{
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) return 2;
   for(int d=0; d<=8; d++)
      if(MathAbs(stepLot - NormalizeDouble(stepLot,d)) < 1e-10) return d;
   return 8;
}

// v18.44: per-order cap; InpMaxSingleLot 0 = broker max only
double MaxOrdLot()
{
   double vMax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   return (InpMaxSingleLot > 0.0) ? MathMin(vMax, InpMaxSingleLot) : vMax;
}

double NormalizeLot(double rawLot, bool isRecovery)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   if(minLot  <= 0.0) minLot  = stepLot;

   double hardMax = MaxOrdLot();
   double lot = rawLot;
   if(!isRecovery && gEquityThrottled)
      lot *= 0.50;

   if(hardMax < minLot || lot <= 0.0) return 0.0;
   lot = MathMax(minLot, MathMin(hardMax, lot));
   // Floor, never round upward into a larger risk bucket.
   lot = MathFloor((lot + 1e-10) / stepLot) * stepLot;
   lot = NormalizeDouble(lot, GetLotDigits());
   if(lot < minLot) return 0.0;
   if(lot > hardMax + 1e-10) return 0.0;
   return lot;
}

// v18.43: total lot for a hedge / lock that may be sent in several orders (no per-order cap here)
double NormalizeLotTotal(double rawLot)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   if(minLot  <= 0.0) minLot  = stepLot;
   if(rawLot < minLot) return 0.0;
   return NormalizeDouble(MathFloor((rawLot + 1e-10) / stepLot) * stepLot, GetLotDigits());
}

// v18.43: sends 'lot' in orders of at most the per-order cap; returns the lots really filled
double SendSplitMarket(int dir, double lot, string cmt)
{
   double maxOrd = MaxOrdLot();
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   double done = 0.0;
   // v18.56: a hedge leg without a Fixed SL gets no TP either (the hedge logic closes it)
   bool plain = (StringFind(cmt, "_HDG_") < 0 || InpFixedSL > 0.0);
   for(int part = 0; part < 50 && lot - done >= stepLot * 0.5; part++)
   {
      double chunk = NormalizeLot(MathMin(lot - done, maxOrd), true);
      if(chunk <= 0.0) break;
      bool sent = (dir > 0) ? trade.Buy(chunk, _Symbol, 0.0, plain ? StSL(1) : 0.0, plain ? StTP(1) : 0.0, cmt)
                            : trade.Sell(chunk, _Symbol, 0.0, plain ? StSL(-1) : 0.0, plain ? StTP(-1) : 0.0, cmt);
      if(!(sent && TradeRetcodeSuccessful())) break;
      done += chunk;
   }
   return done;
}

double FloorLotToStep(double rawLot)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   if(rawLot < minLot) return 0.0;

   double res = MathFloor((rawLot + 1e-9) / stepLot) * stepLot;
   res = NormalizeDouble(res, GetLotDigits());
   return (res >= minLot) ? res : 0.0;
}

double CalcBaseLot(bool isScalp)
{
   if(InpRiskPct > 0.0) return RiskLot(); // v18.57
   double fixed = isScalp ? InpScalpBaseLot : InpSwingBaseLot;
   if(fixed > 0.0)
   {
      // v18.39 compounding: base lot x (balance / start balance), clamped 0.5x .. InpCompoundMaxX
      double cf = 1.0;
      double bal = AccountInfoDouble(ACCOUNT_BALANCE);
      if(InpCompoundLots && gCmpStartBal > 0.0 && bal > 0.0)
         cf = MathMax(0.5, MathMin(MathMax(1.0, InpCompoundMaxX), bal / gCmpStartBal));
      return NormalizeLot(fixed * cf, false);
   }

   // v18.24 FIX5: real risk-% sizing. SL distance = InpAutoSLAtrMult x ATR14(M15).
   double eq       = AccountInfoDouble(ACCOUNT_EQUITY);
   double riskUsd  = eq * (InpAutoRiskPct / 100.0);
   double slDist   = CalcFastAtr(PERIOD_M15, 14) * MathMax(0.1, InpAutoSLAtrMult);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tickVal <= 0.0) tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(riskUsd <= 0.0 || slDist <= 0.0 || tickSize <= 0.0 || tickVal <= 0.0) return 0.0;
   double raw = riskUsd / ((slDist / tickSize) * tickVal);
   // Leave room for recovery legs inside the basket gross-lot cap (else nothing could open).
   double room = InpMaxBasketLots * 0.25;
   if(InpMaxBasketLots > 0.0 && raw > room) // 0 = unlimited basket lots
   {
      static datetime lastWarn = 0;
      if(TimeCurrent() - lastWarn > 3600)
      {
         lastWarn = TimeCurrent();
         PrintFormat("AUTO LOT %.2f capped to %.2f (25%% of InpMaxBasketLots). Raise the lot caps for full risk.", raw, room);
      }
      raw = room;
   }
   return NormalizeLot(raw, false);
}

bool HasEnoughMargin(ENUM_ORDER_TYPE oType, double lot)
{
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double freeM = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(eq <= 0.0) return false;
   if((freeM / eq) * 100.0 < InpMinFreeMarginPct) return false;

   double px = (oType == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                         : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double reqMargin = 0.0;
   if(lot <= 0.0 || px <= 0.0) return false;
   // v18.43: a lot above the broker's max volume (split hedge) -> margin of one max order, scaled
   double vMax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double cLot = (vMax > 0.0 && lot > vMax) ? vMax : lot;
   if(!OrderCalcMargin(oType, _Symbol, cLot, px, reqMargin)) return false;
   reqMargin *= lot / cLot;
   return (freeM > reqMargin * 1.35);
}

// v18.24 FIX3: a lock order reduces net exposure; only require that the broker can fill it.
bool HasMarginForLock(ENUM_ORDER_TYPE oType, double lot)
{
   double freeM = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double px = (oType == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                         : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double reqMargin = 0.0;
   if(lot <= 0.0 || px <= 0.0) return false;
   if(!OrderCalcMargin(oType, _Symbol, lot, px, reqMargin)) return false;
   return (freeM > reqMargin);
}

// v18.25: spread filter removed on request. v18.43: optional emergency cap (0 = off, default).
bool IsSpreadAcceptable()
{
   if(InpMaxSpreadPts <= 0) return true;
   return (SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) <= InpMaxSpreadPts);
}

//--- v18.26 ATR-adaptive helpers ---
double GetAtrM15()
{
   if(gAtrM15 <= 0.0) gAtrM15 = CalcFastAtr(PERIOD_M15, 14);
   return gAtrM15;
}

// Recovery step: ATR-based, never below the input/calibrated minimum (points).
// normal recovery step (no volatility widening): lock distances stay on this
double GetRecoveryStepRaw(bool isScalp)
{
   if(InpDcaStepUsd > 0.0) return InpDcaStepUsd; // v18.49 DCA Step ($) input: fixed price distance
   double minDist = (isScalp ? gEffScalpStepPts : gEffSwingStepPts) * _Point;
   double atr = GetAtrM15();
   if(atr <= 0.0) return minDist;
   return MathMax(minDist, atr * (isScalp ? ATR_STEP_MULT_SCALP : ATR_STEP_MULT_SWING));
}

// v18.48: distance from the first entry to the leg that fires the LEGS lock on the normal grid
// (steps grow 1.0, 1.3, 1.7, 2.2, 2.8 x like the DCA grid)
double NormalLockDist(double stp)
{
   double d = 0.0;
   for(int k = 1; k < InpFreezeTriggerLegs; k++)
      d += stp * (1.0 + STEP_GROW_LIN * (k - 1) + STEP_GROW_QUAD * (k - 1) * (k - 2));
   return d;
}

// DCA step. v18.48: wider in a volatility spike / a thin crypto weekend (fewer, wider legs)
double GetRecoveryStepDist(bool isScalp)
{
   return GetRecoveryStepRaw(isScalp) * MathMax(1.0, gVolStepMult);
}

// Money value of a 1.0 price move for the given lots.
double MoneyPerPriceUnit(double lots)
{
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize <= 0.0 || tickVal <= 0.0 || lots <= 0.0) return 0.0;
   return (tickVal / tickSize) * lots;
}

// v18.43: auto slippage cushion for profit closes = one spread move on the lots being closed.
// Grows with lot size (10-50 lots), so a "profit" close does not end in minus after slippage.
double SlipCushionUsd(double lots)
{
   double sp = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(sp <= 0.0 || lots <= 0.0) return 0.0;
   return sp * MoneyPerPriceUnit(lots);
}

// v18.47: profit at which the trail arms, from the market: ATR(M15) move on these lots
// (scalp 0.5 ATR, swing 1 ATR), at least 2x the spread cost. Replaces the $ min-profit inputs.
double ArmUsd(bool swing, double lots)
{
   if(lots <= 0.0) return 0.0;
   double a = GetAtrM15() * (swing ? ATR_ARM_MULT_SWING : ATR_ARM_MULT_SCALP) * MoneyPerPriceUnit(lots);
   return MathMax(a, 2.0 * SlipCushionUsd(lots));
}

// Broker/terminal allow trading (ignores the EA's own DD halt).
bool IsTerminalTradeAllowed()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED) return false;
   return true;
}

bool IsTradeExecutionAllowed()
{
   if(gDailyHalted) return false;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED) return false;
   return true;
}

bool SmcUsDst(datetime utc)
{
   MqlDateTime d;
   TimeToStruct(utc, d);
   if(d.mon < 3 || d.mon > 11) return false;
   if(d.mon > 3 && d.mon < 11) return true;
   int dow1 = ((d.day_of_week - (d.day - 1)) % 7 + 7) % 7;   // weekday of the 1st
   int firstSun = 1 + (7 - dow1) % 7;
   if(d.mon == 3) { int st = firstSun + 7; return (d.day > st || (d.day == st && d.hour >= 7)); }
   return (d.day < firstSun || (d.day == firstSun && d.hour < 6));
}

bool SmcUkDst(datetime utc)
{
   MqlDateTime d;
   TimeToStruct(utc, d);
   if(d.mon < 3 || d.mon > 10) return false;
   if(d.mon > 3 && d.mon < 10) return true;
   int dow31 = (d.day_of_week + (31 - d.day)) % 7;            // weekday of the 31st
   int lastSun = 31 - dow31;
   if(d.mon == 3) return (d.day > lastSun || (d.day == lastSun && d.hour >= 1));
   return (d.day < lastSun || (d.day == lastSun && d.hour < 1));
}

// v18.42: broker server offset to UTC. Live: from TimeGMT(). Strategy Tester: TimeGMT() equals
// server time there, so the offset comes from the inputs (else every UTC session is shifted).
// v18.43: Strategy Tester auto-detect. Gold stops every day 17:00-18:00 New York, so the H1 bar of
// that hour is missing on Tue-Thu. That server hour tells how far the server clock is from New York
// (Vantage: hour 0 -> server = NY + 7 = GMT+2 winter / GMT+3 summer). Works for any broker time zone.
// BTC trades 24/7 -> it reads the gold symbol of the same broker. Not found -> the fallback inputs.
int      gTstNyShift   = -1;   // server = New York local + this many hours (-1 = not detected yet)
datetime gTstDetectTry = 0;

bool TstBreakShift(string sym, int &shift)
{
   MqlRates r[];
   int n = CopyRates(sym, PERIOD_H1, 0, 1500, r);
   if(n < 300) return false;
   int cnt[24]; ArrayInitialize(cnt, 0);
   MqlDateTime d;
   for(int i = 0; i < n; i++)
   {
      TimeToStruct(r[i].time, d);
      if(d.day_of_week >= 2 && d.day_of_week <= 4) cnt[d.hour]++;   // Tue-Thu only (no week open/close)
   }
   int mx = 0;
   for(int h = 0; h < 24; h++) if(cnt[h] > mx) mx = cnt[h];
   if(mx < 8) return false;
   int lowN = 0, first = -1, runs = 0;
   for(int h = 0; h < 24; h++)
   {
      if(cnt[h] > mx * 0.3) continue;
      lowN++;
      int prev = (h + 23) % 24;
      if(cnt[prev] > mx * 0.3) { first = h; runs++; }   // start of a low run
   }
   if(lowN < 1 || lowN > 2 || runs != 1) return false;  // no clear single daily break
   shift = (first - 17 + 24) % 24;
   return true;
}

void TstAutoGmt()
{
   if(MQLInfoInteger(MQL_TESTER) == 0 || gTstNyShift >= 0) return;
   datetime now = TimeCurrent();
   if(gTstDetectTry != 0 && now - gTstDetectTry < 3600) return;
   gTstDetectTry = now;
   int sh = -1;
   string used = _Symbol;
   bool ok = !gIsCrypto && TstBreakShift(_Symbol, sh); // v18.43: BTC trades 24/7, its own break is not 17:00 NY; use gold's
   if(!ok)
   {
      int tot = SymbolsTotal(false);
      for(int i = 0; i < tot && !ok; i++)
      {
         string nm = SymbolName(i, false), up = nm;
         StringToUpper(up);
         if(StringFind(up, "XAUUSD") < 0 || nm == _Symbol) continue;
         SymbolSelect(nm, true);
         if(TstBreakShift(nm, sh)) { ok = true; used = nm; }
      }
   }
   if(!ok) return;
   gTstNyShift = sh;
   PrintFormat("Tester GMT auto-detect (%s): server = New York + %d h -> GMT%+d winter / GMT%+d summer",
               used, sh, sh - 5, sh - 4);
}

long SrvGmtOffsetSec()
{
   if(MQLInfoInteger(MQL_TESTER) != 0)
   {
      if(gTstNyShift >= 0)
      {
         long off0 = (long)(gTstNyShift - 5) * 3600;                       // winter offset
         return SmcUsDst(TimeCurrent() - (datetime)off0) ? off0 + 3600 : off0;
      }
      long off = (long)MathRound(InpTesterGmtOffsetH * 3600.0);
      if(InpTesterUsDstShift && SmcUsDst(TimeCurrent() - (datetime)off)) off += 3600;
      return off;
   }
   datetime sv = TimeTradeServer(), gm = TimeGMT();   // v18.43: TimeTradeServer runs on even without ticks
   return (long)MathRound((double)(sv - gm) / 900.0) * 900;
}

// v18.30: Friday evening (gold/FX): no new entries and no DCA before the weekend gap.
// v18.44: Friday guard for new entries / adds only (DCA keeps its own Friday pause)
bool IsFridayGuardWindow();
bool FriEntryBlock() { return (!InpNoEntryBlocks && IsFridayGuardWindow()); }

bool IsFridayGuardWindow()
{
   if(!InpFridayCloseGuard || gIsCrypto) return false;
   MqlDateTime u;
   TimeToStruct(TimeCurrent() - (datetime)SrvGmtOffsetSec(), u); // v18.42: tester-safe UTC
   return (u.day_of_week == 5 && u.hour >= InpFridayGuardHourUTC);
}

double GetEffectiveBarVol(ENUM_TIMEFRAMES tf, int shift)
{
   long rv = iRealVolume(_Symbol, tf, shift);
   if(rv > 0) return (double)rv;
   long tv = iVolume(_Symbol, tf, shift);
   return (tv > 0) ? (double)tv : 1.0;
}

double GetPositionEntryCommission(ulong posId)
{
   if(posId == 0) return 0.0;
   if(!HistorySelectByPosition(posId)) return 0.0;
   double comm = 0.0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong dTk = HistoryDealGetTicket(i);
      if(dTk > 0) comm += HistoryDealGetDouble(dTk, DEAL_COMMISSION);
   }
   return comm;
}

// Realized net P/L for a position identifier, including all deal costs.
double GetPositionHistoryNetPL(ulong posId)
{
   if(posId == 0 || !HistorySelectByPosition(posId)) return 0.0;
   double net = 0.0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong deal = HistoryDealGetTicket(i);
      if(deal == 0) continue;
      net += HistoryDealGetDouble(deal, DEAL_PROFIT);
      net += HistoryDealGetDouble(deal, DEAL_COMMISSION);
      net += HistoryDealGetDouble(deal, DEAL_SWAP);
      net += HistoryDealGetDouble(deal, DEAL_FEE);
   }
   return net;
}

// Gross exposure limits are checked before every new or recovery order.
double GetMagicOpenLots(ulong magic)
{
   double lots = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) == magic)
         lots += PositionGetDouble(POSITION_VOLUME);
   }
   return lots;
}

ulong SlotMagic(bool sc, int k) { return (sc ? InpMagicScalp : InpMagicSwing) + (ulong)(2 * k); } // v18.45
string SlotTag(bool sc, int k) { return (sc ? "SCALP" : "SWING") + (k > 0 ? IntegerToString(k + 1) : ""); }
int MagicSlot(ulong mg, bool &isSc)
{
   if(mg >= InpMagicScalp && ((mg - InpMagicScalp) % 2) == 0 && (mg - InpMagicScalp) / 2 < (ulong)SLOT_MAX)
   { isSc = true;  return (int)((mg - InpMagicScalp) / 2); }
   if(mg >= InpMagicSwing && ((mg - InpMagicSwing) % 2) == 0 && (mg - InpMagicSwing) / 2 < (ulong)SLOT_MAX)
   { isSc = false; return (int)((mg - InpMagicSwing) / 2); }
   return -1;
}

// v18.46 fix: legs for the freeze-lock trigger and the DCA grid = the entry + recovery legs
// (comment _DCA_ / _HDG_ / _FREEZE_). HP extra legs, the HP rest leg, signal adds and pyramids do not
// count; the pieces of one split order (same comment, within 3 s) count once.
int RecLegCount(ulong magic)
{
   string   cm[];
   datetime tm[];
   int n = 0, legs = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      string c = PositionGetString(POSITION_COMMENT);
      if(StringFind(c, "_DCA_") < 0 && StringFind(c, "_HDG_") < 0 && StringFind(c, "_FREEZE_") < 0) continue;
      datetime t = (datetime)PositionGetInteger(POSITION_TIME);
      bool same = false;
      for(int j = 0; j < n && !same; j++)
         if(cm[j] == c && MathAbs((double)(t - tm[j])) <= 3.0) same = true;
      ArrayResize(cm, n + 1); ArrayResize(tm, n + 1);
      cm[n] = c; tm[n] = t; n++;
      if(!same) legs++;
   }
   return 1 + legs;
}

// v18.47: orders in this basket whose comment has 'tag' (the pieces of one split order count once);
// lastPx = open price of the newest of them
int TagLegCount(ulong magic, string tag, double &lastPx)
{
   string   cm[];
   datetime tm[];
   int n = 0, legs = 0;
   datetime newest = 0;
   lastPx = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      string c = PositionGetString(POSITION_COMMENT);
      if(StringFind(c, tag) < 0) continue;
      datetime t = (datetime)PositionGetInteger(POSITION_TIME);
      if(t >= newest) { newest = t; lastPx = PositionGetDouble(POSITION_PRICE_OPEN); }
      bool same = false;
      for(int j = 0; j < n && !same; j++)
         if(cm[j] == c && MathAbs((double)(t - tm[j])) <= 3.0) same = true;
      ArrayResize(cm, n + 1); ArrayResize(tm, n + 1);
      cm[n] = c; tm[n] = t; n++;
      if(!same) legs++;
   }
   return legs;
}
bool BasketHasTag(ulong magic, string tag)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      if(StringFind(PositionGetString(POSITION_COMMENT), tag) >= 0) return true;
   }
   return false;
}


// v18.47: volume-weighted open price of one side of a basket (0 = no legs on that side)
double SideAvgOpen(ulong magic, int dir)
{
   double v = 0.0, pv = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      bool isBuy = ((int)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if((dir > 0) != isBuy) continue;
      double vol = PositionGetDouble(POSITION_VOLUME);
      v  += vol;
      pv += vol * PositionGetDouble(POSITION_PRICE_OPEN);
   }
   return (v > 0.0) ? pv / v : 0.0;
}

// v18.48: open price of the oldest leg of one side = where the basket started
double SideFirstOpen(ulong magic, int dir)
{
   double px = 0.0;
   long   t0 = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      bool isBuy = ((int)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if((dir > 0) != isBuy) continue;
      long tm = PositionGetInteger(POSITION_TIME_MSC);
      if(t0 == 0 || tm < t0) { t0 = tm; px = PositionGetDouble(POSITION_PRICE_OPEN); }
   }
   return px;
}

// v18.45: lots of high-probability extra legs open in this basket (comment "_HPADD_")
double HpAddLots(ulong magic)
{
   double lots = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      if(StringFind(PositionGetString(POSITION_COMMENT), "_HPADD_") >= 0) lots += PositionGetDouble(POSITION_VOLUME);
   }
   return lots;
}

int SlotParkedCount()
{
   int n = 0;
   for(int k = 0; k < SLOT_MAX; k++)
   {
      if(k != gScAct && gScPark[k].used) n++;
      if(k != gSwAct && gSwPark[k].used) n++;
   }
   return n;
}
// v18.47: partial profit of a fast-recovery trade also goes to the bank in full
void FrcPartialToBank(const BasketState &st, double booked)
{
   if(booked <= 0.0 || SlotParkedCount() == 0) return;
   if(st.entryTag != "FRC" && !BasketHasTag(st.magic, "_FRC_")) return;
   gSlotPayBank += booked;
   SaveSlotBankGV();
}

// v18.45: account floating loss as % of balance
double AccDDPct()
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   return (bal > 0.0 && eq < bal) ? ((bal - eq) / bal * 100.0) : 0.0;
}

// v18.55: account loss at Max DD % -> no new risk in any engine (hedges, locks and exits go on)
bool AccDDStop() { return (InpMaxDDPct > 0.0 && AccDDPct() >= InpMaxDDPct); }
bool MaxDDStop() { return (AccDDStop() || RiskCapFull()); }
string StopTxt() // v18.57 which limit stops new trades
{
   if(AccDDStop()) return "DD " + DoubleToString(AccDDPct(), 0) + "% >= MAX " + DoubleToString(InpMaxDDPct, 0) + "%";
   return "TOTAL RISK " + DoubleToString(RiskNowPct(), 1) + "% / MAX " + DoubleToString(InpMaxTotalRiskPct, 1) + "%";
}

double GetEAOpenLots()
{
   double lots = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      bool sc = false;
      if(MagicSlot((ulong)PositionGetInteger(POSITION_MAGIC), sc) >= 0) lots += PositionGetDouble(POSITION_VOLUME);
   }
   return lots;
}

bool CanAddExposure(ulong magic, double lot)
{
   if(lot <= 0.0) return false;
   double eps = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP) * 0.1;
   if(InpMaxBasketLots > 0.0 && GetMagicOpenLots(magic) + lot > InpMaxBasketLots + eps) return false;   // 0 = unlimited
   if(InpMaxCombinedLots > 0.0 && GetEAOpenLots() + lot > InpMaxCombinedLots + eps) return false;      // 0 = unlimited
   return true;
}

//+------------------------------------------------------------------+
//| FAST ZERO-HANDLE INDICATOR HELPERS (EMA, ATR, RSI)               |
//+------------------------------------------------------------------+
double CalcFastEma(ENUM_TIMEFRAMES tf, int period, int shift)
{
   int bars = iBars(_Symbol, tf);
   int lookback = MathMin(bars - 1, shift + period * 3);
   if(lookback <= shift + 2) return 0.0;

   double k = 2.0 / (double)(period + 1);
   double ema = iClose(_Symbol, tf, lookback);
   if(ema <= 0.0) return 0.0;
   for(int i = lookback - 1; i >= shift; i--)
   {
      double c = iClose(_Symbol, tf, i);
      if(c > 0.0) ema = c * k + ema * (1.0 - k);
   }
   return ema;
}

double CalcFastAtr(ENUM_TIMEFRAMES tf, int period)
{
   if(iBars(_Symbol, tf) < period + 3) return 0.0;
   double sumTR = 0.0;
   int valid = 0;
   for(int i = 1; i <= period; i++)
   {
      double h  = iHigh(_Symbol, tf, i);
      double l  = iLow(_Symbol, tf, i);
      double pc = iClose(_Symbol, tf, i + 1);
      if(h <= 0.0 || l <= 0.0 || pc <= 0.0 || h < l) continue;
      double tr = MathMax(h - l, MathMax(MathAbs(h - pc), MathAbs(l - pc)));
      sumTR += tr;
      valid++;
   }
   return (valid > 0) ? sumTR / (double)valid : 0.0;
}

//+------------------------------------------------------------------+
//| v18.37 TREND CAPTURE HELPERS                                     |
//+------------------------------------------------------------------+
// Strong trend: HMM trending and at least SW_STRONG_MTF of 10 TFs closed beyond EMA21.
int StrongTrendDir()
{
   if(gHmmState != HMM_TRENDING) return 0;
   if(gMtfBullCount >= SW_STRONG_MTF) return 1;
   if(gMtfBearCount >= SW_STRONG_MTF) return -1;
   return 0;
}

int MtfInDir(int dir) { return (dir > 0) ? gMtfBullCount : ((dir < 0) ? gMtfBearCount : 0); }

// Pullback in trend on closed bar 1: EMA9/21 aligned, bar touched EMA9 zone, closed back
// with the trend, and not stretched more than 2 ATR from EMA21.
bool TrendPullbackOk(ENUM_TIMEFRAMES tf, int dir)
{
   double e9 = CalcFastEma(tf, 9, 1), e21 = CalcFastEma(tf, 21, 1), atr = CalcFastAtr(tf, 14);
   if(e9 <= 0.0 || e21 <= 0.0 || atr <= 0.0) return false;
   double o1 = iOpen(_Symbol, tf, 1), c1 = iClose(_Symbol, tf, 1);
   double h1 = iHigh(_Symbol, tf, 1), l1 = iLow(_Symbol, tf, 1);
   if(dir > 0) return (e9 > e21 && l1 <= e9 + 0.15 * atr && c1 > e9 && c1 > o1 && c1 - e21 <= 2.0 * atr);
   if(dir < 0) return (e9 < e21 && h1 >= e9 - 0.15 * atr && c1 < e9 && c1 < o1 && e21 - c1 <= 2.0 * atr);
   return false;
}

void NoteBlock(string why)
{
   gLastBlockWhy  = why;
   gLastBlockTime = TimeCurrent();
}

double CalcFastRsi(ENUM_TIMEFRAMES tf, int period, int shift)
{
   if(iBars(_Symbol, tf) < period + shift + 3) return 50.0;
   double gains = 0.0, losses = 0.0;
   for(int i = shift; i < shift + period; i++)
   {
      double diff = iClose(_Symbol, tf, i) - iClose(_Symbol, tf, i + 1);
      if(diff > 0.0) gains += diff;
      else           losses += (-diff);
   }
   if(losses <= 1e-9) return 100.0;
   double rs = gains / losses;
   return 100.0 - (100.0 / (1.0 + rs));
}

//+------------------------------------------------------------------+
//| ASSET PROFILE AUTO-CALIBRATION (XAUUSD / BTCUSD / FOREX)         |
//+------------------------------------------------------------------+
void CalibrateAssetProfile()
{
   string sym = _Symbol;
   StringToUpper(sym);

   gIsCrypto = (StringFind(sym, "BTC") >= 0 || StringFind(sym, "ETH") >= 0 ||
                StringFind(sym, "SOL") >= 0 || StringFind(sym, "XRP") >= 0);
   gIsGold   = (StringFind(sym, "XAU") >= 0 || StringFind(sym, "GOLD") >= 0);

   long marginMode = AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   gIsHedgingAccount = (marginMode == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);

   gEffScalpStepPts  = InpScalpStepPts;
   gEffSwingStepPts  = InpSwingStepPts;
   gEffKalmanRidePts = InpKalmanRidePts;
   gEffMinRvol       = InpMinRvolThreshold;
   gAssetProfile     = "FOREX";

   if(!InpAutoCalibrateAsset) return;

   if(gIsGold)
   {
      gAssetProfile     = "GOLD";
      gEffScalpStepPts  = MathMax(InpScalpStepPts, 240);
      gEffSwingStepPts  = MathMax(InpSwingStepPts, 520);
      gEffKalmanRidePts = MathMax(InpKalmanRidePts, 200);
      gEffMinRvol       = MathMax(1.00, InpMinRvolThreshold);
   }
   else if(gIsCrypto)
   {
      gAssetProfile     = "CRYPTO";
      gEffScalpStepPts  = MathMax(InpScalpStepPts, 1800);
      gEffSwingStepPts  = MathMax(InpSwingStepPts, 4500);
      gEffKalmanRidePts = MathMax(InpKalmanRidePts, 1500);
      gEffMinRvol       = MathMax(0.95, InpMinRvolThreshold);
   }
   else
   {
      gAssetProfile     = "FOREX";
   }
}

//+------------------------------------------------------------------+
//| BASKET STATE & FAST CACHE                                        |
//+------------------------------------------------------------------+
void InitBasketState(BasketState &st, ulong magic, string tag, bool isScalp)
{
   st.magic            = magic;
   st.tag              = tag;
   st.isScalp          = isScalp;
   st.promotedToSwing  = false;
   st.trailArmed       = false;
   st.peakProfit       = 0.0;
   st.peakKalmanBuy    = 0.0;
   st.peakKalmanSell   = 0.0;
   st.zoneUpper        = 0.0;
   st.zoneLower        = 0.0;
   st.zoneInitDir      = 0;
   st.pruneArmed       = false;
   st.prunePeakNet     = 0.0;
   st.lastEntryTime    = 0;
   st.lastCloseTime    = 0;
   st.lastRecoveryTime = 0;
   st.lastPyramidTime  = 0;
   st.entryTag         = "NONE";
   st.statusText       = "READY";
}

void ResetZoneState(BasketState &st)
{
   st.zoneUpper       = 0.0;
   st.zoneLower       = 0.0;
   st.zoneInitDir     = 0;
   st.promotedToSwing = false;
}

string CoreGvKey(string suffix);
// v18.36: persist the armed trail peak so a restart does not restart the trail from zero
void SaveTrailPeakGV(const BasketState &st)
{
   if(!InpPersistStateGV) return;
   GlobalVariableSet(CoreGvKey(st.isScalp ? "SC_PKPL" : "SW_PKPL"), st.trailArmed ? st.peakProfit : 0.0);
}

void ResetTrailPeaks(BasketState &st)
{
   st.trailArmed     = false;
   st.peakProfit     = 0.0;
   st.peakKalmanBuy  = 0.0;
   st.peakKalmanSell = 0.0;
   if(!st.isScalp) gSwingPeakPx = 0.0; // v18.34
   if(st.isScalp) gScPartDone = false; else gSwPartDone = false; // v18.39
   if(st.isScalp) gScLiqDone = false; else gSwLiqDone = false;   // v18.43
   if(st.isScalp) { gScRideDir = 0; gScRideOff = 0; } else { gSwRideDir = 0; gSwRideOff = 0; } // v18.43 trend ride latch
   SaveTrailPeakGV(st);                 // v18.36
}

void ResetPruneState(BasketState &st)
{
   st.pruneArmed   = false;
   st.prunePeakNet = 0.0;
}

void ZeroBasketInfo(BasketInfo &b)
{
   b.totalCount    = 0;
   b.buyCount      = 0;
   b.sellCount     = 0;
   b.buyLots       = 0.0;
   b.sellLots      = 0.0;
   b.netPL         = 0.0;
   b.lastLot       = 0.0;
   b.lastDir       = 0;
   b.lastOpenPrice = 0.0;
   b.lastBuyPx     = 0.0;
   b.lastSellPx    = 0.0;
   b.lastBuyTime   = 0;
   b.lastSellTime  = 0;
   b.firstOpenTime = 0;
   b.lastOpenTime  = 0;
   b.avgBuyPrice   = 0.0;
   b.avgSellPrice  = 0.0;
}

void RefreshBasketCache()
{
   double sBuy[2][SLOT_MAX], sSell[2][SLOT_MAX];
   for(int k = 0; k < SLOT_MAX; k++)
   {
      ZeroBasketInfo(gCacheSc[k]);
      ZeroBasketInfo(gCacheSw[k]);
      sBuy[0][k] = 0.0; sBuy[1][k] = 0.0; sSell[0][k] = 0.0; sSell[1][k] = 0.0;
   }

   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      bool isSc = false;
      int  k = MagicSlot((ulong)PositionGetInteger(POSITION_MAGIC), isSc); // v18.45: every slot
      if(k < 0) continue;
      int e = isSc ? 0 : 1;

      BasketInfo b;
      if(isSc) b = gCacheSc[k]; else b = gCacheSw[k];

      int      pt    = (int)PositionGetInteger(POSITION_TYPE);
      double   vol   = PositionGetDouble(POSITION_VOLUME);
      double   openP = PositionGetDouble(POSITION_PRICE_OPEN);
      datetime oTime = (datetime)PositionGetInteger(POSITION_TIME);
      ulong    posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      double   pl    = PositionGetDouble(POSITION_PROFIT) +
                       (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP)) +
                       GetPositionEntryCommission(posId);

      b.totalCount++;
      b.netPL += pl;
      if(pt == POSITION_TYPE_BUY)
      {
         b.buyCount++;
         b.buyLots += vol;
         sBuy[e][k] += openP * vol;
      }
      else
      {
         b.sellCount++;
         b.sellLots += vol;
         sSell[e][k] += openP * vol;
      }

      if(b.firstOpenTime == 0 || oTime < b.firstOpenTime) b.firstOpenTime = oTime;
      if(oTime >= b.lastOpenTime)
      {
         b.lastOpenTime  = oTime;
         b.lastLot       = vol;
         b.lastDir       = (pt == POSITION_TYPE_BUY) ? 1 : -1;
         b.lastOpenPrice = openP;
      }
      if(pt == POSITION_TYPE_BUY  && oTime >= b.lastBuyTime)  { b.lastBuyTime  = oTime; b.lastBuyPx  = openP; }
      if(pt == POSITION_TYPE_SELL && oTime >= b.lastSellTime) { b.lastSellTime = oTime; b.lastSellPx = openP; }

      if(isSc) gCacheSc[k] = b; else gCacheSw[k] = b;
   }

   for(int k = 0; k < SLOT_MAX; k++)
   {
      if(gCacheSc[k].buyLots  > 0.0) gCacheSc[k].avgBuyPrice  = sBuy[0][k]  / gCacheSc[k].buyLots;
      if(gCacheSc[k].sellLots > 0.0) gCacheSc[k].avgSellPrice = sSell[0][k] / gCacheSc[k].sellLots;
      if(gCacheSw[k].buyLots  > 0.0) gCacheSw[k].avgBuyPrice  = sBuy[1][k]  / gCacheSw[k].buyLots;
      if(gCacheSw[k].sellLots > 0.0) gCacheSw[k].avgSellPrice = sSell[1][k] / gCacheSw[k].sellLots;
   }

   gBasketCacheValid = true;
}

void GetBasketInfo(ulong magic, BasketInfo &out)
{
   if(!gBasketCacheValid) RefreshBasketCache();
   bool isSc = false;
   int  k = MagicSlot(magic, isSc);
   if(k < 0) { ZeroBasketInfo(out); return; }
   if(isSc) out = gCacheSc[k];
   else     out = gCacheSw[k];
}

void ReconstructZoneState(BasketState &st)
{
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   if(b.totalCount == 0) { ResetZoneState(st); return; }
   if(st.zoneUpper > 0.0 && st.zoneLower > 0.0) return;

   double stepDist = GetRecoveryStepDist(st.isScalp); // v18.26 ATR-adaptive
   double refPx = (b.lastOpenPrice > 0.0) ? b.lastOpenPrice : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   st.zoneInitDir = (b.buyLots >= b.sellLots) ? 1 : -1;
   if(st.zoneInitDir > 0)
   {
      st.zoneUpper = refPx;
      st.zoneLower = refPx - stepDist;
   }
   else
   {
      st.zoneLower = refPx;
      st.zoneUpper = refPx + stepDist;
   }
}

//+------------------------------------------------------------------+
//| VPS RESTART SELF-HEALING (GLOBAL VARIABLES)                      |
//+------------------------------------------------------------------+
string InstanceKeyBase()
{
   long login = AccountInfoInteger(ACCOUNT_LOGIN);
   // Preserve v18.22 state keys for ordinary symbols during an upgrade.
   string legacy = "UQ1822_" + IntegerToString(login) + "_" + _Symbol + "_" +
                   IntegerToString((long)InpMagicScalp) + "_" + IntegerToString((long)InpMagicSwing);
   if(StringLen(legacy) <= 48) return legacy; // leaves room for suffix under MT5's 63-char limit

   // Long broker symbol names use a compact deterministic hash key.
   uint hash = 2166136261;
   string seed = _Symbol + "_" + IntegerToString((long)InpMagicScalp) + "_" + IntegerToString((long)InpMagicSwing);
   for(int i = 0; i < StringLen(seed); i++)
   {
      hash ^= (uint)StringGetCharacter(seed, i);
      hash *= 16777619;
   }
   return "UQ23_" + IntegerToString(login) + "_" + IntegerToString((long)hash);
}
string CoreGvKey(string suffix)     { return InstanceKeyBase() + "_C_" + suffix; }
string AdvHedgeGvKey(string suffix) { return InstanceKeyBase() + "_H_" + suffix; }

void SaveCoreStateGV()
{
   if(!InpPersistStateGV) return;
   GlobalVariableSet(CoreGvKey("PAUSED"),      gTradingPaused ? 1.0 : 0.0);
   GlobalVariableSet(CoreGvKey("SIDE"),        (double)gSideMode);
   GlobalVariableSet(CoreGvKey("SIDE_DAY"),    (double)gSideDay);
   GlobalVariableSet(CoreGvKey("PEAK_EQ"),     gPeakEquity);
   GlobalVariableSet(CoreGvKey("SC_ZUP"),      gScalp.zoneUpper);
   GlobalVariableSet(CoreGvKey("SC_ZDN"),      gScalp.zoneLower);
   GlobalVariableSet(CoreGvKey("SC_PROMO"),    gScalp.promotedToSwing ? 1.0 : 0.0);
   GlobalVariableSet(CoreGvKey("SW_ZUP"),      gSwing.zoneUpper);
   GlobalVariableSet(CoreGvKey("SW_ZDN"),      gSwing.zoneLower);
   GlobalVariableSet(CoreGvKey("PCL_SC"),      gPendingClosePLScalp);
   GlobalVariableSet(CoreGvKey("PCL_SW"),      gPendingClosePLSwing);
   GlobalVariableSet(CoreGvKey("DAY_EQ"),      gDayStartEquity);
   GlobalVariableSet(CoreGvKey("DAY_KEY"),     (double)gLastDayKey);
   GlobalVariableSet(CoreGvKey("DAY_HALT"),    gDailyHalted ? 1.0 : 0.0);
   GlobalVariableSet(CoreGvKey("SW_STRONG"),   gSwingStrong ? 1.0 : 0.0); // v18.34
   GlobalVariableSet(CoreGvKey("SW_PEAKPX"),   gSwingPeakPx);
   GlobalVariableSet(CoreGvKey("SC_PART"),     gScPartDone ? 1.0 : 0.0); // v18.39
   GlobalVariableSet(CoreGvKey("SW_PART"),     gSwPartDone ? 1.0 : 0.0);
   GlobalVariableSet(CoreGvKey("SC_PBK"),      gScPartBooked); // v18.40
   GlobalVariableSet(CoreGvKey("SW_PBK"),      gSwPartBooked);
   GlobalVariableSet(CoreGvKey("DAY_PLOCK"),   gDayProfitLocked ? 1.0 : 0.0); // v18.42
   GlobalVariableSet(CoreGvKey("PLOCK_PCT"),   gDayLockPct);                  // v18.43
   GlobalVariableSet(CoreGvKey("DAY_T"),       (double)gDayStartTime);
   GlobalVariableSet(CoreGvKey("DAY_DEP"),     gDayDepSeen);
   GlobalVariableSet(CoreGvKey("TRL_ADJ"),     gTrailAdj);
   GlobalVariableSet(CoreGvKey("TRL_ADJS"),    gTrailAdjSc);
   GlobalVariableSet(CoreGvKey("SC_HP"),       gScHp ? 1.0 : 0.0);
   GlobalVariableSet(CoreGvKey("SW_HP"),       gSwHp ? 1.0 : 0.0);
   GlobalVariableSet(CoreGvKey("SC_ESES"),     (double)gScEntSes);
   GlobalVariableSet(CoreGvKey("SC_EREG"),     (double)gScEntReg);
   GlobalVariableSet(CoreGvKey("SW_ESES"),     (double)gSwEntSes);
   GlobalVariableSet(CoreGvKey("SW_EREG"),     (double)gSwEntReg);
   GlobalVariableSet(CoreGvKey("SC_EBOL"),     (double)gScEntBol); // v18.50
   GlobalVariableSet(CoreGvKey("SW_EBOL"),     (double)gSwEntBol);
   GlobalVariableSet(CoreGvKey("SC_ELX"),      (double)gScEntLx); // v18.51
   GlobalVariableSet(CoreGvKey("SW_ELX"),      (double)gSwEntLx);
   GlobalVariableSet(CoreGvKey("SC_LIQ"),      gScLiqDone ? 1.0 : 0.0); // v18.43
   GlobalVariableSet(CoreGvKey("SC_RIDE"),     (double)gScRideDir);
   GlobalVariableSet(CoreGvKey("SW_RIDE"),     (double)gSwRideDir);
   GlobalVariableSet(CoreGvKey("SW_LIQ"),      gSwLiqDone ? 1.0 : 0.0);
   GlobalVariableSet(CoreGvKey("PPL_BK"),      gPplBooked);
   GlobalVariableSet(CoreGvKey("EQG_B"),       (double)gEqgBits);
   GlobalVariableSet(CoreGvKey("EQG_N"),       (double)gEqgN);
   GlobalVariableSet(CoreGvKey("SC_WLK"),      gScWasLock ? 1.0 : 0.0);
   GlobalVariableSet(CoreGvKey("TRL_ADJT"),    gTrailAdjTr);
   GlobalVariableSet(CoreGvKey("SC_EBIA"),     (double)gScEntBia);
   GlobalVariableSet(CoreGvKey("SW_EBIA"),     (double)gSwEntBia);
   GlobalVariableSet(CoreGvKey("SW_WLK"),      gSwWasLock ? 1.0 : 0.0);
   GlobalVariableSet(CoreGvKey("SC_RCV"),      gScRcv ? 1.0 : 0.0);
   GlobalVariableSet(CoreGvKey("SW_RCV"),      gSwRcv ? 1.0 : 0.0);
}

void LoadCoreStateGV()
{
   if(!InpPersistStateGV) return;
   if(GlobalVariableCheck(CoreGvKey("PAUSED")))   gTradingPaused         = (GlobalVariableGet(CoreGvKey("PAUSED")) > 0.5);
   if(GlobalVariableCheck(CoreGvKey("SIDE")))     gSideMode = (int)MathRound(GlobalVariableGet(CoreGvKey("SIDE")));
   if(gSideMode > 1 || gSideMode < -1) gSideMode = 0;
   if(GlobalVariableCheck(CoreGvKey("SIDE_DAY"))) gSideDay = (datetime)(long)MathRound(GlobalVariableGet(CoreGvKey("SIDE_DAY")));
   if(GlobalVariableCheck(CoreGvKey("PEAK_EQ")))  gPeakEquity            = MathMax(gPeakEquity, GlobalVariableGet(CoreGvKey("PEAK_EQ")));
   if(GlobalVariableCheck(CoreGvKey("SC_ZUP")))   gScalp.zoneUpper       = MathMax(0.0, GlobalVariableGet(CoreGvKey("SC_ZUP")));
   if(GlobalVariableCheck(CoreGvKey("SC_ZDN")))   gScalp.zoneLower       = MathMax(0.0, GlobalVariableGet(CoreGvKey("SC_ZDN")));
   if(GlobalVariableCheck(CoreGvKey("SC_PROMO"))) gScalp.promotedToSwing = (GlobalVariableGet(CoreGvKey("SC_PROMO")) > 0.5);
   if(GlobalVariableCheck(CoreGvKey("SW_ZUP")))   gSwing.zoneUpper       = MathMax(0.0, GlobalVariableGet(CoreGvKey("SW_ZUP")));
   if(GlobalVariableCheck(CoreGvKey("SW_ZDN")))   gSwing.zoneLower       = MathMax(0.0, GlobalVariableGet(CoreGvKey("SW_ZDN")));
   if(GlobalVariableCheck(CoreGvKey("PCL_SC")))   gPendingClosePLScalp   = GlobalVariableGet(CoreGvKey("PCL_SC"));
   if(GlobalVariableCheck(CoreGvKey("PCL_SW")))   gPendingClosePLSwing   = GlobalVariableGet(CoreGvKey("PCL_SW"));
   if(GlobalVariableCheck(CoreGvKey("DAY_EQ")))   gDayStartEquity        = MathMax(0.0, GlobalVariableGet(CoreGvKey("DAY_EQ")));
   if(GlobalVariableCheck(CoreGvKey("DAY_KEY")))  gLastDayKey            = (int)MathRound(GlobalVariableGet(CoreGvKey("DAY_KEY")));
   if(GlobalVariableCheck(CoreGvKey("DAY_HALT"))) gDailyHalted           = (GlobalVariableGet(CoreGvKey("DAY_HALT")) > 0.5);
   if(GlobalVariableCheck(CoreGvKey("SW_STRONG"))) gSwingStrong          = (GlobalVariableGet(CoreGvKey("SW_STRONG")) > 0.5); // v18.34
   if(GlobalVariableCheck(CoreGvKey("SW_PEAKPX"))) gSwingPeakPx          = GlobalVariableGet(CoreGvKey("SW_PEAKPX"));
   if(GlobalVariableCheck(CoreGvKey("SC_PART"))) gScPartDone = (GlobalVariableGet(CoreGvKey("SC_PART")) > 0.5); // v18.39
   if(GlobalVariableCheck(CoreGvKey("SW_PART"))) gSwPartDone = (GlobalVariableGet(CoreGvKey("SW_PART")) > 0.5);
   if(GlobalVariableCheck(CoreGvKey("SC_PBK")))  gScPartBooked = GlobalVariableGet(CoreGvKey("SC_PBK")); // v18.40
   if(GlobalVariableCheck(CoreGvKey("SW_PBK")))  gSwPartBooked = GlobalVariableGet(CoreGvKey("SW_PBK"));
   if(GlobalVariableCheck(CoreGvKey("DAY_PLOCK"))) gDayProfitLocked = (GlobalVariableGet(CoreGvKey("DAY_PLOCK")) > 0.5); // v18.42
   if(GlobalVariableCheck(CoreGvKey("PLOCK_PCT"))) gDayLockPct = GlobalVariableGet(CoreGvKey("PLOCK_PCT"));                 // v18.43
   if(GlobalVariableCheck(CoreGvKey("DAY_T")) && GlobalVariableGet(CoreGvKey("DAY_T")) > 0.0)
   {
      gDayStartTime = (datetime)(long)GlobalVariableGet(CoreGvKey("DAY_T"));
      gDayDepSeen   = GlobalVariableCheck(CoreGvKey("DAY_DEP")) ? GlobalVariableGet(CoreGvKey("DAY_DEP")) : 0.0;
   }
   if(GlobalVariableCheck(CoreGvKey("TRL_ADJ")))   gTrailAdj = GlobalVariableGet(CoreGvKey("TRL_ADJ"));
   if(GlobalVariableCheck(CoreGvKey("TRL_ADJS")))  gTrailAdjSc = GlobalVariableGet(CoreGvKey("TRL_ADJS"));
   if(GlobalVariableCheck(CoreGvKey("SC_HP")))     gScHp = (GlobalVariableGet(CoreGvKey("SC_HP")) > 0.5);
   if(GlobalVariableCheck(CoreGvKey("SW_HP")))     gSwHp = (GlobalVariableGet(CoreGvKey("SW_HP")) > 0.5);
   if(GlobalVariableCheck(CoreGvKey("SC_ESES")))   gScEntSes = (int)MathRound(GlobalVariableGet(CoreGvKey("SC_ESES")));
   if(GlobalVariableCheck(CoreGvKey("SC_EREG")))   gScEntReg = (int)MathRound(GlobalVariableGet(CoreGvKey("SC_EREG")));
   if(GlobalVariableCheck(CoreGvKey("SW_ESES")))   gSwEntSes = (int)MathRound(GlobalVariableGet(CoreGvKey("SW_ESES")));
   if(GlobalVariableCheck(CoreGvKey("SW_EREG")))   gSwEntReg = (int)MathRound(GlobalVariableGet(CoreGvKey("SW_EREG")));
   if(GlobalVariableCheck(CoreGvKey("SC_EBOL")))   gScEntBol = (int)MathRound(GlobalVariableGet(CoreGvKey("SC_EBOL"))); // v18.50
   if(GlobalVariableCheck(CoreGvKey("SW_EBOL")))   gSwEntBol = (int)MathRound(GlobalVariableGet(CoreGvKey("SW_EBOL")));
   if(GlobalVariableCheck(CoreGvKey("SC_ELX")))    gScEntLx = (int)MathRound(GlobalVariableGet(CoreGvKey("SC_ELX"))); // v18.51
   if(GlobalVariableCheck(CoreGvKey("SW_ELX")))    gSwEntLx = (int)MathRound(GlobalVariableGet(CoreGvKey("SW_ELX")));
   LxLoad();
   for(int bl = 0; bl < 6; bl++)
   {
      gBolLW[bl] = 0; gBolLL[bl] = 0; // v18.54: no counts of another symbol
      if(GlobalVariableCheck(CoreGvKey("BOLW" + IntegerToString(bl)))) gBolLW[bl] = (int)MathRound(GlobalVariableGet(CoreGvKey("BOLW" + IntegerToString(bl))));
      if(GlobalVariableCheck(CoreGvKey("BOLL" + IntegerToString(bl)))) gBolLL[bl] = (int)MathRound(GlobalVariableGet(CoreGvKey("BOLL" + IntegerToString(bl))));
   }
   if(GlobalVariableCheck(CoreGvKey("SC_LIQ")))    gScLiqDone = (GlobalVariableGet(CoreGvKey("SC_LIQ")) > 0.5); // v18.43
   if(GlobalVariableCheck(CoreGvKey("SC_RIDE")))   gScRideDir = (int)MathRound(GlobalVariableGet(CoreGvKey("SC_RIDE")));
   if(GlobalVariableCheck(CoreGvKey("SW_RIDE")))   gSwRideDir = (int)MathRound(GlobalVariableGet(CoreGvKey("SW_RIDE")));
   if(GlobalVariableCheck(CoreGvKey("SW_LIQ")))    gSwLiqDone = (GlobalVariableGet(CoreGvKey("SW_LIQ")) > 0.5);
   if(GlobalVariableCheck(CoreGvKey("PPL_BK")))    gPplBooked = GlobalVariableGet(CoreGvKey("PPL_BK"));
   if(GlobalVariableCheck(CoreGvKey("EQG_B")))     gEqgBits = (long)MathRound(GlobalVariableGet(CoreGvKey("EQG_B")));
   if(GlobalVariableCheck(CoreGvKey("EQG_N")))     gEqgN = (int)MathRound(GlobalVariableGet(CoreGvKey("EQG_N")));
   if(GlobalVariableCheck(CoreGvKey("SC_WLK")))    gScWasLock = (GlobalVariableGet(CoreGvKey("SC_WLK")) > 0.5);
   if(GlobalVariableCheck(CoreGvKey("TRL_ADJT")))  gTrailAdjTr = GlobalVariableGet(CoreGvKey("TRL_ADJT"));
   if(GlobalVariableCheck(CoreGvKey("SC_EBIA")))   gScEntBia = (int)MathRound(GlobalVariableGet(CoreGvKey("SC_EBIA")));
   if(GlobalVariableCheck(CoreGvKey("SW_EBIA")))   gSwEntBia = (int)MathRound(GlobalVariableGet(CoreGvKey("SW_EBIA")));
   if(GlobalVariableCheck(CoreGvKey("SW_WLK")))    gSwWasLock = (GlobalVariableGet(CoreGvKey("SW_WLK")) > 0.5);
   if(GlobalVariableCheck(CoreGvKey("SC_RCV")))    gScRcv = (GlobalVariableGet(CoreGvKey("SC_RCV")) > 0.5);
   if(GlobalVariableCheck(CoreGvKey("SW_RCV")))    gSwRcv = (GlobalVariableGet(CoreGvKey("SW_RCV")) > 0.5);
   // v18.36: restore armed trail peaks (an empty basket is reset on the first tick)
   if(GlobalVariableCheck(CoreGvKey("SC_PKPL")) && GlobalVariableGet(CoreGvKey("SC_PKPL")) > 0.0)
   { gScalp.trailArmed = true; gScalp.peakProfit = GlobalVariableGet(CoreGvKey("SC_PKPL")); }
   if(GlobalVariableCheck(CoreGvKey("SW_PKPL")) && GlobalVariableGet(CoreGvKey("SW_PKPL")) > 0.0)
   { gSwing.trailArmed = true; gSwing.peakProfit = GlobalVariableGet(CoreGvKey("SW_PKPL")); }
}

void SaveAdvHedgeStateGV()
{
   if(!InpPersistStateGV) return;
   GlobalVariableSet(AdvHedgeGvKey("RESCUE_BANK"), gScalpRescueBank);
   GlobalVariableSet(AdvHedgeGvKey("HARV_BANK"),   gHarvestNetBank);
   GlobalVariableSet(AdvHedgeGvKey("SC_LOCK"),     gScalpFreezeLocked ? 1.0 : 0.0);
   GlobalVariableSet(AdvHedgeGvKey("SW_LOCK"),     gSwingFreezeLocked ? 1.0 : 0.0);
   GlobalVariableSet(AdvHedgeGvKey("SC_RELOCK"),   gScalpFreezeRelockPx);
   GlobalVariableSet(AdvHedgeGvKey("SW_RELOCK"),   gSwingFreezeRelockPx);
   GlobalVariableSet(AdvHedgeGvKey("SC_RLDIR"),    (double)gScalpFreezeRelockDir);
   GlobalVariableSet(AdvHedgeGvKey("SW_RLDIR"),    (double)gSwingFreezeRelockDir);
   GlobalVariableSet(AdvHedgeGvKey("HSC_TIME"),    (double)gLastHarvestScalpTime);
   GlobalVariableSet(AdvHedgeGvKey("HSW_TIME"),    (double)gLastHarvestSwingTime);
   GlobalVariableSet(AdvHedgeGvKey("RES_TIME"),    (double)gLastRescueTime);
   GlobalVariableSet(AdvHedgeGvKey("SC_UWST"),     (double)gScalpUnwindStage);
   GlobalVariableSet(AdvHedgeGvKey("SW_UWST"),     (double)gSwingUnwindStage);
}

void LoadAdvHedgeStateGV()
{
   if(!InpPersistStateGV) return;
   if(GlobalVariableCheck(AdvHedgeGvKey("RESCUE_BANK"))) gScalpRescueBank      = MathMax(0.0, GlobalVariableGet(AdvHedgeGvKey("RESCUE_BANK")));
   if(GlobalVariableCheck(AdvHedgeGvKey("HARV_BANK")))   gHarvestNetBank       = MathMax(0.0, GlobalVariableGet(AdvHedgeGvKey("HARV_BANK")));
   if(GlobalVariableCheck(AdvHedgeGvKey("SC_LOCK")))     gScalpFreezeLocked    = (GlobalVariableGet(AdvHedgeGvKey("SC_LOCK")) > 0.5);
   if(GlobalVariableCheck(AdvHedgeGvKey("SW_LOCK")))     gSwingFreezeLocked    = (GlobalVariableGet(AdvHedgeGvKey("SW_LOCK")) > 0.5);
   if(GlobalVariableCheck(AdvHedgeGvKey("SC_RELOCK")))   gScalpFreezeRelockPx  = MathMax(0.0, GlobalVariableGet(AdvHedgeGvKey("SC_RELOCK")));
   if(GlobalVariableCheck(AdvHedgeGvKey("SW_RELOCK")))   gSwingFreezeRelockPx  = MathMax(0.0, GlobalVariableGet(AdvHedgeGvKey("SW_RELOCK")));
   if(GlobalVariableCheck(AdvHedgeGvKey("SC_RLDIR")))    gScalpFreezeRelockDir = (int)MathRound(GlobalVariableGet(AdvHedgeGvKey("SC_RLDIR")));
   if(GlobalVariableCheck(AdvHedgeGvKey("SW_RLDIR")))    gSwingFreezeRelockDir = (int)MathRound(GlobalVariableGet(AdvHedgeGvKey("SW_RLDIR")));
   if(GlobalVariableCheck(AdvHedgeGvKey("HSC_TIME")))    gLastHarvestScalpTime = (datetime)(long)GlobalVariableGet(AdvHedgeGvKey("HSC_TIME"));
   if(GlobalVariableCheck(AdvHedgeGvKey("HSW_TIME")))    gLastHarvestSwingTime = (datetime)(long)GlobalVariableGet(AdvHedgeGvKey("HSW_TIME"));
   if(GlobalVariableCheck(AdvHedgeGvKey("RES_TIME")))    gLastRescueTime = (datetime)(long)GlobalVariableGet(AdvHedgeGvKey("RES_TIME"));
   if(GlobalVariableCheck(AdvHedgeGvKey("SC_UWST")))     gScalpUnwindStage = (int)MathRound(GlobalVariableGet(AdvHedgeGvKey("SC_UWST")));
   if(GlobalVariableCheck(AdvHedgeGvKey("SW_UWST")))     gSwingUnwindStage = (int)MathRound(GlobalVariableGet(AdvHedgeGvKey("SW_UWST")));
}

bool IsBasketFreezeLocked(const BasketState &st) { return st.isScalp ? gScalpFreezeLocked : gSwingFreezeLocked; }
double GetBasketRelockPrice(const BasketState &st) { return st.isScalp ? gScalpFreezeRelockPx : gSwingFreezeRelockPx; }
int GetBasketRelockDir(const BasketState &st) { return st.isScalp ? gScalpFreezeRelockDir : gSwingFreezeRelockDir; }

void SetBasketFreezeLock(const BasketState &st, bool locked, double relockPx = 0.0, int relockDir = 0)
{
   if(st.isScalp)
   {
      gScalpFreezeLocked    = locked;
      gScalpFreezeRelockPx  = relockPx;
      gScalpFreezeRelockDir = relockDir;
   }
   else
   {
      gSwingFreezeLocked    = locked;
      gSwingFreezeRelockPx  = relockPx;
      gSwingFreezeRelockDir = relockDir;
   }
   if(locked) { if(st.isScalp) gScWasLock = true; else gSwWasLock = true; } // v18.43 equity guard
   // v18.32: a new lock or a full clear restarts the staged unlock
   if(locked || relockPx <= 0.0)
   {
      if(st.isScalp) gScalpUnwindStage = 0; else gSwingUnwindStage = 0;
   }
   SaveAdvHedgeStateGV();
}

int GetUnwindStage(const BasketState &st) { return st.isScalp ? gScalpUnwindStage : gSwingUnwindStage; }
void SetUnwindStage(const BasketState &st, int stage)
{
   if(st.isScalp) gScalpUnwindStage = stage; else gSwingUnwindStage = stage;
   SaveAdvHedgeStateGV();
}

//+------------------------------------------------------------------+
//| SELF-LEARNING ADAPTIVE MODULE WEIGHT PRUNING                     |
//+------------------------------------------------------------------+
//--- v18.32: setup learning survives restarts (per symbol + magic instance)
string TagGvKey(int i, string wl) { return InstanceKeyBase() + "_T" + IntegerToString(i) + wl; }

void RecalcTagWeight(int i)
{
   int tot = gTagStats[i].wins + gTagStats[i].losses;
   if(tot >= 3)
   {
      double wr = (double)gTagStats[i].wins / (double)tot;
      gTagStats[i].weight = MathMax(0.55, MathMin(1.35, 0.55 + wr * 0.80));
   }
   else gTagStats[i].weight = 1.0;
}

void SaveTagStatGV(int i)
{
   if(!InpPersistStateGV) return;
   GlobalVariableSet(TagGvKey(i, "W"), (double)gTagStats[i].wins);
   GlobalVariableSet(TagGvKey(i, "L"), (double)gTagStats[i].losses);
}

void InitAdaptiveTagWeights()
{
   string tags[TAG_MAX] = {
      "WK_E21", "WICKTR", "EMA21S", "TK_PULL",
      "CVD", "sPOC", "nPOC", "IMBAL",
      "DOM", "OB_FVG", "BPR", "CRT",
      "TRAP", "PA_PIN", "TL3", "TLB",
      "BRK_BOOM", "RE_TREND", "MISS_TR", "RUN_PULL",
      "SWP_POI", "SES_SWP", "SLV_BLT", "NY_ORB", "LDN_ORB",          // v18.42 SMC pack
      "OTE_FIB", "EQL_EQH", "H1C3", "IFVG_M1", "NEWS_CONT",
      "SQZ_BRK", "VWAP_RV", "NEWS_CAL", "NEWS_SHK",                   // v18.48
      "TICK_MOM"                                                       // v18.50
   };
   gTagStatCount = TAG_MAX;
   for(int i = 0; i < gTagStatCount; i++)
   {
      gTagStats[i].name   = tags[i];
      gTagStats[i].wins   = 0;
      gTagStats[i].losses = 0;
      gTagStats[i].weight = 1.0;
      gTagProbeDay[i]     = -1;
      gSesCapKey[i]       = -1;
      gSesCapCnt[i]       = 0;
      for(int c = 0; c < 8; c++)
      {
         gCtxW[i][c] = 0;
         gCtxL[i][c] = 0;
         if(InpPersistStateGV)
         {
            if(GlobalVariableCheck(TagGvKey(i, "C" + IntegerToString(c) + "W"))) gCtxW[i][c] = (int)MathRound(GlobalVariableGet(TagGvKey(i, "C" + IntegerToString(c) + "W")));
            if(GlobalVariableCheck(TagGvKey(i, "C" + IntegerToString(c) + "L"))) gCtxL[i][c] = (int)MathRound(GlobalVariableGet(TagGvKey(i, "C" + IntegerToString(c) + "L")));
         }
      }
      if(InpPersistStateGV)
      {
         if(GlobalVariableCheck(TagGvKey(i, "P"))) gTagProbeDay[i] = (int)MathRound(GlobalVariableGet(TagGvKey(i, "P"))); // v18.40
         if(GlobalVariableCheck(TagGvKey(i, "W"))) gTagStats[i].wins   = (int)MathRound(GlobalVariableGet(TagGvKey(i, "W")));
         if(GlobalVariableCheck(TagGvKey(i, "L"))) gTagStats[i].losses = (int)MathRound(GlobalVariableGet(TagGvKey(i, "L")));
         RecalcTagWeight(i);
      }
   }
   UpdateTopSetupLabel();
}

// v18.39: weak setup switch-off (one probe trade per day keeps its stats alive)
int TagIndex(string tag)
{
   if(tag == "") return -1;
   for(int i = 0; i < gTagStatCount; i++)
      if(StringFind(tag, gTagStats[i].name) >= 0) return i;
   return -1;
}

bool IsTagDisabled(string tag)
{
   if(!InpTagAutoOff) return false;
   int i = TagIndex(tag);
   if(i < 0) return false;
   int tot = gTagStats[i].wins + gTagStats[i].losses;
   if(tot < InpTagOffMinTrades || tot <= 0) return false;
   double wr = 100.0 * (double)gTagStats[i].wins / (double)tot;
   if(wr >= InpTagOffWinPct) return false;
   int today = (int)(TimeCurrent() / 86400);
   return (gTagProbeDay[i] == today); // probe already used today
}

void MarkTagEntry(string tag)
{
   int i = TagIndex(tag);
   if(i < 0) return;
   gTagProbeDay[i] = (int)(TimeCurrent() / 86400);
   if(InpPersistStateGV) GlobalVariableSet(TagGvKey(i, "P"), (double)gTagProbeDay[i]); // v18.40
}

//+------------------------------------------------------------------+
//| v18.42 LEARNING: per session / per regime win rate, trail tune   |
//+------------------------------------------------------------------+
int    LrnSesIdx()     { return (gCurrentSession == "LONDON") ? 1 : ((gCurrentSession == "NEWYORK") ? 2 : 0); }
int    LrnRegIdx()     { return (gHmmState == HMM_TRENDING) ? 3 : 4; }
int    SmcSesKey()     { return (int)(TimeCurrent() / 86400) * 10 + LrnSesIdx(); }
string LrnCtxName(int c)
{
   if(c == 0) return "ASIA";
   if(c == 1) return "LDN";
   if(c == 2) return "NY";
   if(c == 3) return "TREND";
   if(c == 4) return "RANGE";
   if(c == 5) return "WITH-BIAS";
   if(c == 6) return "MIXED-BIAS";
   return "VS-BIAS";
}

bool LrnCtxBad(int i, int c, double limPct)
{
   int tot = gCtxW[i][c] + gCtxL[i][c];
   if(tot < InpLrnMinTrades || tot <= 0) return false;
   return (100.0 * (double)gCtxW[i][c] / (double)tot < limPct);
}

// v18.43 bias context of a trade in direction dir: 5 with the D1/3D/W1 bias, 6 bias mixed, 7 against it
int LrnBiasIdx(int dir) { if(gHtfBias == 0 || dir == 0) return 6; return (dir == gHtfBias) ? 5 : 7; }

// true = this setup must not trade now (auto-off, bad in this session/regime/bias, session cap)
bool LrnBlocked(string tag, string &why, int dir = 0)
{
   if(IsTagDisabled(tag)) { why = "SETUP OFF " + tag; return true; }
   int i = TagIndex(tag);
   if(i < 0) return false;
   if(InpLrnSession && LrnCtxBad(i, LrnSesIdx(), InpLrnOffWinPct)) { why = "LEARN OFF " + tag + " " + LrnCtxName(LrnSesIdx()); return true; }
   if(InpLrnRegime  && LrnCtxBad(i, LrnRegIdx(), InpLrnOffWinPct)) { why = "LEARN OFF " + tag + " " + LrnCtxName(LrnRegIdx()); return true; }
   if(InpLrnBias && dir != 0 && LrnCtxBad(i, LrnBiasIdx(dir), InpLrnOffWinPct)) { why = "LEARN OFF " + tag + " " + LrnCtxName(LrnBiasIdx(dir)); return true; }
   if(InpSmcMaxPerSession > 0 && i >= 20 && i < 30 && gSesCapKey[i] == SmcSesKey() && gSesCapCnt[i] >= InpSmcMaxPerSession)
   { why = "SESSION CAP " + tag; return true; }
   return false;
}

double LrnLotFactor(string tag, int dir = 0)
{
   int i = TagIndex(tag);
   if(i < 0) return 1.0;
   if(InpLrnSession && LrnCtxBad(i, LrnSesIdx(), InpLrnHalfLotWinPct)) return 0.5;
   if(InpLrnRegime  && LrnCtxBad(i, LrnRegIdx(), InpLrnHalfLotWinPct)) return 0.5;
   if(InpLrnBias && dir != 0 && LrnCtxBad(i, LrnBiasIdx(dir), InpLrnHalfLotWinPct)) return 0.5;
   return 1.0;
}

void LrnMarkEntry(bool isScalp, string tag, int dir, bool countCap = true)
{
   if(isScalp) { gScEntSes = LrnSesIdx(); gScEntReg = LrnRegIdx(); gScEntBia = LrnBiasIdx(dir); }
   else        { gSwEntSes = LrnSesIdx(); gSwEntReg = LrnRegIdx(); gSwEntBia = LrnBiasIdx(dir); }
   if(isScalp) gScEntBol = gBolSt[0] + 1; else gSwEntBol = gBolSt[1] + 1; // v18.50 Bollinger state (learning)
   if(isScalp) gScEntLx = LxPack(dir); else gSwEntLx = LxPack(dir);       // v18.51 learning tags
   int jx = isScalp ? 0 : 1; // v18.43 journal snapshot
   gEntRoom[jx]   = (dir != 0) ? ((dir > 0) ? gRoomB : gRoomS) : -1.0;
   gEntSesStr[jx] = SesStrength();
   int i = countCap ? TagIndex(tag) : -1; // companion swing: snapshot only, no session-cap count
   if(i >= 0)
   {
      int k = SmcSesKey();
      if(gSesCapKey[i] != k) { gSesCapKey[i] = k; gSesCapCnt[i] = 0; }
      gSesCapCnt[i]++;
   }
   SaveCoreStateGV();
}

void LrnAddCtx(int i, int c, bool win)
{
   if(c < 0 || c > 7) return;
   if(win) gCtxW[i][c]++; else gCtxL[i][c]++;
   if(gCtxW[i][c] + gCtxL[i][c] > 100) { gCtxW[i][c] = (gCtxW[i][c] + 1) / 2; gCtxL[i][c] = (gCtxL[i][c] + 1) / 2; }
   if(InpPersistStateGV)
   {
      GlobalVariableSet(TagGvKey(i, "C" + IntegerToString(c) + "W"), (double)gCtxW[i][c]);
      GlobalVariableSet(TagGvKey(i, "C" + IntegerToString(c) + "L"), (double)gCtxL[i][c]);
   }
}

void LrnRecordCtx(bool isScalp, string tag, double netPL)
{
   int ses = isScalp ? gScEntSes : gSwEntSes;
   int reg = isScalp ? gScEntReg : gSwEntReg;
   int bia = isScalp ? gScEntBia : gSwEntBia;
   int bol = isScalp ? gScEntBol : gSwEntBol; // v18.50
   if(isScalp) gScEntBol = -1; else gSwEntBol = -1;
   if(bol >= 0 && bol <= 2) BolLearnAdd(isScalp ? 0 : 1, bol, netPL >= 0.0);
   int lxp = isScalp ? gScEntLx : gSwEntLx; // v18.51: clean win = profit without DCA / hedge / lock
   if(isScalp) gScEntLx = -1; else gSwEntLx = -1;
   if(FstIx(tag) < 0) LxLearnAdd(lxp, netPL > 0.0 && !(isScalp ? gScRcv : gSwRcv) && !(isScalp ? gScWasLock : gSwWasLock));
   if(isScalp) { gScEntSes = -1; gScEntReg = -1; gScEntBia = -1; } else { gSwEntSes = -1; gSwEntReg = -1; gSwEntBia = -1; }
   SaveCoreStateGV();
   int i = TagIndex(tag);
   if(i < 0 || ses < 0) return;
   LrnAddCtx(i, ses, netPL >= 0.0);
   LrnAddCtx(i, reg, netPL >= 0.0);
   if(bia >= 5) LrnAddCtx(i, bia, netPL >= 0.0); // v18.43
}

// Trail self-tune: after a normal trail exit, look 60 min later. Price ran on >= 1 ATR = trail was
// too tight (+2%); price came back >= 1 ATR = trail was right, tighten a little (-1%).
// Scalp: judged 15 min later against ATR(M5). Swing: 60 min later against ATR(M15). Steps are +/-1%.
double LrnTrailRetracePct(bool isScalp)
{
   if(!InpTrailSelfTune) return InpProfitRetracePct;
   double adj = isScalp ? gTrailAdjSc : gTrailAdj;
   return MathMax(InpTrailTuneMin, MathMin(InpTrailTuneMax, InpProfitRetracePct + adj));
}

// v18.43 trend trail: InpTrendTrailPct tuned by its own after-exit checks (30..85%)
double TrendTrailPct()
{
   if(!InpTrendTrailTune) return InpTrendTrailPct;
   return MathMax(30.0, MathMin(85.0, InpTrendTrailPct + gTrailAdjTr));
}

void LrnTrailNote(bool isScalp, int dir, bool trendRide = false)
{
   if(dir == 0) return;
   if(trendRide ? !InpTrendTrailTune : !InpTrailSelfTune) return;
   int k = trendRide ? 2 : (isScalp ? 0 : 1);
   gTtDir[k] = dir;
   gTtPx[k]  = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   gTtAtr[k] = (k == 0) ? CalcFastAtr(PERIOD_M5, 14) : GetAtrM15();
   gTtT[k]   = TimeCurrent();
}

void LrnTrailCheck()
{
   for(int k = 0; k < 3; k++)
   {
      int wait = (k == 0) ? 900 : 3600;
      if(gTtDir[k] == 0 || TimeCurrent() - gTtT[k] < wait) continue;
      double px = (gTtDir[k] > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(gTtAtr[k] > 0.0 && px > 0.0 && gTtPx[k] > 0.0)
      {
         double mv  = (px - gTtPx[k]) * (double)gTtDir[k];
         double cur = (k == 0) ? gTrailAdjSc : ((k == 1) ? gTrailAdj : gTrailAdjTr);
         double nxt = cur;
         if(mv >= gTtAtr[k])       nxt += 1.0;   // price ran on: trail was too tight
         else if(mv <= -gTtAtr[k]) nxt -= 1.0;   // price came back: trail was right, tighten a little
         if(k < 2) nxt = MathMax(InpTrailTuneMin - InpProfitRetracePct, MathMin(InpTrailTuneMax - InpProfitRetracePct, nxt));
         else      nxt = MathMax(30.0 - InpTrendTrailPct, MathMin(85.0 - InpTrendTrailPct, nxt));
         if(nxt != cur)
         {
            if(k == 0) gTrailAdjSc = nxt; else if(k == 1) gTrailAdj = nxt; else gTrailAdjTr = nxt;
            PrintFormat("TRAIL SELF-TUNE %s: trail now %.0f%% (after-exit move %.2f ATR)",
                        (k == 0) ? "SCALP" : ((k == 1) ? "SWING" : "TREND"),
                        (k < 2) ? LrnTrailRetracePct(k == 0) : TrendTrailPct(), mv / gTtAtr[k]);
            SaveCoreStateGV();
         }
      }
      gTtDir[k] = 0;
   }
}

// Scales a normalized base lot without applying the DD throttle a second time.
double ScaleLot(double base, double m)
{
   if(base <= 0.0 || MathAbs(m - 1.0) < 1e-9) return base;
   double mx = (InpMaxSingleLot > 0.0) ? MaxOrdLot() : MaxOrdLot() * 50.0; // v18.44: no cap -> split orders
   double v  = FloorLotToStep(MathMin(mx, base * m));
   return (v > 0.0) ? v : base;
}

double GetTagWeight(string tag)
{
   if(!InpUseAdaptiveWeights) return 1.0;
   for(int i = 0; i < gTagStatCount; i++)
   {
      if(StringFind(tag, gTagStats[i].name) >= 0)
         return gTagStats[i].weight;
   }
   return 1.0;
}

void RecordTagOutcome(string tag, double netPL)
{
   if(!InpUseAdaptiveWeights || tag == "" || tag == "NONE") return;
   for(int i = 0; i < gTagStatCount; i++)
   {
      if(StringFind(tag, gTagStats[i].name) >= 0)
      {
         if(netPL >= 0.0) gTagStats[i].wins++;
         else             gTagStats[i].losses++;

         // keep learning recent: halve old counts after 100 results
         if(gTagStats[i].wins + gTagStats[i].losses > 100)
         {
            gTagStats[i].wins   = (gTagStats[i].wins + 1) / 2;
            gTagStats[i].losses = (gTagStats[i].losses + 1) / 2;
         }
         RecalcTagWeight(i);
         SaveTagStatGV(i);
      }
   }
   UpdateTopSetupLabel();
}

void UpdateTopSetupLabel()
{
   int bestIdx = -1;
   double bestScore = -1.0;
   for(int i = 0; i < gTagStatCount; i++)
   {
      int tot = gTagStats[i].wins + gTagStats[i].losses;
      if(tot == 0) continue;
      double wr = (double)gTagStats[i].wins / (double)tot;
      double sc = wr * MathSqrt((double)tot);
      if(sc > bestScore) { bestScore = sc; bestIdx = i; }
   }
   if(bestIdx >= 0)
   {
      int tot = gTagStats[bestIdx].wins + gTagStats[bestIdx].losses;
      int wrPct = (int)MathRound(((double)gTagStats[bestIdx].wins / (double)tot) * 100.0);
      gTopSetupText = gTagStats[bestIdx].name + " (" + IntegerToString(wrPct) + "% / " + IntegerToString(tot) + ")";
   }
   else gTopSetupText = "LEARNING...";
}

//+------------------------------------------------------------------+
//| CSV TRADE JOURNAL & CHART SIGNAL ARROWS                          |
//+------------------------------------------------------------------+
void LogTradeJournalCSV(const BasketState &st, string reason, double netPL, double partBooked = 0.0)
{
   if(!InpLogCsvJournal) return;
   string fn = "UQ_Journal4_" + _Symbol + ".csv"; // v18.51: + LearnTags column -> new file
   bool exists = FileIsExist(fn);
   int h = FileOpen(fn, FILE_CSV | FILE_READ | FILE_WRITE | FILE_ANSI, ',');
   if(h == INVALID_HANDLE) return;

   FileSeek(h, 0, SEEK_END);
   if(!exists)
      FileWrite(h, "Time", "Symbol", "Engine", "EntryTag", "ExitReason", "NetPL", "Session", "HMM", "MTF_Bull", "MTF_Bear",
                "BiasAtEntry", "HtfBiasNow", "RoomAtEntryATR", "SessionStrength", "HighProb", "TrailPct", "AdrUsedPct", "WasLocked", "PartialBooked", "LearnTags");

   string hmmStr = (gHmmState == HMM_TRENDING) ? "TREND" : (gHmmState == HMM_PANIC ? "PANIC" : "RANGE");
   int jx  = st.isScalp ? 0 : 1;
   int bia = st.isScalp ? gScEntBia : gSwEntBia;
   string biaTxt = (bia == 5) ? "WITH" : ((bia == 6) ? "MIXED" : ((bia == 7) ? "AGAINST" : "-"));
   int ss = gEntSesStr[jx];
   FileWrite(h, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), _Symbol, st.tag, st.entryTag,
             reason, DoubleToString(netPL, 2), gCurrentSession, hmmStr, gMtfBullCount, gMtfBearCount,
             biaTxt, BiasName(gHtfBias), DoubleToString(gEntRoom[jx], 2), (ss > 0) ? "PRIME" : ((ss < 0) ? "ASIA" : "NORM"),
             (st.isScalp ? gScHp : gSwHp) ? "YES" : "NO", DoubleToString(gLastTrailPct[jx], 0),
             DoubleToString(gAdrUsedPct, 0), (st.isScalp ? gScWasLock : gSwWasLock) ? "YES" : "NO", DoubleToString(partBooked, 2),
             LxEntryTxt(st.isScalp ? gScEntLx : gSwEntLx)); // v18.51
   FileClose(h);
}

void DrawSignalArrow(string tag, int dir, double price)
{
   if(!InpDrawSignalArrows || price <= 0.0) return;
   gArrowCounter++;
   if(gArrowCounter > 200)
   {
      int oldId = gArrowCounter - 200;
      ObjectDelete(0, gPrefix + "ARR_" + IntegerToString(oldId));
   }

   string nm = gPrefix + "ARR_" + IntegerToString(gArrowCounter);
   ENUM_OBJECT oType = (dir > 0) ? OBJ_ARROW_BUY : OBJ_ARROW_SELL;
   if(ObjectCreate(0, nm, oType, 0, TimeCurrent(), price))
   {
      ObjectSetInteger(0, nm, OBJPROP_COLOR, (dir > 0) ? clrLime : clrTomato);
      ObjectSetInteger(0, nm, OBJPROP_WIDTH, 2);
      ObjectSetString(0, nm, OBJPROP_TOOLTIP, tag);
   }
}

void DrawHorizontalLine(string suffix, double price, color clr, ENUM_LINE_STYLE style, string label)
{
   if(!InpDrawPocLines || price <= 0.0) return;
   string nm = gPrefix + "LN_" + suffix;
   if(ObjectFind(0, nm) < 0)
      ObjectCreate(0, nm, OBJ_HLINE, 0, 0, price);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, price);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, style);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, label);
}

//+------------------------------------------------------------------+
//| 5 QUANT EQUATIONS (KALMAN, GARCH, HMM, MONTE CARLO, BAYESIAN)    |
//+------------------------------------------------------------------+
void UpdateKalmanFilter()
{
   double px = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(px <= 0.0) return;
   if(gKalmanPrice <= 0.0)
   {
      gKalmanPrice = px;
      gKalmanVar   = 1.0;
      gKalmanVel   = 0.0;
      return;
   }
   double prevK = gKalmanPrice;
   double Q = 0.015;
   double R = 0.35;
   double predVar = gKalmanVar + Q;
   double K = predVar / (predVar + R);
   gKalmanPrice = gKalmanPrice + K * (px - gKalmanPrice);
   gKalmanVar   = (1.0 - K) * predVar;
   gKalmanVel   = gKalmanPrice - prevK;
}

void UpdateGarchAndHmm()
{
   if(iBars(_Symbol, PERIOD_M15) < 40) return;
   double omega = 0.000001;
   double alpha = 0.10;
   double beta  = 0.85;
   double var   = 0.00001;
   double sumAbsRet = 0.0;

   for(int i = 30; i >= 1; i--)
   {
      double c0 = iClose(_Symbol, PERIOD_M15, i);
      double c1 = iClose(_Symbol, PERIOD_M15, i + 1);
      if(c0 <= 0.0 || c1 <= 0.0) continue;
      double r = (c0 - c1) / c1;
      var = omega + alpha * (r * r) + beta * var;
      sumAbsRet += MathAbs(r);
   }
   gGarchVol = MathSqrt(MathMax(var, 1e-12));
   double avgAbsRet = sumAbsRet / 30.0;

   double atr14 = CalcFastAtr(PERIOD_M15, 14);
   if(atr14 > 0.0) gAtrM15 = atr14; // v18.26 cache
   double cNow  = iClose(_Symbol, PERIOD_M15, 1);
   double c10   = iClose(_Symbol, PERIOD_M15, 11);
   double er    = 0.0;
   double path  = 0.0;
   for(int i = 1; i <= 10; i++)
      path += MathAbs(iClose(_Symbol, PERIOD_M15, i) - iClose(_Symbol, PERIOD_M15, i + 1));
   if(path > _Point) er = MathAbs(cNow - c10) / path;

   // v18.24 FIX1: the fixed-omega GARCH test flagged QUIET gold as PANIC. Use an ATR spike ratio.
   double atr100 = (iBars(_Symbol, PERIOD_M15) >= 105) ? CalcFastAtr(PERIOD_M15, 100) : 0.0;
   if(avgAbsRet > 0.0 && atr14 > 0.0 && atr100 > 0.0 && atr14 > atr100 * MathMax(1.0, InpPanicAtrRatio))
      gHmmState = HMM_PANIC;
   else if(er >= 0.35)
      gHmmState = HMM_TRENDING;
   else
      gHmmState = HMM_RANGING;
}

void UpdateMonteCarloProb()
{
   if(iBars(_Symbol, PERIOD_M15) < 35) return;
   double mean = 0.0, sq = 0.0;
   int n = 25;
   for(int i = 1; i <= n; i++)
   {
      double c0 = iClose(_Symbol, PERIOD_M15, i);
      double c1 = iClose(_Symbol, PERIOD_M15, i + 1);
      if(c0 <= 0.0 || c1 <= 0.0) continue;
      double r = (c0 - c1) / c1;
      mean += r;
      sq   += r * r;
   }
   mean /= (double)n;
   double sd = MathSqrt(MathMax(1e-12, (sq / (double)n) - (mean * mean)));
   double z = (mean * MathSqrt(6.0)) / MathMax(sd, 1e-9);
   double pBuy = 1.0 / (1.0 + MathExp(-1.65 * z));
   gMcWinProbBuy  = MathMax(0.05, MathMin(0.95, pBuy));
   gMcWinProbSell = 1.0 - gMcWinProbBuy;
}

//+------------------------------------------------------------------+
//| SESSIONS & ASIAN / PREVIOUS DAY RANGES (GMT-NORMALIZED)          |
//+------------------------------------------------------------------+
void UpdateSessionsAndRanges()
{
   datetime srvNow = TimeCurrent();
   long offsetSec = SrvGmtOffsetSec(); // v18.42: tester-safe
   datetime utcNow = srvNow - (datetime)offsetSec;

   MqlDateTime dt;
   TimeToStruct(utcNow, dt);
   int hr = dt.hour;

   if(hr >= 0 && hr < 7)       gCurrentSession = "ASIAN";
   else if(hr >= 7 && hr < 12) gCurrentSession = "LONDON";
   else if(hr >= 12 && hr < 21) gCurrentSession = "NEWYORK";
   else                         gCurrentSession = "ROLLOVER";

   if(iBars(_Symbol, PERIOD_D1) >= 2)
   {
      gPrevDayHigh = iHigh(_Symbol, PERIOD_D1, 1);
      gPrevDayLow  = iLow(_Symbol, PERIOD_D1, 1);
   }

   // Asian Session High/Low (00:00 - 07:00 UTC)
   if(iBars(_Symbol, PERIOD_M15) >= 100)
   {
      double aHi = 0.0, aLo = 0.0;
      for(int i = 1; i < 96; i++)
      {
         datetime bt = iTime(_Symbol, PERIOD_M15, i) - (datetime)offsetSec;
         MqlDateTime bdt;
         TimeToStruct(bt, bdt);
         if(bdt.day_of_year == dt.day_of_year && bdt.hour >= 0 && bdt.hour < 7)
         {
            double h = iHigh(_Symbol, PERIOD_M15, i);
            double l = iLow(_Symbol, PERIOD_M15, i);
            if(aHi <= 0.0 || h > aHi) aHi = h;
            if(aLo <= 0.0 || l < aLo) aLo = l;
         }
      }
      if(aHi > 0.0 && aLo > 0.0) { gAsianHigh = aHi; gAsianLow = aLo; }
   }
}

//+------------------------------------------------------------------+
//| INSTITUTIONAL VOLUME & ORDER FLOW SUITE + L2 DOM                 |
//+------------------------------------------------------------------+
void UpdateTickTapePressure()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid <= 0.0) return;
   if(gLastTickBid > 0.0 && bid != gLastTickBid)
   {
      gTickDirs[gTickHead] = (bid > gLastTickBid) ? 1 : -1;
      gTickHead = (gTickHead + 1) % 60;
      if(gTickCount < 60) gTickCount++;

      int buys = 0;
      for(int i = 0; i < gTickCount; i++)
         if(gTickDirs[i] > 0) buys++;
      gTapeBuyPct = (gTickCount > 0) ? ((double)buys / (double)gTickCount) * 100.0 : 50.0;
   }
   gLastTickBid = bid;
}

void UpdateDomOrderbook()
{
   if(!InpUseDomOrderbook || !gDomSubscribed) { gDomAvailable = false; gDomWallDir = 0; return; }
   MqlBookInfo book[];
   if(!MarketBookGet(_Symbol, book)) { gDomAvailable = false; gDomWallDir = 0; return; }

   int n = ArraySize(book);
   if(n < 2) { gDomAvailable = false; gDomWallDir = 0; return; }

   double bidVol = 0.0, askVol = 0.0;
   for(int i = 0; i < n; i++)
   {
      double v = (book[i].volume_real > 0.0) ? book[i].volume_real : (double)book[i].volume;
      if(book[i].type == BOOK_TYPE_BUY || book[i].type == BOOK_TYPE_BUY_MARKET) bidVol += v;
      else if(book[i].type == BOOK_TYPE_SELL || book[i].type == BOOK_TYPE_SELL_MARKET) askVol += v;
   }
   double tot = bidVol + askVol;
   if(tot <= 0.0) { gDomAvailable = false; gDomWallDir = 0; return; }

   gDomAvailable = true;
   gDomImbalance = (bidVol - askVol) / tot;
   if(gDomImbalance >= 0.25)       gDomWallDir = 1;
   else if(gDomImbalance <= -0.25) gDomWallDir = -1;
   else                            gDomWallDir = 0;
}

void UpdateInstitutionalVolumeSuite()
{
   if(!InpUseVolumeSuite || iBars(_Symbol, PERIOD_M5) < 60) return;

   // 1) Bar Buy vs Sell Volume Split (%) & Net Delta on M5 bar 1
   double h1 = iHigh(_Symbol, PERIOD_M5, 1);
   double l1 = iLow(_Symbol, PERIOD_M5, 1);
   double c1 = iClose(_Symbol, PERIOD_M5, 1);
   double v1 = GetEffectiveBarVol(PERIOD_M5, 1);
   double rng1 = MathMax(h1 - l1, _Point);
   double buyFrac = MathMax(0.0, MathMin(1.0, (c1 - l1) / rng1));
   gBuyVolPct   = buyFrac * 100.0;
   gSellVolPct  = 100.0 - gBuyVolPct;
   gNetBarDelta = v1 * (2.0 * buyFrac - 1.0);

   // 2) RVOL (20-bar)
   double avgVol = 0.0;
   for(int i = 2; i <= 21; i++) avgVol += GetEffectiveBarVol(PERIOD_M5, i);
   avgVol /= 20.0;
   gCurrentRvol = (avgVol > 0.0) ? (v1 / avgVol) : 1.0;

   // 3) CVD (30-bar) + CVD Divergence + 3-Bar Stacked Imbalance
   double cvdArr[32];
   double runCvd = 0.0;
   int buyImbCnt = 0, sellImbCnt = 0;
   for(int i = 30; i >= 1; i--)
   {
      double hi = iHigh(_Symbol, PERIOD_M5, i);
      double lo = iLow(_Symbol, PERIOD_M5, i);
      double cl = iClose(_Symbol, PERIOD_M5, i);
      double vl = GetEffectiveBarVol(PERIOD_M5, i);
      double bf = (hi > lo) ? ((cl - lo) / (hi - lo)) : 0.5;
      double dl = vl * (2.0 * bf - 1.0);
      runCvd += dl;
      cvdArr[i] = runCvd;
      if(i <= 3)
      {
         if(bf >= 0.72 && vl >= avgVol) buyImbCnt++;
         if(bf <= 0.28 && vl >= avgVol) sellImbCnt++;
      }
   }
   gCvdValue = runCvd;
   gStackedImbalDir = (buyImbCnt >= 3) ? 1 : ((sellImbCnt >= 3) ? -1 : 0);

   // CVD Divergence check over 12 bars
   gCvdDivDir = 0;
   double pNow = iClose(_Symbol, PERIOD_M5, 1);
   double pOld = iClose(_Symbol, PERIOD_M5, 12);
   if(pNow < pOld && cvdArr[1] > cvdArr[12])      gCvdDivDir = 1;  // Bullish absorption
   else if(pNow > pOld && cvdArr[1] < cvdArr[12]) gCvdDivDir = -1; // Bearish distribution

   // 4) CMF-20, MFI-14, OBV 10-Bar Trend
   double mfvSum = 0.0, vSum20 = 0.0;
   for(int i = 1; i <= 20; i++)
   {
      double hi = iHigh(_Symbol, PERIOD_M5, i);
      double lo = iLow(_Symbol, PERIOD_M5, i);
      double cl = iClose(_Symbol, PERIOD_M5, i);
      double vl = GetEffectiveBarVol(PERIOD_M5, i);
      double mfm = (hi > lo) ? (((cl - lo) - (hi - cl)) / (hi - lo)) : 0.0;
      mfvSum += mfm * vl;
      vSum20 += vl;
   }
   gCmf20 = (vSum20 > 0.0) ? (mfvSum / vSum20) : 0.0;

   double posMF = 0.0, negMF = 0.0;
   for(int i = 1; i <= 14; i++)
   {
      double tp0 = (iHigh(_Symbol, PERIOD_M5, i) + iLow(_Symbol, PERIOD_M5, i) + iClose(_Symbol, PERIOD_M5, i)) / 3.0;
      double tp1 = (iHigh(_Symbol, PERIOD_M5, i + 1) + iLow(_Symbol, PERIOD_M5, i + 1) + iClose(_Symbol, PERIOD_M5, i + 1)) / 3.0;
      double rawMF = tp0 * GetEffectiveBarVol(PERIOD_M5, i);
      if(tp0 > tp1) posMF += rawMF;
      else if(tp0 < tp1) negMF += rawMF;
   }
   gMfi14 = (negMF > 0.0) ? (100.0 - 100.0 / (1.0 + posMF / negMF)) : 100.0;

   double obvNow = 0.0, obv10 = 0.0;
   for(int i = 20; i >= 1; i--)
   {
      double cl0 = iClose(_Symbol, PERIOD_M5, i);
      double cl1 = iClose(_Symbol, PERIOD_M5, i + 1);
      double vl  = GetEffectiveBarVol(PERIOD_M5, i);
      if(cl0 > cl1) obvNow += vl; else if(cl0 < cl1) obvNow -= vl;
      if(i == 10) obv10 = obvNow;
   }
   gObvTrendDir = (obvNow > obv10) ? 1 : ((obvNow < obv10) ? -1 : 0);

   // 5) Session VWAP + Session Volume Profile (sPOC / sVAH / sVAL / LVN)
   double pvSum = 0.0, volSum = 0.0;
   double minP = 1e12, maxP = 0.0;
   int vpBars = 72; // ~6 hours of M5
   for(int i = 1; i <= vpBars; i++)
   {
      double hi = iHigh(_Symbol, PERIOD_M5, i);
      double lo = iLow(_Symbol, PERIOD_M5, i);
      double tp = (hi + lo + iClose(_Symbol, PERIOD_M5, i)) / 3.0;
      double vl = GetEffectiveBarVol(PERIOD_M5, i);
      pvSum  += tp * vl;
      volSum += vl;
      if(lo > 0.0 && lo < minP) minP = lo;
      if(hi > maxP) maxP = hi;
   }
   if(volSum > 0.0) gSessionVwap = pvSum / volSum;
   // v18.48: volume-weighted standard deviation around the VWAP (range reversion bands)
   if(volSum > 0.0 && gSessionVwap > 0.0)
   {
      double varSum = 0.0;
      for(int i = 1; i <= vpBars; i++)
      {
         double tp = (iHigh(_Symbol, PERIOD_M5, i) + iLow(_Symbol, PERIOD_M5, i) + iClose(_Symbol, PERIOD_M5, i)) / 3.0;
         varSum += GetEffectiveBarVol(PERIOD_M5, i) * (tp - gSessionVwap) * (tp - gSessionVwap);
      }
      gVwapSd = MathSqrt(MathMax(0.0, varSum / volSum));
   }

   if(!gOfProfileReady && maxP > minP + _Point) // v18.27: tick profile takes over when ready
   {
      const int BINS = 24;
      double binVol[24];
      ArrayInitialize(binVol, 0.0);
      double binStep = (maxP - minP) / (double)BINS;

      for(int i = 1; i <= vpBars; i++)
      {
         double tp = (iHigh(_Symbol, PERIOD_M5, i) + iLow(_Symbol, PERIOD_M5, i) + iClose(_Symbol, PERIOD_M5, i)) / 3.0;
         int idx = (int)MathFloor((tp - minP) / binStep);
         if(idx < 0) idx = 0;
         if(idx >= BINS) idx = BINS - 1;
         binVol[idx] += GetEffectiveBarVol(PERIOD_M5, i);
      }

      int pocIdx = 0, lvnIdx = 0;
      double maxBV = -1.0, minBV = 1e18;
      for(int b = 0; b < BINS; b++)
      {
         if(binVol[b] > maxBV) { maxBV = binVol[b]; pocIdx = b; }
         if(b > 1 && b < BINS - 2 && binVol[b] < minBV) { minBV = binVol[b]; lvnIdx = b; }
      }
      gSessionPoc = minP + (pocIdx + 0.5) * binStep;
      gLvnPrice   = minP + (lvnIdx + 0.5) * binStep;

      // 70% Value Area
      double targetV = volSum * 0.70;
      double accV = binVol[pocIdx];
      int up = pocIdx, dn = pocIdx;
      while(accV < targetV && (up < BINS - 1 || dn > 0))
      {
         double vUp = (up < BINS - 1) ? binVol[up + 1] : -1.0;
         double vDn = (dn > 0)        ? binVol[dn - 1] : -1.0;
         if(vUp >= vDn && up < BINS - 1) { up++; accV += binVol[up]; }
         else if(dn > 0)                 { dn--; accV += binVol[dn]; }
         else break;
      }
      gSessionVah = minP + (up + 1.0) * binStep;
      gSessionVal = minP + dn * binStep;
      DrawHorizontalLine("sPOC", gSessionPoc, clrAqua, STYLE_DOT, "Session POC");
   }

   // 6) Previous Day Naked POC (nPOC) from M15 bars
   if(iBars(_Symbol, PERIOD_M15) >= 200)
   {
      double pMax = 0.0, pMin = 1e12;
      double maxBarV = -1.0, bestTp = 0.0;
      for(int i = 96; i < 192; i++)
      {
         double vl = GetEffectiveBarVol(PERIOD_M15, i);
         double tp = (iHigh(_Symbol, PERIOD_M15, i) + iLow(_Symbol, PERIOD_M15, i) + iClose(_Symbol, PERIOD_M15, i)) / 3.0;
         if(vl > maxBarV) { maxBarV = vl; bestTp = tp; }
      }
      if(bestTp > 0.0)
      {
         gPrevDayNpoc = bestTp;
         DrawHorizontalLine("nPOC", gPrevDayNpoc, clrOrange, STYLE_DASH, "Prev Day nPOC");
      }
   }
}

//+------------------------------------------------------------------+
//| 10-TF EMA21 MATRIX (M1..3D..W1) & MULTI-TF WICK-RANGE TREND      |
//+------------------------------------------------------------------+
int CalcSynthetic3DEma21Dir()
{
   if(iBars(_Symbol, PERIOD_D1) < 90) return 0;
   double c3d[30];
   int cnt = 0;
   for(int i = 3; i + 2 < 90 && cnt < 30; i += 3)
   {
      // Use the last completed daily close in each completed 3-day block.
      c3d[cnt] = iClose(_Symbol, PERIOD_D1, i);
      cnt++;
   }
   if(cnt < 22) return 0;
   double k = 2.0 / 22.0;
   double ema = c3d[cnt - 1];
   for(int j = cnt - 2; j >= 0; j--) ema = c3d[j] * k + ema * (1.0 - k);
   double cur = iClose(_Symbol, PERIOD_D1, 0);
   if(cur > ema) return 1;
   if(cur < ema) return -1;
   return 0;
}

void UpdateMtfEma21Matrix()
{
   ENUM_TIMEFRAMES tfs[9] = {
      PERIOD_M1, PERIOD_M3, PERIOD_M5, PERIOD_M15, PERIOD_M30,
      PERIOD_H1, PERIOD_H4, PERIOD_D1, PERIOD_W1
   };
   gMtfBullCount = 0;
   gMtfBearCount = 0;

   for(int i = 0; i < 8; i++)
   {
      double e21 = CalcFastEma(tfs[i], 21, 1);
      double c1  = iClose(_Symbol, tfs[i], 1);
      int dir = (e21 > 0.0 && c1 > e21) ? 1 : ((e21 > 0.0 && c1 < e21) ? -1 : 0);
      gMtfEmaDir[i] = dir;
      if(dir > 0) gMtfBullCount++; else if(dir < 0) gMtfBearCount++;
   }
   // Index 8 = Synthetic 3D, Index 9 = W1
   gMtfEmaDir[8] = CalcSynthetic3DEma21Dir();
   if(gMtfEmaDir[8] > 0) gMtfBullCount++; else if(gMtfEmaDir[8] < 0) gMtfBearCount++;

   double eW1 = CalcFastEma(PERIOD_W1, 21, 1);
   double cW1 = iClose(_Symbol, PERIOD_W1, 1);
   gMtfEmaDir[9] = (eW1 > 0.0 && cW1 > eW1) ? 1 : ((eW1 > 0.0 && cW1 < eW1) ? -1 : 0);
   if(gMtfEmaDir[9] > 0) gMtfBullCount++; else if(gMtfEmaDir[9] < 0) gMtfBearCount++;
}

//--- Wick Rejection -> Candle Range Close/Open Strong Trend ---
int CheckTfWickRangeTrend(ENUM_TIMEFRAMES tf, bool &atEma21)
{
   atEma21 = false;
   if(!InpUseWickRangeTrend || iBars(_Symbol, tf) < 60) return 0;

   double o1 = iOpen(_Symbol, tf, 1),  c1 = iClose(_Symbol, tf, 1);
   double h1 = iHigh(_Symbol, tf, 1),  l1 = iLow(_Symbol, tf, 1);
   double h2 = iHigh(_Symbol, tf, 2),  l2 = iLow(_Symbol, tf, 2);
   double o0 = iOpen(_Symbol, tf, 0),  c0 = iClose(_Symbol, tf, 0);

   double rng1 = h1 - l1;
   if(rng1 <= _Point * 5.0 || h2 <= l2) return 0;

   double loWick = MathMin(o1, c1) - l1;
   double hiWick = h1 - MathMax(o1, c1);
   double minW   = (InpMinWickRatioPct / 100.0) * rng1;
   double maxOpp = (InpMaxOppWickPct   / 100.0) * rng1;

   double e21 = CalcFastEma(tf, 21, 1);
   double atr = MathMax(CalcFastAtr(tf, 14), _Point * 10.0);

   // Bullish Wick Rejection + Close/Open sustained inside/above prior candle range
   bool bullCloseInRange = (c1 >= l2 && c1 <= h2) || (o0 >= l2 && o0 <= h2 && c0 > MathMin(o1, c1));
   if(loWick >= minW && hiWick <= maxOpp && c1 >= (l1 + rng1 * 0.55) && bullCloseInRange)
   {
      if(e21 > 0.0 && MathAbs(l1 - e21) <= atr * InpEma21TouchAtrMult) atEma21 = true;
      return 1;
   }

   // Bearish Wick Rejection + Close/Open sustained inside/below prior candle range
   bool bearCloseInRange = (c1 >= l2 && c1 <= h2) || (o0 >= l2 && o0 <= h2 && c0 < MathMax(o1, c1));
   if(hiWick >= minW && loWick <= maxOpp && c1 <= (h1 - rng1 * 0.55) && bearCloseInRange)
   {
      if(e21 > 0.0 && MathAbs(h1 - e21) <= atr * InpEma21TouchAtrMult) atEma21 = true;
      return -1;
   }
   return 0;
}

void UpdateMtfWickTrendMatrix()
{
   ENUM_TIMEFRAMES tfs[8] = {
      PERIOD_M1, PERIOD_M3, PERIOD_M5, PERIOD_M15,
      PERIOD_M30, PERIOD_H1, PERIOD_H4, PERIOD_D1
   };
   int bull = 0, bear = 0;
   gWickEma21Confl = false;
   for(int i = 0; i < 8; i++)
   {
      bool atE = false;
      gWickTfDir[i]     = CheckTfWickRangeTrend(tfs[i], atE);
      gWickTfAtEma21[i] = atE;
      if(gWickTfDir[i] > 0) bull++;
      else if(gWickTfDir[i] < 0) bear++;
      if(atE && gWickTfDir[i] != 0) gWickEma21Confl = true;
   }
   if(bull > bear && bull >= 1)      gWickConsensusDir = 1;
   else if(bear > bull && bear >= 1) gWickConsensusDir = -1;
   else                              gWickConsensusDir = 0;
}

int CheckEma21StructureBounce(ENUM_TIMEFRAMES tf)
{
   if(!InpUseEma21Scalp || iBars(_Symbol, tf) < 60) return 0;
   double e21 = CalcFastEma(tf, 21, 1);
   double atr = CalcFastAtr(tf, 14);
   if(e21 <= 0.0 || atr <= 0.0) return 0;

   double o1 = iOpen( _Symbol, tf, 1), c1 = iClose(_Symbol, tf, 1);
   double h1 = iHigh( _Symbol, tf, 1), l1 = iLow(  _Symbol, tf, 1);
   double l2 = iLow(  _Symbol, tf, 2), h2 = iHigh( _Symbol, tf, 2);
   double l4 = iLow(  _Symbol, tf, 4), h4 = iHigh( _Symbol, tf, 4);

   double nearTol = atr * InpEma21TouchAtrMult;

   // Bullish: higher low near EMA21 + bullish rejection close above EMA21
   if(MathAbs(l1 - e21) <= nearTol && c1 > e21 && c1 > o1 && MathMin(l1, l2) >= l4)
      return 1;
   // Bearish: lower high near EMA21 + bearish rejection close below EMA21
   if(MathAbs(h1 - e21) <= nearTol && c1 < e21 && c1 < o1 && MathMax(h1, h2) <= h4)
      return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| SMC / ICT / PLAYBOOK / CLASSIC PA SIGNAL MODULES                 |
//+------------------------------------------------------------------+
int CheckOrderBlockFvgSignal(ENUM_TIMEFRAMES tf)
{
   if(!InpUseSmcObFvg || iBars(_Symbol, tf) < 40) return 0;
   double h3 = iHigh(_Symbol, tf, 3), l3 = iLow(_Symbol, tf, 3);
   double h1 = iHigh(_Symbol, tf, 1), l1 = iLow(_Symbol, tf, 1);
   double c1 = iClose(_Symbol, tf, 1), o1 = iOpen(_Symbol, tf, 1);

   // Bullish FVG + OB reaction
   if(l1 > h3 && c1 > o1) return 1;
   // Bearish FVG + OB reaction
   if(h1 < l3 && c1 < o1) return -1;
   return 0;
}

int CheckBalancedPriceRangeSignal(ENUM_TIMEFRAMES tf)
{
   if(!InpUseSmcObFvg || iBars(_Symbol, tf) < 30) return 0;
   double c1 = iClose(_Symbol, tf, 1), o1 = iOpen(_Symbol, tf, 1);
   double h4 = iHigh(_Symbol, tf, 4), l4 = iLow(_Symbol, tf, 4);
   double h2 = iHigh(_Symbol, tf, 2), l2 = iLow(_Symbol, tf, 2);
   // Symmetric Bullish & Bearish BPR reclaim
   if(l2 > h4 && c1 > o1 && c1 > h2) return 1;
   if(h2 < l4 && c1 < o1 && c1 < l2) return -1;
   return 0;
}

int CheckCrtAndTrapSignal(ENUM_TIMEFRAMES tf)
{
   if(!InpUseCrtTrap || iBars(_Symbol, tf) < 30) return 0;
   double h2 = iHigh(_Symbol, tf, 2), l2 = iLow(_Symbol, tf, 2);
   double h1 = iHigh(_Symbol, tf, 1), l1 = iLow(_Symbol, tf, 1);
   double c1 = iClose(_Symbol, tf, 1);

   // Bullish CRT / Liquidity Sweep Trap below prior low & close back inside
   if(l1 < l2 && c1 > l2 && c1 > iOpen(_Symbol, tf, 1)) return 1;
   // Bearish CRT / Liquidity Sweep Trap above prior high & close back inside
   if(h1 > h2 && c1 < h2 && c1 < iOpen(_Symbol, tf, 1)) return -1;
   return 0;
}

int CheckClassicPA(ENUM_TIMEFRAMES tf, string &outTag)
{
   outTag = "";
   if(!InpUseClassicPA || iBars(_Symbol, tf) < 60) return 0;

   double o1 = iOpen(_Symbol, tf, 1), c1 = iClose(_Symbol, tf, 1);
   double h1 = iHigh(_Symbol, tf, 1), l1 = iLow(_Symbol, tf, 1);
   double o2 = iOpen(_Symbol, tf, 2), c2 = iClose(_Symbol, tf, 2);
   double rng = MathMax(h1 - l1, _Point);
   double body = MathAbs(c1 - o1);

   // Engulfing
   if(c1 > o1 && c2 < o2 && c1 > o2 && o1 <= c2) { outTag = "PA_PIN"; return 1; }
   if(c1 < o1 && c2 > o2 && c1 < o2 && o1 >= c2) { outTag = "PA_PIN"; return -1; }

   // Pinbar
   double loW = MathMin(o1, c1) - l1;
   double hiW = h1 - MathMax(o1, c1);
   if(loW > body * 2.0 && loW > rng * 0.55) { outTag = "PA_PIN"; return 1; }
   if(hiW > body * 2.0 && hiW > rng * 0.55) { outTag = "PA_PIN"; return -1; }

   // Trendline 3rd Touch (TL3) & Trendline Breakout (TLB)
   int loA = iLowest(_Symbol, tf, MODE_LOW, 15, 20);
   int loB = iLowest(_Symbol, tf, MODE_LOW, 15, 5);
   if(loA >= 0 && loB >= 0 && loA > loB)
   {
      double pA = iLow(_Symbol, tf, loA), pB = iLow(_Symbol, tf, loB);
      double slope = (pB - pA) / (double)(loA - loB);
      double proj  = pB + slope * (double)(loB - 1);
      double tol   = MathMax(CalcFastAtr(tf, 14) * 0.35, _Point * 15.0);
      if(InpUseTrendline3rd && slope > 0.0 && MathAbs(l1 - proj) <= tol && c1 > proj && c1 > o1)
      { outTag = "TL3"; return 1; }
      if(InpUseTrendlineBreak && slope > 0.0 && c2 > proj && c1 < proj - tol * 0.3)
      { outTag = "TLB"; return -1; }
   }

   int hiA = iHighest(_Symbol, tf, MODE_HIGH, 15, 20);
   int hiB = iHighest(_Symbol, tf, MODE_HIGH, 15, 5);
   if(hiA >= 0 && hiB >= 0 && hiA > hiB)
   {
      double pA = iHigh(_Symbol, tf, hiA), pB = iHigh(_Symbol, tf, hiB);
      double slope = (pB - pA) / (double)(hiA - hiB);
      double proj  = pB + slope * (double)(hiB - 1);
      double tol   = MathMax(CalcFastAtr(tf, 14) * 0.35, _Point * 15.0);
      if(InpUseTrendline3rd && slope < 0.0 && MathAbs(h1 - proj) <= tol && c1 < proj && c1 < o1)
      { outTag = "TL3"; return -1; }
      if(InpUseTrendlineBreak && slope < 0.0 && c2 < proj && c1 > proj + tol * 0.3)
      { outTag = "TLB"; return 1; }
   }
   return 0;
}

//+------------------------------------------------------------------+
//| BAYESIAN SWING ENGINE FUSION                                     |
//+------------------------------------------------------------------+
int EvaluateBayesianSwing(string &outTag)
{
   outTag = "SWG";
   if(iBars(_Symbol, PERIOD_M15) < 60) return 0;

   double bullPts = 0.0, bearPts = 0.0, maxPts = 0.0;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   // 1) MTF EMA21 10-TF Matrix (Weight 2.0)
   maxPts += 2.0;
   if(gMtfBullCount >= 6)      bullPts += 2.0 * ((double)gMtfBullCount / 10.0);
   else if(gMtfBearCount >= 6) bearPts += 2.0 * ((double)gMtfBearCount / 10.0);

   // 2) Multi-TF Wick-Range + EMA21 Confluence (Weight 2.2)
   double wWick = GetTagWeight(gWickEma21Confl ? "WK_E21" : "WICKTR") * (gWickEma21Confl ? 2.2 : 1.5);
   maxPts += wWick;
   if(gWickConsensusDir > 0)      { bullPts += wWick; outTag = gWickEma21Confl ? "WK_E21" : "WICKTR"; }
   else if(gWickConsensusDir < 0) { bearPts += wWick; outTag = gWickEma21Confl ? "WK_E21" : "WICKTR"; }

   // 3) SMC OB/FVG & BPR (Weight 1.6)
   int ob = CheckOrderBlockFvgSignal(PERIOD_M15);
   int bp = CheckBalancedPriceRangeSignal(PERIOD_M15);
   maxPts += 1.6;
   if(ob > 0) { bullPts += 1.0 * GetTagWeight("OB_FVG"); if(outTag == "SWG") outTag = "OB_FVG"; }
   if(ob < 0) { bearPts += 1.0 * GetTagWeight("OB_FVG"); if(outTag == "SWG") outTag = "OB_FVG"; }
   if(bp > 0) { bullPts += 0.6 * GetTagWeight("BPR");    if(outTag == "SWG") outTag = "BPR"; }
   if(bp < 0) { bearPts += 0.6 * GetTagWeight("BPR");    if(outTag == "SWG") outTag = "BPR"; }

   // 4) CRT / Liquidity Trap (Weight 1.2)
   int crt = CheckCrtAndTrapSignal(PERIOD_M15);
   maxPts += 1.2;
   if(crt > 0) { bullPts += 1.2 * GetTagWeight("CRT"); if(outTag == "SWG") outTag = "CRT"; }
   if(crt < 0) { bearPts += 1.2 * GetTagWeight("CRT"); if(outTag == "SWG") outTag = "CRT"; }

   // 5) Classic PA / TL3 / TLB (Weight 1.0)
   string paTag = "";
   int pa = CheckClassicPA(PERIOD_M15, paTag);
   maxPts += 1.0;
   if(pa > 0) { bullPts += 1.0 * GetTagWeight(paTag); if(outTag == "SWG") outTag = paTag; }
   if(pa < 0) { bearPts += 1.0 * GetTagWeight(paTag); if(outTag == "SWG") outTag = paTag; }

   // 6) Institutional Volume Suite (CVD, sPOC, VWAP, CMF, MFI, OBV, Stacked Imbal) (Weight 2.4)
   maxPts += 2.4;
   if(gCvdDivDir > 0)          bullPts += 0.7 * GetTagWeight("CVD");
   else if(gCvdDivDir < 0)     bearPts += 0.7 * GetTagWeight("CVD");
   if(gStackedImbalDir > 0)    bullPts += 0.5 * GetTagWeight("IMBAL");
   else if(gStackedImbalDir < 0) bearPts += 0.5 * GetTagWeight("IMBAL");
   if(gSessionVwap > 0.0 && bid > gSessionVwap && gCmf20 > 0.02 && gObvTrendDir > 0) bullPts += 0.6;
   if(gSessionVwap > 0.0 && bid < gSessionVwap && gCmf20 < -0.02 && gObvTrendDir < 0) bearPts += 0.6;
   if(gSessionPoc > 0.0 && bid > gSessionPoc)  bullPts += 0.3 * GetTagWeight("sPOC");
   if(gSessionPoc > 0.0 && bid < gSessionPoc)  bearPts += 0.3 * GetTagWeight("sPOC");
   if(gDomAvailable && gDomWallDir > 0)        bullPts += 0.3 * GetTagWeight("DOM");
   if(gDomAvailable && gDomWallDir < 0)        bearPts += 0.3 * GetTagWeight("DOM");

   gLastBayesBuy  = (maxPts > 0.0) ? MathMin(1.0, bullPts / maxPts) : 0.0;
   gLastBayesSell = (maxPts > 0.0) ? MathMin(1.0, bearPts / maxPts) : 0.0;
   gLastBayesTime = TimeCurrent(); // v18.42

   double reqScore = gEquityThrottled ? MathMin(0.85, InpSwingBayesThreshold + 0.10) : InpSwingBayesThreshold;
   // v18.37: in a strong trend the with-trend swing needs a slightly lower score (enter early)
   double reqBuy = reqScore, reqSell = reqScore;
   int sTd = StrongTrendDir();
   if(!gEquityThrottled && sTd > 0) reqBuy  = MathMax(0.50, reqScore - SW_TREND_BAYES_EASE);
   if(!gEquityThrottled && sTd < 0) reqSell = MathMax(0.50, reqScore - SW_TREND_BAYES_EASE);
   if(gLastBayesBuy >= reqBuy && gLastBayesBuy > gLastBayesSell + 0.12 && gMcWinProbBuy >= InpMcMinWinProb)
      return 1;
   if(gLastBayesSell >= reqSell && gLastBayesSell > gLastBayesBuy + 0.12 && gMcWinProbSell >= InpMcMinWinProb)
      return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| SAFE CLOSE & PARTIAL TRIM HELPERS                                |
//+------------------------------------------------------------------+
bool SafeTrimPositionLot(ulong magic, ulong ticket, double posVol, double &trimLot, double &realizedPL)
{
   realizedPL = 0.0;
   if(!PositionSelectByTicket(ticket)) return false;
   ulong posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   double beforeNet = GetPositionHistoryNetPL(posId);
   double beforeVol = PositionGetDouble(POSITION_VOLUME);
   if(beforeVol <= 0.0) return false;

   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   trimLot = FloorLotToStep(trimLot);
   if(trimLot < minLot) return false;

   trade.SetExpertMagicNumber(magic);
   SetAutoFilling(_Symbol);
   bool sent = false;
   if(trimLot >= beforeVol - stepLot * 0.5)
      sent = trade.PositionClose(ticket);
   else
   {
      double remain = beforeVol - trimLot;
      if(remain < minLot)
      {
         trimLot = FloorLotToStep(beforeVol - minLot);
         if(trimLot < minLot) return false;
      }
      sent = trade.PositionClosePartial(ticket, trimLot);
   }
   if(!sent || !TradeRetcodeSuccessful()) return false;

   if(PositionSelectByTicket(ticket))
   {
      double afterVol = PositionGetDouble(POSITION_VOLUME);
      double reduced = beforeVol - afterVol;
      if(reduced <= stepLot * 0.25) return false;
      trimLot = reduced;
   }
   else trimLot = beforeVol;

   realizedPL = GetPositionHistoryNetPL(posId) - beforeNet;
   gBasketCacheValid = false;
   return (trimLot > 0.0);
}

void CloseBasketSafe(BasketState &st, string reason)
{
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   int closedDir = (b.buyLots > b.sellLots) ? 1 : ((b.sellLots > b.buyLots) ? -1 : 0); // v18.37
   bool frcBasket = (st.entryTag == "FRC" || BasketHasTag(st.magic, "_FRC_")); // v18.47 fast-recovery trade
   bool     fstBasket = FstIs(st);       // v18.51 third engine
   datetime fstOpenT  = b.firstOpenTime;
   if(closedDir != 0) { if(st.isScalp) gScCloseDir = closedDir; else gSwCloseDir = closedDir; }
   else closedDir = st.isScalp ? gScCloseDir : gSwCloseDir; // v18.38: retry after a partial close
   double pendingPL = st.isScalp ? gPendingClosePLScalp : gPendingClosePLSwing;
   if(b.totalCount == 0 && MathAbs(pendingPL) < 0.000001)
   {
      ResetZoneState(st); ResetTrailPeaks(st); ResetPruneState(st);
      return;
   }

   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != st.magic) continue;

      ulong posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      bool sent = trade.PositionClose(ticket);
      bool accepted = sent && TradeRetcodeSuccessful();
      if(!PositionSelectByTicket(ticket))
      {
         // Add a position's complete realized history only after it is fully gone.
         pendingPL += GetPositionHistoryNetPL(posId);
         if(st.isScalp) gPendingClosePLScalp = pendingPL;
         else           gPendingClosePLSwing = pendingPL;
      }
      else if(!accepted || PositionGetDouble(POSITION_VOLUME) > 0.0)
      {
         st.statusText = "RETRY CLOSE: " + reason;
      }
   }

   gBasketCacheValid = false;
   RefreshBasketCache();
   GetBasketInfo(st.magic, b);
   SaveCoreStateGV();
   if(b.totalCount > 0)
   {
      gLastOrderFailTime = TimeCurrent();
      st.statusText = "RETRY CLOSE: " + reason;
      return;
   }

   double realizedPL = pendingPL;
   double stTot = 0.0;
   if(StopsOn() && StTotal(st, stTot)) realizedPL = stTot - (st.isScalp ? gScPartBooked : gSwPartBooked); // v18.56: legs the SL / TP closed earlier count too
   gLastCloseRealized = realizedPL; // v18.43: real booked $ (profit pays loser uses it, no estimate)
   // v18.45: part of every profitable close pays the losers of parked baskets
   if(realizedPL > 0.0 && StringFind(reason, "MANUAL") < 0 && StringFind(reason, "PAYS") < 0 && SlotParkedCount() > (fstBasket ? 1 : 0)) // v18.51: a FAST basket is itself in a slot
   {
      gSlotPayBank += realizedPL * (frcBasket ? 100.0 : SLOT_PAY_PCT) / 100.0; // v18.47: fast recovery pays all
      SaveSlotBankGV();
   }
   if(st.isScalp) gPendingClosePLScalp = 0.0;
   else           gPendingClosePLSwing = 0.0;
   // v18.37: profitable close while the trend is still strong -> re-enter on the next pullback
   if(realizedPL > 0.0 && closedDir != 0 && StrongTrendDir() == closedDir && !frcBasket && !fstBasket && // v18.47: not after a fast-recovery trade
      StringFind(reason, "MANUAL") < 0 && StringFind(reason, "FRIDAY") < 0)
   {
      if(st.isScalp) { gScReDir = closedDir; gScReExp = TimeCurrent() + (int)MathRound(RE_SCALP_MIN * 60.0 * ((ActiveBias() == closedDir) ? MathMax(1.0, InpBiasReScalpMult) : 1.0)); } // v18.43
      else           { gSwReDir = closedDir; gSwReExp = TimeCurrent() + RE_SWING_MIN * 60; }
   }
   if(st.isScalp) gScCloseDir = 0; else gSwCloseDir = 0;
   SaveCoreStateGV();
   double partBk = st.isScalp ? gScPartBooked : gSwPartBooked; // v18.40: partial profit belongs to this trade
   LogTradeJournalCSV(st, reason, realizedPL + partBk, partBk); // v18.43: before the entry snapshot is cleared; NetPL incl. partial
   RecordTagOutcome(st.entryTag, realizedPL + partBk);
   LrnRecordCtx(st.isScalp, st.entryTag, realizedPL + partBk); // v18.42
   if(fstBasket) FstOnClose(st, reason, realizedPL + partBk, closedDir, fstOpenT); // v18.51 own statistics
   if(!frcBasket && !fstBasket) EqgRecord(realizedPL + partBk, st.isScalp ? gScWasLock : gSwWasLock); // v18.43; v18.47: a fast-recovery trade never cuts the normal lot
   // v18.46 A: HP record (manual closes and the promo hand-over do not count)
   if((st.isScalp ? gScHp : gSwHp) && StringFind(reason, "MANUAL") < 0 && StringFind(reason, "PROMO") < 0)
      HppRecord(st.isScalp, st.isScalp ? gScEntReg : gSwEntReg,
                (realizedPL + partBk) > 0.0 && !(st.isScalp ? gScRcv : gSwRcv) && !(st.isScalp ? gScWasLock : gSwWasLock));
   if(st.isScalp) gScRcv = false; else gSwRcv = false;
   if(st.isScalp) gScWasLock = false; else gSwWasLock = false;
   if(st.isScalp) gScPartBooked = 0.0; else gSwPartBooked = 0.0;

   if(st.isScalp && realizedPL > 0.0 && InpUseCrossRescue && InpCrossRescuePct > 0.0)
   {
      gScalpRescueBank += realizedPL * (MathMin(100.0, InpCrossRescuePct) / 100.0);
      SaveAdvHedgeStateGV();
   }

   SetBasketFreezeLock(st, false, 0.0, 0);
   if(!st.isScalp) gSwingStrong = false; // v18.34
   if(st.isScalp) gScHp = false; else gSwHp = false; // v18.42
   st.lastCloseTime = TimeCurrent();
   st.statusText    = "CLOSED: " + reason;
   gStatusText      = "[" + st.tag + "] " + reason + " ($" + DoubleToString(realizedPL, 2) + ")";
   ResetZoneState(st);
   ResetTrailPeaks(st);
   ResetPruneState(st);
   st.entryTag = "NONE";
   SaveCoreStateGV();
}

//+------------------------------------------------------------------+
//| v18.22 ADVANCED INSTITUTIONAL HEDGING ENGINE (5 UPGRADES)        |
//+------------------------------------------------------------------+
//--- Upgrade 3A: Kaufman ER Choppy Market Zone Auto-Expansion ---
double GetDynamicZoneExpansionMult()
{
   if(!InpUseChopZoneExpand || InpChopZoneExpandMult <= 1.0) return 1.0;
   if(gHmmState == HMM_PANIC) return InpChopZoneExpandMult;
   if(iBars(_Symbol, PERIOD_M5) < 16) return 1.0;

   double cNow  = iClose(_Symbol, PERIOD_M5, 1);
   double cPrev = iClose(_Symbol, PERIOD_M5, 11);
   double netMove = MathAbs(cNow - cPrev);
   double pathSum = 0.0;
   for(int i = 1; i <= 10; i++)
      pathSum += MathAbs(iClose(_Symbol, PERIOD_M5, i) - iClose(_Symbol, PERIOD_M5, i + 1));

   if(pathSum <= _Point) return 1.0;
   double er = netMove / pathSum;
   return (er < 0.28) ? InpChopZoneExpandMult : 1.0;
}

//--- Upgrade 3B: Structure-Confirmed Anti-Whipsaw Hedge Filter ---
bool IsHedgeStructureConfirmed(int wantDir)
{
   if(!InpUseStructHedge) return true;
   if(iBars(_Symbol, PERIOD_M5) < 30 || iBars(_Symbol, PERIOD_M15) < 30) return false;

   double e21M5  = CalcFastEma(PERIOD_M5, 21, 1);
   double e21M15 = CalcFastEma(PERIOD_M15, 21, 1);
   double c1 = iClose(_Symbol, PERIOD_M5, 1);
   double o1 = iOpen(_Symbol, PERIOD_M5, 1);

   int hi5 = iHighest(_Symbol, PERIOD_M5, MODE_HIGH, 5, 2);
   int lo5 = iLowest(_Symbol, PERIOD_M5, MODE_LOW, 5, 2);
   double prevHi = (hi5 >= 0) ? iHigh(_Symbol, PERIOD_M5, hi5) : 0.0;
   double prevLo = (lo5 >= 0) ? iLow(_Symbol, PERIOD_M5, lo5) : 0.0;

   bool emaAligned = (wantDir > 0)
                     ? (e21M5 > 0.0 && c1 > e21M5 && c1 > o1 && (e21M15 <= 0.0 || c1 >= e21M15))
                     : (e21M5 > 0.0 && c1 < e21M5 && c1 < o1 && (e21M15 <= 0.0 || c1 <= e21M15));

   bool bosConfirm = (wantDir > 0 && prevHi > 0.0 && c1 > prevHi) ||
                     (wantDir < 0 && prevLo > 0.0 && c1 < prevLo);

   bool wickConfirm = (gWickTfDir[2] == wantDir || gWickTfDir[3] == wantDir);
   return (emaAligned || bosConfirm || wickConfirm);
}

//--- Upgrade 2: Exact Math-Based Hedge Sizing (No Blind Martingale) ---
double CalcMathHedgeLot(const BasketInfo &b, int wantDir, double stepDist, double oppNet, double baseL)
{
   double atrM15 = CalcFastAtr(PERIOD_M15, 14);
   double targetDist = MathMax(stepDist, MathMax(atrM15 * InpMathTargetAtrMult, 250.0 * _Point));

   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double stepLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;

   if(tickVal <= 0.0 || tickSize <= 0.0 || targetDist <= 0.0)
      return NormalizeLotTotal(baseL * InpHedgeMultiplier);

   double valPerLot = (targetDist / tickSize) * tickVal;
   if(valPerLot <= 0.0)
      return NormalizeLotTotal(baseL * InpHedgeMultiplier);

   double lossToRecover = MathMax(0.0, -b.netPL);
   double targetProfit  = MathMax(InpMathNetProfitUsd, (b.buyLots + b.sellLots) * 12.0);
   double currNetInDir  = (wantDir > 0) ? (b.buyLots - b.sellLots) : (b.sellLots - b.buyLots);

   double exactLot = ((lossToRecover + targetProfit) / valPerLot) - currNetInDir;
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxMult = MathMax(1.0, InpMathMaxMultCap);
   double maxCap = baseL * maxMult; // v18.43: no per-order cap (a big hedge is sent in several orders)
   double minFloor = MathMax(minLot, oppNet + stepLot);
   // If a safe hedge cannot fit inside the hard cap, reject it; never lift the cap.
   if(maxCap < minFloor || maxCap < minLot) return 0.0;
   double candidate = MathMax(minFloor, MathMin(maxCap, exactLot));
   return NormalizeLotTotal(candidate);
}

//--- Upgrade 1: Partial Liquidation / Hedge Harvesting (DD Chipping) ---
double SelLegPL(); // v18.43: defined further down

bool ManageHedgeHarvesting(BasketState &st, const BasketInfo &b)
{
   if(!InpUseHedgeHarvest || b.totalCount < 2 || b.buyLots <= 0.0 || b.sellLots <= 0.0) return false;
   if((TimeCurrent() - gLastOrderFailTime) < 10) return false;
   datetime lastH = st.isScalp ? gLastHarvestScalpTime : gLastHarvestSwingTime;
   if(InpHarvestCooldownSec > 0 && (TimeCurrent() - lastH) < InpHarvestCooldownSec) return false; // 0 = no wait
   if(!IsTradeExecutionAllowed() || !IsSpreadAcceptable()) return false;

   ulong  bestWinTk = 0, worstLoseTk = 0;
   double bestWinPL = 0.0, worstLosePL = 0.0, worstLoseVol = 0.0, bestWinVol = 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != st.magic) continue;

      ulong  posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      double pl    = PositionGetDouble(POSITION_PROFIT) +
                     (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP)) +
                     GetPositionEntryCommission(posId);
      double vol   = PositionGetDouble(POSITION_VOLUME);

      if(pl > bestWinPL)   { bestWinPL = pl; bestWinTk = tk; bestWinVol = vol; }
      if(pl < worstLosePL) { worstLosePL = pl; worstLoseTk = tk; worstLoseVol = vol; }
   }

   if(bestWinTk == 0 || worstLoseTk == 0 || bestWinTk == worstLoseTk) return false;
   if(bestWinPL < InpHarvestMinProfitUsd || worstLosePL >= -0.50 || worstLoseVol <= 0.0) return false;

   double keepFrac  = MathMax(5.0, MathMin(70.0, InpHarvestKeepPct)) / 100.0;
   double usableUsd = bestWinPL * (1.0 - keepFrac);
   double lossPerLot = MathAbs(worstLosePL) / worstLoseVol;
   if(lossPerLot <= 0.0) return false;

   double plannedTrim = MathMin(worstLoseVol, FloorLotToStep(usableUsd / lossPerLot));
   if(plannedTrim < SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN)) return false;
   if(bestWinPL - (plannedTrim * lossPerLot) <= 0.25 + SlipCushionUsd(bestWinVol + plannedTrim)) return false; // v18.43

   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   if(!PositionSelectByTicket(bestWinTk)) return false;
   ulong bestWinPosId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   double winHistoryBefore = GetPositionHistoryNetPL(bestWinPosId);
   if(!trade.PositionClose(bestWinTk) || !TradeRetcodeSuccessful() || PositionSelectByTicket(bestWinTk))
   { gLastOrderFailTime = TimeCurrent(); return false; }
   double actualWinPL = GetPositionHistoryNetPL(bestWinPosId) - winHistoryBefore;

   // v18.43: size the loser trim from the REAL booked win (deal history), not the estimate,
   // at the loser's current loss per lot, with the slippage cushion kept back.
   double actualTrim = 0.0;
   double realizedTrimPL = 0.0;
   bool trimOk = false;
   if(actualWinPL > 0.0 && PositionSelectByTicket(worstLoseTk))
   {
      double curVol = PositionGetDouble(POSITION_VOLUME);
      double curPL  = SelLegPL();
      double curLpl = (curVol > 0.0 && curPL < 0.0) ? -curPL / curVol : 0.0;
      double lplUse = MathMax(lossPerLot, curLpl);
      double budget = MathMin(actualWinPL * (1.0 - keepFrac), actualWinPL - 0.25 - SlipCushionUsd(plannedTrim));
      if(curVol > 0.0 && lplUse > 0.0 && budget > 0.0)
      {
         actualTrim = MathMin(MathMin(plannedTrim, curVol), FloorLotToStep(budget / lplUse));
         if(actualTrim >= SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN))
            trimOk = SafeTrimPositionLot(st.magic, worstLoseTk, curVol, actualTrim, realizedTrimPL);
      }
   }

   gBasketCacheValid = false;
   if(st.isScalp) gLastHarvestScalpTime = TimeCurrent();
   else           gLastHarvestSwingTime = TimeCurrent();

   if(trimOk)
   {
      double estNet = actualWinPL + realizedTrimPL;
      if(estNet > 0.0) gHarvestNetBank += estNet;
      SaveAdvHedgeStateGV();
      ResetTrailPeaks(st);
      st.statusText = "HARVEST +$" + DoubleToString(estNet, 2) + " (-" + DoubleToString(actualTrim, 2) + "L)";
      gStatusText   = "[" + st.tag + "] " + st.statusText;
   }
   else
   {
      if(actualWinPL > 0.0) gHarvestNetBank += actualWinPL;
      SaveAdvHedgeStateGV();
      st.statusText = "HARVEST WIN +$" + DoubleToString(actualWinPL, 2) + " (TRIM NOT DONE)";
      gStatusText   = "[" + st.tag + "] " + st.statusText;
   }
   return true;
}

//--- Upgrade 4A: Emergency 1:1 Drawdown Freeze Lock ---
bool ExecuteEmergencyFreezeLock(BasketState &st, const BasketInfo &b, string reasonTag)
{
   if(!InpUseFreezeLock || !gIsHedgingAccount) return false;
   if((TimeCurrent() - gLastOrderFailTime) < 10) return false;
   if(!IsTerminalTradeAllowed()) return false; // v18.31: a lock is risk-reducing, allowed during the DD halt

   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   double diff = b.buyLots - b.sellLots;

   if(MathAbs(diff) < stepLot * 0.5)
   {
      SetBasketFreezeLock(st, true, 0.0, 0);
      st.statusText = "1:1 FREEZE LOCKED (" + reasonTag + ")";
      gStatusText   = "[" + st.tag + "] " + st.statusText;
      return true;
   }

   int lockDir = (diff > 0.0) ? -1 : 1;
   // Freeze is a risk-neutralization order: bypass equity throttle, but never bypass hard caps.
   // v18.43: a net bigger than one order's max lot is locked in several orders (each <= max lot).
   double maxOrd = MaxOrdLot();
   double minOrd = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double needLot = MathRound(MathAbs(diff) / stepLot) * stepLot;
   if(maxOrd < stepLot || needLot < MathMax(minOrd, stepLot) - 1e-9)
   {
      st.statusText = "FREEZE BLOCKED: NET LOT BELOW MIN / CAP";
      return false;
   }
   ENUM_ORDER_TYPE oType = (lockDir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasMarginForLock(oType, MathMin(needLot, maxOrd)))
   {
      st.statusText = "FREEZE BLOCKED: MARGIN";
      return false;
   }

   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   string cmt = st.tag + "_FREEZE_" + (lockDir > 0 ? "B" : "S");
   double lockLot = 0.0;
   bool ok = false;
   for(int part = 0; part < 50 && needLot - lockLot >= stepLot * 0.5; part++)
   {
      double chunk = NormalizeLot(MathMin(needLot - lockLot, maxOrd), true);
      if(chunk <= 0.0) break;
      bool sent = (lockDir > 0)
                  ? trade.Buy(chunk, _Symbol, 0.0, 0.0, 0.0, cmt)
                  : trade.Sell(chunk, _Symbol, 0.0, 0.0, 0.0, cmt);
      if(!(sent && TradeRetcodeSuccessful())) break;
      lockLot += chunk;
      ok = true;
   }
   if(ok)
   {
      gBasketCacheValid = false;
      RefreshBasketCache();
      BasketInfo verify;
      GetBasketInfo(st.magic, verify);
      if(MathAbs(verify.buyLots - verify.sellLots) > stepLot * 0.51)
      {
         st.statusText = "FREEZE PARTIAL: NET EXPOSURE REMAINS";
         gLastOrderFailTime = TimeCurrent();
         return false;
      }
      SetBasketFreezeLock(st, true, 0.0, 0);
      ResetTrailPeaks(st);
      double px = (lockDir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      DrawSignalArrow("FREEZE", lockDir, px);
      st.statusText = "1:1 FREEZE LOCK " + DoubleToString(lockLot, 2) + "L";
      gStatusText   = "[" + st.tag + "] 1:1 FREEZE (" + reasonTag + ") DD=$" + DoubleToString(b.netPL, 2);
      return true;
   }
   gLastOrderFailTime = TimeCurrent();
   return false;
}

//--- v18.32 helpers for the staged unlock ---
// Closes up to maxLots of the winning side, only legs that are in profit. Returns lots closed.
double CloseWinnerLots(BasketState &st, int winDir, double maxLots, double &booked)
{
   booked = 0.0;
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   ulong  tks[];
   double vols[];
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != st.magic) continue;
      int pt = (int)PositionGetInteger(POSITION_TYPE);
      if((winDir > 0 && pt != POSITION_TYPE_BUY) || (winDir < 0 && pt != POSITION_TYPE_SELL)) continue;
      ulong posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      double pl = PositionGetDouble(POSITION_PROFIT) +
                  (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP)) +
                  GetPositionEntryCommission(posId);
      if(pl <= 0.0) continue;
      ArrayResize(tks, n + 1);
      ArrayResize(vols, n + 1);
      tks[n] = tk;
      vols[n] = PositionGetDouble(POSITION_VOLUME);
      n++;
   }
   double closed = 0.0;
   for(int k = 0; k < n; k++)
   {
      double remain = maxLots - closed;
      if(remain < minLot - 1e-9) break;
      double take = MathMin(vols[k], remain);
      double realized = 0.0;
      if(SafeTrimPositionLot(st.magic, tks[k], vols[k], take, realized))
      {
         closed += take;
         booked += realized;
      }
   }
   gBasketCacheValid = false;
   return closed;
}

// Trims the worst losing leg on loseDir using at most 'budget' dollars of booked profit.
bool TrimWorstLoser(BasketState &st, int loseDir, double budget, double &realized)
{
   realized = 0.0;
   if(budget <= 0.0) return false;
   ulong tk = 0;
   double wpl = 0.0, wvol = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != st.magic) continue;
      int pt = (int)PositionGetInteger(POSITION_TYPE);
      if((loseDir > 0 && pt != POSITION_TYPE_BUY) || (loseDir < 0 && pt != POSITION_TYPE_SELL)) continue;
      ulong posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      double pl = PositionGetDouble(POSITION_PROFIT) +
                  (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP)) +
                  GetPositionEntryCommission(posId);
      if(pl < wpl) { wpl = pl; tk = t; wvol = PositionGetDouble(POSITION_VOLUME); }
   }
   if(tk == 0 || wpl >= -1.0 || wvol <= 0.0) return false;
   double trim = budget / (MathAbs(wpl) / wvol);
   return SafeTrimPositionLot(st.magic, tk, wvol, trim, realized);
}

//--- Upgrade 4B: Manage Active 1:1 Freeze Lock, Smart Reversal Unwind & Re-Lock ---
// v18.45 faster unlock: a fresh high-probability signal (last 5 min) against the winning side
bool HpTurnAgainst(int winDir)
{
   datetime oppT  = (winDir > 0) ? gHpSigTimeS : gHpSigTimeB;
   datetime sameT = (winDir > 0) ? gHpSigTimeB : gHpSigTimeS;
   return (oppT > 0 && oppT > sameT && TimeCurrent() - oppT <= 300);
}

bool ManageFreezeLockAndUnwind(BasketState &st, const BasketInfo &b)
{
   if(!InpUseFreezeLock || b.totalCount == 0) return false;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   if(b.netPL >= MathMax(1.0, InpMathNetProfitUsd * 0.5))
   {
      CloseBasketSafe(st, "FREEZE UNWIND PROFIT");
      return true;
   }

   double relockPx  = GetBasketRelockPrice(st);
   int    relockDir = GetBasketRelockDir(st);
   if(!IsBasketFreezeLocked(st) && relockPx > 0.0 && relockDir != 0)
   {
      bool breached = (relockDir < 0 && bid <= relockPx) || (relockDir > 0 && ask >= relockPx);
      int  rix = RlkIx(st.magic);
      double rStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      if(rStep <= 0.0) rStep = 0.01;
      // v18.49: the broker relock order filled (basket even again) -> it is a lock again
      if(b.buyLots > 0.0 && MathAbs(b.buyLots - b.sellLots) < rStep * 0.5)
      { gRlkBreachT[rix] = 0; ExecuteEmergencyFreezeLock(st, b, "RELOCK ORDER FILLED"); return true; }
      if(breached)
      {
         // v18.49: the broker relock order fills at this price; the EA locks at market only if that order
         // is still waiting after RLK_WAIT_SEC (rejected / not triggered) - never twice
         if(RlkPendCount(st.magic) > 0)
         {
            if(gRlkBreachT[rix] == 0) gRlkBreachT[rix] = TimeCurrent();
            if(TimeCurrent() - gRlkBreachT[rix] < RLK_WAIT_SEC) { st.statusText = "RELOCK ORDER FILLING"; return true; }
            RlkPendDelete(st.magic);
         }
         gRlkBreachT[rix] = 0;
         gBasketCacheValid = false;
         RefreshBasketCache();
         BasketInfo fresh;
         GetBasketInfo(st.magic, fresh);
         if(fresh.totalCount > 0) ExecuteEmergencyFreezeLock(st, fresh, "RELOCK GUARD");
         return true;
      }
      gRlkBreachT[rix] = 0;
      RlkPendSync(st, b, relockPx, relockDir); // v18.49 broker relock order at the relock price

      // v18.32 staged unlock, step 2: bank the rest of the winning side once M15 confirms too
      if(GetUnwindStage(st) == 1 && (TimeCurrent() - gLastOrderFailTime) >= 10 && IsTradeExecutionAllowed())
      {
         // v18.49: the rest goes once the M15 structure turned the other way too (H4 structure not still
         // with the winning side), or on a fresh HP signal the other way
         bool go = (StructDirC(PERIOD_M15) == -relockDir && StructDirC(PERIOD_H4) != relockDir) || HpTurnAgainst(relockDir);
         if(go)
         {
            double booked2 = 0.0;
            double closed2 = CloseWinnerLots(st, relockDir, 1e9, booked2);
            if(closed2 > 0.0)
            {
               double trimPL2 = 0.0;
               if(booked2 > 0.0) TrimWorstLoser(st, -relockDir, booked2 * 0.75, trimPL2);
               SetUnwindStage(st, 2);
               ResetTrailPeaks(st);
               st.statusText = "UNWIND 2/2 BANKED +$" + DoubleToString(booked2 + trimPL2, 2);
               gStatusText   = "[" + st.tag + "] " + st.statusText;
               return true;
            }
         }
         st.statusText = "UNWIND 1/2 | WAIT M15 STRUCTURE";
      }
      return false;
   }

   if(!IsBasketFreezeLocked(st)) return false;
   if((TimeCurrent() - gLastOrderFailTime) < 10) return true;
   if(!IsTradeExecutionAllowed() || !IsSpreadAcceptable()) return true;

   double buyPL = 0.0, sellPL = 0.0;
   ulong  worstBuyTk = 0, worstSellTk = 0;
   double worstBuyPL = 0.0, worstSellPL = 0.0, worstBuyVol = 0.0, worstSellVol = 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != st.magic) continue;

      ulong  posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      double pl    = PositionGetDouble(POSITION_PROFIT) +
                     (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP)) +
                     GetPositionEntryCommission(posId);
      double vol   = PositionGetDouble(POSITION_VOLUME);
      int    pt    = (int)PositionGetInteger(POSITION_TYPE);

      if(pt == POSITION_TYPE_BUY)
      {
         buyPL += pl;
         if(pl < worstBuyPL) { worstBuyPL = pl; worstBuyTk = tk; worstBuyVol = vol; }
      }
      else
      {
         sellPL += pl;
         if(pl < worstSellPL) { worstSellPL = pl; worstSellTk = tk; worstSellVol = vol; }
      }
   }

   int    winDir = (buyPL > sellPL) ? 1 : -1;
   double winPL  = (winDir > 0) ? buyPL : sellPL;
   if(winPL < InpUnwindMinProfitUsd) { st.statusText = "1:1 FROZEN | WAIT UNWIND"; return true; }

   // v18.49 unlock on price structure (indicators only confirm): the M5 structure turned against the
   // winning side (body close past its last swing, or LH/LL) and the H1 structure is not still with it.
   // A fresh HP signal the other way confirms too and banks the whole winning side at once.
   bool hpTurn = HpTurnAgainst(winDir);
   bool revConfirmed = (StructDirC(PERIOD_M5) == -winDir && StructDirC(PERIOD_H1) != winDir) || hpTurn;
   if(!revConfirmed) { st.statusText = "1:1 FROZEN | WIN +$" + DoubleToString(winPL, 1); return true; }

   // v18.32 staged unlock, step 1: bank only part of the winning side now; the rest waits
   // for an M15 confirmation (step 2). The relock guard covers both steps.
   double winLots = (winDir > 0) ? b.buyLots : b.sellLots;
   double stage1Lots = hpTurn ? winLots : winLots * UNWIND_STAGE1_FRAC; // v18.45 HP turn: all at once
   if(stage1Lots < SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN)) stage1Lots = winLots; // too small to split
   double bookedSum = 0.0;
   double closedLots = CloseWinnerLots(st, winDir, stage1Lots, bookedSum);
   if(closedLots <= 0.0)
   {
      gLastOrderFailTime = TimeCurrent();
      st.statusText = "1:1 FROZEN | UNWIND RETRY";
      return true;
   }
   if(bookedSum <= 0.0)
   {
      // Some winner legs may already be gone: never keep a stale 1:1 lock flag.
      gBasketCacheValid = false;
      RefreshBasketCache();
      BasketInfo remainingAfterClose;
      GetBasketInfo(st.magic, remainingAfterClose);
      SetBasketFreezeLock(st, false, 0.0, 0);
      bool relockedAfterPartial = (remainingAfterClose.totalCount > 0) &&
                                  ExecuteEmergencyFreezeLock(st, remainingAfterClose, "PARTIAL UNWIND RECOVERY");
      if(!relockedAfterPartial)
      {
         gLastOrderFailTime = TimeCurrent();
         st.statusText = "PARTIAL UNWIND - FREEZE RECONCILED; NET EXPOSURE ACTIVE";
      }
      else st.statusText = "PARTIAL UNWIND - REMAINING EXPOSURE RE-LOCKED";
      return true;
   }

   ulong  loseTk  = (winDir > 0) ? worstSellTk  : worstBuyTk;
   double losePL  = (winDir > 0) ? worstSellPL  : worstBuyPL;
   double loseVol = (winDir > 0) ? worstSellVol : worstBuyVol;
   if(loseTk > 0 && losePL < -1.0 && loseVol > 0.0)
   {
      double trimLot = (bookedSum * 0.75) / (MathAbs(losePL) / loseVol);
      double realizedTrimPL = 0.0;
      if(!SafeTrimPositionLot(st.magic, loseTk, loseVol, trimLot, realizedTrimPL))
      {
         gBasketCacheValid = false;
         RefreshBasketCache();
         BasketInfo remaining;
         GetBasketInfo(st.magic, remaining);
         SetBasketFreezeLock(st, false, 0.0, 0);
         bool relocked = (remaining.totalCount > 0) && ExecuteEmergencyFreezeLock(st, remaining, "UNWIND RECOVERY");
         if(!relocked)
         {
            gLastOrderFailTime = TimeCurrent();
            st.statusText = "UNWIND TRIM FAILED - EXPOSURE UNLOCKED; RECOVERY BLOCKED/RETRY";
         }
         else st.statusText = "UNWIND TRIM FAILED - EXPOSURE RE-LOCKED";
         return true;
      }
      bookedSum += realizedTrimPL;
   }

   double atrM15    = MathMax(CalcFastAtr(PERIOD_M15, 14), 150.0 * _Point);
   double guardDist = atrM15 * MathMax(0.4, InpUnwindRelockAtrMult);
   int hi6 = iHighest(_Symbol, PERIOD_M5, MODE_HIGH, 6, 1);
   int lo6 = iLowest(_Symbol, PERIOD_M5, MODE_LOW, 6, 1);
   double extHi = (hi6 >= 0) ? iHigh(_Symbol, PERIOD_M5, hi6) : ask;
   double extLo = (lo6 >= 0) ? iLow(_Symbol, PERIOD_M5, lo6) : bid;

   double nextRelockPx = (winDir > 0) ? (extHi + guardDist) : (extLo - guardDist);
   SetBasketFreezeLock(st, false, nextRelockPx, winDir);
   gBasketCacheValid = false;
   RefreshBasketCache();
   BasketInfo afterUw;
   GetBasketInfo(st.magic, afterUw);
   double winLeft = (winDir > 0) ? afterUw.buyLots : afterUw.sellLots;
   SetUnwindStage(st, (winLeft > 0.0) ? 1 : 2); // nothing left to bank -> already fully unwound
   ResetTrailPeaks(st);
   st.statusText = "UNWIND 1/2 BANKED +$" + DoubleToString(bookedSum, 2);
   gStatusText   = "[" + st.tag + "] " + st.statusText;
   return true;
}

//--- Upgrade 5: Scalp-to-Swing Cross-Rescue Profit Offset ---
bool TryScalpCrossRescueSwing(BasketState &st, const BasketInfo &b)
{
   if(!InpUseCrossRescue || st.isScalp || b.totalCount == 0 || b.netPL >= 0.0) return false;
   if(gScalpRescueBank < InpCrossRescueMinUsd) return false;
   if(IsBasketFreezeLocked(st)) return false; // v18.24 FIX2: never trim one side of a 1:1 lock
   if((TimeCurrent() - gLastRescueTime) < 20 || (TimeCurrent() - gLastOrderFailTime) < 10) return false;
   if(!IsTradeExecutionAllowed() || !IsSpreadAcceptable()) return false;

   ulong worstTk = 0; double worstPL = 0.0, worstVol = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != st.magic) continue;

      ulong  posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      double pl    = PositionGetDouble(POSITION_PROFIT) +
                     (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP)) +
                     GetPositionEntryCommission(posId);
      if(pl < worstPL) { worstPL = pl; worstTk = tk; worstVol = PositionGetDouble(POSITION_VOLUME); }
   }

   if(worstTk == 0 || worstPL >= -1.0 || worstVol <= 0.0) return false;
   double lossPerLot = MathAbs(worstPL) / worstVol;
   if(lossPerLot <= 0.0) return false;

   double actualTrim = (gScalpRescueBank * 0.90) / lossPerLot;
   if(FloorLotToStep(actualTrim) < SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN)) return false;

   double realizedTrimPL = 0.0;
   if(SafeTrimPositionLot(st.magic, worstTk, worstVol, actualTrim, realizedTrimPL))
   {
      double spent = MathMax(0.0, -realizedTrimPL);
      gScalpRescueBank  = MathMax(0.0, gScalpRescueBank - spent);
      gLastRescueTime   = TimeCurrent();
      gBasketCacheValid = false;
      SaveAdvHedgeStateGV();
      st.statusText = "SCALP RESCUED -" + DoubleToString(actualTrim, 2) + "L";
      gStatusText   = "[CROSS-RESCUE] Trimmed " + DoubleToString(actualTrim, 2) + "L Swing DD";
      return true;
   }
   gLastOrderFailTime = TimeCurrent();
   return false;
}

//+------------------------------------------------------------------+
//| DYNAMIC PARTIAL DD PRUNING (COMMISSION-AWARE)                    |
//+------------------------------------------------------------------+
void ManageDynamicPartialPruning(BasketState &st)
{
   if(!InpUsePartialPrune) return;
   if(IsBasketFreezeLocked(st)) { ResetPruneState(st); return; } // v18.24 FIX2
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   if(b.totalCount < 3 || b.netPL >= 0.0) { ResetPruneState(st); return; }
   // v18.46 fix: a one-sided HP basket with no DCA / hedge leg yet is run by the HP price trail only
   if((st.isScalp ? gScHp : gSwHp) && !(st.isScalp ? gScRcv : gSwRcv) && (b.buyLots <= 0.0 || b.sellLots <= 0.0)) { ResetPruneState(st); return; }

   ulong  worstTk = 0;
   double worstPL = 0.0, worstVol = 0.0, winLots = 0.0;
   ulong  winTickets[];
   int    winCount = 0;
   double winSum   = 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != st.magic) continue;

      ulong  posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      double pl    = PositionGetDouble(POSITION_PROFIT) +
                     (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP)) +
                     GetPositionEntryCommission(posId);

      if(pl < worstPL) { worstPL = pl; worstTk = tk; worstVol = PositionGetDouble(POSITION_VOLUME); }
      else if(pl > 0.0)
      {
         if(ArrayResize(winTickets, winCount + 1) != winCount + 1) continue;
         winTickets[winCount++] = tk;
         winSum += pl;
         winLots += PositionGetDouble(POSITION_VOLUME);
      }
   }

   double pairNet = winSum + worstPL;
   double pruneNeed = 1.50 + SlipCushionUsd(winLots + worstVol); // v18.43: cushion grows with the lots closed
   if(worstTk > 0 && winCount > 0 && pairNet >= pruneNeed)
   {
      if(!st.pruneArmed) { st.pruneArmed = true; st.prunePeakNet = pairNet; }
      if(pairNet > st.prunePeakNet) st.prunePeakNet = pairNet;

      double lockFloor = st.prunePeakNet * 0.72;
      if(pairNet <= lockFloor && pairNet > 0.0)
      {
         trade.SetExpertMagicNumber(st.magic);
         SetAutoFilling(_Symbol);
         // Bank profitable legs first; only realize the losing leg if all winner closes succeeded.
         bool pruneOk = true;
         for(int k = 0; k < winCount; k++)
         {
            if(!PositionSelectByTicket(winTickets[k])) continue;
            bool legOk = trade.PositionClose(winTickets[k]);
            if(!legOk || !TradeRetcodeSuccessful() || PositionSelectByTicket(winTickets[k])) pruneOk = false;
         }
         if(pruneOk)
         {
            bool loserClosed = trade.PositionClose(worstTk);
            pruneOk = loserClosed && TradeRetcodeSuccessful() && !PositionSelectByTicket(worstTk);
         }
         gBasketCacheValid = false;
         if(pruneOk)
         {
            st.statusText = "PRUNED DD +$" + DoubleToString(pairNet, 2);
            gStatusText   = "[" + st.tag + "] " + st.statusText;
            ResetPruneState(st);
         }
         else
         {
            gLastOrderFailTime = TimeCurrent();
            st.statusText = "PRUNE PARTIAL - VERIFY BASKET";
         }
      }
   }
   else if(st.pruneArmed) ResetPruneState(st);
}


//+------------------------------------------------------------------+
//| v18.43 HTF BIAS / H1+H4 / TREND ROOM / PROFIT PAYS LOSER / GUARDS |
//+------------------------------------------------------------------+
int SmcStructDir(ENUM_TIMEFRAMES tf);
int SmcSwings(ENUM_TIMEFRAMES tf, int look, bool high, double &px[], int &ix[], int maxN);

void EaNotify(string msg)
{
   if(!InpMobileAlerts) return;
   if(msg == gNotifyLast && TimeCurrent() - gNotifyLastT < 300) return; // same message at most every 5 min
   gNotifyLast  = msg;
   gNotifyLastT = TimeCurrent();
   Print("DQ ALERT: ", msg);
   if(MQLInfoInteger(MQL_TESTER) != 0) return;
   if(TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED)) SendNotification(_Symbol + " " + StringSubstr(msg, 0, 240));
}

string BiasName(int d) { return (d > 0) ? "BUY" : ((d < 0) ? "SELL" : "MIXED"); }
string DirCh(int d)    { return (d > 0) ? "B" : ((d < 0) ? "S" : "-"); }

// EMA21 side of D1 / W1; with structure on, a swing structure against it makes the TF neutral.
int BiasTfDir(int idx, ENUM_TIMEFRAMES tf)
{
   int d = gMtfEmaDir[idx];
   if(d != 0 && InpBiasUseStructure && SmcStructDir(tf) == -d) d = 0;
   return d;
}

void UpdateHtfBias()
{
   gBiasD1 = BiasTfDir(7, PERIOD_D1);
   gBias3D = gMtfEmaDir[8];
   gBiasW1 = BiasTfDir(9, PERIOD_W1);
   int up = (gBiasD1 > 0 ? 1 : 0) + (gBias3D > 0 ? 1 : 0) + (gBiasW1 > 0 ? 1 : 0);
   int dn = (gBiasD1 < 0 ? 1 : 0) + (gBias3D < 0 ? 1 : 0) + (gBiasW1 < 0 ? 1 : 0);
   int need = MathMax(1, MathMin(3, InpBiasMinAgree));
   int nb = 0;
   if(up >= need && up > dn) nb = 1;
   else if(dn >= need && dn > up) nb = -1;
   if(gHtfBiasInit && nb != gHtfBias)
   {
      gBiasFlipTime = TimeCurrent();
      if(InpUseHtfBias) EaNotify("HTF BIAS " + BiasName(gHtfBias) + " -> " + BiasName(nb) + " (D1/3D/W1). Old-side baskets: no DCA, hedge/lock only.");
   }
   gHtfBias     = nb;
   gHtfBiasInit = true;
}

int  ActiveBias()        { return InpUseHtfBias ? gHtfBias : 0; }
bool BiasAllows(int dir) { int b = ActiveBias(); return (b == 0 || dir == b); }
// v18.43 panel side switch: new entries / pyramids only on the allowed side (DCA, hedge, lock of open baskets still run)
bool SideAllowed(int dir) { return (gSideMode == 0 || dir == gSideMode); }
string SideName() { return (gSideMode > 0) ? "BUY ONLY" : ((gSideMode < 0) ? "SELL ONLY" : "BOTH"); }
// v18.43: the side button holds only for the current trading day. The trading day ends at the daily
// market close, 17:00 New York (about 03:30 IST in winter, 02:30 IST in summer) -> back to BOTH.
// Broker independent: server time -> UTC (SrvGmtOffsetSec) -> New York time (US DST via SmcUsDst),
// so it works the same on any broker time zone, with no input.
// Live uses the real clock (TimeGMT), so a press in the daily break or at the weekend counts for the
// next trading day; a press on Saturday / Sunday holds until Monday's close.
datetime SrvDayStart()
{
   datetime utc = (MQLInfoInteger(MQL_TESTER) != 0) ? TimeCurrent() - (datetime)SrvGmtOffsetSec() : TimeGMT();
   long ny = (long)utc - (SmcUsDst(utc) ? 4 : 5) * 3600;   // New York local time
   long k  = ny + 7 * 3600;                                 // 17:00 New York -> 00:00 of the next trading day
   k -= k % 86400;
   MqlDateTime d;
   TimeToStruct((datetime)k, d);
   if(d.day_of_week == 6) k += 2 * 86400;                   // Saturday key (after Friday close) -> Monday
   else if(d.day_of_week == 0) k += 86400;                  // Sunday key -> Monday
   return (datetime)k;
}
void SideDailyReset()
{
   if(gSideMode == 0) return;
   datetime today = SrvDayStart();
   if(gSideDay == 0) { gSideDay = today; SaveCoreStateGV(); return; }
   if(today <= gSideDay) return;
   gSideMode = 0;
   gSideDay  = 0;
   SaveCoreStateGV();
   gStatusText = "SIDE: BOTH (daily close reset)";
   Print("Side switch reset to BOTH at the daily market close");
   EaNotify("Side switch back to BOTH (daily close)");
}
bool H1H4Ok(int dir)     { return (InpNoEntryBlocks || !InpSwingNeedH1H4 || (gMtfEmaDir[5] == dir && gMtfEmaDir[6] == dir)); }
// Trend still running in 'dir': loose trail, no partial, no room tightening
bool TrendRiding(int dir) { return (InpTrendLooseTrail && dir != 0 && gHmmState == HMM_TRENDING && MtfInDir(dir) >= InpTrendMinMtf); }
// v18.43 latch: once a basket rides a trend it stays loose (HMM flicker / one TF less does not tighten it)
// until a confirmed flip (RideClear) or the basket resets.
void RideClear(const BasketState &st);
bool BasketRiding(const BasketState &st, int dir)
{
   if(!InpTrendLooseTrail || dir == 0) return false;
   int l = st.isScalp ? gScRideDir : gSwRideDir;
   bool on = TrendRiding(dir);
   if(l == dir)
   {
      // latched: a short HMM / TF flicker keeps it; the trend gone InpTrendReleaseMin minutes in a row ends it
      if(on) { if(st.isScalp) gScRideOff = 0; else gSwRideOff = 0; return true; }
      datetime off = st.isScalp ? gScRideOff : gSwRideOff;
      if(off == 0) { off = TimeCurrent(); if(st.isScalp) gScRideOff = off; else gSwRideOff = off; }
      if(InpTrendReleaseMin > 0 && TimeCurrent() - off >= InpTrendReleaseMin * 60) { RideClear(st); return false; }
      return true;
   }
   if(!on) return false;
   if(st.isScalp) { gScRideDir = dir; gScRideOff = 0; } else { gSwRideDir = dir; gSwRideOff = 0; }
   SaveCoreStateGV();
   return true;
}
void RideClear(const BasketState &st)
{
   int l = st.isScalp ? gScRideDir : gSwRideDir;
   if(st.isScalp) gScRideOff = 0; else gSwRideOff = 0;
   if(l == 0) return;
   if(st.isScalp) gScRideDir = 0; else gSwRideDir = 0;
   SaveCoreStateGV();
}

// 1 = first 2 hours of London / NY (8:00 New York), -1 = Asia, 0 = normal
int SesStrength()
{
   if(!InpSessionScale) return 0;
   datetime utc = TimeCurrent() - (datetime)SrvGmtOffsetSec();
   MqlDateTime d;
   TimeToStruct(utc, d);
   int m   = d.hour * 60 + d.min;
   int ldn = (SmcUkDst(utc) ? 7 : 8) * 60;
   int ny  = (SmcUsDst(utc) ? 12 : 13) * 60;
   if((m >= ldn && m < ldn + 120) || (m >= ny && m < ny + 120)) return 1;
   if(gCurrentSession == "ASIAN") return -1;
   return 0;
}
double SesLotMult() { int s = SesStrength(); return (s > 0) ? InpSesPrimeLotMult : ((s < 0) ? InpSesAsiaLotMult : 1.0); }
int ScalpWaitSec()
{
   int w = (ActiveBias() != 0) ? MathMax(0, InpBiasScalpCoolSec) : MathMax(0, InpScalpWaitSec); // 0 = no wait
   int s = SesStrength();
   if(s > 0) w = w / 2;
   else if(s < 0) w *= 2;
   return w;
}

// Equity curve guard: a closed trade with net <= 0 (or, optionally, one that reached the freeze lock) counts as a loss.
int EqgLosses()
{
   int c = 0;
   long v = gEqgBits;
   for(int i = 0; i < 64 && v != 0; i++) { if((v & 1) != 0) c++; v >>= 1; }
   return c;
}
bool   EqgActive()  { return InpUseEquityGuard && EqgLosses() >= InpEqgMaxLosses; }
double EqgLotMult() { return EqgActive() ? InpEqgLotMult : 1.0; }
void EqgRecord(double netPL, bool wasLocked)
{
   int lb = MathMax(1, MathMin(50, InpEqgLookback));
   bool loss = (netPL <= 0.0 || (InpEqgCountLocked && wasLocked));
   gEqgBits = (gEqgBits << 1) | (loss ? 1 : 0);
   gEqgBits &= (((long)1 << lb) - 1);
   gEqgN = MathMin(lb, gEqgN + 1);
   bool on = EqgActive();
   if(on && !gEqgWasOn) EaNotify("EQUITY GUARD ON: " + IntegerToString(EqgLosses()) + " losses in last " + IntegerToString(lb) + " trades, lot x" + DoubleToString(InpEqgLotMult, 2));
   if(!on && gEqgWasOn) EaNotify("EQUITY GUARD OFF: lot back to normal");
   gEqgWasOn = on;
   // (SaveCoreStateGV runs right after in CloseBasketSafe)
}

//--- Trend room: ADR left today and distance to the next liquidity, in ATR(M15) units ---
void RoomAddUp(double px, double gap, double lvl, string nm, double &upPx, string &upNm)
{ if(lvl > px + gap && (upPx <= 0.0 || lvl < upPx)) { upPx = lvl; upNm = nm; } }
void RoomAddDn(double px, double gap, double lvl, string nm, double &dnPx, string &dnNm)
{ if(lvl > 0.0 && lvl < px - gap && (dnPx <= 0.0 || lvl > dnPx)) { dnPx = lvl; dnNm = nm; } }

void UpdateTrendRoom()
{
   gRoomB = -1.0; gRoomS = -1.0;
   gLiqB = 0.0; gLiqS = 0.0; gLiqNameB = ""; gLiqNameS = ""; // never act on an old level
   int nd = MathMax(3, MathMin(60, InpAdrDays));
   if(iBars(_Symbol, PERIOD_D1) < nd + 2) return;
   double sum = 0.0;
   for(int i = 1; i <= nd; i++) sum += iHigh(_Symbol, PERIOD_D1, i) - iLow(_Symbol, PERIOD_D1, i);
   gAdr   = sum / nd;
   gDayHi = iHigh(_Symbol, PERIOD_D1, 0);
   gDayLo = iLow(_Symbol, PERIOD_D1, 0);
   if(gAdr <= 0.0 || gDayHi <= 0.0 || gDayLo <= 0.0) return;
   gAdrUsedPct = (gDayHi - gDayLo) / gAdr * 100.0;
   double px  = (SymbolInfoDouble(_Symbol, SYMBOL_BID) + SymbolInfoDouble(_Symbol, SYMBOL_ASK)) * 0.5;
   double atr = GetAtrM15();
   if(px <= 0.0 || atr <= 0.0) return;
   double gap = atr * 0.05;
   double upPx = 0.0, dnPx = 0.0;
   string upNm = "", dnNm = "";
   RoomAddUp(px, gap, gPrevDayHigh, "PDH", upPx, upNm);
   RoomAddDn(px, gap, gPrevDayLow,  "PDL", dnPx, dnNm);
   if(iBars(_Symbol, PERIOD_W1) >= 2)
   {
      RoomAddUp(px, gap, iHigh(_Symbol, PERIOD_W1, 1), "PWH", upPx, upNm);
      RoomAddDn(px, gap, iLow(_Symbol, PERIOD_W1, 1),  "PWL", dnPx, dnNm);
   }
   RoomAddUp(px, gap, gDayHi, "DAY HI", upPx, upNm);
   RoomAddDn(px, gap, gDayLo, "DAY LO", dnPx, dnNm);
   RoomAddUp(px, gap, gAsianHigh, "ASIA H", upPx, upNm);
   RoomAddDn(px, gap, gAsianLow,  "ASIA L", dnPx, dnNm);
   double sp[];
   int si[];
   int n = SmcSwings(PERIOD_H4, 60, true, sp, si, 5);
   for(int k = 0; k < n; k++) RoomAddUp(px, gap, sp[k], "H4 SWH", upPx, upNm);
   n = SmcSwings(PERIOD_H4, 60, false, sp, si, 5);
   for(int k = 0; k < n; k++) RoomAddDn(px, gap, sp[k], "H4 SWL", dnPx, dnNm);
   n = SmcSwings(PERIOD_D1, 60, true, sp, si, 5);
   for(int k = 0; k < n; k++) RoomAddUp(px, gap, sp[k], "D1 SWH", upPx, upNm);
   n = SmcSwings(PERIOD_D1, 60, false, sp, si, 5);
   for(int k = 0; k < n; k++) RoomAddDn(px, gap, sp[k], "D1 SWL", dnPx, dnNm);
   gLiqB = upPx; gLiqNameB = upNm;
   gLiqS = dnPx; gLiqNameS = dnNm;
   double rb = MathMax(0.0, gDayLo + gAdr - px);   // ADR left upward
   double rs = MathMax(0.0, px - (gDayHi - gAdr)); // ADR left downward
   if(upPx > 0.0) rb = MathMin(rb, upPx - px);
   if(dnPx > 0.0) rs = MathMin(rs, px - dnPx);
   gRoomB = rb / atr;
   gRoomS = rs / atr;
}

double RoomAtr(int dir) { if(!InpUseTrendRoom) return -1.0; return (dir > 0) ? gRoomB : gRoomS; }
string RoomTxt(double r) { return (r < 0.0) ? "-" : DoubleToString(r, 1); }
double RoomTrailAdj(int dir)
{
   double r = RoomAtr(dir);
   if(r < 0.0) return 0.0;
   if(r < InpRoomTightAtr) return -InpRoomTrailStep;
   if(r > InpRoomWideAtr)  return InpRoomTrailStep;
   return 0.0;
}
// Most of today's ADR is used and price sits in the top (bottom) quarter of the day: do not chase.
bool RoomBlocksEntry(int dir)
{
   if(InpNoEntryBlocks || !InpUseTrendRoom || InpRoomNoEntryAdrPct <= 0.0 || gAdr <= 0.0 || gAdrUsedPct < InpRoomNoEntryAdrPct) return false;
   double rng = gDayHi - gDayLo;
   if(rng <= 0.0) return false;
   double px = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return (dir > 0) ? (px - gDayLo >= 0.75 * rng) : (gDayHi - px >= 0.75 * rng);
}

//--- Profit pays loser: winning legs pay the OLDEST losing leg, only when the result stays in plus ---
double SelLegPL()
{
   ulong posId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   return PositionGetDouble(POSITION_PROFIT) + (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP)) + GetPositionEntryCommission(posId);
}

ulong PplOldestLoser(ulong magic, double &pl, double &vol, int &dir)
{
   ulong best = 0;
   datetime bt = 0;
   pl = 0.0; vol = 0.0; dir = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      double p = SelLegPL();
      if(p >= 0.0) continue;
      datetime ot = (datetime)PositionGetInteger(POSITION_TIME);
      if(best == 0 || ot < bt || (ot == bt && t < best))
      {
         best = t; bt = ot; pl = p;
         vol = PositionGetDouble(POSITION_VOLUME);
         dir = ((int)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      }
   }
   return best;
}

// Profitable legs, biggest first. A leg on side d may be closed only while it moves the
// projected net lots (buy - sell) toward zero, never across it: the basket's net direction
// never flips. doTrade = false only estimates the $ available. proj is updated.
double PplWinners(ulong magic, ulong skipTk, int onlyDir, double need, double &proj, bool doTrade)
{
   ulong  tks[];
   double pls[], vols[];
   int    dirs[];
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0 || t == skipTk) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      int d = ((int)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      if(onlyDir != 0 && d != onlyDir) continue;
      double p = SelLegPL();
      if(p <= 0.0) continue;
      ArrayResize(tks, n + 1); ArrayResize(pls, n + 1); ArrayResize(vols, n + 1); ArrayResize(dirs, n + 1);
      tks[n] = t; pls[n] = p; vols[n] = PositionGetDouble(POSITION_VOLUME); dirs[n] = d;
      n++;
   }
   for(int a = 0; a < n - 1; a++)
      for(int c = a + 1; c < n; c++)
         if(pls[c] > pls[a])
         {
            double tp = pls[a]; pls[a] = pls[c]; pls[c] = tp;
            double tv = vols[a]; vols[a] = vols[c]; vols[c] = tv;
            ulong tt = tks[a]; tks[a] = tks[c]; tks[c] = tt;
            int td = dirs[a]; dirs[a] = dirs[c]; dirs[c] = td;
         }
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) step = 0.01;
   double got = 0.0;
   for(int k = 0; k < n && got < need; k++)
   {
      int sgn = (proj > step * 0.5) ? 1 : ((proj < -step * 0.5) ? -1 : 0);
      if(sgn == 0) break;                    // net already flat: closing more would flip it
      if(dirs[k] != sgn) continue;           // this side would push the net further away
      double perLot = (vols[k] > 0.0) ? pls[k] / vols[k] : 0.0;
      if(perLot <= 0.0) continue;
      double take = MathMin(vols[k], MathFloor(MathAbs(proj) / step + 1e-9) * step);
      double rest = need - got;
      if(take * perLot > rest * 1.10)
         take = MathMin(take, MathCeil(rest * 1.10 / perLot / step - 1e-9) * step);
      if(take <= 0.0) continue;
      if(!doTrade)
      {
         take = FloorLotToStep(take);
         got  += take * perLot;
         proj -= dirs[k] * take;
         continue;
      }
      double realized = 0.0;
      if(SafeTrimPositionLot(magic, tks[k], vols[k], take, realized))
      {
         got  += realized;
         proj -= dirs[k] * take;             // take = lots really closed
      }
   }
   if(doTrade) gBasketCacheValid = false;
   return got;
}

// Closes (or trims) the losing leg: realized loss at most 'budget', at most maxLots lots.
bool PplPayLoser(ulong magic, ulong tk, double budget, double maxLots, double &realized)
{
   realized = 0.0;
   if(budget <= 0.0 || maxLots <= 0.0 || !PositionSelectByTicket(tk)) return false;
   double pl = SelLegPL(), vol = PositionGetDouble(POSITION_VOLUME);
   if(pl >= 0.0 || vol <= 0.0) return false;
   double trim = (budget >= -pl) ? vol : budget / (-pl / vol);
   trim = MathMin(trim, maxLots);
   return SafeTrimPositionLot(magic, tk, vol, trim, realized);
}

// Loser lots that can close without flipping the basket's net direction.
double PplLoserCap(ulong magic, int lDir, double lVol)
{
   gBasketCacheValid = false;
   BasketInfo b;
   GetBasketInfo(magic, b);
   double net = b.buyLots - b.sellLots;
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) step = 0.01;
   if(net * lDir > step * 0.5) return MathMin(lVol, MathAbs(net)); // loser side is the net side: stop at flat
   if(MathAbs(net) <= step * 0.5) return 0.0;                      // flat (paired): closing it would open net risk
   return lVol;                                                    // net is the other side: no flip possible
}

bool ManageProfitPaysLoser(BasketState &st)
{
   if(!InpUseProfitPaysLoser) return false;
   int ix = st.isScalp ? 0 : 1;
   if(InpPplCooldownSec > 0 && TimeCurrent() - gPplLastT[ix] < InpPplCooldownSec) return false; // 0 = no wait
   if(IsBasketFreezeLocked(st)) return false;
   if((TimeCurrent() - gLastOrderFailTime) < 10) return false;
   if(!IsTerminalTradeAllowed()) return false;
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   if(b.totalCount < 1 || b.netPL >= 0.0) return false; // basket in plus: the normal trail closes it
   // v18.46 fix: a one-sided HP basket with no DCA / hedge leg yet is run by the HP price trail only
   if((st.isScalp ? gScHp : gSwHp) && !(st.isScalp ? gScRcv : gSwRcv) && (b.buyLots <= 0.0 || b.sellLots <= 0.0)) return false;
   double lPl = 0.0, lVol = 0.0;
   int lDir = 0;
   ulong lTk = PplOldestLoser(st.magic, lPl, lVol, lDir);
   if(lTk == 0 || lPl > -1.0) return false;
   double minNet = MathMax(0.0, InpPplMinNetUsd);
   double cush   = SlipCushionUsd(lVol);          // v18.43: slippage cushion on the loser lots closed
   double net = b.buyLots - b.sellLots;

   double booked = 0.0, paid = 0.0;
   string how = "";
   // FULL: loser closed completely; winners only up to the lots that keep the net direction
   double projF = net - lDir * lVol;
   double availF = (b.totalCount >= 2) ? PplWinners(st.magic, lTk, 0, -lPl + minNet + cush, projF, false) : 0.0;
   // PART: same-side winners trim the loser; not right after a DCA leg (no open/close churn)
   double projP = net;
   bool   partOk = (b.totalCount >= 2 && (InpPplPartHoldSec <= 0 || TimeCurrent() - st.lastRecoveryTime >= InpPplPartHoldSec));
   double availP = partOk ? PplWinners(st.magic, lTk, lDir, 1e12, projP, false) : 0.0;

   if(availF + lPl >= minNet + cush)
   {
      gPplLastT[ix] = TimeCurrent();                                       // cooldown even if an order fails
      double pj = net - lDir * lVol;
      booked = PplWinners(st.magic, lTk, 0, -lPl + minNet + cush, pj, true);
      how = "FULL";
   }
   else if(availP >= minNet * 3.0 + cush)
   {
      gPplLastT[ix] = TimeCurrent();
      double pj = net;
      booked = PplWinners(st.magic, lTk, lDir, availP, pj, true);
      how = "PART";
      gPplDcaHold[ix] = TimeCurrent() + MathMax(0, InpPplPartHoldSec);    // no DCA right after
   }
   else if(!st.isScalp && InpPplCrossEngine && gScalp.trailArmed)
   {
      BasketInfo sc;
      GetBasketInfo(gScalp.magic, sc);
      int scDir = (sc.buyLots > 0.0) ? 1 : -1;
      bool oneSide = (sc.buyLots <= 0.0 || sc.sellLots <= 0.0);
      if(sc.totalCount > 0 && oneSide && sc.netPL >= minNet * 3.0 + cush + SlipCushionUsd(sc.buyLots + sc.sellLots) && RoomAtr(scDir) <= InpRoomWideAtr &&
         PplLoserCap(st.magic, lDir, lVol) > 0.0)
      {
         gPplLastT[ix] = TimeCurrent();
         gLastCloseRealized = 0.0;
         CloseBasketSafe(gScalp, "PROFIT PAYS SWING LOSER");
         GetBasketInfo(gScalp.magic, sc);
         if(sc.totalCount > 0) return true;                                // close retrying, pay later
         booked = gLastCloseRealized;                                      // v18.43: real booked $ from deal history (slippage included)
         if(booked <= minNet + cush) { st.statusText = "PROFIT PAYS LOSER: SCALP BOOKED $" + DoubleToString(booked, 2) + ", TOO LITTLE"; return true; }
         how = "CROSS";
      }
   }
   if(how == "") return false;
   if(booked <= 0.0) { gLastOrderFailTime = TimeCurrent(); st.statusText = "PROFIT PAYS LOSER: ORDER FAILED"; return true; }
   if(booked > minNet + cush) PplPayLoser(st.magic, lTk, booked - minNet - cush, PplLoserCap(st.magic, lDir, lVol), paid);
   gPplBooked += booked + paid;
   gBasketCacheValid = false;
   SaveCoreStateGV();
   st.statusText = "PROFIT PAYS LOSER " + how + " +$" + DoubleToString(booked, 2) + " / -$" + DoubleToString(-paid, 2);
   gStatusText   = "[" + st.tag + "] " + st.statusText;
   EaNotify(st.tag + " " + st.statusText);
   return true;
}

//+------------------------------------------------------------------+
//| UNLIMITED TREND PROFIT RUNNER + SCALP-TO-SWING PROMOTION         |
//+------------------------------------------------------------------+
void TryOpenCompanionSwing(int dir, string tag)
{
   if(!SwingOn() || !InpScalpPlusSwingDual || gTradingPaused || gDayProfitLocked || !IsTradeExecutionAllowed()) return;
   if(MxBlocksEntry(dir) || FriEntryBlock()) return; // v18.28 / v18.30, v18.44
   if(!BiasAllows(dir) || !H1H4Ok(dir) || !SideAllowed(dir)) return; // v18.43
   if(MaxDDStop()) return; // v18.55
   BasketInfo sw;
   GetBasketInfo(gSwing.magic, sw);
   if(sw.totalCount > 0) return;

   double lot = ScaleLot(CalcBaseLot(false), EqgLotMult()); // v18.43 equity guard
   ENUM_ORDER_TYPE oType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(oType, lot) || !CanAddExposure(gSwing.magic, lot)) return;

   trade.SetExpertMagicNumber(gSwing.magic);
   SetAutoFilling(_Symbol);
   string cmt = "SWG_CO_" + tag;
   double gotLot = SendSplitMarket(dir, lot, cmt); // v18.44: big lot -> several orders
   bool ok = (gotLot > 0.0);
   if(ok) lot = gotLot;
   if(ok)
   {
      gBasketCacheValid = false;
      gSwing.entryTag      = "CO_" + tag;
      gSwHp = false; // v18.42
      LrnMarkEntry(false, "CO_" + tag, dir, false); // v18.43: journal / learning snapshot for the companion swing
      gSwing.lastEntryTime = TimeCurrent();
      gSwingStrong = (gHmmState == HMM_TRENDING && ((dir > 0) ? gMtfBullCount : gMtfBearCount) >= SW_STRONG_MTF); // v18.34
      gSwingPeakPx = 0.0;
      gSwing.statusText    = "CO-SWING OPEN";
      ReconstructZoneState(gSwing);
      SaveCoreStateGV();
   }
}

// v18.43 PROMO HAND-OVER (B): a scalp promoted to a runner is booked, and the same lots continue
// as a swing runner. The scalp engine is free for new scalps, the trend keeps being ridden.
// Costs one spread: done only when the scalp profit covers it at least twice. Never in loss.
bool TryPromoHandover(BasketState &st, const BasketInfo &b)
{
   if(!InpPromoHandover || !st.isScalp || !st.promotedToSwing || !SwingOn()) return false;
   if(b.totalCount <= 0 || (b.buyLots > 0.0 && b.sellLots > 0.0) || IsBasketFreezeLocked(st)) return false;
   if((TimeCurrent() - gLastOrderFailTime) < 10) return false;
   if(gTradingPaused || FriEntryBlock() || !IsTradeExecutionAllowed() || !IsSpreadAcceptable()) return false;
   int    dir  = (b.buyLots > 0.0) ? 1 : -1;
   double lots = (dir > 0) ? b.buyLots : b.sellLots;
   bool promoHp = gScHp; // v18.45: an HP scalp handed to swing keeps the HP exit
   bool promoRcv = gScRcv || gScWasLock; // v18.46: and its recovery history (HP record)
   if(!SideAllowed(dir) || MxBlocksEntry(dir) || MaxDDStop()) return false; // v18.55 Max DD
   if(b.netPL < 2.0 * SlipCushionUsd(lots)) return false; // v18.47: market based (was a $ minimum too)
   BasketInfo sw;
   GetBasketInfo(gSwing.magic, sw);
   if(sw.totalCount > 0)
   {
      if(sw.buyLots > 0.0 && sw.sellLots > 0.0) return false;                // hedged swing: no hand-over
      if(((sw.buyLots > 0.0) ? 1 : -1) != dir || sw.netPL < 0.0) return false;
      if(IsBasketFreezeLocked(gSwing) || GetBasketRelockPrice(gSwing) > 0.0) return false;
      if(gSwing.trailArmed && gSwing.peakProfit > 0.0 && sw.netPL - SlipCushionUsd(lots) < gSwing.peakProfit * 0.75) return false;
   }
   ENUM_ORDER_TYPE oType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(oType, lots) || !CanAddExposure(gSwing.magic, lots)) return false;

   string tag = st.entryTag;
   gLastCloseRealized = 0.0;
   CloseBasketSafe(st, "PROMO HAND-OVER TO SWING");
   gBasketCacheValid = false;
   BasketInfo nb;
   GetBasketInfo(st.magic, nb);
   double closed = lots - ((dir > 0) ? nb.buyLots : nb.sellLots);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   if(closed < stepLot * 0.5) return true;                                    // close retrying next tick
   double booked = gLastCloseRealized;

   trade.SetExpertMagicNumber(gSwing.magic);
   SetAutoFilling(_Symbol);
   double filled = SendSplitMarket(dir, closed, "SWG_PROMO_" + tag + (dir > 0 ? "_B" : "_S"));
   gBasketCacheValid = false;
   if(filled <= 0.0)
   {
      gLastOrderFailTime = TimeCurrent();
      gStatusText = "[SCALP] PROMO BOOKED +$" + DoubleToString(booked, 2) + ", SWING ORDER FAILED";
      return true;
   }
   if(sw.totalCount == 0)
   {
      gSwing.entryTag      = "PR_" + tag;
      gSwHp                = promoHp;
      gSwRcv               = promoRcv;
      LrnMarkEntry(false, "PR_" + tag, dir, false);
      gSwing.lastEntryTime = TimeCurrent();
      gSwingPeakPx         = 0.0;
      ReconstructZoneState(gSwing);
   }
   gSwingStrong      = true;
   gSwing.statusText = "PROMO RUNNER " + DoubleToString(filled, 2) + "L";
   gStatusText       = "[SCALP] HAND-OVER: +$" + DoubleToString(booked, 2) + " booked, " + DoubleToString(filled, 2) + "L ride on as SWING";
   SaveCoreStateGV();
   EaNotify(gStatusText);
   return true;
}

// v18.45: remember the last high-probability signal per side (an opposite one tightens HP trades)
void NoteHpSignal(int dir)
{
   if(dir == 0) return;
   datetime now = TimeCurrent();
   if(dir > 0) { if(now == gHpSigTimeB) return; gHpSigTimeB = now; }
   else        { if(now == gHpSigTimeS) return; gHpSigTimeS = now; }
   if(InpPersistStateGV) GlobalVariableSet(CoreGvKey(dir > 0 ? "HPS_B" : "HPS_S"), (double)now);
}

//+------------------------------------------------------------------+
//| v18.46 A: HP PROBABILITY. Every closed HP trade is a win (profit  |
//| with no DCA, hedge or lock) or a loss (needed recovery). Kept per |
//| engine and trend / range. The HP lot follows the learned chance.  |
//+------------------------------------------------------------------+
int HppIdx(bool sc, bool trend) { return (sc ? 0 : 2) + (trend ? 1 : 0); }

void SaveHppGV()
{
   if(!InpPersistStateGV) return;
   for(int i = 0; i < 4; i++)
   {
      GlobalVariableSet(CoreGvKey("HPP_W" + IntegerToString(i)), gHppW[i]);
      GlobalVariableSet(CoreGvKey("HPP_N" + IntegerToString(i)), gHppN[i]);
   }
}

void LoadHppGV()
{
   for(int i = 0; i < 4; i++)
   {
      gHppW[i] = 0.0; gHppN[i] = 0.0;
      if(!InpPersistStateGV) continue;
      if(GlobalVariableCheck(CoreGvKey("HPP_W" + IntegerToString(i)))) gHppW[i] = MathMax(0.0, GlobalVariableGet(CoreGvKey("HPP_W" + IntegerToString(i))));
      if(GlobalVariableCheck(CoreGvKey("HPP_N" + IntegerToString(i)))) gHppN[i] = MathMax(0.0, GlobalVariableGet(CoreGvKey("HPP_N" + IntegerToString(i))));
   }
}

void HppRecord(bool sc, int entReg, bool win)
{
   int i = HppIdx(sc, entReg == 3); // LrnRegIdx(): 3 = trend at entry
   gHppN[i] = gHppN[i] * HPP_DECAY + 1.0;
   gHppW[i] = MathMin(gHppN[i], gHppW[i] * HPP_DECAY + (win ? 1.0 : 0.0));
   SaveHppGV();
}

// chance (0..1) that an HP trade of this engine in the current market ends in profit without recovery
double HpProb(bool sc)
{
   int i = HppIdx(sc, gHmmState == HMM_TRENDING);
   return (gHppW[i] + HPP_PRIOR_W) / (gHppN[i] + HPP_PRIOR_N);
}

// v18.47: HP lot = the fixed input lot (not a multiple of the base lot); 0 = HP off.
// A lot above the broker's max per order is sent as several orders.
double HpLot()
{
   if(InpHighProbLot <= 0.0) return 0.0;
   if(InpRiskPct > 0.0) return RiskLot(); // v18.57
   return FloorLotToStep(InpHighProbLot);
}
bool HpOn() { return (HpLot() > 0.0); }

string HpProbText(bool sc)
{
   int i = HppIdx(sc, gHmmState == HMM_TRENDING);
   return DoubleToString(HpProb(sc) * 100.0, 0) + "%(" + IntegerToString((int)MathRound(gHppN[i])) + ")";
}

//+------------------------------------------------------------------+
//| v18.46 B: HP SPLIT ENTRY. 60% of the HP lot goes in at once, the  |
//| rest on a 0.3 ATR pullback, or at market after 5 minutes. Dropped |
//| if the basket closes, gets hedged or locked first.                |
//+------------------------------------------------------------------+
void SavePbGV(int i)
{
   if(!InpPersistStateGV) return;
   string k = "PB" + IntegerToString(i);
   GlobalVariableSet(CoreGvKey(k + "D"), (double)gPbDir[i]);
   GlobalVariableSet(CoreGvKey(k + "L"), gPbLot[i]);
   GlobalVariableSet(CoreGvKey(k + "P"), gPbPx[i]);
   GlobalVariableSet(CoreGvKey(k + "E"), (double)gPbExp[i]);
}

void LoadPbGV()
{
   for(int i = 0; i < 2; i++)
   {
      gPbDir[i] = 0; gPbLot[i] = 0.0; gPbPx[i] = 0.0; gPbExp[i] = 0;
      if(!InpPersistStateGV) continue;
      string k = "PB" + IntegerToString(i);
      if(GlobalVariableCheck(CoreGvKey(k + "D"))) gPbDir[i] = (int)MathRound(GlobalVariableGet(CoreGvKey(k + "D")));
      if(GlobalVariableCheck(CoreGvKey(k + "L"))) gPbLot[i] = GlobalVariableGet(CoreGvKey(k + "L"));
      if(GlobalVariableCheck(CoreGvKey(k + "P"))) gPbPx[i]  = GlobalVariableGet(CoreGvKey(k + "P"));
      if(GlobalVariableCheck(CoreGvKey(k + "E"))) gPbExp[i] = (datetime)GlobalVariableGet(CoreGvKey(k + "E"));
      if(gPbDir[i] == 0 || gPbLot[i] <= 0.0) { gPbDir[i] = 0; gPbLot[i] = 0.0; }
   }
}

void HpPbClear(int i)
{
   if(gPbLot[i] <= 0.0 && gPbDir[i] == 0) return;
   gPbDir[i] = 0; gPbLot[i] = 0.0; gPbPx[i] = 0.0; gPbExp[i] = 0;
   SavePbGV(i);
}

// splits the HP lot: returns the lot to send now, keeps the rest for the pullback
double HpPbSplit(double lot, double &restLot)
{
   restLot = 0.0;
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   if(minLot  <= 0.0) minLot  = stepLot;
   double nowLot = MathFloor((lot * HPB_NOW_FRAC + 1e-10) / stepLot) * stepLot;
   double rest   = MathFloor((lot - nowLot + 1e-10) / stepLot) * stepLot;
   if(nowLot < minLot || rest < minLot) return lot;  // too small to split: all at once
   restLot = NormalizeDouble(rest, GetLotDigits());
   return NormalizeDouble(nowLot, GetLotDigits());
}

void HpPbArm(bool sc, int dir, double restLot)
{
   int i = sc ? 0 : 1;
   double atr = sc ? CalcFastAtr(PERIOD_M5, 14) : GetAtrM15();
   if(restLot <= 0.0 || dir == 0) { HpPbClear(i); return; }
   double px = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   gPbDir[i] = dir;
   gPbLot[i] = restLot;
   gPbPx[i]  = (atr > 0.0) ? ((dir > 0) ? px - HPB_PULL_ATR * atr : px + HPB_PULL_ATR * atr) : px;
   gPbExp[i] = TimeCurrent() + HPB_WAIT_SEC;
   SavePbGV(i);
}

void HpPbRun(BasketState &st)
{
   int i = st.isScalp ? 0 : 1;
   if(gPbLot[i] <= 0.0 || gPbDir[i] == 0) return;
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   int bd = (b.buyLots > 0.0 && b.sellLots <= 0.0) ? 1 : ((b.sellLots > 0.0 && b.buyLots <= 0.0) ? -1 : 0);
   bool isHp = st.isScalp ? gScHp : gSwHp;
   if(b.totalCount <= 0 || bd != gPbDir[i] || !isHp || IsBasketFreezeLocked(st) || GetBasketRelockPrice(st) > 0.0 ||
      TimeCurrent() > gPbExp[i] + 600)
   { HpPbClear(i); return; }
   // v18.46 fix: an opposite HP signal since the HP entry -> the trade may be turning, no rest leg
   datetime oppT = (gPbDir[i] > 0) ? gHpSigTimeS : gHpSigTimeB;
   if(oppT > 0 && oppT >= gPbExp[i] - HPB_WAIT_SEC) { st.statusText = "HP REST LEG SKIPPED: OPPOSITE HP"; HpPbClear(i); return; }
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   bool hit  = (gPbDir[i] > 0) ? (ask <= gPbPx[i]) : (bid >= gPbPx[i]);
   bool late = (TimeCurrent() >= gPbExp[i]);
   if(!hit && !late) return;
   if((TimeCurrent() - gLastOrderFailTime) < 10 || gTradingPaused || !IsTradeExecutionAllowed() || MaxDDStop()) return; // v18.55 Max DD
   double lot = gPbLot[i];
   ENUM_ORDER_TYPE t = (gPbDir[i] > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(t, MathMin(lot, MaxOrdLot())) || !CanAddExposure(st.magic, lot)) { NoteBlock("HP REST LEG: MARGIN"); HpPbClear(i); return; }
   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   double got = SendSplitMarket(gPbDir[i], lot, st.tag + "_HPPB_" + (gPbDir[i] > 0 ? "B" : "S"));
   gBasketCacheValid = false;
   if(got <= 0.0) { gLastOrderFailTime = TimeCurrent(); return; }
   st.statusText = (hit ? "HP PULLBACK LEG " : "HP REST LEG (5 MIN) ") + DoubleToString(got, 2) + "L";
   gStatusText   = "[" + st.tag + "] " + st.statusText;
   HpPbClear(i);
}

//+------------------------------------------------------------------+
//| v18.46 C: INTERMARKET VOTE. Gold: DXY falling = gold BUY vote     |
//| (EURUSD rising if the broker has no DXY). BTC: ETHUSD, else the   |
//| Nasdaq. M15 close and EMA21 slope agree. Only a vote: it joins a  |
//| side that already has a setup, never opens or blocks a trade.     |
//+------------------------------------------------------------------+
double ImEma(string sym, ENUM_TIMEFRAMES tf, int period, int shift)
{
   int bars = iBars(sym, tf);
   int lookback = MathMin(bars - 1, shift + period * 3);
   if(lookback <= shift + 2) return 0.0;
   double k = 2.0 / (double)(period + 1);
   double ema = iClose(sym, tf, lookback);
   if(ema <= 0.0) return 0.0;
   for(int i = lookback - 1; i >= shift; i--)
   {
      double c = iClose(sym, tf, i);
      if(c > 0.0) ema = c * k + ema * (1.0 - k);
   }
   return ema;
}

bool ImTry(string base, string pre, string suf, int sign, string name)
{
   string cand[3];
   cand[0] = pre + base + suf; cand[1] = base + suf; cand[2] = base;
   for(int j = 0; j < 3; j++)
   {
      bool custom = false;
      if(cand[j] == "" || cand[j] == _Symbol) continue;
      if(!SymbolExist(cand[j], custom)) continue;
      if(!SymbolSelect(cand[j], true)) continue;
      gImSym = cand[j]; gImSign = sign; gImName = name;
      return true;
   }
   return false;
}

void ImInit()
{
   gImSym = ""; gImName = ""; gImSign = 0; gImDir = 0; gImCalcT = 0;
   string up = _Symbol;
   StringToUpper(up);
   string key = gIsGold ? "XAUUSD" : (gIsCrypto ? "BTCUSD" : "");
   if(key == "") return;
   int pos = StringFind(up, key);
   string pre = (pos > 0) ? StringSubstr(_Symbol, 0, pos) : "";
   string suf = (pos >= 0) ? StringSubstr(_Symbol, pos + StringLen(key)) : "";
   if(gIsGold)
   {
      if(ImTry("DXY", pre, suf, -1, "DXY") || ImTry("USDX", pre, suf, -1, "DXY") || ImTry("DX", pre, suf, -1, "DXY") ||
         ImTry("USDIDX", pre, suf, -1, "DXY") || ImTry("USDINDEX", pre, suf, -1, "DXY") || ImTry("DXY.cash", "", "", -1, "DXY")) return;
      ImTry("EURUSD", pre, suf, 1, "EURUSD");
   }
   else
   {
      if(ImTry("ETHUSD", pre, suf, 1, "ETH") || ImTry("ETHUSDT", pre, suf, 1, "ETH")) return;
      if(ImTry("NAS100", pre, suf, 1, "NAS") || ImTry("USTEC", pre, suf, 1, "NAS") || ImTry("US100", pre, suf, 1, "NAS") ||
         ImTry("NDX100", pre, suf, 1, "NAS") || ImTry("NAS100.cash", "", "", 1, "NAS")) return;
   }
}

void ImUpdate()
{
   if(gImSym == "" || TimeCurrent() - gImCalcT < 30) return;
   gImCalcT = TimeCurrent();
   double c1 = iClose(gImSym, PERIOD_M15, 1);
   double e1 = ImEma(gImSym, PERIOD_M15, 21, 1);
   double e4 = ImEma(gImSym, PERIOD_M15, 21, 4);
   int d = 0;
   if(c1 > 0.0 && e1 > 0.0 && e4 > 0.0)
      d = (c1 > e1 && e1 > e4) ? 1 : ((c1 < e1 && e1 < e4) ? -1 : 0);
   gImDir = d * gImSign;
}

string ImText()
{
   if(gImSym == "") return "IM none";
   return "IM " + gImName + ((gImDir > 0) ? " BUY+" : ((gImDir < 0) ? " SELL+" : " FLAT"));
}

datetime TMax(datetime a, datetime c) { return (a > c) ? a : c; }

// v18.49: newest confirmed news event (shock held 5 s / data surprise confirmed by price) in direction
// dir, not older than t0
datetime NewsEvT(int dir, datetime t0)
{
   datetime t = 0;
   if(gShkEvDir == dir && gShkEvT >= t0) t = gShkEvT;
   if(gNcEvDir == dir && gNcEvT >= t0 && gNcEvT > t) t = gNcEvT;
   return t;
}

// v18.49 DCA TREND RULE (both sides, scalp and swing): DCA on a basket of direction d stops only once
// the trend turned against it with confirmation, and starts again only on a confirmation back its way
// (time never turns it back on). Confirmations: H1 + H4 structure both turning (kept until both turn
// the other way), a high-probability signal, confirmed news (the last two since the basket opened).
// Big trend (D1 + W1 structure, 3D) on the basket's side: H1 + H4 AND a signal must both be against.
bool DcaTrendHold(const BasketInfo &b, int d)
{
   if(d == 0) return false;
   datetime t0  = b.firstOpenTime;
   datetime hpA = (d > 0) ? gHpSigTimeS : gHpSigTimeB;
   datetime hpW = (d > 0) ? gHpSigTimeB : gHpSigTimeS;
   if(hpA < t0) hpA = 0;
   if(hpW < t0) hpW = 0;
   datetime shA = TMax(hpA, NewsEvT(-d, t0));
   datetime shW = TMax(hpW, NewsEvT(d, t0));
   datetime miA = gTsMidT[(d > 0) ? 0 : 1];
   datetime miW = gTsMidT[(d > 0) ? 1 : 0];
   if(gTsBig == d) return (miA > miW && shA > shW);
   return (TMax(miA, shA) > TMax(miW, shW));
}

// v18.45 HP PRICE TRAIL: a high-probability basket exits on price, not on a % of its $ peak.
// Stop = best price since the newest leg -/+ k x ATR (scalp ATR M5, swing ATR M15):
// k = 2 normal, 3 while the trend rides, 1 once a high-probability signal the other way came
// after the newest leg. Closes only in profit; no SL, no TP.
void HpPriceTrail(BasketState &st, const BasketInfo &b)
{
   int    dir     = (b.buyLots > 0.0) ? 1 : -1;
   bool   asSwing = (!st.isScalp || st.promotedToSwing);
   double atr     = asSwing ? GetAtrM15() : CalcFastAtr(PERIOD_M5, 14);
   double bid     = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask     = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double cur     = (dir > 0) ? bid : ask;
   if(atr <= 0.0 || cur <= 0.0) return;

   // best price since the newest leg on the basket side (M1 bars, so it survives restarts)
   datetime t0 = (dir > 0) ? b.lastBuyTime : b.lastSellTime;
   if(t0 <= 0) t0 = b.lastOpenTime;
   int nb = iBars(_Symbol, PERIOD_M1);
   int sh = (t0 > 0) ? iBarShift(_Symbol, PERIOD_M1, t0, false) : 0;
   if(sh < 0 || sh >= nb) sh = MathMax(0, MathMin(nb - 1, 1440));
   double best = cur;
   if(dir > 0)
   {
      int ix = iHighest(_Symbol, PERIOD_M1, MODE_HIGH, sh + 1, 0);
      if(ix >= 0) best = MathMax(best, iHigh(_Symbol, PERIOD_M1, ix));
   }
   else
   {
      int ix = iLowest(_Symbol, PERIOD_M1, MODE_LOW, sh + 1, 0);
      if(ix >= 0)
      {
         double lo = iLow(_Symbol, PERIOD_M1, ix);
         if(lo > 0.0) best = MathMin(best, lo + (ask - bid)); // bars are bid; a sell closes at ask
      }
   }

   if(InpTrailStart > 0.0) // v18.56: no trail before this price move
   {
      double avg = (dir > 0) ? b.avgBuyPrice : b.avgSellPrice;
      if((best - avg) * dir < InpTrailStart) { st.statusText = "HP: TRAIL START AT " + DoubleToString(avg + dir * InpTrailStart, _Digits); return; }
   }

   // tight only after a high-probability signal the other way (after the newest leg; stays tight)
   datetime oppT = (dir > 0) ? gHpSigTimeS : gHpSigTimeB;
   bool flip = (oppT > 0 && t0 > 0 && oppT >= t0);
   if(flip) RideClear(st);
   bool riding = (!flip && BasketRiding(st, dir));
   double k    = flip ? HP_TRAIL_FLIP_ATR : (riding ? HP_TRAIL_TREND_ATR : HP_TRAIL_ATR);
   double stop = (dir > 0) ? best - k * atr : best + k * atr;

   if(b.netPL > 0.50 && ((dir > 0 && cur <= stop) || (dir < 0 && cur >= stop)))
   {
      CloseBasketSafe(st, flip ? "HP OPPOSITE HP TRAIL" : "HP ATR TRAIL");
      return;
   }
   st.statusText = "HP TRAIL " + DoubleToString(k, 0) + "xATR stop " + DoubleToString(stop, _Digits) +
                   (flip ? " OPP HP" : (riding ? " TREND" : ""));
}

//+------------------------------------------------------------------+
//| v18.56 FIXED SL / TP, BREAKEVEN, DCA AND HEDGE SWITCHES           |
//| Every trade has its own SL / TP on the broker's server, measured  |
//| from its own entry. With a Fixed SL there is no 1:1 lock. Without |
//| one, a hedged, locked or unwound basket carries no SL / TP: one   |
//| closed leg would open the hedge again.                            |
//+------------------------------------------------------------------+
datetime gStT0    = 0;            // first tick after the start: older trades may be past their SL already
datetime gStFailT = 0;            // last refused SL / TP change
datetime gStOpenT[2][SLOT_MAX];   // open time of the basket in each slot, for its result after a broker close

bool HedgeOn() { return (InpUseHedge && gIsHedgingAccount); }
bool StopsOn() { return (InpFixedSL > 0.0 || InpFixedTP > 0.0 || InpBreakeven > 0.0); }

ENUM_RECOVERY_MODE RecMode()
{
   if(InpUseDCA) return HedgeOn() ? REC_HYBRID_DCA_HEDGE : REC_DCA_ONLY;
   return HedgeOn() ? REC_HEDGE_ONLY : REC_OFF;
}

// smallest SL / TP distance the broker takes now
double StMinDist()
{
   double sp = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return (double)(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) + 1) * _Point + MathMax(0.0, sp);
}

double StPx(double px)
{
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts > 0.0) px = MathRound(px / ts) * ts;
   return NormalizeDouble(px, _Digits);
}

double StSL(int dir, double px)
{
   if(InpFixedSL <= 0.0) return 0.0;
   if(px <= 0.0) px = SymbolInfoDouble(_Symbol, (dir > 0) ? SYMBOL_ASK : SYMBOL_BID);
   return StPx(px - dir * MathMax(InpFixedSL, StMinDist()));
}

double StTP(int dir, double px)
{
   if(InpFixedTP <= 0.0) return 0.0;
   if(px <= 0.0) px = SymbolInfoDouble(_Symbol, (dir > 0) ? SYMBOL_ASK : SYMBOL_BID);
   return StPx(px + dir * MathMax(InpFixedTP, StMinDist()));
}

// a trade from before this start that has no SL and is already past it (the SL was switched on with trades
// open): its basket keeps the lock system instead of closing in loss at once
bool StLegacy(ulong magic)
{
   if(InpFixedSL <= 0.0 || gStT0 <= 0) return false;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      if(PositionGetDouble(POSITION_SL) > 0.0 || (datetime)PositionGetInteger(POSITION_TIME) >= gStT0) continue;
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      bool   by = ((int)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(by ? (bid <= op - InpFixedSL) : (ask >= op + InpFixedSL)) return true;
   }
   return false;
}

bool LockAllowed(ulong magic)
{
   return (InpUseFreezeLock && gIsHedgingAccount && (InpFixedSL <= 0.0 || StLegacy(magic)));
}

// baskets the hedge / lock system closes: no SL / TP on their trades
bool StNoStops(const BasketState &st, const BasketInfo &b)
{
   if(IsBasketFreezeLocked(st) || GetBasketRelockPrice(st) > 0.0 || StLegacy(st.magic)) return true;
   return (InpFixedSL <= 0.0 && b.buyLots > 0.0 && b.sellLots > 0.0);
}

// trail off: trades leave only at the SL, breakeven or TP
bool TrailOff(const BasketState &st, const BasketInfo &b)
{
   return (InpTrailStart < 0.0 && InpFixedTP > 0.0 && !StNoStops(st, b));
}

// every tick per basket: missing SL / TP, breakeven. true = a trade was closed here
bool StopsRun(BasketState &st, const BasketInfo &b)
{
   if(!StopsOn()) return false;
   if(gStT0 == 0) gStT0 = TimeCurrent();
   bool sc = false;
   int  k  = MagicSlot(st.magic, sc);
   if(k >= 0 && b.firstOpenTime > 0) gStOpenT[sc ? 0 : 1][k] = b.firstOpenTime;
   if(TimeCurrent() - gStFailT < 5 || !IsTerminalTradeAllowed()) return false;

   bool   none = StNoStops(st, b);
   // the first seconds after a start (changed inputs) and on netting the levels follow the inputs exactly
   bool   sync = (TimeCurrent() - gStT0 < 10 || !gIsHedgingAccount);
   double bid  = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double minD = StMinDist() - (ask - bid);
   if(bid <= 0.0 || ask <= 0.0) return false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != st.magic) continue;
      int    d   = ((int)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl0 = PositionGetDouble(POSITION_SL), tp0 = PositionGetDouble(POSITION_TP);
      double cur = (d > 0) ? bid : ask;
      double sl  = sl0, tp = tp0;
      if(none) { sl = 0.0; tp = 0.0; }
      else
      {
         bool beSet = (sl0 > 0.0 && (sl0 - op) * d >= 0.0); // already at breakeven: never back
         if(!beSet && (sl0 <= 0.0 || sync)) sl = (InpFixedSL > 0.0) ? StPx(op - d * MathMax(InpFixedSL, StMinDist())) : 0.0;
         if(tp0 <= 0.0 || sync)             tp = (InpFixedTP > 0.0) ? StPx(op + d * MathMax(InpFixedTP, StMinDist())) : 0.0;
         if(InpBreakeven > 0.0 && !beSet && (cur - op) * d >= InpBreakeven)
         {
            double be = StPx(op + d * MathMin(ask - bid, InpBreakeven * 0.5)); // one spread in profit
            if((cur - be) * d >= minD) sl = be;
         }
         // the level is already passed and the broker has no order for it: close now
         if((sl > 0.0 && sl0 <= 0.0 && (cur - sl) * d <= 0.0) || (tp > 0.0 && tp0 <= 0.0 && (cur - tp) * d >= 0.0))
         {
            trade.SetExpertMagicNumber(st.magic);
            SetAutoFilling(_Symbol);
            bool cl = trade.PositionClose(tk) && TradeRetcodeSuccessful();
            if(!cl) gStFailT = TimeCurrent();
            gBasketCacheValid = false;
            RefreshBasketCache();
            return true;
         }
         // too close to the price for the broker: keep that level for now
         if(sl > 0.0 && sl != sl0 && (cur - sl) * d < minD) sl = sl0;
         if(tp > 0.0 && tp != tp0 && (tp - cur) * d < minD) tp = tp0;
      }
      if(MathAbs(sl - sl0) < _Point * 0.5 && MathAbs(tp - tp0) < _Point * 0.5) continue;
      if(!trade.PositionModify(tk, sl, tp) || !TradeRetcodeSuccessful())
      {
         gStFailT = TimeCurrent();
         Print("SL / TP change refused, ticket ", IntegerToString((long)tk), " retcode ", IntegerToString((long)trade.ResultRetcode()));
         return false;
      }
   }
   return false;
}

// result of the whole basket from the deal history, legs closed by the broker included
bool StTotal(const BasketState &st, double &tot)
{
   bool sc = false, ok = false;
   int  k  = MagicSlot(st.magic, sc);
   datetime from = (k >= 0) ? gStOpenT[sc ? 0 : 1][k] : 0;
   if(from <= 0) from = st.lastEntryTime;
   tot = FstBookedOf(st.magic, from, ok);
   return ok;
}

// the broker closed the last trade of a basket (SL / TP): book the result like any other close, so learning,
// equity guard, journal and FAST statistics count it
bool StFlat(BasketState &st)
{
   if(!StopsOn() || st.entryTag == "" || st.entryTag == "NONE") return false;
   double tot = 0.0;
   if(!StTotal(st, tot)) return false;
   double pend = tot - (st.isScalp ? gScPartBooked : gSwPartBooked);
   if(MathAbs(pend) < 0.00001) pend = 0.00001;
   if(st.isScalp) gPendingClosePLScalp = pend; else gPendingClosePLSwing = pend;
   CloseBasketSafe(st, (tot > 0.0) ? "TP / BREAKEVEN HIT" : "STOP LOSS HIT");
   bool sc = false;
   int  k  = MagicSlot(st.magic, sc);
   if(k >= 0) gStOpenT[sc ? 0 : 1][k] = 0;
   return true;
}

//+------------------------------------------------------------------+
//| v18.57 RISK MATHS                                                 |
//| Jolt: size of the 1-in-1000 M5 move (generalized Pareto tail of   |
//| the last M5 candles). Total risk: what the open trades can still  |
//| lose. Big drawdown chance: Monte Carlo on the account's own       |
//| hourly results. None of this makes a losing setup profitable.     |
//+------------------------------------------------------------------+
#define RN_HOURS 720   // hours kept
#define RN_MIN   120   // hours needed before the chance is shown
#define RN_BLOCK 12    // hours drawn together, so that losing streaks stay together
#define RN_PATHS 1000
#define RN_LEN   504   // about one month of trading hours
double   gJolt = 0.0;
datetime gJoltT = 0;
double   gRnR[RN_HOURS];            // equity change of each hour, as a fraction
int      gRnN = 0, gRnHead = 0;
double   gRnEq = 0.0;               // equity at the last full hour
datetime gRnT = 0;                  // that hour
datetime gRnSnap = 0;               // the exact time of that equity, deposits after it are taken out
double   gRnProb = -1.0;            // chance (0-1), -1 = not enough hours
double   gRiskNow = 0.0;            // % the open trades can still lose
datetime gRiskT = 0;
int      gRiskCnt = -1;

double JoltPx()
{
   datetime h = iTime(_Symbol, PERIOD_H1, 0);
   if(gJolt > 0.0 && h == gJoltT) return gJolt;
   int n = MathMin(2000, iBars(_Symbol, PERIOD_M5) - 2);
   double fb = 3.0 * CalcFastAtr(PERIOD_M15, 14); // too few candles
   if(n < 400) return MathMax(gJolt, fb);
   double z[];
   ArrayResize(z, n);
   for(int i = 0; i < n; i++)
   {
      double o = iOpen(_Symbol, PERIOD_M5, i + 1);
      z[i] = MathMax(iHigh(_Symbol, PERIOD_M5, i + 1) - o, o - iLow(_Symbol, PERIOD_M5, i + 1));
   }
   ArraySort(z);
   int    k  = n / 20;                 // the largest 5 %
   double u  = z[n - k - 1];
   double a0 = 0.0, a1 = 0.0;          // probability weighted moments
   for(int i = 0; i < k; i++)
   {
      double ex = z[n - k + i] - u;
      a0 += ex;
      a1 += ex * (1.0 - ((double)i + 0.65) / (double)k);
   }
   a0 /= (double)k;
   a1 /= (double)k;
   double q = u + 3.9 * a0;            // exponential tail
   if(a0 - 2.0 * a1 > 0.0)
   {
      double xi = 2.0 - a0 / (a0 - 2.0 * a1);
      if(xi > 0.02)
      {
         xi = MathMin(0.5, xi);
         double sg = a0 * (1.0 - xi);
         q = u + sg / xi * (MathPow(50.0, xi) - 1.0); // 5 % -> 0.1 %
      }
   }
   gJolt  = q;
   gJoltT = h;
   return gJolt;
}

// $ a full losing basket costs per 1.00 base lot: all legs at the SL, or all legs up to the 1:1 lock
double BasketPlanUsd()
{
   int    legs = (RecMode() == REC_OFF) ? 1 : MathMax(1, InpFreezeTriggerLegs);
   double mm   = InpUseDCA ? MathMax(1.0, InpMartiMaxMult) : 1.0;
   double dist = 0.0;
   if(InpFixedSL > 0.0) dist = InpFixedSL * (1.0 + (legs - 1) * mm);
   else
   {
      double stp = MathMax(GetRecoveryStepDist(true), GetRecoveryStepDist(false));
      double all = NormalLockDist(stp), d = 0.0;
      dist = all;
      if(legs > 1)
         for(int k = 1; k < InpFreezeTriggerLegs; k++)
         {
            d += stp * (1.0 + STEP_GROW_LIN * (k - 1) + STEP_GROW_QUAD * (k - 1) * (k - 2));
            dist += mm * MathMax(0.0, all - d);
         }
   }
   return dist * MoneyPerPriceUnit(1.0);
}

// less lot while the account is down or while a big drawdown is likely
double RiskScale()
{
   double lim = (InpMaxDDPct > 0.0) ? InpMaxDDPct : 25.0;
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double day = (gDayStartEquity > 0.0) ? (gDayStartEquity - eq) / gDayStartEquity * 100.0 : 0.0;
   double m   = MathMax(0.25, 1.0 - MathMax(AccDDPct(), day) / lim);
   if(gRnProb > 0.30)      m *= 0.25;
   else if(gRnProb > 0.10) m *= 0.50;
   return m;
}

double RiskLot()
{
   double per = BasketPlanUsd();
   double bal = MathMin(AccountInfoDouble(ACCOUNT_BALANCE), AccountInfoDouble(ACCOUNT_EQUITY));
   if(per <= 0.0 || bal <= 0.0) return 0.0;
   double raw = bal * InpRiskPct / 100.0 * RiskScale() / per;
   double mn  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   static bool told = false;
   if(raw < mn && !told)
   {
      told = true;
      Print("RISK LOT: ", DoubleToString(InpRiskPct, 2), "% needs less than the smallest lot. The smallest lot is used; a full basket can cost $", DoubleToString(per * mn, 2));
   }
   return NormalizeLot(raw, false);
}

// % of the balance the open trades of this EA on this symbol can still lose from here
double RiskNowPct()
{
   datetime now = TimeCurrent();
   int cnt = PositionsTotal();
   if(now == gRiskT && cnt == gRiskCnt) return gRiskNow;
   gRiskT = now;
   gRiskCnt = cnt;
   double jolt = JoltPx(), plan = BasketPlanUsd();
   double side[2];
   side[0] = 0.0; side[1] = 0.0;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   ulong  mg[];
   double nb[], ns[];
   int    m = 0;
   for(int i = 0; i < cnt; i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      ulong mgc = (ulong)PositionGetInteger(POSITION_MAGIC);
      bool  sc  = false;
      if(MagicSlot(mgc, sc) < 0) continue;
      bool   by  = ((int)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double vol = PositionGetDouble(POSITION_VOLUME), sl = PositionGetDouble(POSITION_SL);
      if(sl > 0.0)
      {
         // a jolt can jump over the SL
         double d = MathMax(jolt, by ? bid - sl : sl - ask);
         side[by ? 0 : 1] += d * MoneyPerPriceUnit(vol);
         continue;
      }
      int j = 0;
      while(j < m && mg[j] != mgc) j++;
      if(j == m)
      {
         m++;
         ArrayResize(mg, m); ArrayResize(nb, m); ArrayResize(ns, m);
         mg[j] = mgc; nb[j] = 0.0; ns[j] = 0.0;
      }
      if(by) nb[j] += vol; else ns[j] += vol;
   }
   for(int j = 0; j < m; j++) // no SL: only the unlocked part can lose more, the lock plan or a jolt
   {
      double net = nb[j] - ns[j];
      if(MathAbs(net) < 1e-9) continue;
      side[net > 0.0 ? 0 : 1] += MathMax(jolt * MoneyPerPriceUnit(MathAbs(net)), MathMin(plan * MathAbs(net), plan * RiskBaseLot()));
   }
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   gRiskNow = (bal > 0.0) ? MathMax(side[0], side[1]) / bal * 100.0 : 0.0;
   return gRiskNow;
}

double RiskBaseLot() // lot of the next trade
{
   double l = MathMax(CalcBaseLot(true), CalcBaseLot(false));
   return (l > 0.0) ? l : SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
}

bool RiskCapFull()
{
   if(InpMaxTotalRiskPct <= 0.0) return false;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(bal <= 0.0) return true;
   double next = MathMax(JoltPx(), InpFixedSL) * MoneyPerPriceUnit(RiskBaseLot()) / bal * 100.0;
   double now  = RiskNowPct();
   return (now > 0.0 && now + next > InpMaxTotalRiskPct); // the first trade is always allowed
}

string RnFile() { return "DualQuant_hours_" + _Symbol + ".bin"; }

double RnFlow(datetime from) // deposits and withdrawals since then
{
   if(!HistorySelect(from, TimeCurrent() + 86400)) return 0.0;
   double sum = 0.0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      long ty = HistoryDealGetInteger(d, DEAL_TYPE);
      if(ty != DEAL_TYPE_BALANCE && ty != DEAL_TYPE_CREDIT && ty != DEAL_TYPE_BONUS) continue;
      if((datetime)HistoryDealGetInteger(d, DEAL_TIME) > from) sum += HistoryDealGetDouble(d, DEAL_PROFIT);
   }
   return sum;
}

void RnSave()
{
   if(MQLInfoInteger(MQL_TESTER)) return;
   int h = FileOpen(RnFile(), FILE_WRITE | FILE_BIN);
   if(h == INVALID_HANDLE) return;
   FileWriteDouble(h, (double)AccountInfoInteger(ACCOUNT_LOGIN));
   FileWriteDouble(h, (double)gRnT);
   FileWriteDouble(h, (double)gRnSnap);
   FileWriteDouble(h, gRnEq);
   FileWriteDouble(h, (double)gRnN);
   for(int i = 0; i < gRnN; i++) FileWriteDouble(h, gRnR[(gRnHead - gRnN + i + RN_HOURS) % RN_HOURS]);
   FileClose(h);
}

void RnLoad()
{
   gRnN = 0; gRnHead = 0; gRnEq = 0.0; gRnT = 0; gRnSnap = 0; gRnProb = -1.0;
   if(MQLInfoInteger(MQL_TESTER) || !FileIsExist(RnFile())) return;
   int h = FileOpen(RnFile(), FILE_READ | FILE_BIN);
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) >= 40 && FileReadDouble(h) == (double)AccountInfoInteger(ACCOUNT_LOGIN)) // another account: start again
   {
      datetime t = (datetime)(long)FileReadDouble(h);
      datetime sn = (datetime)(long)FileReadDouble(h);
      double   e = FileReadDouble(h);
      int      n = (int)FileReadDouble(h);
      if(n >= 0 && n <= RN_HOURS && e > 0.0 && t > 0 && t <= TimeCurrent() && FileSize(h) >= (ulong)(40 + 8 * n) && sn >= t && sn <= TimeCurrent())
      {
         for(int i = 0; i < n; i++)
         {
            double v = FileReadDouble(h);
            gRnR[i] = MathIsValidNumber(v) ? MathMax(-0.95, MathMin(5.0, v)) : 0.0;
         }
         gRnN = n; gRnHead = n % RN_HOURS; gRnEq = e; gRnT = t; gRnSnap = sn;
         RnSimulate();
      }
   }
   FileClose(h);
}

// Monte Carlo: chance that the account falls Max DD % below its peak within about a month
void RnSimulate()
{
   if(gRnN < RN_MIN) { gRnProb = -1.0; return; }
   if(MQLInfoInteger(MQL_TESTER) && InpRiskPct <= 0.0) return; // saves tester time: only the risk lot uses it
   double lim = ((InpMaxDDPct > 0.0) ? InpMaxDDPct : 25.0) / 100.0;
   uint   s   = 2463534242;            // own generator: the same history gives the same answer
   int    hit = 0;
   for(int p = 0; p < RN_PATHS; p++)
   {
      double e = 1.0, pk = 1.0;
      bool   bad = false;
      for(int i = 0; i < RN_LEN && !bad; i += RN_BLOCK)
      {
         s ^= s << 13; s ^= s >> 17; s ^= s << 5;
         int a = (int)(s % (uint)(gRnN - RN_BLOCK + 1));
         for(int k = 0; k < RN_BLOCK; k++)
         {
            e *= 1.0 + gRnR[(gRnHead - gRnN + a + k + RN_HOURS) % RN_HOURS];
            if(e > pk) pk = e;
            if(e <= pk * (1.0 - lim)) { bad = true; break; }
         }
      }
      if(bad) hit++;
   }
   double old = gRnProb;
   gRnProb = (double)hit / (double)RN_PATHS;
   if(gRnProb > 0.30 && old <= 0.30)
      EaNotify("RISK: " + DoubleToString(gRnProb * 100.0, 0) + "% chance of a " + DoubleToString(lim * 100.0, 0) + "% drawdown within a month at this pace. Use smaller lots.");
}

void RnUpdate() // once per new H1 candle
{
   datetime h = iTime(_Symbol, PERIOD_H1, 0);
   if(h <= 0 || h == gRnT) return;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq <= 0.0) return;
   if(gRnEq > 0.0 && gRnT > 0 && h > gRnT)
   {
      double base = gRnEq + RnFlow(gRnSnap);
      if(base > 0.0)
      {
         gRnR[gRnHead] = MathMax(-0.95, MathMin(5.0, eq / base - 1.0));
         gRnHead = (gRnHead + 1) % RN_HOURS;
         if(gRnN < RN_HOURS) gRnN++;
      }
   }
   gRnEq = eq;
   gRnT  = h;
   gRnSnap = TimeCurrent();
   RnSimulate();
   RnSave();
}

string RiskPanelTxt()
{
   return "RISK open " + DoubleToString(RiskNowPct(), 1) + "%" + (InpMaxTotalRiskPct > 0.0 ? "/" + DoubleToString(InpMaxTotalRiskPct, 1) : "") +
          " | jolt " + DoubleToString(JoltPx(), (_Digits > 3) ? _Digits : 1) + " | big DD " +
          (gRnProb < 0.0 ? IntegerToString(gRnN) + "/" + IntegerToString(RN_MIN) + "h" : DoubleToString(gRnProb * 100.0, 0) + "%") +
          (InpRiskPct > 0.0 ? " | lot " + DoubleToString(RiskLot(), 2) : "");
}

void ManageUnlimitedTrendExit(BasketState &st)
{
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   if(b.totalCount == 0)
   {
      if(StFlat(st)) return; // v18.56 closed by the broker SL / TP
      if(IsBasketFreezeLocked(st) || GetBasketRelockPrice(st) > 0.0)
         SetBasketFreezeLock(st, false, 0.0, 0);
      if(st.trailArmed || st.zoneUpper > 0.0) { ResetZoneState(st); ResetTrailPeaks(st); ResetPruneState(st); }
      if(!st.isScalp && (gSwingStrong || gSwingPeakPx > 0.0)) { gSwingStrong = false; gSwingPeakPx = 0.0; }
      if(st.isScalp) gScPartBooked = 0.0; else gSwPartBooked = 0.0; // v18.40
      return;
   }

   if(StopsRun(st, b)) return;       // v18.56 fixed SL / TP, breakeven
   bool trailOff = TrailOff(st, b);  // v18.56

   // v18.51 third engine: the whole basket closes the moment it is in profit after costs
   bool isFast = FstIs(st);
   if(isFast && !trailOff && FstQuickClose(st, b)) return;

   // v18.23 Upgrade 5: Scalp-to-Swing Cross-Rescue
   if(!st.isScalp && InpUseCrossRescue && b.netPL < 0.0 && gScalpRescueBank >= InpCrossRescueMinUsd)
   {
      if(TryScalpCrossRescueSwing(st, b))
      {
         GetBasketInfo(st.magic, b);
         if(b.totalCount == 0) return;
      }
   }

   // v18.23 Upgrade 4: 1:1 Freeze Lock & Smart Reversal Unwind
   if(InpUseFreezeLock && (IsBasketFreezeLocked(st) || GetBasketRelockPrice(st) > 0.0))
   {
      if(ManageFreezeLockAndUnwind(st, b)) return;
   }

   // v18.23 Upgrade 1: Partial Liquidation / Hedge Harvesting
   if(InpUseHedgeHarvest && b.totalCount >= 2 && b.buyLots > 0.0 && b.sellLots > 0.0)
   {
      if(ManageHedgeHarvesting(st, b)) return;
   }

   if(isFast) return; // v18.51: no promotion, pyramid or trail
   if(trailOff) { st.statusText = "TRAIL OFF: SL / TP ONLY"; return; } // v18.56: no extra legs, partials or trail

   // Prevent stale trailing peak after drawdown dip
   if(b.netPL < -0.50 && st.trailArmed) ResetTrailPeaks(st);

   // Scalp-to-Swing Sustain Promotion + Companion Swing Co-Entry
   if(st.isScalp && !st.promotedToSwing && InpPromoteScalpToSwg && !PureScalping() && (b.buyLots <= 0.0 || b.sellLots <= 0.0) && b.netPL >= ArmUsd(false, MathMax(b.buyLots, b.sellLots))) // v18.43: signal adds keep it promotable; v18.47: ATR x lots
   {
      int domDir = (b.buyLots >= b.sellLots) ? 1 : -1;
      bool sustained = (gMtfEmaDir[2] == domDir && gMtfEmaDir[3] == domDir &&
                        ((domDir > 0 && gMtfBullCount >= 6) || (domDir < 0 && gMtfBearCount >= 6)));
      if(sustained)
      {
         st.promotedToSwing = true;
         st.statusText      = "SWING PROMO!";
         gStatusText        = "[SCALP] PROMOTED TO SWING RUNNER!";
         SaveCoreStateGV();
         TryOpenCompanionSwing(domDir, st.entryTag);
      }
   }
   if(st.isScalp && st.promotedToSwing && TryPromoHandover(st, b)) return; // v18.43 (B)

   // M1 Stagnation Profit Exit
   if(InpStagnationExit && st.isScalp && !st.promotedToSwing && !gScHp && InpUseSpikeAndStag && b.totalCount == 1 && b.netPL >= 0.50)
   {
      if((TimeCurrent() - b.firstOpenTime) >= InpStagnationSec && gHmmState == HMM_RANGING)
      {
         CloseBasketSafe(st, "STAGNATION PROFIT");
         return;
      }
   }

   // Safe Trend Pyramiding on Strong Runners
   bool actAsSwing = (!st.isScalp || st.promotedToSwing);
   bool isHp = st.isScalp ? gScHp : gSwHp; // v18.45 high-probability basket
   // v18.47: no pyramid on a fast-recovery trade, so its risk stays one base lot
   bool isFrcB = InpUseTrendPyramiding && (st.entryTag == "FRC" || BasketHasTag(st.magic, "_FRC_"));
   if(InpUseTrendPyramiding && !isHp && !isFrcB && actAsSwing && !(!st.isScalp && gSwingStrong) && b.totalCount <= InpMaxPyramidAdds &&
      b.netPL >= GetAtrM15() * MoneyPerPriceUnit(NormalizeLot(CalcBaseLot(st.isScalp) * 0.50, false)) && // v18.47: 1 ATR on the new leg
      (TimeCurrent() - st.lastPyramidTime) >= InpPyrWaitSec &&
      (TimeCurrent() - gLastOrderFailTime) >= 10)
   {
      int domDir = (b.buyLots >= b.sellLots) ? 1 : -1;
      bool strongDir = (gHmmState == HMM_TRENDING && ((domDir > 0 && gMtfBullCount >= 7) || (domDir < 0 && gMtfBearCount >= 7)));
      // v18.43: add only on a fresh extension beyond the last open (no stacking at one price)
      double stAtr = GetAtrM15();
      double stPx  = (domDir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double stRef = (domDir > 0) ? b.lastBuyPx : b.lastSellPx; // newest leg on the pyramid side (not a hedge leg)
      bool pyrStepOk = (InpPyrStepAtr <= 0.0) ||
                       (stAtr > 0.0 && stRef > 0.0 &&
                        ((domDir > 0 && stPx >= stRef + InpPyrStepAtr * stAtr) ||
                         (domDir < 0 && stPx <= stRef - InpPyrStepAtr * stAtr)));
      if(strongDir && pyrStepOk && !MaxDDStop() && BolPyrOk(1, domDir) && BiasAllows(domDir) && SideAllowed(domDir) && !RoomBlocksEntry(domDir) && !gTradingPaused && !gDayProfitLocked && !FriEntryBlock() && !MxBlocksEntry(domDir) && IsTradeExecutionAllowed() && IsSpreadAcceptable())
      {
         double pyrLot = NormalizeLot(CalcBaseLot(st.isScalp) * 0.50, false);
         ENUM_ORDER_TYPE oType = (domDir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
         if(HasEnoughMargin(oType, pyrLot) && CanAddExposure(st.magic, pyrLot))
         {
            trade.SetExpertMagicNumber(st.magic);
            SetAutoFilling(_Symbol);
            bool ok = (domDir > 0) ? trade.Buy(pyrLot, _Symbol, 0.0, StSL(1), StTP(1), st.tag + "_PYR_B")
                                   : trade.Sell(pyrLot, _Symbol, 0.0, StSL(-1), StTP(-1), st.tag + "_PYR_S");
            if(ok && TradeRetcodeSuccessful()) { gBasketCacheValid = false; st.lastPyramidTime = TimeCurrent(); st.statusText = "PYRAMID +"; }
            else gLastOrderFailTime = TimeCurrent();
         }
      }
   }

   // v18.37 Strong runner pyramiding: add on a fresh extension, keep a 1 ATR profit cushion
   if(InpUseTrendPyramiding && !isHp && !isFrcB && !st.isScalp && gSwingStrong && (b.buyLots <= 0.0 || b.sellLots <= 0.0) &&
      b.totalCount < 1 + SW_PYR_MAX && b.netPL > 0.0 && (TimeCurrent() - st.lastPyramidTime) >= InpRunPyrWaitSec &&
      (TimeCurrent() - gLastOrderFailTime) >= 10 &&
      !gTradingPaused && !gDayProfitLocked && !FriEntryBlock() && IsTradeExecutionAllowed() && IsSpreadAcceptable())
   {
      int pd = (b.buyLots > 0.0) ? 1 : -1;
      double atrP = GetAtrM15();
      double pAsk = SymbolInfoDouble(_Symbol, SYMBOL_ASK), pBid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double pPx  = (pd > 0) ? pAsk : pBid;
      bool stepOk = (atrP > 0.0 && b.lastOpenPrice > 0.0 &&
                     ((pd > 0 && pPx >= b.lastOpenPrice + SW_PYR_STEP_ATR * atrP) ||
                      (pd < 0 && pPx <= b.lastOpenPrice - SW_PYR_STEP_ATR * atrP)));
      if(stepOk && !MaxDDStop() && StrongTrendDir() == pd && BolPyrOk(1, pd) && !MxBlocksEntry(pd) && BiasAllows(pd) && SideAllowed(pd) && !RoomBlocksEntry(pd)) // v18.43, v18.50 Bollinger
      {
         double pyrLot  = NormalizeLot(CalcBaseLot(false) * SW_PYR_LOT_FRAC, false);
         double curLots = (pd > 0) ? b.buyLots : b.sellLots;
         double avgPx   = (pd > 0) ? b.avgBuyPrice : b.avgSellPrice;
         double newAvg  = (pyrLot > 0.0 && curLots + pyrLot > 0.0) ? (avgPx * curLots + pPx * pyrLot) / (curLots + pyrLot) : 0.0;
         bool cushion   = (newAvg > 0.0 && ((pd > 0 && pPx - newAvg >= SW_PYR_CUSHION_ATR * atrP) ||
                                            (pd < 0 && newAvg - pPx >= SW_PYR_CUSHION_ATR * atrP)));
         ENUM_ORDER_TYPE pType = (pd > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
         if(cushion && HasEnoughMargin(pType, pyrLot) && CanAddExposure(st.magic, pyrLot))
         {
            trade.SetExpertMagicNumber(st.magic);
            SetAutoFilling(_Symbol);
            bool okP = (pd > 0) ? trade.Buy(pyrLot, _Symbol, 0.0, StSL(1), StTP(1), st.tag + "_RPYR_B")
                                : trade.Sell(pyrLot, _Symbol, 0.0, StSL(-1), StTP(-1), st.tag + "_RPYR_S");
            if(okP && TradeRetcodeSuccessful())
            {
               gBasketCacheValid  = false;
               st.lastPyramidTime = TimeCurrent();
               st.statusText      = "RUNNER PYRAMID +" + IntegerToString(b.totalCount);
               DrawSignalArrow("RPYR", pd, pPx);
               return;
            }
            else gLastOrderFailTime = TimeCurrent();
         }
      }
   }

   // v18.45 HIGH PROBABILITY EXTRA LEGS: while the HP trade extends in profit, add up to
   // InpHighProbLegs legs (each half the HP lot), each on a fresh 0.5 ATR extension beyond the
   // newest leg (no profit-cushion rule). Squeezes the move, 1 minute or 5.
   if(isHp && InpHighProbLegs > 0 && (b.buyLots <= 0.0 || b.sellLots <= 0.0) && b.netPL > 0.0 &&
      (TimeCurrent() - gLastOrderFailTime) >= 10 && !gTradingPaused && !gDayProfitLocked && IsTradeExecutionAllowed())
   {
      int    hd     = (b.buyLots > 0.0) ? 1 : -1;
      double addLot = NormalizeLot(HpLot() * HP_ADD_LOT_FRAC, false); // v18.47: half the fixed HP lot
      double done   = HpAddLots(st.magic);
      int    adds   = (addLot > 0.0) ? (int)MathRound(done / addLot) : 0;
      double hAtr   = st.isScalp ? CalcFastAtr(PERIOD_M5, 14) : GetAtrM15();
      double hPx    = (hd > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double hRef   = (hd > 0) ? b.lastBuyPx : b.lastSellPx;
      bool   hStep  = (hAtr > 0.0 && hRef > 0.0 &&
                       ((hd > 0 && hPx >= hRef + HP_ADD_STEP_ATR * hAtr) || (hd < 0 && hPx <= hRef - HP_ADD_STEP_ATR * hAtr)));
      if(adds < InpHighProbLegs && addLot > 0.0 && hStep && SideAllowed(hd) && !MaxDDStop())
      {
         ENUM_ORDER_TYPE hType = (hd > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
         if(HasEnoughMargin(hType, MathMin(addLot, MaxOrdLot())) && CanAddExposure(st.magic, addLot))
         {
            trade.SetExpertMagicNumber(st.magic);
            SetAutoFilling(_Symbol);
            double got = SendSplitMarket(hd, addLot, st.tag + "_HPADD_" + (hd > 0 ? "B" : "S"));
            if(got > 0.0)
            {
               gBasketCacheValid  = false;
               st.lastPyramidTime = TimeCurrent();
               st.statusText      = "HP LEG +" + IntegerToString(adds + 1) + "/" + IntegerToString(InpHighProbLegs) + " " + DoubleToString(got, 2) + "L";
               gStatusText        = "[" + st.tag + "] " + st.statusText;
               DrawSignalArrow("HPADD", hd, hPx);
               return;
            }
            gLastOrderFailTime = TimeCurrent();
         }
      }
   }

   // v18.45: a one-sided HP basket exits on the price trail only (no $ trail, no partials)
   if(isHp && (b.buyLots <= 0.0 || b.sellLots <= 0.0)) { HpPriceTrail(st, b); return; }

   // Arm & Trail Unlimited Profit Runner (No Fixed TP / Profit-Only Tight SL on Trend Flip)
   // v18.26: arm level = ATR move on the open (net) lots; the $ input is the minimum.
   double armLots = MathAbs(b.buyLots - b.sellLots);
   if(armLots <= 0.0) armLots = MathMax(b.buyLots, b.sellLots);
   double minArm = ArmUsd(actAsSwing, armLots); // v18.47: market based only (ATR x lots, min 2x spread)
   if(b.totalCount > 1) minArm = MathMax(2.0, minArm * 0.55); // Faster breakeven+ exit on recovery baskets
   if(InpTrailStart > 0.0) minArm = InpTrailStart * MoneyPerPriceUnit(armLots); // v18.56 input

   // v18.34: once armed the trail keeps running below minArm (before, the floor was
   // below minArm and the trail could never fire). Still closes only in profit.
   bool oneSided = (b.buyLots <= 0.0 || b.sellLots <= 0.0);
   if(!st.isScalp && !gSwingStrong && oneSided && b.netPL > 0.0 && gHmmState == HMM_TRENDING &&
      ((b.buyLots > 0.0 && gMtfBullCount >= SW_STRONG_MTF) || (b.sellLots > 0.0 && gMtfBearCount >= SW_STRONG_MTF)))
   {
      gSwingStrong = true; // v18.34 mid-trade upgrade to strong runner
      SaveCoreStateGV();
   }

   // v18.43 LIQUIDITY PARTIAL: once per basket, book part of the runner at the next liquidity level
   // (PDH/PDL, PWH/PWL, day high/low, Asia, H4/D1 swing). Profitable legs only.
   bool liqDone = st.isScalp ? gScLiqDone : gSwLiqDone;
   if(InpLiqPartial && InpUseTrendRoom && !liqDone && !isHp && oneSided && b.netPL > 0.0 &&
      !(InpTrendNoPartial && BasketRiding(st, (b.buyLots > 0.0) ? 1 : -1))) // v18.43: trend running -> no partial
   {
      int    ld    = (b.buyLots > 0.0) ? 1 : -1;
      double lvl   = (ld > 0) ? gLiqB : gLiqS;
      double atrL  = GetAtrM15();
      double lPx   = (ld > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double lAvg  = (ld > 0) ? b.avgBuyPrice : b.avgSellPrice;
      double lLots = (ld > 0) ? b.buyLots : b.sellLots;
      double lDist = (ld > 0) ? lvl - lPx : lPx - lvl;
      bool   lGain = (lAvg > 0.0 && atrL > 0.0 && ((ld > 0) ? lPx - lAvg : lAvg - lPx) >= 0.30 * atrL);
      if(lvl > 0.0 && lGain && lLots > 0.0 && lDist <= InpLiqTolAtr * atrL)
      {
         double vStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
         double vMin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
         if(vStep <= 0.0) vStep = 0.01;
         double cut = MathFloor(lLots * MathMin(90.0, InpLiqPartialPct) / 100.0 / vStep + 1e-9) * vStep;
         if(cut < vMin - 1e-9 && lLots >= 2.0 * vMin - 1e-9) cut = vMin;
         double doneLots = 0.0, booked = 0.0;
         if(cut >= vMin - 1e-9 && lLots - cut >= vMin - 1e-9)
            doneLots = CloseWinnerLots(st, ld, cut, booked);
         if(st.isScalp) gScLiqDone = true; else gSwLiqDone = true; // one try per basket
         if(InpOnePartialOnly && doneLots > 0.0) { if(st.isScalp) gScPartDone = true; else gSwPartDone = true; }
         SaveCoreStateGV();
         if(doneLots > 0.0)
         {
            if(st.trailArmed) { st.peakProfit *= MathMax(0.0, (lLots - doneLots) / lLots); SaveTrailPeakGV(st); }
            if(st.isScalp) gScPartBooked += booked; else gSwPartBooked += booked;
            FrcPartialToBank(st, booked); // v18.47
            SaveCoreStateGV();
            string lnm = (ld > 0) ? gLiqNameB : gLiqNameS;
            st.statusText = "LIQ PARTIAL " + lnm + " " + DoubleToString(doneLots, 2) + "L +$" + DoubleToString(booked, 2);
            gStatusText   = "[" + st.tag + "] " + st.statusText;
            EaNotify(st.tag + " " + st.statusText);
            return;
         }
      }
   }

   if(b.netPL >= minArm || st.trailArmed)
   {
      if(!st.trailArmed)
      {
         st.trailArmed     = true;
         st.peakProfit     = b.netPL;
         st.peakKalmanBuy  = gKalmanPrice;
         st.peakKalmanSell = gKalmanPrice;
         SaveTrailPeakGV(st); // v18.36
      }
      if(b.netPL > st.peakProfit) { st.peakProfit = b.netPL; SaveTrailPeakGV(st); }

      // v18.39 RUNNER PARTIAL PROFIT: once per basket, book InpRunnerPartialPct of the lots
      // (profitable legs only) when price is InpRunnerPartialAtr x ATR beyond the average.
      bool partDone = st.isScalp ? gScPartDone : gSwPartDone;
      if(InpRunnerPartialPct > 0.0 && !partDone && !isHp && oneSided && b.netPL > 0.0 &&
         !(RoomAtr((b.buyLots > 0.0) ? 1 : -1) > InpRoomWideAtr) && // v18.43: wide room -> let it run to the target
         !(InpTrendNoPartial && BasketRiding(st, (b.buyLots > 0.0) ? 1 : -1)))  // v18.43: trend running -> no partial
      {
         int    rd    = (b.buyLots > 0.0) ? 1 : -1;
         double rAtr  = actAsSwing ? GetAtrM15() : CalcFastAtr(PERIOD_M5, 14);
         double rAvg  = (rd > 0) ? b.avgBuyPrice : b.avgSellPrice;
         double rPx   = (rd > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         double rLots = (rd > 0) ? b.buyLots : b.sellLots;
         if(rAtr > 0.0 && rAvg > 0.0 && rLots > 0.0 &&
            ((rd > 0 && rPx - rAvg >= InpRunnerPartialAtr * rAtr) || (rd < 0 && rAvg - rPx >= InpRunnerPartialAtr * rAtr)))
         {
            double vStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
            double vMin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
            if(vStep <= 0.0) vStep = 0.01;
            double cut = MathFloor(rLots * MathMin(90.0, InpRunnerPartialPct) / 100.0 / vStep + 1e-9) * vStep;
            if(cut < vMin - 1e-9 && rLots >= 2.0 * vMin - 1e-9) cut = vMin; // v18.40: small lots -> book one min lot
            double doneLots = 0.0, booked = 0.0;
            if(cut >= vMin - 1e-9 && rLots - cut >= vMin - 1e-9)
               doneLots = CloseWinnerLots(st, rd, cut, booked);
            if(st.isScalp) gScPartDone = true; else gSwPartDone = true; // one try per basket (too small = skip)
            if(InpOnePartialOnly && doneLots > 0.0) { if(st.isScalp) gScLiqDone = true; else gSwLiqDone = true; } // v18.43
            SaveCoreStateGV();
            if(doneLots > 0.0)
            {
               st.peakProfit *= MathMax(0.0, (rLots - doneLots) / rLots); // peak of the lots still open
               if(st.isScalp) gScPartBooked += booked; else gSwPartBooked += booked; // v18.40
               FrcPartialToBank(st, booked); // v18.47
               SaveCoreStateGV();
               SaveTrailPeakGV(st);
               st.statusText = "PARTIAL " + DoubleToString(doneLots, 2) + "L +$" + DoubleToString(booked, 2);
               gStatusText   = "[" + st.tag + "] " + st.statusText;
               return;
            }
         }
      }

      int domDir = (b.buyLots >= b.sellLots) ? 1 : -1;

      // v18.34 STRONG SWING RUNNER: loose chandelier trail, big give-back, profit only.
      if(!st.isScalp && gSwingStrong && oneSided)
      {
         double atr15 = GetAtrM15();
         double curPx = (domDir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         if(curPx > 0.0 && (gSwingPeakPx <= 0.0 || (domDir > 0 && curPx > gSwingPeakPx) || (domDir < 0 && curPx < gSwingPeakPx)))
            gSwingPeakPx = curPx;
         double runStop = 0.0;
         double rr = RoomAtr(domDir), rm = 1.0; // v18.43: tight near a target, looser with room ahead
         if(rr >= 0.0) rm = (rr < InpRoomTightAtr) ? 0.6 : ((rr > InpRoomWideAtr) ? 1.2 : 1.0);
         bool htfFlip = (gMtfEmaDir[3] == -domDir && gMtfEmaDir[5] == -domDir); // M15 + H1 closed against EMA21
         if(htfFlip) RideClear(st);              // v18.43: confirmed flip ends the trend ride
         bool riding = (!htfFlip && BasketRiding(st, domDir));
         if(riding) rm = MathMax(1.0, rm);       // trend running: never tighter than normal
         if(atr15 > 0.0 && gSwingPeakPx > 0.0)
            runStop = (domDir > 0) ? gSwingPeakPx - SW_RUN_ATR_MULT * rm * atr15 : gSwingPeakPx + SW_RUN_ATR_MULT * rm * atr15;
         // v18.48 structure trail: riding -> the stop sits behind the protected M15 swing (looser);
         // an M15 close beyond that swing = the trend turned -> close now (profit only)
         bool sIntact = false;
         if(riding)
         {
            double sLvl = StructLevel(domDir, PERIOD_M15);
            if(StructBroken(domDir, PERIOD_M15, sLvl))
            {
               riding = false; // normal runner trail until the swing is reclaimed
               if(b.netPL > 0.50) { CloseBasketSafe(st, "RUNNER STRUCTURE BREAK"); return; }
            }
            else if(sLvl > 0.0 && atr15 > 0.0)
            {
               sIntact = true;
               double sStop = (domDir > 0) ? sLvl - STRUCT_STOP_ATR * atr15 : sLvl + STRUCT_STOP_ATR * atr15;
               if(runStop > 0.0) runStop = (domDir > 0) ? MathMin(runStop, sStop) : MathMax(runStop, sStop);
            }
         }
         bool atrHit  = (runStop > 0.0 && ((domDir > 0 && curPx <= runStop) || (domDir < 0 && curPx >= runStop)));
         double give  = htfFlip ? SW_RUN_FLIP_GIVEBACK : (riding ? MathMax(SW_RUN_GIVEBACK, TrendTrailPct()) : SW_RUN_GIVEBACK);
         if(sIntact) give = MathMax(give, STRUCT_RIDE_GIVE);
         gLastTrailPct[1] = give;
         double runFloor = st.peakProfit * (1.0 - give / 100.0);
         bool giveHit = (b.netPL <= runFloor);
         if(b.netPL > 0.50 && (atrHit || giveHit))
         {
            if(riding && !htfFlip) LrnTrailNote(false, domDir, true); // v18.43: judge this trend exit later
            CloseBasketSafe(st, atrHit ? "RUNNER ATR TRAIL" : (htfFlip ? "RUNNER HTF FLIP" : "RUNNER GIVEBACK"));
            return;
         }
         st.statusText = "STRONG RUNNER peak $" + DoubleToString(st.peakProfit, 1) +
                         " trail " + DoubleToString(runStop, _Digits) + (htfFlip ? " HTF-FLIP" : "");
         return;
      }

      if(domDir > 0)
      {
         if(st.peakKalmanBuy <= 0.0 || gKalmanPrice > st.peakKalmanBuy) st.peakKalmanBuy = gKalmanPrice;
      }
      else
      {
         if(st.peakKalmanSell <= 0.0 || gKalmanPrice < st.peakKalmanSell) st.peakKalmanSell = gKalmanPrice;
      }

      // Detect Trend Flip -> Switch to Tight Profit-Only SL
      // v18.26: Kalman flip buffer from ATR; fixed points only as fallback.
      double rideBuf = GetAtrM15() * (actAsSwing ? ATR_RIDE_MULT_SWING : ATR_RIDE_MULT_SCALP);
      if(rideBuf <= 0.0) rideBuf = (gEffKalmanRidePts * _Point) * (actAsSwing ? 1.5 : 1.0);
      bool kalmanFlip = (domDir > 0 && st.peakKalmanBuy  > 0.0 && gKalmanPrice < st.peakKalmanBuy  - rideBuf) ||
                        (domDir < 0 && st.peakKalmanSell > 0.0 && gKalmanPrice > st.peakKalmanSell + rideBuf);
      bool wickFlip   = (gWickConsensusDir != 0 && gWickConsensusDir != domDir);
      bool ridingNow  = BasketRiding(st, domDir); // v18.43 latched
      // v18.43: while the trend runs, only a confirmed flip tightens (Kalman flip + M15 closed against EMA21)
      bool trendFlipped = (ridingNow && InpTrendConfirmFlip) ? (kalmanFlip && gMtfEmaDir[3] == -domDir) : (kalmanFlip || wickFlip);
      if(trendFlipped) RideClear(st);

      double retracePct = trendFlipped ? InpTightFlipRetracePct
                          : MathMax(5.0, MathMin(80.0, LrnTrailRetracePct(!actAsSwing) + RoomTrailAdj(domDir))); // v18.42 self-tune, v18.43 trend room
      bool ridingT = (!trendFlipped && ridingNow);
      if(ridingT) // v18.43: trend running -> loose trail; room / self-tune may loosen it, never tighten it
         retracePct = MathMin(90.0, MathMax(TrendTrailPct(), LrnTrailRetracePct(!actAsSwing) + MathMax(0.0, RoomTrailAdj(domDir))));
      // v18.48 structure trail: riding with the protected swing (M15 swing / M5 scalp) intact -> looser;
      // a close beyond it = the trend turned -> close now (profit only), else back to the tight trail
      bool sBrk = false;
      if(ridingT)
      {
         ENUM_TIMEFRAMES sTf = actAsSwing ? PERIOD_M15 : PERIOD_M5;
         double sLvl = StructLevel(domDir, sTf);
         if(StructBroken(domDir, sTf, sLvl))
         {
            if(b.netPL > 0.50) { CloseBasketSafe(st, "STRUCTURE BREAK PROFIT"); return; }
            sBrk = true;     // in less than $0.50 profit: tight trail until the swing is reclaimed
            ridingT = false;
            retracePct = InpTightFlipRetracePct;
         }
         else if(sLvl > 0.0) retracePct = MathMin(90.0, MathMax(retracePct, STRUCT_RIDE_GIVE));
      }
      gLastTrailPct[st.isScalp ? 0 : 1] = retracePct;
      double floorProfit = st.peakProfit * (1.0 - retracePct / 100.0);
      if(floorProfit < 0.50) floorProfit = 0.50;

      if(b.netPL <= floorProfit && b.netPL > 0.0)
      {
         if(!trendFlipped && !sBrk) LrnTrailNote(!actAsSwing, domDir, ridingT); // v18.42: judge this exit later (v18.43: trend slot)
         CloseBasketSafe(st, trendFlipped ? "FLIP TIGHT PROFIT SL" : (sBrk ? "STRUCTURE BREAK PROFIT" : "RUNNER TRAIL PROFIT"));
         return;
      }
      st.statusText = (trendFlipped ? "TIGHT SL $" : (sBrk ? "STRUCT BREAK $" : (ridingT ? "TREND RIDE $" : "RIDE PEAK $"))) + DoubleToString(st.peakProfit, 1) +
                      " trail " + DoubleToString(retracePct, 0) + "%";
   }
}

//+------------------------------------------------------------------+
//| v18.35 SMART MARTINGALE: DCA multiplier from setup strength       |
//+------------------------------------------------------------------+
bool IsDcaExhaustionConfirmed(int wantDir);
double SmartMartiMult(const BasketState &st, const BasketInfo &b, int wantDir, double &strength)
{
   strength = 0.0;
   if(IsDcaExhaustionConfirmed(wantDir)) strength += 0.40;                   // reversal candle / RSI / flow
   int mtfIn = (wantDir > 0) ? gMtfBullCount : gMtfBearCount;
   if(mtfIn >= 6) strength += 0.30; else if(mtfIn >= 5) strength += 0.15;  // bigger trend still on our side
   if(gHmmState == HMM_RANGING) strength += 0.30;                          // ranges mean-revert
   else if(gHmmState == HMM_TRENDING && mtfIn < 5) strength -= 0.30;       // trending against us
   strength = MathMax(0.0, MathMin(1.0, strength));

   double lo = MathMax(1.0, InpMartiMinMult);
   double hi = MathMax(lo, InpMartiMaxMult);
   double m  = lo + (hi - lo) * strength;
   if(InpMartiSlowAfterLegs > 0 && b.totalCount >= InpMartiSlowAfterLegs)
      m = 1.0 + (m - 1.0) * 0.5;
   return m;
}

//+------------------------------------------------------------------+
//| SMART RECOVERY ENGINE (HYBRID DCA + MATH HEDGE + FREEZE LOCK)    |
//+------------------------------------------------------------------+
// v18.32: a DCA leg needs a sign that the move against us is tiring.
bool IsDcaExhaustionConfirmed(int wantDir)
{
   if(iBars(_Symbol, PERIOD_M5) < 30) return true;
   double o1 = iOpen(_Symbol, PERIOD_M5, 1), c1 = iClose(_Symbol, PERIOD_M5, 1);
   double h1 = iHigh(_Symbol, PERIOD_M5, 1), l1 = iLow(_Symbol, PERIOD_M5, 1);
   double rng = h1 - l1;
   bool wick = false;
   if(rng > 0.0)
   {
      double loW = MathMin(o1, c1) - l1, hiW = h1 - MathMax(o1, c1);
      wick = (wantDir > 0) ? (loW >= rng * 0.40 && c1 >= l1 + rng * 0.50)
                           : (hiW >= rng * 0.40 && c1 <= h1 - rng * 0.50);
   }
   double rsi = CalcFastRsi(PERIOD_M5, 14, 1);
   bool rsiX = (wantDir > 0) ? (rsi <= DCA_RSI_LOW) : (rsi >= DCA_RSI_HIGH);
   bool realFresh = (gOfRealTime > 0 && TimeCurrent() - gOfRealTime < 30);
   double buyPct = realFresh ? gOfRealBuyPct : gOfBuyPct2m;
   bool flow = (wantDir > 0) ? (buyPct >= DCA_FLOW_PCT) : (buyPct <= 100.0 - DCA_FLOW_PCT);
   return (wick || rsiX || flow);
}

//+------------------------------------------------------------------+
//| v18.47 AVERAGE RECOVERY (built in). A basket whose lock opened    |
//| (unwind, relock guard on) and whose loser side the market has     |
//| turned to gets up to 3 averaging legs on that side, only with a   |
//| confirmed turn: M5 past EMA21 that way and a fresh HP signal or   |
//| HMM TREND + 7/10 TF. Each leg is at a better price than the side's|
//| average and 0.5 ATR from the last one.                            |
//| DD guard: every leg pulls the relock price to 0.5 ATR behind it   |
//| and is only as big as that tighter relock pays for, so the        |
//| basket's worst case (relock) is never worse than before the leg.  |
//+------------------------------------------------------------------+
bool TryAvgRecovery(BasketState &st, const BasketInfo &b)
{
   if(gTradingPaused || !gIsHedgingAccount || !InpUseFreezeLock) return false;
   if(IsBasketFreezeLocked(st) || GetUnwindStage(st) < 1) return false;
   double rlPx  = GetBasketRelockPrice(st);
   int    rlDir = GetBasketRelockDir(st);
   if(rlPx <= 0.0 || rlDir == 0) return false;
   int ld = -rlDir; // the loser side; the market turned its way
   double netL = (ld > 0) ? (b.buyLots - b.sellLots) : (b.sellLots - b.buyLots);
   if(netL <= 0.0) return false;
   if((TimeCurrent() - gLastOrderFailTime) < 10 || (TimeCurrent() - st.lastRecoveryTime) < 60) return false;
   if(!IsTradeExecutionAllowed() || !IsSpreadAcceptable() || !SideAllowed(ld)) return false;
   if(gMxBlock || IsFridayGuardWindow()) return false; // like DCA: no adding into news / the weekend

   // the turn must be confirmed the loser's way
   double e5 = CalcFastEma(PERIOD_M5, 21, 1), c5 = iClose(_Symbol, PERIOD_M5, 1);
   bool m5Ok = (e5 > 0.0) && ((ld > 0) ? (c5 > e5) : (c5 < e5));
   datetime hpT = (ld > 0) ? gHpSigTimeB : gHpSigTimeS;
   datetime hpO = (ld > 0) ? gHpSigTimeS : gHpSigTimeB;
   bool hpOk = (hpT > 0 && hpT > hpO && TimeCurrent() - hpT <= AVG_HP_FRESH_SEC);
   bool trOk = (gHmmState == HMM_TRENDING && MtfInDir(ld) >= InpTrendMinMtf);
   if(!m5Ok || !(hpOk || trOk)) return false;

   double lastAvgPx = 0.0;
   int nAvg = TagLegCount(st.magic, "_AVG_", lastAvgPx);
   if(nAvg >= AVG_MAX_LEGS) return false;
   double atr = GetAtrM15();
   if(atr <= 0.0) return false;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double px  = (ld > 0) ? ask : bid;
   if(nAvg > 0 && MathAbs(px - lastAvgPx) < AVG_GAP_ATR * atr) return false;
   double sideAvg = SideAvgOpen(st.magic, ld); // a real average: better than the side's average open
   if(sideAvg <= 0.0 || ((ld > 0) ? (px >= sideAvg) : (px <= sideAvg))) return false;

   // DD guard: the new relock 0.5 ATR behind this leg must be tighter than the current one, and the
   // leg only as big as the loser side saves by relocking there instead
   double newRl = (ld > 0) ? (ask - AVG_GUARD_ATR * atr) : (bid + AVG_GUARD_ATR * atr);
   bool tighter = (ld > 0) ? (newRl > rlPx) : (newRl < rlPx);
   bool clear   = (ld > 0) ? (newRl < bid) : (newRl > ask); // the new relock must not be hit at once (wide spread)
   if(!tighter || !clear) return false;
   double gain = MathAbs(newRl - rlPx);
   double risk = AVG_GUARD_ATR * atr + (ask - bid);
   double lot  = FloorLotToStep(MathMin(FstIs(st) ? FstLot() : CalcBaseLot(st.isScalp), netL * gain / risk));
   if(lot <= 0.0) return false;
   ENUM_ORDER_TYPE t = (ld > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   // margin for this leg and one normal trade after it (normal trades keep their room)
   if(!HasEnoughMargin(t, lot * 2.0) || !CanAddExposure(st.magic, lot)) { st.statusText = "AVG RECOVERY: MARGIN"; return true; }

   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   double got = SendSplitMarket(ld, lot, st.tag + "_AVG_" + (ld > 0 ? "B" : "S"));
   gBasketCacheValid = false;
   st.lastRecoveryTime = TimeCurrent(); // a failed try waits 60 s (the global fail timer would delay relocks)
   if(got <= 0.0) { st.statusText = "AVG RECOVERY: ORDER FAILED, RETRY"; return true; }
   SetBasketFreezeLock(st, false, newRl, rlDir); // relock guard pulled in (unwind stage kept; saves the state)
   st.statusText = "AVG RECOVERY " + IntegerToString(nAvg + 1) + "/" + IntegerToString(AVG_MAX_LEGS) + " +" +
                   DoubleToString(got, 2) + "L | RELOCK " + DoubleToString(newRl, _Digits);
   gStatusText   = "[" + st.tag + "] " + st.statusText;
   EaNotify("AVG RECOVERY " + st.tag + " " + (ld > 0 ? "BUY " : "SELL ") + DoubleToString(got, 2) + "L, relock " + DoubleToString(newRl, _Digits));
   return true;
}

void ManageSmartRecovery(BasketState &st)
{
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   if(b.totalCount == 0 || b.netPL >= 0.0) return;
   if(IsBasketFreezeLocked(st)) return;

   // Emergency freeze remains enabled while entries are paused; it is a risk-control action.
   // v18.23 Upgrade 4: Emergency 1:1 Drawdown Freeze Trigger
   // v18.30: after an unwind the basket waits behind its relock guard; the leg-count trigger
   // must not re-freeze it at once, and no new recovery legs are added meanwhile.
   bool relockGuard = (GetBasketRelockPrice(st) > 0.0);
   bool isFrc = (st.entryTag == "FRC" || BasketHasTag(st.magic, "_FRC_")); // v18.47 fast-recovery trade: no DCA, locks at 1 step
   bool lockOn = LockAllowed(st.magic); // v18.56: a Fixed SL replaces the lock
   if(lockOn)
   {
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      double basketDDPct = (eq > 0.0) ? ((-b.netPL / eq) * 100.0) : 0.0;
      // v18.45 account-wide lock: account deep in loss -> a losing basket locks 1:1 instead of adding
      // legs (only once it is a full recovery step against, so a fresh trade is not locked on spread)
      bool accLock = false;
      bool fstDD = (!relockGuard && FstIs(st) && FstDDHit()); // v18.53: FAST at its own Max DD % -> the same for its basket
      if(fstDD || (!relockGuard && InpMaxDDPct > 0.0 && AccDDPct() >= InpMaxDDPct))
      {
         double netL = MathAbs(b.buyLots - b.sellLots);
         accLock = (netL > 0.0 && -b.netPL >= MoneyPerPriceUnit(netL) * GetRecoveryStepRaw(st.isScalp));
      }
      bool frcLock = false; // v18.47: a fast-recovery trade one recovery step against locks 1:1 at once
      if(!relockGuard && isFrc)
      {
         double netF = MathAbs(b.buyLots - b.sellLots);
         frcLock = (netF > 0.0 && -b.netPL >= MoneyPerPriceUnit(netF) * GetRecoveryStepRaw(st.isScalp));
      }
      // v18.48: while the DCA step is widened, or DCA is paused / held (news window, Friday, after a
      // profit-pays-loser, v18.49 trend rule), the lock still comes at the normal distance (where the
      // normal grid's last leg would fire it) - with fewer lots open, so a smaller locked loss
      bool volLock = false;
      int  vd0 = (b.buyLots > b.sellLots) ? 1 : -1;
      bool dcaSlowed = (!InpUseDCA || gVolStepMult > 1.0 + 1e-9 || gMxBlock || IsFridayGuardWindow() || DcaTrendHold(b, vd0) ||
                        TimeCurrent() < gPplDcaHold[st.isScalp ? 0 : 1] ||
                        (FstIs(st) && !FstLegRoom(FstLot()))); // v18.52: FAST trade limit reached
      if(!relockGuard && !isFrc && dcaSlowed && InpFreezeTriggerLegs > 1 && b.buyLots != b.sellLots)
      {
         int    vd   = vd0;
         double v0   = SideFirstOpen(st.magic, vd);
         double vPx  = (vd > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
         double vSp  = (gSpdNorm > 0.0) ? gSpdNorm : SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID); // normal spread, not the news spike
         double vStp = GetRecoveryStepRaw(st.isScalp);
         if(InpSpreadAdaptiveRec && vSp > 0.0) vStp = MathMax(vStp, vSp * 4.5);
         double vAdv = (v0 > 0.0 && vPx > 0.0) ? ((vd > 0) ? v0 - vPx : vPx - v0) : 0.0;
         volLock = (vStp > 0.0 && vAdv >= NormalLockDist(vStp));
      }
      int recLegs = RecLegCount(st.magic); // v18.46 fix: entry + DCA / hedge / lock legs only
      if((!relockGuard && recLegs >= InpFreezeTriggerLegs) || accLock || frcLock || volLock || (InpFreezeTriggerDDPct > 0.0 && basketDDPct >= InpFreezeTriggerDDPct))
      {
         string rsn = frcLock ? "FAST RECOVERY 1 STEP"
                      : (accLock ? (fstDD ? ("FAST DD " + DoubleToString(FstDDPct(), 1) + "%") : ("ACCOUNT DD " + DoubleToString(AccDDPct(), 1) + "%"))
                      : ((InpFreezeTriggerDDPct > 0.0 && basketDDPct >= InpFreezeTriggerDDPct)
                         ? ("DD " + DoubleToString(basketDDPct, 1) + "%")
                         : ((volLock && recLegs < InpFreezeTriggerLegs) ? "NORMAL LOCK DISTANCE" : ("LEGS " + IntegerToString(recLegs)))));
         if(ExecuteEmergencyFreezeLock(st, b, rsn)) EaNotify(st.tag + " 1:1 FREEZE LOCK (" + rsn + ") DD $" + DoubleToString(b.netPL, 2));
         return;
      }
   }

   if(relockGuard) // v18.47: average recovery while the market runs the loser's way
   {
      if(!TryAvgRecovery(st, b)) st.statusText = "UNWOUND | RELOCK GUARD ACTIVE";
      return;
   }
   if(isFrc) { st.statusText = "FAST RECOVERY: NO DCA, LOCK AT 1 STEP"; return; } // v18.47

   if(RecMode() == REC_OFF) { st.statusText = lockOn ? "DCA + HEDGE OFF: LOCK ONLY" : "DCA + HEDGE OFF: FIXED SL"; return; } // v18.56
   if(!lockOn && InpFixedSL > 0.0 && RecLegCount(st.magic) >= InpFreezeTriggerLegs) { st.statusText = "MAX LEGS: FIXED SL"; return; } // v18.56: no lock, so no more legs

   // Pause blocks strategy recovery/DCA orders, but not emergency freeze protection above.
   if(gTradingPaused) return;
   if(InpMaxDcaCount > 0 && RecLegCount(st.magic) >= InpMaxDcaCount) return; // 0 = unlimited legs (v18.46: recovery legs)
   if((TimeCurrent() - gLastOrderFailTime) < 10) return;
   if((TimeCurrent() - st.lastRecoveryTime) < (st.isScalp ? 15 : 60)) return;
   if(!IsTradeExecutionAllowed() || !IsSpreadAcceptable()) return;

   ReconstructZoneState(st);

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double spDist = (ask - bid);

   double stepDist = GetRecoveryStepDist(st.isScalp); // v18.26 ATR-adaptive
   if(InpSpreadAdaptiveRec && spDist > 0.0)
      stepDist = MathMax(stepDist, spDist * 4.5);
   // v18.33: a BRK_BOOM scalp whose level failed (M1 closed back inside) is never averaged.
   bool failedBrk = false;
   if(st.isScalp && st.entryTag == "BRK_BOOM" && gScalpBrkLevel > 0.0)
   {
      double cm1 = iClose(_Symbol, PERIOD_M1, 1);
      failedBrk = (gScalpBrkDir > 0) ? (cm1 < gScalpBrkLevel) : (cm1 > gScalpBrkLevel);
   }
   if(failedBrk && !HedgeOn())
   {
      st.statusText = "BRK FAILED: NO DCA";
      return;
   }

   // v18.32 widening grid: each new leg needs a bigger move (1.0, 1.3, 1.7, 2.2, 2.8 x step)
   int nLeg = MathMax(1, RecLegCount(st.magic)); // v18.46 fix: HP / add legs do not widen the grid
   stepDist *= 1.0 + STEP_GROW_LIN * (nLeg - 1) + STEP_GROW_QUAD * (nLeg - 1) * (nLeg - 2);

   int  wantDir = 0;
   bool isHedge = false;

   if(RecMode() == REC_DCA_ONLY)
   {
      int domDir = (b.buyLots >= b.sellLots) ? 1 : -1;
      if(domDir > 0 && ask <= b.lastOpenPrice - stepDist)      { wantDir = 1;  isHedge = false; }
      else if(domDir < 0 && bid >= b.lastOpenPrice + stepDist) { wantDir = -1; isHedge = false; }
   }
   else if(RecMode() == REC_HEDGE_ONLY)
   {
      if(b.buyLots >= b.sellLots && bid <= st.zoneLower)      { wantDir = -1; isHedge = true; }
      else if(b.sellLots > b.buyLots && ask >= st.zoneUpper)  { wantDir = 1;  isHedge = true; }
   }
   else // REC_HYBRID_DCA_HEDGE: 1st recovery = Smart DCA if trend still favors; else Zone Hedge
   {
      if(b.buyLots <= 0.0 || b.sellLots <= 0.0) // v18.45: one-sided basket (any leg count)
      {
         int domDir = (b.buyLots >= b.sellLots) ? 1 : -1;
         // v18.49 DCA TREND RULE: DCA goes on until the trend turned against the basket with
         // confirmation (H1 + H4 structure, an HP signal or confirmed news) -> hedge instead. Only a
         // confirmation back the basket's way turns DCA on again, never time.
         bool dcaOn = !DcaTrendHold(b, domDir);
         if(domDir > 0 && bid <= st.zoneLower)
         {
            if(dcaOn) { wantDir = 1;  isHedge = false; }
            else      { wantDir = -1; isHedge = true;  }
         }
         else if(domDir < 0 && ask >= st.zoneUpper)
         {
            if(dcaOn) { wantDir = -1; isHedge = false; }
            else      { wantDir = 1;  isHedge = true;  }
         }
      }
      else
      {
         if(b.buyLots >= b.sellLots && bid <= st.zoneLower)      { wantDir = -1; isHedge = true; }
         else if(b.sellLots > b.buyLots && ask >= st.zoneUpper)  { wantDir = 1;  isHedge = true; }
      }
   }

   if(wantDir == 0) return;
   // v18.43: basket against the D1/3D/W1 bias -> no DCA; hedge instead where hedging is possible
   if(!isHedge && InpBiasNoDcaAgainst && ActiveBias() != 0 && wantDir == -ActiveBias())
   {
      if(HedgeOn()) { wantDir = -wantDir; isHedge = true; }
      else { st.statusText = "DCA OFF: AGAINST HTF BIAS"; return; }
   }
   // v18.43 panel side switch: a basket on the switched-off side gets no DCA; hedge / lock instead
   if(!isHedge && gSideMode != 0 && wantDir == -gSideMode)
   {
      if(HedgeOn()) { wantDir = -wantDir; isHedge = true; }
      else { st.statusText = "DCA OFF: " + SideName(); return; }
   }
   // v18.49 DCA trend rule in every recovery mode: DCA against a confirmed turn -> hedge where possible
   if(!isHedge && DcaTrendHold(b, wantDir))
   {
      if(HedgeOn()) { wantDir = -wantDir; isHedge = true; }
      else { st.statusText = "DCA HOLD: TREND AGAINST"; return; }
   }
   if(!isHedge && TimeCurrent() < gPplDcaHold[st.isScalp ? 0 : 1]) { st.statusText = "DCA WAIT: AFTER PROFIT PAYS LOSER"; return; } // v18.43
   // v18.48 news window: the blanket DCA pause stays until a confirmed news direction is known, then
   // DCA the news way goes on (v18.49: DCA against news is handled by the DCA trend rule above)
   int nwDir = NewsLiveDir();
   if(!isHedge && gMxBlock && !(nwDir != 0 && wantDir == nwDir)) { st.statusText = "DCA PAUSED: NEWS"; return; } // v18.28: hedges/locks still allowed
   if(!isHedge && IsFridayGuardWindow()) { st.statusText = "DCA PAUSED: FRIDAY"; return; } // v18.30
   if(isHedge && !LockAllowed(st.magic) && RiskCapFull()) { st.statusText = "HEDGE OFF: TOTAL RISK"; return; } // v18.57: with a Fixed SL a hedge leg is new risk
   if(!isHedge && MaxDDStop()) { st.statusText = (AccDDStop() ? "DCA OFF: MAX DD" : "DCA OFF: TOTAL RISK"); return; } // v18.55
   if(!isHedge)
   {
      // v18.32: wait for exhaustion unless price is already 2 x step past the last leg
      double adverse = (wantDir > 0) ? (b.lastOpenPrice - ask) : (bid - b.lastOpenPrice);
      if(!IsDcaExhaustionConfirmed(wantDir) && adverse < stepDist * DCA_FORCE_STEP_MULT)
      {
         st.statusText = "DCA WAIT: EXHAUSTION";
         return;
      }
   }

   double nextLot = 0.0;
   double mStr = 0.0;
   string martiTag = ""; // v18.36: multiplier shown on the DCA status
   if(isHedge)
   {
      // v18.23 Upgrade 3A: Dynamic Zone Expansion in Choppy Markets
      double expMult = GetDynamicZoneExpansionMult();
      if(expMult > 1.01)
      {
         double extraDist = stepDist * (expMult - 1.0);
         if((wantDir > 0 && st.zoneUpper > 0.0 && ask < st.zoneUpper + extraDist) ||
            (wantDir < 0 && st.zoneLower > 0.0 && bid > st.zoneLower - extraDist))
         {
            st.statusText = "CHOP ZONE EXPAND (" + DoubleToString(expMult, 2) + "x)";
            return;
         }
      }

      // v18.23 Upgrade 3B: Anti-Whipsaw Structure Confirmation
      if(!IsHedgeStructureConfirmed(wantDir))
      {
         st.statusText = "WAIT HDG STRUCT " + (wantDir > 0 ? "BUY" : "SELL");
         return;
      }

      double oppNet = (wantDir > 0) ? MathMax(0.0, b.sellLots - b.buyLots) : MathMax(0.0, b.buyLots - b.sellLots);
      double baseL  = MathMax(b.lastLot, oppNet);

      // v18.23 Upgrade 2: Exact Math-Based Hedge Sizing
      if(InpUseMathHedgeSize)
         nextLot = CalcMathHedgeLot(b, wantDir, stepDist, oppNet, baseL);
      else
         nextLot = NormalizeLotTotal(baseL * InpHedgeMultiplier);

      // Zero-Deadlock 1:1 Guard
      double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      if(stepLot <= 0.0) stepLot = 0.01;
      double newNet = (wantDir > 0) ? (b.buyLots + nextLot - b.sellLots) : (b.sellLots + nextLot - b.buyLots);
      if(MathAbs(newNet) < stepLot * 0.5)
      {
         double bumped = NormalizeLotTotal(nextLot + stepLot);
         if(bumped <= 0.0) return;
         nextLot = bumped;
      }
      if(InpUseMathHedgeSize && nextLot > baseL * MathMax(1.0, InpMathMaxMultCap) + 1e-9)
      {
         st.statusText = "MATH HEDGE BLOCKED: MULTIPLIER CAP";
         return;
      }
   }
   else if(FstIs(st))
   {
      nextLot  = NormalizeLot(FstLot(), true); // v18.52: every FAST leg = the fixed FAST lot
      martiTag = " fixed";
   }
   else if(InpLotIncrement > 0.0)
   {
      // v18.49 Lot Increment input: fixed lots per DCA leg (1st DCA = base lot, then + increment each leg)
      double lpx  = 0.0;
      int    nDca = TagLegCount(st.magic, "_DCA_" + (wantDir > 0 ? "B" : "S"), lpx);
      double base = CalcBaseLot(st.isScalp);
      // v18.55: never above base lot x martingale limit (0.01 base + 0.1 increment gave 0.11, 0.21 ...)
      nextLot  = NormalizeLot(MathMin(base + nDca * InpLotIncrement, base * MathMax(1.0, InpMartiMaxMult)), false);
      martiTag = " +" + DoubleToString(InpLotIncrement, 2) + "L/leg";
   }
   else
   {
      double mult = InpDcaMultiplier;
      if(InpUseSmartMarti) mult = SmartMartiMult(st, b, wantDir, mStr); // v18.35
      martiTag = " x" + DoubleToString(mult, 2) + (InpUseSmartMarti ? " str " + DoubleToString(mStr, 2) : "");
      double refLot = b.lastLot;
      if((st.isScalp ? gScHp : gSwHp) && !(st.isScalp ? gScRcv : gSwRcv)) // v18.42, v18.46: HP legs -> first DCA from base lot
         refLot = MathMin(b.lastLot, CalcBaseLot(st.isScalp));
      nextLot = NormalizeLot(refLot * mult, false);
      if(InpUseSmartMarti && InpMartiMaxLegX > 0.0)
      {
         double legCap = NormalizeLot(CalcBaseLot(st.isScalp) * InpMartiMaxLegX, false);
         if(legCap > 0.0 && nextLot > legCap) nextLot = legCap;
      }
   }

   ENUM_ORDER_TYPE oType = (wantDir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(nextLot <= 0.0 || !HasEnoughMargin(oType, nextLot) || !CanAddExposure(st.magic, nextLot))
   {
      st.statusText = "RECOVERY BLOCKED: LOT/MARGIN CAP";
      return;
   }
   if(FstIs(st) && !FstLegRoom(nextLot)) // v18.52
   {
      st.statusText = "FAST " + IntegerToString(FS_MAX_TRADES) + " TRADES: NO DCA, LOCK NEXT";
      return;
   }

   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   string cmt = st.tag + (isHedge ? "_HDG_" : "_DCA_") + (wantDir > 0 ? "B" : "S");
   bool ok = false;
   if(isHedge)
   {
      // v18.43: a hedge bigger than one order's max lot goes out in several orders
      double filled = SendSplitMarket(wantDir, nextLot, cmt);
      ok = (filled > 0.0);
      if(ok && filled < nextLot - SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP) * 0.5) gLastOrderFailTime = TimeCurrent(); // rest next time
      if(ok) nextLot = filled;
   }
   else
      ok = ((wantDir > 0) ? trade.Buy(nextLot, _Symbol, 0.0, StSL(1), StTP(1), cmt)
                          : trade.Sell(nextLot, _Symbol, 0.0, StSL(-1), StTP(-1), cmt)) && TradeRetcodeSuccessful();
   if(ok)
   {
      gBasketCacheValid   = false;
      st.lastRecoveryTime = TimeCurrent();
      if(st.isScalp) gScRcv = true; else gSwRcv = true; // v18.46: HP record (needed recovery)
      ResetTrailPeaks(st);
      // Shift zone boundary after DCA so Hedge doesn't prematurely fire on top of DCA
      if(!isHedge)
      {
         if(wantDir > 0) st.zoneLower = MathMin(st.zoneLower, bid - stepDist);
         else            st.zoneUpper = MathMax(st.zoneUpper, ask + stepDist);
      }
      SaveCoreStateGV();
      DrawSignalArrow(isHedge ? "HDG" : "DCA", wantDir, (wantDir > 0) ? ask : bid);
      st.statusText = (isHedge ? "MATH HDG " : "SMART DCA ") + DoubleToString(nextLot, 2) + "L" + (isHedge ? "" : martiTag);
      gStatusText   = "[" + st.tag + "] " + st.statusText;
      EaNotify(st.tag + " RECOVERY " + st.statusText + " | basket $" + DoubleToString(b.netPL, 2)); // v18.43
   }
   else gLastOrderFailTime = TimeCurrent();
}

//+------------------------------------------------------------------+
//| v18.37 MISSED-MOVE DETECTOR (new M5 bar): report + arm catcher   |
//+------------------------------------------------------------------+
void DetectMissedTrend()
{
   double atr15 = GetAtrM15();
   if(atr15 <= 0.0 || iBars(_Symbol, PERIOD_M5) < MISS_BARS + 5) return;
   int hi = iHighest(_Symbol, PERIOD_M5, MODE_HIGH, MISS_BARS, 1);
   int lo = iLowest(_Symbol, PERIOD_M5, MODE_LOW, MISS_BARS, 1);
   if(hi < 0 || lo < 0) return;
   double hp = iHigh(_Symbol, PERIOD_M5, hi), lp = iLow(_Symbol, PERIOD_M5, lo);
   double c1 = iClose(_Symbol, PERIOD_M5, 1);
   int dir = 0;
   double mv = 0.0;
   if(lo > hi && c1 - lp >= MISS_MOVE_ATR * atr15)      { dir = 1;  mv = (c1 - lp) / atr15; } // low first, then up
   else if(hi > lo && hp - c1 >= MISS_MOVE_ATR * atr15) { dir = -1; mv = (hp - c1) / atr15; } // high first, then down
   if(dir == 0) return;

   BasketInfo sc, sw;
   GetBasketInfo(gScalp.magic, sc);
   GetBasketInfo(gSwing.magic, sw);
   bool inScalp = (sc.totalCount > 0 && ((dir > 0 && sc.buyLots > sc.sellLots) || (dir < 0 && sc.sellLots > sc.buyLots)));
   bool inSwing = (sw.totalCount > 0 && ((dir > 0 && sw.buyLots > sw.sellLots) || (dir < 0 && sw.sellLots > sw.buyLots)));
   if(inScalp || inSwing) return;
   datetime lastIn = gScalp.lastEntryTime;
   if(gSwing.lastEntryTime > lastIn) lastIn = gSwing.lastEntryTime;
   if(TimeCurrent() - lastIn < MISS_BARS * 300) return;     // a trade was taken during the move
   if(gMissDir == dir && TimeCurrent() < gMissExp) return;  // already reported

   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   int dk = dt.year * 1000 + dt.day_of_year;
   if(dk != gMissDayKey) { gMissDayKey = dk; gMissCount = 0; }
   gMissCount++;
   gMissDir = dir;
   gMissExp = TimeCurrent() + MISS_WINDOW_MIN * 60;
   string why = (gLastBlockWhy != "" && TimeCurrent() - gLastBlockTime <= MISS_BARS * 300) ? gLastBlockWhy : "no entry setup";
   gMissText = "MISSED " + (dir > 0 ? "UP " : "DOWN ") + DoubleToString(mv, 1) + "xATR @" +
               TimeToString(TimeCurrent(), TIME_MINUTES) + " | block: " + why + " | today " + IntegerToString(gMissCount);
   Print("[UQ] ", gMissText);
}

//+------------------------------------------------------------------+
//| ENTRY ENGINES: M1 FAST SCALP + SWING QUANT                       |
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| v18.33 BREAKOUT -> SUSTAIN -> BOOM CANDLE (scalp setup)          |
//|  Level : tight M5 range high/low, Asian H/L, prev-day H/L,       |
//|          M15 20-bar high/low                                     |
//|  Break : M1 close beyond level by 0.1 ATR(M5), body >= 60%,      |
//|          volume >= 1.3 x avg, previous bar closed inside         |
//|  Hold  : 1-3 M1 candles close beyond the level                   |
//|  Boom  : range >= 1.5 x avg, body >= 70%, close near extreme,    |
//|          volume >= 1.5 x avg                                     |
//|  Entry : 50% pullback into the boom candle within 5 M1 bars      |
//+------------------------------------------------------------------+
void BbClear()
{
   gBbDir = 0;
   gBbLevel = 0.0;
   gBbEntryPx = 0.0;
   gBbExpiry = 0;
   ObjectDelete(0, gPrefix + "BB_PEND");
}

void BbAddLevel(double &lv[], int &n, double p)
{
   if(p <= 0.0) return;
   ArrayResize(lv, n + 1);
   lv[n] = p;
   n++;
}

bool BbCheckSequence(int dir, double L, double atr5)
{
   double avgR = 0.0, avgV = 0.0;
   for(int i = 2; i <= 21; i++)
   {
      avgR += iHigh(_Symbol, PERIOD_M1, i) - iLow(_Symbol, PERIOD_M1, i);
      avgV += GetEffectiveBarVol(PERIOD_M1, i);
   }
   avgR /= 20.0;
   avgV /= 20.0;
   if(avgR <= 0.0 || avgV <= 0.0) return false;

   // Boom candle = last closed M1 bar
   double o1 = iOpen(_Symbol, PERIOD_M1, 1), c1 = iClose(_Symbol, PERIOD_M1, 1);
   double h1 = iHigh(_Symbol, PERIOD_M1, 1), l1 = iLow(_Symbol, PERIOD_M1, 1);
   double r1 = h1 - l1;
   if(r1 <= 0.0) return false;
   bool boom = (r1 >= avgR * BB_BOOM_RANGE_X) && (MathAbs(c1 - o1) >= r1 * BB_BOOM_BODY) &&
               (GetEffectiveBarVol(PERIOD_M1, 1) >= avgV * BB_BOOM_VOL_X) &&
               ((dir > 0) ? (c1 > o1 && c1 >= h1 - r1 * 0.20 && c1 > L)
                          : (c1 < o1 && c1 <= l1 + r1 * 0.20 && c1 < L));
   if(!boom) return false;

   // Breakout bar k (3..5) -> 1 to 3 hold bars (k-1 .. 2) -> boom bar 1
   for(int k = 3; k <= 5; k++)
   {
      double ok = iOpen(_Symbol, PERIOD_M1, k), ck = iClose(_Symbol, PERIOD_M1, k);
      double rk = iHigh(_Symbol, PERIOD_M1, k) - iLow(_Symbol, PERIOD_M1, k);
      double cPrev = iClose(_Symbol, PERIOD_M1, k + 1);
      bool brk = (dir > 0) ? (ck > L + atr5 * BB_BREAK_ATR && cPrev <= L && ck > ok)
                           : (ck < L - atr5 * BB_BREAK_ATR && cPrev >= L && ck < ok);
      if(!brk) continue;
      if(rk <= 0.0 || MathAbs(ck - ok) < rk * BB_BREAK_BODY) continue;
      if(GetEffectiveBarVol(PERIOD_M1, k) < avgV * BB_BREAK_RVOL) continue;
      bool hold = true;
      for(int j = k - 1; j >= 2; j--)
      {
         double cj = iClose(_Symbol, PERIOD_M1, j);
         if((dir > 0 && cj <= L) || (dir < 0 && cj >= L)) { hold = false; break; }
      }
      if(hold) return true;
   }
   return false;
}

// Runs once per new M1 bar.
void DetectBreakoutBoom()
{
   if(!ScalpOn() || iBars(_Symbol, PERIOD_M1) < 40 || iBars(_Symbol, PERIOD_M5) < 30) return;

   // Pending setup: drop it when it expires or price closes back inside the level.
   if(gBbDir != 0)
   {
      double cl = iClose(_Symbol, PERIOD_M1, 1);
      bool backInside = (gBbDir > 0) ? (cl < gBbLevel) : (cl > gBbLevel);
      if(TimeCurrent() > gBbExpiry || backInside) BbClear();
      else return;
   }

   double atr15 = GetAtrM15();
   double atr5  = CalcFastAtr(PERIOD_M5, 14);
   if(atr15 <= 0.0 || atr5 <= 0.0) return;

   double up[], dn[];
   int nu = 0, nd = 0;
   int hiI = iHighest(_Symbol, PERIOD_M5, MODE_HIGH, BB_RANGE_BARS, 2);
   int loI = iLowest(_Symbol, PERIOD_M5, MODE_LOW, BB_RANGE_BARS, 2);
   if(hiI >= 0 && loI >= 0)
   {
      double rh = iHigh(_Symbol, PERIOD_M5, hiI), rl = iLow(_Symbol, PERIOD_M5, loI);
      if(rh - rl <= atr15 * BB_RANGE_MAX_ATR) { BbAddLevel(up, nu, rh); BbAddLevel(dn, nd, rl); }
   }
   if(gCurrentSession != "ASIAN") { BbAddLevel(up, nu, gAsianHigh); BbAddLevel(dn, nd, gAsianLow); }
   BbAddLevel(up, nu, gPrevDayHigh);
   BbAddLevel(dn, nd, gPrevDayLow);
   int h15 = iHighest(_Symbol, PERIOD_M15, MODE_HIGH, 20, 2);
   int l15 = iLowest(_Symbol, PERIOD_M15, MODE_LOW, 20, 2);
   if(h15 >= 0) BbAddLevel(up, nu, iHigh(_Symbol, PERIOD_M15, h15));
   if(l15 >= 0) BbAddLevel(dn, nd, iLow(_Symbol, PERIOD_M15, l15));

   // Order flow must lean the same way (when flow data exists).
   bool realFresh = (gOfRealTime > 0 && TimeCurrent() - gOfRealTime < 30);
   bool flowKnown = realFresh || gOfLastMsc > 0;
   double buyPct = realFresh ? gOfRealBuyPct : gOfBuyPct2m;

   double c1 = iClose(_Symbol, PERIOD_M1, 1);
   int bestDir = 0;
   double bestL = 0.0, bestDist = 1e18;
   if(gMtfBullCount >= 6 && (!flowKnown || buyPct >= 52.0))
      for(int i = 0; i < nu; i++)
         if(BbCheckSequence(1, up[i], atr5) && MathAbs(c1 - up[i]) < bestDist)
         { bestDir = 1; bestL = up[i]; bestDist = MathAbs(c1 - up[i]); }
   if(gMtfBearCount >= 6 && (!flowKnown || buyPct <= 48.0))
      for(int i = 0; i < nd; i++)
         if(BbCheckSequence(-1, dn[i], atr5) && MathAbs(c1 - dn[i]) < bestDist)
         { bestDir = -1; bestL = dn[i]; bestDist = MathAbs(c1 - dn[i]); }
   if(bestDir == 0) return;

   double h1 = iHigh(_Symbol, PERIOD_M1, 1), l1 = iLow(_Symbol, PERIOD_M1, 1);
   double entry = (bestDir > 0) ? (h1 - (h1 - l1) * BB_PULLBACK) : (l1 + (h1 - l1) * BB_PULLBACK);
   if(bestDir > 0) entry = MathMax(entry, bestL);
   else            entry = MathMin(entry, bestL);

   gBbDir     = bestDir;
   gBbLevel   = bestL;
   gBbEntryPx = NormalizeDouble(entry, _Digits);
   gBbExpiry  = iTime(_Symbol, PERIOD_M1, 0) + BB_EXPIRY_BARS * 60;

   string nm = gPrefix + "BB_PEND";
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_HLINE, 0, 0, gBbEntryPx);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, gBbEntryPx);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, (bestDir > 0) ? clrLime : clrTomato);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_DASHDOT);
   ObjectSetString(0, nm, OBJPROP_TOOLTIP, "BRK_BOOM pullback entry");
   gScalp.statusText = "BRK_BOOM WAIT " + (bestDir > 0 ? "BUY @" : "SELL @") + DoubleToString(gBbEntryPx, _Digits);
}

//+------------------------------------------------------------------+
//| v18.42 SMC SETUP PACK (closed bars only, no SL / no TP)          |
//|  SWP_POI  H1+M15 structure aligned, M15 OB+FVG tapped, M5 CISD   |
//|  SES_SWP  killzone sweep of Asian (London) / London (NY) range   |
//|  SLV_BLT  PDH/PDL sweep -> M1 CISD -> M1 FVG tap                 |
//|  NY_ORB / LDN_ORB  first M15 candle range, M5 displacement       |
//|           breakout, retest + rejection                           |
//|  OTE_FIB  0.618-0.786 retrace of the last M15 leg + confirmation |
//|  EQL_EQH  equal lows/highs swept into an FVG (turtle soup)       |
//|  H1C3     H1 candle 2 sweeps candle 1 and closes inside, M5 CISD |
//|  IFVG_M1  M15 OB+FVG tapped, opposite M1 FVG inverted            |
//|  NEWS_CONT high-impact news spike, first M1 pullback after it    |
//| Reversal score X/4: V-recovery 80%, CISD, double sweep, volume   |
//+------------------------------------------------------------------+
long SmcOffset() { return SrvGmtOffsetSec(); }

bool SmcIsSwing(ENUM_TIMEFRAMES tf, int i, int n, bool high)
{
   if(i - n < 1) return false;
   double v = high ? iHigh(_Symbol, tf, i) : iLow(_Symbol, tf, i);
   if(v <= 0.0) return false;
   for(int k = 1; k <= n; k++)
   {
      double a = high ? iHigh(_Symbol, tf, i - k) : iLow(_Symbol, tf, i - k);
      double b = high ? iHigh(_Symbol, tf, i + k) : iLow(_Symbol, tf, i + k);
      if(a <= 0.0 || b <= 0.0) return false;
      if(high  && (a >= v || b > v)) return false;
      if(!high && (a <= v || b < v)) return false;
   }
   return true;
}

// Latest confirmed swing points, newest first.
int SmcSwings(ENUM_TIMEFRAMES tf, int look, bool high, double &px[], int &ix[], int maxN)
{
   ArrayResize(px, maxN);
   ArrayResize(ix, maxN);
   int n = MathMax(1, InpSmcFractal), c = 0;
   if(iBars(_Symbol, tf) < look + n + 3) return 0;
   for(int i = n + 1; i <= look && c < maxN; i++)
      if(SmcIsSwing(tf, i, n, high))
      {
         px[c] = high ? iHigh(_Symbol, tf, i) : iLow(_Symbol, tf, i);
         ix[c] = i;
         c++;
      }
   return c;
}

// Market structure: body close beyond the last swing = BOS, else HH/HL or LH/LL.
int SmcStructDir(ENUM_TIMEFRAMES tf)
{
   double hp[], lp[];
   int hi[], li[];
   int nh = SmcSwings(tf, 80, true, hp, hi, 2);
   int nl = SmcSwings(tf, 80, false, lp, li, 2);
   if(nh < 2 || nl < 2) return 0;
   double c1 = iClose(_Symbol, tf, 1);
   if(c1 > hp[0]) return 1;
   if(c1 < lp[0]) return -1;
   if(hp[0] > hp[1] && lp[0] > lp[1]) return 1;
   if(hp[0] < hp[1] && lp[0] < lp[1]) return -1;
   return 0;
}

// Newest 3-candle FVG in direction d that no close has run through.
bool SmcFindFvg(ENUM_TIMEFRAMES tf, int d, int look, double &top, double &bot, int &idx, bool obEdge = false)
{
   top = 0.0; bot = 0.0; idx = -1;
   double minGap = CalcFastAtr(tf, 14) * InpSmcFvgMinAtr;
   if(iBars(_Symbol, tf) < look + 5) return false;
   for(int i = 1; i <= look; i++)
   {
      double t, b;
      if(d > 0) { b = iHigh(_Symbol, tf, i + 2); t = iLow(_Symbol, tf, i); }
      else      { b = iHigh(_Symbol, tf, i);     t = iLow(_Symbol, tf, i + 2); }
      if(b <= 0.0 || t - b <= minGap) continue;
      // v18.42: with obEdge the zone dies only when a close goes beyond the order block candle
      double lowEdge  = (obEdge && d > 0) ? MathMin(b, iLow(_Symbol, tf, i + 2))  : b;
      double highEdge = (obEdge && d < 0) ? MathMax(t, iHigh(_Symbol, tf, i + 2)) : t;
      bool dead = false;
      for(int j = 1; j < i; j++)
      {
         double cj = iClose(_Symbol, tf, j);
         if((d > 0 && cj < lowEdge) || (d < 0 && cj > highEdge)) { dead = true; break; }
      }
      if(dead) continue;
      top = t; bot = b; idx = i;
      return true;
   }
   return false;
}

// POI = FVG + the candle before the displacement (any colour, wick included).
bool SmcPoi(ENUM_TIMEFRAMES tf, int d, double &pTop, double &pBot, int &age)
{
   double ft, fb;
   int i;
   pTop = 0.0; pBot = 0.0; age = 0;
   if(!SmcFindFvg(tf, d, InpSmcPoiBars, ft, fb, i, true)) return false;
   if(d > 0) { pTop = ft; pBot = MathMin(fb, iLow(_Symbol, tf, i + 2)); }
   else      { pTop = MathMax(ft, iHigh(_Symbol, tf, i + 2)); pBot = fb; }
   for(int j = 1; j < i; j++)
   {
      double cj = iClose(_Symbol, tf, j);
      if((d > 0 && cj < pBot) || (d < 0 && cj > pTop)) return false;  // closed through the distal edge
   }
   age = i;
   return (pTop > pBot);
}

bool SmcTappedAny(ENUM_TIMEFRAMES tf, int d, double pTop, double pBot, int bars)
{
   for(int k = 1; k <= bars; k++)
   {
      double l = iLow(_Symbol, tf, k), h = iHigh(_Symbol, tf, k), c = iClose(_Symbol, tf, k);
      if(d > 0 && l <= pTop && c >= pBot) return true;
      if(d < 0 && h >= pBot && c <= pTop) return true;
   }
   return false;
}

bool SmcPdOk(ENUM_TIMEFRAMES tf, int d, double px)
{
   if(!InpSmcUsePD) return true;
   int hI = iHighest(_Symbol, tf, MODE_HIGH, 60, 1), lI = iLowest(_Symbol, tf, MODE_LOW, 60, 1);
   if(hI < 0 || lI < 0) return true;
   double eq = (iHigh(_Symbol, tf, hI) + iLow(_Symbol, tf, lI)) / 2.0;
   return (d > 0) ? (px < eq) : (px > eq);
}

bool SmcOppCandle(ENUM_TIMEFRAMES tf, int i, int d)
{
   double c = iClose(_Symbol, tf, i), o = iOpen(_Symbol, tf, i);
   return (d > 0) ? (c < o) : (c > o);
}

// CISD: bar 1 closes beyond the open of the FIRST candle of the opposite delivery run.
bool SmcCisd(ENUM_TIMEFRAMES tf, int d)
{
   double c1 = iClose(_Symbol, tf, 1), o1 = iOpen(_Symbol, tf, 1);
   if((d > 0 && c1 <= o1) || (d < 0 && c1 >= o1)) return false;
   int j = 2;
   while(j <= 4 && !SmcOppCandle(tf, j, d)) j++;
   if(j > 4) return false;
   int k = j;
   while(k < 15 && SmcOppCandle(tf, k + 1, d)) k++;
   double ref = iOpen(_Symbol, tf, k);
   return (d > 0) ? (c1 > ref) : (c1 < ref);
}

// Wick sweep (take the level, close back) or one close beyond then close back.
bool SmcSweptAt(ENUM_TIMEFRAMES tf, int i, int d, double lvl)
{
   if(lvl <= 0.0) return false;
   double l = iLow(_Symbol, tf, i), h = iHigh(_Symbol, tf, i);
   double c = iClose(_Symbol, tf, i), cp = iClose(_Symbol, tf, i + 1);
   if(d > 0) return ((l < lvl && c > lvl) || (cp < lvl && c > lvl));
   return ((h > lvl && c < lvl) || (cp > lvl && c < lvl));
}

// 4-layer reversal score for direction d on tf.
int SmcRevScore(ENUM_TIMEFRAMES tf, int d)
{
   int look = 12, sc = 0;
   if(iBars(_Symbol, tf) < 40) return 0;
   int e = (d > 0) ? iLowest(_Symbol, tf, MODE_LOW, look, 1) : iHighest(_Symbol, tf, MODE_HIGH, look, 1);
   if(e < 1) return 0;
   double ext = (d > 0) ? iLow(_Symbol, tf, e) : iHigh(_Symbol, tf, e);
   int o = (d > 0) ? iHighest(_Symbol, tf, MODE_HIGH, 8, e) : iLowest(_Symbol, tf, MODE_LOW, 8, e);
   double org = (o >= 0) ? ((d > 0) ? iHigh(_Symbol, tf, o) : iLow(_Symbol, tf, o)) : 0.0;
   double c1 = iClose(_Symbol, tf, 1);
   if(org > 0.0 && MathAbs(org - ext) > 0.0 && (c1 - ext) * (double)d / MathAbs(org - ext) >= 0.80) sc++;  // 1 V-recovery
   if(SmcCisd(tf, d)) sc++;                                                                             // 2 CISD
   int sw = 0;                                                                                         // 3 double sweep
   for(int k = 1; k <= look; k++)
   {
      int r = (d > 0) ? iLowest(_Symbol, tf, MODE_LOW, 10, k + 1) : iHighest(_Symbol, tf, MODE_HIGH, 10, k + 1);
      if(r < 0) continue;
      double lv = (d > 0) ? iLow(_Symbol, tf, r) : iHigh(_Symbol, tf, r);
      double xk = (d > 0) ? iLow(_Symbol, tf, k) : iHigh(_Symbol, tf, k);
      double ck = iClose(_Symbol, tf, k);
      if((d > 0 && xk < lv && ck > lv) || (d < 0 && xk > lv && ck < lv)) sw++;
   }
   if(sw >= 2) sc++;
   double av = 0.0;                                                                                    // 4 volume spike
   for(int k = 2; k <= 21; k++) av += (double)iVolume(_Symbol, tf, k);
   av /= 20.0;
   if(av > 0.0 && ((double)iVolume(_Symbol, tf, e) >= 1.5 * av || (double)iVolume(_Symbol, tf, 1) >= 1.5 * av)) sc++;
   return sc;
}

bool SmcRangeHL(datetime fromSrv, datetime toSrv, double &hi, double &lo)
{
   hi = 0.0; lo = 0.0;
   for(int i = 1; i < 300; i++)
   {
      datetime t = iTime(_Symbol, PERIOD_M15, i);
      if(t == 0 || t < fromSrv) break;
      if(t >= toSrv) continue;
      double h = iHigh(_Symbol, PERIOD_M15, i), l = iLow(_Symbol, PERIOD_M15, i);
      if(hi == 0.0 || h > hi) hi = h;
      if(lo == 0.0 || l < lo) lo = l;
   }
   return (lo > 0.0 && hi > lo);
}

bool IsSmcTag(string tag)
{
   return (tag == "SWP_POI" || tag == "SES_SWP" || tag == "SLV_BLT" || tag == "NY_ORB" || tag == "LDN_ORB" ||
           tag == "OTE_FIB" || tag == "EQL_EQH" || tag == "H1C3" || tag == "IFVG_M1" || tag == "NEWS_CONT");
}

void SmcVote(bool swingClass, int d, string t)
{
   if(d == 0) return;
   string why = "";
   if(!InpNoEntryBlocks && LrnBlocked(t, why, d)) return; // v18.42: silent (EngVote reports blocks at entry time), v18.44
   if(swingClass)
   {
      if(d > 0) { gSmcSwB++; if(gSmcSwTagB == "") gSmcSwTagB = t; }
      else      { gSmcSwS++; if(gSmcSwTagS == "") gSmcSwTagS = t; }
   }
   else
   {
      if(d > 0) { gSmcScB++; if(gSmcScTagB == "") gSmcScTagB = t; }
      else      { gSmcScS++; if(gSmcScTagS == "") gSmcScTagS = t; }
   }
   if(d > 0) gSmcListB += (gSmcListB == "" ? "" : ",") + t;
   else      gSmcListS += (gSmcListS == "" ? "" : ",") + t;
}

void SmcDrawLevel(string nm, double px, color clr, string tip)
{
   if(px <= 0.0) return;
   string n = gPrefix + nm;
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_HLINE, 0, 0, px);
   ObjectSetDouble(0, n, OBJPROP_PRICE, px);
   ObjectSetInteger(0, n, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, n, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetString(0, n, OBJPROP_TOOLTIP, tip);
}

// Opening range: first M15 candle after the open, M5 displacement breakout, then retest + rejection.
void SmcOrbStep(SmcOrb &o, datetime openUtc, long off, string tag)
{
   datetime nowUtc = TimeCurrent() - (datetime)off;
   int day = (int)(openUtc / 86400);
   if(o.day != day)
   {
      o.day = day; o.hi = 0.0; o.lo = 0.0; o.brk = 0; o.brkTime = 0; o.used = false;
      o.openSrv = openUtc + (datetime)off;
   }
   if(o.used || nowUtc < openUtc + 900 || nowUtc > openUtc + InpOrbWindowMin * 60) return;
   if(o.hi <= 0.0)
   {
      int sh = iBarShift(_Symbol, PERIOD_M15, o.openSrv, true);
      if(sh < 1) { o.used = true; return; }
      o.hi = iHigh(_Symbol, PERIOD_M15, sh);
      o.lo = iLow(_Symbol, PERIOD_M15, sh);
      SmcDrawLevel(tag + "_H", o.hi, clrDodgerBlue, tag + " high");
      SmcDrawLevel(tag + "_L", o.lo, clrDodgerBlue, tag + " low");
   }
   double atr5 = CalcFastAtr(PERIOD_M5, 14);
   if(atr5 <= 0.0) return;
   datetime t1 = iTime(_Symbol, PERIOD_M5, 1);
   if(t1 < o.openSrv + 900) return;
   double o1 = iOpen(_Symbol, PERIOD_M5, 1), c1 = iClose(_Symbol, PERIOD_M5, 1);
   double h1 = iHigh(_Symbol, PERIOD_M5, 1), l1 = iLow(_Symbol, PERIOD_M5, 1);
   if(o.brk == 0)
   {
      if(c1 > o.hi && c1 - o1 >= InpOrbBodyAtr * atr5)      { o.brk = 1;  o.brkTime = t1; }
      else if(c1 < o.lo && o1 - c1 >= InpOrbBodyAtr * atr5) { o.brk = -1; o.brkTime = t1; }
      return;
   }
   if(t1 <= o.brkTime) return;
   if(o.brk > 0)
   {
      if(c1 < o.lo) { o.used = true; return; }                       // breakout failed
      if(l1 <= o.hi + 0.15 * atr5 && c1 > o.hi && c1 > o1) SmcVote(false, 1, tag);
   }
   else
   {
      if(c1 > o.hi) { o.used = true; return; }
      if(h1 >= o.lo - 0.15 * atr5 && c1 < o.lo && c1 < o1) SmcVote(false, -1, tag);
   }
}

void SmcScanAll()
{
   gSmcScB = 0; gSmcScS = 0; gSmcSwB = 0; gSmcSwS = 0;
   gSmcScTagB = ""; gSmcScTagS = ""; gSmcSwTagB = ""; gSmcSwTagS = "";
   gSmcListB = ""; gSmcListS = "";
   if(!InpUseSmcPack) return;
   if(iBars(_Symbol, PERIOD_H1) < 120 || iBars(_Symbol, PERIOD_M15) < 150 ||
      iBars(_Symbol, PERIOD_M5) < 150 || iBars(_Symbol, PERIOD_M1) < 100) return;

   gSmcH1Dir  = SmcStructDir(PERIOD_H1);
   gSmcM15Dir = SmcStructDir(PERIOD_M15);
   gSmcScoreB = SmcRevScore(PERIOD_M5, 1);
   gSmcScoreS = SmcRevScore(PERIOD_M5, -1);

   long     off     = SmcOffset();
   datetime nowUtc  = TimeCurrent() - (datetime)off;
   datetime day0    = (datetime)(((long)nowUtc / 86400) * 86400);
   datetime ldnOpen = day0 + (SmcUkDst(nowUtc) ? 7 : 8) * 3600;
   datetime nyOpen  = day0 + (SmcUsDst(nowUtc) ? 13 : 14) * 3600 + 1800;   // 9:30 New York
   bool inLdnKz = (nowUtc >= ldnOpen && nowUtc < ldnOpen + InpKillzoneMin * 60);
   bool inNyKz  = (nowUtc >= nyOpen - 3600 && nowUtc < nyOpen - 3600 + InpKillzoneMin * 60);
   bool inLdnNy = (nowUtc >= ldnOpen && nowUtc < nyOpen + 4 * 3600);
   double c5    = iClose(_Symbol, PERIOD_M5, 1);
   double atr15 = GetAtrM15();

   // 1) SWP_POI (swing class)
   if(InpSmcSwpPoi)
      for(int d = 1; d >= -1; d -= 2)
      {
         if(InpSmcNeedHtfAlign && (gSmcH1Dir != d || gSmcM15Dir != d)) continue;
         double pt, pb;
         int age;
         if(!SmcPoi(PERIOD_M15, d, pt, pb, age) || age > InpSmcObMaxAge) continue;
         if(!SmcTappedAny(PERIOD_M5, d, pt, pb, 3) || !SmcPdOk(PERIOD_M15, d, c5)) continue;
         int sc = (d > 0) ? gSmcScoreB : gSmcScoreS;
         if(SmcCisd(PERIOD_M5, d) && sc >= InpSmcMinScore) SmcVote(true, d, "SWP_POI");
      }

   // 2) SES_SWP: London killzone sweeps the Asian range, NY killzone sweeps the London range
   if(gArmSes.dir != 0 && TimeCurrent() > gArmSes.exp) gArmSes.dir = 0;
   if(InpSmcSesSweep)
   {
      double rh = 0.0, rl = 0.0;
      if(inLdnKz) { rh = gAsianHigh; rl = gAsianLow; }
      else if(inNyKz) SmcRangeHL(ldnOpen + (datetime)off, nyOpen - 3600 + (datetime)off, rh, rl);
      if(rh > rl && rl > 0.0)
      {
         datetime sb = iTime(_Symbol, PERIOD_M5, 1);
         if(sb != gArmSes.bar)   // v18.42: a sweep candle arms only once (no second trade from the same sweep)
         {
            if(SmcSweptAt(PERIOD_M5, 1, -1, rh))     { gArmSes.dir = -1; gArmSes.lvl = rh; gArmSes.exp = TimeCurrent() + 45 * 60; gArmSes.bar = sb; }
            else if(SmcSweptAt(PERIOD_M5, 1, 1, rl)) { gArmSes.dir = 1;  gArmSes.lvl = rl; gArmSes.exp = TimeCurrent() + 45 * 60; gArmSes.bar = sb; }
         }
      }
      if(gArmSes.dir != 0)
      {
         int ad = gArmSes.dir;
         int sc = (ad > 0) ? gSmcScoreB : gSmcScoreS;
         if(SmcCisd(PERIOD_M5, ad) && sc >= InpSmcMinScore && (!InpSmcSesNeedH1 || gSmcH1Dir == ad))
            SmcVote(false, ad, "SES_SWP");
      }
   }

   // 3) SLV_BLT: PDH/PDL sweep in London/NY -> M1 CISD -> pullback into the M1 FVG
   if(gArmSb.dir != 0 && TimeCurrent() > gArmSb.exp) gArmSb.dir = 0;
   if(InpSmcSilverBullet && gPrevDayHigh > gPrevDayLow && gPrevDayLow > 0.0)
   {
      datetime sbb = iTime(_Symbol, PERIOD_M5, 1);
      if(inLdnNy && sbb != gArmSb.bar)   // v18.42: a sweep candle arms only once
      {
         if(gArmSb.dir != -1 && SmcSweptAt(PERIOD_M5, 1, -1, gPrevDayHigh))     { gArmSb.dir = -1; gArmSb.stage = 0; gArmSb.lvl = gPrevDayHigh; gArmSb.exp = TimeCurrent() + 60 * 60; gArmSb.bar = sbb; }
         else if(gArmSb.dir != 1 && SmcSweptAt(PERIOD_M5, 1, 1, gPrevDayLow))  { gArmSb.dir = 1;  gArmSb.stage = 0; gArmSb.lvl = gPrevDayLow;  gArmSb.exp = TimeCurrent() + 60 * 60; gArmSb.bar = sbb; }
      }
      if(gArmSb.dir != 0)
      {
         int bd = gArmSb.dir;
         if(gArmSb.stage == 0 && SmcCisd(PERIOD_M1, bd)) gArmSb.stage = 1;
         else if(gArmSb.stage == 1)
         {
            double ft, fb;
            int fi;
            double o1 = iOpen(_Symbol, PERIOD_M1, 1), c1 = iClose(_Symbol, PERIOD_M1, 1);
            if(SmcFindFvg(PERIOD_M1, bd, 12, ft, fb, fi) && fi >= 2 && SmcTappedAny(PERIOD_M1, bd, ft, fb, 1) &&
               ((bd > 0 && c1 > o1) || (bd < 0 && c1 < o1)))
               SmcVote(false, bd, "SLV_BLT");
         }
      }
   }

   // 4) Opening range breakouts
   if(InpSmcNyOrb)  SmcOrbStep(gOrbNy,  nyOpen,  off, "NY_ORB");
   if(InpSmcLdnOrb) SmcOrbStep(gOrbLdn, ldnOpen, off, "LDN_ORB");

   // 5) OTE_FIB (swing class): 0.618-0.786 of the last M15 impulse leg
   if(InpSmcOte && atr15 > 0.0)
   {
      double hp[], lp[];
      int hi[], li[];
      int nh = SmcSwings(PERIOD_M15, 80, true, hp, hi, 1);
      int nl = SmcSwings(PERIOD_M15, 80, false, lp, li, 1);
      if(nh > 0 && nl > 0)
      {
         double leg = hp[0] - lp[0];
         int od = (li[0] > hi[0]) ? 1 : -1;          // low older than high = up leg
         if(leg >= InpOteMinLegAtr * atr15 && gSmcH1Dir != -od)
         {
            double zTop = (od > 0) ? hp[0] - 0.618 * leg : lp[0] + 0.786 * leg;
            double zBot = (od > 0) ? hp[0] - 0.786 * leg : lp[0] + 0.618 * leg;
            double o1 = iOpen(_Symbol, PERIOD_M5, 1), c1 = iClose(_Symbol, PERIOD_M5, 1);
            double h1 = iHigh(_Symbol, PERIOD_M5, 1), l1 = iLow(_Symbol, PERIOD_M5, 1);
            double o2 = iOpen(_Symbol, PERIOD_M5, 2), c2 = iClose(_Symbol, PERIOD_M5, 2);
            double body = MathAbs(c1 - o1);
            bool inZone = (od > 0) ? (l1 <= zTop && c1 >= zBot) : (h1 >= zBot && c1 <= zTop);
            bool engulf = (od > 0) ? (c1 > o1 && c2 < o2 && c1 >= o2 && o1 <= c2) : (c1 < o1 && c2 > o2 && c1 <= o2 && o1 >= c2);
            bool rej    = (od > 0) ? (c1 > o1 && MathMin(o1, c1) - l1 >= 2.0 * body) : (c1 < o1 && h1 - MathMax(o1, c1) >= 2.0 * body);
            bool lost   = (od > 0) ? (l1 < lp[0]) : (h1 > hp[0]);
            if(inZone && !lost && (engulf || rej)) SmcVote(true, od, "OTE_FIB");
         }
      }
   }

   // 6) EQL_EQH: equal lows (highs) swept into an FVG right below (above), with the H1 trend
   if(InpSmcEqTrap && atr15 > 0.0)
   {
      double hp[], lp[];
      int hi[], li[];
      int nh = SmcSwings(PERIOD_M15, 60, true, hp, hi, 6);
      int nl = SmcSwings(PERIOD_M15, 60, false, lp, li, 6);
      for(int d = 1; d >= -1; d -= 2)
      {
         if(gSmcH1Dir != d) continue;
         double lvl = 0.0;
         int cnt = (d > 0) ? nl : nh;
         for(int a = 0; a < cnt && lvl <= 0.0; a++)
            for(int b = a + 1; b < cnt; b++)
            {
               double pa = (d > 0) ? lp[a] : hp[a], pb = (d > 0) ? lp[b] : hp[b];
               if(MathAbs(pa - pb) <= InpEqTolAtr * atr15) { lvl = (d > 0) ? MathMin(pa, pb) : MathMax(pa, pb); break; }
            }
         if(lvl <= 0.0 || !SmcSweptAt(PERIOD_M5, 1, d, lvl)) continue;
         double ft, fb;
         int fi;
         if(!SmcFindFvg(PERIOD_M5, d, 30, ft, fb, fi)) continue;
         bool nearLvl = (d > 0) ? (ft <= lvl + 0.2 * atr15 && ft >= lvl - atr15) : (fb >= lvl - 0.2 * atr15 && fb <= lvl + atr15);
         bool tap     = (d > 0) ? (iLow(_Symbol, PERIOD_M5, 1) <= ft) : (iHigh(_Symbol, PERIOD_M5, 1) >= fb);
         if(nearLvl && tap) SmcVote(false, d, "EQL_EQH");
      }
   }

   // 7) H1C3 (swing class): H1 candle 2 sweeps candle 1 and closes inside, M5 CISD in candle 3
   if(InpSmcH1Crt)
   {
      double hA = iHigh(_Symbol, PERIOD_H1, 2), lA = iLow(_Symbol, PERIOD_H1, 2);
      double hB = iHigh(_Symbol, PERIOD_H1, 1), lB = iLow(_Symbol, PERIOD_H1, 1);
      double oB = iOpen(_Symbol, PERIOD_H1, 1), cB = iClose(_Symbol, PERIOD_H1, 1);
      bool inside = (oB <= hA && oB >= lA && cB <= hA && cB >= lA);
      int cd = 0;
      if(inside && lB < lA && hB <= hA) cd = 1;
      else if(inside && hB > hA && lB >= lA) cd = -1;
      if(cd != 0 && iTime(_Symbol, PERIOD_M5, 1) >= iTime(_Symbol, PERIOD_H1, 0) && gSmcH1Dir != -cd && SmcCisd(PERIOD_M5, cd))
         SmcVote(true, cd, "H1C3");
   }

   // 8) IFVG_M1: M15 OB+FVG tapped, then an opposite M1 FVG is closed through (inversion)
   if(InpSmcIfvg)
      for(int d = 1; d >= -1; d -= 2)
      {
         if(gSmcM15Dir != d) continue;
         double pt, pb;
         int age;
         if(!SmcPoi(PERIOD_M15, d, pt, pb, age) || age > InpSmcObMaxAge) continue;
         if(!SmcTappedAny(PERIOD_M1, d, pt, pb, 15)) continue;
         double c1 = iClose(_Symbol, PERIOD_M1, 1), c2 = iClose(_Symbol, PERIOD_M1, 2);
         for(int i = 2; i <= 20; i++)
         {
            if(d > 0)
            {
               double gTop = iLow(_Symbol, PERIOD_M1, i + 2), gBot = iHigh(_Symbol, PERIOD_M1, i);   // bearish FVG
               if(gTop > gBot && c1 > gTop && c2 <= gTop) { SmcVote(false, d, "IFVG_M1"); break; }
            }
            else
            {
               double gTop = iLow(_Symbol, PERIOD_M1, i), gBot = iHigh(_Symbol, PERIOD_M1, i + 2);   // bullish FVG
               if(gTop > gBot && c1 < gBot && c2 >= gBot) { SmcVote(false, d, "IFVG_M1"); break; }
            }
         }
      }

   // 9) NEWS_CONT: after the blackout, first M1 pullback in the direction of the news spike
   if(InpSmcNewsCont && gMxLastHiT > 0 && gNewsUsedT != gMxLastHiT && atr15 > 0.0)
   {
      datetime nt = gMxLastHiT, now = TimeCurrent();
      if(now >= nt + MX_NEWS_AFTER_MIN * 60 && now <= nt + InpNewsContWinMin * 60)
      {
         int s0 = iBarShift(_Symbol, PERIOD_M5, nt, false);
         if(s0 >= 3)
         {
            double mv = iClose(_Symbol, PERIOD_M5, s0 - 2) - iOpen(_Symbol, PERIOD_M5, s0);
            int nd = (mv >= InpNewsSpikeAtr * atr15) ? 1 : ((mv <= -InpNewsSpikeAtr * atr15) ? -1 : 0);
            if(nd != 0 && TrendPullbackOk(PERIOD_M1, nd)) SmcVote(false, nd, "NEWS_CONT");
         }
      }
   }
}

// After an SMC entry: consume the one-shot setups.
void SmcOnEntry(string tag)
{
   if(tag == "SES_SWP")   gArmSes.dir = 0;
   if(tag == "SLV_BLT")   gArmSb.dir = 0;
   if(tag == "NY_ORB")    gOrbNy.used = true;
   if(tag == "LDN_ORB")   gOrbLdn.used = true;
   if(tag == "NEWS_CONT") gNewsUsedT = gMxLastHiT;
}

// Vote helper for the entry engines.
void EngVote(int d, string t, int &vB, int &vS, string &tB, string &tS)
{
   if(d == 0 || t == "") return;
   string why = "";
   if(!InpNoEntryBlocks && LrnBlocked(t, why, d)) { NoteBlock(why); return; } // v18.44: learning keeps the lot factor
   if(d > 0) { vB++; if(tB == "") tB = t; }
   else      { vS++; if(tS == "") tS = t; }
}

bool BayesAgrees(int dir)
{
   if(TimeCurrent() - gLastBayesTime > 120) return false; // v18.42: stale score does not count
   return ((dir > 0) ? gLastBayesBuy : gLastBayesSell) >= InpSwingBayesThreshold;
}

// v18.43 SIGNAL ADD (A): with a basket already open, a new same-side signal may add one leg,
// but only to a one-sided basket whose trail is armed and that is in profit (never to a hedged,
// frozen or losing basket: that stays the recovery engine's job).
bool SigAddBasketOk(const BasketState &st, const BasketInfo &b)
{
   if(!InpSignalAddWinner || b.totalCount <= 0) return false;
   if(b.buyLots > 0.0 && b.sellLots > 0.0) return false;
   if(IsBasketFreezeLocked(st) || GetBasketRelockPrice(st) > 0.0) return false;
   return (st.trailArmed && b.netPL > 0.0);
}

// The add must come on a fresh extension beyond the newest leg, keep the new average inside profit
// by SIG_ADD_CUSHION_ATR x ATR, and the basket must be near its peak so the trail does not fire on the add.
bool SigAddGeometryOk(const BasketState &st, const BasketInfo &b, int dir, double lot)
{
   double atr = GetAtrM15();
   if(atr <= 0.0 || lot <= 0.0) return false;
   double px  = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ref = (dir > 0) ? b.lastBuyPx : b.lastSellPx;
   double stp = (InpPyrStepAtr > 0.0) ? InpPyrStepAtr : 0.5;
   if(ref <= 0.0) return false;
   if((dir > 0 && px < ref + stp * atr) || (dir < 0 && px > ref - stp * atr)) return false;
   double cur = (dir > 0) ? b.buyLots : b.sellLots;
   double avg = (dir > 0) ? b.avgBuyPrice : b.avgSellPrice;
   if(cur <= 0.0 || avg <= 0.0) return false;
   double newAvg = (avg * cur + px * lot) / (cur + lot);
   if((dir > 0 && px - newAvg < SIG_ADD_CUSHION_ATR * atr) || (dir < 0 && newAvg - px < SIG_ADD_CUSHION_ATR * atr)) return false;
   if(st.peakProfit > 0.0 && b.netPL - SlipCushionUsd(lot) < st.peakProfit * 0.75) return false;
   return true;
}

// Sends the add leg; returns true when an order was tried (the caller stops there).
bool SendSignalAdd(BasketState &st, const BasketInfo &b, int dir, string tag, double lot)
{
   if(!SigAddGeometryOk(st, b, dir, lot)) return true;
   if(!SideAllowed(dir)) { NoteBlock("SIDE OFF (" + SideName() + ")"); return true; }
   ENUM_ORDER_TYPE aType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(aType, lot) || !CanAddExposure(st.magic, lot)) { NoteBlock(st.tag + " ADD LOT/MARGIN CAP"); return true; }
   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   double got = SendSplitMarket(dir, lot, st.tag + "_ADD_" + tag + (dir > 0 ? "_B" : "_S"));
   gBasketCacheValid = false;
   if(got > 0.0)
   {
      st.lastPyramidTime = TimeCurrent();
      st.statusText = "SIGNAL ADD " + tag + " +" + DoubleToString(got, 2) + "L";
      gStatusText   = "[" + st.tag + "] " + st.statusText;
      DrawSignalArrow("ADD", dir, (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
   }
   else gLastOrderFailTime = TimeCurrent();
   return true;
}

// v18.45: an HP signal may add the HP lot to a same-side basket that is in profit (one HP add per basket;
// after that the HP extra legs do the adding). Not on a hedged / locked basket.
bool HpAddBasketOk(const BasketState &st, const BasketInfo &b)
{
   if(!HpOn() || b.totalCount <= 0) return false;
   if(b.buyLots > 0.0 && b.sellLots > 0.0) return false;
   if(IsBasketFreezeLocked(st) || GetBasketRelockPrice(st) > 0.0) return false;
   if(st.isScalp ? gScHp : gSwHp) return false;
   return (b.netPL > 0.0);
}

// v18.45: may an HP signal park the open basket and open in a new slot?
// Yes when the basket is hedged / locked / unwinding, against the signal, or on the same side in loss.
// No for a same-side HP basket (its legs / recovery run it) or a same-side basket in profit (HP add).
bool HpNewSlotOk(const BasketState &st, const BasketInfo &b, int dir)
{
   if(!HpOn() || b.totalCount <= 0) return false;
   bool oneSd = (b.buyLots <= 0.0 || b.sellLots <= 0.0);
   if(!oneSd || IsBasketFreezeLocked(st) || GetBasketRelockPrice(st) > 0.0 || GetUnwindStage(st) > 0) return true;
   if(dir != ((b.buyLots > 0.0) ? 1 : -1)) return true;
   if(st.isScalp ? gScHp : gSwHp) return false;
   return (b.netPL <= 0.0);
}

// Sends the HP add; false = not sent for margin (the caller may still try the base-lot signal add).
// The basket must stay in profit after the add: its profit has to cover the new lot's spread.
bool SendHpAdd(BasketState &st, const BasketInfo &b, int dir, string tag, double lot, int setups)
{
   if(lot <= 0.0) return false;
   if(!SideAllowed(dir)) { NoteBlock("SIDE OFF (" + SideName() + ")"); return true; }
   if(b.netPL <= SlipCushionUsd(lot)) { NoteBlock(st.tag + " HP ADD: PROFIT < SPREAD"); return true; }
   ENUM_ORDER_TYPE aType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(aType, lot) || !CanAddExposure(st.magic, lot)) { NoteBlock(st.tag + " HP ADD LOT/MARGIN CAP"); return false; }
   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   double got = SendSplitMarket(dir, lot, st.tag + "_HP_" + tag + (dir > 0 ? "_B" : "_S"));
   gBasketCacheValid = false;
   if(got <= 0.0) { gLastOrderFailTime = TimeCurrent(); return true; }
   if(st.isScalp) gScHp = true; else gSwHp = true; // basket now runs as HP: extra legs + price trail
   ResetTrailPeaks(st);
   SaveCoreStateGV();
   st.lastPyramidTime = TimeCurrent();
   st.statusText = "HP ADD " + tag + " +" + DoubleToString(got, 2) + "L";
   gStatusText   = "[" + st.tag + "] " + st.statusText;
   double px = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   DrawSignalArrow("HPADD", dir, px);
   EaNotify("HIGH PROB ADD " + st.tag + " " + (dir > 0 ? "BUY " : "SELL ") + DoubleToString(got, 2) + "L (" + IntegerToString(setups) + " setups)");
   return true;
}

//+------------------------------------------------------------------+
//| v18.48 BUILT-IN STRATEGIES                                        |
//| 1 SQZ_BRK: M15 squeeze (BB 20,2 inside KC 20,1.5 ATR for 6 of 8   |
//|   bars) releases and a strong M15 candle closes beyond the        |
//|   squeeze range -> votes that way for 45 min (until used).        |
//| 2 Structure trail: while a trend rides, the exit follows the last |
//|   swing low / high (M15 swing, M5 scalp); M15/M5 close beyond it  |
//|   = trend turned -> close at once (profit only).                  |
//| 3 VWAP_RV: in HMM RANGE an M5 rejection at VWAP +/- 2 SD votes    |
//|   back toward the VWAP, only when no other setup votes.           |
//| 4 DCA step x up to 2 in a volatility spike, x1.25 crypto weekend. |
//+------------------------------------------------------------------+
// BB(20,2) inside KC(20 SMA, 1.5 ATR20) on M15 bar s (same middle line: 2 SD < 1.5 ATR)
bool SqzAt(int s)
{
   double sum = 0.0, sum2 = 0.0, tr = 0.0;
   for(int i = s; i < s + 20; i++)
   {
      double c = iClose(_Symbol, PERIOD_M15, i), h = iHigh(_Symbol, PERIOD_M15, i), l = iLow(_Symbol, PERIOD_M15, i);
      double pc = iClose(_Symbol, PERIOD_M15, i + 1);
      if(c <= 0.0 || h <= 0.0 || l <= 0.0 || pc <= 0.0) return false;
      sum += c; sum2 += c * c;
      tr += MathMax(h - l, MathMax(MathAbs(h - pc), MathAbs(l - pc)));
   }
   double mean = sum / 20.0, sd = MathSqrt(MathMax(0.0, sum2 / 20.0 - mean * mean)), atr = tr / 20.0;
   return (atr > 0.0 && 2.0 * sd < SQZ_KC_MULT * atr);
}

// runs every tick, works once per new M15 bar
void SqzUpdate()
{
   if(gSqzDir != 0 && TimeCurrent() > gSqzExp) gSqzDir = 0;
   datetime t = iTime(_Symbol, PERIOD_M15, 0);
   if(t == gSqzBarT) return;
   gSqzBarT = t;
   if(iBars(_Symbol, PERIOD_M15) < SQZ_LOOK + 30) return;
   if(t - gSqzSigT < SQZ_LOOK * PeriodSeconds(PERIOD_M15)) return; // one signal per squeeze (no repeat on the next bars)
   // (bar 1 itself may still read as squeezed: one breakout candle barely widens a 20-bar band)
   int on = 0;
   for(int i = 2; i <= SQZ_LOOK + 1; i++) if(SqzAt(i)) on++;
   if(on < SQZ_MIN_BARS) return;
   int hiI = iHighest(_Symbol, PERIOD_M15, MODE_HIGH, SQZ_LOOK, 2);
   int loI = iLowest(_Symbol, PERIOD_M15, MODE_LOW, SQZ_LOOK, 2);
   if(hiI < 0 || loI < 0) return;
   double rHi = iHigh(_Symbol, PERIOD_M15, hiI), rLo = iLow(_Symbol, PERIOD_M15, loI);
   double o1 = iOpen(_Symbol, PERIOD_M15, 1), c1 = iClose(_Symbol, PERIOD_M15, 1);
   double h1 = iHigh(_Symbol, PERIOD_M15, 1), l1 = iLow(_Symbol, PERIOD_M15, 1);
   bool body = (h1 > l1 && MathAbs(c1 - o1) >= 0.5 * (h1 - l1));
   int d = 0;
   if(body && c1 > o1 && c1 > rHi) d = 1;
   else if(body && c1 < o1 && c1 < rLo) d = -1;
   if(d == 0) return;
   gSqzDir  = d;
   gSqzEdge = (d > 0) ? rHi : rLo;
   gSqzExp  = TimeCurrent() + SQZ_VALID_MIN * 60;
   gSqzSigT = t;
   Print("SQZ_BRK ", (d > 0 ? "BUY" : "SELL"), ": M15 squeeze released, range ", DoubleToString(rLo, _Digits), " - ", DoubleToString(rHi, _Digits));
}

// the breakout still holds: price beyond the range edge, not chased too far
bool SqzVoteOk()
{
   if(gSqzDir == 0 || TimeCurrent() > gSqzExp) return false;
   double atr = GetAtrM15();
   double px  = (gSqzDir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(atr <= 0.0 || px <= 0.0) return false;
   double past = (gSqzDir > 0) ? (px - gSqzEdge) : (gSqzEdge - px);
   return (past > 0.0 && past <= SQZ_CHASE_ATR * atr);
}

// runs on each new M5 bar: range reversion signal at the VWAP bands
void VrUpdate()
{
   if(gVrDir != 0 && TimeCurrent() > gVrExp) gVrDir = 0;
   if(gHmmState != HMM_RANGING || gSessionVwap <= 0.0 || gVwapSd <= 0.0) return;
   double up = gSessionVwap + VR_SD_MULT * gVwapSd, dn = gSessionVwap - VR_SD_MULT * gVwapSd;
   double o1 = iOpen(_Symbol, PERIOD_M5, 1), c1 = iClose(_Symbol, PERIOD_M5, 1);
   double h1 = iHigh(_Symbol, PERIOD_M5, 1), l1 = iLow(_Symbol, PERIOD_M5, 1);
   double atr5 = CalcFastAtr(PERIOD_M5, 14);
   if(atr5 <= 0.0 || MathAbs(c1 - gSessionVwap) < VR_MIN_ROOM_ATR * atr5) return;
   int d = 0;
   if(h1 >= up && c1 < up && c1 < o1 && c1 > gSessionVwap) d = -1;      // rejected at the upper band
   else if(l1 <= dn && c1 > dn && c1 > o1 && c1 < gSessionVwap) d = 1;  // rejected at the lower band
   if(d == 0) return;
   gVrDir = d;
   gVrExp = TimeCurrent() + 300; // one M5 bar
}

// the reversion trade still has its way back to the VWAP
bool VrVoteOk()
{
   if(gVrDir == 0 || TimeCurrent() > gVrExp || gHmmState != HMM_RANGING || gSessionVwap <= 0.0) return false;
   double px = (gVrDir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return (gVrDir > 0) ? (px > 0.0 && px < gSessionVwap) : (px > gSessionVwap);
}

// v18.50: runs on each new M1 bar (closed M1 candles only): DCA step multiplier = the last hour's
// average M1 range against the last day's
void VolStepUpdate()
{
   double m = 1.0;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int got = CopyRates(_Symbol, PERIOD_M1, 1, 1441, r); // r[0] = last closed M1 candle
   double trD = 0.0, trH = 0.0;
   int nD = 0, nH = 0;
   for(int i = 0; i + 1 < got; i++)
   {
      double h = r[i].high, l = r[i].low, pc = r[i + 1].close;
      if(h <= 0.0 || l <= 0.0 || pc <= 0.0) continue;
      double tr = MathMax(h - l, MathMax(MathAbs(h - pc), MathAbs(l - pc)));
      trD += tr; nD++;
      if(i < 60) { trH += tr; nH++; }
   }
   double base   = (nD >= 300) ? trD / nD : 0.0; // needs at least 5 hours of M1 history
   double recent = (nH > 0) ? trH / nH : 0.0;
   if(base > 0.0 && recent > VOL_SPIKE_RATIO * base) m = MathMin(VOL_STEP_MAX, recent / base);
   if(gAssetProfile == "CRYPTO")
   {
      MqlDateTime u;
      TimeToStruct(TimeCurrent() - (datetime)SrvGmtOffsetSec(), u); // tester-safe UTC
      if(u.day_of_week == 0 || u.day_of_week == 6) m *= VOL_WEEKEND_MULT;
   }
   gVolStepMult = MathMin(VOL_STEP_MAX, MathMax(1.0, m));
}

// protected swing for a trend ride: newest confirmed swing low (dir > 0) / high (dir < 0), cached per bar
double StructLevel(int dir, ENUM_TIMEFRAMES tf)
{
   int ix = ((tf == PERIOD_M15) ? 0 : 2) + ((dir > 0) ? 0 : 1);
   datetime t = iTime(_Symbol, tf, 0);
   if(gStructT[ix] != t)
   {
      gStructT[ix]  = t;
      gStructPx[ix] = 0.0;
      double px[];
      int    bi[];
      if(SmcSwings(tf, STRUCT_LOOK, dir < 0, px, bi, 1) > 0) gStructPx[ix] = px[0];
   }
   return gStructPx[ix];
}

// the last closed bar of tf closed beyond the protected swing (trend turned)
bool StructBroken(int dir, ENUM_TIMEFRAMES tf, double lvl)
{
   if(lvl <= 0.0) return false;
   double c1 = iClose(_Symbol, tf, 1);
   return (c1 > 0.0 && ((dir > 0) ? (c1 < lvl) : (c1 > lvl)));
}

//+------------------------------------------------------------------+
//| v18.48 NEWS ENGINE (built in, no inputs)                          |
//| Calendar reader: every second CalendarValueLast returns only the  |
//| changed values. A fresh HIGH USD release (or rate decision) with  |
//| a positive / negative impact gives the direction (gold and BTC:   |
//| strong USD = sell). Votes once price agrees, DCA against it held. |
//| Price shock: every tick, a move of 1.5 x ATR(M1) (min 0.35 x      |
//| ATR M15) inside 3 seconds = shock. DCA against it held at once;   |
//| it votes after holding 5 s with half of its move kept. Faded (60% |
//| given back) = hold ends. News never blocks a trade.               |
//+------------------------------------------------------------------+
int NewsSymDir(int usd)
{
   if(usd == 0) return 0;
   if(gIsGold || gIsCrypto) return -usd; // strong dollar -> gold / BTC down
   string s = _Symbol;
   StringToUpper(s);
   int k = StringFind(s, "USD");
   return (k == 0) ? usd : ((k > 0) ? -usd : 0);
}

double NewsMid()
{
   double b = SymbolInfoDouble(_Symbol, SYMBOL_BID), a = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   return (b > 0.0 && a > 0.0) ? (a + b) / 2.0 : 0.0;
}

// news votes wait while the spread is blown out (they never block other setups)
bool NewsSpreadOk()
{
   double sp = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return (gSpdNorm <= 0.0 || sp <= NEWS_SPREAD_MAX * gSpdNorm);
}

// runs every second from OnTimer (live only: the calendar does not run in the tester)
void NcPoll()
{
   if(MQLInfoInteger(MQL_TESTER) != 0) return;
   MqlCalendarValue v[];
   if(!gNcReady)
   {
      CalendarValueLast(gNcChangeId, v, NULL, "USD"); // first call: only reads the current database state
      if(gNcChangeId > 0) gNcReady = true;
      return;
   }
   int got = CalendarValueLast(gNcChangeId, v, NULL, "USD");
   if(got <= 0) return;
   datetime now = TimeTradeServer();
   bool changed = false;
   for(int i = 0; i < got; i++)
   {
      if(v[i].actual_value == LONG_MIN) continue;
      if(v[i].time > now + 60 || now - v[i].time > NC_FRESH_SEC) continue; // fresh releases only
      bool seen = false;
      for(int j = 0; j < gNcSeenN; j++) if(gNcSeen[j] == v[i].id) { seen = true; break; }
      if(seen) continue;
      MqlCalendarEvent ev;
      if(!CalendarEventById(v[i].event_id, ev)) continue;
      string low = ev.name;
      StringToLower(low);
      bool isRate = (StringFind(low, "interest rate") >= 0 || StringFind(low, "rate decision") >= 0);
      if(ev.importance != CALENDAR_IMPORTANCE_HIGH && !isRate) continue;
      int usd = 0;
      if(v[i].impact_type == CALENDAR_IMPACT_POSITIVE) usd = 1;
      else if(v[i].impact_type == CALENDAR_IMPACT_NEGATIVE) usd = -1;
      else if(isRate && v[i].forecast_value != LONG_MIN && v[i].actual_value != v[i].forecast_value)
         usd = (v[i].actual_value > v[i].forecast_value) ? 1 : -1;
      if(usd == 0) continue;
      if(gNcSeenN < 16) gNcSeen[gNcSeenN++] = v[i].id;
      else { for(int j = 1; j < 16; j++) gNcSeen[j - 1] = gNcSeen[j]; gNcSeen[15] = v[i].id; }
      if(v[i].time != gNcRelT) // a new release time: start a new score
      {
         gNcRelT  = v[i].time;
         gNcScore = 0.0;
         gNcTxt   = "";
         int sh   = iBarShift(_Symbol, PERIOD_M1, v[i].time, false);
         gNcPx    = (sh >= 0) ? iOpen(_Symbol, PERIOD_M1, sh) : NewsMid(); // price at the release
         if(gNcPx <= 0.0) gNcPx = NewsMid();
      }
      gNcScore += usd;
      if(StringLen(gNcTxt) < 60)
         gNcTxt += (gNcTxt == "" ? "" : ", ") + StringSubstr(ev.name, 0, 22) + " A:" + MxVal(v[i].actual_value, (int)ev.digits) +
                   (v[i].forecast_value != LONG_MIN ? " F:" + MxVal(v[i].forecast_value, (int)ev.digits) : "") + (usd > 0 ? " USD+" : " USD-");
      changed = true;
   }
   if(!changed) return;
   int nd = NewsSymDir((gNcScore > 0.0) ? 1 : ((gNcScore < 0.0) ? -1 : 0));
   gNcDir = nd;
   gNcT   = TimeCurrent();
   string msg = "NEWS 1s: " + gNcTxt + " -> " + (nd > 0 ? "BUY side" : (nd < 0 ? "SELL side" : "MIXED, no side"));
   Print(msg);
   EaNotify(msg);
}

// calendar surprise while it is live: not older than the hold and not rejected by price
int NcLiveDir()
{
   if(gNcDir == 0 || gNcPx <= 0.0 || TimeCurrent() - gNcT > NC_HOLD_MIN * 60) return 0;
   double a5 = CalcFastAtr(PERIOD_M5, 14), px = NewsMid();
   if(a5 > 0.0 && px > 0.0 && ((gNcDir > 0) ? gNcPx - px : px - gNcPx) >= NC_REJECT_ATR * a5) return 0;
   return gNcDir;
}

bool NcVoteOk()
{
   if(gNcDir == 0 || gNcPx <= 0.0 || TimeCurrent() - gNcT > NC_VALID_MIN * 60) return false;
   if(!NewsSpreadOk()) return false;
   double a5 = CalcFastAtr(PERIOD_M5, 14), a15 = GetAtrM15(), px = NewsMid();
   if(a5 <= 0.0 || a15 <= 0.0 || px <= 0.0) return false;
   double mv = (gNcDir > 0) ? px - gNcPx : gNcPx - px;
   return (mv >= NC_CONFIRM_ATR * a5 && mv <= NC_CHASE_ATR * a15);
}

// runs every tick: tick ring buffer, shock detection, confirmation and fade
void ShkUpdate()
{
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk) || tk.bid <= 0.0 || tk.ask <= 0.0) return;
   // an up move is read on the bid, a down move on the ask: a spread blow-out alone (rollover)
   // moves the two apart and is not a shock; a real move carries both
   long   ms  = (long)tk.time_msc;
   if(ms <= 0) ms = (long)tk.time * 1000;
   datetime now = TimeCurrent();
   // normal spread: slow average once a second, not updated during a shock
   if(tk.time != gSpdT)
   {
      gSpdT = tk.time;
      double sp = tk.ask - tk.bid;
      if(gSpdNorm <= 0.0) gSpdNorm = sp;
      else if(gShkDir == 0) gSpdNorm = gSpdNorm * 0.98 + sp * 0.02;
   }
   datetime m1 = iTime(_Symbol, PERIOD_M1, 0);
   if(m1 != gShkAtrT) { gShkAtrT = m1; gShkAtr1 = CalcFastAtr(PERIOD_M1, 14); }
   gShkHead = (gShkHead + 1) % SHK_BUF;
   gShkMs[gShkHead]  = ms;
   gShkBid[gShkHead] = tk.bid;
   gShkAsk[gShkHead] = tk.ask;
   if(gShkCnt < SHK_BUF) gShkCnt++;

   if(gShkDir != 0) // live shock: peak, fade, confirmation
   {
      double p = (gShkDir > 0) ? tk.bid : tk.ask;
      if((gShkDir > 0 && p > gShkPeak) || (gShkDir < 0 && p < gShkPeak)) gShkPeak = p;
      double full = MathAbs(gShkPeak - gShkPx0);
      double kept = (gShkDir > 0) ? p - gShkPx0 : gShkPx0 - p;
      if((full > 0.0 && kept < (1.0 - SHK_FADE_FRAC) * full) || now - gShkT > SHK_HOLD_MIN * 60)
      { gShkDir = 0; gShkConf = false; }                                        // faded or old: hold ends
      else if(!gShkConf && now - gShkT >= SHK_CONFIRM_SEC && kept >= SHK_KEEP_FRAC * full)
      {
         gShkConf  = true;
         gShkConfT = now;
         gShkEvDir = gShkDir; // v18.49: confirmed news event (DCA trend rule)
         gShkEvT   = now;
         EaNotify("NEWS SHOCK " + (gShkDir > 0 ? "UP" : "DOWN") + " " + DoubleToString(full, _Digits) + " held 5s -> " + (gShkDir > 0 ? "BUY side" : "SELL side"));
      }
   }

   double lo = tk.bid, hi = tk.ask; // lowest bid / highest ask inside the window
   int n = 0;
   for(int j = 0; j < gShkCnt; j++)
   {
      int ix = (gShkHead - j + SHK_BUF) % SHK_BUF;
      if(ms - gShkMs[ix] > SHK_WIN_MS) break;
      if(gShkBid[ix] < lo) lo = gShkBid[ix];
      if(gShkAsk[ix] > hi) hi = gShkAsk[ix];
      n++;
   }
   double a15 = GetAtrM15();
   if(n < 3 || gShkAtr1 <= 0.0 || a15 <= 0.0) return;
   double thr = MathMax(SHK_ATR_M1 * gShkAtr1, SHK_MIN_ATR15 * a15);
   int d = 0;
   double px0 = 0.0;
   double upMv = tk.bid - lo, dnMv = hi - tk.ask;
   if(upMv >= thr && upMv >= dnMv) { d = 1;  px0 = lo; }
   else if(dnMv >= thr)            { d = -1; px0 = hi; }
   if(d == 0 || d == gShkDir) return; // nothing new / the same shock is already live
   if(gShkDir == 0 && d == gShkLastDir && now - gShkT < 60) return; // a faded shock is not caught again at once
   gShkDir  = d;
   gShkLastDir = d;
   gShkT    = now;
   gShkPx0  = px0;
   gShkPeak = (d > 0) ? tk.bid : tk.ask;
   gShkConf = false;
   Print("NEWS SHOCK ", (d > 0 ? "UP " : "DOWN "), DoubleToString(MathAbs(gShkPeak - px0), _Digits), " in 3s (threshold ", DoubleToString(thr, _Digits), ")");
}

bool ShkVoteOk()
{
   if(gShkDir == 0 || !gShkConf || TimeCurrent() - gShkConfT > SHK_VALID_MIN * 60) return false;
   if(!NewsSpreadOk()) return false;
   double a15 = GetAtrM15();
   double px  = (gShkDir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(a15 <= 0.0 || px <= 0.0) return false;
   double full = MathAbs(gShkPeak - gShkPx0);
   double kept = (gShkDir > 0) ? px - gShkPx0 : gShkPx0 - px;
   return (kept > 0.0 && kept >= SHK_KEEP_FRAC * full && kept <= NC_CHASE_ATR * a15);
}

// v18.49: confirmed live news direction: a price shock held 5 s first (the market's own answer), else
// a data surprise once price confirmed it
int NewsLiveDir()
{
   if(gShkDir != 0 && gShkConf) return gShkDir;
   int nc = NcLiveDir();
   return (nc != 0 && gNcEvDir == nc && gNcEvT >= gNcT) ? nc : 0;
}

// v18.49: a data surprise is confirmed once price moved its way (event for the DCA trend rule)
void NcConfirmUpdate()
{
   if(gNcDir == 0 || gNcPx <= 0.0 || gNcEvT >= gNcT || TimeCurrent() - gNcT > NC_VALID_MIN * 60) return;
   double a5 = CalcFastAtr(PERIOD_M5, 14), px = NewsMid();
   if(a5 <= 0.0 || px <= 0.0) return;
   double mv = (gNcDir > 0) ? px - gNcPx : gNcPx - px;
   if(mv >= NC_CONFIRM_ATR * a5) { gNcEvDir = gNcDir; gNcEvT = TimeCurrent(); }
}

//+------------------------------------------------------------------+
//| v18.50 BOLLINGER (20, 2) every minute: confirmation + learning    |
//| only. M5 for scalp, M15 for swing. The bar still forming counts   |
//| with the close of the last closed M1 candle, so the state moves   |
//| every minute and never repaints. Squeeze / normal / expansion;    |
//| expansion with price walking the band confirms that side (a setup |
//| conflict goes its way); squeeze or shrinking bands stop pyramids. |
//+------------------------------------------------------------------+
void BolCalcTf(int i, ENUM_TIMEFRAMES tf)
{
   gBolSt[i] = 0; gBolDir[i] = 0; gBolRide[i] = 0; gBolShrink[i] = false;
   int need = BOL_LEN + BOL_HIST + 3;
   double c[];
   ArraySetAsSeries(c, true);
   int got = CopyClose(_Symbol, tf, 1, need, c); // c[0] = last closed bar of tf
   if(got < need) return;
   double cl[];
   ArrayResize(cl, need + 1);
   int n = 0;
   if(iTime(_Symbol, tf, 0) < iTime(_Symbol, PERIOD_M1, 0)) { cl[n] = iClose(_Symbol, PERIOD_M1, 1); n++; }
   for(int j = 0; j < got; j++) { cl[n] = c[j]; n++; }
   double w[];
   ArrayResize(w, BOL_HIST + 3);
   double mid0 = 0.0, sd0 = 0.0;
   for(int s0 = 0; s0 < BOL_HIST + 3; s0++)
   {
      if(s0 + BOL_LEN > n) return;
      double sum = 0.0;
      for(int j = s0; j < s0 + BOL_LEN; j++) sum += cl[j];
      double m = sum / BOL_LEN;
      if(m <= 0.0) return;
      double v = 0.0;
      for(int j = s0; j < s0 + BOL_LEN; j++) v += (cl[j] - m) * (cl[j] - m);
      double sd = MathSqrt(v / BOL_LEN);
      w[s0] = 2.0 * BOL_K * sd / m;
      if(s0 == 0) { mid0 = m; sd0 = sd; }
   }
   double avg = 0.0;
   for(int s0 = 1; s0 <= BOL_HIST; s0++) avg += w[s0];
   avg /= BOL_HIST;
   gBolWid[i] = w[0];
   gBolAvg[i] = avg;
   gBolShrink[i] = (w[0] < w[1] && w[1] < w[2]);
   if(avg > 0.0 && w[0] <= BOL_SQZ_FRAC * avg) gBolSt[i] = -1;
   else if(avg > 0.0 && w[0] >= BOL_EXP_FRAC * avg && w[0] > w[1]) gBolSt[i] = 1;
   double c0 = cl[0];
   if(gBolSt[i] == 1) gBolDir[i] = (c0 > mid0) ? 1 : ((c0 < mid0) ? -1 : 0);
   if(sd0 > 0.0 && c0 >= mid0 + (BOL_K - BOL_RIDE_SD) * sd0) gBolRide[i] = 1;
   else if(sd0 > 0.0 && c0 <= mid0 - (BOL_K - BOL_RIDE_SD) * sd0) gBolRide[i] = -1;
}

void BolUpdate() { BolCalcTf(0, PERIOD_M5); BolCalcTf(1, PERIOD_M15); }

// bands expanding with price walking the outer band: that side is confirmed (0 = none)
int BolConfirmDir(int i) { return (gBolSt[i] == 1 && gBolDir[i] != 0 && gBolRide[i] == gBolDir[i]) ? gBolDir[i] : 0; }

// pyramid (scaling) allowed: not in a squeeze, bands not shrinking, no expansion against the trade
bool BolPyrOk(int i, int d)
{
   if(gBolSt[i] < 0 || gBolShrink[i]) return false;
   if(gBolSt[i] == 1 && gBolDir[i] == -d) return false;
   return true;
}

void BolLearnAdd(int e, int st, bool win)
{
   int ix = e * 3 + st;
   if(ix < 0 || ix > 5) return;
   if(win) gBolLW[ix]++; else gBolLL[ix]++;
   if(gBolLW[ix] + gBolLL[ix] > 100) { gBolLW[ix] = (gBolLW[ix] + 1) / 2; gBolLL[ix] = (gBolLL[ix] + 1) / 2; }
   if(InpPersistStateGV)
   {
      GlobalVariableSet(CoreGvKey("BOLW" + IntegerToString(ix)), (double)gBolLW[ix]);
      GlobalVariableSet(CoreGvKey("BOLL" + IntegerToString(ix)), (double)gBolLL[ix]);
   }
}

string BolTxt(int i)
{
   string t = (gBolSt[i] < 0) ? "SQZ" : ((gBolSt[i] > 0) ? "EXP" : "NRM");
   if(gBolDir[i] > 0) t += "^"; else if(gBolDir[i] < 0) t += "v";
   if(gBolShrink[i]) t += "-";
   return t;
}

// win rate per Bollinger state at entry, both engines ("-" below 5 closed baskets)
string BolWinTxt(int st)
{
   int w = gBolLW[st] + gBolLW[3 + st], l = gBolLL[st] + gBolLL[3 + st];
   if(w + l < 5) return "-";
   return DoubleToString(100.0 * w / (w + l), 0);
}

//+------------------------------------------------------------------+
//| v18.51 LEARNING TAGS: the price-action / scalping strategies the  |
//| user sent, plus VWAP, POC, EMA50 / 200. LEARNING ONLY: no vote,   |
//| no block, no lot change. At entry the EA notes for every tag if it|
//| pointed WITH the trade, AGAINST it, or was silent; when the       |
//| basket closes the tag gets a win (closed in profit with no DCA,   |
//| hedge or lock) or a loss. Closed candles only.                    |
//+------------------------------------------------------------------+
string LxName(int i)
{
   if(i == 0)  return "N";     // H1 trend + M5 break, retest, rejection candle
   if(i == 1)  return "O";     // H1 > M15 zone > M5 sweep + market shift
   if(i == 2)  return "20A";   // M30 FVG + M5 liquidity grab
   if(i == 3)  return "20B";   // M30 draw on liquidity + opposite M5 grab
   if(i == 4)  return "20C";   // equal highs / lows break + retest
   if(i == 5)  return "21";    // M1 EMA 9/21 pocket + S/R + RSI 50
   if(i == 6)  return "22";    // M5 multi-touch S/R bias + M1 breakout
   if(i == 7)  return "23";    // M15 one-candle zone + M1 20-MA reclaim
   if(i == 8)  return "24";    // H1 trend + M15 zone + M5 shift
   if(i == 9)  return "25";    // M5 swing breakout
   if(i == 10) return "27";    // triple MACD histogram
   if(i == 11) return "26";    // London / New York open window (not a direction)
   if(i == 12) return "VWAP";  // price on the trade's side of the session VWAP
   if(i == 13) return "POC";   // price on the trade's side of the session POC
   if(i == 14) return "E50H1"; // v18.54: price on the trade's side of EMA50 / EMA200, closed H1 / H4 candles
   if(i == 15) return "E50H4";
   if(i == 16) return "E200H1";
   return "E200H4";
}

// statistics cell of tag i, state st (0 silent, 1 with, 2 against); cell 42 = all trades
int LxCell(int i, int st) { return i * 3 + st + ((i >= LX_EMA) ? 1 : 0); }

double LxSma(ENUM_TIMEFRAMES tf, int n, int shift)
{
   double s = 0.0;
   for(int i = shift; i < shift + n; i++)
   {
      double c = iClose(_Symbol, tf, i);
      if(c <= 0.0) return 0.0;
      s += c;
   }
   return s / (double)n;
}

// closed bar i rejects in direction d: engulfing body, or a wick of at least 2x the body
bool LxRejCandle(ENUM_TIMEFRAMES tf, int i, int d)
{
   double o = iOpen(_Symbol, tf, i),     c = iClose(_Symbol, tf, i);
   double h = iHigh(_Symbol, tf, i),     l = iLow(_Symbol, tf, i);
   double o2 = iOpen(_Symbol, tf, i + 1), c2 = iClose(_Symbol, tf, i + 1);
   if(o <= 0.0 || c <= 0.0 || o2 <= 0.0 || c2 <= 0.0) return false;
   double body = MathMax(MathAbs(c - o), _Point);
   if(d > 0) return ((c > o && c2 < o2 && c >= o2 && o <= c2) || (MathMin(o, c) - l >= 2.0 * body));
   return ((c < o && c2 > o2 && c <= o2 && o >= c2) || (h - MathMax(o, c) >= 2.0 * body));
}

// first M5 close beyond lvl after bar "from" (0 = none; bar 1 does not count: never on the breakout candle)
int LxBreakBar(int from, int d, double lvl)
{
   for(int k = from - 1; k >= 2; k--)
   {
      double ck = iClose(_Symbol, PERIOD_M5, k);
      if((d > 0 && ck > lvl) || (d < 0 && ck < lvl)) return k;
   }
   return 0;
}

// price came back to the broken level after bar j
bool LxRetested(int j, int d, double lvl, double tol)
{
   for(int k = 1; k < j; k++)
   {
      if(d > 0 && iLow(_Symbol, PERIOD_M5, k)  <= lvl + tol) return true;
      if(d < 0 && iHigh(_Symbol, PERIOD_M5, k) >= lvl - tol) return true;
   }
   return false;
}

// M5 liquidity grab in favour of d inside the last "bars" closed bars (a swing low taken for buys)
bool LxGrab(int d, int bars, double &wick)
{
   double sp[];
   int    si[];
   int n = SmcSwings(PERIOD_M5, 40, d < 0, sp, si, 3);
   for(int k = 1; k <= bars; k++)
      for(int s = 0; s < n; s++)
         if(si[s] > k && SmcSweptAt(PERIOD_M5, k, d, sp[s]))
         {
            wick = (d > 0) ? iLow(_Symbol, PERIOD_M5, k) : iHigh(_Symbol, PERIOD_M5, k);
            return true;
         }
   return false;
}

int LxN()
{
   int    h1 = StructDirC(PERIOD_H1);
   double a5 = CalcFastAtr(PERIOD_M5, 14), c1 = iClose(_Symbol, PERIOD_M5, 1);
   if(a5 <= 0.0) return 0;
   for(int d = 1; d >= -1; d -= 2)
   {
      if(h1 == -d) continue;
      double px[];
      int    ix[];
      int n = SmcSwings(PERIOD_M5, 60, d > 0, px, ix, 3);
      for(int s = 0; s < n; s++)
      {
         int j = LxBreakBar(ix[s], d, px[s]);
         if(j == 0) continue;
         bool held = (d > 0) ? (c1 > px[s]) : (c1 < px[s]);
         if(held && LxRetested(j, d, px[s], 0.25 * a5) && LxRejCandle(PERIOD_M5, 1, d)) return d;
         break; // only the newest broken level counts
      }
   }
   return 0;
}

int LxO()
{
   int d = StructDirC(PERIOD_H1);
   if(d == 0) d = StructDirC(PERIOD_M15);
   if(d == 0) return 0;
   int hI = iHighest(_Symbol, PERIOD_M15, MODE_HIGH, 60, 1), lI = iLowest(_Symbol, PERIOD_M15, MODE_LOW, 60, 1);
   if(hI < 0 || lI < 0) return 0;
   double eq = (iHigh(_Symbol, PERIOD_M15, hI) + iLow(_Symbol, PERIOD_M15, lI)) / 2.0;
   double c1 = iClose(_Symbol, PERIOD_M5, 1);
   if((d > 0 && c1 >= eq) || (d < 0 && c1 <= eq)) return 0; // buys in discount, sells in premium
   double zt = 0.0, zb = 0.0, w = 0.0;
   int    age = 0;
   if(!SmcPoi(PERIOD_M15, d, zt, zb, age) || !SmcTappedAny(PERIOD_M15, d, zt, zb, 6)) return 0;
   if(!LxGrab(d, 8, w)) return 0;
   double bp[];
   int    bi[];
   if(SmcSwings(PERIOD_M5, 40, d > 0, bp, bi, 1) < 1) return 0;
   for(int k = 1; k <= 4; k++) // body close beyond the last internal high / low
   {
      double ck = iClose(_Symbol, PERIOD_M5, k);
      if(bi[0] > k && ((d > 0 && ck > bp[0]) || (d < 0 && ck < bp[0]))) return d;
   }
   return 0;
}

int Lx20A()
{
   int d = SmcStructDir(PERIOD_M30);
   if(d == 0) return 0;
   double ft = 0.0, fb = 0.0, w = 0.0;
   int    fi = -1;
   if(!SmcFindFvg(PERIOD_M30, d, 30, ft, fb, fi)) return 0;
   double tol = 0.2 * CalcFastAtr(PERIOD_M30, 14);
   if(!LxGrab(d, 3, w)) return 0;
   return (w >= fb - tol && w <= ft + tol) ? d : 0; // the grab is inside the M30 gap
}

int Lx20B()
{
   int d = SmcStructDir(PERIOD_M30);
   if(d == 0) d = StructDirC(PERIOD_M15);
   if(d == 0) return 0;
   double c1 = iClose(_Symbol, PERIOD_M5, 1), w = 0.0;
   double lp[];
   int    li[];
   int  n = SmcSwings(PERIOD_M30, 60, d > 0, lp, li, 3);
   bool dol = false; // resting liquidity ahead of price
   for(int s = 0; s < n && !dol; s++) dol = (d > 0) ? (lp[s] > c1) : (lp[s] < c1);
   return (dol && LxGrab(d, 3, w)) ? d : 0;
}

int Lx20C()
{
   int    d  = StructDirC(PERIOD_M15);
   double a5 = CalcFastAtr(PERIOD_M5, 14);
   if(d == 0 || a5 <= 0.0) return 0;
   double p[];
   int    ix[];
   int n = SmcSwings(PERIOD_M5, 80, d > 0, p, ix, 4);
   for(int s = 0; s + 1 < n; s++)
   {
      if(MathAbs(p[s] - p[s + 1]) > 0.15 * a5) continue;
      double lvl = (d > 0) ? MathMax(p[s], p[s + 1]) : MathMin(p[s], p[s + 1]);
      int j = LxBreakBar(ix[s], d, lvl);
      if(j == 0 || !LxRetested(j, d, lvl, 0.25 * a5)) return 0;
      double c1 = iClose(_Symbol, PERIOD_M5, 1);
      bool trig = (d > 0) ? (c1 > iHigh(_Symbol, PERIOD_M5, 2) && c1 > lvl) : (c1 < iLow(_Symbol, PERIOD_M5, 2) && c1 < lvl);
      return trig ? d : 0;
   }
   return 0;
}

int Lx21()
{
   if(LrnSesIdx() == 0) return 0; // London / New York only
   double e9 = CalcFastEma(PERIOD_M1, 9, 1), e21 = CalcFastEma(PERIOD_M1, 21, 1), e9b = CalcFastEma(PERIOD_M1, 9, 4);
   double a1 = CalcFastAtr(PERIOD_M1, 14), rsi = CalcFastRsi(PERIOD_M1, 14, 1);
   if(e9 <= 0.0 || e21 <= 0.0 || e9b <= 0.0 || a1 <= 0.0) return 0;
   int d = (e9 > e21 && rsi > 50.0) ? 1 : ((e9 < e21 && rsi < 50.0) ? -1 : 0);
   if(d == 0 || (e9 - e9b) * (double)d < 0.3 * a1) return 0; // flat EMA9 = chop
   double o1 = iOpen(_Symbol, PERIOD_M1, 1), c1 = iClose(_Symbol, PERIOD_M1, 1);
   double h1 = iHigh(_Symbol, PERIOD_M1, 1), l1 = iLow(_Symbol, PERIOD_M1, 1);
   if((c1 - o1) * (double)d <= 0.0) return 0;
   if(d > 0 ? !(c1 >= e21 && l1 <= e9 + 0.1 * a1) : !(c1 <= e21 && h1 >= e9 - 0.1 * a1)) return 0; // EMA pocket
   int tx = (d > 0) ? iLowest(_Symbol, PERIOD_M1, MODE_LOW, 5, 1) : iHighest(_Symbol, PERIOD_M1, MODE_HIGH, 5, 1);
   if(tx < 0) return 0;
   double ext = (d > 0) ? iLow(_Symbol, PERIOD_M1, tx) : iHigh(_Symbol, PERIOD_M1, tx);
   for(int side = 0; side < 2; side++) // a level of the last 60 bars, touched or overshot and recovered in 5 bars
   {
      double p[];
      int    ix[];
      int n = SmcSwings(PERIOD_M1, 60, side == 0, p, ix, 4);
      for(int s = 0; s < n; s++)
      {
         if(ix[s] < 6) continue;
         bool touch = (d > 0) ? (ext <= p[s] + 0.3 * a1 && c1 > p[s]) : (ext >= p[s] - 0.3 * a1 && c1 < p[s]);
         if(touch && MathAbs(c1 - p[s]) <= 1.5 * a1) return d; // not chasing
      }
   }
   return 0;
}

int Lx22()
{
   double a5 = CalcFastAtr(PERIOD_M5, 14);
   int hI = iHighest(_Symbol, PERIOD_M5, MODE_HIGH, 48, 1), lI = iLowest(_Symbol, PERIOD_M5, MODE_LOW, 48, 1);
   if(a5 <= 0.0 || hI < 0 || lI < 0) return 0;
   double hi = iHigh(_Symbol, PERIOD_M5, hI), lo = iLow(_Symbol, PERIOD_M5, lI);
   int tl = 0, th = 0;
   for(int k = 1; k <= 48; k++)
   {
      if(iLow(_Symbol, PERIOD_M5, k)  <= lo + 0.3 * a5) tl++;
      if(iHigh(_Symbol, PERIOD_M5, k) >= hi - 0.3 * a5) th++;
   }
   double c1 = iClose(_Symbol, PERIOD_M1, 1), c2 = iClose(_Symbol, PERIOD_M1, 2);
   int d = 0;
   if(tl >= 3 && th >= 3) d = (c1 - lo < hi - c1) ? 1 : -1;
   else if(tl >= 3)       d = 1;
   else if(th >= 3)       d = -1;
   if(d == 0 || SmcStructDir(PERIOD_M1) == -d) return 0;
   int r = (d > 0) ? iHighest(_Symbol, PERIOD_M1, MODE_HIGH, 14, 3) : iLowest(_Symbol, PERIOD_M1, MODE_LOW, 14, 3);
   if(r < 0) return 0;
   double lvl = (d > 0) ? iHigh(_Symbol, PERIOD_M1, r) : iLow(_Symbol, PERIOD_M1, r);
   return (d > 0 ? (c1 > lvl && c2 <= lvl) : (c1 < lvl && c2 >= lvl)) ? d : 0;
}

int Lx23()
{
   int    d    = StructDirC(PERIOD_M15);
   double ma15 = LxSma(PERIOD_M15, 20, 1), c15 = iClose(_Symbol, PERIOD_M15, 1), a15 = GetAtrM15();
   if(d == 0 || ma15 <= 0.0 || a15 <= 0.0 || (c15 - ma15) * (double)d <= 0.0) return 0;
   double zt = 0.0, zb = 0.0;
   for(int i = 1; i <= 12; i++)
   {
      double o = iOpen(_Symbol, PERIOD_M15, i), c = iClose(_Symbol, PERIOD_M15, i);
      if(d > 0 && c > o) { zt = c; zb = iLow(_Symbol, PERIOD_M15, i); break; }
      if(d < 0 && c < o) { zt = iHigh(_Symbol, PERIOD_M15, i); zb = c; break; }
   }
   if(zt <= zb) return 0;
   int lx = iLowest(_Symbol, PERIOD_M1, MODE_LOW, 3, 1), hx = iHighest(_Symbol, PERIOD_M1, MODE_HIGH, 3, 1);
   if(lx < 0 || hx < 0) return 0;
   if(iLow(_Symbol, PERIOD_M1, lx) > zt + 0.2 * a15 || iHigh(_Symbol, PERIOD_M1, hx) < zb - 0.2 * a15) return 0;
   double m1 = LxSma(PERIOD_M1, 20, 1), m2 = LxSma(PERIOD_M1, 20, 2);
   double c1 = iClose(_Symbol, PERIOD_M1, 1), c2 = iClose(_Symbol, PERIOD_M1, 2);
   if(m1 <= 0.0 || m2 <= 0.0) return 0;
   if(d > 0 && c2 < m2 && c1 > m1) return 1;
   if(d < 0 && c2 > m2 && c1 < m1) return -1;
   return 0;
}

int Lx24()
{
   int d = StructDirC(PERIOD_H1);
   if(d == 0 || StructDirC(PERIOD_M15) == -d) return 0;
   double zt = 0.0, zb = 0.0;
   int    age = 0;
   if(!SmcPoi(PERIOD_M15, d, zt, zb, age) || !SmcTappedAny(PERIOD_M15, d, zt, zb, 4)) return 0;
   return SmcCisd(PERIOD_M5, d) ? d : 0;
}

int Lx25()
{
   double hp[], lp[];
   int    hi[], li[];
   int nh = SmcSwings(PERIOD_M5, 50, true, hp, hi, 1), nl = SmcSwings(PERIOD_M5, 50, false, lp, li, 1);
   for(int k = 1; k <= 3; k++)
   {
      double ck = iClose(_Symbol, PERIOD_M5, k), cp = iClose(_Symbol, PERIOD_M5, k + 1);
      if(nh > 0 && hi[0] > k && ck > hp[0] && cp <= hp[0]) return 1;
      if(nl > 0 && li[0] > k && ck < lp[0] && cp >= lp[0]) return -1;
   }
   return 0;
}

// MACD histogram on an oldest-to-newest close series
void LxHist(const double &cl[], int n, int fast, int slow, double &h[])
{
   ArrayResize(h, n);
   double kf = 2.0 / (fast + 1.0), ks = 2.0 / (slow + 1.0), kg = 2.0 / 10.0;
   double ef = cl[0], es = cl[0], sg = 0.0;
   for(int i = 0; i < n; i++)
   {
      ef = cl[i] * kf + ef * (1.0 - kf);
      es = cl[i] * ks + es * (1.0 - ks);
      double m = ef - es;
      sg = (i == 0) ? m : (m * kg + sg * (1.0 - kg));
      h[i] = m - sg;
   }
}

int Lx27()
{
   double cl[], hL[], hM[], hS[];
   int n = CopyClose(_Symbol, PERIOD_M1, 1, 600, cl);
   if(n < 500) return 0;
   LxHist(cl, n, 34, 144, hL);
   LxHist(cl, n, 13, 21, hM);
   LxHist(cl, n, 5, 8, hS);
   int z = n - 1; // newest closed bar
   if(hL[z] == 0.0) return 0;
   double d = (hL[z] > 0.0) ? 1.0 : -1.0;
   int flips = 0;
   for(int k = 0; k < 18; k++) if((hL[z - k] > 0.0) != (hL[z - k - 1] > 0.0)) flips++;
   if(flips >= 2) return 0; // flat market
   bool weak = false, armed = false, deep = false;
   for(int k = 15; k >= 1; k--)
   {
      double m = hM[z - k] * d, mp = hM[z - k - 1] * d;
      if(!weak) { weak = (m > 0.0 && m < mp); continue; } // stage 1: mid momentum fades
      if(hS[z - k] * d < 0.0) armed = true;               // stage 2: short pullback
      if(m < 0.0) deep = true;                            // deep pullback: the long MACD decides
   }
   if(!armed) return 0;
   bool midGo = (hM[z] * d > 0.0 && hM[z] * d > hM[z - 1] * d && hM[z - 1] * d <= hM[z - 2] * d);
   bool lngGo = (hL[z] * d > hL[z - 1] * d && hL[z - 1] * d <= hL[z - 2] * d);
   return (deep ? lngGo : midGo) ? (int)d : 0;
}

// first 2 hours after the London and the New York open
bool LxOpenWindow()
{
   datetime utc = TimeCurrent() - (datetime)SrvGmtOffsetSec();
   MqlDateTime t;
   TimeToStruct(utc, t);
   int m   = t.hour * 60 + t.min;
   int ldn = (SmcUkDst(utc) ? 7 : 8) * 60;
   int ny  = (SmcUsDst(utc) ? 12 : 13) * 60;
   return ((m >= ldn && m < ldn + 120) || (m >= ny && m < ny + 120));
}

// v18.54: EMA of n closed candles, 5 x n candles long (3 x n is the least: the start value has faded by then)
double LxEmaCalc(ENUM_TIMEFRAMES tf, int n)
{
   int have = iBars(_Symbol, tf) - 2; // CopyClose returns -1 when more is asked than exists
   if(have < n * 3) return 0.0;
   double cl[];
   int got = CopyClose(_Symbol, tf, 1, MathMin(have, n * 5), cl); // oldest first
   if(got < n * 3) return 0.0;
   double k = 2.0 / (n + 1.0), e = cl[0];
   for(int i = 1; i < got; i++) e = cl[i] * k + e * (1.0 - k);
   return e;
}

// new H1 / H4 candle -> new value; without enough history it tries again every minute
void LxEmaUpdate()
{
   for(int j = 0; j < 4; j++)
   {
      ENUM_TIMEFRAMES tf = (j % 2 == 0) ? PERIOD_H1 : PERIOD_H4;
      datetime t = iTime(_Symbol, tf, 0);
      if(t <= 0 || (t == gLxEmaBar[j] && gLxEma[j] > 0.0)) continue;
      gLxEma[j]    = LxEmaCalc(tf, (j < 2) ? 50 : 200);
      gLxEmaBar[j] = t;
   }
}

// once per closed M1 candle
void LxUpdate()
{
   LxEmaUpdate(); // v18.54
   if(iBars(_Symbol, PERIOD_M1) < 200 || iBars(_Symbol, PERIOD_M5) < 120 || iBars(_Symbol, PERIOD_M15) < 120) return;
   int s[11];
   s[0] = LxN();  s[1] = LxO();  s[2] = Lx20A(); s[3] = Lx20B(); s[4] = Lx20C(); s[5]  = Lx21();
   s[6] = Lx22(); s[7] = Lx23(); s[8] = Lx24();  s[9] = Lx25();  s[10] = Lx27();
   for(int i = 0; i < 11; i++)
      if(s[i] != 0) { gLxSig[i] = s[i]; gLxT[i] = TimeCurrent(); }
}

// state of tag i for a trade in direction dir: 0 silent, 1 with, 2 against
int LxState(int i, int dir)
{
   if(i == 11) return LxOpenWindow() ? 1 : 0;
   double px = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   int s = 0;
   if(i == 12)      s = (gSessionVwap > 0.0) ? ((px > gSessionVwap) ? 1 : -1) : 0;
   else if(i == 13) s = (gSessionPoc > 0.0)  ? ((px > gSessionPoc)  ? 1 : -1) : 0;
   else if(i >= LX_EMA) s = (gLxEma[i - LX_EMA] > 0.0) ? ((px > gLxEma[i - LX_EMA]) ? 1 : -1) : 0; // v18.54
   else if(gLxT[i] > 0 && TimeCurrent() - gLxT[i] <= LX_VALID_SEC) s = gLxSig[i];
   if(s == 0) return 0;
   return (s == dir) ? 1 : 2;
}

// all tag states in one number (base 3; 3^18 = 387 million fits an int, 19 tags is the most)
int LxPack(int dir)
{
   if(dir == 0) return -1;
   int p = 0, m = 1;
   for(int i = 0; i < LX_N; i++) { p += LxState(i, dir) * m; m *= 3; }
   return p;
}

int LxUnpack(int p, int i)
{
   for(int k = 0; k < i; k++) p /= 3;
   return p % 3;
}

void LxCount(int ix, bool win)
{
   if(win) gLxW[ix]++; else gLxL[ix]++;
   if(gLxW[ix] + gLxL[ix] > 200) { gLxW[ix] = (gLxW[ix] + 1) / 2; gLxL[ix] = (gLxL[ix] + 1) / 2; }
   if(!InpPersistStateGV) return;
   GlobalVariableSet(CoreGvKey("LXW" + IntegerToString(ix)), (double)gLxW[ix]);
   GlobalVariableSet(CoreGvKey("LXL" + IntegerToString(ix)), (double)gLxL[ix]);
}

void LxLearnAdd(int p, bool win)
{
   if(p < 0) return;
   for(int i = 0; i < LX_N; i++) LxCount(LxCell(i, LxUnpack(p, i)), win);
   LxCount(LX_ALL, win); // all trades = the rate to compare with
}

void LxLoad()
{
   ArrayInitialize(gLxEma, 0.0);  // v18.54: the chart symbol may have changed
   ArrayInitialize(gLxEmaBar, 0);
   ArrayInitialize(gLxSig, 0);
   ArrayInitialize(gLxT, 0);
   if(!InpPersistStateGV) return;
   ArrayInitialize(gLxW, 0);      // v18.54: no counts of another symbol
   ArrayInitialize(gLxL, 0);
   for(int ix = 0; ix < LX_CELLS; ix++)
   {
      string kw = CoreGvKey("LXW" + IntegerToString(ix)), kl = CoreGvKey("LXL" + IntegerToString(ix));
      if(GlobalVariableCheck(kw)) gLxW[ix] = (int)MathRound(GlobalVariableGet(kw));
      if(GlobalVariableCheck(kl)) gLxL[ix] = (int)MathRound(GlobalVariableGet(kl));
   }
}

string LxPct(int ix)
{
   int n = gLxW[ix] + gLxL[ix];
   return (n < 5) ? "-" : DoubleToString(100.0 * gLxW[ix] / n, 0);
}

// panel: clean-win % of the trades each tag pointed WITH ("-" below 5 trades)
string LxPanelTxt(int from, int to)
{
   string t = "";
   for(int i = from; i <= to; i++) t += LxName(i) + ":" + LxPct(LxCell(i, 1)) + " ";
   return t;
}

// v18.54 panel: the EMA tags, ^ = price above, v = below, ? = history too short
string LxEmaTxt()
{
   string t = "";
   double px = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   for(int j = 0; j < 4; j++)
      t += LxName(LX_EMA + j) + ((gLxEma[j] <= 0.0) ? "?" : ((px > gLxEma[j]) ? "^" : "v")) + ":" + LxPct(LxCell(LX_EMA + j, 1)) + " ";
   return t;
}

// journal: tags with the trade (+) and against it (-) at entry
string LxEntryTxt(int p)
{
   if(p < 0) return "NONE";
   string t = "";
   for(int i = 0; i < LX_N; i++)
   {
      int s = LxUnpack(p, i);
      if(s != 0) t += (t == "" ? "" : " ") + (s == 1 ? "+" : "-") + LxName(i);
   }
   return (t == "") ? "NONE" : t;
}

//+------------------------------------------------------------------+
//| v18.50 SCALP FAST MODE: tick momentum. A burst inside the last    |
//| 10 s of at least 0.8 x ATR(M1) (min 0.15 x ATR M15) that holds    |
//| 2.5 s keeping 60%, with the M5 structure the same way -> scalp    |
//| vote TICK_MOM (60 s, one trade). A new burst must start after the |
//| last one. No signal while a news shock is live (it has its own).  |
//+------------------------------------------------------------------+
void TmUpdate()
{
   if(gTmDir != 0 && TimeCurrent() - gTmT > TM_VALID_SEC) gTmDir = 0;
   if(gShkCnt < 3) return;
   long   ms  = gShkMs[gShkHead];
   double bid = gShkBid[gShkHead], ask = gShkAsk[gShkHead];
   if(bid <= 0.0 || ask <= 0.0) return;
   if(gTmCand != 0) // a burst waits for its hold
   {
      double p = (gTmCand > 0) ? bid : ask;
      if((gTmCand > 0 && p > gTmPeak) || (gTmCand < 0 && p < gTmPeak)) gTmPeak = p;
      double full = MathAbs(gTmPeak - gTmPx0);
      double kept = (gTmCand > 0) ? p - gTmPx0 : gTmPx0 - p;
      if(full <= 0.0 || kept < TM_KEEP_FRAC * full) { gTmCand = 0; gTmSigMs = ms; return; } // faded
      if(ms - gTmCandMs < TM_HOLD_MS) return;
      int d = gTmCand;
      gTmCand  = 0;
      gTmSigMs = ms;
      if(StructDirC(PERIOD_M5) != d || !NewsSpreadOk()) return; // M5 structure must agree
      gTmDir = d; gTmT = TimeCurrent(); gTmSigPx0 = gTmPx0; gTmSigPeak = gTmPeak;
      Print("TICK_MOM ", (d > 0 ? "BUY " : "SELL "), DoubleToString(full, _Digits), " held 2.5s, M5 structure agrees");
      return;
   }
   if(gShkDir != 0) return;
   double a1 = gShkAtr1, a15 = GetAtrM15();
   if(a1 <= 0.0 || a15 <= 0.0) return;
   double thr = MathMax(TM_ATR_M1 * a1, TM_MIN_ATR15 * a15);
   double lo = bid, hi = ask;
   int nn = 0;
   for(int j = 0; j < gShkCnt; j++)
   {
      int ix = (gShkHead - j + SHK_BUF) % SHK_BUF;
      if(ms - gShkMs[ix] > TM_WIN_MS || gShkMs[ix] <= gTmSigMs) break;
      if(gShkBid[ix] < lo) lo = gShkBid[ix];
      if(gShkAsk[ix] > hi) hi = gShkAsk[ix];
      nn++;
   }
   if(nn < 3) return;
   double upMv = bid - lo, dnMv = hi - ask;
   int d = 0;
   double px0 = 0.0;
   if(upMv >= thr && upMv >= dnMv) { d = 1;  px0 = lo; }
   else if(dnMv >= thr)            { d = -1; px0 = hi; }
   if(d == 0) return;
   gTmCand = d; gTmCandMs = ms; gTmPx0 = px0; gTmPeak = (d > 0) ? bid : ask;
}

// the burst still holds (half of it kept) and price has not run far past its peak
bool TmVoteOk()
{
   if(gTmDir == 0 || TimeCurrent() - gTmT > TM_VALID_SEC || !NewsSpreadOk()) return false;
   double a15 = GetAtrM15();
   double px  = (gTmDir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(a15 <= 0.0 || px <= 0.0) return false;
   double full = MathAbs(gTmSigPeak - gTmSigPx0);
   double kept = (gTmDir > 0) ? px - gTmSigPx0 : gTmSigPx0 - px;
   double past = (gTmDir > 0) ? px - gTmSigPeak : gTmSigPeak - px;
   return (full > 0.0 && kept >= 0.5 * full && past <= TM_CHASE_ATR * a15);
}

//+------------------------------------------------------------------+
//| v18.49 STRUCTURE + LOCK CARE (built in, no inputs)                |
//| Structure (indicators only confirm): body close past the last     |
//| swing = BOS, else HH/HL up or LH/LL down, cached per bar.         |
//| Broker relock order: an unwound basket keeps a Buy / Sell Stop    |
//| for its net lots at the relock price on the broker's server.      |
//| Lock peel: a locked pair that closes at net >= 0 is closed (same  |
//| lots both sides, the lock stays even).                            |
//+------------------------------------------------------------------+
int StructDirC(ENUM_TIMEFRAMES tf)
{
   int i = -1;
   if(tf == PERIOD_M5) i = 0;
   else if(tf == PERIOD_M15) i = 1;
   else if(tf == PERIOD_H1) i = 2;
   else if(tf == PERIOD_H4) i = 3;
   else if(tf == PERIOD_D1) i = 4;
   else if(tf == PERIOD_W1) i = 5;
   if(i < 0) return SmcStructDir(tf);
   datetime t = iTime(_Symbol, tf, 0);
   if(t != 0 && t == gStcBar[i]) return gStcDir[i];
   gStcDir[i] = SmcStructDir(tf);
   gStcBar[i] = t;
   return gStcDir[i];
}

// H1 / H4 structure and the big trend, once per H1 candle (before swing entries and DCA)
void UpdateTrendStruct()
{
   datetime t = iTime(_Symbol, PERIOD_H1, 0);
   if(t == 0 || t == gTsBar) return;
   if(iBars(_Symbol, PERIOD_H4) < 90 || iBars(_Symbol, PERIOD_H1) < 90) return; // history still loading
   bool first = (gTsBar == 0);
   gTsBar = t;
   gTsH1 = StructDirC(PERIOD_H1);
   gTsH4 = StructDirC(PERIOD_H4);
   int d1 = StructDirC(PERIOD_D1), w1 = StructDirC(PERIOD_W1), x3 = gMtfEmaDir[8];
   int up = (d1 > 0 ? 1 : 0) + (w1 > 0 ? 1 : 0) + (x3 > 0 ? 1 : 0);
   int dn = (d1 < 0 ? 1 : 0) + (w1 < 0 ? 1 : 0) + (x3 < 0 ? 1 : 0);
   gTsBig = (up >= 2) ? 1 : ((dn >= 2) ? -1 : 0);
   int mid = (gTsH1 != 0 && gTsH1 == gTsH4) ? gTsH1 : 0;
   if(mid != 0 && mid != gTsMid)
   {
      gTsMidT[(mid > 0) ? 1 : 0] = first ? (datetime)1 : TimeCurrent(); // at start: the state, older than any signal
      gTsMid = mid;
      if(!first) Print("H1 + H4 STRUCTURE ", (mid > 0 ? "UP" : "DOWN"), " (big trend ", BiasName(gTsBig), ")");
   }
}

// swing direction allowed by the H1 + H4 structure (0 = they do not agree)
int SwStructDir() { return (gTsH1 != 0 && gTsH1 == gTsH4) ? gTsH1 : 0; }

int RlkIx(ulong magic)
{
   bool sc = false;
   int k = MagicSlot(magic, sc);
   if(k < 0) return 0;
   return (sc ? 0 : SLOT_MAX) + k;
}

int RlkPendCount(ulong magic)
{
   int n = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != magic) continue;
      if(StringFind(OrderGetString(ORDER_COMMENT), RLK_TAG) >= 0) n++;
   }
   return n;
}

void RlkPendDelete(ulong magic)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != magic) continue;
      if(StringFind(OrderGetString(ORDER_COMMENT), RLK_TAG) >= 0) trade.OrderDelete(tk);
   }
}

// keeps the broker relock order in step with the basket's net lots and relock price (called while an
// unwound basket waits with its relock guard and price has not reached the relock price)
void RlkPendSync(const BasketState &st, const BasketInfo &b, double px, int rdir)
{
   if(!IsTerminalTradeAllowed()) return;
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double diff = b.buyLots - b.sellLots;
   int    ldir = (diff > 0.0) ? -1 : 1;
   double need = MathRound(MathAbs(diff) / stepLot) * stepLot;
   double ts   = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts > 0.0) px = MathRound(px / ts) * ts;
   px = NormalizeDouble(px, _Digits);
   double ask  = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double minD = (double)(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) + 1) * _Point;
   bool want = (px > 0.0 && rdir != 0 && ldir == rdir && need >= MathMax(minLot, stepLot) - 1e-9);
   bool room = (rdir > 0) ? (px >= ask + minD) : (px <= bid - minD); // broker stop level
   double have = 0.0;
   bool   match = true;
   int    cnt = 0;
   ENUM_ORDER_TYPE ot = (rdir > 0) ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != st.magic) continue;
      if(StringFind(OrderGetString(ORDER_COMMENT), RLK_TAG) < 0) continue;
      cnt++;
      have += OrderGetDouble(ORDER_VOLUME_CURRENT);
      if((ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE) != ot || MathAbs(OrderGetDouble(ORDER_PRICE_OPEN) - px) > _Point * 0.5) match = false;
   }
   if(want && cnt > 0 && match && MathAbs(have - need) < stepLot * 0.5) return; // in place
   if(!want && cnt == 0) return;
   if(want && !room) return; // price too close to place a new one: keep what is there, the EA guard locks at market
   int ix = RlkIx(st.magic);
   if(TimeCurrent() - gRlkT[ix] < 5) return; // at most one change every 5 s
   gRlkT[ix] = TimeCurrent();
   RlkPendDelete(st.magic);
   if(!want) return;
   long em = SymbolInfoInteger(_Symbol, SYMBOL_EXPIRATION_MODE);
   ENUM_ORDER_TYPE_TIME tt = ((em & SYMBOL_EXPIRATION_GTC) != 0) ? ORDER_TIME_GTC : ORDER_TIME_DAY; // DAY: placed again next day
   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   string cmt = st.tag + "_FREEZE" + RLK_TAG + (rdir > 0 ? "B" : "S"); // a filled relock counts as a lock leg
   double maxOrd = MaxOrdLot(), placed = 0.0;
   for(int part = 0; part < 20 && need - placed >= stepLot * 0.5; part++)
   {
      double chunk = NormalizeLot(MathMin(need - placed, maxOrd), true);
      if(chunk <= 0.0) break;
      bool ok = (rdir > 0) ? trade.BuyStop(chunk, px, _Symbol, 0.0, 0.0, tt, 0, cmt)
                           : trade.SellStop(chunk, px, _Symbol, 0.0, 0.0, tt, 0, cmt);
      uint rc = trade.ResultRetcode();
      if(!ok || (rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE)) break;
      placed += chunk;
   }
   if(placed > 0.0) Print(st.tag, " BROKER RELOCK ORDER ", (rdir > 0 ? "BUY STOP " : "SELL STOP "), DoubleToString(placed, 2), "L @ ", DoubleToString(px, _Digits));
}

// every 2 s: relock orders of baskets that are flat, balanced again, locked or without a relock guard go
void RlkPendCleanup()
{
   if(TimeCurrent() - gRlkCleanT < 2) return;
   gRlkCleanT = TimeCurrent();
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if(StringFind(OrderGetString(ORDER_COMMENT), RLK_TAG) < 0) continue;
      ulong mg = (ulong)OrderGetInteger(ORDER_MAGIC);
      bool  sc = false;
      int   k  = MagicSlot(mg, sc);
      if(k < 0) continue;
      bool   act  = (k == (sc ? gScAct : gSwAct));
      bool   used = act || (sc ? gScPark[k].used : gSwPark[k].used);
      double rl   = act ? (sc ? gScalpFreezeRelockPx : gSwingFreezeRelockPx) : (sc ? gScPark[k].rlPx : gSwPark[k].rlPx);
      bool   frz  = act ? (sc ? gScalpFreezeLocked : gSwingFreezeLocked) : (sc ? gScPark[k].frz : gSwPark[k].frz);
      BasketInfo bi;
      GetBasketInfo(mg, bi);
      bool flat = (bi.totalCount == 0);
      bool bal  = (MathAbs(bi.buyLots - bi.sellLots) < stepLot * 0.5);
      if(!used || flat || bal || frz || rl <= 0.0) trade.OrderDelete(tk);
   }
}

// v18.49 LOCK PEEL: in a locked parked basket, the pair (one buy leg, one sell leg) with the best net per
// lot closes the same lots on both sides when that net is >= 0 after costs. The lock stays even, margin
// frees up, nothing closes at a net loss; the net goes to the bank. (A locked pair's net does not change
// with price, so such pairs are rare: mostly after several hedge / relock rounds.)
bool LockPeelOnce(double stepLot, double minLot, double cush1)
{
   for(int pass = 0; pass < 2; pass++)
   {
      bool sc = (pass == 0);
      int  act = sc ? gScAct : gSwAct;
      for(int k = 0; k < SLOT_MAX; k++)
      {
         if(k == act) continue;
         if(!(sc ? gScPark[k].used : gSwPark[k].used)) continue;
         if(!(sc ? gScPark[k].frz : gSwPark[k].frz)) continue;
         ulong mg = SlotMagic(sc, k);
         ulong  tkB[], tkS[];
         double pB[], pS[], vB[], vS[];
         int nB = 0, nS = 0;
         for(int i = PositionsTotal() - 1; i >= 0; i--)
         {
            ulong tk = PositionGetTicket(i);
            if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
            if((ulong)PositionGetInteger(POSITION_MAGIC) != mg) continue;
            double vol = PositionGetDouble(POSITION_VOLUME);
            if(vol <= 0.0) continue;
            double ppl = (PositionGetDouble(POSITION_PROFIT) + (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP))) / vol;
            if((int)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
            { ArrayResize(tkB, nB + 1); ArrayResize(pB, nB + 1); ArrayResize(vB, nB + 1); tkB[nB] = tk; pB[nB] = ppl; vB[nB] = vol; nB++; }
            else
            { ArrayResize(tkS, nS + 1); ArrayResize(pS, nS + 1); ArrayResize(vS, nS + 1); tkS[nS] = tk; pS[nS] = ppl; vS[nS] = vol; nS++; }
         }
         if(nB == 0 || nS == 0) continue;
         int bi = -1, si = -1;
         double best = 0.0;
         for(int i = 0; i < nB; i++)
            for(int j = 0; j < nS; j++)
            {
               double net = pB[i] + pS[j] - 2.0 * cush1;
               if(net >= 0.0 && (bi < 0 || net > best)) { bi = i; si = j; best = net; }
            }
         if(bi < 0) continue;
         double x = FloorLotToStep(MathMin(MathMin(vB[bi], vS[si]), MaxOrdLot()));
         if(x < vB[bi] - stepLot * 0.5 && vB[bi] - x < minLot) x = FloorLotToStep(vB[bi] - minLot);
         if(x < vS[si] - stepLot * 0.5 && vS[si] - x < minLot) x = FloorLotToStep(vS[si] - minLot);
         if(x < minLot) continue;
         // loser first, then the winner (a missing second half is finished by the pair fix-up)
         bool bLose = (pB[bi] < 0.0);
         ulong  t1 = bLose ? tkB[bi] : tkS[si], t2 = bLose ? tkS[si] : tkB[bi];
         double v1 = bLose ? vB[bi] : vS[si],  v2 = bLose ? vS[si] : vB[bi];
         gSlotPayT = TimeCurrent();
         double q1 = x, r1 = 0.0;
         if(!SafeTrimPositionLot(mg, t1, v1, q1, r1)) return true;
         gSlotPayBank += r1;
         double q2 = q1, r2 = 0.0;
         if(SafeTrimPositionLot(mg, t2, v2, q2, r2))
         {
            gSlotPayBank += r2;
            if(q2 < q1 - stepLot * 0.5) { gPayFixTk = t2; gPayFixMagic = mg; gPayFixLots = q1 - q2; gPayFixTries = 0; }
         }
         else { gPayFixTk = t2; gPayFixMagic = mg; gPayFixLots = q1; gPayFixTries = 0; }
         SaveSlotBankGV();
         gStatusText = "LOCK PEEL " + SlotTag(sc, k) + ": " + DoubleToString(q1, 2) + "L each side closed, net $" + DoubleToString(r1 + r2, 2);
         Print(gStatusText);
         return true;
      }
   }
   return false;
}

void ExecuteScalpEntry()
{
   if(!ScalpOn() || gTradingPaused) return;
   if(!IsTradeExecutionAllowed()) { NoteBlock("TRADING NOT ALLOWED / HALT"); return; }
   if(!IsSpreadAcceptable()) { NoteBlock("SPREAD"); return; }
   if((TimeCurrent() - gLastOrderFailTime) < 10) return;
   if(iBars(_Symbol, PERIOD_M1) < 60) return;

   BasketInfo b;
   GetBasketInfo(gScalp.magic, b);
   bool addMode  = (b.totalCount > 0);                // v18.43 signal add
   bool sigAddOk = addMode && SigAddBasketOk(gScalp, b);
   bool hpAddOk  = addMode && HpAddBasketOk(gScalp, b);  // v18.45 HP signal: add the HP lot to a same-side basket in profit
   bool hpSlotOk = addMode; // v18.45 scan stays on: HP signals are noted (DCA stop, HP trail) and may open in a new slot
   if(addMode && !sigAddOk && !hpAddOk && !hpSlotOk) return;
   if(!addMode && (TimeCurrent() - gScalp.lastCloseTime) < ScalpWaitSec()) return; // v18.43: bias / session wait
   if(InpScalpOnePerM1 && gScalp.lastEntryTime >= iTime(_Symbol, PERIOD_M1, 0)) return; // v18.30, now optional
   if(!InpNoEntryBlocks && gHmmState == HMM_PANIC) { NoteBlock("HMM PANIC"); return; }
   if(FriEntryBlock()) { NoteBlock("FRIDAY GUARD"); return; } // v18.30, v18.44
   if(gDayProfitLocked) { gScalp.statusText = "DAY PROFIT LOCK"; NoteBlock("DAY PROFIT LOCK"); return; } // v18.42

   // v18.42: every setup votes. Any setup can open a trade; the side with more setups wins.
   int    vB = 0, vS = 0;
   string tB = "", tS = "";

   // Priority 0 (v18.33): BRK_BOOM pullback fill
   if(gBbDir != 0 && TimeCurrent() <= gBbExpiry)
   {
      double bq = SymbolInfoDouble(_Symbol, SYMBOL_BID), aq = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(gBbDir > 0 && aq <= gBbEntryPx && bq > gBbLevel)      EngVote(1,  "BRK_BOOM", vB, vS, tB, tS);
      else if(gBbDir < 0 && bq >= gBbEntryPx && aq < gBbLevel) EngVote(-1, "BRK_BOOM", vB, vS, tB, tS);
   }

   // Priority 1: Multi-TF Wick-Range + EMA21 Sniper Confluence
   if(InpUseWickRangeTrend && gWickConsensusDir != 0 && (gWickTfDir[0] == gWickConsensusDir || gWickTfDir[2] == gWickConsensusDir))
      EngVote(gWickConsensusDir, gWickEma21Confl ? "WK_E21" : "WICKTR", vB, vS, tB, tS);

   // Priority 2: EMA21 Near + Clean Structure Bounce (M1 / M3 / M5) aligned with 10-TF Matrix
   if(InpUseEma21Scalp)
   {
      int e1 = CheckEma21StructureBounce(PERIOD_M1);
      int e5 = CheckEma21StructureBounce(PERIOD_M5);
      int sig = (e5 != 0) ? e5 : e1;
      if(sig > 0 && gMtfBullCount >= 6)      EngVote(1,  "EMA21S", vB, vS, tB, tS);
      else if(sig < 0 && gMtfBearCount >= 6) EngVote(-1, "EMA21S", vB, vS, tB, tS);
   }

   // Priority 3: Trend Killer M1 Pullback (EMA9 / EMA21 + RSI)
   if(!gEquityThrottled && gHmmState == HMM_TRENDING) // v18.33: trend only
   {
      double e9  = CalcFastEma(PERIOD_M1, 9, 1);
      double e21 = CalcFastEma(PERIOD_M1, 21, 1);
      double rsi = CalcFastRsi(PERIOD_M1, 14, 1);
      double c1  = iClose(_Symbol, PERIOD_M1, 1), o1 = iOpen(_Symbol, PERIOD_M1, 1);
      // v18.29: M5 must agree and price must not be stretched far from EMA21 (late-trend chase)
      double m5e9  = CalcFastEma(PERIOD_M5, 9, 1);
      double m5e21 = CalcFastEma(PERIOD_M5, 21, 1);
      double atr1  = CalcFastAtr(PERIOD_M1, 14);
      bool   near21 = (atr1 <= 0.0 || MathAbs(c1 - e21) <= atr1 * SCALP_PULL_MAX_ATR);

      if(near21 && m5e9 > m5e21 && e9 > e21 && c1 > e9 && c1 > o1 && rsi >= 48.0 && rsi <= 68.0 && gMtfBullCount >= 6)
         EngVote(1, "TK_PULL", vB, vS, tB, tS);
      else if(near21 && m5e9 < m5e21 && e9 < e21 && c1 < e9 && c1 < o1 && rsi <= 52.0 && rsi >= 32.0 && gMtfBearCount >= 6)
         EngVote(-1, "TK_PULL", vB, vS, tB, tS);
   }

   // Priority 4 (v18.37): follow the strong swing runner / re-enter a trend after a profitable scalp
   int runDir = 0;
   {
      BasketInfo swr;
      GetBasketInfo(gSwing.magic, swr);
      if(gSwingStrong && swr.totalCount > 0 && (swr.buyLots <= 0.0 || swr.sellLots <= 0.0))
         runDir = (swr.buyLots > 0.0) ? 1 : -1;
   }
   if(gScReDir != 0 && TimeCurrent() > gScReExp) gScReDir = 0;
   if(gMissDir != 0 && TimeCurrent() > gMissExp) gMissDir = 0;
   {
      int pd = (runDir != 0) ? runDir : ((gScReDir != 0 && StrongTrendDir() == gScReDir) ? gScReDir : 0);
      if(pd != 0 && MtfInDir(pd) >= 6 && TrendPullbackOk(PERIOD_M1, pd))
         EngVote(pd, (runDir != 0) ? "RUN_PULL" : "RE_TREND", vB, vS, tB, tS);
      // v18.38: with the swing engine off, the missed-move catcher enters as a scalp
      if(!SwingOn() && gMissDir != 0 && gHmmState == HMM_TRENDING &&
         MtfInDir(gMissDir) >= MISS_MIN_MTF && TrendPullbackOk(PERIOD_M1, gMissDir))
         EngVote(gMissDir, "MISS_TR", vB, vS, tB, tS);
   }
   gScSigB = vB; gScSigS = vS; gScSigTime = TimeCurrent();

   // v18.42 SMC pack votes (scan runs on each new M1 bar); swing-class setups join when the swing engine is off
   vB += gSmcScB; vS += gSmcScS;
   if(tB == "") tB = gSmcScTagB;
   if(tS == "") tS = gSmcScTagS;
   if(!SwingOn())
   {
      vB += gSmcSwB; vS += gSmcSwS;
      if(tB == "") tB = gSmcSwTagB;
      if(tS == "") tS = gSmcSwTagS;
      // v18.48 squeeze breakout (swing-class): only when no setup votes the other way (never a conflict)
      if(SqzVoteOk() && ((gSqzDir > 0) ? vS : vB) == 0) EngVote(gSqzDir, "SQZ_BRK", vB, vS, tB, tS);
   }
   // v18.48 news engine: data surprise / confirmed price shock, only when no setup votes the other way
   if(NcVoteOk()  && ((gNcDir  > 0) ? vS : vB) == 0) EngVote(gNcDir,  "NEWS_CAL", vB, vS, tB, tS);
   if(ShkVoteOk() && ((gShkDir > 0) ? vS : vB) == 0) EngVote(gShkDir, "NEWS_SHK", vB, vS, tB, tS);
   // v18.50 scalp fast mode: tick momentum, only when no setup votes the other way
   if(TmVoteOk() && ((gTmDir > 0) ? vS : vB) == 0) EngVote(gTmDir, "TICK_MOM", vB, vS, tB, tS);
   // v18.48 range reversion: only when no other setup votes (never makes a conflict)
   if(vB == 0 && vS == 0 && VrVoteOk()) EngVote(gVrDir, "VWAP_RV", vB, vS, tB, tS);
   if(gImDir > 0 && vB > 0) vB++; else if(gImDir < 0 && vS > 0) vS++; // v18.46 C: intermarket vote
   // v18.43: with a D1/3D/W1 bias, setups against it do not vote (they cannot block a with-bias trade)
   if(ActiveBias() > 0) { vS = 0; tS = ""; } else if(ActiveBias() < 0) { vB = 0; tB = ""; }
   if(gSideMode > 0) { vS = 0; tS = ""; } else if(gSideMode < 0) { vB = 0; tB = ""; } // v18.43 panel side switch
   if(gSideMode != 0 && ActiveBias() == -gSideMode)
   { gScalp.statusText = SideName() + " vs BIAS " + BiasName(ActiveBias()) + ": no entries"; NoteBlock("SIDE vs HTF BIAS"); return; }
   // v18.50 Bollinger confirmation (M5): a setup conflict goes the way the bands expand with price on the band
   int bolC = BolConfirmDir(0);
   if(vB > 0 && vB == vS && bolC != 0) { if(bolC > 0) vB++; else vS++; }

   int dir = 0;
   if(vB > vS) dir = 1;
   else if(vS > vB) dir = -1;
   else if(vB > 0) { if(!addMode) gScalp.statusText = "SETUPS CONFLICT " + IntegerToString(vB) + "/" + IntegerToString(vS); NoteBlock("SETUPS CONFLICT"); return; }
   if(dir == 0) return;
   string tag = (dir > 0) ? tB : tS;
   if(tag == "") return;
   bool bbEntry    = (tag == "BRK_BOOM");
   bool trendEntry = (tag == "RUN_PULL" || tag == "RE_TREND" || tag == "MISS_TR");
   bool smcEntry   = IsSmcTag(tag);
   // High probability: many setups agree (classic + SMC both engines + Bayes)
   int votesIn  = (dir > 0) ? vB : vS;
   int votesOpp = (dir > 0) ? vS : vB;
   int hpCount  = votesIn + (SwingOn() ? ((dir > 0) ? gSmcSwB : gSmcSwS) : 0) + (BayesAgrees(dir) ? 1 : 0);
   int hpOpp    = votesOpp + (SwingOn() ? ((dir > 0) ? gSmcSwS : gSmcSwB) : 0);
   if(ActiveBias() == dir) hpOpp = 0; // v18.43: against-bias setups are ignored
   if(gSideMode == dir) hpOpp = 0;     // v18.43: switched-off side is ignored
   bool hp = (HpOn() && hpCount >= InpHighProbMinSetups && (!InpHighProbNoOpp || hpOpp == 0));
   if(hpCount >= InpHighProbMinSetups && (!InpHighProbNoOpp || hpOpp == 0)) NoteHpSignal(dir); // v18.45 (tightens opposite HP trades)
   // v18.37: while a strong swing runner is open, no scalp against it
   if(!InpNoEntryBlocks && runDir != 0 && dir == -runDir) { gScalp.statusText = "NO SCALP VS SWING RUNNER"; return; }
   if(!BiasAllows(dir)) { gScalp.statusText = "AGAINST HTF BIAS " + BiasName(ActiveBias()); NoteBlock("AGAINST HTF BIAS"); return; } // v18.43
   if(RoomBlocksEntry(dir)) { gScalp.statusText = "ADR " + DoubleToString(gAdrUsedPct, 0) + "% NO CHASE"; NoteBlock("ADR USED / NO CHASE"); return; }
   // v18.30: never open a scalp when the 10-TF trend is already against it
   if(!InpNoEntryBlocks && ((dir > 0 && gMtfBearCount >= SCALP_CUT_FLIP_COUNT) || (dir < 0 && gMtfBullCount >= SCALP_CUT_FLIP_COUNT))) { NoteBlock("SCALP MTF AGAINST"); return; }
   if(MxBlocksEntry(dir)) { gScalp.statusText = "NEWS/MACRO BLOCK"; NoteBlock("NEWS/MACRO"); return; } // v18.28

   // Live Volume, VWAP, Tick Tape & L2 DOM Protection Filters
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(!InpNoEntryBlocks && !bbEntry && !smcEntry && tag != "VWAP_RV" && InpVwapScalpFilter && gSessionVwap > 0.0)
   {
      if(dir > 0 && bid < gSessionVwap) { NoteBlock("SCALP VWAP"); return; }
      if(dir < 0 && ask > gSessionVwap) { NoteBlock("SCALP VWAP"); return; }
   }
   if(!InpNoEntryBlocks && !bbEntry && !smcEntry && InpUseTickTapeFilter && gTickCount >= 20)
   {
      if(dir > 0 && gTapeBuyPct < 42.0) { NoteBlock("SCALP TAPE"); return; }
      if(dir < 0 && gTapeBuyPct > 58.0) { NoteBlock("SCALP TAPE"); return; }
   }
   if(!InpNoEntryBlocks && gDomAvailable)
   {
      if(dir > 0 && gDomWallDir < 0) { NoteBlock("SCALP DOM WALL"); return; }
      if(dir < 0 && gDomWallDir > 0) { NoteBlock("SCALP DOM WALL"); return; }
   }
   if(!InpNoEntryBlocks && !bbEntry && !trendEntry && !smcEntry && gCurrentRvol < gEffMinRvol * 0.85) { NoteBlock("SCALP LOW RVOL"); return; }

   // v18.27 Order flow filters (only when REAL data is fresh)
   if(!InpNoEntryBlocks && !bbEntry && gOfRealTime > 0 && TimeCurrent() - gOfRealTime < 30)
   {
      if(dir > 0 && gOfRealBuyPct < 40.0) { NoteBlock("SCALP FLOW"); return; }   // sellers hitting bids hard
      if(dir < 0 && gOfRealBuyPct > 60.0) { NoteBlock("SCALP FLOW"); return; }   // buyers lifting offers hard
   }
   double atrOf = GetAtrM15();
   if(!InpNoEntryBlocks && atrOf > 0.0 && TimeCurrent() - gOfBookTime < 30)
   {
      if(dir > 0 && gOfAskWallPx > 0.0 && gOfAskWallPx - ask < atrOf * 0.30) { NoteBlock("SCALP BOOK WALL"); return; } // big sell wall just above
      if(dir < 0 && gOfBidWallPx > 0.0 && bid - gOfBidWallPx < atrOf * 0.30) { NoteBlock("SCALP BOOK WALL"); return; } // big buy wall just below
   }

   if(MaxDDStop()) { if(!addMode) gScalp.statusText = "NO NEW TRADE: " + StopTxt(); NoteBlock("SCALP MAX DD"); return; } // v18.55
   if(addMode) // v18.43 signal add: same side only, base lot (no 5x)
   {
      bool oneSd = (b.buyLots <= 0.0 || b.sellLots <= 0.0);
      if(oneSd && dir == ((b.buyLots > 0.0) ? 1 : -1))
      {
         if(hp && hpAddOk && SendHpAdd(gScalp, b, dir, tag, HpLot(), hpCount)) { if(tag == "TICK_MOM") gTmDir = 0; return; } // v18.45, v18.47 fixed HP lot
         if(sigAddOk) { if(SendSignalAdd(gScalp, b, dir, tag, ScaleLot(CalcBaseLot(true), LrnLotFactor(tag, dir) * SesLotMult() * EqgLotMult())) && tag == "TICK_MOM") gTmDir = 0; return; }
      }
      // v18.45: HP signal against the basket, or with a losing / hedged basket -> park it (full management
      // goes on), the HP trade opens in a new slot. A same-side HP basket is left alone (no 5x stacking).
      if(!hp || !HpNewSlotOk(gScalp, b, dir)) return;
      ENUM_ORDER_TYPE nType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(!SideAllowed(dir)) { NoteBlock("SIDE OFF (" + SideName() + ")"); return; }
      if(!HasEnoughMargin(nType, HpLot())) { NoteBlock("SCALP HP NEW SLOT: MARGIN"); return; }
      if(!SlotParkNow(true, "HP " + (dir > 0 ? "BUY" : "SELL") + " signal")) { NoteBlock("SCALP HP: NO FREE SLOT"); return; }
      GetBasketInfo(gScalp.magic, b);
      addMode = false; // the fresh HP entry below goes into the new slot
   }
   double baseLot = CalcBaseLot(true);
   double lot = hp ? HpLot() : ScaleLot(baseLot, LrnLotFactor(tag, dir) * SesLotMult() * EqgLotMult()); // v18.42, v18.43, v18.47 fixed HP lot
   // v18.29: skip the scalp when the spread alone would eat too much of the profit target
   double spreadCost = (ask - bid) * MoneyPerPriceUnit(baseLot);
   if(SCALP_SPREAD_MAX_SHARE > 0.0 && spreadCost > ArmUsd(false, baseLot) * SCALP_SPREAD_MAX_SHARE) // v18.43: 0 = off
   {
      gScalp.statusText = "SPREAD WIDE $" + DoubleToString(spreadCost, 2);
      NoteBlock("SCALP SPREAD COST");
      return;
   }
   ENUM_ORDER_TYPE oType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(oType, lot) || !CanAddExposure(gScalp.magic, lot))
   {
      // v18.42: high-probability lot does not fit the caps -> fall back to the base lot
      if(hp && lot > baseLot && HasEnoughMargin(oType, baseLot) && CanAddExposure(gScalp.magic, baseLot)) { lot = baseLot; hp = false; }
      else { NoteBlock("SCALP LOT/MARGIN CAP"); return; }
   }
   gHpText = (hp ? "HIGH PROB " + DoubleToString(lot, 2) + "L P" + HpProbText(true) + " " : "") + tag + " " + IntegerToString(hpCount) + " setups";

   if(!SideAllowed(dir)) { NoteBlock("SIDE OFF (" + SideName() + ")"); return; } // v18.43 panel
   trade.SetExpertMagicNumber(gScalp.magic);
   SetAutoFilling(_Symbol);
   string cmt = "SCALP_" + tag + (dir > 0 ? "_B" : "_S") + (hp ? "_HP" : "");
   double pbRest = 0.0;
   if(hp) lot = HpPbSplit(lot, pbRest); // v18.46 B: 60% now, 40% on the pullback
   double gotLot = SendSplitMarket(dir, lot, cmt); // v18.44: big lot -> several orders
   bool ok = (gotLot > 0.0);
   if(ok) lot = gotLot;
   if(ok)
   {
      gBasketCacheValid    = false;
      gScalp.entryTag      = tag;
      if(tag == "SQZ_BRK") gSqzDir = 0; else if(tag == "VWAP_RV") gVrDir = 0; else if(tag == "TICK_MOM") gTmDir = 0; // v18.48, v18.50: one trade per signal
      MarkTagEntry(tag); // v18.39
      gScHp = hp;
      gScRcv = false; // v18.46
      if(hp && pbRest > 0.0) HpPbArm(true, dir, pbRest); else HpPbClear(0); // v18.46 B
      LrnMarkEntry(true, tag, dir); // v18.42
      SmcOnEntry(tag);
      gScalp.lastEntryTime = TimeCurrent();
      gScalp.statusText    = (hp ? "OPEN HP " : "OPEN ") + tag + " (" + IntegerToString(hpCount) + ")";
      if(hp) EaNotify("HIGH PROB SCALP " + cmt + " " + DoubleToString(lot, 2) + "L" + (pbRest > 0.0 ? " +" + DoubleToString(pbRest, 2) + "L on pullback" : "") +
                      " (" + IntegerToString(hpCount) + " setups, P" + HpProbText(true) + ")"); // v18.43, v18.46
      gScalpBrkLevel = bbEntry ? gBbLevel : 0.0; // v18.33
      gScalpBrkDir   = bbEntry ? gBbDir : 0;
      if(bbEntry) BbClear();
      if(tag == "RE_TREND") gScReDir = 0; // v18.37
      if(tag == "MISS_TR")  gMissDir = 0; // v18.38
      gStatusText          = "[SCALP] " + cmt + " " + DoubleToString(lot, 2) + "L";
      ReconstructZoneState(gScalp);
      SaveCoreStateGV();
      DrawSignalArrow(tag, dir, (dir > 0) ? ask : bid);
   }
   else gLastOrderFailTime = TimeCurrent();
}

void ExecuteSwingEntry()
{
   if(!SwingOn() || gTradingPaused) return;
   if(!IsTradeExecutionAllowed()) { NoteBlock("TRADING NOT ALLOWED / HALT"); return; }
   if(!IsSpreadAcceptable()) { NoteBlock("SPREAD"); return; }
   if((TimeCurrent() - gLastOrderFailTime) < 10) return;

   BasketInfo b;
   GetBasketInfo(gSwing.magic, b);
   bool addMode  = (b.totalCount > 0);                // v18.43 signal add
   bool sigAddOk = addMode && SigAddBasketOk(gSwing, b);
   bool hpAddOk  = addMode && HpAddBasketOk(gSwing, b);  // v18.45 HP signal: add the HP lot to a same-side basket in profit
   bool hpSlotOk = addMode; // v18.45 scan stays on: HP signals are noted (DCA stop, HP trail) and may open in a new slot
   if(addMode && !sigAddOk && !hpAddOk && !hpSlotOk) return;
   if(!addMode && InpSwingWaitSec > 0 && (TimeCurrent() - gSwing.lastCloseTime) < InpSwingWaitSec) return; // v18.43: 0 = no wait
   if(InpSwingOnePerM15 && gSwing.lastEntryTime >= iTime(_Symbol, PERIOD_M15, 0)) return;     // v18.30, now optional
   if(!InpNoEntryBlocks && gHmmState == HMM_PANIC) { NoteBlock("HMM PANIC"); return; }
   if(FriEntryBlock()) { NoteBlock("FRIDAY GUARD"); return; } // v18.30, v18.44

   if(gDayProfitLocked) { gSwing.statusText = "DAY PROFIT LOCK"; NoteBlock("DAY PROFIT LOCK"); return; } // v18.42

   // v18.42: every swing setup votes (trend re-entry, catcher, Bayes, SMC swing-class)
   int    vB = 0, vS = 0;
   string tB = "", tS = "";
   // v18.37: trend re-entry after a profitable swing, then the missed-move catcher
   if(gSwReDir != 0 && TimeCurrent() > gSwReExp) gSwReDir = 0;
   if(gMissDir != 0 && TimeCurrent() > gMissExp) gMissDir = 0;
   if(gSwReDir != 0 && StrongTrendDir() == gSwReDir && TrendPullbackOk(PERIOD_M5, gSwReDir))
      EngVote(gSwReDir, "RE_TREND", vB, vS, tB, tS);
   if(gMissDir != 0 && gHmmState == HMM_TRENDING && MtfInDir(gMissDir) >= MISS_MIN_MTF && TrendPullbackOk(PERIOD_M5, gMissDir))
      EngVote(gMissDir, "MISS_TR", vB, vS, tB, tS);
   string bTag = "";
   int bDir = EvaluateBayesianSwing(bTag);
   if(bDir != 0) EngVote(bDir, bTag, vB, vS, tB, tS);
   vB += gSmcSwB; vS += gSmcSwS;
   if(tB == "") tB = gSmcSwTagB;
   if(tS == "") tS = gSmcSwTagS;
   if(!ScalpOn())
   {
      vB += gSmcScB; vS += gSmcScS;
      if(tB == "") tB = gSmcScTagB;
      if(tS == "") tS = gSmcScTagS;
   }
   // v18.48 squeeze breakout: votes only when no setup votes the other way (never makes a conflict)
   if(SqzVoteOk() && ((gSqzDir > 0) ? vS : vB) == 0) EngVote(gSqzDir, "SQZ_BRK", vB, vS, tB, tS);
   // v18.48 news engine: data surprise / confirmed price shock, only when no setup votes the other way
   if(NcVoteOk()  && ((gNcDir  > 0) ? vS : vB) == 0) EngVote(gNcDir,  "NEWS_CAL", vB, vS, tB, tS);
   if(ShkVoteOk() && ((gShkDir > 0) ? vS : vB) == 0) EngVote(gShkDir, "NEWS_SHK", vB, vS, tB, tS);
   if(!ScalpOn() && vB == 0 && vS == 0 && VrVoteOk()) EngVote(gVrDir, "VWAP_RV", vB, vS, tB, tS); // v18.48 (scalp engine off)
   if(gImDir > 0 && vB > 0) vB++; else if(gImDir < 0 && vS > 0) vS++; // v18.46 C: intermarket vote
   if(ActiveBias() > 0) { vS = 0; tS = ""; } else if(ActiveBias() < 0) { vB = 0; tB = ""; } // v18.43
   if(gSideMode > 0) { vS = 0; tS = ""; } else if(gSideMode < 0) { vB = 0; tB = ""; } // v18.43 panel side switch
   if(gSideMode != 0 && ActiveBias() == -gSideMode)
   { gSwing.statusText = SideName() + " vs BIAS " + BiasName(ActiveBias()) + ": no entries"; NoteBlock("SIDE vs HTF BIAS"); return; }
   // v18.50 Bollinger confirmation (M15): a setup conflict goes the way the bands expand with price on the band
   int bolC = BolConfirmDir(1);
   if(vB > 0 && vB == vS && bolC != 0) { if(bolC > 0) vB++; else vS++; }

   int dir = 0;
   if(vB > vS) dir = 1;
   else if(vS > vB) dir = -1;
   else if(vB > 0) { if(!addMode) gSwing.statusText = "SETUPS CONFLICT " + IntegerToString(vB) + "/" + IntegerToString(vS); NoteBlock("SETUPS CONFLICT"); return; }
   if(dir == 0)
   {
      if(MathMax(gLastBayesBuy, gLastBayesSell) >= InpSwingBayesThreshold - 0.10) NoteBlock("SWING SCORE LOW");
      return;
   }
   string tag = (dir > 0) ? tB : tS;
   if(tag == "") return;
   // High probability: swing votes + scalp-class SMC + fresh classic scalp signals (same direction)
   bool scFresh = (TimeCurrent() - gScSigTime < 120);
   int votesIn = (dir > 0) ? vB : vS;
   int hpCount = votesIn + (ScalpOn() ? ((dir > 0) ? gSmcScB : gSmcScS) : 0) + (scFresh ? ((dir > 0) ? gScSigB : gScSigS) : 0);
   int hpOpp   = ((dir > 0) ? vS : vB) + (ScalpOn() ? ((dir > 0) ? gSmcScS : gSmcScB) : 0) + (scFresh ? ((dir > 0) ? gScSigS : gScSigB) : 0);
   if(ActiveBias() == dir) hpOpp = 0; // v18.43: against-bias setups are ignored
   if(gSideMode == dir) hpOpp = 0;     // v18.43: switched-off side is ignored
   bool hp = (HpOn() && hpCount >= InpHighProbMinSetups && (!InpHighProbNoOpp || hpOpp == 0));
   if(hpCount >= InpHighProbMinSetups && (!InpHighProbNoOpp || hpOpp == 0)) NoteHpSignal(dir); // v18.45 (tightens opposite HP trades)
   if(!BiasAllows(dir)) { gSwing.statusText = "AGAINST HTF BIAS " + BiasName(ActiveBias()); NoteBlock("SWING AGAINST HTF BIAS"); return; } // v18.43
   if(!H1H4Ok(dir)) { gSwing.statusText = "WAIT H1+H4 " + (dir > 0 ? "BUY" : "SELL"); NoteBlock("SWING H1/H4 NOT ALIGNED"); return; }
   // v18.49: swing trades only with the H1 + H4 structure (the panel BUY ONLY / SELL ONLY choice wins)
   // and only at an H1 candle close (first minutes of the new H1 candle, one order per candle)
   if(gSideMode == 0 && SwStructDir() != dir)
   { gSwing.statusText = "WAIT H1+H4 STRUCTURE " + (dir > 0 ? "BUY" : "SELL"); NoteBlock("SWING H1/H4 STRUCTURE"); return; }
   datetime h1Bar = iTime(_Symbol, PERIOD_H1, 0);
   if(h1Bar == 0 || gSwH1Done == h1Bar || TimeCurrent() - h1Bar > SW_H1_WIN_SEC)
   { gSwing.statusText = "WAIT H1 CLOSE " + (dir > 0 ? "BUY" : "SELL"); NoteBlock("SWING WAIT H1 CLOSE"); return; }
   if(RoomBlocksEntry(dir)) { gSwing.statusText = "ADR " + DoubleToString(gAdrUsedPct, 0) + "% NO CHASE"; NoteBlock("ADR USED / NO CHASE"); return; }
   if(MxBlocksEntry(dir)) { gSwing.statusText = "NEWS/MACRO BLOCK"; NoteBlock("NEWS/MACRO"); return; } // v18.28

   if(MaxDDStop()) { if(!addMode) gSwing.statusText = "NO NEW TRADE: " + StopTxt(); NoteBlock("SWING MAX DD"); return; } // v18.55
   if(addMode) // v18.43 signal add: same side only, base lot (no 5x)
   {
      bool oneSd = (b.buyLots <= 0.0 || b.sellLots <= 0.0);
      if(oneSd && dir == ((b.buyLots > 0.0) ? 1 : -1))
      {
         if(hp && hpAddOk && SendHpAdd(gSwing, b, dir, tag, HpLot(), hpCount)) { gSwH1Done = h1Bar; return; } // v18.45, v18.47 fixed HP lot
         if(sigAddOk) { if(SendSignalAdd(gSwing, b, dir, tag, ScaleLot(CalcBaseLot(false), LrnLotFactor(tag, dir) * EqgLotMult()))) gSwH1Done = h1Bar; return; }
      }
      // v18.45: HP signal against the basket, or with a losing / hedged basket -> park it (full management
      // goes on), the HP trade opens in a new slot. A same-side HP basket is left alone (no 5x stacking).
      if(!hp || !HpNewSlotOk(gSwing, b, dir)) return;
      ENUM_ORDER_TYPE nType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(!SideAllowed(dir)) { NoteBlock("SIDE OFF (" + SideName() + ")"); return; }
      if(!HasEnoughMargin(nType, HpLot())) { NoteBlock("SWING HP NEW SLOT: MARGIN"); return; }
      if(!SlotParkNow(false, "HP " + (dir > 0 ? "BUY" : "SELL") + " signal")) { NoteBlock("SWING HP: NO FREE SLOT"); return; }
      GetBasketInfo(gSwing.magic, b);
      addMode = false; // the fresh HP entry below goes into the new slot
   }
   double baseLot = CalcBaseLot(false);
   double lot = hp ? HpLot() : ScaleLot(baseLot, LrnLotFactor(tag, dir) * EqgLotMult()); // v18.42, v18.43, v18.47 fixed HP lot
   ENUM_ORDER_TYPE oType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(oType, lot) || !CanAddExposure(gSwing.magic, lot))
   {
      if(hp && lot > baseLot && HasEnoughMargin(oType, baseLot) && CanAddExposure(gSwing.magic, baseLot)) { lot = baseLot; hp = false; }
      else { NoteBlock("SWING LOT/MARGIN CAP"); return; }
   }
   gHpText = (hp ? "HIGH PROB " + DoubleToString(lot, 2) + "L P" + HpProbText(false) + " " : "") + tag + " " + IntegerToString(hpCount) + " setups";

   if(!SideAllowed(dir)) { NoteBlock("SIDE OFF (" + SideName() + ")"); return; } // v18.43 panel
   trade.SetExpertMagicNumber(gSwing.magic);
   SetAutoFilling(_Symbol);
   string cmt = "SWING_" + tag + (dir > 0 ? "_B" : "_S") + (hp ? "_HP" : "");
   double pbRest = 0.0;
   if(hp) lot = HpPbSplit(lot, pbRest); // v18.46 B: 60% now, 40% on the pullback
   double gotLot = SendSplitMarket(dir, lot, cmt); // v18.44: big lot -> several orders
   bool ok = (gotLot > 0.0);
   if(ok) lot = gotLot;
   if(ok)
   {
      gBasketCacheValid    = false;
      gSwing.entryTag      = tag;
      gSwH1Done            = h1Bar; // v18.49: one swing order per H1 candle
      if(tag == "SQZ_BRK") gSqzDir = 0; else if(tag == "VWAP_RV") gVrDir = 0; else if(tag == "TICK_MOM") gTmDir = 0; // v18.48, v18.50: one trade per signal
      MarkTagEntry(tag); // v18.39
      gSwHp = hp;
      gSwRcv = false; // v18.46
      if(hp && pbRest > 0.0) HpPbArm(false, dir, pbRest); else HpPbClear(1); // v18.46 B
      LrnMarkEntry(false, tag, dir); // v18.42
      SmcOnEntry(tag);
      gSwing.lastEntryTime = TimeCurrent();
      // v18.38: trend re-entry / catcher do not refresh the Bayes score -> judge them on HMM + MTF only
      double bScore = (tag == "RE_TREND" || tag == "MISS_TR") ? 0.0 : ((dir > 0) ? gLastBayesBuy : gLastBayesSell);
      int    mtfIn  = (dir > 0) ? gMtfBullCount : gMtfBearCount;
      gSwingStrong  = hp || (bScore >= SW_STRONG_BAYES) || (gHmmState == HMM_TRENDING && mtfIn >= SW_STRONG_MTF); // v18.34, v18.42: high prob = runner
      gSwingPeakPx  = 0.0;
      if(tag == "RE_TREND") gSwReDir = 0; // v18.37
      if(tag == "MISS_TR")  gMissDir = 0;
      gSwing.statusText    = (gSwingStrong ? "OPEN STRONG " : "OPEN ") + tag;
      if(hp) EaNotify("HIGH PROB SWING " + cmt + " " + DoubleToString(lot, 2) + "L" + (pbRest > 0.0 ? " +" + DoubleToString(pbRest, 2) + "L on pullback" : "") +
                      " (" + IntegerToString(hpCount) + " setups, P" + HpProbText(false) + ")"); // v18.43, v18.46
      gStatusText          = "[SWING] " + cmt + " " + DoubleToString(lot, 2) + "L";
      ReconstructZoneState(gSwing);
      SaveCoreStateGV();
      double px = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      DrawSignalArrow("SWG_" + tag, dir, px);
   }
   else gLastOrderFailTime = TimeCurrent();
}

//+------------------------------------------------------------------+
//| DAILY RISK GUARD, EQUITY THROTTLE & FRIDAY WEEKEND GUARD         |
//+------------------------------------------------------------------+
void HaltLockBasket(BasketState &st)
{
   if(!LockAllowed(st.magic) || IsBasketFreezeLocked(st)) return; // v18.57: with a Fixed SL the SL is the exit
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   if(b.totalCount == 0 || b.netPL >= 0.0) return;
   ExecuteEmergencyFreezeLock(st, b, "DD HALT");
}

// v18.43: deposits, withdrawals and credit booked since the day-start equity was taken.
// They are not trading profit, so the day profit lock and the daily DD must not count them.
double DayNonTradeFlow()
{
   if(gDayStartTime <= 0) return gDayDepSeen;
   if(!HistorySelect(gDayStartTime, TimeCurrent() + 86400)) return gDayDepSeen;
   double sum = 0.0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      long ty = HistoryDealGetInteger(d, DEAL_TYPE);
      if(ty != DEAL_TYPE_BALANCE && ty != DEAL_TYPE_CREDIT && ty != DEAL_TYPE_BONUS) continue;
      if((datetime)HistoryDealGetInteger(d, DEAL_TIME) < gDayStartTime) continue;
      sum += HistoryDealGetDouble(d, DEAL_PROFIT);
   }
   return sum;
}

// Scans when balance/credit changes (and once a minute); moves the day-start base by the new flow.
void SyncDayDeposits(double eq)
{
   if(MQLInfoInteger(MQL_TESTER) != 0) return;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE) + AccountInfoDouble(ACCOUNT_CREDIT);
   datetime now = TimeCurrent();
   if(MathAbs(bal - gDepLastBal) < 0.005 && now - gDepLastScan < 60) return;
   gDepLastBal  = bal;
   gDepLastScan = now;
   double flow  = DayNonTradeFlow();
   double delta = flow - gDayDepSeen;
   if(MathAbs(delta) < 0.005) return;
   gDayDepSeen     = flow;
   gDayStartEquity = MathMax(0.0, gDayStartEquity + delta);
   if(delta < 0.0 && gPeakEquity > 0.0) gPeakEquity = MathMax(eq, gPeakEquity + delta); // withdrawal is not a drawdown
   SaveCoreStateGV();
   PrintFormat("Deposit/withdrawal %+.2f not counted as profit: day-start equity now %.2f", delta, gDayStartEquity);
}

void ManageAccountGuards()
{
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   int todayKey = dt.year * 10000 + dt.mon * 100 + dt.day;

   if(todayKey != gLastDayKey)
   {
      gLastDayKey   = todayKey;
      gDayStartEquity = eq;
      gDayStartTime   = TimeCurrent(); // v18.43
      gDayDepSeen     = 0.0;
      gDailyHalted  = false;
      gDayProfitLocked = false; // v18.42
      if(InpPeakDDResetDaily) gPeakEquity = eq; // v18.24 FIX4
      SaveCoreStateGV();
   }
   if(gDayStartEquity <= 0.0) { gDayStartEquity = eq; gDayStartTime = TimeCurrent(); gDayDepSeen = 0.0; }
   if(gDayStartTime <= 0) { gDayStartTime = TimeCurrent(); gDayDepSeen = 0.0; }
   SyncDayDeposits(eq); // v18.43: before the peak update, so a withdrawal is not counted twice
   if(eq > gPeakEquity) { gPeakEquity = eq; SaveCoreStateGV(); }
   // v18.43: lock off (0) or a different lock % than the one that set it -> the old lock goes at once
   if(gDayProfitLocked && (InpDailyProfitLockPct <= 0.0 || MathAbs(gDayLockPct - InpDailyProfitLockPct) > 1e-6))
   {
      gDayProfitLocked = false;
      gDayLockPct = 0.0;
      gStatusText = "DAY PROFIT LOCK CLEARED (input changed)";
      SaveCoreStateGV();
   }

   double dailyDD = (gDayStartEquity > 0.0) ? ((gDayStartEquity - eq) / gDayStartEquity) * 100.0 : 0.0;
   double peakDD  = (gPeakEquity > 0.0) ? ((gPeakEquity - eq) / gPeakEquity) * 100.0 : 0.0;
   // v18.42 day profit lock: target reached -> no new entries today (open trades keep trailing, nothing is closed)
   if(InpDailyProfitLockPct > 0.0 && !gDayProfitLocked && gDayStartEquity > 0.0 &&
      (eq - gDayStartEquity) / gDayStartEquity * 100.0 >= InpDailyProfitLockPct)
   {
      gDayProfitLocked = true;
      gDayLockPct = InpDailyProfitLockPct; // v18.43
      gStatusText = "DAY PROFIT LOCK: +" + DoubleToString(InpDailyProfitLockPct, 1) + "% reached, no new entries today";
      EaNotify(gStatusText); // v18.43
      SaveCoreStateGV();
   }
   gEquityThrottled = (InpUseEquityThrottle && peakDD >= InpThrottleDDPct);
   if(gDailyHalted && InpMaxDailyDDPct <= 0.0 && InpMaxPeakDDPct <= 0.0) // v18.44: halt off -> an old saved halt goes
   { gDailyHalted = false; gStatusText = "HALT CLEARED (DD halt off)"; SaveCoreStateGV(); }

   if((InpMaxDailyDDPct > 0.0 && dailyDD >= InpMaxDailyDDPct) ||
      (InpMaxPeakDDPct > 0.0 && peakDD >= InpMaxPeakDDPct))
   {
      if(!gDailyHalted)
      {
         gDailyHalted = true;
         gStatusText = "HALTED: Risk DD limit reached";
         EaNotify((InpFixedSL > 0.0 ? "HALT: daily loss limit reached, no new trades today (open trades keep their SL)" : "HALT: daily loss limit reached, losing baskets lock 1:1 (nothing closed in loss)")); // v18.43
         SaveCoreStateGV();
      }
   }

   // Keep retrying liquidation on every tick until both baskets are flat.
   // v18.31: DD halt never closes in loss. New entries and DCA stop; losing baskets are
   // 1:1 freeze-locked so the drawdown cannot grow. Profit exits keep working.
   if(gDailyHalted)
   {
      HaltLockBasket(gScalp);
      HaltLockBasket(gSwing);
   }

   // Friday Weekend Close Guard (Gold/FX only; crypto is not session-limited)
   if(InpFridayProfitClose && IsFridayGuardWindow()) // v18.35: optional
   {
      BasketInfo sc, sw;
      GetBasketInfo(gScalp.magic, sc);
      GetBasketInfo(gSwing.magic, sw);
      if(sc.totalCount > 0 && sc.netPL > 0.50) CloseBasketSafe(gScalp, "FRIDAY PROFIT LOCK");
      if(sw.totalCount > 0 && sw.netPL > 0.50) CloseBasketSafe(gSwing, "FRIDAY PROFIT LOCK");
   }
}

//+------------------------------------------------------------------+
//| ON-CHART QUANT HUD & ONE-CLICK CONTROL BUTTONS                   |
//+------------------------------------------------------------------+
void CreateRect(string name, int x, int y, int w, int h, color bg, color border)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, border);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

// v18.54: pixels per character (Consolas = every character the same width)
double LblCharW(int fontSize)
{
   static double cw[33];
   int f = MathMax(1, MathMin(32, fontSize));
   if(cw[f] <= 0.0)
   {
      uint tw = 0, th = 0;
      string probe = "00000000000000000000000000000000000000000000000000";
      if(TextSetFont("Consolas", -10 * f, FW_NORMAL) && TextGetSize(probe, tw, th) && tw > 0) cw[f] = (double)tw / 50.0;
      else return 0.75 * f; // not measured yet: try again next time
   }
   return cw[f];
}

void PutLabel(string name, int x, int y, string text, color clr, int fontSize)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0,  name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetString(0,  name, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

// v18.54: MT5 keeps 63 characters per label; the rest of a longer text goes into a second label beside it
void CreateLabel(string name, int x, int y, string text, color clr, int fontSize = 8)
{
   double cw = LblCharW(fontSize);
   int    n  = StringLen(text);
   gPanRight = MathMax(gPanRight, x + (int)MathCeil(cw * MathMin(n, 126)) + 8);
   PutLabel(name, x, y, StringSubstr(text, 0, 63), clr, fontSize);
   if(n > 63) PutLabel(name + "~", x + (int)MathRound(cw * 63.0), y, StringSubstr(text, 63, 63), clr, fontSize);
   else if(ObjectFind(0, name + "~") >= 0) ObjectDelete(0, name + "~");
}

void CreateButton(string name, int x, int y, int w, int h, string text, color bg, color txtClr)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0,  name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, txtClr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetString(0,  name, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

// panel width in steps of 40 px, so it does not twitch with every digit
int PanSteps(int need, int least) { return (need <= least) ? least : least + 40 * (int)MathCeil((need - least) / 40.0); }

void UpdatePanel(bool force = false)
{
   if(!InpShowHUD) return;
   if(!force && (TimeCurrent() - gLastUiUpdate) < 1) return;
   gLastUiUpdate = TimeCurrent();

   BasketInfo sc, sw;
   GetBasketInfo(gScalp.magic, sc);
   GetBasketInfo(gSwing.magic, sw);

   int x = 12, y = 18, w = 445, h = 498; // v18.51: + 4 lines, v18.54: + 1 line
   static int panW = 445;                // v18.54: as wide as the longest line was a second ago
   CreateRect(gPrefix + "BG", x, y, panW, h, C'16,20,28', C'55,80,120');
   gPanRight = x + w;

   string advTag = (gSwingFreezeLocked || gScalpFreezeLocked)
                   ? " | [1:1 LOCKED]"
                   : (" | RBank:$" + DoubleToString(gScalpRescueBank, 1));
   CreateLabel(gPrefix + "HDR", x + 10, y + 8,
               "V.1.1 DUAL QUANT [" + gAssetProfile + "] | " + _Symbol + " | SIDE: " + SideName() + advTag, C'90,195,255', 9); // side always shown

   string hmmStr = (gHmmState == HMM_TRENDING) ? "TREND" : (gHmmState == HMM_PANIC ? "PANIC" : "RANGE");
   CreateLabel(gPrefix + "L1", x + 10, y + 28,
               (InpTradeMode == TM_SCALP_ONLY ? "[SCALP ONLY] " : (InpTradeMode == TM_SWING_ONLY ? "[SWING ONLY] " : "")) +
               "Sess:" + gCurrentSession + " | HMM:" + hmmStr + " | Spd:" + IntegerToString((int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD)) +
               " | Throttle:" + (gEquityThrottled ? "ON(50%)" : "OFF"), clrWhiteSmoke, 8);

   CreateLabel(gPrefix + "L2", x + 10, y + 46,
               "MTF EMA21(10-TF): Bull " + IntegerToString(gMtfBullCount) + " / Bear " + IntegerToString(gMtfBearCount) +
               " | WickTrend:" + (gWickConsensusDir > 0 ? "BULL" : (gWickConsensusDir < 0 ? "BEAR" : "FLAT")) +
               (gWickEma21Confl ? "[E21!]" : ""), C'130,235,175', 8);

   CreateLabel(gPrefix + "L3", x + 10, y + 64,
               "Vol Buy/Sell:" + DoubleToString(gBuyVolPct, 0) + "%/" + DoubleToString(gSellVolPct, 0) +
               "% | Tape:" + DoubleToString(gTapeBuyPct, 0) + "% | RVOL:" + DoubleToString(gCurrentRvol, 2) +
               " | CMF:" + DoubleToString(gCmf20, 2), C'255,215,120', 8);

   string domStr = gDomAvailable ? ("Imb " + DoubleToString(gDomImbalance * 100.0, 0) + "%") : "NO L2";
   CreateLabel(gPrefix + "L4", x + 10, y + 82,
               "sPOC:" + DoubleToString(gSessionPoc, _Digits) + " | nPOC:" + DoubleToString(gPrevDayNpoc, _Digits) +
               " | DOM:" + domStr +
               (gSqzDir != 0 ? (" | SQZ:" + (gSqzDir > 0 ? "B" : "S")) : "") +              // v18.48
               (gVrDir  != 0 ? (" | VWAP-RV:" + (gVrDir > 0 ? "B" : "S")) : "") +
               (gVolStepMult > 1.0 + 1e-9 ? (" | DCA step x" + DoubleToString(gVolStepMult, 2)) : "") +
               (NcLiveDir() != 0 ? (" | NEWS:" + (gNcDir > 0 ? "B" : "S")) : "") +
               (gShkDir != 0 ? (" | SHOCK:" + (gShkDir > 0 ? "UP" : "DN") + (gShkConf ? "" : "?")) : "") +
               (gTmDir != 0 ? (" | TICK:" + (gTmDir > 0 ? "B" : "S")) : ""), C'150,210,255', 8); // v18.50

   CreateLabel(gPrefix + "L5", x + 10, y + 100,
               "Bayes B/S:" + DoubleToString(gLastBayesBuy, 2) + "/" + DoubleToString(gLastBayesSell, 2) +
               " | MC:" + DoubleToString(gMcWinProbBuy * 100.0, 0) + "% | BB M5:" + BolTxt(0) + " M15:" + BolTxt(1) +
               " win S/N/E " + BolWinTxt(0) + "/" + BolWinTxt(1) + "/" + BolWinTxt(2) + "% | Top:" + gTopSetupText, clrSilver, 8); // v18.50

   CreateLabel(gPrefix + "L6", x + 10, y + 120,
               "SCALP [" + IntegerToString(sc.totalCount) + "]: P/L $" + DoubleToString(sc.netPL, 2) +
               " | B:" + DoubleToString(sc.buyLots, 2) + " S:" + DoubleToString(sc.sellLots, 2) + " | " + gScalp.statusText,
               (sc.netPL >= 0.0) ? clrLime : clrSalmon, 8);

   CreateLabel(gPrefix + "L7", x + 10, y + 138,
               "SWING [" + IntegerToString(sw.totalCount) + "]: P/L $" + DoubleToString(sw.netPL, 2) +
               " | B:" + DoubleToString(sw.buyLots, 2) + " S:" + DoubleToString(sw.sellLots, 2) + " | " + gSwing.statusText,
               (sw.netPL >= 0.0) ? clrLime : clrSalmon, 8);

   CreateLabel(gPrefix + "L8", x + 10, y + 158,
               "Harvested:+$" + DoubleToString(gHarvestNetBank, 2) + SlotSummary() + " | Status: " + gStatusText, C'200,220,245', 8);

   // v18.27 Order flow lines
   bool realFlow = (gOfRealTime > 0 && TimeCurrent() - gOfRealTime < 30);
   string flowTxt = realFlow
      ? ("FLOW[BINANCE] 2m D:" + DoubleToString(gOfRealDelta, 2) + " Buy:" + DoubleToString(gOfRealBuyPct, 0) + "%")
      : ("FLOW[TICKS] 2m D:" + DoubleToString(gOfDelta2m, 0) + " Buy:" + DoubleToString(gOfBuyPct2m, 0) + "%");
   CreateLabel(gPrefix + "L9", x + 10, y + 176,
               flowTxt + " | DayD:" + DoubleToString(gOfDayDelta, 0) + " | tPOC:" + DoubleToString(gOfPoc, _Digits),
               C'120,220,255', 8);
   CreateLabel(gPrefix + "L10", x + 10, y + 194,
               "LIQ BSL:" + (gOfNearBSL > 0.0 ? DoubleToString(gOfNearBSL, _Digits) : "-") +
               " SSL:" + (gOfNearSSL > 0.0 ? DoubleToString(gOfNearSSL, _Digits) : "-") +
               " | BOOK[" + gOfBookSrc + "] AskWall:" + (gOfAskWallPx > 0.0 ? DoubleToString(gOfAskWallPx, _Digits) : "-") +
               " BidWall:" + (gOfBidWallPx > 0.0 ? DoubleToString(gOfBidWallPx, _Digits) : "-"),
               C'255,190,120', 8);

   // v18.37 trend capture line
   string reTxt = (gSwReDir != 0 ? (" SW-RE:" + (gSwReDir > 0 ? "B" : "S")) : "") +
                  (gScReDir != 0 ? (" SC-RE:" + (gScReDir > 0 ? "B" : "S")) : "");
   bool catchArmed = (gMissDir != 0 && TimeCurrent() < gMissExp); // v18.38: live, not stale
   CreateLabel(gPrefix + "L11", x + 10, y + 212, gMissText + (catchArmed ? " | CATCHER ON" : "") + reTxt, C'255,150,150', 8);

   // v18.42 SMC pack + learning lines
   string h1s = (gSmcH1Dir > 0) ? "BULL" : ((gSmcH1Dir < 0) ? "BEAR" : "FLAT");
   string m15s = (gSmcM15Dir > 0) ? "BULL" : ((gSmcM15Dir < 0) ? "BEAR" : "FLAT");
   CreateLabel(gPrefix + "L12", x + 10, y + 230,
               "SMC H1:" + h1s + " M15:" + m15s + " | Rev B" + IntegerToString(gSmcScoreB) + "/4 S" + IntegerToString(gSmcScoreS) +
               "/4 | B[" + gSmcListB + "] S[" + gSmcListS + "]", C'200,160,255', 8);
   CreateLabel(gPrefix + "L13", x + 10, y + 248,
               "HP>=" + IntegerToString(InpHighProbMinSetups) + " " + DoubleToString(HpLot(), 2) + "L" +
               " P" + HpProbText(true) + "/" + HpProbText(false) + " +" + IntegerToString(InpHighProbLegs) + "L" +
               " | Trail SC " + DoubleToString(LrnTrailRetracePct(true), 0) + "% SW " + DoubleToString(LrnTrailRetracePct(false), 0) +
               "% TR " + DoubleToString(TrendTrailPct(), 0) + "%" +
               (gDayProfitLocked ? " | DAY LOCK" : "") + " | " + gHpText, C'180,230,200', 8);

   // v18.43 bias / trend room / guards
   CreateLabel(gPrefix + "L14", x + 10, y + 266,
               "BIAS D1:" + DirCh(gBiasD1) + " 3D:" + DirCh(gBias3D) + " W1:" + DirCh(gBiasW1) + " -> " +
               (InpUseHtfBias ? BiasName(gHtfBias) : "OFF") + " | STRUCT H1:" + DirCh(gTsH1) + " H4:" + DirCh(gTsH4) + " BIG:" + DirCh(gTsBig) +
               " | ADR " + DoubleToString(gAdrUsedPct, 0) + "% | Room B " + RoomTxt(gRoomB) + " S " + RoomTxt(gRoomS) + " ATR",
               C'255,225,150', 8);
   int ses = SesStrength();
   CreateLabel(gPrefix + "L15", x + 10, y + 284,
               "LIQ " + (gLiqB > 0.0 ? DoubleToString(gLiqB, _Digits) + " " + gLiqNameB : "-") +
               " / " + (gLiqS > 0.0 ? DoubleToString(gLiqS, _Digits) + " " + gLiqNameS : "-") +
               " | " + (ses > 0 ? "PRIME" : (ses < 0 ? "ASIA" : "NORM")) + (EqgActive() ? " | EQG" : "") +
               " | PPL $" + DoubleToString(gPplBooked, 0) + " | " + ImText(), C'170,210,255', 8); // v18.46 C

   // v18.51 third engine + learning tags
   CreateLabel(gPrefix + "L16", x + 10, y + 302, FstPanel1(), gFastOn ? C'255,235,120' : clrGray, 8);
   CreateLabel(gPrefix + "L17", x + 10, y + 320, FstPanel2(), C'255,235,120', 8);
   CreateLabel(gPrefix + "L18", x + 10, y + 338, "TAG% ALL:" + LxPct(LX_ALL) + " " + LxPanelTxt(0, 6), C'160,230,220', 8);
   CreateLabel(gPrefix + "L19", x + 10, y + 356, "TAG% " + LxPanelTxt(7, LX_EMA - 1), C'160,230,220', 8);
   CreateLabel(gPrefix + "L20", x + 10, y + 374, "TAG% " + LxEmaTxt(), C'160,230,220', 8); // v18.54
   CreateLabel(gPrefix + "L21", x + 10, y + 392, RiskPanelTxt(), (gRnProb > 0.30) ? C'255,130,110' : C'255,225,150', 8); // v18.57
   panW = PanSteps(gPanRight - x, w);
   ObjectSetInteger(0, gPrefix + "BG", OBJPROP_XSIZE, panW);

   // One-Click Live Control Buttons
   CreateButton(gPrefix + "BTN_PAUSE", x + 10,  y + 414, 135, 32,
                gTradingPaused ? "RESUME ENTRIES" : "PAUSE ENTRIES",
                gTradingPaused ? C'40,140,70' : C'170,120,25', clrWhite);
   CreateButton(gPrefix + "BTN_CLOSE", x + 155, y + 414, 135, 32,
                "CLOSE ALL", C'185,45,45', clrWhite);
   CreateButton(gPrefix + "BTN_RESET", x + 300, y + 414, 135, 32,
                "RESET HALT", gDailyHalted ? C'60,90,170' : C'60,65,80', clrWhite);
   // v18.43 side switch: new trades only on the chosen side (open baskets keep DCA / hedge / lock)
   CreateButton(gPrefix + "BTN_BUYONLY",  x + 10,  y + 454, 102, 32, (gSideMode > 0)  ? "[ON] BUY ONLY"  : "BUY ONLY",
                (gSideMode > 0)  ? C'30,150,80' : C'60,65,80', clrWhite);
   CreateButton(gPrefix + "BTN_SELLONLY", x + 118, y + 454, 102, 32, (gSideMode < 0)  ? "[ON] SELL ONLY" : "SELL ONLY",
                (gSideMode < 0)  ? C'190,60,60' : C'60,65,80', clrWhite);
   CreateButton(gPrefix + "BTN_BOTH",     x + 226, y + 454, 102, 32, (gSideMode == 0) ? "[ON] BOTH"      : "BOTH",
                (gSideMode == 0) ? C'60,110,190' : C'60,65,80', clrWhite);
   CreateButton(gPrefix + "BTN_FAST",     x + 334, y + 454, 101, 32, gFastOn ? "[ON] FAST" : "FAST OFF", // v18.51
                gFastOn ? C'170,130,20' : C'60,65,80', clrWhite);
}


void ReconcilePersistedBasketState(BasketState &st)
{
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   if(b.totalCount == 0)
   {
      if(IsBasketFreezeLocked(st) || GetBasketRelockPrice(st) > 0.0)
         SetBasketFreezeLock(st, false, 0.0, 0);
      return;
   }
   if(IsBasketFreezeLocked(st))
   {
      double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      if(stepLot <= 0.0) stepLot = 0.01;
      if(MathAbs(b.buyLots - b.sellLots) > stepLot * 0.51)
      {
         SetBasketFreezeLock(st, false, 0.0, 0);
         st.statusText = "RESTART RECONCILE: FREEZE FLAG CLEARED; NET EXPOSURE ACTIVE";
      }
   }
}

//+------------------------------------------------------------------+
//| v18.27 ORDER FLOW SUITE                                          |
//|  - Footprint (bid x ask volume per price row, delta, POC,        |
//|    diagonal imbalances) on the last OF_FP_BARS chart bars        |
//|  - Session volume profile built from ticks (POC / VAH / VAL)     |
//|  - Liquidity heatmap from a REAL order book: Binance (crypto) or |
//|    broker DOM when the broker sends one. Persistence = Bookmap   |
//|    style: a level that stays in the book glows longer.           |
//|  - Big-trade bubbles + real buy/sell delta from Binance trades   |
//|  - Estimated liquidity (all symbols, gold too): unswept swing    |
//|    highs/lows, equal highs/lows, PDH/PDL, Asian H/L, round       |
//|    numbers = where stop orders usually sit (BSL above, SSL below)|
//| Data honesty: XAUUSD CFD has no exchange volume or book at most  |
//| brokers, so gold footprint/delta use broker ticks (tick rule:    |
//| up-tick = buy, down-tick = sell, volume = tick count).           |
//+------------------------------------------------------------------+

//--- tick helpers ---
double OfTickVol(const MqlTick &tk)
{
   if(tk.volume_real > 0.0) return tk.volume_real;
   if(tk.volume > 0) return (double)tk.volume;
   return 1.0;
}

// +1 buy aggressor, -1 sell aggressor, 0 unknown.
// Exchange flags first; otherwise tick rule on the mid price.
int OfTickSide(const MqlTick &tk, double &prevMid, int &lastSide)
{
   bool fb = ((tk.flags & TICK_FLAG_BUY)  == TICK_FLAG_BUY);
   bool fs = ((tk.flags & TICK_FLAG_SELL) == TICK_FLAG_SELL);
   if(fb && !fs) { lastSide = 1;  return 1; }
   if(fs && !fb) { lastSide = -1; return -1; }
   double mid = (tk.bid > 0.0 && tk.ask > 0.0) ? (tk.bid + tk.ask) * 0.5 : tk.last;
   if(mid <= 0.0) return lastSide;
   if(prevMid > 0.0)
   {
      if(mid > prevMid)      lastSide = 1;
      else if(mid < prevMid) lastSide = -1;
   }
   prevMid = mid;
   return lastSide;
}

string OfFmtVol(double v)
{
   if(v >= 10000.0) return DoubleToString(v / 1000.0, 0) + "k";
   if(v >= 1000.0)  return DoubleToString(v / 1000.0, 1) + "k";
   if(v >= 10.0 || MathAbs(v - MathRound(v)) < 1e-6) return DoubleToString(v, 0);
   return DoubleToString(v, 2);
}

color OfBlend(color c1, color c2, double t)
{
   if(t < 0.0) t = 0.0;
   if(t > 1.0) t = 1.0;
   int r1 = (int)(c1 & 0xFF), g1 = (int)((c1 >> 8) & 0xFF), b1 = (int)((c1 >> 16) & 0xFF);
   int r2 = (int)(c2 & 0xFF), g2 = (int)((c2 >> 8) & 0xFF), b2 = (int)((c2 >> 16) & 0xFF);
   int r = (int)MathRound(r1 + (r2 - r1) * t);
   int g = (int)MathRound(g1 + (g2 - g1) * t);
   int b = (int)MathRound(b1 + (b2 - b1) * t);
   return (color)(r | (g << 8) | (b << 16));
}

void OfRect(string nm, datetime t1, double p1, datetime t2, double p2, color clr, bool fill)
{
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   else { ObjectMove(0, nm, 0, t1, p1); ObjectMove(0, nm, 1, t2, p2); }
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_FILL, fill);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
}

void OfText(string nm, datetime t, double p, string txt, color clr, int fs, ENUM_ANCHOR_POINT anc)
{
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TEXT, 0, t, p);
   else ObjectMove(0, nm, 0, t, p);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetString(0, nm, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, anc);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
}

double OfTickSize()
{
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   return (ts > 0.0) ? ts : _Point;
}

//+------------------------------------------------------------------+
//| 1) FOOTPRINT                                                     |
//+------------------------------------------------------------------+
void OfDrawFootprint()
{
   string pre = gPrefix + "OFF_";
   ObjectsDeleteAll(0, pre);
   ENUM_TIMEFRAMES tf = (ENUM_TIMEFRAMES)Period();
   int ps = PeriodSeconds(tf);
   int bars = MathMin(OF_FP_BARS, iBars(_Symbol, tf) - 1);
   if(ps <= 0 || bars <= 0) return;

   double baseRow = MathMax(OfTickSize(), GetAtrM15() * 0.08);
   for(int sh = bars - 1; sh >= 0; sh--)
   {
      datetime t0 = iTime(_Symbol, tf, sh);
      double hi = iHigh(_Symbol, tf, sh), lo = iLow(_Symbol, tf, sh);
      if(t0 <= 0 || hi <= lo) continue;

      double row = baseRow;
      int rows = (int)MathFloor((hi - lo) / row) + 1;
      if(rows > OF_FP_ROWS_MAX) { rows = OF_FP_ROWS_MAX; row = (hi - lo) / (double)(rows - 1); }
      if(row <= 0.0 || rows <= 0) continue;

      MqlTick tk[];
      int n = CopyTicksRange(_Symbol, tk, COPY_TICKS_ALL, (ulong)t0 * 1000, (ulong)(t0 + ps) * 1000 - 1);
      if(n <= 0) continue;

      double buyV[], sellV[];
      ArrayResize(buyV, rows);
      ArrayResize(sellV, rows);
      ArrayInitialize(buyV, 0.0);
      ArrayInitialize(sellV, 0.0);
      double prevMid = 0.0, bTot = 0.0, sTot = 0.0;
      int lastSide = 0;
      for(int i = 0; i < n; i++)
      {
         int side = OfTickSide(tk[i], prevMid, lastSide);
         if(side == 0) continue;
         double px = (tk[i].bid > 0.0) ? tk[i].bid : tk[i].last;
         if(px <= 0.0) continue;
         int r = (int)MathFloor((px - lo) / row);
         if(r < 0) r = 0;
         if(r >= rows) r = rows - 1;
         double v = OfTickVol(tk[i]);
         if(side > 0) { buyV[r] += v; bTot += v; }
         else         { sellV[r] += v; sTot += v; }
      }
      if(bTot + sTot <= 0.0) continue;

      int poc = 0;
      double best = -1.0;
      for(int r = 0; r < rows; r++)
         if(buyV[r] + sellV[r] > best) { best = buyV[r] + sellV[r]; poc = r; }

      string bn = pre + IntegerToString((long)t0) + "_";
      for(int r = 0; r < rows; r++)
      {
         if(buyV[r] + sellV[r] <= 0.0) continue;
         double price = lo + (r + 0.5) * row;
         color clr = C'175,175,175';
         // Diagonal imbalance: ask (buy) at row r vs bid (sell) one row lower, and vice versa.
         if(r > 0 && buyV[r] >= OF_IMBAL_RATIO * MathMax(sellV[r - 1], 1.0)) clr = C'60,220,120';
         if(r < rows - 1 && sellV[r] >= OF_IMBAL_RATIO * MathMax(buyV[r + 1], 1.0)) clr = C'255,90,90';
         OfText(bn + "R" + IntegerToString(r), t0, price, OfFmtVol(sellV[r]) + " x " + OfFmtVol(buyV[r]), clr, 7, ANCHOR_CENTER);
      }
      double pocLo = lo + poc * row, pocHi = pocLo + row;
      OfRect(bn + "POC", t0 - ps / 2, pocLo, t0 + ps / 2, pocHi, clrGold, false);

      double d = bTot - sTot;
      string dTxt = "D " + (d >= 0.0 ? "+" : "-") + OfFmtVol(MathAbs(d));
      OfText(bn + "D", t0, lo - row * 0.8, dTxt, (d >= 0.0) ? C'60,220,120' : C'255,90,90', 7, ANCHOR_CENTER);
   }
}

//+------------------------------------------------------------------+
//| 2) SESSION VOLUME PROFILE FROM TICKS + 2-MIN DELTA               |
//+------------------------------------------------------------------+
void OfUpdateProfile()
{
   datetime ds = iTime(_Symbol, PERIOD_D1, 0);
   if(ds <= 0) return;
   if(ds != gOfDayStart)
   {
      gOfDayStart = ds;
      ArrayInitialize(gOfPBuy, 0.0);
      ArrayInitialize(gOfPSell, 0.0);
      double atrH1 = CalcFastAtr(PERIOD_H1, 14);
      gOfBin  = MathMax(OfTickSize(), (atrH1 > 0.0) ? atrH1 * 0.05 : 100.0 * _Point);
      gOfBase = iOpen(_Symbol, PERIOD_D1, 0) - (OF_PB / 2) * gOfBin;
      gOfLastMsc = 0;
      gOfPrevMid = 0.0;
      gOfLastSide = 0;
      gOfDayDelta = 0.0;
      gOfProfileReady = false;
   }
   if(gOfBin <= 0.0) return;

   ulong fromMs = (gOfLastMsc > 0) ? gOfLastMsc + 1 : (ulong)gOfDayStart * 1000;
   ulong toMs   = (ulong)TimeCurrent() * 1000 + 999;
   MqlTick tk[];
   int n = CopyTicksRange(_Symbol, tk, COPY_TICKS_ALL, fromMs, toMs);
   for(int i = 0; i < n; i++)
   {
      int side = OfTickSide(tk[i], gOfPrevMid, gOfLastSide);
      if(side == 0) continue;
      double px = (tk[i].bid > 0.0) ? tk[i].bid : tk[i].last;
      if(px <= 0.0) continue;
      int idx = (int)MathFloor((px - gOfBase) / gOfBin);
      if(idx < 0 || idx >= OF_PB) continue;
      double v = OfTickVol(tk[i]);
      if(side > 0) gOfPBuy[idx] += v; else gOfPSell[idx] += v;
      gOfDayDelta += side * v;
   }
   if(n > 0) gOfLastMsc = (ulong)tk[n - 1].time_msc;

   // POC / 70% value area
   int lo = -1, hi = -1, poc = -1;
   double tot = 0.0, best = -1.0;
   for(int i = 0; i < OF_PB; i++)
   {
      double v = gOfPBuy[i] + gOfPSell[i];
      if(v <= 0.0) continue;
      if(lo < 0) lo = i;
      hi = i;
      tot += v;
      if(v > best) { best = v; poc = i; }
   }
   if(poc >= 0 && tot > 0.0)
   {
      double acc = gOfPBuy[poc] + gOfPSell[poc];
      int up = poc, dn = poc;
      while(acc < tot * 0.70 && (up < hi || dn > lo))
      {
         double vUp = (up < hi) ? gOfPBuy[up + 1] + gOfPSell[up + 1] : -1.0;
         double vDn = (dn > lo) ? gOfPBuy[dn - 1] + gOfPSell[dn - 1] : -1.0;
         if(vUp >= vDn && up < hi) { up++; acc += gOfPBuy[up] + gOfPSell[up]; }
         else if(dn > lo)          { dn--; acc += gOfPBuy[dn] + gOfPSell[dn]; }
         else break;
      }
      gOfPoc = gOfBase + (poc + 0.5) * gOfBin;
      gOfVah = gOfBase + (up + 1.0) * gOfBin;
      gOfVal = gOfBase + dn * gOfBin;
      gOfProfileReady = true;
      // Tick profile replaces the bar-based approximation used by the swing score.
      gSessionPoc = gOfPoc;
      gSessionVah = gOfVah;
      gSessionVal = gOfVal;
      OfDrawProfile(lo, hi, poc, dn, up);
   }

   // 2-minute delta from broker ticks (used when no exchange trade feed)
   MqlTick t2[];
   int m = CopyTicksRange(_Symbol, t2, COPY_TICKS_ALL, (ulong)(TimeCurrent() - 120) * 1000, toMs);
   double pm = 0.0, b2 = 0.0, s2 = 0.0;
   int ls = 0;
   for(int i = 0; i < m; i++)
   {
      int side = OfTickSide(t2[i], pm, ls);
      double v = OfTickVol(t2[i]);
      if(side > 0) b2 += v; else if(side < 0) s2 += v;
   }
   gOfDelta2m  = b2 - s2;
   gOfBuyPct2m = (b2 + s2 > 0.0) ? b2 * 100.0 / (b2 + s2) : 50.0;
}

void OfDrawProfile(int lo, int hi, int poc, int vaDn, int vaUp)
{
   string pre = gPrefix + "OFP_";
   ObjectsDeleteAll(0, pre);
   int span = hi - lo + 1;
   if(span <= 0) return;
   int grp = (int)MathCeil((double)span / (double)OF_PROFILE_BINS);
   if(grp < 1) grp = 1;

   double maxV = 0.0;
   for(int s = lo; s <= hi; s += grp)
   {
      double v = 0.0;
      for(int k = s; k < s + grp && k <= hi; k++) v += gOfPBuy[k] + gOfPSell[k];
      if(v > maxV) maxV = v;
   }
   if(maxV <= 0.0) return;

   datetime x0 = gOfDayStart;
   long width = (long)(TimeCurrent() - gOfDayStart);
   if(width < 3600) width = 3600;
   for(int s = lo; s <= hi; s += grp)
   {
      double vb = 0.0, vs = 0.0;
      bool hasPoc = false, inVa = false;
      for(int k = s; k < s + grp && k <= hi; k++)
      {
         vb += gOfPBuy[k]; vs += gOfPSell[k];
         if(k == poc) hasPoc = true;
         if(k >= vaDn && k <= vaUp) inVa = true;
      }
      double v = vb + vs;
      if(v <= 0.0) continue;
      datetime x1 = x0 + (int)MathMax(60.0, (v / maxV) * (double)width * 0.35);
      color c;
      if(hasPoc)      c = C'150,125,20';
      else if(inVa)   c = (vb >= vs) ? C'25,85,55'  : C'95,35,40';
      else            c = (vb >= vs) ? C'20,45,35'  : C'50,25,30';
      double pLo = gOfBase + s * gOfBin;
      double pHi = gOfBase + MathMin(s + grp, hi + 1) * gOfBin;
      OfRect(pre + IntegerToString(s), x0, pLo, x1, pHi, c, true);
   }
   DrawHorizontalLine("sPOC", gOfPoc, clrAqua,  STYLE_DOT, "Session POC (ticks)");
   DrawHorizontalLine("sVAH", gOfVah, clrGray,  STYLE_DOT, "Session VAH (ticks)");
   DrawHorizontalLine("sVAL", gOfVal, clrGray,  STYLE_DOT, "Session VAL (ticks)");
}

//+------------------------------------------------------------------+
//| 3) REAL ORDER BOOK HEATMAP (Binance crypto / broker DOM)         |
//+------------------------------------------------------------------+
string OfBinanceSymbol()
{
   string s = _Symbol;
   StringToUpper(s);
   if(StringFind(s, "BTC") >= 0) return "BTCUSDT";
   if(StringFind(s, "ETH") >= 0) return "ETHUSDT";
   if(StringFind(s, "SOL") >= 0) return "SOLUSDT";
   if(StringFind(s, "XRP") >= 0) return "XRPUSDT";
   return "";
}

bool OfHttpGet(string path, string &out)
{
   string hosts[2];
   hosts[0] = OF_HOST1;
   hosts[1] = OF_HOST2;
   for(int k = 0; k < 2; k++)
   {
      int h = (gOfHostIdx + k) % 2;
      char data[], res[];
      string rh;
      ResetLastError();
      int code = WebRequest("GET", hosts[h] + path, "", 3000, data, res, rh);
      if(code == 200)
      {
         gOfHostIdx = h;
         out = CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8);
         return true;
      }
      if(!gOfWebWarned)
      {
         gOfWebWarned = true;
         Print("ORDER FLOW: WebRequest to ", hosts[h], " failed (code ", code, ", err ", GetLastError(),
               "). Add https://data-api.binance.vision and https://api.binance.com in Tools > Options > Expert Advisors > Allow WebRequest.");
      }
   }
   return false;
}

// Parses ["price","qty"] pairs after "key":[
int OfParseLevels(const string &js, string key, double &px[], double &qty[])
{
   ArrayResize(px, 0);
   ArrayResize(qty, 0);
   int k = StringFind(js, "\"" + key + "\":[");
   if(k < 0) return 0;
   int pos = k + StringLen(key) + 4;
   if(StringGetCharacter(js, pos) == ']') return 0;
   int end = StringFind(js, "]]", pos);
   if(end < 0) end = StringLen(js);
   int n = 0;
   while(pos < end)
   {
      int a = StringFind(js, "[\"", pos);
      if(a < 0 || a > end) break;
      int b = StringFind(js, "\",\"", a);
      if(b < 0) break;
      int c = StringFind(js, "\"", b + 3);
      if(c < 0) break;
      ArrayResize(px, n + 1, 1024);
      ArrayResize(qty, n + 1, 1024);
      px[n]  = StringToDouble(StringSubstr(js, a + 2, b - a - 2));
      qty[n] = StringToDouble(StringSubstr(js, b + 3, c - b - 3));
      n++;
      pos = c + 1;
   }
   return n;
}

string OfJsonStr(const string &o, string k)
{
   int i = StringFind(o, "\"" + k + "\":\"");
   if(i < 0) return "";
   i += StringLen(k) + 4;
   int j = StringFind(o, "\"", i);
   return (j < 0) ? "" : StringSubstr(o, i, j - i);
}

string OfJsonRaw(const string &o, string k)
{
   int i = StringFind(o, "\"" + k + "\":");
   if(i < 0) return "";
   i += StringLen(k) + 3;
   int j = i, len = StringLen(o);
   while(j < len)
   {
      ushort ch = StringGetCharacter(o, j);
      if(ch == ',' || ch == '}') break;
      j++;
   }
   return StringSubstr(o, i, j - i);
}

// Feeds one book snapshot (prices already in broker terms) into the persistent heat list.
void OfFeedBook(const double &px[], const double &qty[], const int &side[], int n)
{
   double atr = GetAtrM15();
   double bucket = MathMax(OfTickSize(), (atr > 0.0) ? atr * 0.10 : 50.0 * _Point);
   double mid = (SymbolInfoDouble(_Symbol, SYMBOL_BID) + SymbolInfoDouble(_Symbol, SYMBOL_ASK)) * 0.5;
   double range = (atr > 0.0) ? atr * 3.0 : 0.0;

   for(int j = 0; j < gOfHeatN; j++) gOfHeat[j].qty = 0.0;
   for(int i = 0; i < n; i++)
   {
      if(qty[i] <= 0.0 || px[i] <= 0.0) continue;
      if(range > 0.0 && MathAbs(px[i] - mid) > range) continue;
      double bp = MathRound(px[i] / bucket) * bucket;
      int f = -1;
      for(int j = 0; j < gOfHeatN; j++)
         if(MathAbs(gOfHeat[j].price - bp) < bucket * 0.5 && gOfHeat[j].side == side[i]) { f = j; break; }
      if(f < 0)
      {
         ArrayResize(gOfHeat, gOfHeatN + 1, 64);
         f = gOfHeatN++;
         gOfHeat[f].price = bp;
         gOfHeat[f].qty   = 0.0;
         gOfHeat[f].heat  = 0.0;
         gOfHeat[f].since = TimeCurrent();
         gOfHeat[f].side  = side[i];
      }
      gOfHeat[f].qty += qty[i];
   }

   double maxH = 0.0;
   for(int j = 0; j < gOfHeatN; j++)
   {
      if(gOfHeat[j].heat <= 0.0) gOfHeat[j].heat = gOfHeat[j].qty;
      else gOfHeat[j].heat = gOfHeat[j].heat * 0.70 + gOfHeat[j].qty * 0.30;
      if(gOfHeat[j].heat > maxH) maxH = gOfHeat[j].heat;
   }
   // Drop faded levels
   int w = 0;
   for(int j = 0; j < gOfHeatN; j++)
   {
      if(maxH > 0.0 && gOfHeat[j].heat < maxH * 0.02) continue;
      if(range > 0.0 && MathAbs(gOfHeat[j].price - mid) > range * 1.5) continue;
      gOfHeat[w++] = gOfHeat[j];
   }
   gOfHeatN = w;
   ArrayResize(gOfHeat, gOfHeatN, 64);
   gOfHeatBucket = bucket;
   gOfBookTime = TimeCurrent();
}

bool OfFetchBinanceBook()
{
   string js;
   if(!OfHttpGet("/api/v3/depth?symbol=" + gOfBnSym + "&limit=5000", js)) return false;
   double bpx[], bq[], apx[], aq[];
   int nb = OfParseLevels(js, "bids", bpx, bq);
   int na = OfParseLevels(js, "asks", apx, aq);
   if(nb <= 0 || na <= 0) return false;
   double bnMid = (bpx[0] + apx[0]) * 0.5;
   double brMid = (SymbolInfoDouble(_Symbol, SYMBOL_BID) + SymbolInfoDouble(_Symbol, SYMBOL_ASK)) * 0.5;
   if(bnMid <= 0.0 || brMid <= 0.0) return false;
   gOfBnOffset = brMid - bnMid; // broker vs exchange basis

   double px[], q[];
   int sd[];
   int n = nb + na;
   ArrayResize(px, n); ArrayResize(q, n); ArrayResize(sd, n);
   for(int i = 0; i < nb; i++) { px[i] = bpx[i] + gOfBnOffset; q[i] = bq[i]; sd[i] = 1; }
   for(int i = 0; i < na; i++) { px[nb + i] = apx[i] + gOfBnOffset; q[nb + i] = aq[i]; sd[nb + i] = -1; }
   OfFeedBook(px, q, sd, n);
   gOfBookSrc = "BINANCE";
   return true;
}

bool OfFetchBrokerBook()
{
   if(!gDomSubscribed) return false;
   MqlBookInfo book[];
   if(!MarketBookGet(_Symbol, book)) return false;
   int n = ArraySize(book);
   if(n < 2) return false;
   double px[], q[];
   int sd[];
   ArrayResize(px, n); ArrayResize(q, n); ArrayResize(sd, n);
   int m = 0;
   for(int i = 0; i < n; i++)
   {
      double v = (book[i].volume_real > 0.0) ? book[i].volume_real : (double)book[i].volume;
      int s = 0;
      if(book[i].type == BOOK_TYPE_BUY || book[i].type == BOOK_TYPE_BUY_MARKET) s = 1;
      else if(book[i].type == BOOK_TYPE_SELL || book[i].type == BOOK_TYPE_SELL_MARKET) s = -1;
      if(s == 0 || v <= 0.0) continue;
      px[m] = book[i].price; q[m] = v; sd[m] = s; m++;
   }
   if(m < 2) return false;
   OfFeedBook(px, q, sd, m);
   gOfBookSrc = "BROKER DOM";
   return true;
}

bool OfFetchBinanceTrades()
{
   string js;
   if(!OfHttpGet("/api/v3/aggTrades?symbol=" + gOfBnSym + "&limit=1000", js)) return false;
   int pos = 0;
   long maxT = 0;
   int cnt = 0;
   double sumQ = 0.0;
   // first pass: newest time + average size
   while(true)
   {
      int a = StringFind(js, "{\"a\":", pos);
      if(a < 0) break;
      int e = StringFind(js, "}", a);
      if(e < 0) break;
      string o = StringSubstr(js, a, e - a + 1);
      long T = StringToInteger(OfJsonRaw(o, "T"));
      if(T > maxT) maxT = T;
      sumQ += StringToDouble(OfJsonStr(o, "q"));
      cnt++;
      pos = e + 1;
   }
   if(cnt == 0 || maxT == 0) return false;
   double avgQ = sumQ / cnt;
   long srvOff = (long)MathRound((double)(TimeCurrent() - TimeGMT()) / 900.0) * 900;

   double b = 0.0, s = 0.0;
   pos = 0;
   while(true)
   {
      int a = StringFind(js, "{\"a\":", pos);
      if(a < 0) break;
      int e = StringFind(js, "}", a);
      if(e < 0) break;
      string o = StringSubstr(js, a, e - a + 1);
      pos = e + 1;
      long   id = StringToInteger(OfJsonRaw(o, "a"));
      double p  = StringToDouble(OfJsonStr(o, "p"));
      double q  = StringToDouble(OfJsonStr(o, "q"));
      long   T  = StringToInteger(OfJsonRaw(o, "T"));
      bool sellAggr = (StringFind(o, "\"m\":true") >= 0); // buyer is maker -> seller hit the bid
      if(T >= maxT - 120000) { if(sellAggr) s += q; else b += q; }

      // Big-trade bubbles (Bookmap style)
      if(id > gOfLastAggId && avgQ > 0.0 && q >= avgQ * OF_BIG_TRADE_X)
      {
         ArrayResize(gOfBub, gOfBubN + 1, 16);
         gOfBub[gOfBubN].t    = (datetime)(T / 1000 + srvOff);
         gOfBub[gOfBubN].px   = p + gOfBnOffset;
         gOfBub[gOfBubN].q    = q;
         gOfBub[gOfBubN].side = sellAggr ? -1 : 1;
         gOfBubN++;
      }
      if(id > gOfMaxIdSeen) gOfMaxIdSeen = id;
   }
   gOfLastAggId = gOfMaxIdSeen;
   // keep the newest OF_BUBBLES_MAX
   if(gOfBubN > OF_BUBBLES_MAX)
   {
      int drop = gOfBubN - OF_BUBBLES_MAX;
      for(int i = 0; i < OF_BUBBLES_MAX; i++) gOfBub[i] = gOfBub[i + drop];
      gOfBubN = OF_BUBBLES_MAX;
      ArrayResize(gOfBub, gOfBubN, 16);
   }
   gOfRealDelta  = b - s;
   gOfRealBuyPct = (b + s > 0.0) ? b * 100.0 / (b + s) : 50.0;
   gOfRealTime   = TimeCurrent();
   return true;
}

void OfDrawHeat()
{
   string pre = gPrefix + "OFH_";
   ObjectsDeleteAll(0, pre);
   gOfAskWallPx = 0.0;
   gOfBidWallPx = 0.0;
   if(gOfHeatN <= 0 || TimeCurrent() - gOfBookTime > 30) return;

   ENUM_TIMEFRAMES tf = (ENUM_TIMEFRAMES)Period();
   int ps = PeriodSeconds(tf);
   double maxH = 0.0;
   for(int j = 0; j < gOfHeatN; j++) if(gOfHeat[j].heat > maxH) maxH = gOfHeat[j].heat;
   if(maxH <= 0.0) return;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double atr = GetAtrM15();
   bool used[];
   ArrayResize(used, gOfHeatN);
   for(int j = 0; j < gOfHeatN; j++) used[j] = false;

   for(int k = 0; k < OF_HEAT_MAX && k < gOfHeatN; k++)
   {
      int bi = -1;
      double bh = -1.0;
      for(int j = 0; j < gOfHeatN; j++)
         if(!used[j] && gOfHeat[j].heat > bh) { bh = gOfHeat[j].heat; bi = j; }
      if(bi < 0) break;
      used[bi] = true;

      double t = gOfHeat[bi].heat / maxH;
      color c = (gOfHeat[bi].side < 0) ? OfBlend(C'45,20,20', C'255,70,30', t)
                                      : OfBlend(C'15,30,45', C'40,180,255', t);
      if(t > 0.85) c = OfBlend(c, C'255,240,120', (t - 0.85) / 0.15);
      datetime t1 = gOfHeat[bi].since;
      if(TimeCurrent() - t1 > 6 * 3600) t1 = TimeCurrent() - 6 * 3600;
      datetime t2 = TimeCurrent() + ps * 3;
      double half = gOfHeatBucket * 0.45;
      OfRect(pre + IntegerToString(k), t1, gOfHeat[bi].price - half, t2, gOfHeat[bi].price + half, c, true);
      if(k < 6)
         OfText(pre + "T" + IntegerToString(k), t2, gOfHeat[bi].price,
                (gOfHeat[bi].side < 0 ? "ASK " : "BID ") + OfFmtVol(gOfHeat[bi].qty), c, 7, ANCHOR_LEFT);

      // Walls: strong levels (>= 70% of max) closest to price
      if(t >= 0.70 && atr > 0.0)
      {
         double p = gOfHeat[bi].price;
         if(gOfHeat[bi].side < 0 && p > ask && p - ask < atr * 2.0 && (gOfAskWallPx <= 0.0 || p < gOfAskWallPx)) gOfAskWallPx = p;
         if(gOfHeat[bi].side > 0 && p < bid && bid - p < atr * 2.0 && (gOfBidWallPx <= 0.0 || p > gOfBidWallPx)) gOfBidWallPx = p;
      }
   }

   // Big-trade bubbles
   string pb = gPrefix + "OFB_";
   ObjectsDeleteAll(0, pb);
   for(int i = 0; i < gOfBubN; i++)
   {
      string nm = pb + IntegerToString(i);
      if(ObjectCreate(0, nm, OBJ_ARROW, 0, gOfBub[i].t, gOfBub[i].px))
      {
         ObjectSetInteger(0, nm, OBJPROP_ARROWCODE, 159);
         ObjectSetInteger(0, nm, OBJPROP_COLOR, gOfBub[i].side > 0 ? C'60,230,120' : C'255,80,80');
         int wdt = (int)MathMin(5.0, 1.0 + MathLog(1.0 + gOfBub[i].q) * 1.2);
         ObjectSetInteger(0, nm, OBJPROP_WIDTH, MathMax(1, wdt));
         ObjectSetInteger(0, nm, OBJPROP_ANCHOR, ANCHOR_CENTER);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
         ObjectSetString(0, nm, OBJPROP_TOOLTIP, (gOfBub[i].side > 0 ? "BIG BUY " : "BIG SELL ") + DoubleToString(gOfBub[i].q, 3));
      }
   }
}

//+------------------------------------------------------------------+
//| 4) ESTIMATED LIQUIDITY (stop clusters) - works on gold too       |
//+------------------------------------------------------------------+
void OfAddLiq(double price, double w, int side)
{
   ArrayResize(gOfLiq, gOfLiqN + 1, 64);
   gOfLiq[gOfLiqN].price = price;
   gOfLiq[gOfLiqN].w     = w;
   gOfLiq[gOfLiqN].side  = side;
   gOfLiqN++;
}

// Confirmed fractal swings (3 bars each side) that price has NOT traded through since.
void OfCollectSwings(ENUM_TIMEFRAMES tf, int lookback, double wt)
{
   int bars = MathMin(lookback, iBars(_Symbol, tf) - 5);
   const int N = 3;
   for(int i = N + 1; i < bars; i++)
   {
      double h = iHigh(_Symbol, tf, i), l = iLow(_Symbol, tf, i);
      bool isH = true, isL = true;
      for(int k = 1; k <= N; k++)
      {
         if(iHigh(_Symbol, tf, i - k) >= h || iHigh(_Symbol, tf, i + k) > h) isH = false;
         if(iLow(_Symbol, tf, i - k)  <= l || iLow(_Symbol, tf, i + k)  < l) isL = false;
      }
      if(isH)
      {
         int hiIdx = iHighest(_Symbol, tf, MODE_HIGH, i, 0);
         if(hiIdx >= 0 && iHigh(_Symbol, tf, hiIdx) <= h) OfAddLiq(h, wt, 1);   // buy stops above = BSL
      }
      if(isL)
      {
         int loIdx = iLowest(_Symbol, tf, MODE_LOW, i, 0);
         if(loIdx >= 0 && iLow(_Symbol, tf, loIdx) >= l) OfAddLiq(l, wt, -1);   // sell stops below = SSL
      }
   }
}

void OfDrawLiquidityEst()
{
   string pre = gPrefix + "OFL_";
   ObjectsDeleteAll(0, pre);
   gOfLiqN = 0;
   ArrayResize(gOfLiq, 0, 64);
   gOfNearBSL = 0.0;
   gOfNearSSL = 0.0;

   double atr = GetAtrM15();
   double atrH1 = CalcFastAtr(PERIOD_H1, 14);
   if(atr <= 0.0 || atrH1 <= 0.0) return;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   OfCollectSwings(PERIOD_M15, 150, 1.0);
   OfCollectSwings(PERIOD_H1, 120, 2.0);

   double dHi = iHigh(_Symbol, PERIOD_D1, 0), dLo = iLow(_Symbol, PERIOD_D1, 0);
   if(gPrevDayHigh > 0.0 && dHi <= gPrevDayHigh) OfAddLiq(gPrevDayHigh, 3.0, 1);
   if(gPrevDayLow  > 0.0 && dLo >= gPrevDayLow)  OfAddLiq(gPrevDayLow,  3.0, -1);
   if(gAsianHigh > 0.0 && gCurrentSession != "ASIAN")
   {
      if(dHi <= gAsianHigh + OfTickSize()) OfAddLiq(gAsianHigh, 2.0, 1);
      if(dLo >= gAsianLow  - OfTickSize()) OfAddLiq(gAsianLow,  2.0, -1);
   }
   // Round numbers near price (gold: every 10, BTC: every 1000)
   double rStep = MathPow(10.0, MathFloor(MathLog10(MathMax(bid, 1e-9))) - 2.0);
   if(rStep > 0.0)
   {
      double r0 = MathFloor(bid / rStep) * rStep;
      for(int k = -3; k <= 4; k++)
      {
         double rp = r0 + k * rStep;
         if(MathAbs(rp - bid) <= atrH1 * 3.0 && MathAbs(rp - bid) > OfTickSize())
            OfAddLiq(rp, 0.5, (rp > bid) ? 1 : -1);
      }
   }

   // Merge levels within 0.10 x ATR (equal highs/lows stack up)
   double tol = atr * 0.10;
   for(int i = 0; i < gOfLiqN; i++)
   {
      if(gOfLiq[i].w <= 0.0) continue;
      for(int j = i + 1; j < gOfLiqN; j++)
      {
         if(gOfLiq[j].w <= 0.0 || gOfLiq[j].side != gOfLiq[i].side) continue;
         if(MathAbs(gOfLiq[j].price - gOfLiq[i].price) <= tol)
         {
            double wsum = gOfLiq[i].w + gOfLiq[j].w;
            gOfLiq[i].price = (gOfLiq[i].price * gOfLiq[i].w + gOfLiq[j].price * gOfLiq[j].w) / wsum;
            gOfLiq[i].w = wsum;
            gOfLiq[j].w = 0.0;
         }
      }
   }

   double maxW = 0.0;
   for(int i = 0; i < gOfLiqN; i++)
      if(gOfLiq[i].w > maxW && MathAbs(gOfLiq[i].price - bid) <= atrH1 * 4.0) maxW = gOfLiq[i].w;
   if(maxW <= 0.0) return;

   ENUM_TIMEFRAMES tf = (ENUM_TIMEFRAMES)Period();
   int ps = PeriodSeconds(tf);
   datetime t1 = TimeCurrent() - ps * 60, t2 = TimeCurrent() + ps * 6;
   double half = atr * 0.025;
   int drawn = 0;
   for(int i = 0; i < gOfLiqN && drawn < OF_LIQ_MAX; i++)
   {
      double w = gOfLiq[i].w, p = gOfLiq[i].price;
      if(w < 1.0 || MathAbs(p - bid) > atrH1 * 4.0) continue;
      bool bsl = (p > bid);
      double t = w / maxW;
      color c = bsl ? OfBlend(C'60,40,15', C'255,165,0', t) : OfBlend(C'15,45,55', C'0,220,255', t);
      OfRect(pre + IntegerToString(i), t1, p - half, t2, p + half, c, true);
      OfText(pre + "T" + IntegerToString(i), t2, p, (bsl ? "BSL " : "SSL ") + DoubleToString(w, 1), c, 7, ANCHOR_LEFT);
      drawn++;
      if(w >= 2.0)
      {
         if(bsl  && (gOfNearBSL <= 0.0 || p < gOfNearBSL)) gOfNearBSL = p;
         if(!bsl && (gOfNearSSL <= 0.0 || p > gOfNearSSL)) gOfNearSSL = p;
      }
   }
}

//+------------------------------------------------------------------+
//| ORDER FLOW SCHEDULER (called from OnTimer once per second)       |
//+------------------------------------------------------------------+
void OfOnTimer(int sec)
{
   if(!InpShowOrderFlow) return;
   bool tester = (MQLInfoInteger(MQL_TESTER) != 0);
   if(tester && MQLInfoInteger(MQL_VISUAL_MODE) == 0) return;

   if(sec % 2 == 0)
   {
      OfUpdateProfile();
      OfDrawFootprint();
   }
   if(sec % OF_BOOK_SEC == 0)
   {
      bool got = false;
      if(InpUseBinanceCrypto && !tester && gOfBnSym != "")
      {
         got = OfFetchBinanceBook();
         OfFetchBinanceTrades();
      }
      if(!got) got = OfFetchBrokerBook();
      if(!got && TimeCurrent() - gOfBookTime > 30) gOfBookSrc = "NONE";
      OfDrawHeat();
   }
   if(sec % 5 == 1) OfDrawLiquidityEst();
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| v18.28 MACRO / NEWS / SENTIMENT SUITE                            |
//|  1) MT5 economic calendar: HIGH-impact USD events (CPI, NFP,     |
//|     FOMC, Powell / President speeches when listed) and rate      |
//|     decisions of EUR, GBP, JPY, CNY -> entry blackout window.    |
//|  2) Released data surprise (calendar impact on the currency):    |
//|     USD positive -> dollar strong; EUR/GBP/JPY positive -> weak. |
//|  3) Fed stance: last US rate decision HIKE / CUT / HOLD, next    |
//|     decision date.                                               |
//|  4) DXY: broker symbol if it exists, else synthetic from EURUSD, |
//|     USDJPY, GBPUSD, USDCAD, USDSEK, USDCHF (ICE weights).        |
//|  6) Crypto derivatives (Binance Futures, free; the same core     |
//|     data CoinGlass shows): funding, open interest change,        |
//|     long/short ratio, taker buy/sell ratio, whale prints.        |
//|  7) Crypto Fear & Greed index (alternative.me) - display only.   |
//| Bias: + favours BUY of this symbol, - favours SELL. Gold and BTC |
//| use the dollar inversely. Used only as a FILTER, never to open.  |
//| Live only: the calendar and WebRequest do not run in the tester. |
//+------------------------------------------------------------------+

double MxClamp(double v, double lo, double hi) { return (v < lo) ? lo : ((v > hi) ? hi : v); }

bool MxHttpGet(string url, string &out)
{
   char data[], res[];
   string rh;
   ResetLastError();
   int code = WebRequest("GET", url, "User-Agent: Mozilla/5.0\r\n", 4000, data, res, rh);
   if(code == 200)
   {
      out = CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8);
      return true;
   }
   string host = url;
   int p = StringFind(host, "/", 8);
   if(p > 0) host = StringSubstr(host, 0, p);
   if(StringFind(gMxWarned, host) < 0)
   {
      gMxWarned += host + ";";
      Print("MACRO: WebRequest to ", host, " failed (code ", code, ", err ", GetLastError(),
            "). Add it in Tools > Options > Expert Advisors > Allow WebRequest.");
   }
   return false;
}

//--- time helpers ------------------------------------------------------
long MxSrvOffset() { return (long)MathRound((double)(TimeTradeServer() - TimeGMT()) / 900.0) * 900; }
// server time -> "HH:MM IST" (IST = GMT + 5:30)
string MxIst(datetime srv, bool withDate = false)
{
   datetime ist = (datetime)((long)srv - MxSrvOffset() + 19800);
   return TimeToString(ist, withDate ? (TIME_DATE | TIME_MINUTES) : TIME_MINUTES) + " IST";
}

string MxVal(long v, int digits)
{
   if(v == LONG_MIN) return "-";
   return DoubleToString(v / 1000000.0, MathMax(0, MathMin(4, digits)));
}

//--- 1-3) Economic calendar ---------------------------------------
void MxUpdateCalendar()
{
   datetime now = TimeTradeServer();
   gMxNewsBlock = false;
   gMxCalUsd = 0.0;
   gMxUpN = 0;
   gMxRelN = 0;
   string cur[5] = {"USD", "EUR", "GBP", "JPY", "CNY"};
   double usdSign[5] = {1.0, -0.576, -0.119, -0.136, -0.10};   // effect on the dollar

   for(int c = 0; c < 5; c++)
   {
      MqlCalendarValue v[];
      int got = CalendarValueHistory(v, now - 6 * 3600, now + 2 * 86400, NULL, cur[c]);
      for(int i = 0; i < got; i++)
      {
         MqlCalendarEvent ev;
         if(!CalendarEventById(v[i].event_id, ev)) continue;
         string nm = ev.name;
         string low = nm;
         StringToLower(low);
         bool isRate   = (StringFind(low, "interest rate") >= 0 || StringFind(low, "rate decision") >= 0);
         bool isSpeech = (StringFind(low, "speech") >= 0 || StringFind(low, "speaks") >= 0 || StringFind(low, "testimony") >= 0);
         bool high     = (ev.importance == CALENDAR_IMPORTANCE_HIGH);
         bool mod      = (ev.importance == CALENDAR_IMPORTANCE_MODERATE);

         // Blackout: every HIGH USD event (incl. Fed / President speeches) and rate decisions of the majors.
         bool blocks = (c == 0 && (high || (isSpeech && mod))) || isRate;
         if(blocks)
         {
            if(v[i].time <= now && v[i].time > gMxLastHiT) gMxLastHiT = v[i].time; // v18.42 NEWS_CONT
            if(now >= v[i].time - MX_NEWS_BEFORE_MIN * 60 && now <= v[i].time + MX_NEWS_AFTER_MIN * 60)
            {
               gMxNewsBlock = true;
               gMxNewsWhy = cur[c] + " " + MxIst(v[i].time) + " " + StringSubstr(nm, 0, 30);
            }
            // upcoming list (IST)
            if(v[i].time > now && gMxUpN < MX_LIST_MAX)
            {
               gMxUpT[gMxUpN] = v[i].time;
               gMxUpS[gMxUpN] = cur[c] + " " + StringSubstr(nm, 0, 34) +
                                (v[i].forecast_value != LONG_MIN ? "  F:" + MxVal(v[i].forecast_value, (int)ev.digits) : "");
               gMxUpN++;
            }
         }

         // Released big US data: actual vs forecast (last 6 h)
         if(c == 0 && (high || mod) && v[i].time <= now && v[i].actual_value != LONG_MIN && gMxRelN < MX_LIST_MAX)
         {
            string tag = "";
            if(v[i].impact_type == CALENDAR_IMPACT_POSITIVE) tag = " USD+";
            else if(v[i].impact_type == CALENDAR_IMPACT_NEGATIVE) tag = " USD-";
            gMxRelT[gMxRelN] = v[i].time;
            gMxRelS[gMxRelN] = StringSubstr(nm, 0, 30) + "  A:" + MxVal(v[i].actual_value, (int)ev.digits) +
                               " F:" + MxVal(v[i].forecast_value, (int)ev.digits) + " P:" + MxVal(v[i].prev_value, (int)ev.digits) + tag;
            gMxRelN++;
            if(v[i].id != 0 && v[i].id > gMxLastRelId && high)
            {
               gMxLastRelId = v[i].id;
               if(gMxCalRuns > 0) MxNotify("US DATA " + MxIst(v[i].time) + ": " + gMxRelS[gMxRelN - 1]);
            }
         }

         // Surprise of released numbers (last 6 h), decays with age.
         if(v[i].time <= now && (high || mod) && v[i].actual_value != LONG_MIN)
         {
            double s = 0.0;
            if(v[i].impact_type == CALENDAR_IMPACT_POSITIVE) s = 1.0;
            else if(v[i].impact_type == CALENDAR_IMPACT_NEGATIVE) s = -1.0;
            if(s != 0.0)
            {
               double age = (double)(now - v[i].time) / 3600.0;
               double w = (high ? 1.0 : 0.4) * MathMax(0.0, 1.0 - age / 6.0);
               gMxCalUsd += s * w * usdSign[c];
            }
         }
      }
   }
   gMxCalUsd = MxClamp(gMxCalUsd / 2.0, -1.0, 1.0);
   gMxCalRuns++;

   // sort upcoming by time (ascending), released by time (newest first)
   for(int x = 0; x < gMxUpN - 1; x++)
      for(int y = x + 1; y < gMxUpN; y++)
         if(gMxUpT[y] < gMxUpT[x])
         { datetime tt = gMxUpT[x]; gMxUpT[x] = gMxUpT[y]; gMxUpT[y] = tt; string ts = gMxUpS[x]; gMxUpS[x] = gMxUpS[y]; gMxUpS[y] = ts; }
   for(int x = 0; x < gMxRelN - 1; x++)
      for(int y = x + 1; y < gMxRelN; y++)
         if(gMxRelT[y] > gMxRelT[x])
         { datetime tt = gMxRelT[x]; gMxRelT[x] = gMxRelT[y]; gMxRelT[y] = tt; string ts = gMxRelS[x]; gMxRelS[x] = gMxRelS[y]; gMxRelS[y] = ts; }
   gMxNextEvent = (gMxUpN > 0) ? (MxIst(gMxUpT[0]) + " " + gMxUpS[0]) : "";
}

void MxNotify(string msg)
{
   if(MQLInfoInteger(MQL_TESTER) != 0) return;
   Print("NEWS: ", msg);
   if(MX_POPUP_ALERTS) Alert(_Symbol, " NEWS: ", msg);
   if(MX_PUSH_ALERTS && TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED)) SendNotification(_Symbol + " " + StringSubstr(msg, 0, 240));
}

void MxUpdateFed()
{
   datetime now = TimeTradeServer();
   MqlCalendarValue v[];
   int got = CalendarValueHistory(v, now - 120 * 86400, now + 90 * 86400, "US", "USD");
   datetime lastT = 0, nextT = 0;
   gMxFedStance = 0;
   for(int i = 0; i < got; i++)
   {
      MqlCalendarEvent ev;
      if(!CalendarEventById(v[i].event_id, ev)) continue;
      string low = ev.name;
      StringToLower(low);
      if(StringFind(low, "interest rate decision") < 0 && StringFind(low, "fed interest rate") < 0) continue;
      if(v[i].time <= now && v[i].actual_value != LONG_MIN && v[i].time > lastT)
      {
         lastT = v[i].time;
         double act  = v[i].actual_value / 1000000.0;
         long   pv   = (v[i].revised_prev_value != LONG_MIN) ? v[i].revised_prev_value : v[i].prev_value;
         double prev = (pv != LONG_MIN) ? pv / 1000000.0 : act;
         gMxFedRate = act;
         gMxFedStance = (act > prev + 1e-6) ? 1 : ((act < prev - 1e-6) ? -1 : 0);
         gMxFedLastT = v[i].time;
      }
      if(v[i].time > now && (nextT == 0 || v[i].time < nextT)) nextT = v[i].time;
   }
   gMxFedNextT = nextT;
}

//--- 4) DXY ---------------------------------------------------------
string MxSuffix()
{
   string s = _Symbol;
   return (StringLen(s) > 6) ? StringSubstr(s, 6) : "";
}

bool MxSymReady(string s)
{
   if(!SymbolSelect(s, true)) return false;
   return (iBars(s, PERIOD_H1) > 30);
}

void MxInitDxy()
{
   gMxDxySym = "";
   string sfx = MxSuffix();
   string cands[6] = {"DXY", "USDX", "DX", "USDIDX", "DXY.cash", "USDINDEX"};
   for(int i = 0; i < 6; i++)
   {
      if(MxSymReady(cands[i]))       { gMxDxySym = cands[i]; break; }
      if(sfx != "" && MxSymReady(cands[i] + sfx)) { gMxDxySym = cands[i] + sfx; break; }
   }
   string base[6] = {"EURUSD", "USDJPY", "GBPUSD", "USDCAD", "USDSEK", "USDCHF"};
   double wts[6]  = {-0.576, 0.136, -0.119, 0.091, 0.042, 0.036};
   gMxCompN = 0;
   for(int i = 0; i < 6; i++)
   {
      string s = base[i] + sfx;
      if(!MxSymReady(s)) { s = base[i]; if(!MxSymReady(s)) continue; }
      gMxComp[gMxCompN] = s;
      gMxCompW[gMxCompN] = wts[i];
      gMxCompN++;
   }
}

// ln(DXY_now / DXY_then) over 'bars' H1 bars.
double MxDxyLogChange(int bars)
{
   if(gMxDxySym != "")
   {
      double a = iClose(gMxDxySym, PERIOD_H1, 0), b = iClose(gMxDxySym, PERIOD_H1, bars);
      return (a > 0.0 && b > 0.0) ? MathLog(a / b) : 0.0;
   }
   double sum = 0.0, wsum = 0.0;
   for(int i = 0; i < gMxCompN; i++)
   {
      double a = iClose(gMxComp[i], PERIOD_H1, 0), b = iClose(gMxComp[i], PERIOD_H1, bars);
      if(a <= 0.0 || b <= 0.0) continue;
      sum  += gMxCompW[i] * MathLog(a / b);
      wsum += MathAbs(gMxCompW[i]);
   }
   if(wsum <= 0.0) return 0.0;
   return sum / wsum;  // normalised when some legs are missing at the broker
}

void MxUpdateDxy()
{
   if(gMxDxySym == "" && gMxCompN == 0) { gMxDxyScore = 0.0; return; }
   double c4  = MxDxyLogChange(4);
   double c24 = MxDxyLogChange(24);
   gMxDxyChg4h  = c4 * 100.0;
   gMxDxyChg24h = c24 * 100.0;
   // 0.25% in 4h or 0.50% in 24h is a strong dollar move
   gMxDxyScore = MxClamp(0.5 * (c4 / 0.0025) + 0.5 * (c24 / 0.0050), -1.0, 1.0);
}

//--- 6) Crypto derivatives (Binance Futures) ----------------------
string MxJsonVal(const string &js, string key)
{
   int i = StringFind(js, "\"" + key + "\":");
   if(i < 0) return "";
   i += StringLen(key) + 3;
   if(StringGetCharacter(js, i) == '"') i++;
   int j = i, len = StringLen(js);
   while(j < len)
   {
      ushort ch = StringGetCharacter(js, j);
      if(ch == '"' || ch == ',' || ch == '}') break;
      j++;
   }
   return StringSubstr(js, i, j - i);
}

// Value of 'key' in the LAST object of a JSON array.
string MxJsonLast(const string &js, string key)
{
   int i = -1, p = 0;
   while(true)
   {
      int f = StringFind(js, "\"" + key + "\":", p);
      if(f < 0) break;
      i = f;
      p = f + 1;
   }
   if(i < 0) return "";
   string tail = StringSubstr(js, i);
   return MxJsonVal(tail, key);
}

string MxJsonFirst(const string &js, string key) { return MxJsonVal(js, key); }

void MxUpdateCryptoDerivs()
{
   if(gOfBnSym == "") return;
   string fs = gOfBnSym, js;
   double sc = 0.0;
   bool any = false;

   if(MxHttpGet(MX_FAPI + "/fapi/v1/premiumIndex?symbol=" + fs, js))
   {
      gMxFunding = StringToDouble(MxJsonVal(js, "lastFundingRate")) * 100.0; // %
      if(gMxFunding > 0.03)       sc -= 0.20;   // crowded longs (contrarian)
      else if(gMxFunding < -0.01) sc += 0.20;   // crowded shorts
      any = true;
   }
   if(MxHttpGet(MX_FAPI + "/futures/data/openInterestHist?symbol=" + fs + "&period=5m&limit=13", js))
   {
      double oi0 = StringToDouble(MxJsonFirst(js, "sumOpenInterest"));
      double oi1 = StringToDouble(MxJsonLast(js, "sumOpenInterest"));
      if(oi0 > 0.0) gMxOiChg = (oi1 / oi0 - 1.0) * 100.0;
      double pxChg = iClose(_Symbol, PERIOD_M5, 0) - iClose(_Symbol, PERIOD_M5, 12);
      if(gMxOiChg > 2.0) sc += (pxChg > 0.0) ? 0.20 : -0.20;   // new money joining the move
      any = true;
   }
   if(MxHttpGet(MX_FAPI + "/futures/data/globalLongShortAccountRatio?symbol=" + fs + "&period=5m&limit=1", js))
   {
      gMxLsRatio = StringToDouble(MxJsonLast(js, "longShortRatio"));
      if(gMxLsRatio > 2.5) sc -= 0.10;
      else if(gMxLsRatio > 0.0 && gMxLsRatio < 0.8) sc += 0.10;
      any = true;
   }
   if(MxHttpGet(MX_FAPI + "/futures/data/takerlongshortRatio?symbol=" + fs + "&period=5m&limit=3", js))
   {
      gMxTaker = StringToDouble(MxJsonLast(js, "buySellRatio"));
      if(gMxTaker > 1.10)                       sc += 0.30;
      else if(gMxTaker > 0.0 && gMxTaker < 0.90) sc -= 0.30;
      any = true;
   }
   // Whale prints from the spot feed (big-trade bubbles of the last 5 minutes)
   double wNet = 0.0;
   datetime cut = TimeCurrent() - 300;
   for(int i = 0; i < gOfBubN; i++) if(gOfBub[i].t >= cut) wNet += gOfBub[i].side * gOfBub[i].q;
   gMxWhaleNet = wNet;
   if(wNet > 0.0) sc += 0.20; else if(wNet < 0.0) sc -= 0.20;

   if(any) { gMxCryptoScore = MxClamp(sc, -1.0, 1.0); gMxCryptoTime = TimeCurrent(); }
}

void MxUpdateFearGreed()
{
   string js;
   if(!MxHttpGet("https://api.alternative.me/fng/?limit=1", js)) return;
   gMxFng = (int)StringToInteger(MxJsonVal(js, "value"));
   gMxFngTxt = MxJsonVal(js, "value_classification");
}

//--- Combine ---------------------------------------------------------
void MxCombine()
{
   datetime now = TimeTradeServer();
   double fed = 0.0;
   if(gMxFedLastT > 0 && now - gMxFedLastT < 14 * 86400) fed = 0.5 * gMxFedStance;
   gMxUsdBias = MxClamp(0.55 * gMxDxyScore + 0.33 * gMxCalUsd + 0.12 * fed, -1.0, 1.0);

   if(gIsGold)        gMxSymBias = -gMxUsdBias;
   else if(gIsCrypto)
   {
      bool fresh = (gMxCryptoTime > 0 && TimeCurrent() - gMxCryptoTime < 300);
      gMxSymBias = MxClamp(-0.40 * gMxUsdBias + (fresh ? 0.50 * gMxCryptoScore : 0.0), -1.0, 1.0);
   }
   else
   {
      string s = _Symbol;
      StringToUpper(s);
      int k = StringFind(s, "USD");
      gMxSymBias = (k == 0) ? gMxUsdBias : ((k > 0) ? -gMxUsdBias : 0.0);
   }

   gMxBlock = (InpUseNewsFilter && gMxNewsBlock);
   gMxBlockWhy = gMxNewsBlock ? ("CAL " + gMxNewsWhy) : "";
}

// true = this direction is blocked by news or a strong opposite macro bias
bool MxBlocksEntry(int dir)
{
   if(InpNoEntryBlocks) return false; // v18.44: news / macro do not block entries (panel still shows them)
   if(gMxBlock) return true;
   if(InpUseMacroBias && dir * gMxSymBias <= -MX_BIAS_BLOCK) return true;
   return false;
}

void MxOnTimer(int sec)
{
   if(MQLInfoInteger(MQL_TESTER) != 0) return;
   if(!InpUseNewsFilter && !InpUseMacroBias)
   {
      if(InpUseSmcPack && InpSmcNewsCont && sec % 30 == 2) MxUpdateCalendar(); // v18.42: NEWS_CONT needs release times
      return;
   }

   if(sec % 30 == 2)  MxUpdateCalendar();
   if(sec % 600 == 3) MxUpdateFed();
   if(sec % 60 == 1 && gMxDxySym == "" && gMxCompN < 6) MxInitDxy(); // v18.30: retry once history loads
   if(sec % 60 == 4)  MxUpdateDxy();
   if(gIsCrypto && sec % 60 == 20) MxUpdateCryptoDerivs();
   if(gIsCrypto && sec % 3600 == 30) MxUpdateFearGreed();
   MxCombine();
}

//--- News / Macro panel (below the main HUD) -------------------------
void MxDrawPanel()
{
   if(!InpShowHUD || (!InpUseNewsFilter && !InpUseMacroBias)) return;
   int x = 12, y = 522, w = 560, lh = 15; // below the main HUD (18 + 498 + gap)
   int lines = 6 + MathMin(gMxUpN, 4) + MathMin(gMxRelN, 3);
   CreateRect(gPrefix + "MX_BG", x, y, w, 14 + lines * lh, C'14,18,26', C'90,70,140');
   int k = 0;
   string pre = gPrefix + "MX_L";
   // delete old line labels so shorter lists do not leave stale text
   for(int i = 0; i < 30; i++) { ObjectDelete(0, pre + IntegerToString(i)); ObjectDelete(0, pre + IntegerToString(i) + "~"); }
   gPanRight = x + w; // v18.54

   string sym = gIsGold ? "GOLD" : (gIsCrypto ? "BTC" : _Symbol);
   string biasTxt = (gMxSymBias > 0.15) ? "BUY side" : ((gMxSymBias < -0.15) ? "SELL side" : "neutral");
   CreateLabel(pre + IntegerToString(k), x + 8, y + 6 + k * lh,
               "CALENDAR & MACRO  |  " + (gMxBlock ? "ENTRIES PAUSED: " + StringSubstr(gMxBlockWhy, 0, 50) : "no news block"),
               gMxBlock ? clrTomato : C'170,150,255', 8); k++;
   CreateLabel(pre + IntegerToString(k), x + 8, y + 6 + k * lh,
               "USD bias " + DoubleToString(gMxUsdBias, 2) + " (" + (gMxUsdBias > 0.15 ? "dollar STRONG" : (gMxUsdBias < -0.15 ? "dollar WEAK" : "flat")) +
               ")  |  " + sym + " bias " + DoubleToString(gMxSymBias, 2) + " " + biasTxt, clrWhite, 8); k++;
   string fedTxt = (gMxFedLastT > 0) ? ((gMxFedStance > 0 ? "HIKE" : (gMxFedStance < 0 ? "CUT" : "HOLD")) + " " + DoubleToString(gMxFedRate, 2) + "%") : "-";
   string dxyTxt = (gMxDxySym != "" ? gMxDxySym : (gMxCompN > 0 ? "synthetic(" + IntegerToString(gMxCompN) + ")" : "n/a"));
   CreateLabel(pre + IntegerToString(k), x + 8, y + 6 + k * lh,
               "Fed: " + fedTxt + (gMxFedNextT > 0 ? "  next " + MxIst(gMxFedNextT, true) : "") +
               "  |  DXY " + dxyTxt + " 4h " + DoubleToString(gMxDxyChg4h, 2) + "% 24h " + DoubleToString(gMxDxyChg24h, 2) + "%",
               C'200,220,245', 8); k++;
   if(gIsCrypto)
   {
      CreateLabel(pre + IntegerToString(k), x + 8, y + 6 + k * lh,
                  "BTC futures: Funding " + DoubleToString(gMxFunding, 4) + "%  OI 1h " + DoubleToString(gMxOiChg, 2) +
                  "%  L/S " + DoubleToString(gMxLsRatio, 2) + "  Taker B/S " + DoubleToString(gMxTaker, 2) +
                  "  Whales " + DoubleToString(gMxWhaleNet, 1) + "  F&G " + IntegerToString(gMxFng) + " " + gMxFngTxt,
                  C'255,200,120', 8);
      k++;
   }
   CreateLabel(pre + IntegerToString(k), x + 8, y + 6 + k * lh, "UPCOMING HIGH-IMPACT (IST):", C'120,200,255', 8); k++;
   if(gMxUpN == 0) { CreateLabel(pre + IntegerToString(k), x + 16, y + 6 + k * lh, "none in next 48h", clrGray, 8); k++; }
   for(int i = 0; i < gMxUpN && i < 4; i++)
   { CreateLabel(pre + IntegerToString(k), x + 16, y + 6 + k * lh, MxIst(gMxUpT[i], true) + "  " + gMxUpS[i], clrSilver, 8); k++; }

   CreateLabel(pre + IntegerToString(k), x + 8, y + 6 + k * lh, "US DATA (actual vs forecast):", C'120,200,255', 8); k++;
   for(int i = 0; i < gMxRelN && i < 3; i++)
   {
      color c = (StringFind(gMxRelS[i], "USD+") >= 0) ? C'90,220,140' : ((StringFind(gMxRelS[i], "USD-") >= 0) ? C'255,120,120' : clrSilver);
      CreateLabel(pre + IntegerToString(k), x + 16, y + 6 + k * lh, MxIst(gMxRelT[i]) + "  " + gMxRelS[i], c, 8); k++;
   }
   ObjectSetInteger(0, gPrefix + "MX_BG", OBJPROP_YSIZE, 14 + k * lh);
   ObjectSetInteger(0, gPrefix + "MX_BG", OBJPROP_XSIZE, PanSteps(gPanRight - x, w)); // v18.54
}

//+------------------------------------------------------------------+
//| MT5 LIFECYCLE EVENTS                                             |
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| v18.45 BASKET SLOTS                                              |
//| A basket that is hedged (both sides open), 1:1 locked or         |
//| unwinding is parked in its slot. It keeps the same management    |
//| (DCA, hedge, harvest, profit pays loser, lock, unwind, trail).   |
//| The engine then opens new trades in the next free slot, so new   |
//| signals never wait for a stuck basket. Nothing is closed in loss.|
//+------------------------------------------------------------------+
void CopyBasket(BasketState &d, const BasketState &s)
{
   d.magic = s.magic; d.tag = s.tag; d.isScalp = s.isScalp; d.promotedToSwing = s.promotedToSwing;
   d.trailArmed = s.trailArmed; d.peakProfit = s.peakProfit; d.peakKalmanBuy = s.peakKalmanBuy; d.peakKalmanSell = s.peakKalmanSell;
   d.zoneUpper = s.zoneUpper; d.zoneLower = s.zoneLower; d.zoneInitDir = s.zoneInitDir;
   d.pruneArmed = s.pruneArmed; d.prunePeakNet = s.prunePeakNet;
   d.lastEntryTime = s.lastEntryTime; d.lastCloseTime = s.lastCloseTime;
   d.lastRecoveryTime = s.lastRecoveryTime; d.lastPyramidTime = s.lastPyramidTime;
   d.entryTag = s.entryTag; d.statusText = s.statusText;
}

// engine state -> slot
void CtxSave(bool sc, SlotCtx &c)
{
   int ix = sc ? 0 : 1;
   if(sc)
   {
      CopyBasket(c.st, gScalp);
      c.frz = gScalpFreezeLocked; c.rlPx = gScalpFreezeRelockPx; c.rlDir = gScalpFreezeRelockDir; c.uwSt = gScalpUnwindStage;
      c.pcl = gPendingClosePLScalp; c.harvT = gLastHarvestScalpTime;
      c.partDone = gScPartDone; c.partBk = gScPartBooked; c.closeDir = gScCloseDir;
      c.brkLvl = gScalpBrkLevel; c.brkDir = gScalpBrkDir;
      c.entSes = gScEntSes; c.entReg = gScEntReg; c.entBia = gScEntBia; c.entBol = gScEntBol; c.entLx = gScEntLx;
      c.hp = gScHp; c.liqDone = gScLiqDone; c.wasLock = gScWasLock; c.rcv = gScRcv;
      c.rideDir = gScRideDir; c.rideOff = gScRideOff;
   }
   else
   {
      CopyBasket(c.st, gSwing);
      c.frz = gSwingFreezeLocked; c.rlPx = gSwingFreezeRelockPx; c.rlDir = gSwingFreezeRelockDir; c.uwSt = gSwingUnwindStage;
      c.pcl = gPendingClosePLSwing; c.harvT = gLastHarvestSwingTime;
      c.partDone = gSwPartDone; c.partBk = gSwPartBooked; c.closeDir = gSwCloseDir;
      c.strong = gSwingStrong; c.peakPx = gSwingPeakPx;
      c.entSes = gSwEntSes; c.entReg = gSwEntReg; c.entBia = gSwEntBia; c.entBol = gSwEntBol; c.entLx = gSwEntLx;
      c.hp = gSwHp; c.liqDone = gSwLiqDone; c.wasLock = gSwWasLock; c.rcv = gSwRcv;
      c.rideDir = gSwRideDir; c.rideOff = gSwRideOff;
   }
   c.entRoom = gEntRoom[ix]; c.entSesStr = gEntSesStr[ix]; c.lastTrl = gLastTrailPct[ix];
   c.pplLastT = gPplLastT[ix]; c.pplDcaHold = gPplDcaHold[ix];
}

// slot -> engine state
void CtxLoad(bool sc, const SlotCtx &c)
{
   int ix = sc ? 0 : 1;
   if(sc)
   {
      CopyBasket(gScalp, c.st);
      gScalpFreezeLocked = c.frz; gScalpFreezeRelockPx = c.rlPx; gScalpFreezeRelockDir = c.rlDir; gScalpUnwindStage = c.uwSt;
      gPendingClosePLScalp = c.pcl; gLastHarvestScalpTime = c.harvT;
      gScPartDone = c.partDone; gScPartBooked = c.partBk; gScCloseDir = c.closeDir;
      gScalpBrkLevel = c.brkLvl; gScalpBrkDir = c.brkDir;
      gScEntSes = c.entSes; gScEntReg = c.entReg; gScEntBia = c.entBia; gScEntBol = c.entBol; gScEntLx = c.entLx;
      gScHp = c.hp; gScLiqDone = c.liqDone; gScWasLock = c.wasLock; gScRcv = c.rcv;
      gScRideDir = c.rideDir; gScRideOff = c.rideOff;
   }
   else
   {
      CopyBasket(gSwing, c.st);
      gSwingFreezeLocked = c.frz; gSwingFreezeRelockPx = c.rlPx; gSwingFreezeRelockDir = c.rlDir; gSwingUnwindStage = c.uwSt;
      gPendingClosePLSwing = c.pcl; gLastHarvestSwingTime = c.harvT;
      gSwPartDone = c.partDone; gSwPartBooked = c.partBk; gSwCloseDir = c.closeDir;
      gSwingStrong = c.strong; gSwingPeakPx = c.peakPx;
      gSwEntSes = c.entSes; gSwEntReg = c.entReg; gSwEntBia = c.entBia; gSwEntBol = c.entBol; gSwEntLx = c.entLx;
      gSwHp = c.hp; gSwLiqDone = c.liqDone; gSwWasLock = c.wasLock; gSwRcv = c.rcv;
      gSwRideDir = c.rideDir; gSwRideOff = c.rideOff;
   }
   gEntRoom[ix] = c.entRoom; gEntSesStr[ix] = c.entSesStr; gLastTrailPct[ix] = c.lastTrl;
   gPplLastT[ix] = c.pplLastT; gPplDcaHold[ix] = c.pplDcaHold;
   gBasketCacheValid = false;
}

void CtxClear(SlotCtx &c, bool sc, int k)
{
   c.used = false;
   c.frz = false; c.rlPx = 0.0; c.rlDir = 0; c.uwSt = 0; c.pcl = 0.0; c.harvT = 0;
   c.partDone = false; c.partBk = 0.0; c.closeDir = 0; c.brkLvl = 0.0; c.brkDir = 0;
   c.strong = false; c.peakPx = 0.0; c.entSes = -1; c.entReg = -1; c.entBia = -1; c.entSesStr = 0; c.entBol = -1; c.entLx = -1;
   c.entRoom = 0.0; c.lastTrl = 0.0; c.hp = false; c.liqDone = false; c.wasLock = false; c.rcv = false;
   c.rideDir = 0; c.rideOff = 0; c.pplLastT = 0; c.pplDcaHold = 0;
   InitBasketState(c.st, SlotMagic(sc, k), SlotTag(sc, k), sc);
}

// short GV keys: CoreGvKey + "PC12XX" stays under MT5's 63-char limit
string SlotKey(bool sc, int k, string f) { return CoreGvKey("P" + (sc ? "C" : "W") + IntegerToString(k) + f); }

void SaveSlotFields(bool sc, int k, const SlotCtx &c)
{
   if(!InpPersistStateGV) return;
   GlobalVariableSet(CoreGvKey(sc ? "SC_ACT" : "SW_ACT"), (double)(sc ? gScAct : gSwAct));
   GlobalVariableSet(SlotKey(sc, k, "U"), c.used ? 1.0 : 0.0);
   if(!c.used) return;
   GlobalVariableSet(SlotKey(sc, k, "ZU"), c.st.zoneUpper);
   GlobalVariableSet(SlotKey(sc, k, "ZD"), c.st.zoneLower);
   GlobalVariableSet(SlotKey(sc, k, "PR"), c.st.promotedToSwing ? 1.0 : 0.0);
   GlobalVariableSet(SlotKey(sc, k, "PK"), c.st.trailArmed ? c.st.peakProfit : 0.0);
   GlobalVariableSet(SlotKey(sc, k, "FZ"), c.frz ? 1.0 : 0.0);
   GlobalVariableSet(SlotKey(sc, k, "RP"), c.rlPx);
   GlobalVariableSet(SlotKey(sc, k, "RD"), (double)c.rlDir);
   GlobalVariableSet(SlotKey(sc, k, "UW"), (double)c.uwSt);
   GlobalVariableSet(SlotKey(sc, k, "PL"), c.pcl);
   GlobalVariableSet(SlotKey(sc, k, "PD"), c.partDone ? 1.0 : 0.0);
   GlobalVariableSet(SlotKey(sc, k, "PB"), c.partBk);
   GlobalVariableSet(SlotKey(sc, k, "HP"), c.hp ? 1.0 : 0.0);
   GlobalVariableSet(SlotKey(sc, k, "LQ"), c.liqDone ? 1.0 : 0.0);
   GlobalVariableSet(SlotKey(sc, k, "RI"), (double)c.rideDir);
   GlobalVariableSet(SlotKey(sc, k, "WL"), c.wasLock ? 1.0 : 0.0);
   GlobalVariableSet(SlotKey(sc, k, "RC"), c.rcv ? 1.0 : 0.0);
   GlobalVariableSet(SlotKey(sc, k, "ST"), c.strong ? 1.0 : 0.0);
   GlobalVariableSet(SlotKey(sc, k, "PX"), c.peakPx);
   GlobalVariableSet(SlotKey(sc, k, "LX"), (double)c.entLx);                     // v18.51
   GlobalVariableSet(SlotKey(sc, k, "FS"), (double)(FstIx(c.st.entryTag) + 1));  // v18.51: 0 = not a FAST basket
   GlobalVariableSet(SlotKey(sc, k, "ET"), (double)c.st.lastEntryTime);          // v18.52: open time (FAST $ total)
}

void SaveSlotGV(bool sc, int k)
{
   if(sc) SaveSlotFields(true, k, gScPark[k]);
   else   SaveSlotFields(false, k, gSwPark[k]);
}

double SlotGv(bool sc, int k, string f, double def)
{
   string key = SlotKey(sc, k, f);
   return GlobalVariableCheck(key) ? GlobalVariableGet(key) : def;
}

void LoadSlotFields(bool sc, int k, SlotCtx &c)
{
   CtxClear(c, sc, k);
   c.used = false;
   if(!InpPersistStateGV || SlotGv(sc, k, "U", 0.0) < 0.5) return;
   c.used = true;
   c.st.zoneUpper       = MathMax(0.0, SlotGv(sc, k, "ZU", 0.0));
   c.st.zoneLower       = MathMax(0.0, SlotGv(sc, k, "ZD", 0.0));
   c.st.promotedToSwing = (SlotGv(sc, k, "PR", 0.0) > 0.5);
   c.st.peakProfit      = SlotGv(sc, k, "PK", 0.0);
   c.st.trailArmed      = (c.st.peakProfit > 0.0);
   c.frz      = (SlotGv(sc, k, "FZ", 0.0) > 0.5);
   c.rlPx     = MathMax(0.0, SlotGv(sc, k, "RP", 0.0));
   c.rlDir    = (int)MathRound(SlotGv(sc, k, "RD", 0.0));
   c.uwSt     = (int)MathRound(SlotGv(sc, k, "UW", 0.0));
   c.pcl      = SlotGv(sc, k, "PL", 0.0);
   c.partDone = (SlotGv(sc, k, "PD", 0.0) > 0.5);
   c.partBk   = SlotGv(sc, k, "PB", 0.0);
   c.hp       = (SlotGv(sc, k, "HP", 0.0) > 0.5);
   c.liqDone  = (SlotGv(sc, k, "LQ", 0.0) > 0.5);
   c.rideDir  = (int)MathRound(SlotGv(sc, k, "RI", 0.0));
   c.wasLock  = (SlotGv(sc, k, "WL", 0.0) > 0.5);
   c.rcv      = (SlotGv(sc, k, "RC", 0.0) > 0.5);
   c.strong   = (SlotGv(sc, k, "ST", 0.0) > 0.5);
   c.peakPx   = SlotGv(sc, k, "PX", 0.0);
   c.entLx    = (int)MathRound(SlotGv(sc, k, "LX", -1.0));
   int fsS    = (int)MathRound(SlotGv(sc, k, "FS", 0.0)) - 1; // v18.51: a FAST basket stays one
   if(sc && fsS >= 0)
   {
      c.st.entryTag      = FstTag(fsS);
      c.st.lastEntryTime = (datetime)(long)SlotGv(sc, k, "ET", 0.0); // v18.52
   }
   c.st.statusText = "RESTORED (PARKED)";
}

// restart: restore parked slots; any slot with open trades is parked even without saved state
void LoadSlotsGV(bool sc)
{
   int act = sc ? gScAct : gSwAct;
   for(int k = 0; k < SLOT_MAX; k++)
   {
      if(k == act) continue;
      if(sc) LoadSlotFields(true, k, gScPark[k]); else LoadSlotFields(false, k, gSwPark[k]);
      BasketInfo b;
      GetBasketInfo(SlotMagic(sc, k), b);
      if(sc) gScPark[k].used = (b.totalCount > 0); else gSwPark[k].used = (b.totalCount > 0);
      if(sc && b.totalCount > 0 && !FstIs(gScPark[k].st)) // v18.51: no saved state -> the order comment tells
      {
         int fsO = FstSetupOf(SlotMagic(true, k));
         if(fsO >= 0) gScPark[k].st.entryTag = FstTag(fsO);
      }
      SaveSlotGV(sc, k);
   }
}

// management a parked basket gets every tick (the same as the engine's own basket)
void RunSlotMgmt(BasketState &st)
{
   if(gDailyHalted) HaltLockBasket(st);
   if(InpFridayProfitClose && IsFridayGuardWindow())
   {
      BasketInfo fb;
      GetBasketInfo(st.magic, fb);
      if(fb.totalCount > 0 && fb.netPL > 0.50) CloseBasketSafe(st, "FRIDAY PROFIT LOCK");
   }
   ManageUnlimitedTrendExit(st);
   if(!ManageProfitPaysLoser(st)) ManageDynamicPartialPruning(st);
   ManageSmartRecovery(st);
}

// mode 0 = manage, 1 = manual close all, 2 = restart reconcile
void ManageParkedSlots(bool sc, int mode)
{
   SlotCtx keep;
   bool any = false;
   int act = sc ? gScAct : gSwAct;
   for(int k = 0; k < SLOT_MAX; k++)
   {
      if(k == act) continue;
      if(!(sc ? gScPark[k].used : gSwPark[k].used)) continue;
      if(!any) { CtxClear(keep, sc, act); CtxSave(sc, keep); any = true; }
      if(sc) CtxLoad(true, gScPark[k]); else CtxLoad(false, gSwPark[k]);
      if(sc)
      {
         if(mode == 1)      CloseBasketSafe(gScalp, "MANUAL CLOSE ALL");
         else if(mode == 2) { ReconstructZoneState(gScalp); ReconcilePersistedBasketState(gScalp); }
         else               RunSlotMgmt(gScalp);
      }
      else
      {
         if(mode == 1)      CloseBasketSafe(gSwing, "MANUAL CLOSE ALL");
         else if(mode == 2) { ReconstructZoneState(gSwing); ReconcilePersistedBasketState(gSwing); }
         else               RunSlotMgmt(gSwing);
      }
      gBasketCacheValid = false;
      BasketInfo b;
      GetBasketInfo(SlotMagic(sc, k), b);
      bool still = (b.totalCount > 0);
      if(sc) { CtxSave(true, gScPark[k]);  gScPark[k].used = still; }
      else   { CtxSave(false, gSwPark[k]); gSwPark[k].used = still; }
      SaveSlotGV(sc, k);
   }
   if(!any) return;
   CtxLoad(sc, keep); // back to the engine's own basket; rewrite its saved state
   SaveCoreStateGV();
   SaveAdvHedgeStateGV();
   if(sc) SaveTrailPeakGV(gScalp); else SaveTrailPeakGV(gSwing);
}

// the engine's basket is hedged / locked / unwinding -> park it, new trades use a free slot
void SlotParkIfBusy(bool sc)
{
   if(sc ? !ScalpOn() : !SwingOn()) return;
   int act = sc ? gScAct : gSwAct;
   BasketInfo b;
   GetBasketInfo(SlotMagic(sc, act), b);
   if(b.totalCount <= 0) return;
   bool busy = (b.buyLots > 0.0 && b.sellLots > 0.0);
   if(sc) busy = busy || IsBasketFreezeLocked(gScalp) || GetUnwindStage(gScalp) > 0;
   else   busy = busy || IsBasketFreezeLocked(gSwing) || GetUnwindStage(gSwing) > 0;
   if(!busy) return;
   SlotParkNow(sc, "hedged/locked");
}

// parks the engine's active basket (it keeps its full management); new trades use a free slot
bool SlotParkNow(bool sc, string why)
{
   int act = sc ? gScAct : gSwAct;
   int nk = -1;
   for(int k = 0; k < SLOT_MAX && nk < 0; k++)
   {
      if(k == act) continue;
      if(sc ? gScPark[k].used : gSwPark[k].used) continue;
      if(sc && k == gFsPendSlot) continue; // v18.51: a FAST stop order waits there
      BasketInfo fb;
      GetBasketInfo(SlotMagic(sc, k), fb);
      if(fb.totalCount == 0) nk = k;
   }
   if(nk < 0) return false; // every slot busy: this basket stays, new trades wait

   SlotCtx fresh;
   CtxClear(fresh, sc, nk);
   fresh.used = false;
   if(sc)
   {
      fresh.st.lastEntryTime = gScalp.lastEntryTime;
      fresh.st.lastCloseTime = gScalp.lastCloseTime;
      gScalp.statusText = "PARKED (" + SlotTag(true, act) + ")";
      CtxSave(true, gScPark[act]);
      gScPark[act].used = true;
      gScAct = nk;
      CtxLoad(true, fresh);
      gScalp.statusText = "READY (" + SlotTag(true, nk) + ")";
   }
   else
   {
      fresh.st.lastEntryTime = gSwing.lastEntryTime;
      fresh.st.lastCloseTime = gSwing.lastCloseTime;
      gSwing.statusText = "PARKED (" + SlotTag(false, act) + ")";
      CtxSave(false, gSwPark[act]);
      gSwPark[act].used = true;
      gSwAct = nk;
      CtxLoad(false, fresh);
      gSwing.statusText = "READY (" + SlotTag(false, nk) + ")";
   }
   SaveSlotGV(sc, act);
   SaveCoreStateGV();
   SaveAdvHedgeStateGV();
   if(sc) SaveTrailPeakGV(gScalp); else SaveTrailPeakGV(gSwing);
   Print("[", SlotTag(sc, act), "] ", why, ": basket parked; new ", (sc ? "scalp" : "swing"), " trades use ", SlotTag(sc, nk));
   return true;
}

// panel: parked baskets per engine
string SlotSummary()
{
   int nSc = 0, nSw = 0;
   double plSc = 0.0, plSw = 0.0;
   for(int k = 0; k < SLOT_MAX; k++)
   {
      BasketInfo b;
      if(k != gScAct && gScPark[k].used && !FstIs(gScPark[k].st)) { GetBasketInfo(SlotMagic(true, k), b);  nSc++; plSc += b.netPL; } // v18.51: FAST has its own line
      if(k != gSwAct && gSwPark[k].used) { GetBasketInfo(SlotMagic(false, k), b); nSw++; plSw += b.netPL; }
   }
   string acc = (InpMaxDDPct > 0.0 && AccDDPct() >= InpMaxDDPct) ? (" | ACC DD " + DoubleToString(AccDDPct(), 0) + "% LOCK") : "";
   if(nSc + nSw == 0) return (gSlotPayBank > 0.0 ? " | BANK $" + DoubleToString(gSlotPayBank, 0) : "") + acc;
   return " | PARKED SC " + IntegerToString(nSc) + " $" + DoubleToString(plSc, 0) +
          " SW " + IntegerToString(nSw) + " $" + DoubleToString(plSw, 0) +
          (gSlotPayBank > 0.0 ? " BANK $" + DoubleToString(gSlotPayBank, 0) : "") + acc;
}

void SaveSlotBankGV() { if(InpPersistStateGV) GlobalVariableSet(CoreGvKey("SLOT_BANK"), gSlotPayBank); }

// v18.45: profit of closed baskets pays the worst losing leg of a parked basket.
// Pair close: the same lots of the basket's best opposite leg close too, so a 1:1 lock
// stays balanced. The bank only spends what profitable closes put in (net never below 0).
void SlotPayLosers()
{
   if(SlotParkedCount() == 0)
   {
      if(gSlotPayBank != 0.0) { gSlotPayBank = 0.0; SaveSlotBankGV(); }
      gPayFixTk = 0;
      return;
   }
   if(!IsTerminalTradeAllowed()) return;
   if(TimeCurrent() - gSlotPayT < 3) return;
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);

   // 1) finish a pair whose second half did not close
   if(gPayFixTk != 0)
   {
      gSlotPayT = TimeCurrent();
      if(!PositionSelectByTicket(gPayFixTk) || gPayFixLots < minLot || gPayFixTries >= 20) { gPayFixTk = 0; return; }
      double v = PositionGetDouble(POSITION_VOLUME);
      double t = MathMin(gPayFixLots, v), r = 0.0;
      gPayFixTries++;
      if(SafeTrimPositionLot(gPayFixMagic, gPayFixTk, v, t, r))
      {
         gSlotPayBank += r; // v18.46 fix: no clamp here, the first half's loss is already in the bank
         gPayFixLots -= t;
         if(gPayFixLots < stepLot * 0.5) gPayFixTk = 0;
         SaveSlotBankGV();
      }
      return;
   }

   double cush1 = SlipCushionUsd(1.0);
   if(LockPeelOnce(stepLot, minLot, cush1)) return; // v18.49 lock peel (net >= 0, needs no bank)
   if(gSlotPayBank <= MathMax(1.0, cush1 * minLot * 2.0)) return;

   // 2) worst losing leg (loss per lot) in any parked basket; v18.49: locked / unwinding baskets first
   ulong  lTk = 0, lMg = 0;
   double lPpl = 0.0, lVol = 0.0;
   int    lType = -1;
   ulong  kTk = 0, kMg = 0;
   double kPpl = 0.0, kVol = 0.0;
   int    kType = -1;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      ulong mg = (ulong)PositionGetInteger(POSITION_MAGIC);
      bool sc = false;
      int k = MagicSlot(mg, sc);
      if(k < 0 || k == (sc ? gScAct : gSwAct)) continue;
      if(!(sc ? gScPark[k].used : gSwPark[k].used)) continue;
      // v18.47: a fast-recovery trade that is not locked / unwinding is a live trade, not a loser to pay
      bool slotRec = sc ? (gScPark[k].frz || gScPark[k].rlPx > 0.0) : (gSwPark[k].frz || gSwPark[k].rlPx > 0.0);
      if(!slotRec && StringFind(PositionGetString(POSITION_COMMENT), "_FRC_") >= 0) continue;
      if(!slotRec && sc && FstIs(gScPark[k].st) && !gScPark[k].rcv) continue; // v18.51: a live FAST trade is not a loser yet
      double vol = PositionGetDouble(POSITION_VOLUME);
      double pl  = PositionGetDouble(POSITION_PROFIT) + (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP));
      if(vol <= 0.0 || pl >= 0.0) continue;
      double ppl = pl / vol;
      if(lTk == 0 || ppl < lPpl) { lTk = tk; lMg = mg; lPpl = ppl; lVol = vol; lType = (int)PositionGetInteger(POSITION_TYPE); }
      if(slotRec && (kTk == 0 || ppl < kPpl)) { kTk = tk; kMg = mg; kPpl = ppl; kVol = vol; kType = (int)PositionGetInteger(POSITION_TYPE); }
   }
   if(kTk != 0) { lTk = kTk; lMg = kMg; lPpl = kPpl; lVol = kVol; lType = kType; } // v18.49 bank pays locked first
   if(lTk == 0) return;

   // 3) best opposite leg of the same basket
   ulong  oTk = 0;
   double oPpl = 0.0, oVol = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != lMg || (int)PositionGetInteger(POSITION_TYPE) == lType) continue;
      double vol = PositionGetDouble(POSITION_VOLUME);
      if(vol <= 0.0) continue;
      double ppl = (PositionGetDouble(POSITION_PROFIT) + (InpSwapFreeMode ? 0.0 : PositionGetDouble(POSITION_SWAP))) / vol;
      if(oTk == 0 || ppl > oPpl) { oTk = tk; oPpl = ppl; oVol = vol; }
   }

   double costPerLot = -lPpl - ((oTk != 0) ? oPpl : 0.0) + cush1 * ((oTk != 0) ? 2.0 : 1.0);
   double x = (costPerLot > 0.0) ? (gSlotPayBank / costPerLot) : lVol;
   x = MathMin(x, lVol);
   if(oTk != 0) x = MathMin(x, oVol);
   x = FloorLotToStep(MathMin(x, MaxOrdLot()));
   // never leave a leg below the broker's min lot (both legs then close the same lots)
   if(x < lVol - stepLot * 0.5 && lVol - x < minLot) x = FloorLotToStep(lVol - minLot);
   if(oTk != 0 && x < oVol - stepLot * 0.5 && oVol - x < minLot) x = FloorLotToStep(oVol - minLot);
   if(x < minLot) return;

   gSlotPayT = TimeCurrent();
   double tL = x, rL = 0.0;
   if(!SafeTrimPositionLot(lMg, lTk, lVol, tL, rL)) return;
   gSlotPayBank += rL;
   double rO = 0.0;
   if(oTk != 0)
   {
      double tO = tL;
      if(SafeTrimPositionLot(lMg, oTk, oVol, tO, rO))
      {
         gSlotPayBank += rO;
         if(tO < tL - stepLot * 0.5) { gPayFixTk = oTk; gPayFixMagic = lMg; gPayFixLots = tL - tO; gPayFixTries = 0; }
      }
      else { gPayFixTk = oTk; gPayFixMagic = lMg; gPayFixLots = tL; gPayFixTries = 0; }
   }
   // v18.46 fix: no clamp to 0 here. If the second half is still pending, the bank stays below 0 until it
   // closes (else the bank would gain money that was never made); a small debt from slippage is paid
   // back by the next profitable closes.
   SaveSlotBankGV();
   gStatusText = "PROFIT PAYS PARKED LOSER: " + DoubleToString(tL, 2) + "L closed, net $" + DoubleToString(rL + rO, 2);
   Print(gStatusText, " | bank left $", DoubleToString(gSlotPayBank, 2));
}

int OnInit()
{
   CalibrateAssetProfile();
   if(InpUseFreezeLock && !gIsHedgingAccount && InpUseHedge)
      Print("WARNING: Netting account detected. Freeze-lock/independent hedge legs are unavailable; recovery must operate without position hedging.");
   if(InpMagicScalp == InpMagicSwing || (((long)InpMagicSwing - (long)InpMagicScalp) % 2) == 0 || InpMaxSingleLot < 0.0 ||
      InpMaxBasketLots < 0.0 || InpMaxCombinedLots < 0.0 ||
      InpMaxDailyDDPct < 0.0 || InpMaxPeakDDPct < 0.0 ||
      InpDcaMultiplier < 1.0 || InpHedgeMultiplier <= 0.0 || InpMaxDcaCount < 0 ||
      InpDcaStepUsd < 0.0 || InpLotIncrement < 0.0)
   {
      Print("INIT FAILED: Invalid magic numbers or risk/recovery inputs.");
      return INIT_PARAMETERS_INCORRECT;
   }
   // v18.56 SL / TP / breakeven / trail start
   if(InpFixedSL < 0.0 || InpFixedTP < 0.0 || InpBreakeven < 0.0)
   {
      Print("INIT FAILED: Fixed SL, Fixed TP and Breakeven must be 0 (off) or more.");
      return INIT_PARAMETERS_INCORRECT;
   }
   gStT0 = 0;
   // v18.57 risk maths
   if(InpRiskPct < 0.0 || InpRiskPct > 20.0 || InpMaxTotalRiskPct < 0.0)
   {
      Print("INIT FAILED: Risk % must be 0 to 20 and Max Total Risk % 0 (off) or more.");
      return INIT_PARAMETERS_INCORRECT;
   }
   gJolt = 0.0; gJoltT = 0; gRiskT = 0; gRiskCnt = -1;
   RnLoad();
   if(InpTrailStart < 0.0 && InpFixedTP <= 0.0) Print("NOTE: Trail Start -1 (off) needs a Fixed TP. The auto trail stays on.");
   if(!InpUseHedge && InpFixedSL <= 0.0) Print("NOTE: Hedge is OFF without a Fixed SL: the 1:1 lock stays on as protection.");
   if(InpFixedSL > 0.0 && InpUseDCA && InpDcaStepUsd >= InpFixedSL) Print("NOTE: the DCA step is not smaller than the Fixed SL: the SL comes first, no DCA.");
   // v18.41: sanity check for the former fixed settings (now inputs)
   if(MISS_BARS < 2 || MISS_MOVE_ATR <= 0.0 || BB_RANGE_BARS < 4 || BB_EXPIRY_BARS < 1 || BB_PULLBACK <= 0.0 || BB_PULLBACK >= 1.0 ||
      SW_STRONG_MTF < 1 || SW_STRONG_MTF > 10 || MISS_MIN_MTF < 1 || MISS_MIN_MTF > 10 || SCALP_CUT_FLIP_COUNT < 1 ||
      SW_RUN_ATR_MULT <= 0.0 || SW_RUN_GIVEBACK <= 0.0 || SW_RUN_GIVEBACK >= 100.0 || SW_RUN_FLIP_GIVEBACK <= 0.0 ||
      SW_RUN_FLIP_GIVEBACK >= 100.0 || SW_PYR_MAX < 0 || SW_PYR_LOT_FRAC <= 0.0 || UNWIND_STAGE1_FRAC <= 0.0 ||
      UNWIND_STAGE1_FRAC > 1.0 || ATR_STEP_MULT_SCALP <= 0.0 || ATR_STEP_MULT_SWING <= 0.0 || InpProfitRetracePct <= 0.0 ||
      InpProfitRetracePct >= 100.0 || InpTightFlipRetracePct <= 0.0 || InpTightFlipRetracePct >= 100.0 ||
      InpSwingBayesThreshold <= 0.0 || InpSwingBayesThreshold > 1.0 || InpFridayGuardHourUTC < 0 || InpFridayGuardHourUTC > 23)
   {
      Print("INIT FAILED: an advanced input (groups 8-15) is out of range. Check the journal values.");
      return INIT_PARAMETERS_INCORRECT;
   }
   // v18.42 range check for the SMC pack / learning inputs
   if(InpSmcMinScore < 0 || InpSmcMinScore > 4 || InpSmcFractal < 1 || InpSmcFractal > 5 || InpSmcPoiBars < 5 ||
      InpSmcObMaxAge < 1 || InpSmcFvgMinAtr < 0.0 || InpSmcMaxPerSession < 0 || InpKillzoneMin < 15 ||
      InpOrbWindowMin < 30 || InpOrbBodyAtr <= 0.0 || InpOteMinLegAtr <= 0.0 || InpEqTolAtr <= 0.0 ||
      InpNewsContWinMin <= MX_NEWS_AFTER_MIN || InpNewsSpikeAtr <= 0.0 || InpHighProbMinSetups < 2 ||
      InpHighProbLot < 0.0 || InpFastLot < 0.0 || InpHighProbLegs < 0 || InpLrnMinTrades < 1 || InpTrailTuneMin <= 0.0 || InpTrailTuneMax >= 100.0 ||
      InpTrailTuneMin >= InpTrailTuneMax || InpDailyProfitLockPct < 0.0)
   {
      Print("INIT FAILED: an SMC pack / learning input (groups 16-17) is out of range. Check the journal values.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpMaxDDPct < 0.0 || InpMaxDDPct >= 100.0 || InpFastMaxDDPct < 0.0 || InpFastMaxDDPct >= 100.0) // v18.46, v18.53
   {
      Print("INIT FAILED: Max DD % and FAST Max DD % must be 0 (off) .. 99.");
      return INIT_PARAMETERS_INCORRECT;
   }
   // v18.43 range check for group 18
   if(InpMaxSpreadPts < 0 || InpBiasMinAgree < 1 || InpBiasMinAgree > 3 || InpBiasScalpCoolSec < 0 || InpScalpWaitSec < 0 || InpTrendTrailPct <= 0.0 || InpTrendTrailPct >= 95.0 || InpTrendMinMtf < 1 || InpTrendMinMtf > 10 || InpTrendReleaseMin < 0 || InpSwingWaitSec < 0 || InpPyrWaitSec < 0 || InpRunPyrWaitSec < 0 || InpPyrStepAtr < 0.0 || InpBiasReScalpMult < 1.0 ||
      InpPplMinNetUsd < 0.0 || InpPplCooldownSec < 0 || InpAdrDays < 3 || InpAdrDays > 60 || InpRoomNoEntryAdrPct < 0.0 ||
      InpRoomTightAtr < 0.0 || InpRoomWideAtr <= InpRoomTightAtr || InpRoomTrailStep < 0.0 || InpRoomTrailStep >= 50.0 ||
      InpLiqPartialPct <= 0.0 || InpLiqPartialPct > 90.0 || InpLiqTolAtr < 0.0 || InpSesPrimeLotMult <= 0.0 ||
      InpSesAsiaLotMult <= 0.0 || InpEqgLookback < 1 || InpEqgLookback > 50 || InpEqgMaxLosses < 1 ||
      InpEqgMaxLosses > InpEqgLookback || InpEqgLotMult <= 0.0 || InpEqgLotMult > 1.0 || InpPplPartHoldSec < 0)
   {
      Print("INIT FAILED: a bias / trend room / guard input (group 18) is out of range. Check the journal values.");
      return INIT_PARAMETERS_INCORRECT;
   }
   ArrayInitialize(gPplLastT, 0);
   ArrayInitialize(gEntRoom, -1.0);
   ArrayInitialize(gEntSesStr, 0);
   ArrayInitialize(gLastTrailPct, 0.0);
   ArrayInitialize(gPplDcaHold, 0);
   if(MQLInfoInteger(MQL_TESTER) != 0 && InpUseSmcPack && InpSmcNewsCont)
      Print("NOTE: NEWS_CONT needs the economic calendar, which the Strategy Tester does not provide. It works live only.");
   ZeroMemory(gArmSes);
   ZeroMemory(gArmSb);
   ZeroMemory(gOrbNy);
   ZeroMemory(gOrbLdn);
   ArrayInitialize(gTtDir, 0);
   ArrayInitialize(gTtPx, 0.0);
   ArrayInitialize(gTtAtr, 0.0);
   ArrayInitialize(gTtT, 0);
   gOrbNy.day  = -1;
   gOrbLdn.day = -1;
   // v18.45: engine slots (slot k magic = engine magic + 2k); restore the slot new trades use
   for(int sk = 0; sk < SLOT_MAX; sk++) { gScPark[sk].used = false; gSwPark[sk].used = false; }
   gScAct = 0; gSwAct = 0;
   if(InpPersistStateGV && GlobalVariableCheck(CoreGvKey("SC_ACT"))) gScAct = (int)MathRound(GlobalVariableGet(CoreGvKey("SC_ACT")));
   if(InpPersistStateGV && GlobalVariableCheck(CoreGvKey("SW_ACT"))) gSwAct = (int)MathRound(GlobalVariableGet(CoreGvKey("SW_ACT")));
   if(gScAct < 0 || gScAct >= SLOT_MAX) gScAct = 0;
   if(gSwAct < 0 || gSwAct >= SLOT_MAX) gSwAct = 0;
   InitBasketState(gScalp, SlotMagic(true,  gScAct), SlotTag(true,  gScAct), true);
   InitBasketState(gSwing, SlotMagic(false, gSwAct), SlotTag(false, gSwAct), false);
   InitAdaptiveTagWeights();

   ArrayInitialize(gTickDirs, 0);
   ArrayInitialize(gMtfEmaDir, 0);
   ArrayInitialize(gWickTfDir, 0);
   ArrayInitialize(gWickTfAtEma21, false);

   gDayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   gPeakEquity     = gDayStartEquity;
   gDayStartTime   = TimeCurrent(); // v18.43 (replaced by the saved value when today's state is restored)
   gDayDepSeen     = 0.0;
   MqlDateTime initDT;
   TimeToStruct(TimeCurrent(), initDT);
   gLastDayKey = initDT.year * 10000 + initDT.mon * 100 + initDT.day;

   LoadCoreStateGV();
   LoadAdvHedgeStateGV();
   // v18.39 compounding start balance (kept across restarts)
   if(InpCompoundStartBal > 0.0) gCmpStartBal = InpCompoundStartBal;
   else
   {
      string ck = CoreGvKey("CMP_BAL");
      if(InpPersistStateGV && GlobalVariableCheck(ck) && GlobalVariableGet(ck) > 0.0) gCmpStartBal = GlobalVariableGet(ck);
      else { gCmpStartBal = AccountInfoDouble(ACCOUNT_BALANCE); if(InpPersistStateGV) GlobalVariableSet(ck, gCmpStartBal); }
   }

   if(InpUseDomOrderbook) gDomSubscribed = MarketBookAdd(_Symbol);

   UpdateKalmanFilter();
   UpdateGarchAndHmm();
   UpdateMonteCarloProb();
   UpdateSessionsAndRanges();
   UpdateInstitutionalVolumeSuite();
   UpdateMtfEma21Matrix();
   UpdateMtfWickTrendMatrix();
   RefreshBasketCache();
   ReconstructZoneState(gScalp);
   ReconstructZoneState(gSwing);
   ReconcilePersistedBasketState(gScalp);
   ReconcilePersistedBasketState(gSwing);
   if(InpPersistStateGV && GlobalVariableCheck(CoreGvKey("SLOT_BANK"))) gSlotPayBank = GlobalVariableGet(CoreGvKey("SLOT_BANK")); // v18.46: a debt is kept
   if(InpPersistStateGV && GlobalVariableCheck(CoreGvKey("HPS_B"))) gHpSigTimeB = (datetime)GlobalVariableGet(CoreGvKey("HPS_B"));
   if(InpPersistStateGV && GlobalVariableCheck(CoreGvKey("HPS_S"))) gHpSigTimeS = (datetime)GlobalVariableGet(CoreGvKey("HPS_S"));
   FstInit();   // v18.51 third engine
   LoadHppGV(); // v18.46 A
   LoadPbGV();  // v18.46 B
   ImInit();    // v18.46 C
   LoadSlotsGV(true);  // v18.45: parked baskets of earlier runs
   LoadSlotsGV(false);
   ManageParkedSlots(true, 2);
   ManageParkedSlots(false, 2);
   SaveCoreStateGV();
   SaveAdvHedgeStateGV();

   gOfBnSym = (gIsCrypto && InpUseBinanceCrypto) ? OfBinanceSymbol() : "";
   if(MQLInfoInteger(MQL_TESTER) == 0) MxInitDxy(); // v18.28
   EventSetTimer(1); // v18.27: 1 s timer; heavy models still every 15 s
   gStatusText = "V.1.1 Ready [" + gAssetProfile + "]";
   UpdatePanel(true);

   Print("ULTIMATE QUANT SMC v18.24 Initialized on ", _Symbol,
         " Profile=", gAssetProfile, " RescueBank=$", DoubleToString(gScalpRescueBank, 2));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(gDomSubscribed) MarketBookRelease(_Symbol);
   if(gFsPendSlot >= 0) FstPendDelete(); // v18.51: no FAST stop order without the EA
   SaveCoreStateGV();
   SaveAdvHedgeStateGV();
   ObjectsDeleteAll(0, gPrefix);
}

void OnBookEvent(const string &symbol)
{
   if(symbol == _Symbol) UpdateDomOrderbook();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;

   if(sparam == gPrefix + "BTN_PAUSE")
   {
      gTradingPaused = !gTradingPaused;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      SaveCoreStateGV();
      gStatusText = gTradingPaused ? "PAUSED BY USER" : "RESUMED BY USER";
      UpdatePanel(true);
   }
   else if(sparam == gPrefix + "BTN_CLOSE")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      FstPendDelete(); gFsDir = 0; gFsWinDir = 0; // v18.51
      CloseBasketSafe(gScalp, "MANUAL CLOSE ALL");
      CloseBasketSafe(gSwing, "MANUAL CLOSE ALL");
      ManageParkedSlots(true, 1);  // v18.45: parked baskets too
      ManageParkedSlots(false, 1);
      UpdatePanel(true);
   }
   else if(sparam == gPrefix + "BTN_FAST") // v18.51: new FAST trades on / off (open ones keep their management)
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      gFastOn = !gFastOn;
      if(!gFastOn) { FstPendDelete(); gFsDir = 0; gFsWinDir = 0; }
      gFsTxt = gFastOn ? "READY" : "OFF (button)";
      FstSaveGV();
      gStatusText = gFastOn ? "FAST ENGINE ON BY USER" : "FAST ENGINE OFF BY USER";
      UpdatePanel(true);
   }
   else if(sparam == gPrefix + "BTN_BUYONLY" || sparam == gPrefix + "BTN_SELLONLY" || sparam == gPrefix + "BTN_BOTH")
   {
      // v18.43 side switch
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      gSideMode = (sparam == gPrefix + "BTN_BUYONLY") ? 1 : ((sparam == gPrefix + "BTN_SELLONLY") ? -1 : 0);
      gSideDay  = (gSideMode != 0) ? SrvDayStart() : 0; // valid until today's market close
      SaveCoreStateGV();
      gStatusText = "SIDE: " + SideName() + " (BY USER)";
      Print("Side switch: ", SideName());
      UpdatePanel(true);
   }
   else if(sparam == gPrefix + "BTN_RESET")
   {
      // v18.24 FIX4: manual reset of the DD halt. Peak and day-start equity restart from now.
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      gPeakEquity     = eq;
      gDayStartEquity = eq;
      gDayStartTime   = TimeCurrent(); // v18.43
      gDayDepSeen     = 0.0;
      gDailyHalted    = false;
      gDayProfitLocked = false;        // v18.43: RESET HALT also clears the day profit lock
      gDayLockPct      = 0.0;
      SaveCoreStateGV();
      gStatusText = "HALT + DAY LOCK RESET BY USER";
      UpdatePanel(true);
   }
}

void OnTimer()
{
   gTimerSec++;
   if(gTimerSec % 15 == 1)
   {
      UpdateSessionsAndRanges();
      UpdateGarchAndHmm();
      UpdateMonteCarloProb();
      UpdateMtfEma21Matrix();
      UpdateMtfWickTrendMatrix();
      UpdateInstitutionalVolumeSuite();
   }
   OfOnTimer(gTimerSec); // v18.27 order flow suite
   MxOnTimer(gTimerSec); // v18.28 news & macro
   NcPoll();             // v18.48 news engine: 1-second calendar reader
   if(gTimerSec % 2 == 0) MxDrawPanel();
   UpdatePanel(true);
}

//+------------------------------------------------------------------+
//| v18.47 FAST RECOVERY (built in). While any basket is 1:1 locked,  |
//| one extra base-lot trade goes with a confirmed trend (fresh HP    |
//| signal, or HMM TREND + 7/10 TF; M5 past EMA21 that way). It opens |
//| in a free slot as a parked basket, so the engines' own baskets    |
//| and normal trades are untouched, and exits on the normal trail.   |
//| Its whole profit goes to the bank that pays locked / parked       |
//| losers. DD guard: it never gets DCA; one recovery step against -> |
//| it locks 1:1 at once; not opened while the account is at or over  |
//| Max DD; one at a time.                                            |
//+------------------------------------------------------------------+
bool AnyBasketLocked()
{
   if(IsBasketFreezeLocked(gScalp) || IsBasketFreezeLocked(gSwing)) return true;
   for(int k = 0; k < SLOT_MAX; k++)
   {
      if(k != gScAct && gScPark[k].used && gScPark[k].frz) return true;
      if(k != gSwAct && gSwPark[k].used && gSwPark[k].frz) return true;
   }
   return false;
}

// a fast-recovery basket of this EA is open (live, locked or unwinding): only one at a time
bool FrcOpen()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      bool isSc = false;
      if(MagicSlot((ulong)PositionGetInteger(POSITION_MAGIC), isSc) < 0) continue;
      if(StringFind(PositionGetString(POSITION_COMMENT), "_FRC_") >= 0) return true;
   }
   return false;
}

datetime gFrcTryT = 0; // last failed fast-recovery order (own timer, so locks / relocks are never delayed)

void FastRecoveryEntry()
{
   if(!InpUseFreezeLock || !gIsHedgingAccount || gTradingPaused) return;
   bool sc = !SwingOn(); // swing engine (looser trail); scalp only when swing is off
   if(sc && !ScalpOn()) return;
   if((TimeCurrent() - gLastOrderFailTime) < 10 || (TimeCurrent() - gFrcTryT) < 30) return;
   if(MaxDDStop()) return; // DD guard: no new risk at Max DD
   if(gMxBlock || IsFridayGuardWindow()) return;              // DD guard: not into news / the weekend
   if(!AnyBasketLocked() || FrcOpen()) return;
   if(!IsTradeExecutionAllowed() || !IsSpreadAcceptable()) return;

   datetime now = TimeCurrent();
   int dir = 0;
   if(gHpSigTimeB > gHpSigTimeS && now - gHpSigTimeB <= FRC_HP_FRESH_SEC) dir = 1;
   else if(gHpSigTimeS > gHpSigTimeB && now - gHpSigTimeS <= FRC_HP_FRESH_SEC) dir = -1;
   else if(gHmmState == HMM_TRENDING)
   {
      if(MtfInDir(1) >= InpTrendMinMtf) dir = 1;
      else if(MtfInDir(-1) >= InpTrendMinMtf) dir = -1;
   }
   if(dir == 0 || !SideAllowed(dir)) return;
   double e5 = CalcFastEma(PERIOD_M5, 21, 1), c5 = iClose(_Symbol, PERIOD_M5, 1);
   if(e5 <= 0.0 || ((dir > 0) ? (c5 <= e5) : (c5 >= e5))) return;

   double lot = FloorLotToStep(CalcBaseLot(sc));
   if(lot <= 0.0) return;
   ENUM_ORDER_TYPE t = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(t, lot * 2.0)) return; // room for this trade and one normal trade after it
   int act = sc ? gScAct : gSwAct;
   int nk = -1;
   for(int k = 0; k < SLOT_MAX && nk < 0; k++)
   {
      if(k == act) continue;
      if(sc ? gScPark[k].used : gSwPark[k].used) continue;
      if(sc && k == gFsPendSlot) continue; // v18.51: a FAST stop order waits there
      BasketInfo fb;
      GetBasketInfo(SlotMagic(sc, k), fb);
      if(fb.totalCount == 0) nk = k;
   }
   if(nk < 0 || !CanAddExposure(SlotMagic(sc, nk), lot)) return;

   trade.SetExpertMagicNumber(SlotMagic(sc, nk));
   SetAutoFilling(_Symbol);
   double got = SendSplitMarket(dir, lot, SlotTag(sc, nk) + "_FRC_" + (dir > 0 ? "B" : "S"));
   gBasketCacheValid = false;
   if(got <= 0.0) { gFrcTryT = TimeCurrent(); return; }
   if(sc)
   {
      CtxClear(gScPark[nk], true, nk);
      gScPark[nk].used = true; gScPark[nk].st.lastEntryTime = now; gScPark[nk].st.entryTag = "FRC"; gScPark[nk].st.statusText = "FAST RECOVERY";
   }
   else
   {
      CtxClear(gSwPark[nk], false, nk);
      gSwPark[nk].used = true; gSwPark[nk].st.lastEntryTime = now; gSwPark[nk].st.entryTag = "FRC"; gSwPark[nk].st.statusText = "FAST RECOVERY";
   }
   SaveSlotGV(sc, nk);
   gStatusText = "FAST RECOVERY " + SlotTag(sc, nk) + " " + (dir > 0 ? "BUY " : "SELL ") + DoubleToString(got, 2) + "L (profit pays locked losers)";
   EaNotify(gStatusText);
   DrawSignalArrow("FRC", dir, (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
}

//+------------------------------------------------------------------+
//| v18.51 THIRD ENGINE: FAST SCALPER (built in, panel button FAST)   |
//| The scalp and swing engines are untouched. FAST opens base-lot    |
//| trades in its own slots (own magic) and closes the whole basket   |
//| the moment it is in profit after commission and half a spread for |
//| slippage. No SL, no TP, never closed in loss: a losing FAST trade |
//| gets the scalp recovery (DCA / hedge / 1:1 lock).                 |
//| Entries: BURST   tick move in 10 s, held 1.5 s, M5 structure      |
//|          LEVEL   broker stop order just past an unbroken M5 swing |
//|                  in the M15 structure direction                   |
//|          REENTRY after a quick win, M5 structure + tape agree     |
//| Lot: fixed (InpFastLot), entry and DCA. Limit: 20 FAST trades     |
//| open (locked baskets not counted). DD guard: one unlocked FAST    |
//| basket at a time, no new FAST trade while the account is at Max   |
//| DD or the FAST loss is at FAST Max DD %.                          |
//+------------------------------------------------------------------+
int FstIx(string tag)
{
   if(StringFind(tag, "FAST") != 0) return -1;
   if(StringFind(tag, "LEVEL") > 0) return 1;
   return (StringFind(tag, "REENTRY") > 0) ? 2 : 0;
}
string FstTag(int s)    { return (s == 1) ? "FAST_LEVEL" : ((s == 2) ? "FAST_REENTRY" : "FAST_BURST"); }
string FstMark(int s)   { return (s == 1) ? "_FSTL_" : ((s == 2) ? "_FSTR_" : "_FSTT_"); } // order comment
bool   FstIs(const BasketState &st) { return (st.isScalp && FstIx(st.entryTag) >= 0); }

// setup of the FAST trade open under this magic (order comment), -1 = none
int FstSetupOf(ulong magic)
{
   for(int s = 0; s < 3; s++) if(BasketHasTag(magic, FstMark(s))) return s;
   return -1;
}

void FstSaveGV()
{
   if(!InpPersistStateGV) return;
   GlobalVariableSet(CoreGvKey("FAST_ON"), gFastOn ? 1.0 : 0.0);
   for(int s = 0; s < 3; s++)
   {
      GlobalVariableSet(CoreGvKey("FSN" + IntegerToString(s)), (double)gFsN[s]);
      GlobalVariableSet(CoreGvKey("FSQ" + IntegerToString(s)), (double)gFsQ[s]);
   }
   GlobalVariableSet(CoreGvKey("FSH"), gFsHold);
   GlobalVariableSet(CoreGvKey("FSS"), gFsSpr);
   GlobalVariableSet(CoreGvKey("FSO"), (double)gFsOpens);
   GlobalVariableSet(CoreGvKey("FSP"), gFsBooked);
}

double FstGv(string k, double def)
{
   string key = CoreGvKey(k);
   return (InpPersistStateGV && GlobalVariableCheck(key)) ? GlobalVariableGet(key) : def;
}

void FstInit()
{
   gFastOn = (FstGv("FAST_ON", 1.0) > 0.5); // default ON
   for(int s = 0; s < 3; s++)
   {
      gFsN[s] = (int)MathRound(FstGv("FSN" + IntegerToString(s), 0.0));
      gFsQ[s] = (int)MathRound(FstGv("FSQ" + IntegerToString(s), 0.0));
   }
   gFsHold   = FstGv("FSH", 0.0);
   gFsSpr    = FstGv("FSS", 0.0);
   gFsOpens  = (int)MathRound(FstGv("FSO", 0.0));
   gFsBooked = FstGv("FSP", 0.0);
   ArrayInitialize(gFsLog, 0);
   gFsDir = 0; gFbCand = 0; gFsWinDir = 0; gFsLv = 0.0; gFsLvDir = 0; gFsLvDone = 0.0;
   gFsPendSlot = -1; gFsPendDir = 0;
   gFsTxt = "READY";
}

// open FAST baskets: live = not hedged / locked / unwinding
void FstCount(int &live, int &locked, double &pl)
{
   live = 0; locked = 0; pl = 0.0;
   for(int k = 0; k < SLOT_MAX; k++)
   {
      if(k == gScAct || !gScPark[k].used || !FstIs(gScPark[k].st)) continue;
      BasketInfo b;
      GetBasketInfo(SlotMagic(true, k), b);
      if(b.totalCount == 0) continue;
      pl += b.netPL;
      if(gScPark[k].frz || gScPark[k].rlPx > 0.0 || (b.buyLots > 0.0 && b.sellLots > 0.0)) locked++;
      else live++;
   }
}

// orders one lot size takes (a lot above the broker's max volume is split)
int FstParts(double lots)
{
   double mx = MaxOrdLot();
   if(lots <= 0.000001) return 0;
   return (mx > 0.0) ? (int)MathCeil(lots / mx - 1e-9) : 1;
}

// v18.52: FAST trades open now, every leg. v18.53: a locked basket (1:1, or unlocked in steps behind its
// relock guard) does not count; pend = with a waiting stop order
int FstOpenTrades(bool pend)
{
   int n = 0;
   for(int k = 0; k < SLOT_MAX; k++)
   {
      if(k == gScAct || !gScPark[k].used || !FstIs(gScPark[k].st)) continue;
      if(gScPark[k].frz || gScPark[k].rlPx > 0.0) continue;
      BasketInfo b;
      GetBasketInfo(SlotMagic(true, k), b);
      n += b.totalCount;
   }
   if(pend && gFsPendSlot >= 0) n += FstParts(FstLot());
   return n;
}

// one more leg in a FAST basket / a new FAST trade: still inside the limit?
bool FstLegRoom(double lot) { return (FstOpenTrades(true) + FstParts(lot) <= FS_MAX_TRADES); }
bool FstEntryRoom()         { return (FstOpenTrades(false) + FstParts(FstLot()) <= FS_MAX_TRADES); }

// v18.53: open loss of every FAST basket (locked ones too) as % of balance
double FstDDPct()
{
   int    live = 0, locked = 0;
   double pl = 0.0, bal = AccountInfoDouble(ACCOUNT_BALANCE);
   FstCount(live, locked, pl);
   return (bal > 0.0 && pl < 0.0) ? -pl / bal * 100.0 : 0.0;
}
bool FstDDHit() { return (InpFastMaxDDPct > 0.0 && FstDDPct() >= InpFastMaxDDPct); }

// v18.52: booked $ of a FAST basket since it opened: every deal of its trades (quick close, harvest,
// trims, pair closes). The entry commission of a trade still open is in the open P/L, not here.
double FstBookedOf(ulong magic, datetime from, bool &ok)
{
   ok = false;
   if(from <= 0 || !HistorySelect(from, TimeCurrent() + 86400)) return 0.0;
   long   ids[];
   int    n = 0;
   double sum = 0.0;
   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong deal = HistoryDealGetTicket(i);
      if(deal == 0 || HistoryDealGetString(deal, DEAL_SYMBOL) != _Symbol) continue;
      long id   = HistoryDealGetInteger(deal, DEAL_POSITION_ID);
      bool isIn = (HistoryDealGetInteger(deal, DEAL_ENTRY) == DEAL_ENTRY_IN);
      bool mine = false;
      if(isIn && (ulong)HistoryDealGetInteger(deal, DEAL_MAGIC) == magic)
      {
         ArrayResize(ids, n + 1);
         ids[n] = id;
         n++;
         mine = true;
      }
      for(int j = 0; j < n && !mine; j++) if(ids[j] == id) mine = true;
      if(!mine || (isIn && PositionSelectByTicket((ulong)id))) continue;
      sum += HistoryDealGetDouble(deal, DEAL_PROFIT) + HistoryDealGetDouble(deal, DEAL_COMMISSION) +
             HistoryDealGetDouble(deal, DEAL_SWAP) + HistoryDealGetDouble(deal, DEAL_FEE);
   }
   ok = (n > 0);
   return sum;
}

// booked so far in FAST baskets that are still open (panel; read again every 10 s or after a close)
double FstOpenBooked()
{
   if(gFsPartT > 0 && TimeCurrent() - gFsPartT < 10 && gFsPartKey == gFsBooked) return gFsPartUsd;
   gFsPartT   = TimeCurrent();
   gFsPartKey = gFsBooked;
   gFsPartUsd = 0.0;
   for(int k = 0; k < SLOT_MAX; k++)
   {
      if(k == gScAct || !gScPark[k].used || !FstIs(gScPark[k].st)) continue;
      if(!gScPark[k].rcv && !gScPark[k].wasLock && !gScPark[k].frz && gScPark[k].rlPx <= 0.0) continue; // nothing booked before a DCA / lock
      BasketInfo b;
      GetBasketInfo(SlotMagic(true, k), b);
      if(b.totalCount == 0) continue;
      bool ok = false;
      gFsPartUsd += FstBookedOf(SlotMagic(true, k), gScPark[k].st.lastEntryTime, ok);
   }
   return gFsPartUsd;
}

// removes every waiting FAST stop order
void FstPendDelete()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      bool sc = false;
      if(MagicSlot((ulong)OrderGetInteger(ORDER_MAGIC), sc) < 0 || !sc) continue;
      if(StringFind(OrderGetString(ORDER_COMMENT), "_FST") >= 0) trade.OrderDelete(tk);
   }
   gFsPendSlot = -1;
   gFsPendDir  = 0;
}

// a free slot from the top, so it never meets the slots the scalp engine parks into (lowest first)
int FstFreeSlot()
{
   for(int k = SLOT_MAX - 1; k >= SLOT_MAX - FS_SLOTS; k--)
   {
      if(k == gScAct || k == gFsPendSlot || gScPark[k].used) continue;
      BasketInfo b;
      GetBasketInfo(SlotMagic(true, k), b);
      if(b.totalCount == 0) return k;
   }
   return -1;
}

// a FAST trade is open in slot k: it gets the parked-basket management from now on
void FstOpened(int k, int d, int setup, double lots)
{
   BasketInfo nb;
   GetBasketInfo(SlotMagic(true, k), nb);
   datetime openT = TimeCurrent();
   if(nb.firstOpenTime > 0 && nb.firstOpenTime < openT) openT = nb.firstOpenTime; // a stop order filled earlier
   CtxClear(gScPark[k], true, k);
   gScPark[k].used             = true;
   gScPark[k].entLx            = LxPack(d); // learning tags for the journal
   gScPark[k].st.lastEntryTime = openT;
   gScPark[k].st.entryTag      = FstTag(setup);
   gScPark[k].st.statusText    = FstTag(setup);
   SaveSlotGV(true, k);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   gFsSpr += (ask - bid) * MoneyPerPriceUnit(lots);
   gFsOpens++;
   gFsLogH = (gFsLogH + 1) % FS_LOG;
   gFsLog[gFsLogH] = TimeCurrent();
   gFsDir = 0;
   FstSaveGV();
   gStatusText = FstTag(setup) + (d > 0 ? " BUY " : " SELL ") + DoubleToString(lots, 2) + "L";
   Print("[", SlotTag(true, k), "] ", gStatusText);
   DrawSignalArrow(FstTag(setup), d, (d > 0) ? ask : bid);
}

// filled stop orders (also after a restart): take the trade over. Runs even while FAST is off.
void FstAdopt()
{
   if(gFsPendSlot < 0 && TimeCurrent() == gFsScanT) return; // once a second without a waiting order
   gFsScanT = TimeCurrent();
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      ulong mg = (ulong)PositionGetInteger(POSITION_MAGIC);
      bool  sc = false;
      int   k  = MagicSlot(mg, sc);
      if(k < 0 || !sc || k == gScAct || gScPark[k].used) continue;
      if(k != gFsPendSlot && StringFind(PositionGetString(POSITION_COMMENT), "_FST") < 0) continue;
      int    d  = ((int)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double v  = GetMagicOpenLots(mg);
      int    s  = FstSetupOf(mg);
      gFsLvDone = gFsPendLv; // one trade per level
      FstPendDelete();       // the rest of a split stop order
      gBasketCacheValid = false;
      FstOpened(k, d, (s >= 0) ? s : 1, v);
      return;
   }
   if(gFsPendSlot >= 0) return;
   for(int i = OrdersTotal() - 1; i >= 0; i--) // a stop order nobody waits for (failed delete)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      bool sc = false;
      if(MagicSlot((ulong)OrderGetInteger(ORDER_MAGIC), sc) >= 0 && sc &&
         StringFind(OrderGetString(ORDER_COMMENT), "_FST") >= 0) { FstPendDelete(); return; }
   }
}

// $ the basket must show before it is closed: exit commission (as large as the entry one), swap the
// basket P/L does not show (v18.52) and half a spread, so the booked result is a real profit
double FstTarget(ulong magic, const BasketInfo &b)
{
   double comm = 0.0, swp = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      if(InpSwapFreeMode) swp += PositionGetDouble(POSITION_SWAP);
      comm += MathAbs(GetPositionEntryCommission((ulong)PositionGetInteger(POSITION_IDENTIFIER)));
   }
   return MathMax(0.10, comm + MathMax(0.0, -swp) + FS_CUSHION * SlipCushionUsd(b.buyLots + b.sellLots));
}

// in profit -> close the whole basket at once
bool FstQuickClose(BasketState &st, const BasketInfo &b)
{
   double pend = gPendingClosePLScalp; // booked by a close that is not finished yet
   if(b.netPL + pend <= 0.0) return false;
   if(MathAbs(pend) < 0.000001 && b.netPL < FstTarget(st.magic, b)) return false;
   if(!IsTerminalTradeAllowed()) return false;
   if(GetBasketRelockPrice(st) > 0.0) RlkPendDelete(st.magic);
   CloseBasketSafe(st, "FAST QUICK PROFIT");
   return true;
}

// statistics + the re-entry flag; called from CloseBasketSafe before the recovery flags are cleared
void FstOnClose(const BasketState &st, string reason, double pl, int dir, datetime openT)
{
   int s = FstIx(st.entryTag);
   if(s < 0) return;
   double hold  = (openT > 0) ? (double)(TimeCurrent() - openT) : 0.0;
   bool   clean = (pl > 0.0 && !gScRcv && !gScWasLock);
   gFsN[s]++;
   if(clean && hold <= FS_QUICK_SEC) gFsQ[s]++;
   gFsHold   += hold;
   bool   ok  = false;
   double tot = FstBookedOf(st.magic, (st.lastEntryTime > 0) ? st.lastEntryTime : openT, ok);
   gFsBooked += ok ? tot : pl; // v18.52: with everything booked before the final close
   if(clean && dir != 0 && StringFind(reason, "FAST") == 0) { gFsWinDir = dir; gFsWinT = TimeCurrent(); }
   FstSaveGV();
}

// new M1 candle: nearest M5 swing price has not traded through, in the M15 structure direction
void FstLevels()
{
   gFsLv = 0.0; gFsLvDir = 0;
   gFsAtr5 = CalcFastAtr(PERIOD_M5, 14);
   int d = StructDirC(PERIOD_M15);
   if(d == 0) return;
   double p[];
   int    ix[];
   int n = SmcSwings(PERIOD_M5, 60, d > 0, p, ix, 6);
   for(int s = 0; s < n; s++)
   {
      int e = (d > 0) ? iHighest(_Symbol, PERIOD_M5, MODE_HIGH, ix[s], 0) : iLowest(_Symbol, PERIOD_M5, MODE_LOW, ix[s], 0);
      if(e < 0) continue;
      bool whole = (d > 0) ? (iHigh(_Symbol, PERIOD_M5, e) < p[s]) : (iLow(_Symbol, PERIOD_M5, e) > p[s]);
      if(whole && (gFsLv <= 0.0 || ((d > 0) ? (p[s] < gFsLv) : (p[s] > gFsLv)))) gFsLv = p[s];
   }
   if(gFsLv > 0.0) gFsLvDir = d;
}

// tape direction: 1 buyers, -1 sellers, 0 even or too few ticks
int FstTape()
{
   if(gTickCount < 20) return 0;
   return (gTapeBuyPct >= FS_TAPE) ? 1 : ((gTapeBuyPct <= 100.0 - FS_TAPE) ? -1 : 0);
}

void FstSignal(int setup, int d, bool pullback)
{
   int other = (gFsDir != 0) ? gFsDir : gFsPendDir;
   if(other != 0 && other != d) // two signals against each other: the tape decides, even tape = the burst
   {
      int t = FstTape();
      if((t != 0) ? (t != d) : (setup != 0)) return;
   }
   if(gFsDir == d && !gFsPb) return;
   gFsDir = d; gFsSetup = setup; gFsPb = pullback;
   gFsMs  = gShkMs[gShkHead]; gFsSprMs = 0;
   gFsPx  = (d > 0) ? gShkAsk[gShkHead] : gShkBid[gShkHead];
}

// tick burst, faster than TICK_MOM: 0.5 x ATR(M1) in 10 s (x 0.8 in London / New York), held 1.5 s
void FstBurst()
{
   if(gShkCnt < 3) return;
   long   ms  = gShkMs[gShkHead];
   double bid = gShkBid[gShkHead], ask = gShkAsk[gShkHead];
   if(bid <= 0.0 || ask <= 0.0) return;
   if(gFbCand != 0)
   {
      double p = (gFbCand > 0) ? bid : ask;
      if((gFbCand > 0 && p > gFbPeak) || (gFbCand < 0 && p < gFbPeak)) gFbPeak = p;
      double full = MathAbs(gFbPeak - gFbPx0);
      double kept = (gFbCand > 0) ? p - gFbPx0 : gFbPx0 - p;
      if(full <= 0.0 || kept < TM_KEEP_FRAC * full) { gFbCand = 0; gFbMs = ms; return; } // faded
      if(ms - gFbCandMs < FS_HOLD_MS) return;
      int d = gFbCand;
      gFbCand = 0;
      gFbMs   = ms;
      if(StructDirC(PERIOD_M5) == d) FstSignal(0, d, false);
      return;
   }
   if(gShkDir != 0) return; // a news shock has its own signal
   double a1 = gShkAtr1, a15 = GetAtrM15();
   if(a1 <= 0.0 || a15 <= 0.0) return;
   double thr = MathMax(FS_ATR_M1 * a1, FS_MIN_ATR15 * a15) * ((LrnSesIdx() > 0) ? FS_SES_FAC : 1.0);
   thr = MathMax(thr, gSpdNorm); // a move smaller than the spread is noise
   double lo = bid, hi = ask;
   int nn = 0;
   for(int j = 0; j < gShkCnt; j++)
   {
      int ix = (gShkHead - j + SHK_BUF) % SHK_BUF;
      if(ms - gShkMs[ix] > TM_WIN_MS || gShkMs[ix] <= gFbMs) break;
      if(gShkBid[ix] < lo) lo = gShkBid[ix];
      if(gShkAsk[ix] > hi) hi = gShkAsk[ix];
      nn++;
   }
   if(nn < 3) return;
   double upMv = bid - lo, dnMv = hi - ask;
   if(upMv >= thr && upMv >= dnMv) { gFbCand = 1;  gFbPx0 = lo; gFbPeak = bid; gFbCandMs = ms; }
   else if(dnMv >= thr)            { gFbCand = -1; gFbPx0 = hi; gFbPeak = ask; gFbCandMs = ms; }
}

bool FstAllowed()
{
   string why = "";
   if(InpFastMode == FM_OFF)                                 why = "OFF (input)"; // v18.57
   else if(!gFastOn)                                         why = "OFF (button)";
   else if(!ScalpOn())                                       why = "OFF: SWING ONLY MODE";
   else if(!gIsHedgingAccount)                               why = "OFF: NEEDS HEDGING ACCOUNT";
   else if(gTradingPaused)                                   why = "PAUSED";
   else if(!IsTradeExecutionAllowed())                       why = "TRADING NOT ALLOWED / HALT";
   else if(gDayProfitLocked)                                 why = "DAY PROFIT LOCK";
   else if(FriEntryBlock())                                  why = "FRIDAY GUARD";
   else if(!IsSpreadAcceptable())                            why = "SPREAD LIMIT";
   else if(MaxDDStop())                                      why = "WAIT: " + StopTxt(); // v18.57 total risk too
   else if(FstDDHit())                                       why = "WAIT: FAST DD " + DoubleToString(FstDDPct(), 0) + "% >= " + DoubleToString(InpFastMaxDDPct, 0) + "%";
   if(why == "") return true;
   gFsTxt = why;
   return false;
}

// v18.52: fixed lot for every FAST trade (no session, equity guard or martingale change)
double FstLot()
{
   if(InpRiskPct > 0.0) return RiskLot(); // v18.57
   double lot = (InpFastLot > 0.0) ? InpFastLot : InpScalpBaseLot;
   return FloorLotToStep((lot > 0.0) ? lot : CalcBaseLot(true)); // both 0 = auto risk lot
}

// one broker stop order just past the level; checked again after each M5 candle
void FstLevelOrder()
{
   if(gFsPendSlot >= 0)
   {
      bool gone = true;
      for(int i = OrdersTotal() - 1; i >= 0 && gone; i--)
      {
         ulong tk = OrderGetTicket(i);
         if(tk > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && (ulong)OrderGetInteger(ORDER_MAGIC) == SlotMagic(true, gFsPendSlot)) gone = false;
      }
      if(gone && TimeCurrent() - gFsPendT < 5) return; // just filled: FstAdopt takes the trade over
      if(gone || TimeCurrent() - gFsPendT >= FS_PEND_SEC || gMxBlock || gFsLvDir != gFsPendDir || !SideAllowed(gFsPendDir) || !BiasAllows(gFsPendDir))
         FstPendDelete();
      return;
   }
   int d = gFsLvDir;
   if(d == 0 || gFsLv <= 0.0 || gFsAtr5 <= 0.0 || gFsDir != 0 || gMxBlock) return; // no resting order into news
   if(MathAbs(gFsLv - gFsLvDone) < _Point * 0.5 || TimeCurrent() - gFsFailT < FS_FAIL_SEC) return;
   if(!SideAllowed(d) || !BiasAllows(d)) return;
   if((SymbolInfoInteger(_Symbol, SYMBOL_ORDER_MODE) & SYMBOL_ORDER_STOP) == 0) return;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double px  = (d > 0) ? gFsLv + FS_LVL_BUF * gFsAtr5 + (ask - bid) : gFsLv - FS_LVL_BUF * gFsAtr5; // a buy stop fills on the ask
   double ts  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts > 0.0) px = MathRound(px / ts) * ts;
   px = NormalizeDouble(px, _Digits);
   double minD = (double)(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) + 1) * _Point;
   double dist = (d > 0) ? px - ask : bid - px;
   if(dist < minD || dist > FS_LVL_NEAR * gFsAtr5) return;
   double lot = FstLot();
   if(lot <= 0.0 || !HasEnoughMargin((d > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, lot * 2.0)) { gFsTxt = "LOT / MARGIN"; return; }
   int k = FstFreeSlot();
   if(k < 0 || !CanAddExposure(SlotMagic(true, k), lot)) { gFsTxt = "NO FREE SLOT / LOT LIMIT"; return; }
   long em = SymbolInfoInteger(_Symbol, SYMBOL_EXPIRATION_MODE);
   bool sp = ((em & SYMBOL_EXPIRATION_SPECIFIED) != 0); // the broker drops it itself if the EA goes offline
   ENUM_ORDER_TYPE_TIME tt = sp ? ORDER_TIME_SPECIFIED : (((em & SYMBOL_EXPIRATION_GTC) != 0) ? ORDER_TIME_GTC : ORDER_TIME_DAY);
   datetime expT = sp ? TimeCurrent() + FS_PEND_SEC + 300 : 0;
   trade.SetExpertMagicNumber(SlotMagic(true, k));
   SetAutoFilling(_Symbol);
   string cmt = SlotTag(true, k) + FstMark(1) + (d > 0 ? "B" : "S");
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), maxOrd = MaxOrdLot(), placed = 0.0;
   if(stepLot <= 0.0) stepLot = 0.01;
   for(int part = 0; part < 20 && lot - placed >= stepLot * 0.5; part++)
   {
      double chunk = NormalizeLot(MathMin(lot - placed, maxOrd), true);
      if(chunk <= 0.0) break;
      bool ok = (d > 0) ? trade.BuyStop(chunk, px, _Symbol, StSL(1, px), StTP(1, px), tt, expT, cmt)
                        : trade.SellStop(chunk, px, _Symbol, StSL(-1, px), StTP(-1, px), tt, expT, cmt);
      uint rc = trade.ResultRetcode();
      if(!ok || (rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE))
      {
         if(!sp || (em & SYMBOL_EXPIRATION_GTC) == 0) break;
         sp = false; tt = ORDER_TIME_GTC; expT = 0; // broker refused the expiry time: without it
         continue;
      }
      placed += chunk;
   }
   if(placed <= 0.0) { gFsFailT = TimeCurrent(); return; }
   gFsPendSlot = k; gFsPendDir = d; gFsPendT = TimeCurrent(); gFsPendLv = gFsLv;
}

// the waiting signal goes to market: pullback first (re-entry), then at most 5 s for a wide spread
void FstSend()
{
   int d = gFsDir;
   if(d == 0) return;
   long ms = gShkMs[gShkHead], age = ms - gFsMs;
   if(age < 0 || age > FS_SIG_MS || !SideAllowed(d) || !BiasAllows(d)) { gFsDir = 0; return; }
   if(gFsSetup == 2 && StructDirC(PERIOD_M5) != d) { gFsDir = 0; return; }
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0) return;
   if(gFsPb && age < FS_PB_MS && gShkAtr1 > 0.0)
   {
      double back = (d > 0) ? gFsPx - ask : bid - gFsPx;
      if(back < FS_PB_ATR * gShkAtr1) { gFsTxt = "RE-ENTRY: PULLBACK WAIT"; return; }
   }
   gFsPb = false;
   if(gSpdNorm > 0.0 && ask - bid > FS_SPR_X * gSpdNorm)
   {
      if(gFsSprMs == 0) gFsSprMs = ms;
      if(ms - gFsSprMs < FS_SPR_MS) { gFsTxt = "WIDE SPREAD: 5 s"; return; }
   }
   if(TimeCurrent() - gFsFailT < FS_FAIL_SEC) return;
   double lot = FstLot();
   if(lot <= 0.0 || !HasEnoughMargin((d > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, lot * 2.0)) { gFsTxt = "LOT / MARGIN"; gFsDir = 0; return; }
   FstPendDelete(); // one FAST trade at a time
   int k = FstFreeSlot();
   if(k < 0 || !CanAddExposure(SlotMagic(true, k), lot)) { gFsTxt = "NO FREE SLOT / LOT LIMIT"; gFsDir = 0; return; }
   trade.SetExpertMagicNumber(SlotMagic(true, k));
   SetAutoFilling(_Symbol);
   double got = SendSplitMarket(d, lot, SlotTag(true, k) + FstMark(gFsSetup) + (d > 0 ? "B" : "S"));
   gBasketCacheValid = false;
   if(got <= 0.0) { gFsFailT = TimeCurrent(); gFsTxt = "ORDER FAILED: RETRY"; return; }
   FstOpened(k, d, gFsSetup, got);
}

// every tick
void FstRun()
{
   FstAdopt();
   FstBurst();
   if(!FstAllowed()) { gFsDir = 0; if(gFsPendSlot >= 0) FstPendDelete(); return; }
   int    live = 0, locked = 0;
   double pl = 0.0;
   FstCount(live, locked, pl);
   if(live > 0 || !FstEntryRoom())
   {
      gFsDir = 0;
      if(gFsPendSlot >= 0) FstPendDelete();
      gFsTxt = (live > 0) ? "TRADE OPEN" : "MAX " + IntegerToString(FS_MAX_TRADES) + " TRADES: WAIT";
      return;
   }
   if(InpFastMode == FM_NO_REENTRY) gFsWinDir = 0; // v18.57
   if(gFsWinDir != 0)
   {
      if(TimeCurrent() - gFsWinT > FS_RE_SEC) gFsWinDir = 0;
      else if(gFsDir == 0 && StructDirC(PERIOD_M5) == gFsWinDir && FstTape() == gFsWinDir)
      { FstSignal(2, gFsWinDir, true); gFsWinDir = 0; }
   }
   gFsTxt = (gFsPendSlot >= 0) ? ((gFsPendDir > 0) ? "BUY STOP WAITING" : "SELL STOP WAITING") : "READY";
   FstLevelOrder();
   FstSend();
}

int FstPerHour()
{
   int n = 0;
   for(int i = 0; i < FS_LOG; i++) if(gFsLog[i] > 0 && TimeCurrent() - gFsLog[i] < 3600) n++;
   return n;
}

// panel: state / statistics (a chart label shows at most 63 characters)
string FstUsd(double v) { return "$" + DoubleToString(v, (MathAbs(v) >= 1000.0) ? 0 : 2); }
string FstPanel1()
{
   int    live = 0, locked = 0;
   double pl = 0.0;
   FstCount(live, locked, pl);
   return StringSubstr("FAST " + IntegerToString(FstOpenTrades(false)) + "/" + IntegerToString(FS_MAX_TRADES) + ": P/L " + FstUsd(pl) +
          (locked > 0 ? " lock " + IntegerToString(locked) : "") + " | " + gFsTxt, 0, 63);
}
string FstPct(int s) { return (gFsN[s] < 5) ? "-" : DoubleToString(100.0 * gFsQ[s] / gFsN[s], 0); }
string FstPanel2()
{
   int n = gFsN[0] + gFsN[1] + gFsN[2];
   return StringSubstr("FAST " + IntegerToString(FstPerHour()) + "/h | $" + DoubleToString(gFsBooked + FstOpenBooked(), 0) + " | quick% B" + FstPct(0) + " L" + FstPct(1) + " R" + FstPct(2) +
          " | hold " + (n > 0 ? DoubleToString(gFsHold / n, 0) + "s" : "-") +
          " | spr $" + (gFsOpens > 0 ? DoubleToString(gFsSpr / gFsOpens, (gFsSpr / gFsOpens >= 10.0) ? 0 : 2) : "-"), 0, 63);
}

void OnTick()
{
   gBasketCacheValid = false;
   TstAutoGmt();   // Strategy Tester only: broker GMT offset auto-detect (no-op live)
   UpdateKalmanFilter();
   UpdateTickTapePressure();
   ShkUpdate();     // v18.48 news engine: tick price-shock detector
   TmUpdate();      // v18.50 scalp fast mode: tick momentum

   datetime m1Time = iTime(_Symbol, PERIOD_M1, 0);
   if(m1Time != gLastM1BarTime)
   {
      gLastM1BarTime = m1Time;
      UpdateMtfEma21Matrix();
      UpdateMtfWickTrendMatrix();
      DetectBreakoutBoom(); // v18.33
      SmcScanAll();         // v18.42 SMC setup pack
      VolStepUpdate();      // v18.48 DCA step in spikes / crypto weekend (v18.50: every minute)
      BolUpdate();          // v18.50 Bollinger state every minute
      LxUpdate();           // v18.51 learning tags
      FstLevels();          // v18.51 FAST engine: next M5 level
   }
   UpdateTrendStruct();   // v18.49 H1 / H4 / big-trend structure (once per H1 candle)
   NcConfirmUpdate();     // v18.49 data surprise confirmed by price
   RlkPendCleanup();      // v18.49 stale broker relock orders

   datetime m5Time = iTime(_Symbol, PERIOD_M5, 0);
   if(m5Time != gLastM5BarTime)
   {
      gLastM5BarTime = m5Time;
      UpdateGarchAndHmm();
      UpdateMonteCarloProb();
      UpdateInstitutionalVolumeSuite();
      VrUpdate();          // v18.48 range reversion at the VWAP bands
      DetectMissedTrend(); // v18.37
      LrnTrailCheck();     // v18.42 trail self-tune
      UpdateHtfBias();     // v18.43 D1 / 3D / W1 bias
      UpdateTrendRoom();   // v18.43 ADR + next liquidity
   }

   ManageAccountGuards();
   RnUpdate();       // v18.57 hourly result, drawdown chance
   SideDailyReset(); // v18.43 side button back to BOTH after the daily close

   // 1) Manage Open Baskets (Cross-Rescue, Freeze Lock/Unwind, Harvest, Trail, Prune, Recovery)
   ManageUnlimitedTrendExit(gScalp);
   if(!ManageProfitPaysLoser(gScalp)) ManageDynamicPartialPruning(gScalp); // v18.43
   ManageSmartRecovery(gScalp);

   ManageUnlimitedTrendExit(gSwing);
   if(!ManageProfitPaysLoser(gSwing)) ManageDynamicPartialPruning(gSwing); // v18.43
   ManageSmartRecovery(gSwing);

   // v18.45: parked (hedged / locked) baskets keep their full management
   ManageParkedSlots(true, 0);
   ManageParkedSlots(false, 0);
   SlotPayLosers(); // v18.45: profit of closed baskets pays parked losers
   // a basket that is now hedged or locked moves to its slot; new trades use a free slot
   SlotParkIfBusy(true);
   SlotParkIfBusy(false);
   HpPbRun(gScalp); // v18.46 B: rest of the HP lot on the pullback
   HpPbRun(gSwing);
   ImUpdate();      // v18.46 C: intermarket vote
   SqzUpdate();     // v18.48 squeeze breakout (new M15 bar)
   FastRecoveryEntry(); // v18.47: extra trend trade while a basket is locked (profit pays the losers)

   FstRun();            // v18.51 third engine

   // 2) Hunt New Entries
   ExecuteScalpEntry();
   ExecuteSwingEntry();

   UpdatePanel(false);
}

//+------------------------------------------------------------------+
//| CUSTOM STRATEGY TESTER FITNESS ENGINE (ROBUST OPTIMIZATION)      |
//+------------------------------------------------------------------+
double OnTester()
{
   double netProfit = TesterStatistics(STAT_PROFIT);
   double pf        = TesterStatistics(STAT_PROFIT_FACTOR);
   double rf        = TesterStatistics(STAT_RECOVERY_FACTOR);
   double ddPct     = TesterStatistics(STAT_EQUITY_DDREL_PERCENT);
   double trades    = TesterStatistics(STAT_TRADES);

   if(trades < 15.0 || netProfit <= 0.0 || ddPct >= 45.0) return 0.0;
   double ddPenalty = MathMax(1.0, ddPct);
   return (MathMin(pf, 5.0) * MathMin(rf, 10.0) * MathSqrt(trades)) / ddPenalty;
}
//+------------------------------------------------------------------+