//+------------------------------------------------------------------+
//|                                        GoldLiquidityBlockEA.mq5  |
//|  No Man's Land filter + inducement sweep + liquidity block       |
//|  (XAUUSD, analysis M15) - educational / Strategy Tester use      |
//+------------------------------------------------------------------+
//  WHAT IT DOES
//   1. External range (analysis TF, default M15): in the older part of the
//      window (bars InpSweepBars+1 .. InpLookback) the highest confirmed
//      swing high = external high (buy-side liquidity) and the lowest swing
//      low = external low (sell-side liquidity). Between them is "No Man's
//      Land": no entries there. The chart comment shows the state.
//   2. Internal liquidity (targets): swings left behind while price pushed
//      toward an extreme and still intact - lower highs on a push down (long
//      targets), higher lows on a push up (short targets). Drawn as rays.
//   3. Liquidity block:
//        long  = last bearish candles (1-3) right before a displacement rally
//                (bullish body >= InpDispATR x average range closing above
//                them), lying BELOW the external low, never traded into
//                since. Price must sweep the external low to reach it.
//        short = mirror above the external high.
//      Blocks are drawn as rectangles and are single-use.
//   4. Entry: the moment price taps the armed block (tick level) -> market
//      order (comment "IE_Gold_LiquidityBlock"). With InpUseConfirm the EA
//      waits instead for a rejection candle on InpConfirmTF (closes back out
//      of the block) within InpConfirmBars bars.
//      SL beyond the block's outer edge + InpSLBufferPts. TP (on the order) =
//      the opposite external extreme; the trade is skipped if that is less
//      than InpMinRR x risk away. TP1 = nearest intact internal level at
//      least InpTP1MinR x risk away.
//   Management: when TP1 is swept (or profit reaches InpBEAtR x risk) the EA
//   closes InpTP1ClosePct % and moves SL to break-even + InpBEBufferPts.
//   After that the SL trails behind the newest confirmed swing on
//   InpConfirmTF (higher lows for longs, lower highs for shorts).
//   Optional H4 filter (InpUseHTFFilter): longs only above the H4 EMA50,
//   shorts only below.
//  PROTECTION: max positions, max spread, daily loss %, equity stop %,
//   close-all switch, free-margin check. No martingale / grid / hedging.
//  Nothing here guarantees profit. Test with "Every tick based on real
//  ticks" and on demo first.
//+------------------------------------------------------------------+
#property copyright "Educational EA"
#property version   "1.00"
#property description "Gold liquidity concepts: No Man's Land filter, external sweep, liquidity block entry, liquidity targets."

#include <Trade/Trade.mqh>

enum ENUM_LOT_MODE { LOT_RISK_PERCENT = 0, LOT_FIXED = 1 };

input group "Timeframes"
input ENUM_TIMEFRAMES InpAnalysisTF = PERIOD_M15; // Analysis TF (range, blocks, targets)
input ENUM_TIMEFRAMES InpConfirmTF  = PERIOD_M5;  // Confirmation / trailing TF
input bool   InpUseHTFFilter  = false;  // H4 EMA50 alignment filter
input ENUM_TIMEFRAMES InpHTF        = PERIOD_H4;  // Alignment TF

input group "Structure"
input int    InpSwing         = 3;      // Analysis TF fractal strength (bars each side)
input int    InpLookback      = 120;    // External range window (analysis TF bars)
input int    InpSweepBars     = 12;     // Newest bars kept out of the external range
input int    InpBlockLookback = 400;    // How far back to look for liquidity blocks
input double InpDispATR       = 1.5;    // Displacement body >= this x average range
input int    InpConfirmSwing  = 2;      // Confirm TF fractal strength (trailing)

input group "Entry"
input bool   InpUseConfirm    = false;  // Wait for a rejection candle on the confirm TF
input int    InpConfirmBars   = 6;      // Confirm TF bars to wait after the tap

input group "Risk / targets"
input ENUM_LOT_MODE InpLotMode   = LOT_RISK_PERCENT; // Lot mode
input double InpRiskPercent   = 1.0;    // Risk % per trade (risk mode)
input double InpFixedLots     = 0.10;   // Fixed lots (fixed mode)
input int    InpSLBufferPts   = 50;     // SL buffer beyond the block (points)
input double InpMinRR         = 2.0;    // Skip if the final target is closer than this x risk
input double InpTP1MinR       = 0.8;    // TP1 = first internal level at least this x risk away
input double InpTP1ClosePct   = 50.0;   // % closed at TP1 (0 = none)
input double InpBEAtR         = 1.5;    // Break-even also at this x risk
input int    InpBEBufferPts   = 20;     // Break-even buffer / commission (points)

input group "Protection"
input long   InpMagic         = 880400; // Magic number
input int    InpMaxSpreadPts  = 50;     // Max spread (points)
input int    InpSlippagePts   = 30;     // Slippage (points)
input int    InpMaxPositions  = 1;      // Max open positions (this EA)
input double InpMaxDailyLoss  = 3.0;    // Max daily loss % (0 = off)
input double InpEquityStop    = 10.0;   // Equity stop % from day start (0 = off)
input bool   InpCloseAll      = false;  // Close all this EA's positions now

input group "Visual"
input bool   InpDraw          = true;   // Draw blocks, targets and range

#define OBJ_PREFIX  "LQB_"
#define GV_PREFIX   "LQB_"
#define COMMENT_TXT "IE_Gold_LiquidityBlock"
#define MAX_TGT     8

CTrade trade;

struct Setup
  {
   bool     armed;
   bool     tapped;
   datetime tapTime;
   int      dir;           // +1 long, -1 short
   double   top;           // block (real prices)
   double   bot;
   datetime blockTime;
   double   extOwn;        // external level swept to reach the block
   double   extOpp;        // opposite external extreme (final TP)
   double   tgt[MAX_TGT];  // internal targets, nearest first (real prices)
   datetime tgtTime[MAX_TGT];
   int      nTgt;
  };

Setup    g_set[2];                // 0 = long, 1 = short
datetime g_usedBlock[2];
datetime g_lastBar = 0, g_lastCBar = 0;
double   g_extHi = 0.0, g_extLo = 0.0;
double   g_pendTP1[2];            // TP1 for the position just opened (per side)
int      g_emaHandle = INVALID_HANDLE;
int      g_day = -1;
double   g_dayEquity = 0.0;
bool     g_dayBlocked = false;

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double Pt(void)  { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }
double Bid(void) { return SymbolInfoDouble(_Symbol, SYMBOL_BID); }
double Ask(void) { return SymbolInfoDouble(_Symbol, SYMBOL_ASK); }
double Np(const double p) { return NormalizeDouble(p, _Digits); }
bool   NoDraw(void) { return (!InpDraw || (MQLInfoInteger(MQL_TESTER) != 0 && MQLInfoInteger(MQL_VISUAL_MODE) == 0)); }

// Mirror trick: shorts are evaluated as longs on negated prices.
// T(p) converts a real price to the working frame and back (it is its own inverse).
double T(const int dir, const double p) { return (dir > 0) ? p : -p; }

void Mirror(const MqlRates &src[], MqlRates &dst[], const int n, const int dir)
  {
   ArrayResize(dst, n);
   ArraySetAsSeries(dst, true);
   for(int i = 0; i < n; i++)
     {
      dst[i] = src[i];
      if(dir < 0)
        {
         dst[i].open  = -src[i].open;
         dst[i].close = -src[i].close;
         dst[i].high  = -src[i].low;
         dst[i].low   = -src[i].high;
        }
     }
  }

bool SwingHigh(const MqlRates &r[], const int i, const int k, const int n)
  {
   if(i - k < 1 || i + k >= n) return false;
   for(int j = 1; j <= k; j++)
      if(r[i].high <= r[i + j].high || r[i].high < r[i - j].high) return false;
   return true;
  }
bool SwingLow(const MqlRates &r[], const int i, const int k, const int n)
  {
   if(i - k < 1 || i + k >= n) return false;
   for(int j = 1; j <= k; j++)
      if(r[i].low >= r[i + j].low || r[i].low > r[i - j].low) return false;
   return true;
  }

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

//--- per-position memory: R (initial risk), T1 (TP1 price), D (TP1 done)
string GVName(const ulong tk, const string k) { return GV_PREFIX + IntegerToString(InpMagic) + "_" + k + "_" + IntegerToString((long)tk); }

void CleanGV(void)
  {
   string pre = GV_PREFIX + IntegerToString(InpMagic) + "_";
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
     {
      string nm = GlobalVariableName(i);
      if(StringFind(nm, pre) != 0) continue;
      int us = StringFind(nm, "_", StringLen(pre) + 1);
      if(us < 0) continue;
      ulong tk = (ulong)StringToInteger(StringSubstr(nm, us + 1));
      if(!PositionSelectByTicket(tk)) GlobalVariableDel(nm);
     }
  }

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
//| Drawing                                                          |
//+------------------------------------------------------------------+
void DrawRect(const string nm, const datetime t1, const double p1, const datetime t2, const double p2, const color c)
  {
   if(NoDraw()) return;
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
      ObjectSetInteger(0, nm, OBJPROP_FILL, true);
      ObjectSetInteger(0, nm, OBJPROP_BACK, true);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
  }

void DrawRay(const string nm, const datetime t1, const double p, const color c, const string txt)
  {
   if(NoDraw()) return;
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_TREND, 0, t1, p, t1 + PeriodSeconds(InpAnalysisTF), p);
      ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, true);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_DOT);
     }
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
  }

void ClearSideObjects(const int s)
  {
   ObjectsDeleteAll(0, OBJ_PREFIX + (s == 0 ? "L_" : "S_"));
  }

void DrawSetup(const int s)
  {
   if(NoDraw() || !g_set[s].armed) return;
   ClearSideObjects(s);
   string pre = OBJ_PREFIX + (s == 0 ? "L_" : "S_");
   DrawRect(pre + "BLOCK", g_set[s].blockTime, g_set[s].top, TimeCurrent() + PeriodSeconds(InpAnalysisTF) * 6, g_set[s].bot,
            s == 0 ? C'20,90,60' : C'110,30,30');
   for(int i = 0; i < g_set[s].nTgt; i++)
      DrawRay(pre + "T" + IntegerToString(i), g_set[s].tgtTime[i], g_set[s].tgt[i], clrSilver, "internal liquidity");
  }

void DrawRange(void)
  {
   if(NoDraw()) return;
   DrawRay(OBJ_PREFIX + "EXT_H", iTime(_Symbol, InpAnalysisTF, InpLookback - 1), g_extHi, clrTomato, "external high (BSL)");
   DrawRay(OBJ_PREFIX + "EXT_L", iTime(_Symbol, InpAnalysisTF, InpLookback - 1), g_extLo, clrMediumSeaGreen, "external low (SSL)");
   ObjectSetInteger(0, OBJ_PREFIX + "EXT_H", OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, OBJ_PREFIX + "EXT_L", OBJPROP_STYLE, STYLE_SOLID);
  }

//+------------------------------------------------------------------+
//| Steps 1-3 in the working frame (long logic; shorts are mirrored) |
//+------------------------------------------------------------------+
bool BuildSetup(const MqlRates &raw[], const int n, const int dir, Setup &st)
  {
   MqlRates r[];
   Mirror(raw, r, n, dir);
   int k = InpSwing;
   int win = (InpLookback < n - k - 1) ? InpLookback : n - k - 1;
   if(win <= InpSweepBars + 2 * k + 2) return false;

   //--- external extremes (older part of the window)
   int iLo = -1, iHi = -1;
   for(int i = InpSweepBars + 1; i < win; i++)
     {
      if(SwingLow(r, i, k, n)  && (iLo < 0 || r[i].low  < r[iLo].low))  iLo = i;
      if(SwingHigh(r, i, k, n) && (iHi < 0 || r[i].high > r[iHi].high)) iHi = i;
     }
   if(iLo < 0 || iHi < 0) return false;
   double extLo = r[iLo].low, extHi = r[iHi].high;

   //--- average range for displacement
   double avg = 0.0;
   for(int i = 1; i <= 20 && i < n; i++) avg += r[i].high - r[i].low;
   avg /= 20.0;
   if(avg <= 0.0) return false;

   //--- liquidity block below the external low, untouched, nearest to it
   int bestJ = -1;
   double bTop = 0.0, bBot = 0.0;
   int lim = (n - 4 < InpBlockLookback) ? n - 4 : InpBlockLookback;
   for(int m = 1; m < lim; m++)                               // m = displacement candle
     {
      MqlRates dc = r[m];
      if(!(dc.close > dc.open) || (dc.close - dc.open) < InpDispATR * avg) continue;
      double hi = -DBL_MAX, lo = DBL_MAX;
      int c = 0;
      for(int j = m + 1; j <= m + 3 && j < n; j++)
        {
         if(!(r[j].close < r[j].open)) break;
         hi = MathMax(hi, r[j].high); lo = MathMin(lo, r[j].low); c++;
        }
      if(c == 0 || dc.close <= hi) continue;
      if(hi > extLo) continue;                                // must sit beyond the external low
      bool touched = false;
      for(int x = m - 1; x >= 1; x--) if(r[x].low <= hi) { touched = true; break; }
      if(touched) continue;
      if(bestJ < 0 || hi > bTop) { bestJ = m + 1; bTop = hi; bBot = lo; }
     }
   if(bestJ < 0) return false;

   //--- internal liquidity: intact swing highs below the external high, formed after it
   double tg[];
   datetime tt[];
   ArrayResize(tg, 0); ArrayResize(tt, 0);
   for(int i = k + 1; i < iHi; i++)
     {
      if(!SwingHigh(r, i, k, n) || r[i].high >= extHi) continue;
      bool intact = true;
      for(int x = i - 1; x >= 1; x--) if(r[x].high > r[i].high) { intact = false; break; }
      if(!intact) continue;
      int z = ArraySize(tg);
      ArrayResize(tg, z + 1); ArrayResize(tt, z + 1);
      tg[z] = r[i].high; tt[z] = r[i].time;
     }
   //--- sort nearest (lowest) first
   for(int a = 0; a < ArraySize(tg); a++)
      for(int b = a + 1; b < ArraySize(tg); b++)
         if(tg[b] < tg[a]) { double tv = tg[a]; tg[a] = tg[b]; tg[b] = tv; datetime td = tt[a]; tt[a] = tt[b]; tt[b] = td; }

   ZeroMemory(st);
   st.armed = true; st.dir = dir;
   st.top = (dir > 0) ? bTop : -bBot;                         // back to real prices
   st.bot = (dir > 0) ? bBot : -bTop;
   st.blockTime = r[bestJ].time;
   st.extOwn = T(dir, extLo);
   st.extOpp = T(dir, extHi);
   st.nTgt = (ArraySize(tg) < MAX_TGT) ? ArraySize(tg) : MAX_TGT;
   for(int i = 0; i < st.nTgt; i++) { st.tgt[i] = T(dir, tg[i]); st.tgtTime[i] = tt[i]; }
   if(dir > 0) { g_extLo = extLo; } else { g_extHi = -extLo; }
   if(dir > 0) { g_extHi = extHi; } else { g_extLo = -extHi; }
   return true;
  }

void UpdateSetups(void)
  {
   MqlRates raw[];
   ArraySetAsSeries(raw, true);
   int n = CopyRates(_Symbol, InpAnalysisTF, 0, InpBlockLookback + 10, raw);
   if(n < InpLookback / 2) return;
   for(int s = 0; s < 2; s++)
     {
      if(g_set[s].armed && g_set[s].tapped) continue;          // a tapped block waits for its confirmation
      Setup ns;
      ZeroMemory(ns);
      int dir = (s == 0) ? 1 : -1;
      if(BuildSetup(raw, n, dir, ns) && ns.blockTime != g_usedBlock[s])
        {
         if(!g_set[s].armed || g_set[s].blockTime != ns.blockTime)
            PrintFormat("%s liquidity block armed %.2f-%.2f (external %s %.2f)", (dir > 0 ? "LONG" : "SHORT"),
                        ns.bot, ns.top, (dir > 0 ? "low" : "high"), ns.extOwn);
         g_set[s] = ns;
         DrawSetup(s);
        }
      else if(g_set[s].armed)
        {
         g_set[s].armed = false;
         ClearSideObjects(s);
        }
     }
   DrawRange();
  }

//+------------------------------------------------------------------+
//| Orders                                                           |
//+------------------------------------------------------------------+
bool HTFAllows(const int dir)
  {
   if(!InpUseHTFFilter || g_emaHandle == INVALID_HANDLE) return true;
   double b[];
   ArraySetAsSeries(b, true);
   if(CopyBuffer(g_emaHandle, 0, 1, 1, b) != 1) return true;
   double c = iClose(_Symbol, InpHTF, 1);
   return (dir > 0) ? (c > b[0]) : (c < b[0]);
  }

bool OpenTrade(const int s)
  {
   Setup st = g_set[s];
   int    dir   = st.dir;
   double pt    = Pt();
   double price = (dir > 0) ? Ask() : Bid();
   double sl    = (dir > 0) ? st.bot - InpSLBufferPts * pt : st.top + InpSLBufferPts * pt;
   double minD  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * pt;
   if(dir > 0 && price - sl < minD) sl = price - minD - pt;
   if(dir < 0 && sl - price < minD) sl = price + minD + pt;
   double risk = MathAbs(price - sl);
   if(risk <= 0.0) return false;
   double tp   = st.extOpp;
   double dist = (dir > 0) ? tp - price : price - tp;
   if(dist < InpMinRR * risk)
     {
      PrintFormat("Final liquidity target %.2f is only %.1fR away - trade skipped.", tp, dist / risk);
      return false;
     }
   double tp1 = 0.0;
   for(int i = 0; i < st.nTgt; i++)
     {
      double d1 = (dir > 0) ? st.tgt[i] - price : price - st.tgt[i];
      if(d1 >= InpTP1MinR * risk && d1 < dist) { tp1 = st.tgt[i]; break; }
     }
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
   g_pendTP1[s] = tp1;
   bool ok = (dir > 0) ? trade.Buy(lots, _Symbol, 0.0, sl, tp, COMMENT_TXT)
                       : trade.Sell(lots, _Symbol, 0.0, sl, tp, COMMENT_TXT);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     {
      PrintFormat("%s failed: %u %s", (dir > 0 ? "Buy" : "Sell"), rc, trade.ResultRetcodeDescription());
      return false;
     }
   PrintFormat("%s %.2f @ %.2f  SL %.2f  TP1 %.2f  final TP %.2f  (block %.2f-%.2f)",
               (dir > 0 ? "BUY" : "SELL"), lots, price, sl, tp1, tp, st.bot, st.top);
   return true;
  }

void UseBlock(const int s, const string why)
  {
   g_usedBlock[s] = g_set[s].blockTime;
   g_set[s].armed = false;
   ClearSideObjects(s);
   if(why != "") PrintFormat("%s block closed: %s", (s == 0 ? "Long" : "Short"), why);
  }

//+------------------------------------------------------------------+
//| Management: TP1 partial + BE, then confirm-TF structure trail    |
//+------------------------------------------------------------------+
double LastConfirmSwing(const int dir)
  {
   MqlRates l[];
   ArraySetAsSeries(l, true);
   int k = InpConfirmSwing;
   int n = CopyRates(_Symbol, InpConfirmTF, 0, 80, l);
   if(n < 2 * k + 3) return 0.0;
   for(int s = k + 1; s < n - k; s++)
     {
      if(dir > 0 && SwingLow(l, s, k, n))  return l[s].low;
      if(dir < 0 && SwingHigh(l, s, k, n)) return l[s].high;
     }
   return 0.0;
  }

void ManagePositions(void)
  {
   double pt     = Pt();
   double stopsD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * pt;
   double frzD   = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * pt;
   double vmin   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      int    dir  = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      int    s    = (dir > 0) ? 0 : 1;
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      double vol  = PositionGetDouble(POSITION_VOLUME);
      if(sl <= 0.0) continue;

      string gR = GVName(tk, "R"), gT = GVName(tk, "T1"), gD = GVName(tk, "D");
      if(!GlobalVariableCheck(gR))
        {
         if(dir > 0 ? (sl >= open) : (sl <= open)) continue;
         GlobalVariableSet(gR, MathAbs(open - sl));
         GlobalVariableSet(gT, g_pendTP1[s]);
         GlobalVariableSet(gD, 0.0);
         g_pendTP1[s] = 0.0;
        }
      double R    = GlobalVariableGet(gR);
      double tp1  = GlobalVariableGet(gT);
      bool   done = (GlobalVariableGet(gD) > 0.5);
      double px   = (dir > 0) ? Bid() : Ask();
      double prof = (dir > 0) ? px - open : open - px;

      if(!done)
        {
         bool hitTP1 = (tp1 > 0.0) && ((dir > 0) ? (px >= tp1) : (px <= tp1));
         bool hitR   = (R > 0.0 && prof >= InpBEAtR * R);
         if(!hitTP1 && !hitR) continue;
         if(hitTP1 && InpTP1ClosePct > 0.0)
           {
            double cv = NormLot(vol * InpTP1ClosePct / 100.0);
            if(cv >= vmin && vol - cv >= vmin)
              {
               if(!trade.PositionClosePartial(tk, cv, (ulong)InpSlippagePts))
                  PrintFormat("TP1 partial close #%I64u failed: %u %s", tk, trade.ResultRetcode(), trade.ResultRetcodeDescription());
               else
                  PrintFormat("TP1 liquidity swept: closed %.2f of #%I64u", cv, tk);
              }
           }
         double be = (dir > 0) ? open + InpBEBufferPts * pt : open - InpBEBufferPts * pt;
         if(dir > 0 && px - be < stopsD) be = px - stopsD - pt;
         if(dir < 0 && be - px < stopsD) be = px + stopsD + pt;
         be = Np(be);
         bool better = (dir > 0) ? (be > sl) : (be < sl);
         if(better && MathAbs(px - sl) > frzD && PositionSelectByTicket(tk))
           {
            if(!trade.PositionModify(tk, be, tp))
               PrintFormat("BE modify #%I64u failed: %u %s", tk, trade.ResultRetcode(), trade.ResultRetcodeDescription());
           }
         GlobalVariableSet(gD, 1.0);
         continue;
        }

      //--- trail behind the newest confirmed swing on the confirm TF
      double sw = LastConfirmSwing(dir);
      if(sw <= 0.0) continue;
      double newSL = (dir > 0) ? sw - InpSLBufferPts * pt : sw + InpSLBufferPts * pt;
      if(dir > 0 && px - newSL < stopsD) continue;
      if(dir < 0 && newSL - px < stopsD) continue;
      newSL = Np(newSL);
      bool better = (dir > 0) ? (newSL > sl + pt * 0.5) : (newSL < sl - pt * 0.5);
      if(!better || MathAbs(px - sl) <= frzD) continue;
      if(!trade.PositionModify(tk, newSL, tp))
         PrintFormat("Trail modify #%I64u failed: %u %s", tk, trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
  }

//+------------------------------------------------------------------+
//| Init / deinit                                                    |
//+------------------------------------------------------------------+
int OnInit(void)
  {
   if(PeriodSeconds(InpConfirmTF) >= PeriodSeconds(InpAnalysisTF))
     {
      Print("Confirm TF must be lower than the analysis TF (e.g. M5 < M15).");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpSwing < 1 || InpLookback < 30 || InpSweepBars < 1 || InpSweepBars >= InpLookback / 2 || InpBlockLookback < InpLookback ||
      InpDispATR <= 0.0 || InpConfirmSwing < 1 || InpConfirmBars < 1 || InpRiskPercent <= 0.0 || InpFixedLots <= 0.0 ||
      InpSLBufferPts < 0 || InpMinRR < 0.0 || InpTP1MinR < 0.0 || InpTP1ClosePct < 0.0 || InpTP1ClosePct >= 100.0 ||
      InpBEAtR <= 0.0 || InpBEBufferPts < 0 || InpMaxSpreadPts <= 0 || InpMaxPositions < 1)
     {
      Print("Invalid input value - check the inputs.");
      return INIT_PARAMETERS_INCORRECT;
     }
   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints((ulong)InpSlippagePts);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.LogLevel(LOG_LEVEL_ERRORS);
   if(InpUseHTFFilter)
     {
      g_emaHandle = iMA(_Symbol, InpHTF, 50, 0, MODE_EMA, PRICE_CLOSE);
      if(g_emaHandle == INVALID_HANDLE)
        {
         Print("EMA handle failed, error ", GetLastError());
         return INIT_FAILED;
        }
     }
   for(int s = 0; s < 2; s++) { ZeroMemory(g_set[s]); g_usedBlock[s] = 0; g_pendTP1[s] = 0.0; }
   g_lastBar = 0; g_lastCBar = 0; g_day = -1;
   DailyReset();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   if(g_emaHandle != INVALID_HANDLE) IndicatorRelease(g_emaHandle);
   ObjectsDeleteAll(0, OBJ_PREFIX);
   Comment("");
  }

//+------------------------------------------------------------------+
//| Tick                                                             |
//+------------------------------------------------------------------+
void OnTick(void)
  {
   DailyReset();
   if(InpCloseAll) { CloseAllMine("close-all switch"); return; }
   bool canTrade = ProtectionOK();
   ManagePositions();

   datetime bt = iTime(_Symbol, InpAnalysisTF, 0);
   if(bt != 0 && bt != g_lastBar) { g_lastBar = bt; UpdateSetups(); }   // new analysis bar

   //--- No Man's Land state for the chart
   double mid = (Bid() + Ask()) / 2.0;
   bool nml = (g_extHi > 0.0 && g_extLo > 0.0 && mid < g_extHi && mid > g_extLo);
   if(MQLInfoInteger(MQL_TESTER) == 0)
      Comment(StringFormat("Liquidity Block EA | range %.2f - %.2f | %s", g_extLo, g_extHi,
                           nml ? "NO MAN'S LAND - no entries" : "outside the range - blocks active"));

   datetime cbt = iTime(_Symbol, InpConfirmTF, 0);
   bool newC = (cbt != 0 && cbt != g_lastCBar);
   if(newC) g_lastCBar = cbt;

   for(int s = 0; s < 2; s++)
     {
      if(!g_set[s].armed) continue;
      int dir = g_set[s].dir;
      //--- block broken through (closed beyond its outer edge) -> dead
      if(newC)
        {
         double c1 = iClose(_Symbol, InpConfirmTF, 1);
         if(dir > 0 ? (c1 < g_set[s].bot) : (c1 > g_set[s].top)) { UseBlock(s, "closed through the block"); continue; }
        }
      //--- tap (tick level): price reaches the block after sweeping the external level
      bool tap = (dir > 0) ? (Bid() <= g_set[s].top) : (Ask() >= g_set[s].bot);
      if(!g_set[s].tapped && tap) { g_set[s].tapped = true; g_set[s].tapTime = TimeCurrent(); }
      if(!g_set[s].tapped) continue;

      bool go = !InpUseConfirm;
      if(InpUseConfirm && newC)
        {
         int waited = iBarShift(_Symbol, InpConfirmTF, g_set[s].tapTime, false);
         if(waited > InpConfirmBars) { UseBlock(s, "no rejection in time"); continue; }
         double o1 = iOpen(_Symbol, InpConfirmTF, 1), c1 = iClose(_Symbol, InpConfirmTF, 1);
         double h1 = iHigh(_Symbol, InpConfirmTF, 1), l1 = iLow(_Symbol, InpConfirmTF, 1);
         go = (dir > 0) ? (c1 > o1 && l1 <= g_set[s].top && c1 > g_set[s].top)
                        : (c1 < o1 && h1 >= g_set[s].bot && c1 < g_set[s].bot);
        }
      if(!go) continue;
      if(!canTrade || !HTFAllows(dir)) { UseBlock(s, canTrade ? "H4 filter against" : "daily protection active"); continue; }
      long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
      if(spr > InpMaxSpreadPts) continue;                      // try again on the next tick
      if(CountPositions() >= InpMaxPositions) { UseBlock(s, "max positions open"); continue; }
      if(OpenTrade(s)) UseBlock(s, "traded (single use)");
      else             UseBlock(s, "entry skipped");
     }
  }
//+------------------------------------------------------------------+
