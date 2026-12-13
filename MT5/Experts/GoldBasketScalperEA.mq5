//+------------------------------------------------------------------+
//|                                        GoldBasketScalperEA.mq5   |
//|        M1 XAUUSD EMA-pullback scalper with group basket exit     |
//+------------------------------------------------------------------+
//
// WHAT IT DOES
//   * Trades XAUUSD on M1 (any symbol/timeframe works, defaults tuned for gold M1).
//   * Indicators: EMA 7, EMA 21, EMA 200, RSI 14 (all on Close).
//   * Entry signals are evaluated once per new bar on the last CLOSED bar (bar 1),
//     so nothing repaints. Orders are sent at market on the new bar's first tick.
//
//   BUY  : Close[1] > EMA200, EMA7 > EMA21, one of the last InpPullbackBars bars
//          dipped into the EMA7-EMA21 zone (Low <= EMA7 and Low >= EMA21 - tolerance,
//          no close below EMA21 - tolerance), bar 1 is a bullish candle closing
//          above EMA7, and RSI[1] > 50 OR hidden bullish divergence.
//   SELL : mirror image (Close[1] < EMA200, EMA7 < EMA21, rally into the zone,
//          bearish confirmation candle closing below EMA7, RSI[1] < 50 OR hidden
//          bearish divergence).
//
//   Hidden bullish divergence (defined on closed bars):
//      recent low  = lowest Low of bars 1..InpDivRecentBars
//      prior  low  = lowest Low of bars InpDivRecentBars+1..InpDivLookbackBars
//      -> price makes a HIGHER low while RSI at that bar makes a LOWER low.
//   Hidden bearish divergence: price LOWER high while RSI makes a HIGHER high.
//
//   FILTERS (block NEW trades only, management always runs):
//      spread > InpMaxSpreadPoints, |EMA7-EMA21| < InpMinEmaGapPoints,
//      Close crossed EMA21 more than InpMaxEmaCrosses times in the last
//      InpChopLookbackBars bars, outside StartHour..EndHour (server time),
//      floating drawdown >= InpMaxDDForNewTrades %, total lots cap, margin check.
//
//   GRID / RECOVERY:
//      Buys and sells are independent baskets and may be open at the same time
//      (HEDGING account required). The first order of a side opens on a signal.
//      Another order on the same side is added only when price is at least
//      InpMinStepPoints AGAINST the most recent order of that side
//      (and, if InpGridNeedsSignal = true, a fresh signal on that side).
//      Total orders (buy + sell) never exceed InpMaxOpenOrders.
//      Lot = InpBaseLot (fixed) or InpBaseLot * InpLotMultiplier^(orders on that side).
//
//   EXITS (no individual stop-loss, no TP on the server):
//      1) Group close: when net P/L (profit + swap + commission + fees) of ALL
//         buys and sells of this MagicNumber/symbol >= InpTargetGroupProfitUSD,
//         every position is closed in one loop. If the broker rejects some
//         closes, the EA keeps closing the remainder on the next ticks.
//      2) Optional single scalp: a position whose own net P/L reaches
//         InpSingleOrderProfitUSD is closed, but only when no opposite-side
//         position is currently in a loss.
//      3) Optional emergency equity stop (OFF by default as requested):
//         (Balance - Equity) / Balance * 100 >= InpEquityStopPercent
//         -> close everything (this CAN realise a loss) and stop opening new
//         trades until the EA is reloaded.
//
// WHAT IT NEVER DOES
//   * Never places a stop-loss on any order and never closes a single order at a loss.
//     The only path that can realise a loss is the emergency equity stop (if enabled)
//     or the manual "Close all now" switch.
//   * Never touches positions with another MagicNumber or another symbol.
//
// RISK WARNING
//   With no stop-loss and averaging into adverse moves, the downside is NOT capped
//   unless you enable InpEquityStopPercent. A strong one-way move in gold can take
//   the whole account. Keep InpMaxTotalLots and InpMaxOpenOrders small and test on
//   a demo account first. Nothing here guarantees profit.
//
// ASSUMPTIONS
//   * "Points" are broker points (SYMBOL_POINT). On a 2-digit gold quote
//     1 point = 0.01, so 150 points = $1.50 price move; on 3 digits 150 points = $0.15.
//     Adjust InpMinStepPoints / InpMinEmaGapPoints / InpMaxSpreadPoints to your broker.
//   * Commission of an open position is read from its entry deal(s). If
//     InpIncludeExitCommission = true the same amount is counted again for the
//     closing deal (typical per-lot round-turn commission), so the basket is only
//     closed when it is still positive after the exit fee.
//+------------------------------------------------------------------+
#property copyright "GoldBasketScalperEA"
#property version   "1.00"
#property description "M1 XAUUSD EMA 7/21/200 + RSI pullback scalper, buy+sell grid, group basket profit close, no SL."

#include <Trade/Trade.mqh>

enum ENUM_GBS_LOT_MODE
  {
   GBS_LOT_FIXED      = 0, // Fixed lot for every order
   GBS_LOT_MULTIPLIER = 1  // BaseLot * Multiplier^(orders on that side)
  };

//--- inputs
input group "General"
input long              InpMagic                 = 26120301;      // Magic number
input string            InpOrderComment          = "GBScalper";   // Order comment
input ENUM_TIMEFRAMES   InpTimeframe             = PERIOD_M1;     // Signal timeframe
input int               InpMaxSlippagePoints     = 30;            // Max slippage (points)

input group "Indicators"
input int               InpFastEMA               = 7;             // Fast EMA
input int               InpMidEMA                = 21;            // Mid EMA
input int               InpTrendEMA              = 200;           // Trend EMA
input int               InpRSIPeriod             = 14;            // RSI period
input double            InpRSILevel              = 50.0;          // RSI mid level

input group "Filters"
input int               InpMaxSpreadPoints       = 25;            // Max spread (points)
input int               InpMinEmaGapPoints       = 30;            // Min |EMA7-EMA21| (points), below = chop
input int               InpChopLookbackBars      = 15;            // Bars checked for EMA21 crosses
input int               InpMaxEmaCrosses         = 3;             // Max EMA21 crosses allowed
input bool              InpUseSession            = true;          // Use session filter
input int               InpStartHour             = 8;             // Start hour (server time, 0-23)
input int               InpEndHour               = 20;            // End hour (server time, 0-23, exclusive)

input group "Entries"
input int               InpPullbackBars          = 3;             // Bars back to look for the zone touch
input int               InpZoneTolerancePoints   = 20;            // Allowed overshoot beyond EMA21 (points)
input bool              InpUseHiddenDivergence   = true;          // Accept hidden divergence instead of RSI>50/<50
input int               InpDivRecentBars         = 5;             // Divergence: recent swing window
input int               InpDivLookbackBars       = 30;            // Divergence: total lookback

input group "Grid / Recovery"
input int               InpMaxOpenOrders         = 10;            // Max open orders (buy + sell)
input int               InpMinStepPoints         = 150;           // Min adverse distance between orders (points)
input bool              InpGridNeedsSignal       = true;          // Extra orders also need a fresh signal
input ENUM_GBS_LOT_MODE InpLotMode               = GBS_LOT_FIXED; // Lot mode
input double            InpBaseLot               = 0.01;          // Base / fixed lot
input double            InpLotMultiplier         = 1.5;           // Lot multiplier (multiplier mode)
input double            InpMaxLotPerOrder        = 0.50;          // Max lot per order
input double            InpMaxTotalLots          = 1.00;          // Max total open lots (buy + sell)

input group "Basket Exit"
input double            InpTargetGroupProfitUSD  = 5.0;           // Group target: close ALL at this net profit
input bool              InpUseSingleScalp        = true;          // Close single order at its own profit
input double            InpSingleOrderProfitUSD  = 2.0;           // Single order net profit target
input bool              InpIncludeExitCommission = true;          // Count the exit commission too

input group "Protection"
input double            InpEquityStopPercent     = 0.0;           // Emergency equity stop, DD % (0 = off)
input double            InpMaxDDForNewTrades     = 20.0;          // No new orders above this floating DD % (0 = off)
input bool              InpCloseAllNow           = false;         // Close all now & block new orders

input group "Dashboard"
input bool              InpShowDashboard         = true;          // Show dashboard
input int               InpDashX                 = 10;            // Dashboard X
input int               InpDashY                 = 25;            // Dashboard Y
input color             InpDashBg                = C'20,24,32';   // Background
input color             InpDashText              = clrWhiteSmoke; // Text colour

//--- globals
CTrade   trade;
int      hFast = INVALID_HANDLE, hMid = INVALID_HANDLE, hTrend = INVALID_HANDLE, hRSI = INVALID_HANDLE;
datetime g_lastBarTime     = 0;
bool     g_closeAllPending = false;   // basket close in progress: keep closing until flat
bool     g_equityHalted    = false;   // set by the emergency equity stop
string   g_filterState     = "waiting for bar";
string   g_lastSignal      = "-";

ulong    g_commTicket[];
double   g_commValue[];

const string DASH_PREFIX = "GBS_DASH_";
const int    DASH_LINES  = 12;

struct BasketInfo
  {
   int      buyCount;
   int      sellCount;
   double   buyLots;
   double   sellLots;
   double   buyNet;
   double   sellNet;
   double   lastBuyPrice;
   double   lastSellPrice;
   long     lastBuyTimeMsc;
   long     lastSellTimeMsc;
   bool     anyBuyLosing;
   bool     anySellLosing;
  };

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpFastEMA < 1 || InpMidEMA <= InpFastEMA || InpTrendEMA <= InpMidEMA)
     { Print("Invalid EMA periods: need Fast < Mid < Trend."); return INIT_PARAMETERS_INCORRECT; }
   if(InpRSIPeriod < 2)                               { Print("RSI period must be >= 2.");               return INIT_PARAMETERS_INCORRECT; }
   if(InpMaxOpenOrders < 1)                           { Print("MaxOpenOrders must be >= 1.");            return INIT_PARAMETERS_INCORRECT; }
   if(InpMinStepPoints < 1)                           { Print("MinStepPoints must be >= 1.");            return INIT_PARAMETERS_INCORRECT; }
   if(InpBaseLot <= 0.0)                              { Print("BaseLot must be > 0.");                   return INIT_PARAMETERS_INCORRECT; }
   if(InpLotMode == GBS_LOT_MULTIPLIER && InpLotMultiplier < 1.0)
     { Print("LotMultiplier must be >= 1.0."); return INIT_PARAMETERS_INCORRECT; }
   if(InpTargetGroupProfitUSD <= 0.0)                 { Print("TargetGroupProfitUSD must be > 0.");      return INIT_PARAMETERS_INCORRECT; }
   if(InpUseSingleScalp && InpSingleOrderProfitUSD <= 0.0)
     { Print("SingleOrderProfitUSD must be > 0."); return INIT_PARAMETERS_INCORRECT; }
   if(InpStartHour < 0 || InpStartHour > 23 || InpEndHour < 0 || InpEndHour > 23)
     { Print("Session hours must be 0..23."); return INIT_PARAMETERS_INCORRECT; }
   if(InpChopLookbackBars < 2 || InpPullbackBars < 1 || InpDivRecentBars < 2 || InpDivLookbackBars <= InpDivRecentBars + 2)
     { Print("Invalid lookback settings (DivLookbackBars must exceed DivRecentBars + 2)."); return INIT_PARAMETERS_INCORRECT; }
   if(InpEquityStopPercent < 0.0 || InpEquityStopPercent >= 100.0 || InpMaxDDForNewTrades < 0.0 || InpMaxDDForNewTrades >= 100.0)
     { Print("Drawdown percentages must be in 0..99."); return INIT_PARAMETERS_INCORRECT; }

   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      Print("This EA holds buys and sells at the same time and needs a HEDGING account.");
      return INIT_FAILED;
     }

   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints((ulong)InpMaxSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();
   trade.LogLevel(LOG_LEVEL_ERRORS);

   hFast  = iMA(_Symbol, InpTimeframe, InpFastEMA,  0, MODE_EMA, PRICE_CLOSE);
   hMid   = iMA(_Symbol, InpTimeframe, InpMidEMA,   0, MODE_EMA, PRICE_CLOSE);
   hTrend = iMA(_Symbol, InpTimeframe, InpTrendEMA, 0, MODE_EMA, PRICE_CLOSE);
   hRSI   = iRSI(_Symbol, InpTimeframe, InpRSIPeriod, PRICE_CLOSE);
   if(hFast == INVALID_HANDLE || hMid == INVALID_HANDLE || hTrend == INVALID_HANDLE || hRSI == INVALID_HANDLE)
     {
      Print("Failed to create indicator handles, error ", GetLastError());
      return INIT_FAILED;
     }

   if(InpTimeframe != PERIOD_M1 && InpTimeframe != PERIOD_CURRENT)
      Print("Note: designed for M1, running on ", EnumToString(InpTimeframe));

   ArrayResize(g_commTicket, 0);
   ArrayResize(g_commValue, 0);

   if(InpShowDashboard)
      CreateDashboard();
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(hFast  != INVALID_HANDLE) IndicatorRelease(hFast);
   if(hMid   != INVALID_HANDLE) IndicatorRelease(hMid);
   if(hTrend != INVALID_HANDLE) IndicatorRelease(hTrend);
   if(hRSI   != INVALID_HANDLE) IndicatorRelease(hRSI);
   ObjectsDeleteAll(0, DASH_PREFIX);
   Comment("");
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   //--- 1) manual close-all switch
   if(InpCloseAllNow)
     {
      CloseAllPositions("manual CloseAllNow switch");
      UpdateDashboard();
      return;
     }

   //--- 2) finish a basket close that is already running
   if(g_closeAllPending)
     {
      CloseAllPositions("finishing basket close");
      UpdateDashboard();
      return;
     }

   BasketInfo info;
   ReadBasket(info);
   int    total    = info.buyCount + info.sellCount;
   double combined = info.buyNet + info.sellNet;

   //--- 3) emergency equity stop (optional)
   double ddPct = CurrentDrawdownPct();
   if(InpEquityStopPercent > 0.0 && total > 0 && ddPct >= InpEquityStopPercent)
     {
      PrintFormat("EMERGENCY equity stop: drawdown %.2f%% >= %.2f%%. Closing all, new trades halted.", ddPct, InpEquityStopPercent);
      g_equityHalted = true;
      CloseAllPositions("emergency equity stop");
      UpdateDashboard();
      return;
     }

   //--- 4) group basket exit: total buy net + total sell net >= target
   if(total > 0 && combined >= InpTargetGroupProfitUSD)
     {
      PrintFormat("Group target hit: net %.2f >= %.2f (%d buys %.2f lots, %d sells %.2f lots). Closing basket.",
                  combined, InpTargetGroupProfitUSD, info.buyCount, info.buyLots, info.sellCount, info.sellLots);
      CloseAllPositions("group target");
      UpdateDashboard();
      return;
     }

   //--- 5) optional single-order scalp
   if(InpUseSingleScalp && total > 0)
     {
      if(SingleOrderScalp(info))
         ReadBasket(info);
     }

   //--- 6) new-bar entry logic
   datetime barTime = iTime(_Symbol, InpTimeframe, 0);
   if(barTime != 0 && barTime != g_lastBarTime)
     {
      g_lastBarTime = barTime;
      ProcessNewBar(info);
     }

   UpdateDashboard();
  }

//+------------------------------------------------------------------+
//| Net P/L helpers                                                  |
//+------------------------------------------------------------------+
double EntryCommission(const ulong ticket, const long positionId)
  {
   int n = ArraySize(g_commTicket);
   for(int i = 0; i < n; i++)
      if(g_commTicket[i] == ticket)
         return g_commValue[i];

   double comm  = 0.0;
   int    found = 0;
   if(HistorySelectByPosition(positionId))
     {
      int deals = HistoryDealsTotal();
      for(int d = 0; d < deals; d++)
        {
         ulong dt = HistoryDealGetTicket(d);
         if(dt == 0) continue;
         ENUM_DEAL_ENTRY entry = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dt, DEAL_ENTRY);
         if(entry == DEAL_ENTRY_IN || entry == DEAL_ENTRY_INOUT)
           {
            comm += HistoryDealGetDouble(dt, DEAL_COMMISSION) + HistoryDealGetDouble(dt, DEAL_FEE);
            found++;
           }
        }
     }
   if(found > 0) // only cache once the entry deal is visible in history
     {
      if(n > 500) { ArrayResize(g_commTicket, 0); ArrayResize(g_commValue, 0); n = 0; }
      ArrayResize(g_commTicket, n + 1);
      ArrayResize(g_commValue,  n + 1);
      g_commTicket[n] = ticket;
      g_commValue[n]  = comm;
     }
   return comm;
  }

// Position must already be selected.
double SelectedPositionNet()
  {
   ulong  ticket = (ulong)PositionGetInteger(POSITION_TICKET);
   long   posId  = PositionGetInteger(POSITION_IDENTIFIER);
   double comm   = EntryCommission(ticket, posId);
   if(InpIncludeExitCommission)
      comm *= 2.0;
   return PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP) + comm;
  }

bool SelectOwnPosition(const int index)
  {
   ulong ticket = PositionGetTicket(index);
   if(ticket == 0) return false;
   if(PositionGetString(POSITION_SYMBOL) != _Symbol) return false;
   if(PositionGetInteger(POSITION_MAGIC) != InpMagic) return false;
   return true;
  }

void ReadBasket(BasketInfo &info)
  {
   ZeroMemory(info);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!SelectOwnPosition(i)) continue;
      double net   = SelectedPositionNet();
      double lots  = PositionGetDouble(POSITION_VOLUME);
      double price = PositionGetDouble(POSITION_PRICE_OPEN);
      long   tmsc  = PositionGetInteger(POSITION_TIME_MSC);
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
        {
         info.buyCount++;
         info.buyLots += lots;
         info.buyNet  += net;
         if(net < 0.0) info.anyBuyLosing = true;
         if(tmsc >= info.lastBuyTimeMsc) { info.lastBuyTimeMsc = tmsc; info.lastBuyPrice = price; }
        }
      else
        {
         info.sellCount++;
         info.sellLots += lots;
         info.sellNet  += net;
         if(net < 0.0) info.anySellLosing = true;
         if(tmsc >= info.lastSellTimeMsc) { info.lastSellTimeMsc = tmsc; info.lastSellPrice = price; }
        }
     }
  }

double CurrentDrawdownPct()
  {
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   if(bal <= 0.0) return 0.0;
   return MathMax(0.0, (bal - eq) / bal * 100.0);
  }

double CurrentSpreadPoints()
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(_Point <= 0.0) return 0.0;
   return (ask - bid) / _Point;
  }

//+------------------------------------------------------------------+
//| Exits                                                            |
//+------------------------------------------------------------------+
// Closes every position of this EA in one loop. If any close fails the
// pending flag stays set and the remainder is retried on the next tick.
void CloseAllPositions(const string reason)
  {
   g_closeAllPending = true;
   int remaining = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!SelectOwnPosition(i)) continue;
      ulong ticket = (ulong)PositionGetInteger(POSITION_TICKET);
      if(!trade.PositionClose(ticket, (ulong)InpMaxSlippagePoints) ||
         (trade.ResultRetcode() != TRADE_RETCODE_DONE && trade.ResultRetcode() != TRADE_RETCODE_DONE_PARTIAL))
        {
         PrintFormat("Close #%I64u failed (%s): %u %s", ticket, reason, trade.ResultRetcode(), trade.ResultRetcodeDescription());
         remaining++;
        }
     }
   // Count again: partial fills or rejects leave positions behind.
   int left = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(SelectOwnPosition(i)) left++;
   if(left == 0)
     {
      g_closeAllPending = false;
      if(remaining == 0)
         Print("Basket closed (", reason, ").");
     }
  }

// Returns true if at least one position was closed.
bool SingleOrderScalp(const BasketInfo &info)
  {
   bool closedAny = false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!SelectOwnPosition(i)) continue;
      ENUM_POSITION_TYPE type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      // only when no opposite LOSING order is open
      if(type == POSITION_TYPE_BUY  && info.anySellLosing) continue;
      if(type == POSITION_TYPE_SELL && info.anyBuyLosing)  continue;
      double net = SelectedPositionNet();
      if(net < InpSingleOrderProfitUSD) continue;
      ulong ticket = (ulong)PositionGetInteger(POSITION_TICKET);
      if(trade.PositionClose(ticket, (ulong)InpMaxSlippagePoints) && trade.ResultRetcode() == TRADE_RETCODE_DONE)
        {
         PrintFormat("Single scalp: closed #%I64u at net %.2f", ticket, net);
         closedAny = true;
        }
      else
         PrintFormat("Single scalp close #%I64u failed: %u %s", ticket, trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
   return closedAny;
  }

//+------------------------------------------------------------------+
//| Filters                                                          |
//+------------------------------------------------------------------+
bool InSession()
  {
   if(!InpUseSession || InpStartHour == InpEndHour) return true;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(InpStartHour < InpEndHour)
      return (t.hour >= InpStartHour && t.hour < InpEndHour);
   return (t.hour >= InpStartHour || t.hour < InpEndHour); // overnight window
  }

// Arrays are series (index 0 = forming bar). Uses closed bars only.
bool IsChoppy(const double &fast[], const double &mid[], const MqlRates &rates[], string &why)
  {
   double gapPts = MathAbs(fast[1] - mid[1]) / _Point;
   if(gapPts < InpMinEmaGapPoints)
     {
      why = StringFormat("chop: EMA gap %.0f < %d pts", gapPts, InpMinEmaGapPoints);
      return true;
     }
   int crosses = 0;
   for(int i = 1; i <= InpChopLookbackBars; i++)
     {
      double a = rates[i].close   - mid[i];
      double b = rates[i+1].close - mid[i+1];
      if((a > 0.0 && b <= 0.0) || (a < 0.0 && b >= 0.0))
         crosses++;
     }
   if(crosses > InpMaxEmaCrosses)
     {
      why = StringFormat("chop: %d EMA%d crosses in %d bars", crosses, InpMidEMA, InpChopLookbackBars);
      return true;
     }
   return false;
  }

//+------------------------------------------------------------------+
//| Signals                                                          |
//+------------------------------------------------------------------+
bool HiddenBullDiv(const MqlRates &rates[], const double &rsi[])
  {
   int recent = 1, prior = InpDivRecentBars + 1;
   for(int i = 1; i <= InpDivRecentBars; i++)
      if(rates[i].low < rates[recent].low) recent = i;
   for(int i = InpDivRecentBars + 1; i <= InpDivLookbackBars; i++)
      if(rates[i].low < rates[prior].low) prior = i;
   return (rates[recent].low > rates[prior].low && rsi[recent] < rsi[prior]);
  }

bool HiddenBearDiv(const MqlRates &rates[], const double &rsi[])
  {
   int recent = 1, prior = InpDivRecentBars + 1;
   for(int i = 1; i <= InpDivRecentBars; i++)
      if(rates[i].high > rates[recent].high) recent = i;
   for(int i = InpDivRecentBars + 1; i <= InpDivLookbackBars; i++)
      if(rates[i].high > rates[prior].high) prior = i;
   return (rates[recent].high < rates[prior].high && rsi[recent] > rsi[prior]);
  }

bool BuySignal(const double &fast[], const double &mid[], const double &trend[], const double &rsi[], const MqlRates &rates[])
  {
   if(!(rates[1].close > trend[1])) return false;
   if(!(fast[1] > mid[1]))          return false;

   double tol     = InpZoneTolerancePoints * _Point;
   bool   touched = false;
   for(int i = 1; i <= InpPullbackBars; i++)
     {
      if(rates[i].close < mid[i] - tol) return false;           // pullback broke the zone
      if(rates[i].low <= fast[i] && rates[i].low >= mid[i] - tol)
         touched = true;
     }
   if(!touched) return false;

   // bullish confirmation on the signal bar
   if(!(rates[1].close > rates[1].open && rates[1].close > fast[1])) return false;

   if(rsi[1] > InpRSILevel) return true;
   return (InpUseHiddenDivergence && HiddenBullDiv(rates, rsi));
  }

bool SellSignal(const double &fast[], const double &mid[], const double &trend[], const double &rsi[], const MqlRates &rates[])
  {
   if(!(rates[1].close < trend[1])) return false;
   if(!(fast[1] < mid[1]))          return false;

   double tol     = InpZoneTolerancePoints * _Point;
   bool   touched = false;
   for(int i = 1; i <= InpPullbackBars; i++)
     {
      if(rates[i].close > mid[i] + tol) return false;
      if(rates[i].high >= fast[i] && rates[i].high <= mid[i] + tol)
         touched = true;
     }
   if(!touched) return false;

   if(!(rates[1].close < rates[1].open && rates[1].close < fast[1])) return false;

   if(rsi[1] < InpRSILevel) return true;
   return (InpUseHiddenDivergence && HiddenBearDiv(rates, rsi));
  }

//+------------------------------------------------------------------+
//| Entry processing (once per new bar)                              |
//+------------------------------------------------------------------+
void ProcessNewBar(const BasketInfo &info)
  {
   int need = MathMax(MathMax(InpChopLookbackBars + 2, InpDivLookbackBars + 1), InpPullbackBars + 1) + 2;

   double fast[], mid[], trend[], rsi[];
   MqlRates rates[];
   ArraySetAsSeries(fast, true);
   ArraySetAsSeries(mid, true);
   ArraySetAsSeries(trend, true);
   ArraySetAsSeries(rsi, true);
   ArraySetAsSeries(rates, true);

   if(CopyBuffer(hFast, 0, 0, need, fast)   < need ||
      CopyBuffer(hMid, 0, 0, need, mid)     < need ||
      CopyBuffer(hTrend, 0, 0, need, trend) < need ||
      CopyBuffer(hRSI, 0, 0, need, rsi)     < need ||
      CopyRates(_Symbol, InpTimeframe, 0, need, rates) < need)
     {
      g_filterState = "waiting for data";
      g_lastBarTime = 0; // retry on next tick
      return;
     }

   // ---- filters that block NEW orders
   if(g_equityHalted)           { g_filterState = "HALTED by equity stop (reload EA)"; return; }
   if(!InSession())             { g_filterState = "outside session";                   return; }

   double spread = CurrentSpreadPoints();
   if(spread > InpMaxSpreadPoints)
     { g_filterState = StringFormat("spread %.0f > %d", spread, InpMaxSpreadPoints); return; }

   double dd = CurrentDrawdownPct();
   if(InpMaxDDForNewTrades > 0.0 && dd >= InpMaxDDForNewTrades)
     { g_filterState = StringFormat("DD %.1f%% >= %.1f%%, no new orders", dd, InpMaxDDForNewTrades); return; }

   string why = "";
   if(IsChoppy(fast, mid, rates, why)) { g_filterState = why; return; }

   int total = info.buyCount + info.sellCount;
   if(total >= InpMaxOpenOrders)
     { g_filterState = StringFormat("max orders %d reached", InpMaxOpenOrders); return; }

   g_filterState = "OK - scanning";

   bool buySig  = BuySignal(fast, mid, trend, rsi, rates);
   bool sellSig = SellSignal(fast, mid, trend, rsi, rates);
   if(buySig)  g_lastSignal = "BUY @ "  + TimeToString(rates[1].time, TIME_MINUTES);
   if(sellSig) g_lastSignal = "SELL @ " + TimeToString(rates[1].time, TIME_MINUTES);

   double ask  = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double step = InpMinStepPoints * _Point;
   double openLots = info.buyLots + info.sellLots;

   // ---- BUY side
   bool openBuy = false;
   if(info.buyCount == 0)
      openBuy = buySig;
   else if(info.lastBuyPrice - ask >= step)                 // price is against the last buy
      openBuy = (!InpGridNeedsSignal || buySig);

   if(openBuy && total < InpMaxOpenOrders)
     {
      double lots = CalcLot(info.buyCount);
      if(OpenOrder(ORDER_TYPE_BUY, lots, openLots))
        {
         total++;
         openLots += lots;
        }
     }

   // ---- SELL side
   bool openSell = false;
   if(info.sellCount == 0)
      openSell = sellSig;
   else if(bid - info.lastSellPrice >= step)                // price is against the last sell
      openSell = (!InpGridNeedsSignal || sellSig);

   if(openSell && total < InpMaxOpenOrders)
     {
      double lots = CalcLot(info.sellCount);
      OpenOrder(ORDER_TYPE_SELL, lots, openLots);
     }
  }

//+------------------------------------------------------------------+
//| Lot sizing & order sending                                       |
//+------------------------------------------------------------------+
double NormalizeLot(double lots)
  {
   double vStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double vMin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vMax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(vStep <= 0.0) vStep = 0.01;
   if(InpMaxLotPerOrder > 0.0) lots = MathMin(lots, InpMaxLotPerOrder);
   lots = MathFloor(lots / vStep + 1e-9) * vStep;
   lots = MathMax(vMin, MathMin(vMax, lots));
   int digits = (int)MathMax(0.0, MathCeil(-MathLog10(vStep) - 1e-9));
   return NormalizeDouble(lots, digits);
  }

double CalcLot(const int ordersOnSide)
  {
   double lots = InpBaseLot;
   if(InpLotMode == GBS_LOT_MULTIPLIER)
      lots = InpBaseLot * MathPow(InpLotMultiplier, ordersOnSide);
   return NormalizeLot(lots);
  }

bool OpenOrder(const ENUM_ORDER_TYPE type, const double lots, const double openLots)
  {
   if(lots <= 0.0) return false;

   if(InpMaxTotalLots > 0.0 && openLots + lots > InpMaxTotalLots + 1e-9)
     {
      PrintFormat("Skip %s %.2f: total lots would be %.2f > cap %.2f",
                  (type == ORDER_TYPE_BUY ? "BUY" : "SELL"), lots, openLots + lots, InpMaxTotalLots);
      return false;
     }

   // re-check spread right before sending (strict execution)
   double spread = CurrentSpreadPoints();
   if(spread > InpMaxSpreadPoints)
     {
      PrintFormat("Skip %s: spread %.0f > %d", (type == ORDER_TYPE_BUY ? "BUY" : "SELL"), spread, InpMaxSpreadPoints);
      return false;
     }

   double price = (type == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   price = NormalizeDouble(price, _Digits);

   double margin = 0.0;
   if(!OrderCalcMargin(type, _Symbol, lots, price, margin))
     {
      Print("OrderCalcMargin failed, error ", GetLastError());
      return false;
     }
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(margin > freeMargin)
     {
      PrintFormat("Skip %s %.2f: margin %.2f > free margin %.2f",
                  (type == ORDER_TYPE_BUY ? "BUY" : "SELL"), lots, margin, freeMargin);
      return false;
     }

   // No SL, no TP: exits are handled by the basket logic.
   bool ok = (type == ORDER_TYPE_BUY)
             ? trade.Buy(lots, _Symbol, price, 0.0, 0.0, InpOrderComment)
             : trade.Sell(lots, _Symbol, price, 0.0, 0.0, InpOrderComment);

   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE_PARTIAL))
     {
      PrintFormat("%s %.2f failed: %u %s", (type == ORDER_TYPE_BUY ? "BUY" : "SELL"), lots, rc, trade.ResultRetcodeDescription());
      return false;
     }
   PrintFormat("Opened %s %.2f @ %s", (type == ORDER_TYPE_BUY ? "BUY" : "SELL"), lots, DoubleToString(trade.ResultPrice(), _Digits));
   return true;
  }

//+------------------------------------------------------------------+
//| Dashboard                                                        |
//+------------------------------------------------------------------+
void CreateDashboard()
  {
   string bg = DASH_PREFIX + "BG";
   if(ObjectFind(0, bg) < 0)
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpDashX);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, InpDashY);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 300);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, 18 * DASH_LINES + 12);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, InpDashBg);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, bg, OBJPROP_BACK, false);

   for(int i = 0; i < DASH_LINES; i++)
     {
      string name = DASH_PREFIX + IntegerToString(i);
      if(ObjectFind(0, name) < 0)
         ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_XDISTANCE, InpDashX + 10);
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, InpDashY + 6 + i * 18);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, name, OBJPROP_COLOR, InpDashText);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetString(0, name, OBJPROP_TEXT, " ");
     }
  }

void SetDashLine(const int line, const string text, const color clr)
  {
   string name = DASH_PREFIX + IntegerToString(line);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
  }

void UpdateDashboard()
  {
   if(!InpShowDashboard) return;
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;

   BasketInfo info;
   ReadBasket(info);
   double combined = info.buyNet + info.sellNet;
   string cur      = AccountInfoString(ACCOUNT_CURRENCY);
   double spread   = CurrentSpreadPoints();

   string status = "ACTIVE";
   if(InpCloseAllNow)          status = "CLOSE-ALL SWITCH ON";
   else if(g_equityHalted)     status = "HALTED (equity stop)";
   else if(g_closeAllPending)  status = "CLOSING BASKET...";

   color netClr = (combined >= 0.0) ? clrLimeGreen : clrTomato;

   SetDashLine(0,  "GOLD BASKET SCALPER  #" + IntegerToString(InpMagic), clrGold);
   SetDashLine(1,  "Status      : " + status, InpDashText);
   SetDashLine(2,  StringFormat("Open Buy    : %d  |  %.2f lots", info.buyCount, info.buyLots), clrDodgerBlue);
   SetDashLine(3,  StringFormat("Open Sell   : %d  |  %.2f lots", info.sellCount, info.sellLots), clrOrange);
   SetDashLine(4,  StringFormat("Buy Net     : %.2f %s", info.buyNet, cur),  (info.buyNet  >= 0.0 ? clrLimeGreen : clrTomato));
   SetDashLine(5,  StringFormat("Sell Net    : %.2f %s", info.sellNet, cur), (info.sellNet >= 0.0 ? clrLimeGreen : clrTomato));
   SetDashLine(6,  StringFormat("COMBINED NET: %.2f %s", combined, cur), netClr);
   SetDashLine(7,  StringFormat("Group Target: %.2f %s", InpTargetGroupProfitUSD, cur), InpDashText);
   SetDashLine(8,  StringFormat("Spread      : %.0f pts (max %d)", spread, InpMaxSpreadPoints),
               (spread > InpMaxSpreadPoints ? clrTomato : InpDashText));
   SetDashLine(9,  StringFormat("Orders      : %d / %d   DD %.1f%%", info.buyCount + info.sellCount, InpMaxOpenOrders, CurrentDrawdownPct()), InpDashText);
   SetDashLine(10, "Filter      : " + g_filterState, InpDashText);
   SetDashLine(11, "Last signal : " + g_lastSignal, InpDashText);
   ChartRedraw(0);
  }
//+------------------------------------------------------------------+
