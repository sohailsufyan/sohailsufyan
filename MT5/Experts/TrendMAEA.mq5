//+------------------------------------------------------------------+
//|                                                    TrendMAEA.mq5 |
//|       Moving Average breakout EA (Once / Non-Stop) + top-ups      |
//+------------------------------------------------------------------+
#property copyright "sohailsufyan"
#property version   "1.00"
#property description "MA breakout with candle-close confirmation. Once / Non-Stop modes, optional top-ups (DCA),"
#property description "close at floating loss $. All distances are price moves ($) - easy on XAUUSD and BTCUSD."

/*
 ENTRY (closed candles only - no reaction to mid-candle spikes)
   ONCE     : BUY when the last closed candle crossed the MA from below and closed above it
              (prev close <= MA, last close > MA). SELL is the mirror. After a trade it waits
              for a breakout in the OPPOSITE direction before trading again.
   NON-STOP : at every candle close, close above MA -> BUY, close below MA -> SELL.

 RISK
   Fixed lot. Per-trade SL / TP as a price distance in $ (0 = off).
   Hedging NO  : only one direction at a time (opposite signal is skipped unless
                 Close on opposite closes the old side first).
   Close on opposite : opposite signal closes every trade of the other side.
   Top-ups (DCA) : when price moves InpTopUpDistance against the LAST trade of a side, a new
                   trade is added with lot x InpTopUpMultiplier^n. Max legs input.
   Close at floating loss $ : if all EA trades together lose this much, close everything.
                   REQUIRED when top-ups are on without SL (EA refuses to start otherwise).
   Basket profit $ : optional - close a side when its total profit reaches this amount.

 DISTANCE EXAMPLES ($ price move)
   XAUUSD: 5.0 = gold moves $5       BTCUSD: 400.0 = BTC moves $400

 No profit is guaranteed. Backtest ("Every tick based on real ticks") and demo first.
*/

#include <Trade/Trade.mqh>
CTrade trade;

enum ENUM_TRIGGER_MODE { MODE_ONCE = 0,     // Once (fresh breakout only)
                         MODE_NONSTOP = 1   // Non-Stop (every candle close)
                       };

//=== INPUTS =========================================================
input group "Entry"
input ENUM_TIMEFRAMES    InpTF        = PERIOD_H1;   // Signal timeframe
input ENUM_MA_METHOD     InpMAType    = MODE_EMA;    // MA type
input int                InpMAPeriod  = 50;          // MA period
input ENUM_TRIGGER_MODE  InpTrigger   = MODE_ONCE;   // MA trigger
input bool               InpAllowBuy  = true;        // Allow buys
input bool               InpAllowSell = true;        // Allow sells

input group "Risk Management"
input bool   InpAllowHedging    = false;  // Allow buy and sell at the same time
input double InpLot             = 0.01;   // Lot size (fixed)
input double InpTPDistance      = 0.0;    // Take profit distance ($ price move, 0 = off)
input double InpSLDistance      = 0.0;    // Stop loss distance ($ price move, 0 = off)
input bool   InpCloseOnOpposite = true;   // Close trades on opposite signal
input double InpMaxSpread       = 0.0;    // Max spread for new trades ($, 0 = off)

input group "Top-ups (DCA)"
input bool   InpUseTopUps       = false;  // Use top-ups
input double InpTopUpMultiplier = 1.0;    // Lot multiplier per top-up (1.0 = same lot)
input double InpTopUpDistance   = 5.0;    // Distance vs last trade ($ price move)
input int    InpMaxTopUps       = 10;     // Max top-ups per side (0 = unlimited)

input group "Basket"
input double InpCloseAtLossUSD  = 200.0;  // Close ALL at floating loss $ (0 = off)
input double InpBasketProfitUSD = 0.0;    // Close a side at total profit $ (0 = off)

input group "Alerts & Magic"
input bool   InpAlerts        = true;     // Pop-up alerts
input bool   InpNotifications = false;    // Push notifications
input bool   InpEmails        = false;    // Emails
input bool   InpScreenshots   = false;    // Save chart screenshot on events
input ulong  InpMagic         = 100001;   // Trade magic
input int    InpDeviationPts  = 30;       // Max slippage (points)

input group "Panel"
input bool   InpShowPanel     = true;     // Display info

//=== GLOBALS ========================================================
int      g_hMA = INVALID_HANDLE;
datetime g_lastBar = 0;
int      g_lastDir = 0;        // ONCE mode: direction of the last breakout traded
string   g_lastSignal = "none";

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpLot <= 0.0)                     return Fail("Lot size must be > 0");
   if(InpMAPeriod < 2)                   return Fail("MA period must be >= 2");
   if(InpTPDistance < 0.0 || InpSLDistance < 0.0) return Fail("TP/SL distance must be >= 0");
   if(InpUseTopUps && (InpTopUpDistance <= 0.0 || InpTopUpMultiplier < 1.0))
      return Fail("Top-ups need distance > 0 and multiplier >= 1.0");
   if(InpUseTopUps && InpSLDistance <= 0.0 && InpCloseAtLossUSD <= 0.0)
      return Fail("Top-ups without SL need 'Close at floating loss $' > 0 (basket safety net)");
   if(InpCloseAtLossUSD < 0.0 || InpBasketProfitUSD < 0.0) return Fail("Basket values must be >= 0");
   if(!InpAllowBuy && !InpAllowSell)     return Fail("Enable buys or sells");

   g_hMA = iMA(_Symbol, InpTF, InpMAPeriod, 0, InpMAType, PRICE_CLOSE);
   if(g_hMA == INVALID_HANDLE) { Print("MA handle failed: ", GetLastError()); return INIT_FAILED; }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviationPts);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_lastDir = LastTradedDir();   // ONCE mode memory survives restarts
   return INIT_SUCCEEDED;
  }

int Fail(const string why) { Print("Init failed: ", why); return INIT_PARAMETERS_INCORRECT; }

void OnDeinit(const int reason)
  {
   if(g_hMA != INVALID_HANDLE) IndicatorRelease(g_hMA);
   Comment("");
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   //--- basket safety net and basket profit, every tick
   double plBuy = 0.0, plSell = 0.0;
   int    nBuy = 0, nSell = 0;
   SideStats(POSITION_TYPE_BUY,  nBuy,  plBuy);
   SideStats(POSITION_TYPE_SELL, nSell, plSell);

   if(InpCloseAtLossUSD > 0.0 && nBuy + nSell > 0 && plBuy + plSell <= -InpCloseAtLossUSD)
     {
      CloseSide(-1);
      Notify(StringFormat("Floating loss limit hit (-$%.2f): all trades closed", -(plBuy + plSell)));
      return;
     }
   if(InpBasketProfitUSD > 0.0)
     {
      if(nBuy > 0 && plBuy >= InpBasketProfitUSD)
        { CloseSide(POSITION_TYPE_BUY);  Notify(StringFormat("BUY basket closed in profit +$%.2f", plBuy));  return; }
      if(nSell > 0 && plSell >= InpBasketProfitUSD)
        { CloseSide(POSITION_TYPE_SELL); Notify(StringFormat("SELL basket closed in profit +$%.2f", plSell)); return; }
     }

   //--- top-ups, every tick
   if(InpUseTopUps)
     {
      CheckTopUp(POSITION_TYPE_BUY);
      CheckTopUp(POSITION_TYPE_SELL);
     }

   //--- signals on candle close
   datetime t = iTime(_Symbol, InpTF, 0);
   if(t != 0 && t != g_lastBar)
     {
      g_lastBar = t;
      CheckSignal();
     }

   if(InpShowPanel) ShowPanel();
  }

//+------------------------------------------------------------------+
void CheckSignal()
  {
   double ma[];
   ArraySetAsSeries(ma, true);
   if(CopyBuffer(g_hMA, 0, 1, 2, ma) != 2) return;
   double c1 = iClose(_Symbol, InpTF, 1), c2 = iClose(_Symbol, InpTF, 2);
   if(c1 <= 0.0 || c2 <= 0.0) return;

   int dir = 0;
   if(InpTrigger == MODE_ONCE)
     {
      if(c2 <= ma[1] && c1 > ma[0]) dir = 1;
      else if(c2 >= ma[1] && c1 < ma[0]) dir = -1;
      if(dir != 0 && dir == g_lastDir) return;          // wait for the opposite breakout
     }
   else
     {
      if(c1 > ma[0]) dir = 1;
      else if(c1 < ma[0]) dir = -1;
     }
   if(dir == 0) return;
   if(dir > 0 && !InpAllowBuy) return;
   if(dir < 0 && !InpAllowSell) return;

   long side = (dir > 0) ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
   long opp  = (dir > 0) ? POSITION_TYPE_SELL : POSITION_TYPE_BUY;

   if(InpCloseOnOpposite && CountSide(opp) > 0)
     {
      CloseSide(opp);
      Notify(StringFormat("%s signal: closed all %s trades", dir > 0 ? "BUY" : "SELL", dir > 0 ? "SELL" : "BUY"));
     }
   if(!InpAllowHedging && CountSide(opp) > 0) return;   // still holding the other side

   // with top-ups on, a side that is already open is managed by top-ups, not new signals
   if(InpUseTopUps && CountSide(side) > 0) return;

   if(OpenTrade(dir, InpLot, "TrendMA"))
     {
      g_lastDir = dir;
      g_lastSignal = StringFormat("%s %s @ %s", InpTrigger == MODE_ONCE ? "ONCE" : "NONSTOP",
                                  dir > 0 ? "BUY" : "SELL", TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES));
      Notify("New trade: " + g_lastSignal);
     }
  }

//+------------------------------------------------------------------+
void CheckTopUp(const long side)
  {
   int    legs = 0;
   double lastPrice = 0.0;
   long   lastMsc = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsMine() || PositionGetInteger(POSITION_TYPE) != side) continue;
      legs++;
      long msc = PositionGetInteger(POSITION_TIME_MSC);
      if(msc > lastMsc) { lastMsc = msc; lastPrice = PositionGetDouble(POSITION_PRICE_OPEN); }
     }
   if(legs == 0) return;
   if(InpMaxTopUps > 0 && legs - 1 >= InpMaxTopUps) return;

   MqlTick t;
   if(!SymbolInfoTick(_Symbol, t)) return;
   bool need = (side == POSITION_TYPE_BUY) ? (t.ask <= lastPrice - InpTopUpDistance)
                                           : (t.bid >= lastPrice + InpTopUpDistance);
   if(!need) return;

   double lots = InpLot * MathPow(InpTopUpMultiplier, legs);
   int dir = (side == POSITION_TYPE_BUY) ? 1 : -1;
   if(OpenTrade(dir, lots, StringFormat("TrendMA TopUp %d", legs)))
      Notify(StringFormat("Top-up %d opened: %s %.2f lots", legs, dir > 0 ? "BUY" : "SELL", NormalizeVol(lots)));
  }

//+------------------------------------------------------------------+
bool OpenTrade(const int dir, double lots, const string cmt)
  {
   MqlTick t;
   if(!SymbolInfoTick(_Symbol, t)) return false;
   if(InpMaxSpread > 0.0 && t.ask - t.bid > InpMaxSpread)
     { Print("Skip: spread ", DoubleToString(t.ask - t.bid, _Digits), " > ", InpMaxSpread); return false; }

   lots = NormalizeVol(lots);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(lots < vmin) lots = vmin;
   if(lots > vmax) lots = NormalizeVol(vmax);

   bool   buy   = dir > 0;
   double price = buy ? t.ask : t.bid;
   double minD  = StopsMinDist() + (t.ask - t.bid);
   double sl = 0.0, tp = 0.0;
   if(InpSLDistance > 0.0) { double d = MathMax(InpSLDistance, minD); sl = NormPrice(buy ? price - d : price + d); }
   if(InpTPDistance > 0.0) { double d = MathMax(InpTPDistance, minD); tp = NormPrice(buy ? price + d : price - d); }

   double margin = 0.0;
   ENUM_ORDER_TYPE type = buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!OrderCalcMargin(type, _Symbol, lots, price, margin) || margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     { Print("Skip: not enough free margin for ", DoubleToString(lots, 2), " lots"); return false; }

   bool ok = buy ? trade.Buy(lots, _Symbol, 0.0, sl, tp, cmt) : trade.Sell(lots, _Symbol, 0.0, sl, tp, cmt);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE_PARTIAL))
     { Print(cmt, " failed: ", rc, " ", trade.ResultRetcodeDescription()); return false; }
   return true;
  }

//+------------------------------------------------------------------+
//| Helpers                                                           |
//+------------------------------------------------------------------+
bool IsMine()
  {
   return PositionGetString(POSITION_SYMBOL) == _Symbol &&
          (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic;
  }

int CountSide(const long side)
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk != 0 && IsMine() && PositionGetInteger(POSITION_TYPE) == side) n++;
     }
   return n;
  }

void SideStats(const long side, int &n, double &pl)
  {
   n = 0; pl = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsMine() || PositionGetInteger(POSITION_TYPE) != side) continue;
      n++;
      pl += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
  }

// side: POSITION_TYPE_BUY / POSITION_TYPE_SELL, or -1 = all
void CloseSide(const long side)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsMine()) continue;
      if(side >= 0 && PositionGetInteger(POSITION_TYPE) != side) continue;
      if(!trade.PositionClose(tk, InpDeviationPts))
         Print("Close failed #", tk, ": ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
     }
  }

// Direction of the most recent entry deal by this EA (for ONCE mode after a restart)
int LastTradedDir()
  {
   if(!HistorySelect(TimeCurrent() - 90 * 86400, TimeCurrent() + 60)) return 0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      if((ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
      if(HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN) continue;
      return (HistoryDealGetInteger(d, DEAL_TYPE) == DEAL_TYPE_BUY) ? 1 : -1;
     }
   return 0;
  }

double NormalizeVol(const double v)
  {
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) step = 0.01;
   double r = MathFloor(v / step + 1e-9) * step;
   int d = (int)MathMax(0.0, MathCeil(-MathLog10(step)));
   return NormalizeDouble(r, d);
  }

double NormPrice(const double p)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts <= 0.0) ts = _Point;
   return NormalizeDouble(MathRound(p / ts) * ts, _Digits);
  }

double StopsMinDist()
  {
   long s = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long f = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return MathMax((double)s, (double)f) * _Point;
  }

void Notify(const string msg)
  {
   string full = "[" + _Symbol + " TrendMA] " + msg;
   Print(full);
   if(MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_OPTIMIZATION)) return;
   if(InpAlerts) Alert(full);
   if(InpNotifications) SendNotification(full);
   if(InpEmails) SendMail("TrendMA EA - " + _Symbol, full);
   if(InpScreenshots)
     {
      string f = StringFormat("TrendMA_%s_%s.png", _Symbol, TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES));
      StringReplace(f, ":", "-");
      StringReplace(f, " ", "_");
      ChartScreenShot(0, f, 1280, 720);
     }
  }

//+------------------------------------------------------------------+
void ShowPanel()
  {
   if(MQLInfoInteger(MQL_OPTIMIZATION)) return;
   int nB, nS; double pB, pS;
   SideStats(POSITION_TYPE_BUY, nB, pB);
   SideStats(POSITION_TYPE_SELL, nS, pS);
   double ma[];
   ArraySetAsSeries(ma, true);
   string maTxt = (CopyBuffer(g_hMA, 0, 1, 1, ma) == 1) ? DoubleToString(ma[0], _Digits) : "-";

   string s = "==== TrendMAEA v1.00 ====\n";
   s += StringFormat("%s | %s %s(%d) = %s | Mode: %s\n", _Symbol, StringSubstr(EnumToString(InpTF), 7),
                     StringSubstr(EnumToString(InpMAType), 5), InpMAPeriod, maTxt,
                     InpTrigger == MODE_ONCE ? "ONCE" : "NON-STOP");
   s += StringFormat("Lot %.2f | SL %s | TP %s | Top-ups %s\n", InpLot,
                     InpSLDistance > 0 ? DoubleToString(InpSLDistance, 2) : "off",
                     InpTPDistance > 0 ? DoubleToString(InpTPDistance, 2) : "off",
                     InpUseTopUps ? StringFormat("ON (%.2f, x%.2f)", InpTopUpDistance, InpTopUpMultiplier) : "off");
   s += StringFormat("BUY: %d trades P/L $%.2f | SELL: %d trades P/L $%.2f\n", nB, pB, nS, pS);
   s += StringFormat("Total P/L $%.2f | Loss limit %s\n", pB + pS,
                     InpCloseAtLossUSD > 0 ? "-$" + DoubleToString(InpCloseAtLossUSD, 2) : "off");
   s += "Last signal: " + g_lastSignal;
   Comment(s);
  }
//+------------------------------------------------------------------+
