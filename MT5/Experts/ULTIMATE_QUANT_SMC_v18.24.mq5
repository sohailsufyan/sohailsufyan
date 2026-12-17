//+------------------------------------------------------------------+
//|                                  ULTIMATE_QUANT_SMC_v18.24.mq5   |
//|   v18.24 Fix Build (on top of v18.23)                            |
//|   FIX1 PANIC regime = ATR spike ratio (was inverted on gold)     |
//|   FIX2 Prune / Cross-Rescue never break an active 1:1 lock       |
//|   FIX3 Freeze lock exempt from gross-lot cap (it cuts risk)      |
//|   FIX4 Peak-DD halt: daily reset option + RESET HALT button      |
//|   FIX5 Auto lot = real risk % using ATR SL distance + tick value |
//|   v18.25: spread filter removed (no max-spread input)            |
//|   v18.26: ATR-adaptive recovery step, trail arm and Kalman buffer|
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
#property version   "18.24"

#include <Trade\Trade.mqh>

//--- Enums ---
enum ENUM_HMM_REGIME
{
   HMM_RANGING = 0,
   HMM_TRENDING = 1,
   HMM_PANIC = 2
};

enum ENUM_RECOVERY_MODE
{
   REC_HYBRID_DCA_HEDGE = 0,
   REC_HEDGE_ONLY       = 1,
   REC_DCA_ONLY         = 2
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
input group "=== 1. ENGINES ==="
input bool               InpEnableScalpEngine    = true  ; // Enable M1 Fast Scalp Engine
input bool               InpEnableSwingEngine    = true  ; // Enable Swing Quant Engine
input ulong              InpMagicScalp           = 182001; // Magic Number: Scalp Engine
input ulong              InpMagicSwing           = 182002; // Magic Number: Swing Engine

input group "=== 2. LOTS ==="
input double             InpScalpBaseLot         = 0.01  ; // Scalp Base Lot (0 = Auto Risk)
input double             InpSwingBaseLot         = 0.01  ; // Swing Base Lot (0 = Auto Risk)
input double             InpAutoRiskPct          = 0.50  ; // Auto Lot Risk % (when BaseLot = 0)
input double             InpMaxSingleLot         = 2.00  ; // Hard Max Lot Per Order
input double             InpMaxBasketLots        = 0.10  ; // Hard gross-lot cap per engine basket
input double             InpMaxCombinedLots      = 0.20  ; // Hard gross-lot cap for both EA engines on this symbol

input group "=== 3. PROFIT EXIT ==="
input double             InpScalpMinProfitUsd    = 4.0   ; // Scalp MIN Profit ($) to Arm Trail (auto-raised by ATR x lots)
input double             InpSwingMinProfitUsd    = 12.0  ; // Swing MIN Profit ($) to Arm Trail (auto-raised by ATR x lots)
input double             InpProfitRetracePct     = 32.0  ; // Trail Retrace % from Peak Profit

input group "=== 4. RECOVERY (DCA / HEDGE) ==="
input ENUM_RECOVERY_MODE InpRecMode              = REC_HYBRID_DCA_HEDGE; // Recovery Mode
input int                InpScalpStepPts         = 220   ; // Scalp MIN Recovery Step (Points); real step = 0.8 x ATR(M15)
input int                InpSwingStepPts         = 450   ; // Swing MIN Recovery Step (Points); real step = 1.6 x ATR(M15)
input double             InpDcaMultiplier        = 1.25  ; // Smart DCA Multiplier
input int                InpMaxDcaCount          = 6     ; // Hard Max Legs per Basket
input bool               InpUseFreezeLock        = true  ; // Emergency 1:1 Freeze Lock + Unwind
input int                InpFreezeTriggerLegs    = 4     ; // Trigger 1:1 Freeze at N Open Legs

input group "=== 5. DRAWDOWN % ==="
input double             InpMaxDailyDDPct        = 5.0   ; // Hard Daily Drawdown Limit (%)
input double             InpMaxPeakDDPct         = 12.0  ; // Peak-equity drawdown halt; rechecked every tick
input double             InpThrottleDDPct        = 4.0   ; // Drawdown % to Trigger Auto-Throttle
input bool               InpPeakDDResetDaily     = true  ; // Reset peak equity at each new server day
input bool               InpFridayCloseGuard     = true  ; // Friday Profit-Lock Guard (Gold/FX Only)

input group "=== 6. DISPLAY ==="
input bool               InpShowHUD              = true  ; // Show On-Chart Quant Dashboard

//+------------------------------------------------------------------+
//| FIXED SETTINGS (not shown as inputs; edit here only if needed)   |
//+------------------------------------------------------------------+
// v18.26 ATR adaptation (ATR14 on M15). Step inputs above act as the MINIMUM step.
const double ATR_STEP_MULT_SCALP  = 0.80;  // Recovery step = 0.80 x ATR (scalp)
const double ATR_STEP_MULT_SWING  = 1.60;  // Recovery step = 1.60 x ATR (swing)
const double ATR_ARM_MULT_SCALP   = 0.50;  // Trail arms at 0.50 x ATR move on open lots (scalp)
const double ATR_ARM_MULT_SWING   = 1.00;  // Trail arms at 1.00 x ATR move on open lots (swing)
const double ATR_RIDE_MULT_SCALP  = 0.30;  // Kalman flip buffer = 0.30 x ATR (scalp)
const double ATR_RIDE_MULT_SWING  = 0.45;  // Kalman flip buffer = 0.45 x ATR (swing)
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
const int                InpHarvestCooldownSec   = 30    ; // Cooldown (Sec) Between Partial Harvests
const bool               InpUseMathHedgeSize     = true  ; // 2. Exact Math-Based Hedge Sizing
const double             InpMathTargetAtrMult    = 1.50  ; // Target Recovery Distance (x M15 ATR)
const double             InpMathNetProfitUsd     = 5.0   ; // Target Net Profit ($) for Math Sizing
const double             InpMathMaxMultCap       = 2.20  ; // Safety Max Multiplier Cap Over Base Lot
const bool               InpUseStructHedge       = true  ; // 3. Anti-Whipsaw Structure Hedge Filter
const bool               InpUseChopZoneExpand    = true  ; // Dynamic Zone Expansion in Choppy Regime
const double             InpChopZoneExpandMult   = 1.45  ; // Zone Width Expansion Mult in Chop
const double             InpFreezeTriggerDDPct   = 5.0   ; // OR Trigger Freeze at Basket DD % Equity
const double             InpUnwindMinProfitUsd   = 10.0  ; // Min Profit ($) on Win Side to Unwind
const double             InpUnwindRelockAtrMult  = 0.85  ; // Protective Re-Lock Distance (x M15 ATR)
const bool               InpUseCrossRescue       = true  ; // 5. Scalp-to-Swing Cross-Rescue Bank
const double             InpCrossRescuePct       = 50.0  ; // % of Closed Scalp Profit to Rescue Bank
const double             InpCrossRescueMinUsd    = 5.0   ; // Min Rescue Bank ($) to Trim Swing Loser
const bool               InpUseEma21Scalp        = true  ; // Enable EMA21 Near + Structure Scalping
const double             InpEma21TouchAtrMult    = 0.45  ; // Max Distance to EMA21 (x ATR)
const bool               InpUseWickRangeTrend    = true  ; // Enable Wick Rejection -> Range Trend
const double             InpMinWickRatioPct      = 38.0  ; // Min Dominant Wick % of Candle Range
const double             InpMaxOppWickPct        = 28.0  ; // Max Opposite Wick % of Candle Range
const bool               InpUseVolumeSuite       = true  ; // Enable CVD, Buy/Sell %, sPOC, nPOC, CMF/MFI
const bool               InpUseTickTapeFilter    = true  ; // Enable Live 60-Tick Tape Pressure Filter
const bool               InpVwapScalpFilter      = true  ; // Enable VWAP Alignment Filter for M1 Scalp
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
const bool               InpUseEquityThrottle    = true  ; // Auto-Throttle Lots & Grade-B on DD
const int                InpFridayGuardHourUTC   = 20    ; // Friday Guard Start Hour (UTC)
const bool               InpPersistStateGV       = true  ; // VPS Restart Self-Healing (GlobalVars)
const double             InpPanicAtrRatio        = 1.80  ; // PANIC if ATR14(M15) > this x ATR100(M15)
const double             InpAutoSLAtrMult        = 1.50  ; // Auto lot: assumed SL = this x ATR14(M15)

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
bool        gEquityThrottled    = false;

//--- Fast Basket Cache ---
bool        gBasketCacheValid   = false;
BasketInfo  gCacheScalpInfo;
BasketInfo  gCacheSwingInfo;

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
TagStat     gTagStats[16];
int         gTagStatCount       = 0;
string      gTopSetupText       = "LEARNING...";

//--- v18.22 Advanced Institutional Hedging Globals (VPS-Persisted) ---
bool        gScalpFreezeLocked     = false;
bool        gSwingFreezeLocked     = false;
double      gScalpFreezeRelockPx   = 0.0;
double      gSwingFreezeRelockPx   = 0.0;
int         gScalpFreezeRelockDir  = 0;
int         gSwingFreezeRelockDir  = 0;
double      gScalpRescueBank       = 0.0;
double      gHarvestNetBank        = 0.0;
double      gPendingClosePLScalp   = 0.0;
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
int         gArrowCounter       = 0;

//--- Forward Declarations ---
void   CloseBasketSafe(BasketState &st, string reason);
void   SaveCoreStateGV();
void   LoadCoreStateGV();
void   SaveAdvHedgeStateGV();
void   LoadAdvHedgeStateGV();
void   SetBasketFreezeLock(const BasketState &st, bool locked, double relockPx = 0.0, int relockDir = 0);
bool   IsBasketFreezeLocked(const BasketState &st);
void   RecordTagOutcome(string tag, double netPL);
void   UpdateTopSetupLabel();
void   UpdatePanel(bool force = false);
void   DrawSignalArrow(string tag, int dir, double price);
double CalcFastAtr(ENUM_TIMEFRAMES tf, int period);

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

double NormalizeLot(double rawLot, bool isRecovery)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   if(minLot  <= 0.0) minLot  = stepLot;

   double hardMax = MathMin(maxLot, InpMaxSingleLot);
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
   double fixed = isScalp ? InpScalpBaseLot : InpSwingBaseLot;
   if(fixed > 0.0) return NormalizeLot(fixed, false);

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
   if(raw > room)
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
   if(!OrderCalcMargin(oType, _Symbol, lot, px, reqMargin)) return false;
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

// v18.25: spread filter removed on request. Always allowed.
bool IsSpreadAcceptable()
{
   return true;
}

//--- v18.26 ATR-adaptive helpers ---
double GetAtrM15()
{
   if(gAtrM15 <= 0.0) gAtrM15 = CalcFastAtr(PERIOD_M15, 14);
   return gAtrM15;
}

// Recovery step: ATR-based, never below the input/calibrated minimum (points).
double GetRecoveryStepDist(bool isScalp)
{
   double minDist = (isScalp ? gEffScalpStepPts : gEffSwingStepPts) * _Point;
   double atr = GetAtrM15();
   if(atr <= 0.0) return minDist;
   return MathMax(minDist, atr * (isScalp ? ATR_STEP_MULT_SCALP : ATR_STEP_MULT_SWING));
}

// Money value of a 1.0 price move for the given lots.
double MoneyPerPriceUnit(double lots)
{
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize <= 0.0 || tickVal <= 0.0 || lots <= 0.0) return 0.0;
   return (tickVal / tickSize) * lots;
}

bool IsTradeExecutionAllowed()
{
   if(gDailyHalted) return false;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED) return false;
   return true;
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

double GetEAOpenLots()
{
   return GetMagicOpenLots(InpMagicScalp) + GetMagicOpenLots(InpMagicSwing);
}

bool CanAddExposure(ulong magic, double lot)
{
   if(lot <= 0.0 || InpMaxBasketLots <= 0.0 || InpMaxCombinedLots <= 0.0) return false;
   double eps = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP) * 0.1;
   if(GetMagicOpenLots(magic) + lot > InpMaxBasketLots + eps) return false;
   if(GetEAOpenLots() + lot > InpMaxCombinedLots + eps) return false;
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

void ResetTrailPeaks(BasketState &st)
{
   st.trailArmed     = false;
   st.peakProfit     = 0.0;
   st.peakKalmanBuy  = 0.0;
   st.peakKalmanSell = 0.0;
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
   b.firstOpenTime = 0;
   b.lastOpenTime  = 0;
   b.avgBuyPrice   = 0.0;
   b.avgSellPrice  = 0.0;
}

void RefreshBasketCache()
{
   ZeroBasketInfo(gCacheScalpInfo);
   ZeroBasketInfo(gCacheSwingInfo);

   double sumBuyPxSc = 0.0, sumSellPxSc = 0.0;
   double sumBuyPxSw = 0.0, sumSellPxSw = 0.0;

   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      ulong mg = (ulong)PositionGetInteger(POSITION_MAGIC);
      if(mg != InpMagicScalp && mg != InpMagicSwing) continue;

      bool isSc = (mg == InpMagicScalp);
      BasketInfo b = isSc ? gCacheScalpInfo : gCacheSwingInfo;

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
         if(isSc) sumBuyPxSc += openP * vol; else sumBuyPxSw += openP * vol;
      }
      else
      {
         b.sellCount++;
         b.sellLots += vol;
         if(isSc) sumSellPxSc += openP * vol; else sumSellPxSw += openP * vol;
      }

      if(b.firstOpenTime == 0 || oTime < b.firstOpenTime) b.firstOpenTime = oTime;
      if(oTime >= b.lastOpenTime)
      {
         b.lastOpenTime  = oTime;
         b.lastLot       = vol;
         b.lastDir       = (pt == POSITION_TYPE_BUY) ? 1 : -1;
         b.lastOpenPrice = openP;
      }

      if(isSc) gCacheScalpInfo = b; else gCacheSwingInfo = b;
   }

   if(gCacheScalpInfo.buyLots  > 0.0) gCacheScalpInfo.avgBuyPrice  = sumBuyPxSc  / gCacheScalpInfo.buyLots;
   if(gCacheScalpInfo.sellLots > 0.0) gCacheScalpInfo.avgSellPrice = sumSellPxSc / gCacheScalpInfo.sellLots;
   if(gCacheSwingInfo.buyLots  > 0.0) gCacheSwingInfo.avgBuyPrice  = sumBuyPxSw  / gCacheSwingInfo.buyLots;
   if(gCacheSwingInfo.sellLots > 0.0) gCacheSwingInfo.avgSellPrice = sumSellPxSw / gCacheSwingInfo.sellLots;

   gBasketCacheValid = true;
}

void GetBasketInfo(ulong magic, BasketInfo &out)
{
   if(!gBasketCacheValid) RefreshBasketCache();
   if(magic == InpMagicScalp) out = gCacheScalpInfo;
   else                       out = gCacheSwingInfo;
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
}

void LoadCoreStateGV()
{
   if(!InpPersistStateGV) return;
   if(GlobalVariableCheck(CoreGvKey("PAUSED")))   gTradingPaused         = (GlobalVariableGet(CoreGvKey("PAUSED")) > 0.5);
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
   SaveAdvHedgeStateGV();
}

//+------------------------------------------------------------------+
//| SELF-LEARNING ADAPTIVE MODULE WEIGHT PRUNING                     |
//+------------------------------------------------------------------+
void InitAdaptiveTagWeights()
{
   string tags[16] = {
      "WK_E21", "WICKTR", "EMA21S", "TK_PULL",
      "CVD", "sPOC", "nPOC", "IMBAL",
      "DOM", "OB_FVG", "BPR", "CRT",
      "TRAP", "PA_PIN", "TL3", "TLB"
   };
   gTagStatCount = 16;
   for(int i = 0; i < gTagStatCount; i++)
   {
      gTagStats[i].name   = tags[i];
      gTagStats[i].wins   = 0;
      gTagStats[i].losses = 0;
      gTagStats[i].weight = 1.0;
   }
   UpdateTopSetupLabel();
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

         int tot = gTagStats[i].wins + gTagStats[i].losses;
         if(tot >= 3)
         {
            double wr = (double)gTagStats[i].wins / (double)tot;
            gTagStats[i].weight = MathMax(0.55, MathMin(1.35, 0.55 + wr * 0.80));
         }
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
void LogTradeJournalCSV(const BasketState &st, string reason, double netPL)
{
   if(!InpLogCsvJournal) return;
   string fn = "UQ_Journal_" + _Symbol + ".csv";
   bool exists = FileIsExist(fn);
   int h = FileOpen(fn, FILE_CSV | FILE_READ | FILE_WRITE | FILE_ANSI, ',');
   if(h == INVALID_HANDLE) return;

   FileSeek(h, 0, SEEK_END);
   if(!exists)
      FileWrite(h, "Time", "Symbol", "Engine", "EntryTag", "ExitReason", "NetPL", "Session", "HMM", "MTF_Bull", "MTF_Bear");

   string hmmStr = (gHmmState == HMM_TRENDING) ? "TREND" : (gHmmState == HMM_PANIC ? "PANIC" : "RANGE");
   FileWrite(h, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), _Symbol, st.tag, st.entryTag,
             reason, DoubleToString(netPL, 2), gCurrentSession, hmmStr, gMtfBullCount, gMtfBearCount);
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
   datetime gmtNow = TimeGMT();
   long offsetSec = (long)MathRound((double)(srvNow - gmtNow) / 900.0) * 900;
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

   if(maxP > minP + _Point)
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

   double reqScore = gEquityThrottled ? MathMin(0.85, InpSwingBayesThreshold + 0.10) : InpSwingBayesThreshold;
   if(gLastBayesBuy >= reqScore && gLastBayesBuy > gLastBayesSell + 0.12 && gMcWinProbBuy >= InpMcMinWinProb)
      return 1;
   if(gLastBayesSell >= reqScore && gLastBayesSell > gLastBayesBuy + 0.12 && gMcWinProbSell >= InpMcMinWinProb)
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
   if(st.isScalp) gPendingClosePLScalp = 0.0;
   else           gPendingClosePLSwing = 0.0;
   SaveCoreStateGV();
   RecordTagOutcome(st.entryTag, realizedPL);
   LogTradeJournalCSV(st, reason, realizedPL);

   if(st.isScalp && realizedPL > 0.0 && InpUseCrossRescue && InpCrossRescuePct > 0.0)
   {
      gScalpRescueBank += realizedPL * (MathMin(100.0, InpCrossRescuePct) / 100.0);
      SaveAdvHedgeStateGV();
   }

   SetBasketFreezeLock(st, false, 0.0, 0);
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
      return NormalizeLot(baseL * InpHedgeMultiplier, true);

   double valPerLot = (targetDist / tickSize) * tickVal;
   if(valPerLot <= 0.0)
      return NormalizeLot(baseL * InpHedgeMultiplier, true);

   double lossToRecover = MathMax(0.0, -b.netPL);
   double targetProfit  = MathMax(InpMathNetProfitUsd, (b.buyLots + b.sellLots) * 12.0);
   double currNetInDir  = (wantDir > 0) ? (b.buyLots - b.sellLots) : (b.sellLots - b.buyLots);

   double exactLot = ((lossToRecover + targetProfit) / valPerLot) - currNetInDir;
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double hardMax = MathMin(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), InpMaxSingleLot);
   double maxMult = MathMax(1.0, InpMathMaxMultCap);
   double maxCap = MathMin(hardMax, baseL * maxMult);
   double minFloor = MathMax(minLot, oppNet + stepLot);
   // If a safe hedge cannot fit inside the hard cap, reject it; never lift the cap.
   if(maxCap < minFloor || maxCap < minLot) return 0.0;
   double candidate = MathMax(minFloor, MathMin(maxCap, exactLot));
   return NormalizeLot(candidate, true);
}

//--- Upgrade 1: Partial Liquidation / Hedge Harvesting (DD Chipping) ---
bool ManageHedgeHarvesting(BasketState &st, const BasketInfo &b)
{
   if(!InpUseHedgeHarvest || b.totalCount < 2 || b.buyLots <= 0.0 || b.sellLots <= 0.0) return false;
   if((TimeCurrent() - gLastOrderFailTime) < 10) return false;
   datetime lastH = st.isScalp ? gLastHarvestScalpTime : gLastHarvestSwingTime;
   if((TimeCurrent() - lastH) < MathMax(5, InpHarvestCooldownSec)) return false;
   if(!IsTradeExecutionAllowed() || !IsSpreadAcceptable()) return false;

   ulong  bestWinTk = 0, worstLoseTk = 0;
   double bestWinPL = 0.0, worstLosePL = 0.0, worstLoseVol = 0.0;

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

      if(pl > bestWinPL)   { bestWinPL = pl; bestWinTk = tk; }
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
   if(bestWinPL - (plannedTrim * lossPerLot) <= 0.25) return false;

   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   if(!PositionSelectByTicket(bestWinTk)) return false;
   ulong bestWinPosId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
   double winHistoryBefore = GetPositionHistoryNetPL(bestWinPosId);
   if(!trade.PositionClose(bestWinTk) || !TradeRetcodeSuccessful() || PositionSelectByTicket(bestWinTk))
   { gLastOrderFailTime = TimeCurrent(); return false; }
   double actualWinPL = GetPositionHistoryNetPL(bestWinPosId) - winHistoryBefore;

   double actualTrim = plannedTrim;
   double realizedTrimPL = 0.0;
   bool trimOk = SafeTrimPositionLot(st.magic, worstLoseTk, worstLoseVol, actualTrim, realizedTrimPL);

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
   if(!IsTradeExecutionAllowed() || !IsSpreadAcceptable()) return false;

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
   double lockLot = NormalizeLot(MathAbs(diff), true);
   if(lockLot <= 0.0 || MathAbs(lockLot - MathAbs(diff)) > stepLot * 0.51)
   {
      st.statusText = "FREEZE BLOCKED: NET LOT EXCEEDS ORDER CAP/STEP";
      return false;
   }
   ENUM_ORDER_TYPE oType = (lockDir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasMarginForLock(oType, lockLot))
   {
      st.statusText = "FREEZE BLOCKED: MARGIN";
      return false;
   }

   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   string cmt = st.tag + "_FREEZE_" + (lockDir > 0 ? "B" : "S");
   bool ok = (lockDir > 0)
             ? trade.Buy(lockLot, _Symbol, 0.0, 0.0, 0.0, cmt)
             : trade.Sell(lockLot, _Symbol, 0.0, 0.0, 0.0, cmt);
   if(ok && TradeRetcodeSuccessful())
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

//--- Upgrade 4B: Manage Active 1:1 Freeze Lock, Smart Reversal Unwind & Re-Lock ---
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
      if(breached) { ExecuteEmergencyFreezeLock(st, b, "RELOCK GUARD"); return true; }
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

   double e21M5 = CalcFastEma(PERIOD_M5, 21, 1);
   double c1 = iClose(_Symbol, PERIOD_M5, 1), o1 = iOpen(_Symbol, PERIOD_M5, 1);
   bool revConfirmed = (winDir > 0)
                       ? (e21M5 > 0.0 && c1 < e21M5 && c1 < o1)
                       : (e21M5 > 0.0 && c1 > e21M5 && c1 > o1);

   if(!revConfirmed) { st.statusText = "1:1 FROZEN | WIN +$" + DoubleToString(winPL, 1); return true; }

   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   double bookedSum = 0.0;
   bool allWinnerPositionsClosed = true;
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
      if(pl > 0.0)
      {
         double historyBefore = GetPositionHistoryNetPL(posId);
         bool closeSent = trade.PositionClose(tk);
         if(closeSent && TradeRetcodeSuccessful() && !PositionSelectByTicket(tk))
            bookedSum += GetPositionHistoryNetPL(posId) - historyBefore;
         else
            allWinnerPositionsClosed = false;
      }
   }

   if(!allWinnerPositionsClosed || bookedSum <= 0.0)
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
   ResetTrailPeaks(st);
   st.statusText = "UNWIND BANKED +$" + DoubleToString(bookedSum, 2);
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

   ulong  worstTk = 0;
   double worstPL = 0.0;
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

      if(pl < worstPL) { worstPL = pl; worstTk = tk; }
      else if(pl > 0.0)
      {
         if(ArrayResize(winTickets, winCount + 1) != winCount + 1) continue;
         winTickets[winCount++] = tk;
         winSum += pl;
      }
   }

   double pairNet = winSum + worstPL;
   if(worstTk > 0 && winCount > 0 && pairNet >= 1.50)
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
//| UNLIMITED TREND PROFIT RUNNER + SCALP-TO-SWING PROMOTION         |
//+------------------------------------------------------------------+
void TryOpenCompanionSwing(int dir, string tag)
{
   if(!InpEnableSwingEngine || !InpScalpPlusSwingDual || gTradingPaused || !IsTradeExecutionAllowed()) return;
   BasketInfo sw;
   GetBasketInfo(InpMagicSwing, sw);
   if(sw.totalCount > 0) return;

   double lot = CalcBaseLot(false);
   ENUM_ORDER_TYPE oType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(oType, lot) || !CanAddExposure(InpMagicSwing, lot)) return;

   trade.SetExpertMagicNumber(InpMagicSwing);
   SetAutoFilling(_Symbol);
   string cmt = "SWG_CO_" + tag;
   bool ok = (dir > 0) ? trade.Buy(lot, _Symbol, 0.0, 0.0, 0.0, cmt)
                       : trade.Sell(lot, _Symbol, 0.0, 0.0, 0.0, cmt);
   if(ok && TradeRetcodeSuccessful())
   {
      gBasketCacheValid = false;
      gSwing.entryTag      = "CO_" + tag;
      gSwing.lastEntryTime = TimeCurrent();
      gSwing.statusText    = "CO-SWING OPEN";
      ReconstructZoneState(gSwing);
      SaveCoreStateGV();
   }
}

void ManageUnlimitedTrendExit(BasketState &st)
{
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   if(b.totalCount == 0)
   {
      if(IsBasketFreezeLocked(st) || GetBasketRelockPrice(st) > 0.0)
         SetBasketFreezeLock(st, false, 0.0, 0);
      if(st.trailArmed || st.zoneUpper > 0.0) { ResetZoneState(st); ResetTrailPeaks(st); ResetPruneState(st); }
      return;
   }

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

   // Prevent stale trailing peak after drawdown dip
   if(b.netPL < -0.50 && st.trailArmed) ResetTrailPeaks(st);

   // Scalp-to-Swing Sustain Promotion + Companion Swing Co-Entry
   if(st.isScalp && !st.promotedToSwing && InpPromoteScalpToSwg && b.totalCount == 1 && b.netPL >= InpScalpMinProfitUsd * 1.6)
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

   // M1 Stagnation Profit Exit
   if(st.isScalp && !st.promotedToSwing && InpUseSpikeAndStag && b.totalCount == 1 && b.netPL >= 0.50)
   {
      if((TimeCurrent() - b.firstOpenTime) >= InpStagnationSec && gHmmState == HMM_RANGING)
      {
         CloseBasketSafe(st, "STAGNATION PROFIT");
         return;
      }
   }

   // Safe Trend Pyramiding on Strong Runners
   bool actAsSwing = (!st.isScalp || st.promotedToSwing);
   if(InpUseTrendPyramiding && actAsSwing && b.totalCount <= InpMaxPyramidAdds &&
      b.netPL >= (InpSwingMinProfitUsd * 1.8) && (TimeCurrent() - st.lastPyramidTime) >= 180)
   {
      int domDir = (b.buyLots >= b.sellLots) ? 1 : -1;
      bool strongDir = (gHmmState == HMM_TRENDING && ((domDir > 0 && gMtfBullCount >= 7) || (domDir < 0 && gMtfBearCount >= 7)));
      if(strongDir && !gTradingPaused && IsTradeExecutionAllowed() && IsSpreadAcceptable())
      {
         double pyrLot = NormalizeLot(CalcBaseLot(st.isScalp) * 0.50, false);
         ENUM_ORDER_TYPE oType = (domDir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
         if(HasEnoughMargin(oType, pyrLot) && CanAddExposure(st.magic, pyrLot))
         {
            trade.SetExpertMagicNumber(st.magic);
            SetAutoFilling(_Symbol);
            bool ok = (domDir > 0) ? trade.Buy(pyrLot, _Symbol, 0.0, 0.0, 0.0, st.tag + "_PYR_B")
                                   : trade.Sell(pyrLot, _Symbol, 0.0, 0.0, 0.0, st.tag + "_PYR_S");
            if(ok && TradeRetcodeSuccessful()) { gBasketCacheValid = false; st.lastPyramidTime = TimeCurrent(); st.statusText = "PYRAMID +"; }
            else gLastOrderFailTime = TimeCurrent();
         }
      }
   }

   // Arm & Trail Unlimited Profit Runner (No Fixed TP / Profit-Only Tight SL on Trend Flip)
   // v18.26: arm level = ATR move on the open (net) lots; the $ input is the minimum.
   double minArm = actAsSwing ? InpSwingMinProfitUsd : InpScalpMinProfitUsd;
   double armLots = MathAbs(b.buyLots - b.sellLots);
   if(armLots <= 0.0) armLots = MathMax(b.buyLots, b.sellLots);
   double armAtrUsd = GetAtrM15() * (actAsSwing ? ATR_ARM_MULT_SWING : ATR_ARM_MULT_SCALP) * MoneyPerPriceUnit(armLots);
   if(armAtrUsd > minArm) minArm = armAtrUsd;
   if(b.totalCount > 1) minArm = MathMax(2.0, minArm * 0.55); // Faster breakeven+ exit on recovery baskets

   if(b.netPL >= minArm)
   {
      if(!st.trailArmed)
      {
         st.trailArmed     = true;
         st.peakProfit     = b.netPL;
         st.peakKalmanBuy  = gKalmanPrice;
         st.peakKalmanSell = gKalmanPrice;
      }
      if(b.netPL > st.peakProfit) st.peakProfit = b.netPL;

      int domDir = (b.buyLots >= b.sellLots) ? 1 : -1;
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
      bool trendFlipped = (kalmanFlip || wickFlip);

      double retracePct = trendFlipped ? InpTightFlipRetracePct : InpProfitRetracePct;
      double floorProfit = st.peakProfit * (1.0 - retracePct / 100.0);
      if(floorProfit < 0.50) floorProfit = 0.50;

      if(b.netPL <= floorProfit && b.netPL > 0.0)
      {
         CloseBasketSafe(st, trendFlipped ? "FLIP TIGHT PROFIT SL" : "RUNNER TRAIL PROFIT");
         return;
      }
      st.statusText = (trendFlipped ? "TIGHT SL $" : "RIDE PEAK $") + DoubleToString(st.peakProfit, 1);
   }
}

//+------------------------------------------------------------------+
//| SMART RECOVERY ENGINE (HYBRID DCA + MATH HEDGE + FREEZE LOCK)    |
//+------------------------------------------------------------------+
void ManageSmartRecovery(BasketState &st)
{
   BasketInfo b;
   GetBasketInfo(st.magic, b);
   if(b.totalCount == 0 || b.netPL >= 0.0) return;
   if(IsBasketFreezeLocked(st)) return;

   // Emergency freeze remains enabled while entries are paused; it is a risk-control action.
   // v18.23 Upgrade 4: Emergency 1:1 Drawdown Freeze Trigger
   if(InpUseFreezeLock && gIsHedgingAccount)
   {
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      double basketDDPct = (eq > 0.0) ? ((-b.netPL / eq) * 100.0) : 0.0;
      if(b.totalCount >= InpFreezeTriggerLegs || basketDDPct >= InpFreezeTriggerDDPct)
      {
         string rsn = (basketDDPct >= InpFreezeTriggerDDPct)
                      ? ("DD " + DoubleToString(basketDDPct, 1) + "%")
                      : ("LEGS " + IntegerToString(b.totalCount));
         ExecuteEmergencyFreezeLock(st, b, rsn);
         return;
      }
   }

   // Pause blocks strategy recovery/DCA orders, but not emergency freeze protection above.
   if(gTradingPaused) return;
   if(b.totalCount >= InpMaxDcaCount) return;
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

   int  wantDir = 0;
   bool isHedge = false;

   if(InpRecMode == REC_DCA_ONLY || !gIsHedgingAccount)
   {
      int domDir = (b.buyLots >= b.sellLots) ? 1 : -1;
      if(domDir > 0 && ask <= b.lastOpenPrice - stepDist)      { wantDir = 1;  isHedge = false; }
      else if(domDir < 0 && bid >= b.lastOpenPrice + stepDist) { wantDir = -1; isHedge = false; }
   }
   else if(InpRecMode == REC_HEDGE_ONLY)
   {
      if(b.buyLots >= b.sellLots && bid <= st.zoneLower)      { wantDir = -1; isHedge = true; }
      else if(b.sellLots > b.buyLots && ask >= st.zoneUpper)  { wantDir = 1;  isHedge = true; }
   }
   else // REC_HYBRID_DCA_HEDGE: 1st recovery = Smart DCA if trend still favors; else Zone Hedge
   {
      if(b.totalCount == 1)
      {
         int domDir = (b.buyLots >= b.sellLots) ? 1 : -1;
         bool trendIntact = (domDir > 0 && gMtfBullCount >= 5) || (domDir < 0 && gMtfBearCount >= 5);
         if(domDir > 0 && bid <= st.zoneLower)
         {
            if(trendIntact) { wantDir = 1;  isHedge = false; }
            else            { wantDir = -1; isHedge = true;  }
         }
         else if(domDir < 0 && ask >= st.zoneUpper)
         {
            if(trendIntact) { wantDir = -1; isHedge = false; }
            else            { wantDir = 1;  isHedge = true;  }
         }
      }
      else
      {
         if(b.buyLots >= b.sellLots && bid <= st.zoneLower)      { wantDir = -1; isHedge = true; }
         else if(b.sellLots > b.buyLots && ask >= st.zoneUpper)  { wantDir = 1;  isHedge = true; }
      }
   }

   if(wantDir == 0) return;

   double nextLot = 0.0;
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
         nextLot = NormalizeLot(baseL * InpHedgeMultiplier, true);

      // Zero-Deadlock 1:1 Guard
      double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      if(stepLot <= 0.0) stepLot = 0.01;
      double newNet = (wantDir > 0) ? (b.buyLots + nextLot - b.sellLots) : (b.sellLots + nextLot - b.buyLots);
      if(MathAbs(newNet) < stepLot * 0.5)
      {
         double bumped = NormalizeLot(nextLot + stepLot, true);
         if(bumped <= 0.0 || bumped > MathMin(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), InpMaxSingleLot) + 1e-9)
            return;
         nextLot = bumped;
      }
      if(InpUseMathHedgeSize && nextLot > baseL * MathMax(1.0, InpMathMaxMultCap) + 1e-9)
      {
         st.statusText = "MATH HEDGE BLOCKED: MULTIPLIER CAP";
         return;
      }
   }
   else
   {
      nextLot = NormalizeLot(b.lastLot * InpDcaMultiplier, false);
   }

   ENUM_ORDER_TYPE oType = (wantDir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(nextLot <= 0.0 || !HasEnoughMargin(oType, nextLot) || !CanAddExposure(st.magic, nextLot))
   {
      st.statusText = "RECOVERY BLOCKED: LOT/MARGIN CAP";
      return;
   }

   trade.SetExpertMagicNumber(st.magic);
   SetAutoFilling(_Symbol);
   string cmt = st.tag + (isHedge ? "_HDG_" : "_DCA_") + (wantDir > 0 ? "B" : "S");
   bool ok = (wantDir > 0) ? trade.Buy(nextLot, _Symbol, 0.0, 0.0, 0.0, cmt)
                           : trade.Sell(nextLot, _Symbol, 0.0, 0.0, 0.0, cmt);
   if(ok && TradeRetcodeSuccessful())
   {
      gBasketCacheValid   = false;
      st.lastRecoveryTime = TimeCurrent();
      ResetTrailPeaks(st);
      // Shift zone boundary after DCA so Hedge doesn't prematurely fire on top of DCA
      if(!isHedge)
      {
         if(wantDir > 0) st.zoneLower = MathMin(st.zoneLower, bid - stepDist);
         else            st.zoneUpper = MathMax(st.zoneUpper, ask + stepDist);
      }
      SaveCoreStateGV();
      DrawSignalArrow(isHedge ? "HDG" : "DCA", wantDir, (wantDir > 0) ? ask : bid);
      st.statusText = (isHedge ? "MATH HDG " : "SMART DCA ") + DoubleToString(nextLot, 2) + "L";
      gStatusText   = "[" + st.tag + "] " + st.statusText;
   }
   else gLastOrderFailTime = TimeCurrent();
}

//+------------------------------------------------------------------+
//| ENTRY ENGINES: M1 FAST SCALP + SWING QUANT                       |
//+------------------------------------------------------------------+
void ExecuteScalpEntry()
{
   if(!InpEnableScalpEngine || gTradingPaused) return;
   if(!IsTradeExecutionAllowed() || !IsSpreadAcceptable()) return;
   if((TimeCurrent() - gLastOrderFailTime) < 10) return;
   if(iBars(_Symbol, PERIOD_M1) < 60) return;

   BasketInfo b;
   GetBasketInfo(InpMagicScalp, b);
   if(b.totalCount > 0) return;
   if((TimeCurrent() - gScalp.lastCloseTime) < 20) return;
   if(gHmmState == HMM_PANIC) return;

   int    dir = 0;
   string tag = "";

   // Priority 1: Multi-TF Wick-Range + EMA21 Sniper Confluence
   if(InpUseWickRangeTrend && gWickConsensusDir != 0 && (gWickTfDir[0] == gWickConsensusDir || gWickTfDir[2] == gWickConsensusDir))
   {
      dir = gWickConsensusDir;
      tag = gWickEma21Confl ? "WK_E21" : "WICKTR";
   }

   // Priority 2: EMA21 Near + Clean Structure Bounce (M1 / M3 / M5) aligned with 10-TF Matrix
   if(dir == 0 && InpUseEma21Scalp)
   {
      int e1 = CheckEma21StructureBounce(PERIOD_M1);
      int e5 = CheckEma21StructureBounce(PERIOD_M5);
      int sig = (e5 != 0) ? e5 : e1;
      if(sig > 0 && gMtfBullCount >= 6)      { dir = 1;  tag = "EMA21S"; }
      else if(sig < 0 && gMtfBearCount >= 6) { dir = -1; tag = "EMA21S"; }
   }

   // Priority 3: Trend Killer M1 Pullback (EMA9 / EMA21 + RSI)
   if(dir == 0 && !gEquityThrottled)
   {
      double e9  = CalcFastEma(PERIOD_M1, 9, 1);
      double e21 = CalcFastEma(PERIOD_M1, 21, 1);
      double rsi = CalcFastRsi(PERIOD_M1, 14, 1);
      double c1  = iClose(_Symbol, PERIOD_M1, 1), o1 = iOpen(_Symbol, PERIOD_M1, 1);

      if(e9 > e21 && c1 > e9 && c1 > o1 && rsi >= 48.0 && rsi <= 72.0 && gMtfBullCount >= 6)
      { dir = 1; tag = "TK_PULL"; }
      else if(e9 < e21 && c1 < e9 && c1 < o1 && rsi <= 52.0 && rsi >= 28.0 && gMtfBearCount >= 6)
      { dir = -1; tag = "TK_PULL"; }
   }

   if(dir == 0) return;

   // Live Volume, VWAP, Tick Tape & L2 DOM Protection Filters
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(InpVwapScalpFilter && gSessionVwap > 0.0)
   {
      if(dir > 0 && bid < gSessionVwap) return;
      if(dir < 0 && ask > gSessionVwap) return;
   }
   if(InpUseTickTapeFilter && gTickCount >= 20)
   {
      if(dir > 0 && gTapeBuyPct < 42.0) return;
      if(dir < 0 && gTapeBuyPct > 58.0) return;
   }
   if(gDomAvailable)
   {
      if(dir > 0 && gDomWallDir < 0) return;
      if(dir < 0 && gDomWallDir > 0) return;
   }
   if(gCurrentRvol < gEffMinRvol * 0.85) return;

   double lot = CalcBaseLot(true);
   ENUM_ORDER_TYPE oType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(oType, lot) || !CanAddExposure(InpMagicScalp, lot)) return;

   trade.SetExpertMagicNumber(InpMagicScalp);
   SetAutoFilling(_Symbol);
   string cmt = "SCALP_" + tag + (dir > 0 ? "_B" : "_S");
   bool ok = (dir > 0) ? trade.Buy(lot, _Symbol, 0.0, 0.0, 0.0, cmt)
                       : trade.Sell(lot, _Symbol, 0.0, 0.0, 0.0, cmt);
   if(ok && TradeRetcodeSuccessful())
   {
      gBasketCacheValid    = false;
      gScalp.entryTag      = tag;
      gScalp.lastEntryTime = TimeCurrent();
      gScalp.statusText    = "OPEN " + tag;
      gStatusText          = "[SCALP] " + cmt + " " + DoubleToString(lot, 2) + "L";
      ReconstructZoneState(gScalp);
      SaveCoreStateGV();
      DrawSignalArrow(tag, dir, (dir > 0) ? ask : bid);
   }
   else gLastOrderFailTime = TimeCurrent();
}

void ExecuteSwingEntry()
{
   if(!InpEnableSwingEngine || gTradingPaused) return;
   if(!IsTradeExecutionAllowed() || !IsSpreadAcceptable()) return;
   if((TimeCurrent() - gLastOrderFailTime) < 10) return;

   BasketInfo b;
   GetBasketInfo(InpMagicSwing, b);
   if(b.totalCount > 0) return;
   if((TimeCurrent() - gSwing.lastCloseTime) < 60) return;
   if(gHmmState == HMM_PANIC) return;

   string tag = "";
   int dir = EvaluateBayesianSwing(tag);
   if(dir == 0) return;

   double lot = CalcBaseLot(false);
   ENUM_ORDER_TYPE oType = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!HasEnoughMargin(oType, lot) || !CanAddExposure(InpMagicSwing, lot)) return;

   trade.SetExpertMagicNumber(InpMagicSwing);
   SetAutoFilling(_Symbol);
   string cmt = "SWING_" + tag + (dir > 0 ? "_B" : "_S");
   bool ok = (dir > 0) ? trade.Buy(lot, _Symbol, 0.0, 0.0, 0.0, cmt)
                       : trade.Sell(lot, _Symbol, 0.0, 0.0, 0.0, cmt);
   if(ok && TradeRetcodeSuccessful())
   {
      gBasketCacheValid    = false;
      gSwing.entryTag      = tag;
      gSwing.lastEntryTime = TimeCurrent();
      gSwing.statusText    = "OPEN " + tag;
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
      gDailyHalted  = false;
      if(InpPeakDDResetDaily) gPeakEquity = eq; // v18.24 FIX4
      SaveCoreStateGV();
   }
   if(gDayStartEquity <= 0.0) gDayStartEquity = eq;
   if(eq > gPeakEquity) { gPeakEquity = eq; SaveCoreStateGV(); }

   double dailyDD = (gDayStartEquity > 0.0) ? ((gDayStartEquity - eq) / gDayStartEquity) * 100.0 : 0.0;
   double peakDD  = (gPeakEquity > 0.0) ? ((gPeakEquity - eq) / gPeakEquity) * 100.0 : 0.0;
   gEquityThrottled = (InpUseEquityThrottle && peakDD >= InpThrottleDDPct);

   if((InpMaxDailyDDPct > 0.0 && dailyDD >= InpMaxDailyDDPct) ||
      (InpMaxPeakDDPct > 0.0 && peakDD >= InpMaxPeakDDPct))
   {
      if(!gDailyHalted)
      {
         gDailyHalted = true;
         gStatusText = "HALTED: Risk DD limit reached";
         SaveCoreStateGV();
      }
   }

   // Keep retrying liquidation on every tick until both baskets are flat.
   if(gDailyHalted)
   {
      CloseBasketSafe(gScalp, "RISK DD HALT");
      CloseBasketSafe(gSwing, "RISK DD HALT");
   }

   // Friday Weekend Close Guard (Gold/FX only; crypto is not session-limited)
   if(InpFridayCloseGuard && !gIsCrypto)
   {
      MqlDateTime udt;
      TimeToStruct(TimeGMT(), udt);
      if(udt.day_of_week == 5 && udt.hour >= InpFridayGuardHourUTC)
      {
         BasketInfo sc, sw;
         GetBasketInfo(InpMagicScalp, sc);
         GetBasketInfo(InpMagicSwing, sw);
         if(sc.totalCount > 0 && sc.netPL > 0.50) CloseBasketSafe(gScalp, "FRIDAY PROFIT LOCK");
         if(sw.totalCount > 0 && sw.netPL > 0.50) CloseBasketSafe(gSwing, "FRIDAY PROFIT LOCK");
      }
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

void CreateLabel(string name, int x, int y, string text, color clr, int fontSize = 8)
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

void UpdatePanel(bool force = false)
{
   if(!InpShowHUD) return;
   if(!force && (TimeCurrent() - gLastUiUpdate) < 1) return;
   gLastUiUpdate = TimeCurrent();

   BasketInfo sc, sw;
   GetBasketInfo(InpMagicScalp, sc);
   GetBasketInfo(InpMagicSwing, sw);

   int x = 12, y = 18, w = 445, h = 232;
   CreateRect(gPrefix + "BG", x, y, w, h, C'16,20,28', C'55,80,120');

   string advTag = (gSwingFreezeLocked || gScalpFreezeLocked)
                   ? " | [1:1 LOCKED]"
                   : (" | RBank:$" + DoubleToString(gScalpRescueBank, 1));
   CreateLabel(gPrefix + "HDR", x + 10, y + 8,
               "DUAL QUANT v18.24 [" + gAssetProfile + "] | " + _Symbol + advTag, C'90,195,255', 9);

   string hmmStr = (gHmmState == HMM_TRENDING) ? "TREND" : (gHmmState == HMM_PANIC ? "PANIC" : "RANGE");
   CreateLabel(gPrefix + "L1", x + 10, y + 28,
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
               " | DOM:" + domStr, C'150,210,255', 8);

   CreateLabel(gPrefix + "L5", x + 10, y + 100,
               "Bayes B/S:" + DoubleToString(gLastBayesBuy, 2) + "/" + DoubleToString(gLastBayesSell, 2) +
               " | MC:" + DoubleToString(gMcWinProbBuy * 100.0, 0) + "% | Top:" + gTopSetupText, clrSilver, 8);

   CreateLabel(gPrefix + "L6", x + 10, y + 120,
               "SCALP [" + IntegerToString(sc.totalCount) + "]: P/L $" + DoubleToString(sc.netPL, 2) +
               " | B:" + DoubleToString(sc.buyLots, 2) + " S:" + DoubleToString(sc.sellLots, 2) + " | " + gScalp.statusText,
               (sc.netPL >= 0.0) ? clrLime : clrSalmon, 8);

   CreateLabel(gPrefix + "L7", x + 10, y + 138,
               "SWING [" + IntegerToString(sw.totalCount) + "]: P/L $" + DoubleToString(sw.netPL, 2) +
               " | B:" + DoubleToString(sw.buyLots, 2) + " S:" + DoubleToString(sw.sellLots, 2) + " | " + gSwing.statusText,
               (sw.netPL >= 0.0) ? clrLime : clrSalmon, 8);

   CreateLabel(gPrefix + "L8", x + 10, y + 158,
               "Harvested:+$" + DoubleToString(gHarvestNetBank, 2) + " | Status: " + gStatusText, C'200,220,245', 8);

   // One-Click Live Control Buttons
   CreateButton(gPrefix + "BTN_PAUSE", x + 10,  y + 186, 135, 32,
                gTradingPaused ? "RESUME ENTRIES" : "PAUSE ENTRIES",
                gTradingPaused ? C'40,140,70' : C'170,120,25', clrWhite);
   CreateButton(gPrefix + "BTN_CLOSE", x + 155, y + 186, 135, 32,
                "CLOSE ALL", C'185,45,45', clrWhite);
   CreateButton(gPrefix + "BTN_RESET", x + 300, y + 186, 135, 32,
                "RESET HALT", gDailyHalted ? C'60,90,170' : C'60,65,80', clrWhite);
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
//| MT5 LIFECYCLE EVENTS                                             |
//+------------------------------------------------------------------+
int OnInit()
{
   CalibrateAssetProfile();
   if(InpUseFreezeLock && !gIsHedgingAccount && InpRecMode != REC_DCA_ONLY)
      Print("WARNING: Netting account detected. Freeze-lock/independent hedge legs are unavailable; recovery must operate without position hedging.");
   if(InpMagicScalp == InpMagicSwing || InpMaxSingleLot <= 0.0 ||
      InpMaxBasketLots <= 0.0 || InpMaxCombinedLots <= 0.0 ||
      InpMaxDailyDDPct < 0.0 || InpMaxPeakDDPct < 0.0 ||
      InpDcaMultiplier < 1.0 || InpHedgeMultiplier <= 0.0 || InpMaxDcaCount < 1)
   {
      Print("INIT FAILED: Invalid magic numbers or risk/recovery inputs.");
      return INIT_PARAMETERS_INCORRECT;
   }
   InitBasketState(gScalp, InpMagicScalp, "SCALP", true);
   InitBasketState(gSwing, InpMagicSwing, "SWING", false);
   InitAdaptiveTagWeights();

   ArrayInitialize(gTickDirs, 0);
   ArrayInitialize(gMtfEmaDir, 0);
   ArrayInitialize(gWickTfDir, 0);
   ArrayInitialize(gWickTfAtEma21, false);

   gDayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   gPeakEquity     = gDayStartEquity;
   MqlDateTime initDT;
   TimeToStruct(TimeCurrent(), initDT);
   gLastDayKey = initDT.year * 10000 + initDT.mon * 100 + initDT.day;

   LoadCoreStateGV();
   LoadAdvHedgeStateGV();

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
   SaveCoreStateGV();
   SaveAdvHedgeStateGV();

   EventSetTimer(15);
   gStatusText = "v18.24 Fix Build Ready [" + gAssetProfile + "]";
   UpdatePanel(true);

   Print("ULTIMATE QUANT SMC v18.24 Initialized on ", _Symbol,
         " Profile=", gAssetProfile, " RescueBank=$", DoubleToString(gScalpRescueBank, 2));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(gDomSubscribed) MarketBookRelease(_Symbol);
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
      CloseBasketSafe(gScalp, "MANUAL CLOSE ALL");
      CloseBasketSafe(gSwing, "MANUAL CLOSE ALL");
      UpdatePanel(true);
   }
   else if(sparam == gPrefix + "BTN_RESET")
   {
      // v18.24 FIX4: manual reset of the DD halt. Peak and day-start equity restart from now.
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      double eq = AccountInfoDouble(ACCOUNT_EQUITY);
      gPeakEquity     = eq;
      gDayStartEquity = eq;
      gDailyHalted    = false;
      SaveCoreStateGV();
      gStatusText = "HALT RESET BY USER";
      UpdatePanel(true);
   }
}

void OnTimer()
{
   UpdateSessionsAndRanges();
   UpdateGarchAndHmm();
   UpdateMonteCarloProb();
   UpdateMtfEma21Matrix();
   UpdateMtfWickTrendMatrix();
   UpdateInstitutionalVolumeSuite();
   UpdatePanel(true);
}

void OnTick()
{
   gBasketCacheValid = false;
   UpdateKalmanFilter();
   UpdateTickTapePressure();

   datetime m1Time = iTime(_Symbol, PERIOD_M1, 0);
   if(m1Time != gLastM1BarTime)
   {
      gLastM1BarTime = m1Time;
      UpdateMtfEma21Matrix();
      UpdateMtfWickTrendMatrix();
   }

   datetime m5Time = iTime(_Symbol, PERIOD_M5, 0);
   if(m5Time != gLastM5BarTime)
   {
      gLastM5BarTime = m5Time;
      UpdateGarchAndHmm();
      UpdateMonteCarloProb();
      UpdateInstitutionalVolumeSuite();
   }

   ManageAccountGuards();

   // 1) Manage Open Baskets (Cross-Rescue, Freeze Lock/Unwind, Harvest, Trail, Prune, Recovery)
   ManageUnlimitedTrendExit(gScalp);
   ManageDynamicPartialPruning(gScalp);
   ManageSmartRecovery(gScalp);

   ManageUnlimitedTrendExit(gSwing);
   ManageDynamicPartialPruning(gSwing);
   ManageSmartRecovery(gSwing);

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