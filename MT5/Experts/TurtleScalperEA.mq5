//+------------------------------------------------------------------+
//|                                               TurtleScalperEA.mq5 |
//|        Donchian Channel breakout scalper - XAUUSD / BTCUSD        |
//+------------------------------------------------------------------+
#property copyright "sohailsufyan"
#property version   "1.00"
#property description "Donchian breakout scalper. SL/TP/trailing in % of price - same inputs work on gold and BTC."

/*
 WHAT IT DOES
 ------------
 Donchian Channel on InpDCTF: upper = highest high, lower = lowest low of the last
 InpDCPeriod CLOSED bars (the forming bar is never included, so the channel does
 not repaint).
   BUY  when Ask breaks above the upper band
   SELL when Bid breaks below the lower band
 How often it checks is set by InpTrigger (every tick / every new M1 bar / every new
 Donchian-TF bar). One trade per direction per Donchian bar, and by default only one
 open position at a time.

 EXITS (all % of the open price, so they scale with price - gold and BTC alike)
   SL  = InpSLPct  (always set - every trade has a stop loss)
   TP  = InpTPPct  (0 = no TP, let the trailing stop exit)
   Trailing: once profit >= InpTSLTriggerPct, SL follows price at InpTSLPct distance,
             moved only when it improves by >= InpTSLStepPct.
   Optional: close on opposite signal.

 LOT
   VM_LOTS  : InpVolume = fixed lots
   VM_MONEY : InpVolume = money risked per trade at the SL distance
              (skipped if that is below the broker minimum lot)

 FILTERS / PROTECTION
   Max spread (% of price), SL must be >= InpMinSLSpreadX x spread (tight-scalp sanity),
   session hours (server time), Friday cut-off, max trades per day,
   max daily loss % (stops new trades for the day), close-all switch.

 NOTES
   Tight trailing stops are sensitive to spread and slippage: live results will be
   worse than an idealised backtest. Test with "Every tick based on real ticks".
   Example scale: 0.10% = ~$4 on gold at $4,000, ~$90 on BTC at $90,000.
   No martingale, no grid, no DCA, no hedging. No profit is guaranteed.
*/

#include <Trade/Trade.mqh>
CTrade trade;

enum ENUM_VOLUME_MODE { VM_LOTS = 0,   // Fixed lots
                        VM_MONEY = 1   // Money risked per trade
                      };
enum ENUM_SIGNAL_TRIGGER { TRIG_TICK = 0,     // Every tick
                           TRIG_M1 = 1,       // Every new M1 bar
                           TRIG_DC_BARS = 2   // Every new Donchian-TF bar
                         };

//=== INPUTS =========================================================
input group "Trade Settings"
input ENUM_VOLUME_MODE InpVolumeMode = VM_LOTS; // Volume mode
input double InpVolume        = 0.01;   // Lots (VM_LOTS) or money risked (VM_MONEY)
input double InpTPPct         = 0.0;    // TP % of open price (0 = no TP)
input double InpSLPct         = 0.20;   // SL % of open price
input double InpTSLTriggerPct = 0.05;   // Trailing starts at this profit % (0 = no trailing)
input double InpTSLPct        = 0.03;   // Trailing distance % of price
input double InpTSLStepPct    = 0.01;   // Move SL only if it improves by this %
input bool   InpCloseOpposite = true;   // Close position on opposite breakout

input group "Signal Settings"
input ENUM_SIGNAL_TRIGGER InpTrigger = TRIG_M1;  // When to check for signals
input ENUM_TIMEFRAMES     InpDCTF    = PERIOD_M5; // Donchian Channel timeframe
input int    InpDCPeriod      = 20;     // Donchian Channel period (bars)
input bool   InpAllowBuy      = true;   // Allow buys
input bool   InpAllowSell     = true;   // Allow sells
input bool   InpOnePosition   = true;   // Only one open position at a time

input group "Filters"
input double InpMaxSpreadPct  = 0.03;   // Max spread, % of price (gold ~0.01, BTC ~0.02 typical)
input double InpMinSLSpreadX  = 3.0;    // SL must be >= this x current spread
input bool   InpUseSession    = false;  // Trade only inside session hours
input int    InpSessionStart  = 8;      // Session start hour (server time)
input int    InpSessionEnd    = 22;     // Session end hour (server time, exclusive)
input int    InpFridayStopHour= 20;     // No new trades Friday from this hour (-1 = off)

input group "Protection"
input int    InpMaxTradesDay  = 30;     // Max new trades per day (0 = off)
input double InpMaxDailyLossPct = 3.0;  // Max daily loss % -> no new trades today (0 = off)
input bool   InpCloseAllNow   = false;  // Close all EA trades now and stop

input group "More Settings"
input ulong  InpMagic         = 880101;            // Magic number
input string InpComment       = "TurtleScalper";   // Order comment
input int    InpDeviationPts  = 30;                // Max slippage (points)
input bool   InpSendLogs      = true;              // Extra log output
input bool   InpShowPanel     = true;              // Show chart panel

//=== GLOBALS ========================================================
datetime g_lastCheckBar = 0;
datetime g_lastBuyBar   = 0;    // Donchian bar on which the last buy was opened
datetime g_lastSellBar  = 0;
datetime g_dayStart     = 0;
double   g_dayStartEq   = 0.0;
bool     g_dayHalted    = false;
double   g_dcUpper = 0.0, g_dcLower = 0.0;
string   g_status = "";

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpVolume <= 0.0)                       return Fail("InpVolume must be > 0");
   if(InpSLPct <= 0.0)                        return Fail("InpSLPct must be > 0 (every trade has a stop loss)");
   if(InpTPPct < 0.0)                         return Fail("InpTPPct must be >= 0");
   if(InpTSLTriggerPct < 0.0 || InpTSLPct <= 0.0 || InpTSLStepPct < 0.0)
                                              return Fail("Invalid trailing settings");
   if(InpDCPeriod < 2)                        return Fail("InpDCPeriod must be >= 2");
   if(InpMaxSpreadPct <= 0.0)                 return Fail("InpMaxSpreadPct must be > 0");
   if(InpSessionStart < 0 || InpSessionStart > 23 || InpSessionEnd < 1 || InpSessionEnd > 24)
                                              return Fail("Session hours out of range");
   if(InpFridayStopHour > 23)                 return Fail("InpFridayStopHour must be <= 23");
   if(!InpAllowBuy && !InpAllowSell)          return Fail("Enable buys or sells");

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviationPts);
   trade.SetTypeFillingBySymbol(_Symbol);

   ResetDay();
   Log(StringFormat("Started on %s | DC %s/%d | SL %.3f%% TP %.3f%% TSL %.3f%%/%.3f%%",
                    _Symbol, EnumToString(InpDCTF), InpDCPeriod, InpSLPct, InpTPPct, InpTSLTriggerPct, InpTSLPct));
   return INIT_SUCCEEDED;
  }

int Fail(const string why) { Print("Init failed: ", why); return INIT_PARAMETERS_INCORRECT; }

//+------------------------------------------------------------------+
void OnDeinit(const int reason) { Comment(""); }

//+------------------------------------------------------------------+
void OnTick()
  {
   datetime now = TimeCurrent();
   if(now - now % 86400 != g_dayStart) ResetDay();

   if(InpCloseAllNow)
     {
      CloseAll(0, "close-all switch");
      if(InpShowPanel) Comment("TurtleScalperEA: CLOSE-ALL switch ON - not trading");
      return;
     }

   //--- daily loss guard
   if(InpMaxDailyLossPct > 0.0 && !g_dayHalted && g_dayStartEq > 0.0)
     {
      double dd = (g_dayStartEq - AccountInfoDouble(ACCOUNT_EQUITY)) / g_dayStartEq * 100.0;
      if(dd >= InpMaxDailyLossPct)
        {
         g_dayHalted = true;
         Print("Max daily loss ", DoubleToString(dd, 2), "% reached - no new trades today");
        }
     }

   //--- trailing every tick
   ManageTrailing();

   //--- signals at the chosen frequency
   if(ShouldCheck())
      CheckSignals();

   if(InpShowPanel) ShowPanel();
  }

//+------------------------------------------------------------------+
void ResetDay()
  {
   datetime now = TimeCurrent();
   g_dayStart   = now - now % 86400;
   g_dayStartEq = AccountInfoDouble(ACCOUNT_EQUITY);
   g_dayHalted  = false;
  }

//+------------------------------------------------------------------+
bool ShouldCheck()
  {
   if(InpTrigger == TRIG_TICK) return true;
   ENUM_TIMEFRAMES tf = (InpTrigger == TRIG_M1) ? PERIOD_M1 : InpDCTF;
   datetime t = iTime(_Symbol, tf, 0);
   if(t == 0 || t == g_lastCheckBar) return false;
   g_lastCheckBar = t;
   return true;
  }

//+------------------------------------------------------------------+
//| Donchian channel of the last InpDCPeriod CLOSED bars              |
//+------------------------------------------------------------------+
bool CalcChannel()
  {
   double hi[], lo[];
   if(CopyHigh(_Symbol, InpDCTF, 1, InpDCPeriod, hi) != InpDCPeriod) return false;
   if(CopyLow(_Symbol, InpDCTF, 1, InpDCPeriod, lo)  != InpDCPeriod) return false;
   g_dcUpper = hi[ArrayMaximum(hi)];
   g_dcLower = lo[ArrayMinimum(lo)];
   return g_dcUpper > g_dcLower;
  }

//+------------------------------------------------------------------+
void CheckSignals()
  {
   if(!CalcChannel()) return;

   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;

   bool buySig  = InpAllowBuy  && tk.ask > g_dcUpper;
   bool sellSig = InpAllowSell && tk.bid < g_dcLower;
   if(!buySig && !sellSig) { g_status = "Waiting for breakout"; return; }

   //--- opposite-signal exit
   if(InpCloseOpposite)
     {
      if(buySig  && CountPositions(POSITION_TYPE_SELL) > 0) CloseAll(-1, "opposite breakout (buy)");
      if(sellSig && CountPositions(POSITION_TYPE_BUY)  > 0) CloseAll(1,  "opposite breakout (sell)");
     }

   if(!EntryAllowed(tk)) return;

   datetime dcBar = iTime(_Symbol, InpDCTF, 0);
   if(buySig && g_lastBuyBar != dcBar && CountPositions(POSITION_TYPE_BUY) == 0)
     {
      if(InpOnePosition && CountPositions(-1) > 0) return;
      if(Open(ORDER_TYPE_BUY, tk)) g_lastBuyBar = dcBar;
     }
   else if(sellSig && g_lastSellBar != dcBar && CountPositions(POSITION_TYPE_SELL) == 0)
     {
      if(InpOnePosition && CountPositions(-1) > 0) return;
      if(Open(ORDER_TYPE_SELL, tk)) g_lastSellBar = dcBar;
     }
  }

//+------------------------------------------------------------------+
bool EntryAllowed(const MqlTick &tk)
  {
   if(g_dayHalted) { g_status = "Daily loss limit - halted today"; return false; }

   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   if(InpUseSession)
     {
      bool in = (InpSessionStart < InpSessionEnd)
                ? (dt.hour >= InpSessionStart && dt.hour < InpSessionEnd)
                : (dt.hour >= InpSessionStart || dt.hour < InpSessionEnd);   // overnight session
      if(!in) { g_status = "Outside session"; return false; }
     }
   if(InpFridayStopHour >= 0 && dt.day_of_week == 5 && dt.hour >= InpFridayStopHour)
     { g_status = "Friday cut-off"; return false; }

   if(InpMaxTradesDay > 0 && TradesToday() >= InpMaxTradesDay)
     { g_status = "Max trades today reached"; return false; }

   double mid = (tk.ask + tk.bid) / 2.0;
   double spread = tk.ask - tk.bid;
   if(mid <= 0.0) return false;
   if(spread / mid * 100.0 > InpMaxSpreadPct)
     {
      g_status = StringFormat("Spread %.3f%% too wide", spread / mid * 100.0);
      Log(g_status);
      return false;
     }
   double slDist = mid * InpSLPct / 100.0;
   if(InpMinSLSpreadX > 0.0 && slDist < spread * InpMinSLSpreadX)
     {
      g_status = "SL too tight for current spread";
      Log(StringFormat("Skip: SL distance %.2f < %.1f x spread %.2f", slDist, InpMinSLSpreadX, spread));
      return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
bool Open(const ENUM_ORDER_TYPE type, const MqlTick &tk)
  {
   bool   isBuy = (type == ORDER_TYPE_BUY);
   double price = isBuy ? tk.ask : tk.bid;
   double minD  = StopsMinDist() + (tk.ask - tk.bid);

   double slDist = MathMax(price * InpSLPct / 100.0, minD);
   double tpDist = (InpTPPct > 0.0) ? MathMax(price * InpTPPct / 100.0, minD) : 0.0;
   double sl = NormPrice(isBuy ? price - slDist : price + slDist);
   double tp = (tpDist > 0.0) ? NormPrice(isBuy ? price + tpDist : price - tpDist) : 0.0;

   double lots = CalcLots(slDist);
   if(lots <= 0.0) return false;

   double margin = 0.0;
   if(!OrderCalcMargin(type, _Symbol, lots, price, margin) || margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     { Log("Skip: not enough free margin"); return false; }

   bool ok = isBuy ? trade.Buy(lots, _Symbol, 0.0, sl, tp, InpComment)
                   : trade.Sell(lots, _Symbol, 0.0, sl, tp, InpComment);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE_PARTIAL))
     {
      Print(isBuy ? "Buy" : "Sell", " failed: ", rc, " ", trade.ResultRetcodeDescription());
      return false;
     }
   g_status = StringFormat("%s %.2f @ %s  SL %s  TP %s  (DC %s / %s)", isBuy ? "BUY" : "SELL", lots,
                           DoubleToString(price, _Digits), DoubleToString(sl, _Digits),
                           tp > 0.0 ? DoubleToString(tp, _Digits) : "-",
                           DoubleToString(g_dcUpper, _Digits), DoubleToString(g_dcLower, _Digits));
   Print(g_status);
   return true;
  }

//+------------------------------------------------------------------+
double CalcLots(const double slDist)
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lots;

   if(InpVolumeMode == VM_LOTS)
      lots = InpVolume;
   else
     {
      double ts = TickSize();
      double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
      if(tv <= 0.0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      if(ts <= 0.0 || tv <= 0.0 || slDist <= 0.0) { Print("Cannot size lot: tick data missing"); return 0.0; }
      double raw = InpVolume / (slDist / ts * tv);
      lots = NormalizeVol(raw);
      if(lots < vmin)
        {
         Log(StringFormat("Skip: risk lot %.4f below broker min %.2f (raise Volume)", raw, vmin));
         return 0.0;
        }
     }
   lots = NormalizeVol(lots);
   if(lots < vmin) lots = vmin;
   if(lots > vmax) lots = NormalizeVol(vmax);
   return lots;
  }

//+------------------------------------------------------------------+
//| Trailing stop in % of price                                       |
//+------------------------------------------------------------------+
void ManageTrailing()
  {
   if(InpTSLTriggerPct <= 0.0) return;
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   double stopMin = StopsMinDist();
   double freeze  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsMine()) continue;

      double open  = PositionGetDouble(POSITION_PRICE_OPEN);
      double curSL = PositionGetDouble(POSITION_SL);
      double curTP = PositionGetDouble(POSITION_TP);
      double step  = open * InpTSLStepPct / 100.0;
      double dist  = open * InpTSLPct / 100.0;
      double trig  = open * InpTSLTriggerPct / 100.0;
      double newSL;

      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
        {
         if(tk.bid - open < trig) continue;
         newSL = NormPrice(tk.bid - dist);
         if(curSL > 0.0 && newSL < curSL + MathMax(step, TickSize())) continue;
         if(tk.bid - newSL < stopMin) continue;
         if(curSL > 0.0 && tk.bid - curSL <= freeze) continue;
        }
      else
        {
         if(open - tk.ask < trig) continue;
         newSL = NormPrice(tk.ask + dist);
         if(curSL > 0.0 && newSL > curSL - MathMax(step, TickSize())) continue;
         if(newSL - tk.ask < stopMin) continue;
         if(curSL > 0.0 && curSL - tk.ask <= freeze) continue;
        }

      if(trade.PositionModify(ticket, newSL, curTP))
         Log(StringFormat("Trail #%I64u SL -> %s", ticket, DoubleToString(newSL, _Digits)));
      else
         Print("Trail failed #", ticket, ": ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
     }
  }

//+------------------------------------------------------------------+
//| Helpers                                                           |
//+------------------------------------------------------------------+
bool IsMine()
  {
   return PositionGetString(POSITION_SYMBOL) == _Symbol &&
          (ulong)PositionGetInteger(POSITION_MAGIC) == InpMagic;
  }

// type: POSITION_TYPE_BUY / POSITION_TYPE_SELL, or -1 for both
int CountPositions(const int type)
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsMine()) continue;
      if(type >= 0 && PositionGetInteger(POSITION_TYPE) != type) continue;
      n++;
     }
   return n;
  }

// dir: 1 = close buys, -1 = close sells, 0 = close all
void CloseAll(const int dir, const string why)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsMine()) continue;
      long t = PositionGetInteger(POSITION_TYPE);
      if(dir == 1 && t != POSITION_TYPE_BUY) continue;
      if(dir == -1 && t != POSITION_TYPE_SELL) continue;
      if(trade.PositionClose(ticket, InpDeviationPts))
         Print("Closed #", ticket, " (", why, ")");
      else
         Print("Close failed #", ticket, ": ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
     }
  }

int TradesToday()
  {
   if(!HistorySelect(g_dayStart, TimeCurrent() + 60)) return 0;
   int n = 0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      if((ulong)HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
      if(HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN) n++;
     }
   return n;
  }

double NormalizeVol(const double v)
  {
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) step = 0.01;
   double r = MathFloor(v / step + 1e-9) * step;
   int d = (int)MathMax(0.0, MathCeil(-MathLog10(step)));
   return NormalizeDouble(r, d);
  }

double TickSize()
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   return (ts > 0.0) ? ts : _Point;
  }

double NormPrice(const double p)
  {
   double ts = TickSize();
   return NormalizeDouble(MathRound(p / ts) * ts, _Digits);
  }

double StopsMinDist()
  {
   long s = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long f = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return MathMax((double)s, (double)f) * _Point;
  }

void Log(const string msg)
  {
   if(!InpSendLogs) return;
   static string last = "";
   static datetime lastT = 0;
   if(msg == last && TimeCurrent() - lastT < 60) return;   // no spam
   last = msg; lastT = TimeCurrent();
   Print(msg);
  }

//+------------------------------------------------------------------+
void ShowPanel()
  {
   if(MQLInfoInteger(MQL_OPTIMIZATION)) return;
   double pl = 0.0, lots = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsMine()) continue;
      pl   += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      lots += PositionGetDouble(POSITION_VOLUME);
     }
   double mid = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) + SymbolInfoDouble(_Symbol, SYMBOL_BID)) / 2.0;
   string s = "==== TurtleScalperEA v1.00 ====\n";
   s += StringFormat("%s | DC %s(%d)  Upper %s  Lower %s\n", _Symbol, StringSubstr(EnumToString(InpDCTF), 7),
                     InpDCPeriod, DoubleToString(g_dcUpper, _Digits), DoubleToString(g_dcLower, _Digits));
   s += StringFormat("SL %.3f%% (~%.2f)  TP %s  TSL %.3f%% after %.3f%%\n", InpSLPct, mid * InpSLPct / 100.0,
                     InpTPPct > 0.0 ? DoubleToString(InpTPPct, 3) + "%" : "off", InpTSLPct, InpTSLTriggerPct);
   s += StringFormat("Open: B %d  S %d | Lots %.2f | P/L $%.2f\n",
                     CountPositions(POSITION_TYPE_BUY), CountPositions(POSITION_TYPE_SELL), lots, pl);
   s += StringFormat("Trades today: %d%s\n", TradesToday(), g_dayHalted ? "  | HALTED (daily loss)" : "");
   s += "Status: " + g_status;
   Comment(s);
  }
//+------------------------------------------------------------------+
