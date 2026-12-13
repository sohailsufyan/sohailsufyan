//+------------------------------------------------------------------+
//|                                         GoldSessionORBM1EA.mq5   |
//|  XAUUSD M1 scalping: untested session liquidity + 8:00 AM EST    |
//|  opening range (educational / Strategy Tester use)               |
//+------------------------------------------------------------------+
//  WHAT IT DOES (attach to XAUUSD M1)
//   Levels (all times are SERVER time - set the hour inputs for your broker;
//   defaults fit a GMT+2 / GMT+3 (summer) server such as Vantage, where
//   8:00 AM New York = 15:00 server all year):
//    - Asia, London and New York session High and Low of each finished
//      session, kept for InpLevelDays days while UNTESTED.
//    - Today's 8:00-8:15 AM EST opening range (High, Low, 50% midpoint).
//   A level is mitigated (dropped) when an M5 candle BODY closes through it
//   by at least InpDecisivePts points, or once a trade used it.
//   Setups (OR logic, checked at every new M1 bar, market order at once,
//   comment "M1_Gold_Session_ORB"):
//    A  Long : an untested session LOW was tapped / swept (M1 low within
//              InpTapTolPts of it or below) during the last InpSweepBars M1
//              bars, no M1 close and no closed-M5 close below it, and the
//              last M1 candle closed back above it as a bullish candle.
//    B  Short: mirror on an untested session HIGH.
//    C  ORB  : after 8:15 an M1 close outside the box = breakout. A later
//              M1 candle retests the box edge or the 50% midpoint and closes
//              back outside the box as a rejection candle (wick towards the
//              box >= InpRejectWickPct of its range) -> trade in the
//              breakout direction. One ORB trade per direction per day.
//  RISK / EXITS
//   SL beyond the swept level / retest low-high by InpSLBufferPts points
//   (100-200 recommended for gold). TP = InpRR x risk (default 3R), or the
//   nearest opposing untested session level when InpTPAtLevel is on and that
//   level is between 1.5R and InpRR x R away.
//   At 1R: SL to entry + InpBEBufferPts (commission buffer). From 2R the SL
//   steps up behind price: locked profit = (whole R reached - 1) x R, so the
//   stop trails toward the opposing level / TP.
//  PROTECTION (on by default): max open positions, max spread, daily loss %,
//   equity stop %, close-all switch, free-margin check.
//  NEVER: martingale, grid, averaging, hedging. Nothing here guarantees
//   profit. Backtest with "Every tick based on real ticks" and use demo first.
//+------------------------------------------------------------------+
#property copyright "Educational EA"
#property version   "1.00"
#property description "XAUUSD M1: untested Asia/London/NY session levels + 8:00-8:15 AM EST opening range break & retest."

#include <Trade/Trade.mqh>

enum ENUM_LOT_MODE
  {
   LOT_RISK_PERCENT = 0,   // Risk % of balance
   LOT_FIXED        = 1    // Fixed lots
  };

input group "Sessions (server hours)"
input int    InpAsiaStart     = 1;     // Asia start hour
input int    InpAsiaEnd       = 9;     // Asia end hour
input int    InpLondonStart   = 9;     // London start hour
input int    InpLondonEnd     = 15;    // London end hour
input int    InpNYStart       = 15;    // New York start hour
input int    InpNYEnd         = 23;    // New York end hour
input int    InpORBHour       = 15;    // 8:00 AM EST in server time (hour)
input int    InpORBMinute     = 0;     // 8:00 AM EST in server time (minute)
input int    InpORBMinutes    = 15;    // Opening range length (minutes)
input int    InpORBValidHours = 4;     // Hours after the box to look for break & retest
input int    InpLevelDays     = 3;     // Keep untested levels for this many days

input group "Setups"
input bool   InpSetupA        = true;  // Setup A: untested session low bounce (long)
input bool   InpSetupB        = true;  // Setup B: untested session high rejection (short)
input bool   InpSetupC        = true;  // Setup C: 8:00-8:15 ORB break & retest
input int    InpTapTolPts     = 30;    // Tap tolerance (points)
input int    InpSweepBars     = 5;     // M1 bars back to look for the tap / sweep
input int    InpDecisivePts   = 50;    // M5 body close beyond a level by this = mitigated
input double InpRejectWickPct = 0.35;  // ORB rejection: wick toward the box >= this part of range

input group "Risk"
input ENUM_LOT_MODE InpLotMode   = LOT_RISK_PERCENT; // Lot mode
input double InpRiskPercent   = 1.0;   // Risk % per trade (risk mode)
input double InpFixedLots     = 0.10;  // Fixed lots (fixed mode)
input double InpRR            = 3.0;   // Take-profit in R
input bool   InpTPAtLevel     = true;  // TP at the opposing untested level when closer than RR
input int    InpSLBufferPts   = 150;   // SL buffer beyond the level / extreme (points)
input int    InpBEBufferPts   = 20;    // Break-even buffer / commission (points)

input group "Protection"
input long   InpMagic         = 880200; // Magic number
input int    InpMaxSpreadPts  = 50;     // Max spread (points)
input int    InpSlippagePts   = 30;     // Slippage (points)
input int    InpMaxPositions  = 1;      // Max open positions (this EA)
input double InpMaxDailyLoss  = 3.0;    // Max daily loss % (0 = off)
input double InpEquityStop    = 10.0;   // Equity stop % from day start (0 = off)
input bool   InpCloseAll      = false;  // Close all this EA's positions now

input group "Visual"
input bool   InpDrawLevels    = true;   // Draw untested levels (horizontal lines)

#define OBJ_PREFIX  "SORB_"
#define GV_PREFIX   "SORB_R_"
#define COMMENT_TXT "M1_Gold_Session_ORB"

CTrade trade;

struct Level
  {
   double   price;
   int      type;      // +1 = session high, -1 = session low
   string   tag;       // ASIA / LONDON / NY
   datetime start;     // session start (identifies the level)
   datetime formed;    // session end
   bool     dead;      // mitigated or used
  };

Level    g_lv[];
datetime g_lastBar  = 0;
int      g_day      = -1;
double   g_dayEquity = 0.0;
bool     g_dayBlocked = false;

//--- opening range (today)
datetime g_orbStart = 0;
double   g_orbHi = 0.0, g_orbLo = 0.0, g_orbMid = 0.0;
bool     g_orbReady = false;
int      g_orbBreak = 0;          // +1 broke up, -1 broke down
datetime g_orbBreakTime = 0;
bool     g_orbTraded[2];          // 0 = long done, 1 = short done

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double Pt(void)  { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }
double Bid(void) { return SymbolInfoDouble(_Symbol, SYMBOL_BID); }
double Ask(void) { return SymbolInfoDouble(_Symbol, SYMBOL_ASK); }
double Np(const double p) { return NormalizeDouble(p, _Digits); }
datetime DayStart(const datetime t) { return t - (t % 86400); }

int CountPositions(void)
  {
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic) c++;
     }
   return c;
  }

void CloseAllMine(const string why)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(!trade.PositionClose(tk, (ulong)InpSlippagePts))
         PrintFormat("Close #%I64u failed (%s): %u %s", tk, why, trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
  }

double NormLot(const double x)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(st <= 0.0) st = 0.01;
   double v = MathFloor(x / st + 1e-9) * st;
   v = MathMax(mn, MathMin(mx, v));
   int dg = (int)MathMax(0.0, MathCeil(-MathLog10(st) - 1e-9));
   return NormalizeDouble(v, dg);
  }

double CalcLots(const double slDist)
  {
   if(InpLotMode == LOT_FIXED) return NormLot(InpFixedLots);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tickVal <= 0.0) tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(tickSize <= 0.0 || tickVal <= 0.0 || slDist <= 0.0) return 0.0;
   double riskMoney  = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0;
   double lossPerLot = slDist / tickSize * tickVal;
   if(lossPerLot <= 0.0) return 0.0;
   return NormLot(riskMoney / lossPerLot);
  }

//+------------------------------------------------------------------+
//| Daily / equity protection                                        |
//+------------------------------------------------------------------+
void DailyReset(void)
  {
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(t.day_of_year != g_day)
     {
      g_day = t.day_of_year;
      g_dayEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      g_dayBlocked = false;
      CleanGV();
     }
  }

bool ProtectionOK(void)
  {
   if(g_dayEquity <= 0.0) return true;
   double loss = (g_dayEquity - AccountInfoDouble(ACCOUNT_EQUITY)) / g_dayEquity * 100.0;
   if(InpEquityStop > 0.0 && loss >= InpEquityStop)
     {
      if(!g_dayBlocked) PrintFormat("Equity stop %.2f%% reached: closing and pausing until the next server day.", loss);
      CloseAllMine("equity stop");
      g_dayBlocked = true;
     }
   if(InpMaxDailyLoss > 0.0 && loss >= InpMaxDailyLoss && !g_dayBlocked)
     {
      PrintFormat("Daily loss %.2f%% reached: no new entries until the next server day.", loss);
      g_dayBlocked = true;
     }
   return !g_dayBlocked;
  }

//+------------------------------------------------------------------+
//| Per-position initial risk (R) kept in terminal global variables  |
//+------------------------------------------------------------------+
string GVName(const ulong tk) { return GV_PREFIX + IntegerToString(InpMagic) + "_" + IntegerToString((long)tk); }

void CleanGV(void)
  {
   string pre = GV_PREFIX + IntegerToString(InpMagic) + "_";
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
     {
      string nm = GlobalVariableName(i);
      if(StringFind(nm, pre) != 0) continue;
      ulong tk = (ulong)StringToInteger(StringSubstr(nm, StringLen(pre)));
      if(!PositionSelectByTicket(tk)) GlobalVariableDel(nm);
     }
  }

//+------------------------------------------------------------------+
//| Chart lines                                                      |
//+------------------------------------------------------------------+
string LvName(const Level &v) { return OBJ_PREFIX + v.tag + (v.type > 0 ? "_H_" : "_L_") + IntegerToString((long)v.start); }

void DrawLine(const string nm, const double price, const color clr, const ENUM_LINE_STYLE st, const string txt)
  {
   if(!InpDrawLevels || (MQLInfoInteger(MQL_TESTER) != 0 && MQLInfoInteger(MQL_VISUAL_MODE) == 0)) return;
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_HLINE, 0, 0, price);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, nm, OBJPROP_BACK, true);
     }
   ObjectSetDouble(0, nm, OBJPROP_PRICE, price);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
  }

void RemoveLine(const string nm) { if(ObjectFind(0, nm) >= 0) ObjectDelete(0, nm); }

void KillLevel(const int i, const string why)
  {
   if(g_lv[i].dead) return;
   g_lv[i].dead = true;
   RemoveLine(LvName(g_lv[i]));
   if(why != "") PrintFormat("%s %s %.2f removed: %s", g_lv[i].tag, (g_lv[i].type > 0 ? "high" : "low"), g_lv[i].price, why);
  }

//+------------------------------------------------------------------+
//| Session levels                                                   |
//+------------------------------------------------------------------+
bool HasLevel(const datetime start, const int type)
  {
   for(int i = 0; i < ArraySize(g_lv); i++)
      if(g_lv[i].start == start && g_lv[i].type == type) return true;
   return false;
  }

// True if an M5 body closed beyond the level by InpDecisivePts since 'from'
bool ClosedThrough(const double price, const int type, const datetime from)
  {
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, PERIOD_M5, from, TimeCurrent(), r);
   double d = InpDecisivePts * Pt();
   for(int i = 0; i < n; i++)
     {
      if(r[i].time < from) continue;
      if(i == 0 && TimeCurrent() < r[i].time + PeriodSeconds(PERIOD_M5)) continue;   // still forming
      if(type > 0 && r[i].close > price + d) return true;
      if(type < 0 && r[i].close < price - d) return true;
     }
   return false;
  }

void AddSession(const datetime day, const int sh, const int eh, const string tag)
  {
   datetime st = day + sh * 3600;
   datetime en = (eh > sh) ? day + eh * 3600 : day + 86400 + eh * 3600;
   if(TimeCurrent() < en) return;                                 // not finished yet
   if(TimeCurrent() - en > (datetime)InpLevelDays * 86400) return;
   if(HasLevel(st, 1) && HasLevel(st, -1)) return;
   MqlRates r[];
   int n = CopyRates(_Symbol, PERIOD_M1, st, en - 1, r);
   if(n <= 0) return;                                             // weekend / no data
   double hi = -DBL_MAX, lo = DBL_MAX;
   for(int i = 0; i < n; i++) { hi = MathMax(hi, r[i].high); lo = MathMin(lo, r[i].low); }
   for(int t = 1; t >= -1; t -= 2)
     {
      if(HasLevel(st, t)) continue;
      Level v;
      v.price = (t > 0) ? hi : lo; v.type = t; v.tag = tag; v.start = st; v.formed = en;
      v.dead = ClosedThrough(v.price, t, en);
      int k = ArraySize(g_lv);
      ArrayResize(g_lv, k + 1);
      g_lv[k] = v;
      if(!v.dead) DrawLine(LvName(v), v.price, (t > 0 ? clrTomato : clrMediumSeaGreen), STYLE_DASH,
                            tag + (t > 0 ? " high (untested)" : " low (untested)"));
     }
  }

void UpdateLevels(void)
  {
   datetime today = DayStart(TimeCurrent());
   for(int d = InpLevelDays; d >= 0; d--)
     {
      datetime day = today - d * 86400;
      AddSession(day, InpAsiaStart, InpAsiaEnd, "ASIA");
      AddSession(day, InpLondonStart, InpLondonEnd, "LONDON");
      AddSession(day, InpNYStart, InpNYEnd, "NY");
     }
   //--- mitigation (M5 body close through) and age limit
   MqlRates m5[];
   ArraySetAsSeries(m5, true);
   bool haveM5 = (CopyRates(_Symbol, PERIOD_M5, 1, 1, m5) == 1);
   double dd = InpDecisivePts * Pt();
   for(int i = 0; i < ArraySize(g_lv); i++)
     {
      if(g_lv[i].dead) continue;
      if(TimeCurrent() - g_lv[i].formed > (datetime)InpLevelDays * 86400) { KillLevel(i, ""); continue; }
      if(!haveM5 || m5[0].time < g_lv[i].formed) continue;
      if(g_lv[i].type > 0 && m5[0].close > g_lv[i].price + dd) KillLevel(i, "M5 body closed above (mitigated)");
      else if(g_lv[i].type < 0 && m5[0].close < g_lv[i].price - dd) KillLevel(i, "M5 body closed below (mitigated)");
     }
   //--- drop dead entries from the array once in a while
   int alive = 0;
   for(int i = 0; i < ArraySize(g_lv); i++) if(!g_lv[i].dead) alive++;
   if(ArraySize(g_lv) > 60 && alive < ArraySize(g_lv))
     {
      Level keep[];
      ArrayResize(keep, alive);
      int k = 0;
      for(int i = 0; i < ArraySize(g_lv); i++) if(!g_lv[i].dead) keep[k++] = g_lv[i];
      ArrayResize(g_lv, alive);
      for(int i = 0; i < alive; i++) g_lv[i] = keep[i];
     }
  }

//+------------------------------------------------------------------+
//| Opening range 8:00-8:15 AM EST (server time from inputs)         |
//+------------------------------------------------------------------+
void UpdateORB(void)
  {
   datetime st = DayStart(TimeCurrent()) + InpORBHour * 3600 + InpORBMinute * 60;
   datetime en = st + InpORBMinutes * 60;
   if(st != g_orbStart)
     {
      g_orbStart = st; g_orbReady = false; g_orbBreak = 0; g_orbBreakTime = 0;
      g_orbTraded[0] = false; g_orbTraded[1] = false;
      RemoveLine(OBJ_PREFIX + "ORB_H"); RemoveLine(OBJ_PREFIX + "ORB_L"); RemoveLine(OBJ_PREFIX + "ORB_M");
     }
   if(g_orbReady || TimeCurrent() < en) return;
   MqlRates r[];
   int n = CopyRates(_Symbol, PERIOD_M1, st, en - 1, r);
   if(n <= 0) return;
   g_orbHi = -DBL_MAX; g_orbLo = DBL_MAX;
   for(int i = 0; i < n; i++) { g_orbHi = MathMax(g_orbHi, r[i].high); g_orbLo = MathMin(g_orbLo, r[i].low); }
   g_orbMid = (g_orbHi + g_orbLo) / 2.0;
   g_orbReady = true;
   DrawLine(OBJ_PREFIX + "ORB_H", g_orbHi, clrGold, STYLE_SOLID, "ORB high");
   DrawLine(OBJ_PREFIX + "ORB_L", g_orbLo, clrGold, STYLE_SOLID, "ORB low");
   DrawLine(OBJ_PREFIX + "ORB_M", g_orbMid, clrKhaki, STYLE_DOT, "ORB 50%");
   PrintFormat("Opening range %.2f - %.2f (mid %.2f)", g_orbLo, g_orbHi, g_orbMid);
  }

//+------------------------------------------------------------------+
//| Setups                                                           |
//+------------------------------------------------------------------+
// A / B: returns the level index or -1. dir = +1 long (session low), -1 short (session high)
int SetupAB(const int dir, const MqlRates &m1[], const int n)
  {
   double tol = InpTapTolPts * Pt();
   MqlRates m5[];
   ArraySetAsSeries(m5, true);
   if(CopyRates(_Symbol, PERIOD_M5, 1, 1, m5) != 1) return -1;
   const MqlRates b1 = m1[1];
   if(dir > 0 ? !(b1.close > b1.open) : !(b1.close < b1.open)) return -1;
   int bars = (InpSweepBars < n - 2) ? InpSweepBars : n - 2;
   for(int i = 0; i < ArraySize(g_lv); i++)
     {
      if(g_lv[i].dead || g_lv[i].type != -dir) continue;
      double lv = g_lv[i].price;
      bool tapped = false, closedBeyond = false;
      for(int j = 1; j <= bars; j++)
        {
         if(m1[j].time < g_lv[i].formed) break;
         if(dir > 0) { if(m1[j].low <= lv + tol) tapped = true;  if(m1[j].close < lv) closedBeyond = true; }
         else        { if(m1[j].high >= lv - tol) tapped = true; if(m1[j].close > lv) closedBeyond = true; }
        }
      if(!tapped || closedBeyond) continue;
      if(dir > 0 ? (m5[0].close < lv) : (m5[0].close > lv)) continue;   // no M5 close beyond
      if(dir > 0 ? (b1.close <= lv) : (b1.close >= lv)) continue;       // closes back on the right side
      return i;
     }
   return -1;
  }

// C: break & retest of the opening range. Returns +1 / -1 / 0.
int SetupC(const MqlRates &m1[])
  {
   if(!g_orbReady) return 0;
   datetime en = g_orbStart + InpORBMinutes * 60;
   if(TimeCurrent() > en + InpORBValidHours * 3600) return 0;
   const MqlRates b1 = m1[1];
   if(b1.time < en) return 0;
   //--- breakout state (a close back through the other side flips it)
   if(b1.close > g_orbHi && g_orbBreak != 1)  { g_orbBreak = 1;  g_orbBreakTime = b1.time; return 0; }
   if(b1.close < g_orbLo && g_orbBreak != -1) { g_orbBreak = -1; g_orbBreakTime = b1.time; return 0; }
   if(g_orbBreak == 0 || b1.time <= g_orbBreakTime) return 0;

   double tol = InpTapTolPts * Pt();
   double rg  = b1.high - b1.low;
   if(rg <= 0.0) return 0;
   if(g_orbBreak > 0 && !g_orbTraded[0])
     {
      bool retest = (b1.low <= g_orbHi + tol);                 // edge or deeper (midpoint)
      bool held   = (b1.low >= g_orbMid - tol);                 // not deeper than the 50%
      double wick = MathMin(b1.open, b1.close) - b1.low;
      bool rej    = (b1.close > g_orbHi && b1.close >= b1.open && wick >= InpRejectWickPct * rg);
      if(retest && held && rej) return 1;
     }
   if(g_orbBreak < 0 && !g_orbTraded[1])
     {
      bool retest = (b1.high >= g_orbLo - tol);
      bool held   = (b1.high <= g_orbMid + tol);
      double wick = b1.high - MathMax(b1.open, b1.close);
      bool rej    = (b1.close < g_orbLo && b1.close <= b1.open && wick >= InpRejectWickPct * rg);
      if(retest && held && rej) return -1;
     }
   return 0;
  }

// Nearest untested opposing level for the TP
double OpposingLevel(const int dir, const double from)
  {
   double best = 0.0;
   for(int i = 0; i < ArraySize(g_lv); i++)
     {
      if(g_lv[i].dead || g_lv[i].type != dir) continue;           // long -> session highs above
      double p = g_lv[i].price;
      if(dir > 0 && p > from && (best == 0.0 || p < best)) best = p;
      if(dir < 0 && p < from && (best == 0.0 || p > best)) best = p;
     }
   return best;
  }

bool OpenTrade(const int dir, const double slRef, const string why)
  {
   double pt    = Pt();
   double price = (dir > 0) ? Ask() : Bid();
   double sl    = (dir > 0) ? slRef - InpSLBufferPts * pt : slRef + InpSLBufferPts * pt;
   double minD  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * pt;
   if(dir > 0 && price - sl < minD) sl = price - minD - pt;
   if(dir < 0 && sl - price < minD) sl = price + minD + pt;
   double risk = MathAbs(price - sl);
   if(risk <= 0.0) return false;
   double tp = (dir > 0) ? price + InpRR * risk : price - InpRR * risk;
   if(InpTPAtLevel)
     {
      double op = OpposingLevel(dir, price);
      double dist = MathAbs(op - price);
      if(op > 0.0 && dist >= 1.5 * risk && dist < InpRR * risk)
         tp = (dir > 0) ? op - InpTapTolPts * pt : op + InpTapTolPts * pt;
     }
   if(dir > 0 && tp - price < minD) tp = price + minD + pt;
   if(dir < 0 && price - tp < minD) tp = price - minD - pt;
   sl = Np(sl); tp = Np(tp);

   double lots = CalcLots(risk);
   if(lots <= 0.0) { Print("Lot size could not be calculated - trade skipped."); return false; }
   double margin = 0.0;
   ENUM_ORDER_TYPE ot = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!OrderCalcMargin(ot, _Symbol, lots, price, margin) || margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     {
      PrintFormat("Not enough free margin for %.2f lots - trade skipped.", lots);
      return false;
     }
   bool ok = (dir > 0) ? trade.Buy(lots, _Symbol, 0.0, sl, tp, COMMENT_TXT)
                       : trade.Sell(lots, _Symbol, 0.0, sl, tp, COMMENT_TXT);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     {
      PrintFormat("%s failed: %u %s", (dir > 0 ? "Buy" : "Sell"), rc, trade.ResultRetcodeDescription());
      return false;
     }
   PrintFormat("%s %.2f @ %.2f  SL %.2f  TP %.2f  (%s)", (dir > 0 ? "BUY" : "SELL"), lots, price, sl, tp, why);
   return true;
  }

//+------------------------------------------------------------------+
//| Trade management: BE at 1R, then step trailing by whole R        |
//+------------------------------------------------------------------+
void ManagePositions(void)
  {
   double pt     = Pt();
   double stopsD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * pt;
   double frzD   = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * pt;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      int    dir  = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      if(sl <= 0.0) continue;

      //--- initial risk, remembered while the SL is still on the loss side
      string gv = GVName(tk);
      double R  = GlobalVariableCheck(gv) ? GlobalVariableGet(gv) : 0.0;
      if(R <= 0.0)
        {
         bool lossSide = (dir > 0) ? (sl < open) : (sl > open);
         if(!lossSide) continue;
         R = MathAbs(open - sl);
         GlobalVariableSet(gv, R);
        }

      double px   = (dir > 0) ? Bid() : Ask();
      double prof = (dir > 0) ? px - open : open - px;
      if(prof < R) continue;

      int    steps = (int)MathFloor(prof / R);               // whole R reached
      double lock  = (steps >= 2) ? (steps - 1) * R : 0.0;
      double be    = InpBEBufferPts * pt;
      double newSL = (dir > 0) ? open + MathMax(be, lock) : open - MathMax(be, lock);
      if(dir > 0 && px - newSL < stopsD) newSL = px - stopsD - pt;
      if(dir < 0 && newSL - px < stopsD) newSL = px + stopsD + pt;
      newSL = Np(newSL);
      bool better = (dir > 0) ? (newSL > sl + pt * 0.5) : (newSL < sl - pt * 0.5);
      if(!better) continue;
      if(MathAbs(px - sl) <= frzD) continue;
      if(!trade.PositionModify(tk, newSL, tp))
         PrintFormat("Modify #%I64u failed: %u %s", tk, trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
  }

//+------------------------------------------------------------------+
//| Init / deinit                                                    |
//+------------------------------------------------------------------+
bool HourOK(const int h) { return (h >= 0 && h <= 24); }

int OnInit(void)
  {
   if(!HourOK(InpAsiaStart) || !HourOK(InpAsiaEnd) || !HourOK(InpLondonStart) || !HourOK(InpLondonEnd) ||
      !HourOK(InpNYStart) || !HourOK(InpNYEnd) || InpORBHour < 0 || InpORBHour > 23 || InpORBMinute < 0 ||
      InpORBMinute > 59 || InpORBMinutes < 1 || InpORBValidHours < 1 || InpLevelDays < 1 || InpSweepBars < 1 ||
      InpRiskPercent <= 0.0 || InpFixedLots <= 0.0 || InpRR <= 0.0 || InpMaxPositions < 1 || InpMaxSpreadPts <= 0 ||
      InpSLBufferPts < 0 || InpBEBufferPts < 0 || InpRejectWickPct < 0.0 || InpRejectWickPct >= 1.0)
     {
      Print("Invalid input value - check the inputs.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(_Period != PERIOD_M1) Print("Note: this EA is designed for the M1 chart.");
   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints((ulong)InpSlippagePts);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.LogLevel(LOG_LEVEL_ERRORS);
   ArrayResize(g_lv, 0);
   g_lastBar = 0; g_day = -1; g_orbStart = 0;
   DailyReset();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, OBJ_PREFIX);
  }

//+------------------------------------------------------------------+
//| Tick                                                             |
//+------------------------------------------------------------------+
void OnTick(void)
  {
   DailyReset();
   if(InpCloseAll) { CloseAllMine("close-all switch"); return; }
   bool canTrade = ProtectionOK();
   ManagePositions();                                         // every tick

   datetime bt = iTime(_Symbol, PERIOD_M1, 0);
   if(bt == 0 || bt == g_lastBar) return;                     // new M1 bar gate
   g_lastBar = bt;

   UpdateLevels();
   UpdateORB();

   MqlRates m1[];
   ArraySetAsSeries(m1, true);
   int n = CopyRates(_Symbol, PERIOD_M1, 0, InpSweepBars + 5, m1);
   if(n < 4) return;

   //--- evaluate A || B || C on the closed M1 candle
   int    dir = 0, lvIdx = -1;
   double slRef = 0.0;
   string why = "";
   if(InpSetupA) { lvIdx = SetupAB(1, m1, n);  if(lvIdx >= 0) { dir = 1;  why = "A: " + g_lv[lvIdx].tag + " low bounce"; } }
   if(dir == 0 && InpSetupB) { lvIdx = SetupAB(-1, m1, n); if(lvIdx >= 0) { dir = -1; why = "B: " + g_lv[lvIdx].tag + " high rejection"; } }
   if(dir != 0)
     {
      //--- SL beyond the sweep extreme (or the level, whichever is further)
      double ext = g_lv[lvIdx].price;
      for(int j = 1; j < n; j++)
        {
         if(m1[j].time < g_lv[lvIdx].formed || j > InpSweepBars) break;
         ext = (dir > 0) ? MathMin(ext, m1[j].low) : MathMax(ext, m1[j].high);
        }
      slRef = ext;
     }
   int c = InpSetupC ? SetupC(m1) : 0;                       // always run: keeps the breakout state current
   bool fromLevel = (dir != 0);
   if(fromLevel) c = 0;
   if(dir == 0 && c != 0)
     {
      dir = c;
      slRef = (c > 0) ? m1[1].low : m1[1].high;               // beyond the retest candle / ORB side
      why = (c > 0) ? "C: ORB break & retest long" : "C: ORB break & retest short";
     }
   if(dir == 0) return;

   if(!canTrade) return;
   long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spr > InpMaxSpreadPts) { PrintFormat("Spread %d > %d - entry skipped.", (int)spr, InpMaxSpreadPts); return; }
   if(CountPositions() >= InpMaxPositions) return;

   if(OpenTrade(dir, slRef, why))
     {
      if(fromLevel && lvIdx >= 0) KillLevel(lvIdx, "used by a trade");
      if(c > 0) g_orbTraded[0] = true;
      if(c < 0) g_orbTraded[1] = true;
     }
  }
//+------------------------------------------------------------------+
