//+------------------------------------------------------------------+
//|                                    Quant_Turnover_Desk_v2.mq5    |
//|         Institutional H1 Sniper + DCA/Hedge Net-Profit Engine    |
//|         Optimized for XAUUSD & BTCUSD (Standard USD Account)     |
//+------------------------------------------------------------------+
#property copyright "Quant Turnover Desk v2"
#property version   "2.00"

#include <Trade\Trade.mqh>
CTrade trade;

//--- Enums
enum ENUM_EXEC_MODE
{
   MODE_H1_CLOSE_ONLY = 0, // Strict H1 Candle Close (Solid Setups)
   MODE_M15_TURNOVER  = 1  // M15 Fast Capital Turnover (H1 Bias)
};

enum ENUM_RECOVERY_MODE
{
   REC_NONE          = 0, // Single Trade Only (Strict SL)
   REC_DCA_ONLY      = 1, // Controlled H1-Close DCA Only
   REC_HEDGE_EXIT    = 2, // Smart Hedge Net-Profit Exit Only
   REC_DCA_AND_HEDGE = 3  // 1 DCA Layer + Hedge Net-Profit Exit
};

//--- Input Parameters
input group "=== 1. Core Execution & Account Settings ==="
input ulong              MagicNumber           = 778899;             // Unique EA Magic Number
input ENUM_EXEC_MODE     ExecutionMode         = MODE_H1_CLOSE_ONLY; // Execution Mode
input double             MarginPercent         = 10.0;               // Initial Free Margin % (10% Rule)
input double             MaxTotalMarginPercent = 25.0;               // Max Total Margin Cap (%)
input double             DailyMaxLossPercent   = 15.0;               // Daily Equity Circuit Breaker (%)

input group "=== 2. DCA & Smart Hedge Recovery Engine ==="
input ENUM_RECOVERY_MODE RecoveryMode          = REC_DCA_AND_HEDGE;  // Recovery / Exit Engine
input int                MaxDCALayers          = 1;                  // Max DCA Add-on Layers
input double             RecoveryTrigger_ATR   = 1.2;                // Drawdown H1 ATR to Trigger DCA/Hedge
input double             HedgeLotMultiplier    = 0.85;               // Hedge Lot Ratio vs Net Exposure
input double             BasketTurnoverProfit  = 4.0;                // Net-Profit Basket Exit (% Balance)
input double             MaxCycleLossPercent   = 12.0;               // Hard Cycle Loss Stop (% Balance)

input group "=== 3. Quant Edge, Fibonacci & Trailing SL ==="
input double             MinQuantEdgeScore     = 0.15;               // Min Mathematical Edge Score
input double             TargetRR              = 2.2;                // Target Risk-to-Reward Ratio
input bool               UseFibTrailingSL      = true;               // Enable Fibonacci 50% Trailing SL
input int                FibLookbackH1         = 12;                 // H1 Bars for Auto-Fibonacci Swing

input group "=== 4. Trend, Momentum & Chop Filters ==="
input int                FastEMA_Period        = 21;                 // H1 Fast EMA
input int                SlowEMA_Period        = 34;                 // H1 Slow EMA
input int                MacroEMA_Period       = 200;                // H1 Macro Trend EMA
input int                RSI_Period            = 14;                 // H1 RSI Period
input int                ATR_Period            = 14;                 // H1 ATR Period
input int                MaxSpreadPoints       = 0;                  // Max Spread (0 = Auto Gold/BTC)

input group "=== 5. Quant Desk HUD Visuals ==="
input bool               ShowQuantHUD          = true;               // Show Dark Quant Desk Panel
input int                HUD_X                 = 15;                 // HUD X Position
input int                HUD_Y                 = 25;                 // HUD Y Position

//--- Indicator Handles & State
int      hEma21, hEma34, hEma200, hRsiH1, hAtrH1;
datetime lastEvalBarTime  = 0;
double   dayStartEquity   = 0.0;
int      currentDayOfYear = -1;
int      dcaCount         = 0;
bool     hedgeActive      = false;

//--- Live Stats
int    totalWins = 0, totalLosses = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(30);
   trade.SetTypeFillingBySymbol(_Symbol);

   hEma21  = iMA(_Symbol, PERIOD_H1, FastEMA_Period, 0, MODE_EMA, PRICE_CLOSE);
   hEma34  = iMA(_Symbol, PERIOD_H1, SlowEMA_Period, 0, MODE_EMA, PRICE_CLOSE);
   hEma200 = iMA(_Symbol, PERIOD_H1, MacroEMA_Period, 0, MODE_EMA, PRICE_CLOSE);
   hRsiH1  = iRSI(_Symbol, PERIOD_H1, RSI_Period, PRICE_CLOSE);
   hAtrH1  = iATR(_Symbol, PERIOD_H1, ATR_Period);

   if(hEma21 == INVALID_HANDLE || hEma34 == INVALID_HANDLE || hEma200 == INVALID_HANDLE ||
      hRsiH1 == INVALID_HANDLE || hAtrH1 == INVALID_HANDLE)
   {
      Print("Error initializing H1 indicators!");
      return(INIT_FAILED);
   }

   dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   MqlDateTime dt;
   TimeCurrent(dt);
   currentDayOfYear = dt.day_of_year;

   RecalculateHistoryStats();
   if(ShowQuantHUD) DrawQuantHUD("INITIALIZING", 0.0, 0.0, 0.0);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   IndicatorRelease(hEma21);
   IndicatorRelease(hEma34);
   IndicatorRelease(hEma200);
   IndicatorRelease(hRsiH1);
   IndicatorRelease(hAtrH1);
   ObjectsDeleteAll(0, "QDESK_");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   CheckNewDayReset();

   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity  = AccountInfoDouble(ACCOUNT_EQUITY);
   int    openPos = CountOpenPositions();

   if(openPos == 0)
   {
      dcaCount    = 0;
      hedgeActive = false;
   }

   // 1. Daily Equity Circuit Breaker
   double dailyLossPct = (dayStartEquity > 0.0) ? ((dayStartEquity - equity) / dayStartEquity) * 100.0 : 0.0;
   if(dailyLossPct >= DailyMaxLossPercent)
   {
      CloseAllPositions();
      if(ShowQuantHUD) DrawQuantHUD("DAILY STOP HIT", 0.0, 0.0, 0.0);
      return;
   }

   // 2. Fast Net-Profit Basket Turnover Exit & Hard Cycle Loss Stop
   double floatingProfit = GetFloatingProfit();
   if(openPos > 0)
   {
      // Exit entire basket (main + DCA + hedge) once net profit hits target %
      if(floatingProfit >= (balance * (BasketTurnoverProfit / 100.0)))
      {
         CloseAllPositions();
         RecalculateHistoryStats();
         return;
      }
      // Hard Cycle Loss Circuit Breaker
      if(floatingProfit <= -(balance * (MaxCycleLossPercent / 100.0)))
      {
         CloseAllPositions();
         RecalculateHistoryStats();
         return;
      }
   }

   // 3. New Bar Evaluation (Strict H1 or M15 Close)
   ENUM_TIMEFRAMES evalTF = (ExecutionMode == MODE_H1_CLOSE_ONLY) ? PERIOD_H1 : PERIOD_M15;
   datetime currentBarTime = iTime(_Symbol, evalTF, 0);
   if(currentBarTime == lastEvalBarTime) return;
   lastEvalBarTime = currentBarTime;

   // Fetch H1 Data (Shift 1 = Confirmed Closed Candle)
   double ema21[], ema34[], ema200[], rsi[], atr[];
   ArraySetAsSeries(ema21, true); ArraySetAsSeries(ema34, true);
   ArraySetAsSeries(ema200, true); ArraySetAsSeries(rsi, true); ArraySetAsSeries(atr, true);

   if(CopyBuffer(hEma21, 0, 1, 3, ema21) < 3) return;
   if(CopyBuffer(hEma34, 0, 1, 3, ema34) < 3) return;
   if(CopyBuffer(hEma200, 0, 1, 3, ema200) < 3) return;
   if(CopyBuffer(hRsiH1, 0, 1, 3, rsi) < 3) return;
   if(CopyBuffer(hAtrH1, 0, 1, 20, atr) < 20) return;

   // Scalars of the last closed H1 bar (index 0 = shift 1)
   double e21 = ema21[0], e34 = ema34[0], e200 = ema200[0], rsiV = rsi[0], atrV = atr[0];

   double close1 = iClose(_Symbol, PERIOD_H1, 1);
   double high1  = iHigh(_Symbol, PERIOD_H1, 1);
   double low1   = iLow(_Symbol, PERIOD_H1, 1);

   double avgAtr = 0;
   for(int i = 0; i < 20; i++) avgAtr += atr[i];
   avgAtr /= 20.0;

   // Auto-Fibonacci Levels from H1 Swing
   double swingHigh = high1, swingLow = low1;
   for(int i = 1; i <= FibLookbackH1; i++)
   {
      double h = iHigh(_Symbol, PERIOD_H1, i);
      double l = iLow(_Symbol, PERIOD_H1, i);
      if(h > swingHigh) swingHigh = h;
      if(l < swingLow)  swingLow  = l;
   }
   double fibRange   = swingHigh - swingLow;
   double bullFib50  = swingHigh - (0.50 * fibRange);
   double bullFib786 = swingHigh - (0.786 * fibRange);
   double bearFib50  = swingLow + (0.50 * fibRange);
   double bearFib786 = swingLow + (0.786 * fibRange);

   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   int allowedSpread = GetAutoSpreadLimit();
   bool isChop = (atrV < 0.85 * avgAtr) || (MathAbs(e21 - e34) < 0.12 * atrV);

   double winProb = (totalWins + totalLosses >= 10) ? ((double)totalWins / (totalWins + totalLosses)) : 0.62;
   double estSL_Dist = MathMax(atrV * 1.2, _Point * 100);
   double estTP_Dist = estSL_Dist * TargetRR;
   double baseLots = CalculateMarginLots(MarginPercent);
   double edgeScore = CalculateQuantEdge(winProb, estTP_Dist, estSL_Dist, baseLots);

   string stateText = "SCANNING";
   if(spread > allowedSpread) stateText = "HIGH SPREAD PAUSE";
   else if(isChop) stateText = "CHOP FILTER PAUSED";
   else if(edgeScore < MinQuantEdgeScore) stateText = "LOW EDGE PAUSED";

   // 4. Manage Open Positions: Fibonacci Trailing SL OR H1-Close DCA / Hedge Recovery
   if(openPos > 0)
   {
      // If hedged or multi-layer basket is in net profit on H1 close, exit cleanly
      if((dcaCount > 0 || hedgeActive) && floatingProfit > 0.0)
      {
         CloseAllPositions();
         RecalculateHistoryStats();
         stateText = "BASKET EXIT PROFIT";
      }
      else
      {
         if(UseFibTrailingSL && openPos == 1 && !hedgeActive)
            ManageFibTrailingSL(bullFib50, bearFib50, atrV);

         if(RecoveryMode != REC_NONE && spread <= allowedSpread)
            ManageRecoveryEngine(atrV, close1, e21, e34, stateText);
      }
   }

   // 5. Primary Entry Signals (H1 Golden Zone Reaction OR H1 Breakout)
   if(CountOpenPositions() == 0 && spread <= allowedSpread && !isChop && edgeScore >= MinQuantEdgeScore)
   {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

      bool bullTrend      = (close1 > e200 && e21 > e34 && rsiV >= 50.0 && rsiV <= 72.0);
      bool bullGoldenZone = (low1 <= bullFib50 && low1 >= bullFib786 && close1 > e21);
      bool bullBreakout   = (close1 > iHigh(_Symbol, PERIOD_H1, 2) && (close1 - iOpen(_Symbol, PERIOD_H1, 1)) > 0.55 * (high1 - low1));

      if(bullTrend && (bullGoldenZone || bullBreakout) && CheckMarginCap(baseLots, ORDER_TYPE_BUY, ask))
      {
         double sl = (RecoveryMode == REC_NONE) ? NormalizeDouble(bullFib786 - (0.2 * atrV), _Digits)
                                                : NormalizeDouble(ask - (atrV * 3.0), _Digits);
         if(RecoveryMode == REC_NONE && (ask - sl < atrV * 0.8))
            sl = NormalizeDouble(ask - atrV * 1.1, _Digits);
         double tp = NormalizeDouble(ask + (MathMax(atrV, ask - sl) * TargetRR), _Digits);

         if(trade.Buy(baseLots, _Symbol, ask, sl, tp, "QDesk_Long"))
            stateText = bullGoldenZone ? "LONG GOLDEN ZONE" : "LONG BREAKOUT";
      }

      bool bearTrend      = (close1 < e200 && e21 < e34 && rsiV >= 28.0 && rsiV <= 50.0);
      bool bearGoldenZone = (high1 >= bearFib50 && high1 <= bearFib786 && close1 < e21);
      bool bearBreakout   = (close1 < iLow(_Symbol, PERIOD_H1, 2) && (iOpen(_Symbol, PERIOD_H1, 1) - close1) > 0.55 * (high1 - low1));

      if(bearTrend && (bearGoldenZone || bearBreakout) && CheckMarginCap(baseLots, ORDER_TYPE_SELL, bid))
      {
         double sl = (RecoveryMode == REC_NONE) ? NormalizeDouble(bearFib786 + (0.2 * atrV), _Digits)
                                                : NormalizeDouble(bid + (atrV * 3.0), _Digits);
         if(RecoveryMode == REC_NONE && (sl - bid < atrV * 0.8))
            sl = NormalizeDouble(bid + atrV * 1.1, _Digits);
         double tp = NormalizeDouble(bid - (MathMax(atrV, sl - bid) * TargetRR), _Digits);

         if(trade.Sell(baseLots, _Symbol, bid, sl, tp, "QDesk_Short"))
            stateText = bearGoldenZone ? "SHORT GOLDEN ZONE" : "SHORT BREAKOUT";
      }
   }

   if(ShowQuantHUD) DrawQuantHUD(stateText, edgeScore, rsiV, atrV);
}

//+------------------------------------------------------------------+
//| H1-Close Controlled DCA & Smart Hedge Recovery Engine            |
//+------------------------------------------------------------------+
void ManageRecoveryEngine(double atrVal, double close1, double ema21, double ema34, string &stateText)
{
   double buyLots = 0.0, sellLots = 0.0;
   double lastBuyPrice = 0.0, lastSellPrice = 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
      {
         if(PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
            continue;
         long type = PositionGetInteger(POSITION_TYPE);
         double vol = PositionGetDouble(POSITION_VOLUME);
         double op  = PositionGetDouble(POSITION_PRICE_OPEN);
         if(type == POSITION_TYPE_BUY)  { buyLots += vol;  lastBuyPrice = op; }
         if(type == POSITION_TYPE_SELL) { sellLots += vol; lastSellPrice = op; }
      }
   }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double triggerDist = RecoveryTrigger_ATR * atrVal;

   // Case 1: Active BUY in Drawdown
   if(buyLots > 0 && sellLots == 0 && (lastBuyPrice - close1) >= triggerDist)
   {
      bool canDCA   = (RecoveryMode == REC_DCA_ONLY || RecoveryMode == REC_DCA_AND_HEDGE) && (dcaCount < MaxDCALayers);
      bool canHedge = (RecoveryMode == REC_HEDGE_EXIT || RecoveryMode == REC_DCA_AND_HEDGE) && !hedgeActive;

      // Add DCA layer only if H1 trend structure (EMA 21 > EMA 34) is still intact
      if(canDCA && ema21 > ema34)
      {
         double dcaLot = NormalizeLot(buyLots);
         if(CheckMarginCap(dcaLot, ORDER_TYPE_BUY, ask))
         {
            RemoveAllSLTP();
            if(trade.Buy(dcaLot, _Symbol, ask, 0, 0, "QDesk_DCA_Buy"))
            {
               dcaCount++;
               stateText = "DCA BUY ADDED";
            }
         }
      }
      // If H1 trend flipped bearish (EMA 21 < EMA 34), deploy Smart Hedge
      else if(canHedge && ema21 < ema34 && IsHedgingAccount())
      {
         double hedgeLot = NormalizeLot(buyLots * HedgeLotMultiplier);
         if(CheckMarginCap(hedgeLot, ORDER_TYPE_SELL, bid))
         {
            RemoveAllSLTP();
            if(trade.Sell(hedgeLot, _Symbol, bid, 0, 0, "QDesk_Hedge_Sell"))
            {
               hedgeActive = true;
               stateText = "HEDGE SELL ACTIVE";
            }
         }
      }
   }

   // Case 2: Active SELL in Drawdown
   if(sellLots > 0 && buyLots == 0 && (close1 - lastSellPrice) >= triggerDist)
   {
      bool canDCA   = (RecoveryMode == REC_DCA_ONLY || RecoveryMode == REC_DCA_AND_HEDGE) && (dcaCount < MaxDCALayers);
      bool canHedge = (RecoveryMode == REC_HEDGE_EXIT || RecoveryMode == REC_DCA_AND_HEDGE) && !hedgeActive;

      if(canDCA && ema21 < ema34)
      {
         double dcaLot = NormalizeLot(sellLots);
         if(CheckMarginCap(dcaLot, ORDER_TYPE_SELL, bid))
         {
            RemoveAllSLTP();
            if(trade.Sell(dcaLot, _Symbol, bid, 0, 0, "QDesk_DCA_Sell"))
            {
               dcaCount++;
               stateText = "DCA SELL ADDED";
            }
         }
      }
      else if(canHedge && ema21 > ema34 && IsHedgingAccount())
      {
         double hedgeLot = NormalizeLot(sellLots * HedgeLotMultiplier);
         if(CheckMarginCap(hedgeLot, ORDER_TYPE_BUY, ask))
         {
            RemoveAllSLTP();
            if(trade.Buy(hedgeLot, _Symbol, ask, 0, 0, "QDesk_Hedge_Buy"))
            {
               hedgeActive = true;
               stateText = "HEDGE BUY ACTIVE";
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Helper Functions                                                 |
//+------------------------------------------------------------------+
bool IsHedgingAccount()
{
   return ((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
}

double NormalizeLot(double rawLots)
{
   double step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(step <= 0.0) step = 0.01;
   double lots   = MathFloor(rawLots / step + 1e-9) * step;
   lots = MathMax(minLot, MathMin(maxLot, lots));
   return NormalizeDouble(lots, 2);
}

double CalculateMarginLots(double marginPct)
{
   double freeMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double targetMargin = freeMargin * (marginPct / 100.0);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double marginPerLot = 0.0;

   if(!OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, 1.0, ask, marginPerLot) || marginPerLot <= 0.0)
      return SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);

   return NormalizeLot(targetMargin / marginPerLot);
}

bool CheckMarginCap(double addLots, ENUM_ORDER_TYPE type, double price)
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double usedMargin = AccountInfoDouble(ACCOUNT_MARGIN);
   double newMargin = 0.0;
   if(!OrderCalcMargin(type, _Symbol, addLots, price, newMargin)) return false;

   if(equity <= 0.0) return false;
   double totalMarginPct = ((usedMargin + newMargin) / equity) * 100.0;
   return (totalMarginPct <= MaxTotalMarginPercent);
}

double CalculateQuantEdge(double winProb, double tpDist, double slDist, double lots)
{
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickSize <= 0) return 0.0;

   double tpDollars  = (tpDist / tickSize) * tickVal * lots;
   double slDollars  = (slDist / tickSize) * tickVal * lots;
   double spreadCost = (SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point / tickSize) * tickVal * lots;

   return (winProb * tpDollars) - ((1.0 - winProb) * slDollars) - spreadCost;
}

void ManageFibTrailingSL(double bullFib50, double bearFib50, double atrVal)
{
   double stopsLevel = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
      {
         if(PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != MagicNumber)
            continue;

         long posType     = PositionGetInteger(POSITION_TYPE);
         double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
         double curSL     = PositionGetDouble(POSITION_SL);
         double curTP     = PositionGetDouble(POSITION_TP);
         double bid       = SymbolInfoDouble(_Symbol, SYMBOL_BID);
         double ask       = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

         if(posType == POSITION_TYPE_BUY && bid > openPrice + atrVal)
         {
            double newSL = NormalizeDouble(MathMax(openPrice + (0.1 * atrVal), bullFib50 - (0.15 * atrVal)), _Digits);
            if(newSL > curSL && (bid - newSL) > stopsLevel)
               trade.PositionModify(ticket, newSL, curTP);
         }
         else if(posType == POSITION_TYPE_SELL && ask < openPrice - atrVal)
         {
            double newSL = NormalizeDouble(MathMin(openPrice - (0.1 * atrVal), bearFib50 + (0.15 * atrVal)), _Digits);
            if((curSL == 0 || newSL < curSL) && (newSL - ask) > stopsLevel)
               trade.PositionModify(ticket, newSL, curTP);
         }
      }
   }
}

void RemoveAllSLTP()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
         if(PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == MagicNumber)
            trade.PositionModify(ticket, 0.0, 0.0);
   }
}

int GetAutoSpreadLimit()
{
   if(MaxSpreadPoints > 0) return MaxSpreadPoints;
   if(StringFind(_Symbol, "BTC") >= 0) return 3500;
   if(StringFind(_Symbol, "XAU") >= 0 || StringFind(_Symbol, "GOLD") >= 0) return 40;
   return 30;
}

int CountOpenPositions()
{
   int count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
         if(PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == MagicNumber)
            count++;
   }
   return count;
}

double GetFloatingProfit()
{
   double profit = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
         if(PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == MagicNumber)
            profit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return profit;
}

void CloseAllPositions()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
         if(PositionGetString(POSITION_SYMBOL) == _Symbol && (ulong)PositionGetInteger(POSITION_MAGIC) == MagicNumber)
            trade.PositionClose(ticket);
   }
}

void CheckNewDayReset()
{
   MqlDateTime dt;
   TimeCurrent(dt);
   if(dt.day_of_year != currentDayOfYear)
   {
      currentDayOfYear = dt.day_of_year;
      dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   }
}

void RecalculateHistoryStats()
{
   totalWins = 0; totalLosses = 0;
   HistorySelect(0, TimeCurrent());
   int deals = HistoryDealsTotal();
   for(int i = 0; i < deals; i++)
   {
      ulong ticket = HistoryDealGetTicket(i);
      if((ulong)HistoryDealGetInteger(ticket, DEAL_MAGIC) == MagicNumber &&
         HistoryDealGetInteger(ticket, DEAL_ENTRY) == DEAL_ENTRY_OUT)
      {
         double pnl = HistoryDealGetDouble(ticket, DEAL_PROFIT) + HistoryDealGetDouble(ticket, DEAL_SWAP) + HistoryDealGetDouble(ticket, DEAL_COMMISSION);
         if(pnl >= 0) totalWins++;
         else         totalLosses++;
      }
   }
}

//+------------------------------------------------------------------+
//| Dark Institutional Quant Desk HUD Panel                          |
//+------------------------------------------------------------------+
void DrawQuantHUD(string status, double edgeScore, double rsiVal, double atrVal)
{
   int width = 325, height = 245;
   CreateRect("QDESK_BG", HUD_X, HUD_Y, width, height, C'18,18,24', C'212,175,55');
   CreateRect("QDESK_HDR", HUD_X, HUD_Y, width, 26, C'32,28,42', C'212,175,55');

   CreateLabel("QDESK_TITLE", HUD_X + 10, HUD_Y + 6, "QUANT TURNOVER DESK v2 // " + _Symbol, C'255,215,100', 9, true);

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double marginUsedPct = (eq > 0) ? (AccountInfoDouble(ACCOUNT_MARGIN) / eq) * 100.0 : 0.0;
   double winRate = (totalWins + totalLosses > 0) ? ((double)totalWins / (totalWins + totalLosses)) * 100.0 : 0.0;
   double floatPnL = GetFloatingProfit();
   double nextLots = CalculateMarginLots(MarginPercent);
   string recState = hedgeActive ? "HEDGE ACTIVE" : (dcaCount > 0 ? "DCA LAYER " + IntegerToString(dcaCount) : "STANDBY");

   int y = HUD_Y + 34;
   int step = 21;
   CreateLabel("QDESK_L1", HUD_X + 12, y,          "ENGINE STATUS : " + status, C'0,230,150', 8, true);
   CreateLabel("QDESK_L2", HUD_X + 12, y + step,   StringFormat("BALANCE / EQ  : $%.2f / $%.2f", bal, eq), clrWhite, 8, false);
   CreateLabel("QDESK_L3", HUD_X + 12, y + step*2, StringFormat("QUANT EDGE    : +$%.2f  (RSI: %.1f)", edgeScore, rsiVal), C'130,200,255', 8, false);
   CreateLabel("QDESK_L4", HUD_X + 12, y + step*3, StringFormat("WIN RATE      : %.1f%%  (%dW / %dL)", winRate, totalWins, totalLosses), clrWhite, 8, false);
   CreateLabel("QDESK_L5", HUD_X + 12, y + step*4, StringFormat("MARGIN USED   : %.1f%% / %.0f%% (Lot: %.2f)", marginUsedPct, MaxTotalMarginPercent, nextLots), C'255,200,100', 8, false);
   CreateLabel("QDESK_L6", HUD_X + 12, y + step*5, "RECOVERY MODE : " + recState, C'255,165,90', 8, false);
   CreateLabel("QDESK_L7", HUD_X + 12, y + step*6, StringFormat("H1 ATR(14)    : %.2f", atrVal), clrSilver, 8, false);

   color pnlCol = (floatPnL >= 0) ? C'0,235,140' : C'255,85,85';
   CreateLabel("QDESK_L8", HUD_X + 12, y + step*7 + 4, StringFormat("BASKET NET P&L: $%.2f", floatPnL), pnlCol, 9, true);
   ChartRedraw();
}

void CreateRect(string name, int x, int y, int w, int h, color bg, color border)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, border);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}

void CreateLabel(string name, int x, int y, string text, color col, int fontSize, bool bold)
{
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, bold ? "Consolas Bold" : "Consolas");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, name, OBJPROP_COLOR, col);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
}
//+------------------------------------------------------------------+
