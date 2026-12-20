//+------------------------------------------------------------------+
//|                        XAUUSD_StackFlip_Compounder_EA_v1_06.mq5  |
//|         MTF 1:2 Risk-Reward Stack Compounding & Flip Scalper     |
//|         FOR DEMO & STRATEGY TESTER USE - HIGH RISK STRATEGY      |
//+------------------------------------------------------------------+
//| Same logic as v1.05: a stack of N market positions, one basket   |
//| stop (-1R), one basket target (+2R), basket profit trailing,     |
//| higher-timeframe trend filter, M1 EMA + RSI entry.               |
//|                                                                  |
//| v1.06 changes                                                    |
//|  1. Signals read only CLOSED candles (entry TF and HTF), so no   |
//|     signal flicker inside a candle. One entry per signal candle. |
//|  2. Second higher timeframe (default H1): both HTFs must agree.  |
//|  3. Over-extension block: no entry when the close is more than   |
//|     X ATR away from the slow EMA.                                |
//|  4. RSI mode "cross": RSI must cross the level within the last N |
//|     closed candles (old "level" mode still available).           |
//|  5. Cooldown in candles: 1 candle after a win, 3 after a loss    |
//|     (plus the old seconds cooldown).                             |
//|  6. Lot mode "risk by ATR" (default): lot sized so that the      |
//|     stack loses about the basket stop when price moves           |
//|     ATR x mult, capped by the old free-margin % budget.          |
//|  7. Spread rule removed (user request).                          |
//|  8. Breakeven lock: once trailing is armed (+1R), the stack is   |
//|     closed if profit falls to +0.2R (does not wait for -1R).     |
//|  9. Flip: opposite closed-candle signal while the stack is in    |
//|     profit -> close the stack and open the opposite stack        |
//|     (momentum signal mode only).                                 |
//| 10. Target mode "ATR": stop = ATR x mult in price, target =      |
//|     stop x R:R, trailing start = stop x R.                       |
//| 11. Close retry lock per ticket + broker volume-limit check.     |
//| 12. Netting account warning (positions merge into one).          |
//| 13. Peak / trailing state saved in terminal global variables,   |
//|     so a restart keeps the trail.                                |
//| 14. Panel fixed: balance + equity, net P/L, today P/L.          |
//| 15. Stack stop capped to the account as it is now, plus a       |
//|     stop-out guard: the EA closes its own stack at the broker    |
//|     stop-out level + 50% margin level, before the broker does.   |
//| 16. Small account: only the min-lot legs that fit the risk open  |
//|     (at least 1). Trades never stop because of this.             |
//| 17. Optional Friday-late lot factor (0.25-1, OFF = 1): smaller   |
//|     lots before the weekend gap. Trades never stop.              |
//| 18. Panel: guard level, legs of the next stack, stacks today.    |
//| 19. Any symbol (XAUUSD, BTCUSD ...): money from tick value, lots |
//|     from broker step, slippage at least 2x the live spread, no   |
//|     Friday factor on symbols that trade at the weekend.          |
//|     Use another Magic per symbol if you run several charts.      |
//| Optional (OFF by default): rollover no-entry window, daily max   |
//| loss (blocks new stacks for the rest of the server day).         |
//|                                                                  |
//| No broker SL/TP is sent; exits are basket closes by the EA.      |
//| Nothing here is sure to make money: test on demo first.          |
//+------------------------------------------------------------------+
#property copyright "XAUUSD StackFlip Compounder EA"
#property version   "1.06"
#property description "v1.06: closed-candle signals, 2 HTF filter, ATR risk lots, breakeven lock, profit flip, restart-safe trail, no spread rule."
#include <Trade\Trade.mqh>

//--- Enums
enum ENUM_SIGNAL_MODE
{
   SIGNAL_MOMENTUM_FLIP  = 0, // LTF EMA + RSI Momentum / Reversal Flip
   SIGNAL_ALTERNATE_FLIP = 1, // Strict Alternate Flip (Buy -> Sell -> Buy)
   SIGNAL_MANUAL_ONLY    = 2  // Manual Buttons Only (Auto-Lot & Basket TP/SL Active)
};
enum ENUM_TARGET_MODE
{
   TARGET_PCT_BALANCE    = 0, // % of Account Balance
   TARGET_FIXED_USD      = 1, // Fixed USD Basket Profit/Loss
   TARGET_ATR            = 2  // ATR distance (stop = ATR x mult, target = stop x R:R)
};
enum ENUM_LOT_MODE
{
   LOT_RISK_ATR          = 0, // Risk by ATR (stop loss money / ATR distance), margin capped
   LOT_MARGIN_PCT        = 1, // Free Margin % per stack (v1.05 style)
   LOT_FIXED             = 2  // Fixed lot per position
};
enum ENUM_RSI_MODE
{
   RSI_CROSS             = 0, // RSI crossed the level in the last N closed candles
   RSI_LEVEL             = 1  // RSI above / below the level (v1.05 style)
};

//--- Input Parameters
input group "=== Core Stack & Compounding Settings (1:2 R:R Preset) ==="
input ulong            InpMagicNumber      = 202655;              // Magic Number
input string           InpTradeComment     = "StackFlip_MTF_1to2";// Order Comment
input int              InpStackCount       = 7;                   // Positions Per Stack (e.g., 7 or 8)
input ENUM_LOT_MODE    InpLotMode          = LOT_RISK_ATR;        // Lot Mode
input double           InpMarginUsePct     = 35.0;                // Free Margin % Used Per Full Stack (cap in every auto mode)
input double           InpFixedLot         = 0.10;                // Fixed Lot (Lot Mode = Fixed)
input double           InpMaxLotPerTrade   = 15.00;               // Hard Max Lot Cap Per Position
input bool             InpUseAsyncBurst    = true;                // Use Async Burst Execution (Live/Demo)

input group "=== 1:2 Basket Exit & Trailing (Zero Broker SL/TP) ==="
input ENUM_TARGET_MODE InpTargetMode       = TARGET_PCT_BALANCE;  // Basket Target/SL Mode
input double           InpTargetValue      = 30.0;                // Reward Target (% Balance or Fixed USD = 2R)
input double           InpStopLossValue    = 15.0;                // Stack Max Loss (% Balance or Fixed USD = 1R, 0=Off)
input bool             InpUseBasketTrail   = true;                // Enable Smart Basket Profit Trailing
input double           InpTrailStartValue  = 15.0;                // Start Trailing at +1R (% Balance or Fixed USD)
input double           InpTrailDropPct     = 25.0;                // Close Stack if Profit Drops % from Peak
input bool             InpUseBELock        = true;                // Breakeven Lock after trailing arms
input double           InpBELockR          = 0.2;                 // Breakeven Lock: keep at least this many R
input double           InpCommissionPerLot = 0.0;                 // Est. Round-Trip Commission/Lot (USD) for Net Check

input group "=== ATR (Risk Lots + ATR Target Mode) ==="
input ENUM_TIMEFRAMES  InpATRTF            = PERIOD_M15;          // ATR Timeframe
input int              InpATRPeriod        = 14;                  // ATR Period
input double           InpATRSLMult        = 1.5;                 // Stop distance = ATR x this
input double           InpATRRR            = 2.0;                 // ATR Target Mode: target = stop x this (R:R)
input double           InpATRTrailR        = 1.0;                 // ATR Target Mode: trailing starts at this many R

input group "=== Multi-Timeframe (MTF) Higher-Timeframe Trend Filter ==="
input bool             InpUseHTFFilter     = true;                // Enable Higher-Timeframe 1 Trend Filter
input ENUM_TIMEFRAMES  InpHTF              = PERIOD_M15;          // Higher Timeframe 1
input bool             InpUseHTF2          = true;                // Enable Higher-Timeframe 2 (must agree with HTF 1)
input ENUM_TIMEFRAMES  InpHTF2             = PERIOD_H1;           // Higher Timeframe 2
input int              InpHTFFastEMA       = 9;                   // HTF Fast EMA Period
input int              InpHTFSlowEMA       = 21;                  // HTF Slow EMA Period
input bool             InpHTFRequirePrice  = true;                // Require HTF Close Above/Below HTF Fast EMA

input group "=== Entry Signal & Flip Engine (Lower Timeframe, closed candles) ==="
input ENUM_SIGNAL_MODE InpSignalMode       = SIGNAL_MOMENTUM_FLIP;// Entry / Flip Mode
input ENUM_TIMEFRAMES  InpSignalTF         = PERIOD_M1;           // Entry Signal Timeframe (e.g., M1, M5)
input int              InpFastEMA          = 5;                   // Entry Fast EMA Period
input int              InpSlowEMA          = 13;                  // Entry Slow EMA Period
input int              InpRSIPeriod        = 7;                   // Entry RSI Period
input ENUM_RSI_MODE    InpRSIMode          = RSI_CROSS;           // RSI Mode
input int              InpRSICrossBars     = 3;                   // RSI Cross: look back this many closed candles
input double           InpRSIBuyLevel      = 55.0;                // RSI Level for Buy Momentum
input double           InpRSISellLevel     = 45.0;                // RSI Level for Sell Momentum
input double           InpMaxExtATR        = 1.5;                 // Max distance close <-> slow EMA in ATR (0 = Off)
input bool             InpAllowSameDir     = true;                // Allow Same Direction Re-Entry
input bool             InpFlipOnOpposite   = true;                // Flip: opposite signal + stack in profit -> close & reverse
input double           InpFlipMinR         = 0.0;                 // Flip: min stack profit in R (0 = any net profit)
input int              InpCooldownSec      = 5;                   // Cooldown Seconds After Stack Close
input int              InpCoolBarsWin      = 1;                   // Cooldown Candles After a Profit Close
input int              InpCoolBarsLoss     = 3;                   // Cooldown Candles After a Loss Close
input bool             InpFitLegsToRisk    = true;                // Small account: open only as many min-lot legs as the risk allows (min 1)

input group "=== Optional Filters (OFF by default) ==="
input bool             InpUseRollover      = false;               // Block new stacks in the rollover window (server time)
input int              InpRollStartHour    = 23;                  // Rollover window start hour
input int              InpRollStartMin     = 50;                  // Rollover window start minute
input int              InpRollEndHour      = 1;                   // Rollover window end hour
input int              InpRollEndMin       = 5;                   // Rollover window end minute
input double           InpDailyMaxLossPct  = 0.0;                 // Daily max loss % of day-start balance (0 = Off)
input double           InpFridayLotFactor  = 1.0;                 // Friday late: lot x this (0.25-1, 1 = Off; trades never stop)
input int              InpFridayLateHours  = 3;                   // Friday late = last N hours of the server day

input group "=== Safety Guards & UI ==="
input double           InpMinMarginLvlPct  = 150.0;               // Min Margin Level % to Open New Stack (0 = Off)
input double           InpStopOutGuardAdd  = 50.0;                // Close own stack at broker Stop-Out level + this many % (0 = Off)
input int              InpAsyncLockSec     = 5;                   // Async Fill Lock Window (Seconds)
input int              InpCloseRetrySec    = 3;                   // Seconds before a close is sent again for the same ticket
input int              InpSlippagePoints   = 30;                  // Max Slippage (Points; EA uses at least 2x the live spread)
input bool             InpShowPanel        = true;                // Show On-Chart Control Panel

//--- Global Variables
CTrade   g_Trade;
int      g_HandleFastEMA      = INVALID_HANDLE;
int      g_HandleSlowEMA      = INVALID_HANDLE;
int      g_HandleRSI          = INVALID_HANDLE;
int      g_HandleSigATR       = INVALID_HANDLE;
int      g_HandleRiskATR      = INVALID_HANDLE;
int      g_HandleHTFFast      = INVALID_HANDLE;
int      g_HandleHTFSlow      = INVALID_HANDLE;
int      g_HandleHTF2Fast     = INVALID_HANDLE;
int      g_HandleHTF2Slow     = INVALID_HANDLE;
bool     g_AutoEnabled        = true;
bool     g_ClosingBasket      = false;
double   g_PeakBasketPnL      = 0.0;
bool     g_TrailArmed         = false;
int      g_LastDir            = 0;      // +1 = Buy, -1 = Sell, 0 = None
int      g_PrevCount          = 0;
int      g_ExpectedStackCount = 0;
datetime g_LastCloseTime      = 0;
datetime g_LastCloseBar       = 0;      // signal-TF candle open time when the last stack closed
bool     g_LastCloseWin       = true;
double   g_LastNetPnL         = 0.0;
datetime g_BurstLockUntil     = 0;
datetime g_OpenRetryAt        = 0;      // after a failed stack open: wait before the next try
double   g_RoundStartBal      = 0.0;
double   g_StackDist          = 0.0;    // ATR stop distance (price) frozen at stack open
double   g_StackLotFactor     = 1.0;    // Friday lot factor used at stack open (scales % / USD exits)
double   g_SavedFac   = -1.0;
datetime g_SigBar             = 0;      // open time of the closed candle the cached signal belongs to
int      g_CachedSig          = 0;
datetime g_LastEntryBar       = 0;      // signal candle already used for an entry
datetime g_FlipCheckedBar     = 0;
int      g_PendingFlip        = 0;
datetime g_PendingFlipUntil   = 0;
datetime g_DayStart           = 0;
double   g_DayStartBal        = 0.0;
int      g_StacksToday        = 0;
bool     g_Netting            = false;
ulong    g_CloseTk[];
datetime g_CloseAt[];
string   g_StatusMsg          = "READY (MTF 1:2)";
const string UI_PREFIX        = "SFC_";

// saved-state cache (only write global variables when a value changes)
double   g_SavedPeak  = -1.0e300;
double   g_SavedArmed = -1.0;
double   g_SavedBal   = -1.0;
double   g_SavedDist  = -1.0;
double   g_SavedDir   = -9.0;

//+------------------------------------------------------------------+
//| Helper: Format Timeframe Label (e.g. PERIOD_M15 -> M15)          |
//+------------------------------------------------------------------+
string TimeframeLabel(ENUM_TIMEFRAMES tf)
{
   string s = EnumToString(tf);
   StringReplace(s, "PERIOD_", "");
   return s;
}

//+------------------------------------------------------------------+
//| Helper: Check Terminal, EA & Symbol Trading Permissions          |
//+------------------------------------------------------------------+
bool IsOpenAllowed()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
      return false;
   if(!MQLInfoInteger(MQL_TESTER) && !TerminalInfoInteger(TERMINAL_CONNECTED))
      return false;
   long tradeMode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(tradeMode == SYMBOL_TRADE_MODE_DISABLED || tradeMode == SYMBOL_TRADE_MODE_CLOSEONLY)
      return false;
   return true;
}

bool IsCloseAllowed()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED))
      return false;
   if(!MQLInfoInteger(MQL_TESTER) && !TerminalInfoInteger(TERMINAL_CONNECTED))
      return false;
   long tradeMode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(tradeMode == SYMBOL_TRADE_MODE_DISABLED)
      return false;
   return true;
}

//+------------------------------------------------------------------+
//| Helper: is the symbol inside a trade session right now?          |
//| (no orders are sent while the market is closed -> no broker      |
//|  "market closed" rejects)                                        |
//+------------------------------------------------------------------+
bool g_HasSessions = true;   // false if the broker lists no trade sessions at all (then never block)

bool g_WeekendTrading = false; // symbol trades on Saturday/Sunday (crypto): no weekend gap

// a real (from != to) trade session on this day?
bool HasSessionOn(ENUM_DAY_OF_WEEK d)
{
   datetime f = 0, e = 0;
   for(uint i = 0; i < 10; i++)
   {
      if(!SymbolInfoSessionTrade(_Symbol, d, i, f, e)) break;
      if(f != e) return true;
   }
   return false;
}

bool BrokerListsSessions()
{
   datetime f = 0, e = 0;
   for(int d = 0; d < 7; d++)
      if(SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)d, 0, f, e))
         return true;
   return false;
}

bool InTradeSession()
{
   if(!g_HasSessions) return true;
   MqlDateTime t;
   datetime srv = TimeTradeServer();      // current server time (TimeCurrent is only the last tick time)
   if(srv <= 0) srv = TimeCurrent();
   TimeToStruct(srv, t);
   long now = (long)t.hour * 3600 + (long)t.min * 60 + (long)t.sec;
   datetime from = 0, to = 0;
   for(uint i = 0; i < 10; i++)
   {
      if(!SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)t.day_of_week, i, from, to))
         break;
      if(from == to) continue;            // empty session entry
      long f = (long)from % 86400;
      long e = (long)to;
      if(e > 86400) e = 86400;
      if(e <= f) e += 86400;              // session written across midnight
      if(now >= f && now < e) return true;
      if(now + 86400 >= f && now + 86400 < e) return true;
   }
   return false;                          // no session covers this moment (or none listed today)
}

//+------------------------------------------------------------------+
//| Helper: Select Broker-Supported Filling Mode                     |
//+------------------------------------------------------------------+
void ConfigureTradeFilling()
{
   long fillFlags = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fillFlags & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      g_Trade.SetTypeFilling(ORDER_FILLING_FOK);
   else if((fillFlags & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      g_Trade.SetTypeFilling(ORDER_FILLING_IOC);
   else
      g_Trade.SetTypeFilling(ORDER_FILLING_RETURN);
}

//+------------------------------------------------------------------+
//| Helper: Check for Any In-Flight / Pending Orders for This EA     |
//+------------------------------------------------------------------+
bool HasInFlightOrders()
{
   int total = OrdersTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket == 0) continue;
      if(!OrderSelect(ticket)) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagicNumber) continue;
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Helper: Normalize Lot Size to Symbol Rules                       |
//+------------------------------------------------------------------+
double NormalizeLot(double lot, bool allowZero = false)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;
   if(maxLot <= 0.0)  maxLot  = InpMaxLotPerTrade;
   double capLot = MathMin(maxLot, InpMaxLotPerTrade);
   if(capLot < minLot) capLot = minLot;   // a cap below the broker minimum would only give rejected orders
   double steps = MathFloor(lot / stepLot + 1e-9);
   double norm  = steps * stepLot;
   if(norm < minLot)
   {
      if(allowZero) return 0.0;
      norm = minLot;
   }
   if(norm > capLot) norm = MathFloor(capLot / stepLot + 1e-9) * stepLot;
   int digits = 2;
   if(stepLot < 0.01) digits = 3;
   else if(stepLot >= 1.0) digits = 0;
   else if(stepLot >= 0.1) digits = 1;
   return NormalizeDouble(norm, digits);
}

//+------------------------------------------------------------------+
//| Helper: read one closed-candle value from an indicator handle    |
//+------------------------------------------------------------------+
double BufVal(int handle, int shift)
{
   if(handle == INVALID_HANDLE) return 0.0;
   double b[];
   ArraySetAsSeries(b, true);
   if(CopyBuffer(handle, 0, shift, 1, b) < 1) return 0.0;
   return b[0];
}

//+------------------------------------------------------------------+
//| Slippage in points: the input, or 2x the live spread if wider    |
//| (BTC and other wide-spread symbols would be requoted otherwise)  |
//+------------------------------------------------------------------+
ulong DevPoints()
{
   long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   long dev = MathMax((long)MathMax(0, InpSlippagePoints), 2 * MathMax((long)0, spr));
   return (ulong)dev;
}

//+------------------------------------------------------------------+
//| Helper: money value of a price move for 1.0 lot                  |
//+------------------------------------------------------------------+
double MoneyPerLotForDist(double dist)
{
   if(dist <= 0.0) return 0.0;
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tickVal <= 0.0) tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize > 0.0 && tickVal > 0.0)
      return dist / tickSize * tickVal;
   double contract = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
   if(contract <= 0.0) contract = 100.0;
   return dist * contract;
}

//+------------------------------------------------------------------+
//| Helper: ATR stop distance (price) from the last closed candle    |
//+------------------------------------------------------------------+
double CurrentStopDist()
{
   double atr = BufVal(g_HandleRiskATR, 1);
   if(atr <= 0.0) return 0.0;
   return atr * MathMax(0.1, InpATRSLMult);
}

//+------------------------------------------------------------------+
//| Helper: money the stack may lose (1R) for lot sizing             |
//+------------------------------------------------------------------+
double PlannedRiskUSD()
{
   if(InpStopLossValue <= 0.0) return 0.0;
   if(InpTargetMode == TARGET_FIXED_USD) return InpStopLossValue;
   // balance, or equity if other trades are floating a loss (smaller lots in drawdown)
   double base = MathMin(AccountInfoDouble(ACCOUNT_BALANCE), AccountInfoDouble(ACCOUNT_EQUITY));
   return MathMax(0.0, base) * (InpStopLossValue / 100.0);
}

//+------------------------------------------------------------------+
//| Helper: Calculate Lot Per Position                               |
//+------------------------------------------------------------------+
double MarginCapLot(ENUM_ORDER_TYPE orderType, bool useEquityEstimate)
{
   double baseMargin = useEquityEstimate
                       ? AccountInfoDouble(ACCOUNT_EQUITY)
                       : AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(baseMargin <= 0.0)
      return 0.0;
   double price = (orderType == ORDER_TYPE_BUY)
                  ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                  : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double marginOneLot = 0.0;
   if(!OrderCalcMargin(orderType, _Symbol, 1.0, price, marginOneLot) || marginOneLot <= 0.0)
   {
      long leverage = AccountInfoInteger(ACCOUNT_LEVERAGE);
      if(leverage <= 0) leverage = 500;
      double contractSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE);
      if(contractSize <= 0.0) contractSize = 100.0;
      marginOneLot = (contractSize * price) / (double)leverage;
   }
   if(marginOneLot <= 0.0)
      return 0.0;
   int stackCount = MathMax(1, InpStackCount);
   double usableMargin = baseMargin * (MathMin(95.0, MathMax(5.0, InpMarginUsePct)) / 100.0);
   double rawLot = (usableMargin * 0.98) / (marginOneLot * (double)stackCount);
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(rawLot < minLot)
   {
      if(marginOneLot * minLot <= usableMargin)
         return NormalizeLot(minLot, false);
      return 0.0;
   }
   return NormalizeLot(rawLot, true);
}

//+------------------------------------------------------------------+
//| Friday late: lot multiplier (weekend gap risk). Trades go on,    |
//| only the lot is smaller. Never below 0.25x.                      |
//+------------------------------------------------------------------+
double FridayLotFactor()
{
   double f = MathMin(1.0, MathMax(0.25, InpFridayLotFactor));
   if(f >= 1.0 || InpFridayLateHours <= 0 || g_WeekendTrading) return 1.0;
   datetime srv = TimeTradeServer();
   if(srv <= 0) srv = TimeCurrent();
   MqlDateTime t;
   TimeToStruct(srv, t);
   if(t.day_of_week == 5 && t.hour >= 24 - MathMin(24, InpFridayLateHours))
      return f;
   return 1.0;
}

//+------------------------------------------------------------------+
//| Legs for this stack. Risk-ATR mode on a small account: if the    |
//| minimum lot x all legs is more than the planned risk, open only  |
//| the legs that fit (at least 1), so the stack stop is not hit at  |
//| once. Every other case: the full Stack Count.                    |
//+------------------------------------------------------------------+
int PlannedLegs(double lotPerPos)
{
   int n = MathMax(1, InpStackCount);
   if(!InpFitLegsToRisk || InpLotMode != LOT_RISK_ATR || lotPerPos <= 0.0) return n;
   double risk   = PlannedRiskUSD();
   double perLot = MoneyPerLotForDist(CurrentStopDist());
   if(risk <= 0.0 || perLot <= 0.0) return n;
   double fit = risk / (perLot * lotPerPos);
   if(fit >= (double)n) return n;
   return MathMax(1, (int)MathFloor(fit + 1e-9));
}

double CalculateStackLotRaw(ENUM_ORDER_TYPE orderType, bool useEquityEstimate)
{
   if(InpLotMode == LOT_FIXED)
      return NormalizeLot(InpFixedLot, false);

   double capLot = MarginCapLot(orderType, useEquityEstimate);
   if(InpLotMode == LOT_MARGIN_PCT)
      return capLot;

   // LOT_RISK_ATR: total stack lots so that ATR x mult move = planned 1R loss
   double risk = PlannedRiskUSD();
   double dist = CurrentStopDist();
   double perLot = MoneyPerLotForDist(dist);
   if(risk <= 0.0 || perLot <= 0.0)
      return capLot;                       // no stop or no ATR yet -> margin budget only
   int stackCount = MathMax(1, InpStackCount);
   double riskLot = (risk / perLot) / (double)stackCount;
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double lot = NormalizeLot(riskLot, true);
   if(lot < minLot) lot = minLot;          // smallest tradable lot; basket stop still caps the loss in money
   if(capLot <= 0.0) return 0.0;           // margin budget cannot even hold the minimum lot
   return MathMin(lot, capLot);
}

double CalculateStackLot(ENUM_ORDER_TYPE orderType, bool useEquityEstimate = false)
{
   double lot = CalculateStackLotRaw(orderType, useEquityEstimate);
   double f   = FridayLotFactor();
   if(lot <= 0.0 || f >= 1.0) return lot;
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double small  = NormalizeLot(lot * f, true);
   return (small < minLot) ? minLot : small;
}

//+------------------------------------------------------------------+
//| Helper: Scan Active Stack Positions for This EA & Symbol         |
//+------------------------------------------------------------------+
void GetStackMetrics(int &count, int &dir, double &totalLots, double &netPnL)
{
   count     = 0;
   dir       = 0;
   totalLots = 0.0;
   netPnL    = 0.0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      long posType = PositionGetInteger(POSITION_TYPE);
      double vol   = PositionGetDouble(POSITION_VOLUME);
      double prof  = PositionGetDouble(POSITION_PROFIT);
      double swap  = PositionGetDouble(POSITION_SWAP);
      count++;
      totalLots += vol;
      netPnL    += (prof + swap - (vol * InpCommissionPerLot));
      if(dir == 0)
         dir = (posType == POSITION_TYPE_BUY) ? 1 : -1;
   }
}

//+------------------------------------------------------------------+
//| Helper: Basket stop / target / trail start in USD for this stack |
//+------------------------------------------------------------------+
void GetExitLevels(double totalLots, double &slUSD, double &tpUSD, double &trailUSD)
{
   slUSD = 0.0; tpUSD = 0.0; trailUSD = 0.0;
   if(InpTargetMode == TARGET_ATR)
   {
      double r = MoneyPerLotForDist(g_StackDist) * totalLots;
      if(r <= 0.0) return;
      slUSD    = (InpStopLossValue > 0.0) ? r : 0.0;    // stop "0 = Off" still respected
      tpUSD    = r * MathMax(0.1, InpATRRR);
      trailUSD = r * MathMax(0.0, InpATRTrailR);
      return;
   }
   double baseBal = g_RoundStartBal;
   if(baseBal <= 0.0) baseBal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(baseBal <= 0.0) baseBal = AccountInfoDouble(ACCOUNT_EQUITY);
   if(InpTargetMode == TARGET_PCT_BALANCE)
   {
      if(baseBal <= 0.0)
      {
         // no positive balance or equity: close on any loss, take any profit
         slUSD = (InpStopLossValue > 0.0) ? 0.01 : 0.0;
         tpUSD = 0.01; trailUSD = 0.01;
         return;
      }
      tpUSD    = baseBal * (InpTargetValue / 100.0);
      slUSD    = (InpStopLossValue > 0.0) ? baseBal * (InpStopLossValue / 100.0) : 0.0;
      trailUSD = baseBal * (InpTrailStartValue / 100.0);
   }
   else
   {
      tpUSD    = InpTargetValue;
      slUSD    = (InpStopLossValue > 0.0) ? InpStopLossValue : 0.0;
      trailUSD = InpTrailStartValue;
   }
   // Friday-late stack: lots were x factor, so the money levels are too (same price distance)
   double fac = MathMin(1.0, MathMax(0.25, g_StackLotFactor));
   tpUSD *= fac; slUSD *= fac; trailUSD *= fac;
}

//+------------------------------------------------------------------+
//| Stack stop never bigger than SL% of what the account has NOW.    |
//| If other trades or manual losses shrink the account while this   |
//| stack is open (or the minimum lot made the stack bigger than     |
//| planned), the stack closes before the broker stop-out does.      |
//| Account now = balance, or equity without this stack if lower,    |
//| never above the round start balance. Fixed USD mode: as set.     |
//+------------------------------------------------------------------+
double CapStopUSD(double slUSD, double stackPnL)
{
   if(slUSD <= 0.0 || InpStopLossValue <= 0.0 || InpTargetMode == TARGET_FIXED_USD)
      return slUSD;
   double base  = AccountInfoDouble(ACCOUNT_BALANCE);
   double eqOut = AccountInfoDouble(ACCOUNT_EQUITY) - stackPnL;
   if(eqOut < base) base = eqOut;
   if(g_RoundStartBal > 0.0 && g_RoundStartBal < base) base = g_RoundStartBal;
   if(base <= 0.0) return 0.01;            // nothing left outside the stack: close on any loss
   return MathMin(slUSD, base * (InpStopLossValue / 100.0) * MathMin(1.0, MathMax(0.25, g_StackLotFactor)));
}

//+------------------------------------------------------------------+
//| Stop-out guard: margin level % at which the EA closes its own    |
//| stack itself, before the broker stop-out can (0 = off).          |
//+------------------------------------------------------------------+
double GuardMarginLevel()
{
   if(InpStopOutGuardAdd <= 0.0) return 0.0;
   double so = AccountInfoDouble(ACCOUNT_MARGIN_SO_SO);
   if(AccountInfoInteger(ACCOUNT_MARGIN_SO_MODE) == ACCOUNT_STOPOUT_MODE_MONEY)
   {
      double margin = AccountInfoDouble(ACCOUNT_MARGIN);   // money stop-out -> same level in %
      so = (margin > 0.0) ? so / margin * 100.0 : 0.0;
   }
   if(so <= 0.0) so = 50.0;                // broker did not say: assume a common 50%
   return so + InpStopOutGuardAdd;
}

// one R in money: the stop if it is on, else the trailing start
double OneR(double slUSD, double trailUSD)
{
   if(slUSD > 0.0) return slUSD;
   return trailUSD;
}

//+------------------------------------------------------------------+
//| Saved state (terminal global variables), restart safe            |
//+------------------------------------------------------------------+
string GVKey(string k)
{
   return "SFC_" + IntegerToString((long)InpMagicNumber) + "_" + _Symbol + "_" + k;
}

void SaveState()
{
   double armed = g_TrailArmed ? 1.0 : 0.0;
   if(g_PeakBasketPnL != g_SavedPeak)  { GlobalVariableSet(GVKey("peak"),  g_PeakBasketPnL); g_SavedPeak  = g_PeakBasketPnL; }
   if(armed           != g_SavedArmed) { GlobalVariableSet(GVKey("armed"), armed);           g_SavedArmed = armed; }
   if(g_RoundStartBal != g_SavedBal)   { GlobalVariableSet(GVKey("bal"),   g_RoundStartBal); g_SavedBal   = g_RoundStartBal; }
   if(g_StackDist     != g_SavedDist)  { GlobalVariableSet(GVKey("dist"),  g_StackDist);     g_SavedDist  = g_StackDist; }
   if(g_StackLotFactor != g_SavedFac)  { GlobalVariableSet(GVKey("fac"),   g_StackLotFactor); g_SavedFac  = g_StackLotFactor; }
   if((double)g_LastDir != g_SavedDir) { GlobalVariableSet(GVKey("dir"),   (double)g_LastDir); g_SavedDir = (double)g_LastDir; }
}

void ClearState()
{
   GlobalVariableDel(GVKey("peak"));
   GlobalVariableDel(GVKey("armed"));
   GlobalVariableDel(GVKey("bal"));
   GlobalVariableDel(GVKey("dist"));
   GlobalVariableDel(GVKey("fac"));
   g_StackLotFactor = 1.0;
   g_SavedFac   = -1.0;
   g_SavedPeak  = -1.0e300;
   g_SavedArmed = -1.0;
   g_SavedBal   = -1.0;
   g_SavedDist  = -1.0;
}

void LoadState(int count, double netPnL)
{
   if(GlobalVariableCheck(GVKey("dir")))
      g_LastDir = (int)GlobalVariableGet(GVKey("dir"));
   if(count <= 0)
   {
      ClearState();
      return;
   }
   if(GlobalVariableCheck(GVKey("bal")))
   {
      g_RoundStartBal = GlobalVariableGet(GVKey("bal"));
      g_PeakBasketPnL = GlobalVariableCheck(GVKey("peak"))  ? GlobalVariableGet(GVKey("peak")) : 0.0;
      g_TrailArmed    = GlobalVariableCheck(GVKey("armed")) ? (GlobalVariableGet(GVKey("armed")) > 0.5) : false;
      g_StackDist     = GlobalVariableCheck(GVKey("dist"))  ? GlobalVariableGet(GVKey("dist")) : 0.0;
      g_StackLotFactor = GlobalVariableCheck(GVKey("fac"))  ? GlobalVariableGet(GVKey("fac"))  : 1.0;
      Print("StackFlip: restored stack state. Peak ", DoubleToString(g_PeakBasketPnL, 2),
            " trail ", (g_TrailArmed ? "armed" : "not armed"));
   }
   else
   {
      g_RoundStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
      g_PeakBasketPnL = MathMax(0.0, netPnL);
      g_TrailArmed    = false;
      g_StackDist     = 0.0;
      g_StackLotFactor = 1.0;
   }
   g_StackLotFactor = MathMin(1.0, MathMax(0.25, g_StackLotFactor));
   if(g_StackDist <= 0.0)
      g_StackDist = CurrentStopDist();
   if(g_RoundStartBal <= 0.0)
      g_RoundStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
}

//+------------------------------------------------------------------+
//| MTF Filter: one higher timeframe, closed candle (+1 / -1 / 0)    |
//+------------------------------------------------------------------+
int OneHTFBias(int hFast, int hSlow, ENUM_TIMEFRAMES tf, bool &ready)
{
   if(hFast == INVALID_HANDLE || hSlow == INVALID_HANDLE)
      return 0;
   double f = BufVal(hFast, 1);
   double s = BufVal(hSlow, 1);
   double c = iClose(_Symbol, tf, 1);
   if(f <= 0.0 || s <= 0.0 || c <= 0.0)
   {
      ready = false;                       // history / indicator not ready yet
      return 0;
   }
   bool bull = (f > s) && (!InpHTFRequirePrice || c > f);
   bool bear = (f < s) && (!InpHTFRequirePrice || c < f);
   if(bull) return 1;
   if(bear) return -1;
   return 0;
}

bool AnyHTFUsed()
{
   return InpUseHTFFilter || InpUseHTF2;
}

int GetHTFBias(bool &ready)
{
   ready = true;
   if(!AnyHTFUsed())
      return 0;
   int b1 = InpUseHTFFilter ? OneHTFBias(g_HandleHTFFast,  g_HandleHTFSlow,  InpHTF,  ready) : 0;
   int b2 = InpUseHTF2      ? OneHTFBias(g_HandleHTF2Fast, g_HandleHTF2Slow, InpHTF2, ready) : 0;
   if(InpUseHTFFilter && InpUseHTF2)
      return (b1 == b2) ? b1 : 0;
   return InpUseHTFFilter ? b1 : b2;
}

//+------------------------------------------------------------------+
//| Helper: broker volume limit (one direction, whole symbol)        |
//+------------------------------------------------------------------+
bool VolumeLimitAllows(int direction, double addLot)
{
   double limit = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
   if(limit <= 0.0) return true;
   double used = 0.0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long t = PositionGetInteger(POSITION_TYPE);
      if((direction == 1 && t == POSITION_TYPE_BUY) || (direction == -1 && t == POSITION_TYPE_SELL))
         used += PositionGetDouble(POSITION_VOLUME);
   }
   int ototal = OrdersTotal();
   for(int j = ototal - 1; j >= 0; j--)
   {
      ulong ot = OrderGetTicket(j);
      if(ot == 0) continue;
      if(!OrderSelect(ot)) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      long ty = OrderGetInteger(ORDER_TYPE);
      bool isBuy  = (ty == ORDER_TYPE_BUY || ty == ORDER_TYPE_BUY_LIMIT || ty == ORDER_TYPE_BUY_STOP || ty == ORDER_TYPE_BUY_STOP_LIMIT);
      bool isSell = (ty == ORDER_TYPE_SELL || ty == ORDER_TYPE_SELL_LIMIT || ty == ORDER_TYPE_SELL_STOP || ty == ORDER_TYPE_SELL_STOP_LIMIT);
      if((direction == 1 && isBuy) || (direction == -1 && isSell))
         used += OrderGetDouble(ORDER_VOLUME_CURRENT);
   }
   return (used + addLot <= limit + 1e-8);
}

//+------------------------------------------------------------------+
//| Action: Fire Burst Stack of N Positions                          |
//+------------------------------------------------------------------+
bool OpenStack(int direction)
{
   if(direction != 1 && direction != -1) return false;
   if(g_ClosingBasket)
   {
      g_StatusMsg = "WAIT: CLOSING BASKET";
      return false;
   }
   if(!IsOpenAllowed())
   {
      g_StatusMsg = "WAIT: TRADING DISABLED";
      return false;
   }
   if(!InTradeSession())
   {
      g_StatusMsg = "WAIT: MARKET CLOSED";
      return false;
   }
   if(AccountInfoDouble(ACCOUNT_BALANCE) <= 0.0 || AccountInfoDouble(ACCOUNT_EQUITY) <= 0.0)
   {
      g_StatusMsg = "ERR: BALANCE / EQUITY <= 0";
      return false;
   }
   if(TimeCurrent() < g_BurstLockUntil || HasInFlightOrders())
   {
      g_StatusMsg = "WAIT: BURST IN-FLIGHT";
      return false;
   }
   if(TimeCurrent() < g_OpenRetryAt)
   {
      g_StatusMsg = "WAIT: RETRY AFTER REJECT";
      return false;
   }
   double marginLvl = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   double guardLvl  = GuardMarginLevel();
   if(marginLvl > 0.0 &&
      ((InpMinMarginLvlPct > 0.0 && marginLvl < InpMinMarginLvlPct) ||
       (guardLvl > 0.0 && marginLvl < guardLvl * 1.5)))      // never open into the stop-out guard
   {
      g_StatusMsg = "WAIT: LOW MARGIN LVL";
      return false;
   }
   double dist = CurrentStopDist();
   if(InpTargetMode == TARGET_ATR && dist <= 0.0)
   {
      g_StatusMsg = "WAIT: ATR NOT READY";
      return false;
   }
   ENUM_ORDER_TYPE orderType = (direction == 1) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double lotPerPos = CalculateStackLot(orderType, false);
   double minLot    = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(lotPerPos <= 0.0 || lotPerPos < minLot)
   {
      g_StatusMsg = "ERR: INSUFFICIENT MARGIN";
      return false;
   }
   bool useAsync = InpUseAsyncBurst && !MQLInfoInteger(MQL_TESTER);
   g_Trade.SetAsyncMode(useAsync);
   g_Trade.SetDeviationInPoints(DevPoints());
   ConfigureTradeFilling();
   double freeNow         = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double pctCap          = (InpLotMode == LOT_FIXED) ? 95.0 : MathMin(95.0, MathMax(5.0, InpMarginUsePct));
   double remainingBudget = freeNow * (pctCap / 100.0);
   int stackCount = PlannedLegs(lotPerPos);
   if(stackCount < MathMax(1, InpStackCount))
      Print("Small account: ", stackCount, " of ", InpStackCount, " legs fit the planned risk.");
   int opened     = 0;
   for(int i = 0; i < stackCount; i++)
   {
      if(!VolumeLimitAllows(direction, lotPerPos * (useAsync ? (double)(opened + 1) : 1.0)))
      {
         Print("Stack capped at leg ", i, ": broker volume limit reached.");
         break;
      }
      double price = (direction == 1)
                     ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                     : SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double reqMargin = 0.0;
      if(OrderCalcMargin(orderType, _Symbol, lotPerPos, price, reqMargin) && reqMargin > 0.0)
      {
         double liveCap = useAsync ? remainingBudget : MathMin(remainingBudget, AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.99);
         if(liveCap < reqMargin)
         {
            Print("Stack capped at leg ", i, " to respect MarginUse% budget.");
            break;
         }
      }
      bool ok = false;
      if(direction == 1)
         ok = g_Trade.Buy(lotPerPos, _Symbol, 0.0, 0.0, 0.0, InpTradeComment);
      else
         ok = g_Trade.Sell(lotPerPos, _Symbol, 0.0, 0.0, 0.0, InpTradeComment);
      if(ok)
      {
         opened++;
         remainingBudget -= reqMargin;
      }
      else
      {
         uint rc = g_Trade.ResultRetcode();
         Print("Stack leg ", i + 1, " failed. Retcode: ", rc,
               " (", g_Trade.ResultRetcodeDescription(), ")");
         // a price move is worth one more leg; anything else stops this burst (no order spam)
         if(rc != TRADE_RETCODE_REQUOTE && rc != TRADE_RETCODE_PRICE_CHANGED && rc != TRADE_RETCODE_PRICE_OFF)
            break;
      }
   }
   if(opened > 0)
   {
      g_RoundStartBal      = AccountInfoDouble(ACCOUNT_BALANCE);
      g_StackDist          = dist;
      g_StackLotFactor     = FridayLotFactor();
      g_PeakBasketPnL      = 0.0;
      g_TrailArmed         = false;
      g_LastDir            = direction;
      g_ExpectedStackCount = opened;
      g_StacksToday++;
      g_BurstLockUntil     = TimeCurrent() + MathMax(2, InpAsyncLockSec);
      g_StatusMsg          = (direction == 1 ? "BUY STACK x" : "SELL STACK x") + IntegerToString(opened);
      SaveState();
      return true;
   }
   g_OpenRetryAt = TimeCurrent() + 10;
   g_StatusMsg   = "OPEN FAILED - RETRY IN 10s";
   return false;
}

//+------------------------------------------------------------------+
//| Close lock: has a close for this ticket been sent very recently? |
//+------------------------------------------------------------------+
bool CloseRecentlySent(ulong ticket)
{
   int n = ArraySize(g_CloseTk);
   for(int i = 0; i < n; i++)
      if(g_CloseTk[i] == ticket)
         return (TimeCurrent() - g_CloseAt[i] < MathMax(1, InpCloseRetrySec));
   return false;
}

void MarkCloseSent(ulong ticket)
{
   int n = ArraySize(g_CloseTk);
   for(int i = 0; i < n; i++)
      if(g_CloseTk[i] == ticket)
      {
         g_CloseAt[i] = TimeCurrent();
         return;
      }
   if(ArrayResize(g_CloseTk, n + 1) != n + 1) return;
   if(ArrayResize(g_CloseAt, n + 1) != n + 1)
   {
      ArrayResize(g_CloseTk, n);
      return;
   }
   g_CloseTk[n] = ticket;
   g_CloseAt[n] = TimeCurrent();
}

void ClearCloseLocks()
{
   ArrayResize(g_CloseTk, 0);
   ArrayResize(g_CloseAt, 0);
}

//+------------------------------------------------------------------+
//| Action: Close All Positions in Current Stack                     |
//+------------------------------------------------------------------+
void CloseAllStackPositions(string reason)
{
   if(!IsCloseAllowed())
   {
      g_StatusMsg = "WAIT: CLOSE BLOCKED";
      return;
   }
   if(!InTradeSession())
   {
      // remember the decision; the retry loop closes as soon as the market opens
      if(!g_ClosingBasket)
      {
         g_LastCloseWin  = (g_LastNetPnL > 0.0);
         g_LastCloseTime = TimeCurrent();
         g_LastCloseBar  = iTime(_Symbol, InpSignalTF, 0);
      }
      g_ClosingBasket = true;
      g_StatusMsg     = "WAIT: MARKET CLOSED (" + reason + ")";
      return;
   }
   if(!g_ClosingBasket)
      g_LastCloseWin = (g_LastNetPnL > 0.0);
   g_ClosingBasket = true;
   bool useAsync   = InpUseAsyncBurst && !MQLInfoInteger(MQL_TESTER);
   g_Trade.SetAsyncMode(useAsync);
   ConfigureTradeFilling();
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      if(CloseRecentlySent(ticket)) continue;
      MarkCloseSent(ticket);
      if(!g_Trade.PositionClose(ticket, DevPoints()))
      {
         Print("Close failed for ticket ", ticket, " | Retcode: ", g_Trade.ResultRetcode(),
               " (", g_Trade.ResultRetcodeDescription(), ")");
         if(g_Trade.ResultRetcode() == TRADE_RETCODE_MARKET_CLOSED)
            break;
      }
   }
   g_LastCloseTime = TimeCurrent();
   g_LastCloseBar  = iTime(_Symbol, InpSignalTF, 0);
   g_PeakBasketPnL = 0.0;
   g_TrailArmed    = false;
   if(g_StatusMsg != "CLOSED: " + reason)            // once per reason, not on every retry
      Print("Stack close: ", reason);
   g_StatusMsg     = "CLOSED: " + reason;
}

//+------------------------------------------------------------------+
//| Signal Engine: closed LTF candle, filtered by closed HTF candles |
//+------------------------------------------------------------------+
bool RsiOk(int dir, const double &rsi[], int n)
{
   double lvl = (dir == 1) ? InpRSIBuyLevel : InpRSISellLevel;
   if(dir == 1 && rsi[0] < lvl) return false;
   if(dir == -1 && rsi[0] > lvl) return false;
   if(InpRSIMode == RSI_LEVEL) return true;
   for(int k = 0; k < n - 1; k++)
   {
      if(dir == 1 && rsi[k] >= lvl && rsi[k + 1] < lvl) return true;
      if(dir == -1 && rsi[k] <= lvl && rsi[k + 1] > lvl) return true;
   }
   return false;
}

int EvaluateSignal(bool &ready)
{
   ready = true;
   if(InpSignalMode == SIGNAL_MANUAL_ONLY)
      return 0;
   int htfBias = 0;
   if(AnyHTFUsed())
   {
      htfBias = GetHTFBias(ready);
      if(!ready) return 0;
      if(htfBias == 0)
         return 0; // Neutral / mixed HTF -> stay flat
   }
   double c1 = iClose(_Symbol, InpSignalTF, 1);
   double o1 = iOpen(_Symbol,  InpSignalTF, 1);
   if(c1 <= 0.0 || o1 <= 0.0) { ready = false; return 0; }

   if(InpSignalMode == SIGNAL_ALTERNATE_FLIP)
   {
      int nextDir = 0;
      if(g_LastDir == 1)       nextDir = -1;
      else if(g_LastDir == -1) nextDir = 1;
      else                     nextDir = (c1 >= o1) ? 1 : -1;
      if(AnyHTFUsed() && nextDir != htfBias)
         return 0;
      return nextDir;
   }

   double fast = BufVal(g_HandleFastEMA, 1);
   double slow = BufVal(g_HandleSlowEMA, 1);
   if(fast <= 0.0 || slow <= 0.0) { ready = false; return 0; }
   int n = MathMax(2, InpRSICrossBars + 1);
   double rsiBuf[];
   ArraySetAsSeries(rsiBuf, true);
   if(CopyBuffer(g_HandleRSI, 0, 1, n, rsiBuf) < n) { ready = false; return 0; }

   bool extOk = true;
   if(InpMaxExtATR > 0.0)
   {
      double atr = BufVal(g_HandleSigATR, 1);
      if(atr <= 0.0) { ready = false; return 0; }
      extOk = (MathAbs(c1 - slow) <= InpMaxExtATR * atr);
   }
   if(!extOk) return 0;

   bool bullBias = (fast > slow) && (c1 > o1) && RsiOk(1, rsiBuf, n);
   bool bearBias = (fast < slow) && (c1 < o1) && RsiOk(-1, rsiBuf, n);
   if(bullBias && (!AnyHTFUsed() || htfBias == 1))
      return 1;
   if(bearBias && (!AnyHTFUsed() || htfBias == -1))
      return -1;
   return 0;
}

// new closed candle on the signal timeframe -> recompute the cached signal
void RefreshSignal()
{
   datetime bar1 = iTime(_Symbol, InpSignalTF, 1);
   if(bar1 <= 0 || bar1 == g_SigBar) return;
   bool ready = true;
   int sig = EvaluateSignal(ready);
   if(!ready) return;                      // data not ready: try again on the next tick
   g_SigBar    = bar1;
   g_CachedSig = sig;
}

// the cached signal belongs to the candle that just closed
bool SigFresh()
{
   return (g_SigBar > 0 && g_SigBar == iTime(_Symbol, InpSignalTF, 1));
}

//+------------------------------------------------------------------+
//| Entry gates                                                      |
//+------------------------------------------------------------------+
bool InRollover()
{
   if(!InpUseRollover) return false;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   int now = t.hour * 60 + t.min;
   int s = InpRollStartHour * 60 + InpRollStartMin;
   int e = InpRollEndHour * 60 + InpRollEndMin;
   if(s == e) return false;
   if(s < e) return (now >= s && now < e);
   return (now >= s || now < e);           // window crosses midnight
}

void DayRoll()
{
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   t.hour = 0; t.min = 0; t.sec = 0;
   datetime d = StructToTime(t);
   if(d != g_DayStart || g_DayStartBal <= 0.0)
   {
      g_DayStart    = d;
      g_DayStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
      g_StacksToday = 0;
   }
}

bool DailyLossHit()
{
   if(InpDailyMaxLossPct <= 0.0 || g_DayStartBal <= 0.0) return false;
   double dd = g_DayStartBal - AccountInfoDouble(ACCOUNT_EQUITY);
   return (dd >= g_DayStartBal * InpDailyMaxLossPct / 100.0);
}

bool CooldownPassed()
{
   if(TimeCurrent() - g_LastCloseTime < InpCooldownSec) return false;
   if(g_LastCloseBar <= 0) return true;
   int need = g_LastCloseWin ? InpCoolBarsWin : InpCoolBarsLoss;
   if(need <= 0) return true;
   int shift = iBarShift(_Symbol, InpSignalTF, g_LastCloseBar, false);
   if(shift < 0) return true;
   return (shift >= need);
}

//+------------------------------------------------------------------+
//| UI Helper: Create Label / Button / Panel                         |
//+------------------------------------------------------------------+
void CreateRect(string name, int x, int y, int w, int h, color bg, color border)
{
   string obj = UI_PREFIX + name;
   if(ObjectFind(0, obj) < 0)
      ObjectCreate(0, obj, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, obj, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, border);
   ObjectSetInteger(0, obj, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
}

void CreateLabel(string name, int x, int y, string text, color clr, int fontSize = 9, string font = "Consolas")
{
   string obj = UI_PREFIX + name;
   if(ObjectFind(0, obj) < 0)
      ObjectCreate(0, obj, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, obj, OBJPROP_TEXT, text);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, fontSize);
   ObjectSetString(0, obj, OBJPROP_FONT, font);
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
}

void CreateButton(string name, int x, int y, int w, int h, string text, color bg, color txtClr)
{
   string obj = UI_PREFIX + name;
   if(ObjectFind(0, obj) < 0)
      ObjectCreate(0, obj, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, obj, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, obj, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, obj, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, obj, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, obj, OBJPROP_YSIZE, h);
   ObjectSetString(0, obj, OBJPROP_TEXT, text);
   ObjectSetInteger(0, obj, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, obj, OBJPROP_COLOR, txtClr);
   ObjectSetInteger(0, obj, OBJPROP_BORDER_COLOR, clrDimGray);
   ObjectSetInteger(0, obj, OBJPROP_FONTSIZE, 8);
   ObjectSetString(0, obj, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, obj, OBJPROP_STATE, false);
   ObjectSetInteger(0, obj, OBJPROP_SELECTABLE, false);
}

void InitPanel()
{
   if(!InpShowPanel || MQLInfoInteger(MQL_TESTER)) return;
   CreateRect("BG", 12, 22, 300, 290, C'18,22,30', C'60,72,92');
   CreateLabel("TITLE", 22, 30, "STACK-FLIP v1.06 (MTF) " + _Symbol, clrGold, 9, "Arial Bold");
   CreateLabel("L1",  22, 50,  "", clrWhite);
   CreateLabel("L2",  22, 66,  "", clrSilver);
   CreateLabel("L3",  22, 82,  "", clrSilver);
   CreateLabel("L4",  22, 98,  "", clrAqua);
   CreateLabel("L5",  22, 114, "", clrLime);
   CreateLabel("L6",  22, 130, "", clrYellow);
   CreateLabel("L7",  22, 146, "", clrSilver);
   CreateLabel("L8",  22, 162, "", clrSilver);
   CreateLabel("L9",  22, 178, "", clrOrange);
   CreateLabel("L10", 22, 194, "", clrTomato);
   CreateButton("BTN_AUTO",  22,  234, 135, 28, "AUTO: ON",    C'25,115,65',  clrWhite);
   CreateButton("BTN_CLOSE", 165, 234, 135, 28, "CLOSE ALL",   C'165,45,45',  clrWhite);
   CreateButton("BTN_BUY",   22,  270, 135, 28, "BUY STACK",   C'30,90,175',  clrWhite);
   CreateButton("BTN_SELL",  165, 270, 135, 28, "SELL STACK",  C'155,60,110', clrWhite);
}

void UpdatePanel(int count, int dir, double totalLots, double netPnL)
{
   if(!InpShowPanel || MQLInfoInteger(MQL_TESTER)) return;
   double bal       = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq        = AccountInfoDouble(ACCOUNT_EQUITY);
   double marginLvl = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   double nextLot   = CalculateStackLot(ORDER_TYPE_BUY, count > 0);
   double slUSD = 0.0, tpUSD = 0.0, trUSD = 0.0;
   int    nextLegs      = PlannedLegs(nextLot);
   double lotsForLevels = (count > 0) ? totalLots : nextLot * (double)nextLegs;
   double distKeep = g_StackDist;
   double facKeep  = g_StackLotFactor;
   if(count == 0) { g_StackDist = CurrentStopDist(); g_StackLotFactor = FridayLotFactor(); }   // preview only, restored below
   GetExitLevels(lotsForLevels, slUSD, tpUSD, trUSD);
   g_StackDist = distKeep;
   g_StackLotFactor = facKeep;
   if(count > 0) slUSD = CapStopUSD(slUSD, netPnL);
   string dirStr = (dir == 1) ? "BUY" : (dir == -1 ? "SELL" : "FLAT");
   string slStr  = (slUSD > 0.0) ? StringFormat("-$%.1f", slUSD) : "OFF";

   string htfText = "MTF: OFF";
   color  htfClr  = clrSilver;
   if(AnyHTFUsed())
   {
      bool hr = true;
      int htfBias = GetHTFBias(hr);
      string bStr = (htfBias == 1) ? "BULLISH" : (htfBias == -1 ? "BEARISH" : "NEUTRAL");
      htfClr      = (htfBias == 1) ? clrLime   : (htfBias == -1 ? clrTomato : clrGray);
      string tfs  = "";
      if(InpUseHTFFilter) tfs = TimeframeLabel(InpHTF);
      if(InpUseHTF2)      tfs = (tfs == "" ? "" : tfs + "+") + TimeframeLabel(InpHTF2);
      htfText     = StringFormat("MTF [%s->%s]: %s", tfs, TimeframeLabel(InpSignalTF), bStr);
   }
   double todayPL = (g_DayStartBal > 0.0) ? (eq - g_DayStartBal) : 0.0;

   ObjectSetString(0, UI_PREFIX + "L1", OBJPROP_TEXT,
                   StringFormat("Bal: $%.2f | Eq: $%.2f", bal, eq));
   ObjectSetString(0, UI_PREFIX + "L2", OBJPROP_TEXT,
                   StringFormat("Margin: %.0f%% | Guard: %s | Spr: %d", marginLvl,
                                (GuardMarginLevel() > 0.0 ? StringFormat("%.0f%%", GuardMarginLevel()) : "OFF"),
                                (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD)));
   ObjectSetString(0, UI_PREFIX + "L3", OBJPROP_TEXT,
                   StringFormat("Stack: %d (%s) | Lots: %.2f", count, dirStr, totalLots));
   ObjectSetString(0, UI_PREFIX + "L4", OBJPROP_TEXT,
                   StringFormat("Next: %.2f x %d legs%s", nextLot, nextLegs,
                                (FridayLotFactor() < 1.0 ? StringFormat(" (Fri x%.2f)", FridayLotFactor()) : "")));
   ObjectSetString(0, UI_PREFIX + "L5", OBJPROP_TEXT,
                   StringFormat("Net PnL: $%.2f (Peak: $%.2f)", netPnL, g_PeakBasketPnL));
   ObjectSetInteger(0, UI_PREFIX + "L5", OBJPROP_COLOR, (netPnL >= 0.0 ? clrLime : clrTomato));
   ObjectSetString(0, UI_PREFIX + "L6", OBJPROP_TEXT,
                   StringFormat("TP:+$%.1f | SL:%s | Trl:%s", tpUSD, slStr, (g_TrailArmed ? "ON" : "OFF")));
   ObjectSetString(0, UI_PREFIX + "L7", OBJPROP_TEXT, htfText);
   ObjectSetInteger(0, UI_PREFIX + "L7", OBJPROP_COLOR, htfClr);
   ObjectSetString(0, UI_PREFIX + "L8", OBJPROP_TEXT,
                   StringFormat("Today P/L: $%.2f | Stacks: %d", todayPL, g_StacksToday));
   ObjectSetInteger(0, UI_PREFIX + "L8", OBJPROP_COLOR, (todayPL >= 0.0 ? clrLime : clrTomato));
   ObjectSetString(0, UI_PREFIX + "L9", OBJPROP_TEXT, "Status: " + g_StatusMsg);
   ObjectSetString(0, UI_PREFIX + "L10", OBJPROP_TEXT,
                   g_Netting ? "WARNING: netting account - stack merges into 1 position" : "");

   string autoTxt = g_AutoEnabled ? "AUTO: ON" : "AUTO: OFF";
   color  autoBg  = g_AutoEnabled ? C'25,115,65' : C'90,90,95';
   ObjectSetString(0, UI_PREFIX + "BTN_AUTO", OBJPROP_TEXT, autoTxt);
   ObjectSetInteger(0, UI_PREFIX + "BTN_AUTO", OBJPROP_BGCOLOR, autoBg);
}

//+------------------------------------------------------------------+
//| Expert Initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpStackCount < 1 || InpATRPeriod < 1 || InpFastEMA < 1 || InpSlowEMA < 1 || InpRSIPeriod < 1 ||
      InpHTFFastEMA < 1 || InpHTFSlowEMA < 1 || InpRSICrossBars < 1)
   {
      Print("StackFlip: a period / count input is below 1.");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpTrailDropPct <= 0.0 || InpTrailDropPct >= 100.0)
   {
      Print("StackFlip: Trail Drop % must be between 0 and 100.");
      return INIT_PARAMETERS_INCORRECT;
   }

   g_Trade.SetExpertMagicNumber(InpMagicNumber);
   g_Trade.SetDeviationInPoints(InpSlippagePoints);
   ConfigureTradeFilling();

   g_HandleFastEMA = iMA(_Symbol, InpSignalTF, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
   g_HandleSlowEMA = iMA(_Symbol, InpSignalTF, InpSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
   g_HandleRSI     = iRSI(_Symbol, InpSignalTF, InpRSIPeriod, PRICE_CLOSE);
   g_HandleSigATR  = iATR(_Symbol, InpSignalTF, 14);
   g_HandleRiskATR = iATR(_Symbol, InpATRTF, InpATRPeriod);
   if(g_HandleFastEMA == INVALID_HANDLE || g_HandleSlowEMA == INVALID_HANDLE || g_HandleRSI == INVALID_HANDLE ||
      g_HandleSigATR == INVALID_HANDLE || g_HandleRiskATR == INVALID_HANDLE)
   {
      Print("Failed to initialize entry indicator handles.");
      return INIT_FAILED;
   }
   if(InpUseHTFFilter)
   {
      g_HandleHTFFast = iMA(_Symbol, InpHTF, InpHTFFastEMA, 0, MODE_EMA, PRICE_CLOSE);
      g_HandleHTFSlow = iMA(_Symbol, InpHTF, InpHTFSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
      if(g_HandleHTFFast == INVALID_HANDLE || g_HandleHTFSlow == INVALID_HANDLE)
      {
         Print("Failed to initialize HTF 1 indicator handles.");
         return INIT_FAILED;
      }
   }
   if(InpUseHTF2)
   {
      g_HandleHTF2Fast = iMA(_Symbol, InpHTF2, InpHTFFastEMA, 0, MODE_EMA, PRICE_CLOSE);
      g_HandleHTF2Slow = iMA(_Symbol, InpHTF2, InpHTFSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
      if(g_HandleHTF2Fast == INVALID_HANDLE || g_HandleHTF2Slow == INVALID_HANDLE)
      {
         Print("Failed to initialize HTF 2 indicator handles.");
         return INIT_FAILED;
      }
   }

   g_HasSessions = BrokerListsSessions();
   g_WeekendTrading = g_HasSessions && (HasSessionOn(SATURDAY) || HasSessionOn(SUNDAY));
   if(g_WeekendTrading)
      Print("StackFlip: ", _Symbol, " trades at the weekend - Friday lot factor not used.");
   if(!g_HasSessions)
      Print("StackFlip: broker lists no trade sessions for ", _Symbol, " - session check is off.");

   long mm = AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   g_Netting = (mm != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
   if(g_Netting)
      Print("StackFlip WARNING: this is a netting account. The stack legs merge into one position.");

   int cnt, dir; double lots, pnl;
   GetStackMetrics(cnt, dir, lots, pnl);
   g_RoundStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
   LoadState(cnt, pnl);
   g_PrevCount  = cnt;
   g_LastNetPnL = pnl;
   DayRoll();

   g_AutoEnabled = (InpSignalMode != SIGNAL_MANUAL_ONLY);
   InitPanel();
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert Deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(g_HandleFastEMA  != INVALID_HANDLE) IndicatorRelease(g_HandleFastEMA);
   if(g_HandleSlowEMA  != INVALID_HANDLE) IndicatorRelease(g_HandleSlowEMA);
   if(g_HandleRSI      != INVALID_HANDLE) IndicatorRelease(g_HandleRSI);
   if(g_HandleSigATR   != INVALID_HANDLE) IndicatorRelease(g_HandleSigATR);
   if(g_HandleRiskATR  != INVALID_HANDLE) IndicatorRelease(g_HandleRiskATR);
   if(g_HandleHTFFast  != INVALID_HANDLE) IndicatorRelease(g_HandleHTFFast);
   if(g_HandleHTFSlow  != INVALID_HANDLE) IndicatorRelease(g_HandleHTFSlow);
   if(g_HandleHTF2Fast != INVALID_HANDLE) IndicatorRelease(g_HandleHTF2Fast);
   if(g_HandleHTF2Slow != INVALID_HANDLE) IndicatorRelease(g_HandleHTF2Slow);
   ObjectsDeleteAll(0, UI_PREFIX);
}

//+------------------------------------------------------------------+
//| Chart Event Handler (Manual Buttons + Instant UI Refresh)        |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   int cnt, dir; double lots, pnl;
   GetStackMetrics(cnt, dir, lots, pnl);
   if(sparam == UI_PREFIX + "BTN_AUTO")
   {
      g_AutoEnabled = !g_AutoEnabled;
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      g_StatusMsg = g_AutoEnabled ? "AUTO ENABLED" : "AUTO PAUSED";
   }
   else if(sparam == UI_PREFIX + "BTN_CLOSE")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      g_PendingFlip = 0;
      if(cnt > 0)
      {
         g_LastNetPnL = pnl;
         CloseAllStackPositions("MANUAL CLOSE");
      }
      else
         g_StatusMsg = "NO OPEN POSITIONS";
   }
   else if(sparam == UI_PREFIX + "BTN_BUY")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      if(cnt == 0) OpenStack(1);
   }
   else if(sparam == UI_PREFIX + "BTN_SELL")
   {
      ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
      if(cnt == 0) OpenStack(-1);
   }
   UpdatePanel(cnt, dir, lots, pnl);
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Expert Tick Function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   DayRoll();
   int    count     = 0;
   int    dir       = 0;
   double totalLots = 0.0;
   double netPnL    = 0.0;
   GetStackMetrics(count, dir, totalLots, netPnL);

   if(count == 0)
   {
      g_RoundStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
      if(g_PrevCount > 0)
      {
         // stack just ended (our close, broker stop-out or manual close)
         if(!g_ClosingBasket)
         {
            g_LastCloseWin  = (g_LastNetPnL > 0.0);
            g_LastCloseBar  = iTime(_Symbol, InpSignalTF, 0);
         }
         g_PeakBasketPnL      = 0.0;
         g_TrailArmed         = false;
         g_ClosingBasket      = false;
         g_ExpectedStackCount = 0;
         g_LastCloseTime      = TimeCurrent();
         ClearCloseLocks();
         ClearState();
      }
   }
   else
   {
      g_LastNetPnL = netPnL;
      if(g_ExpectedStackCount > 0 && count >= g_ExpectedStackCount)
         g_BurstLockUntil = 0;
   }
   g_PrevCount = count;

   if(g_ClosingBasket)
   {
      if(count == 0)
         g_ClosingBasket = false;
      else
      {
         if(IsCloseAllowed())
            CloseAllStackPositions("RETRY CLOSE");
         UpdatePanel(count, dir, totalLots, netPnL);
         return;
      }
   }

   RefreshSignal();

   //--- 1. Manage Open Stack Exits (Isolated 1:2 Basket SL & TP)
   if(count > 0)
   {
      if(g_StackDist <= 0.0)
         g_StackDist = CurrentStopDist();
      // Stop-out guard: the account is close to the broker stop-out (any trades) -> close own stack first
      double mlNow = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
      double guard = GuardMarginLevel();
      if(guard > 0.0 && mlNow > 0.0 && mlNow < guard)
      {
         g_PendingFlip = 0;
         CloseAllStackPositions(StringFormat("STOP-OUT GUARD (margin %.0f%%)", guard));
         UpdatePanel(count, dir, totalLots, netPnL);
         return;
      }
      double slUSD = 0.0, targetUSD = 0.0, trailStartUSD = 0.0;
      GetExitLevels(totalLots, slUSD, targetUSD, trailStartUSD);
      double oneR = OneR(slUSD, trailStartUSD);

      // EA-Isolated Stack Stop-Loss (-1R), capped to the account as it is now
      double slNow = CapStopUSD(slUSD, netPnL);
      if(slNow > 0.0 && netPnL <= -slNow)
      {
         g_PendingFlip = 0;
         CloseAllStackPositions(slNow < slUSD - 0.005 ? "STACK SL (account cap)" : "STACK SL (-1R)");
         UpdatePanel(count, dir, totalLots, netPnL);
         return;
      }
      // Track peak basket profit
      if(netPnL > g_PeakBasketPnL)
         g_PeakBasketPnL = netPnL;

      // Hard Basket Target Hit (+2R, Strictly Net Profit > 0)
      if(targetUSD > 0.0 && netPnL >= targetUSD && netPnL > 0.0)
      {
         g_PendingFlip = 0;
         CloseAllStackPositions("TARGET HIT (+2R)");
         UpdatePanel(count, dir, totalLots, netPnL);
         return;
      }

      // Smart Basket Profit Trailing (arms at +1R) + Breakeven Lock
      if(InpUseBasketTrail)
      {
         if(!g_TrailArmed && trailStartUSD > 0.0 && netPnL >= trailStartUSD)
            g_TrailArmed = true;
         if(g_TrailArmed && g_PeakBasketPnL > 0.0)
         {
            double lockFloor = g_PeakBasketPnL * (1.0 - (InpTrailDropPct / 100.0));
            bool   beOn      = InpUseBELock && oneR > 0.0;
            if(beOn)
               lockFloor = MathMax(lockFloor, MathMax(0.0, InpBELockR) * oneR);
            if(netPnL <= lockFloor && (beOn || netPnL > 0.0))
            {
               g_PendingFlip = 0;
               CloseAllStackPositions(beOn && netPnL <= MathMax(0.0, InpBELockR) * oneR ? "BREAKEVEN LOCK" : "TRAIL PROFIT");
               UpdatePanel(count, dir, totalLots, netPnL);
               return;
            }
         }
      }

      // Flip: opposite closed-candle signal while the stack is in profit
      // (momentum mode only: in alternate mode the "signal" is always the opposite side)
      if(InpFlipOnOpposite && g_AutoEnabled && InpSignalMode == SIGNAL_MOMENTUM_FLIP &&
         SigFresh() && g_FlipCheckedBar != g_SigBar && dir != 0 && g_CachedSig == -dir)
      {
         g_FlipCheckedBar = g_SigBar;
         double needProfit = MathMax(0.0, InpFlipMinR) * oneR;
         if(netPnL > 0.0 && netPnL >= needProfit && IsOpenAllowed())
         {
            g_PendingFlip      = -dir;
            g_PendingFlipUntil = TimeCurrent() + 60;   // a few tries (10 s apart) if the broker rejects
            g_LastEntryBar     = g_SigBar;          // this candle is used by the flip
            CloseAllStackPositions(dir == 1 ? "FLIP TO SELL" : "FLIP TO BUY");
            UpdatePanel(count, dir, totalLots, netPnL);
            return;
         }
      }

      SaveState();
      UpdatePanel(count, dir, totalLots, netPnL);
      return;
   }

   //--- 2. Flat: pending flip first, then normal entry
   if(g_PendingFlip != 0)
   {
      if(TimeCurrent() <= g_PendingFlipUntil && g_AutoEnabled && !InRollover() && !DailyLossHit() &&
         !HasInFlightOrders() && TimeCurrent() >= g_BurstLockUntil)
      {
         int fd = g_PendingFlip;
         if(OpenStack(fd))
            g_PendingFlip = 0;
      }
      if(TimeCurrent() > g_PendingFlipUntil || !g_AutoEnabled)
         g_PendingFlip = 0;
      UpdatePanel(count, dir, totalLots, netPnL);
      return;
   }

   if(g_AutoEnabled && InpSignalMode != SIGNAL_MANUAL_ONLY && IsOpenAllowed())
   {
      if(InRollover())
         g_StatusMsg = "WAIT: ROLLOVER WINDOW";
      else if(DailyLossHit())
         g_StatusMsg = "STOP: DAILY MAX LOSS";
      else if(CooldownPassed() &&
              TimeCurrent() >= g_BurstLockUntil &&
              !HasInFlightOrders() &&
              g_CachedSig != 0 &&
              SigFresh() && g_SigBar != g_LastEntryBar &&
              (g_LastCloseBar <= 0 || g_SigBar >= g_LastCloseBar) &&
              (InpAllowSameDir || g_CachedSig != g_LastDir))
      {
         if(OpenStack(g_CachedSig))
            g_LastEntryBar = g_SigBar;
      }
   }
   UpdatePanel(count, dir, totalLots, netPnL);
}
//+------------------------------------------------------------------+
