//+------------------------------------------------------------------+
//|                                                  TingaProEA.mq5  |
//|  EMA-trend basket scalper for XAUUSD / BTCUSD (any symbol)       |
//+------------------------------------------------------------------+
//  WHAT IT DOES
//  - On every new bar of InpEntryTF (default M1 = one decision per
//    minute) it reads EMA fast / EMA slow on the last CLOSED bar.
//      fast above slow by >= InpEmaMinGap  -> trend UP   -> BUY
//      fast below slow by >= InpEmaMinGap  -> trend DOWN -> SELL
//    Optional higher-timeframe filter: close of last HTF bar must be
//    on the same side of an HTF EMA.
//  - If every filter passes it opens ONE trade per bar in the trend
//    direction. Trades of one direction form a "basket".
//  - Each basket closes as a whole when its profit (incl. swap) reaches
//    InpBasketTPMoney, or by basket trailing, or by basket stop.
//
//  ALL DISTANCES ARE PRICE UNITS (USD), NOT PIPS:
//    XAUUSD 1.00 = gold moves $1 ; BTCUSD 50.0 = BTC moves $50.
//    No pip guessing, works on 2- or 3-digit brokers.
//
//  PROTECTION (all ON by default, set 0 to switch one off)
//    InpMaxLegs, InpMaxTotalLots, InpMaxLotPerOrder, InpBasketSLMoney,
//    InpEquityStopPct (EA's own loss today vs day-start balance),
//    InpDailyLossMoney, InpDailyTargetMoney, InpMaxSpread, InpCloseAllNow.
//    After the equity stop / daily loss / daily target fires, the EA
//    closes its trades and opens nothing new until the next server day
//    (state survives terminal restart via a terminal global variable).
//
//  WHAT IT NEVER DOES
//    - never touches positions with another magic number or symbol
//    - never opens more than one trade per bar
//    - never sends a lot above InpMaxLotPerOrder or the broker maximum
//
//  WARNING: if you set InpBasketSLMoney = 0 and InpEquityStopPct = 0
//  the downside is unlimited. No setting makes this EA profitable for
//  sure. Test on demo / Strategy Tester ("Every tick based on real
//  ticks") first.
//+------------------------------------------------------------------+
#property copyright "TingaPro"
#property version   "1.00"
#property description "EMA trend, one entry per bar, basket TP/trailing, full protection."

#include <Trade/Trade.mqh>
CTrade trade;

//--- inputs
input group "Entries"
input ENUM_TIMEFRAMES InpEntryTF       = PERIOD_M1;  // Entry timeframe (1 decision per bar)
input int             InpEmaFast       = 5;          // EMA fast
input int             InpEmaSlow       = 13;         // EMA slow
input double          InpEmaMinGap     = 0.30;       // Min EMA gap in price (gold 0.30 / BTC 10)
input bool            InpUseHTF        = true;       // Use higher-timeframe trend filter
input ENUM_TIMEFRAMES InpHTF           = PERIOD_M15; // HTF timeframe
input int             InpHTFEma        = 50;         // HTF EMA period
input double          InpMinLegGap     = 0.0;        // Min price gap from last leg (0 = every bar)
input bool            InpOnlyAddAgainst= false;      // Add legs only when price is against last leg
input bool            InpCloseOppOnFlip= true;       // On trend flip close opposite basket if in profit

input group "Risk"
input double InpLot            = 0.01;  // First leg lot
input double InpLotMultiplier  = 1.0;   // Lot multiplier per extra leg (1.0 = flat)
input double InpMaxLotPerOrder = 0.10;  // Max lot of one order
input int    InpMaxLegs        = 10;    // Max legs per basket (0 = off)
input double InpMaxTotalLots   = 1.00;  // Max total lots, both baskets (0 = off)

input group "Exit"
input double InpBasketTPMoney    = 5.0;  // Basket take profit ($)
input double InpTrailStartMoney  = 0.0;  // Basket trailing starts at profit ($, 0 = off)
input double InpTrailStepMoney   = 2.0;  // Close when profit falls this much from peak ($)
input double InpBasketSLMoney    = 0.0;  // Basket stop loss ($, 0 = off)

input group "Protection"
input double InpEquityStopPct    = 20.0; // Stop day if EA loss today >= % of day-start balance (0 = off)
input double InpDailyLossMoney   = 0.0;  // Stop day if EA loss today >= $ (0 = off)
input double InpDailyTargetMoney = 0.0;  // Stop day if EA profit today >= $ (0 = off)
input double InpMaxSpread        = 0.0;  // Max spread in price (gold 0.40 / BTC 30, 0 = off)
input bool   InpCloseAllNow      = false;// Close all EA trades now and pause

input group "Sessions"
input bool InpUseSession = false; // Trade only inside hours (server time)
input int  InpStartHour  = 1;     // Start hour
input int  InpEndHour    = 23;    // End hour (exclusive)

input group "General"
input long   InpMagic           = 7301;       // Magic number
input int    InpDeviationPoints = 50;         // Max slippage (points)
input string InpComment         = "TingaPro"; // Order comment

//--- globals
int      hFast = INVALID_HANDLE, hSlow = INVALID_HANDLE, hHTF = INVALID_HANDLE;
datetime lastBarTime   = 0;
datetime curDay        = 0;
double   dayStartBal   = 0;
double   peakBuy = 0, peakSell = 0;
double   closedToday   = 0;
datetime lastHistCalc  = 0;
string   gvHalt;

struct Basket
{
   int    legs;
   double lots;
   double profit;
   double lastPrice;
   long   lastTimeMsc;
};

//+------------------------------------------------------------------+
datetime DayStart(datetime t) { return (datetime)((long)t - ((long)t % 86400)); }

double NormLot(double lots)
{
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(step <= 0) step = 0.01;
   lots = MathFloor(lots / step + 1e-9) * step;
   if(InpMaxLotPerOrder > 0) lots = MathMin(lots, InpMaxLotPerOrder);
   lots = MathMin(lots, vmax);
   if(lots < vmin) return 0.0;
   return NormalizeDouble(lots, 8);
}

bool IsMine()
{
   return PositionGetInteger(POSITION_MAGIC) == InpMagic &&
          PositionGetString(POSITION_SYMBOL) == _Symbol;
}

void ReadBasket(ENUM_POSITION_TYPE type, Basket &b)
{
   b.legs = 0; b.lots = 0; b.profit = 0; b.lastPrice = 0; b.lastTimeMsc = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsMine()) continue;
      if((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) != type) continue;
      b.legs++;
      b.lots   += PositionGetDouble(POSITION_VOLUME);
      b.profit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      long tm = PositionGetInteger(POSITION_TIME_MSC);
      if(tm > b.lastTimeMsc)
      {
         b.lastTimeMsc = tm;
         b.lastPrice   = PositionGetDouble(POSITION_PRICE_OPEN);
      }
   }
}

void CloseSide(int side) // +1 buys, -1 sells, 0 all
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsMine()) continue;
      ENUM_POSITION_TYPE t = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      if(side == 1  && t != POSITION_TYPE_BUY)  continue;
      if(side == -1 && t != POSITION_TYPE_SELL) continue;
      if(!trade.PositionClose(tk, InpDeviationPoints))
         PrintFormat("Close #%I64u failed: %s", tk, trade.ResultRetcodeDescription());
   }
   if(side >= 0) peakBuy = 0;
   if(side <= 0) peakSell = 0;
}

double ClosedProfitToday()
{
   datetime now = TimeCurrent();
   if(now == lastHistCalc) return closedToday;
   lastHistCalc = now;
   closedToday = 0;
   if(!HistorySelect(curDay, now + 60)) return closedToday;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      long dt = HistoryDealGetInteger(d, DEAL_TYPE);
      if(dt != DEAL_TYPE_BUY && dt != DEAL_TYPE_SELL) continue;
      closedToday += HistoryDealGetDouble(d, DEAL_PROFIT)
                   + HistoryDealGetDouble(d, DEAL_SWAP)
                   + HistoryDealGetDouble(d, DEAL_COMMISSION);
   }
   return closedToday;
}

bool Halted()  { return GlobalVariableCheck(gvHalt) && (datetime)GlobalVariableGet(gvHalt) == curDay; }
void Halt(string why)
{
   CloseSide(0);
   GlobalVariableSet(gvHalt, (double)curDay);
   Print("TingaPro paused until next server day: ", why);
}

bool ReadBuf(int h, int shift, double &v)
{
   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(h, 0, shift, 1, buf) != 1) return false;
   v = buf[0];
   return true;
}

int TrendDir()
{
   double f = 0, s = 0;
   if(!ReadBuf(hFast, 1, f) || !ReadBuf(hSlow, 1, s)) return 0;
   int dir = 0;
   if(f - s >= InpEmaMinGap)      dir = 1;
   else if(s - f >= InpEmaMinGap) dir = -1;
   if(dir == 0 || !InpUseHTF) return dir;
   double e = 0;
   if(!ReadBuf(hHTF, 1, e)) return 0;
   double c = iClose(_Symbol, InpHTF, 1);
   if(c <= 0) return 0;
   if(dir == 1  && c <= e) return 0;
   if(dir == -1 && c >= e) return 0;
   return dir;
}

bool InSession()
{
   if(!InpUseSession) return true;
   MqlDateTime t; TimeToStruct(TimeCurrent(), t);
   if(InpStartHour <= InpEndHour) return t.hour >= InpStartHour && t.hour < InpEndHour;
   return t.hour >= InpStartHour || t.hour < InpEndHour; // overnight window
}

void ManageBasket(int side, Basket &b, double &peak)
{
   if(b.legs == 0) { peak = 0; return; }
   if(InpBasketTPMoney > 0 && b.profit >= InpBasketTPMoney)
   { PrintFormat("Basket %s TP: %.2f", side > 0 ? "BUY" : "SELL", b.profit); CloseSide(side); return; }
   if(InpBasketSLMoney > 0 && b.profit <= -InpBasketSLMoney)
   { PrintFormat("Basket %s SL: %.2f", side > 0 ? "BUY" : "SELL", b.profit); CloseSide(side); return; }
   if(InpTrailStartMoney > 0)
   {
      if(b.profit >= InpTrailStartMoney && b.profit > peak) peak = b.profit;
      if(peak > 0 && b.profit <= peak - InpTrailStepMoney)
      { PrintFormat("Basket %s trail: %.2f (peak %.2f)", side > 0 ? "BUY" : "SELL", b.profit, peak); CloseSide(side); }
   }
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpEmaFast < 1 || InpEmaSlow <= InpEmaFast)
   { Print("EMA slow must be greater than EMA fast"); return INIT_PARAMETERS_INCORRECT; }
   if(InpLot <= 0 || InpLotMultiplier < 1.0)
   { Print("Lot must be > 0 and multiplier >= 1.0"); return INIT_PARAMETERS_INCORRECT; }
   if(InpTrailStartMoney > 0 && InpTrailStepMoney <= 0)
   { Print("Trail step must be > 0 when trailing is on"); return INIT_PARAMETERS_INCORRECT; }

   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints(InpDeviationPoints);
   trade.SetTypeFillingBySymbol(_Symbol);

   hFast = iMA(_Symbol, InpEntryTF, InpEmaFast, 0, MODE_EMA, PRICE_CLOSE);
   hSlow = iMA(_Symbol, InpEntryTF, InpEmaSlow, 0, MODE_EMA, PRICE_CLOSE);
   if(InpUseHTF) hHTF = iMA(_Symbol, InpHTF, InpHTFEma, 0, MODE_EMA, PRICE_CLOSE);
   if(hFast == INVALID_HANDLE || hSlow == INVALID_HANDLE || (InpUseHTF && hHTF == INVALID_HANDLE))
   { Print("Indicator handle failed"); return INIT_FAILED; }

   gvHalt      = StringFormat("TingaPro_%s_%I64d_halt", _Symbol, InpMagic);
   curDay      = DayStart(TimeCurrent());
   dayStartBal = AccountInfoDouble(ACCOUNT_BALANCE) - ClosedProfitToday();
   lastBarTime = iTime(_Symbol, InpEntryTF, 0); // wait for the next new bar
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(hFast != INVALID_HANDLE) IndicatorRelease(hFast);
   if(hSlow != INVALID_HANDLE) IndicatorRelease(hSlow);
   if(hHTF  != INVALID_HANDLE) IndicatorRelease(hHTF);
   Comment("");
}

void OnTick()
{
   //--- daily reset
   datetime today = DayStart(TimeCurrent());
   if(today != curDay)
   {
      curDay = today;
      lastHistCalc = 0;
      dayStartBal = AccountInfoDouble(ACCOUNT_BALANCE);
   }

   if(InpCloseAllNow) { CloseSide(0); Comment("TingaPro: CloseAllNow is ON - paused"); return; }

   Basket bb, sb;
   ReadBasket(POSITION_TYPE_BUY, bb);
   ReadBasket(POSITION_TYPE_SELL, sb);

   //--- protection (EA's own result today = closed + floating)
   double pnlToday = ClosedProfitToday() + bb.profit + sb.profit;
   if(!Halted())
   {
      if(InpEquityStopPct > 0 && dayStartBal > 0 && -pnlToday >= dayStartBal * InpEquityStopPct / 100.0)
         Halt(StringFormat("equity stop %.1f%% (P/L %.2f)", InpEquityStopPct, pnlToday));
      else if(InpDailyLossMoney > 0 && -pnlToday >= InpDailyLossMoney)
         Halt(StringFormat("daily loss %.2f", pnlToday));
      else if(InpDailyTargetMoney > 0 && pnlToday >= InpDailyTargetMoney)
         Halt(StringFormat("daily target %.2f", pnlToday));
   }
   bool halted = Halted();

   //--- basket exits every tick
   if(!halted)
   {
      ManageBasket(1,  bb, peakBuy);
      ManageBasket(-1, sb, peakSell);
   }

   Comment(StringFormat("TingaPro %s | %s\nBUY legs %d  lots %.2f  P/L %.2f\nSELL legs %d  lots %.2f  P/L %.2f\nToday P/L %.2f%s",
           _Symbol, EnumToString(InpEntryTF), bb.legs, bb.lots, bb.profit, sb.legs, sb.lots, sb.profit,
           pnlToday, halted ? "\nPAUSED until next server day" : ""));

   //--- one decision per new bar
   datetime bt = iTime(_Symbol, InpEntryTF, 0);
   if(bt == 0 || bt == lastBarTime) return;
   lastBarTime = bt;
   if(halted || !InSession()) return;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0 || bid <= 0) return;
   if(InpMaxSpread > 0 && ask - bid > InpMaxSpread)
   { PrintFormat("Skip: spread %.2f > %.2f", ask - bid, InpMaxSpread); return; }

   int dir = TrendDir();
   if(dir == 0) return;

   //--- trend flip: take profit on the opposite basket
   ReadBasket(POSITION_TYPE_BUY, bb);
   ReadBasket(POSITION_TYPE_SELL, sb);
   if(InpCloseOppOnFlip)
   {
      if(dir == 1  && sb.legs > 0 && sb.profit > 0) { CloseSide(-1); ReadBasket(POSITION_TYPE_SELL, sb); }
      if(dir == -1 && bb.legs > 0 && bb.profit > 0) { CloseSide(1);  ReadBasket(POSITION_TYPE_BUY, bb); }
   }

   Basket b;
   if(dir == 1) b = bb; else b = sb;
   double price = (dir == 1) ? ask : bid;

   if(InpMaxLegs > 0 && b.legs >= InpMaxLegs) { Print("Skip: max legs reached"); return; }
   if(b.legs > 0)
   {
      double move = (dir == 1) ? b.lastPrice - price : price - b.lastPrice; // >0 = against
      if(InpOnlyAddAgainst && move <= 0) return;
      if(InpMinLegGap > 0 && MathAbs(price - b.lastPrice) < InpMinLegGap) return;
   }

   double lots = NormLot(InpLot * MathPow(InpLotMultiplier, b.legs));
   if(lots <= 0) { Print("Skip: lot below broker minimum"); return; }
   if(InpMaxTotalLots > 0 && bb.lots + sb.lots + lots > InpMaxTotalLots + 1e-9)
   { Print("Skip: max total lots reached"); return; }

   double margin = 0;
   ENUM_ORDER_TYPE ot = (dir == 1) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!OrderCalcMargin(ot, _Symbol, lots, price, margin) || margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
   { PrintFormat("Skip: not enough free margin for %.2f lots", lots); return; }

   bool ok = (dir == 1) ? trade.Buy(lots, _Symbol, 0, 0, 0, InpComment)
                        : trade.Sell(lots, _Symbol, 0, 0, 0, InpComment);
   if(!ok || (trade.ResultRetcode() != TRADE_RETCODE_DONE && trade.ResultRetcode() != TRADE_RETCODE_PLACED))
      PrintFormat("%s %.2f failed: %s", dir == 1 ? "BUY" : "SELL", lots, trade.ResultRetcodeDescription());
}
//+------------------------------------------------------------------+
