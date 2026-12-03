//+------------------------------------------------------------------+
//|                                                  TingaGuard.mq5  |
//|  Safety guard for another EA (e.g. TINGA TINGA NEW EA .ex5)      |
//+------------------------------------------------------------------+
//  WHAT IT DOES (never opens trades)
//  Watches positions with magic InpWatchMagic (-1 = every position,
//  manual trades included) on this chart's symbol, or on all symbols
//  when InpAllSymbols = true. Checks every second and on every tick:
//   1. Max lot per order : a watched position larger than InpMaxLot is
//      closed at once (stops e.g. 100-lot orders).
//   2. Max positions     : above InpMaxPositions the NEWEST positions
//      are closed.
//   3. Equity stop       : watched loss today (closed + floating)
//      >= InpEquityStopPct % of day-start balance -> close all watched
//      trades and keep closing any new ones until the next server day.
//   4. Daily loss $ / daily target $ : same action as the equity stop.
//   5. InpCloseAllNow    : close every watched position now.
//
//  Attach it to ANY chart of the same account (one chart of the symbol
//  you watch is simplest). Keep the watched EA running; when the guard
//  blocks, the watched EA may try again - the guard closes those too.
//  Note: closing an oversized order right after it opens still costs
//  its spread and commission.
//+------------------------------------------------------------------+
#property copyright "TingaPro"
#property version   "1.00"
#property description "Closes oversized / excess trades and stops the day on loss or target."

#include <Trade/Trade.mqh>
CTrade trade;

input group "What to watch"
input long InpWatchMagic = 9990;  // Magic to watch (-1 = all positions)
input bool InpAllSymbols = false; // Watch all symbols (false = this chart only)

input group "Limits"
input double InpMaxLot          = 0.10; // Max lot of one position (0 = off)
input int    InpMaxPositions    = 10;   // Max open watched positions (0 = off)
input double InpEquityStopPct   = 20.0; // Stop day at loss % of day-start balance (0 = off)
input double InpDailyLossMoney  = 0.0;  // Stop day at loss $ (0 = off)
input double InpDailyTargetMoney= 0.0;  // Stop day at profit $ (0 = off)
input bool   InpCloseAllNow     = false;// Close all watched positions now

input group "General"
input int InpDeviationPoints = 100; // Max slippage when closing (points)

datetime curDay = 0;
double   dayStartBal = 0;
string   gvHalt;

datetime DayStart(datetime t) { return (datetime)((long)t - ((long)t % 86400)); }

bool Watched()
{
   if(InpWatchMagic >= 0 && PositionGetInteger(POSITION_MAGIC) != InpWatchMagic) return false;
   if(!InpAllSymbols && PositionGetString(POSITION_SYMBOL) != _Symbol) return false;
   return true;
}

bool ClosePos(ulong tk, string why)
{
   if(!PositionSelectByTicket(tk)) return false;
   string sym = PositionGetString(POSITION_SYMBOL);
   double vol = PositionGetDouble(POSITION_VOLUME);
   trade.SetTypeFillingBySymbol(sym);
   if(trade.PositionClose(tk, InpDeviationPoints))
   { PrintFormat("Guard closed #%I64u %s %.2f lots: %s", tk, sym, vol, why); return true; }
   PrintFormat("Guard close #%I64u failed: %s", tk, trade.ResultRetcodeDescription());
   return false;
}

void CloseAll(string why)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !Watched()) continue;
      ClosePos(tk, why);
   }
}

double ClosedToday()
{
   double sum = 0;
   if(!HistorySelect(curDay, TimeCurrent() + 60)) return 0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      long dt = HistoryDealGetInteger(d, DEAL_TYPE);
      if(dt != DEAL_TYPE_BUY && dt != DEAL_TYPE_SELL) continue;
      if(InpWatchMagic >= 0 && HistoryDealGetInteger(d, DEAL_MAGIC) != InpWatchMagic) continue;
      if(!InpAllSymbols && HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      sum += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP)
           + HistoryDealGetDouble(d, DEAL_COMMISSION);
   }
   return sum;
}

bool Halted() { return GlobalVariableCheck(gvHalt) && (datetime)GlobalVariableGet(gvHalt) == curDay; }

void Check()
{
   datetime today = DayStart(TimeCurrent());
   if(today != curDay) { curDay = today; dayStartBal = AccountInfoDouble(ACCOUNT_BALANCE); }

   if(InpCloseAllNow) { CloseAll("CloseAllNow"); Comment("TingaGuard: CloseAllNow ON"); return; }
   if(Halted())       { CloseAll("day stopped");  Comment("TingaGuard: day STOPPED - closing watched trades until next server day"); return; }

   //--- 1. oversized orders, and collect the rest for counting
   ulong  tks[]; long tms[];
   int    cnt = 0;
   double floating = 0, lots = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !Watched()) continue;
      double vol = PositionGetDouble(POSITION_VOLUME);
      if(InpMaxLot > 0 && vol > InpMaxLot + 1e-9)
      {
         ClosePos(tk, StringFormat("lot %.2f > max %.2f", vol, InpMaxLot));
         continue;
      }
      ArrayResize(tks, cnt + 1); ArrayResize(tms, cnt + 1);
      tks[cnt] = tk; tms[cnt] = PositionGetInteger(POSITION_TIME_MSC);
      floating += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      lots     += vol;
      cnt++;
   }

   //--- 2. too many positions: close newest first
   if(InpMaxPositions > 0 && cnt > InpMaxPositions)
   {
      for(int k = 0; k < cnt - InpMaxPositions; k++)
      {
         int newest = -1;
         for(int j = 0; j < cnt; j++)
            if(tms[j] >= 0 && (newest < 0 || tms[j] > tms[newest])) newest = j;
         if(newest < 0) break;
         ClosePos(tks[newest], StringFormat("positions %d > max %d", cnt, InpMaxPositions));
         tms[newest] = -1;
      }
   }

   //--- 3/4. day stops
   double pnl = ClosedToday() + floating;
   string why = "";
   if(InpEquityStopPct > 0 && dayStartBal > 0 && -pnl >= dayStartBal * InpEquityStopPct / 100.0)
      why = StringFormat("equity stop %.1f%% (P/L %.2f)", InpEquityStopPct, pnl);
   else if(InpDailyLossMoney > 0 && -pnl >= InpDailyLossMoney)
      why = StringFormat("daily loss (P/L %.2f)", pnl);
   else if(InpDailyTargetMoney > 0 && pnl >= InpDailyTargetMoney)
      why = StringFormat("daily target (P/L %.2f)", pnl);
   if(why != "")
   {
      GlobalVariableSet(gvHalt, (double)curDay);
      Print("TingaGuard stopping the day: ", why);
      CloseAll(why);
      return;
   }

   Comment(StringFormat("TingaGuard | magic %I64d | %s\nPositions %d  lots %.2f  floating %.2f\nToday P/L %.2f  (stop at -%.2f)",
           InpWatchMagic, InpAllSymbols ? "all symbols" : _Symbol, cnt, lots, floating, pnl,
           InpEquityStopPct > 0 ? dayStartBal * InpEquityStopPct / 100.0 : 0.0));
}

int OnInit()
{
   if(InpMaxLot < 0 || InpMaxPositions < 0 || InpEquityStopPct < 0)
   { Print("Limits must be >= 0"); return INIT_PARAMETERS_INCORRECT; }
   trade.SetDeviationInPoints(InpDeviationPoints);
   gvHalt = StringFormat("TingaGuard_%I64d_%s_halt", InpWatchMagic, InpAllSymbols ? "ALL" : _Symbol);
   curDay = DayStart(TimeCurrent());
   // Day-start balance = balance before today's closed watched trades.
   dayStartBal = AccountInfoDouble(ACCOUNT_BALANCE) - ClosedToday();
   EventSetTimer(1);
   Check();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) { EventKillTimer(); Comment(""); }
void OnTick()  { Check(); }
void OnTimer() { Check(); }
//+------------------------------------------------------------------+
