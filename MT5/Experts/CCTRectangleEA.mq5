//+------------------------------------------------------------------+
//|                                              CCTRectangleEA.mq5  |
//|  CCT Rectangle setup (Candle Continuity Theory), H4 / M15 / M1   |
//|  Educational / Strategy Tester use                               |
//+------------------------------------------------------------------+
//  WHAT IT DOES (attach to any chart of the symbol, best M1; XAUUSD)
//   1. Bias TF (H4) direction candle, newest of the last InpBiasMaxBars
//      closed bars:
//        bullish = wick below the previous candle's Low, close above the
//                  previous candle's High (by >= InpDecisivePts);
//        bearish = mirror.
//      Reference line = its Close (next candle's Open); target = its High
//      (bull) / Low (bear); protected extreme = its Low (bull) / High (bear).
//      The bias ends when the protected extreme is broken or the target is
//      reached. "HP" in the log = retracement on the very next H4 candle.
//   2. Weakness TF (M15) rectangle: price on the favourable side of the
//      reference line (below it for bull, above for bear, but not beyond the
//      protected extreme). A closed M15 candle wicks through the most recent
//      M15 swing low (bull) / high (bear) and closes back inside. Rectangle =
//      that wick zone: from the swept swing level to the wick tip. "FVG" in
//      the log = the swept swing sits inside an unfilled M15 fair value gap.
//   3. Entry TF (M1): the first M1 body close above the rectangle top (bull)
//      / below its bottom (bear) after the rectangle formed -> market order
//      at once (comment "CCT_Rectangle_EA"). Each rectangle trades once.
//  RISK / EXITS
//   SL beyond the rectangle's wick extreme + InpSLBufferPts. TP = the H4
//   direction candle High/Low (InpTPMode = target) or InpRR x risk. If the
//   H4 target gives less than InpMinRR, the fixed RR is used instead.
//   At 1R: SL to entry + InpBEBufferPts. After that SL trails behind the
//   latest Entry-TF swing or price -/+ ATR x InpTrailATR (tighter one).
//  PROTECTION: max positions, max spread, daily loss %, equity stop %,
//   close-all switch, free-margin check. No martingale / grid / hedging.
//  Nothing here guarantees profit. Test in the Strategy Tester ("Every tick
//  based on real ticks") and on demo first.
//+------------------------------------------------------------------+
#property copyright "Educational EA"
#property version   "1.00"
#property description "CCT rectangle: H4 direction candle -> M15 weakness wick rectangle -> M1 close-out entry."

#include <Trade/Trade.mqh>

enum ENUM_LOT_MODE { LOT_RISK_PERCENT = 0, LOT_FIXED = 1 };
enum ENUM_TP_MODE  { TP_CANDLE_TARGET = 0, TP_FIXED_RR = 1 };

input group "Timeframes"
input ENUM_TIMEFRAMES InpBiasTF      = PERIOD_H4;   // Bias TF (direction candle)
input ENUM_TIMEFRAMES InpWeaknessTF  = PERIOD_M15;  // Weakness TF (rectangle)
input ENUM_TIMEFRAMES InpEntryTF     = PERIOD_M1;   // Entry TF (close-out trigger)

input group "Pattern"
input int    InpBiasMaxBars   = 3;     // Direction candle: max age (bias TF bars)
input int    InpDecisivePts   = 0;     // Close beyond previous High/Low by at least (points)
input int    InpSwingStrength = 2;     // Weakness TF fractal strength (bars each side)
input int    InpSwingLookback = 30;    // Weakness TF bars searched for the swing
input int    InpBoxMaxBars    = 16;    // Rectangle valid for this many weakness TF bars
input int    InpEntrySwing    = 2;     // Entry TF fractal strength for trailing

input group "Risk"
input ENUM_LOT_MODE InpLotMode   = LOT_RISK_PERCENT; // Lot mode
input double InpRiskPercent   = 1.0;   // Risk % per trade (risk mode)
input double InpFixedLots     = 0.10;  // Fixed lots (fixed mode)
input ENUM_TP_MODE InpTPMode  = TP_CANDLE_TARGET;    // TP mode
input double InpRR            = 4.0;   // Fixed RR (TP mode RR, and fallback)
input double InpMinRR         = 1.5;   // Min RR for the H4 target, else fixed RR
input int    InpSLBufferPts   = 30;    // SL buffer beyond the wick extreme (points)
input int    InpBEBufferPts   = 20;    // Break-even buffer / commission (points)
input double InpTrailATR      = 1.5;   // Trail distance = ATR(14, entry TF) x this

input group "Protection"
input long   InpMagic         = 880300; // Magic number
input int    InpMaxSpreadPts  = 50;     // Max spread (points)
input int    InpSlippagePts   = 30;     // Slippage (points)
input int    InpMaxPositions  = 1;      // Max open positions (this EA)
input double InpMaxDailyLoss  = 3.0;    // Max daily loss % (0 = off)
input double InpEquityStop    = 10.0;   // Equity stop % from day start (0 = off)
input bool   InpCloseAll      = false;  // Close all this EA's positions now

input group "Visual"
input bool   InpDraw          = true;   // Draw reference line and rectangles

#define OBJ_PREFIX  "CCT_"
#define GV_PREFIX   "CCT_R_"
#define COMMENT_TXT "CCT_Rectangle_EA"

CTrade trade;

struct Bias
  {
   int      dir;       // +1 bull, -1 bear, 0 none
   datetime time;      // direction candle open time
   double   ref;       // close = next candle open
   double   target;    // high (bull) / low (bear)
   double   protect;   // low (bull) / high (bear)
   bool     hp;        // retracement on the very next candle
  };

struct Box
  {
   bool     active;
   int      dir;
   double   top;
   double   bot;
   datetime wTime;     // weakness candle open time
   datetime ready;     // weakness candle close time (entries from here)
   bool     fvg;
  };

Bias     g_bias;
Box      g_box;
datetime g_usedBox  = 0;
datetime g_lastBar  = 0;
datetime g_lastWBar = 0;
int      g_atrHandle = INVALID_HANDLE;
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
void DrawRef(void)
  {
   string nm = OBJ_PREFIX + "REF";
   if(NoDraw()) return;
   if(g_bias.dir == 0) { if(ObjectFind(0, nm) >= 0) ObjectDelete(0, nm); return; }
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_HLINE, 0, 0, g_bias.ref);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_DASH);
     }
   ObjectSetDouble(0, nm, OBJPROP_PRICE, g_bias.ref);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, g_bias.dir > 0 ? clrDodgerBlue : clrOrangeRed);
   ObjectSetString(0, nm, OBJPROP_TEXT, StringFormat("%s 4H open line%s", (g_bias.dir > 0 ? "BULL" : "BEAR"), (g_bias.hp ? " (HP)" : "")));
  }

void DrawBox(const Box &b, const bool used)
  {
   if(NoDraw()) return;
   string nm = OBJ_PREFIX + "BOX_" + IntegerToString((long)b.wTime);
   datetime t2 = used ? TimeCurrent() : b.ready + PeriodSeconds(InpWeaknessTF) * InpBoxMaxBars;
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_RECTANGLE, 0, b.wTime, b.top, t2, b.bot);
      ObjectSetInteger(0, nm, OBJPROP_FILL, true);
      ObjectSetInteger(0, nm, OBJPROP_BACK, true);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, used ? clrDimGray : (b.dir > 0 ? C'20,90,60' : C'110,30,30'));
  }

void KillBox(const string why)
  {
   if(!g_box.active) return;
   g_box.active = false;
   g_usedBox = g_box.wTime;
   DrawBox(g_box, true);
   if(why != "") PrintFormat("Rectangle %.2f-%.2f closed: %s", g_box.bot, g_box.top, why);
  }

//+------------------------------------------------------------------+
//| Step 1: bias TF direction candle                                 |
//+------------------------------------------------------------------+
void UpdateBias(void)
  {
   MqlRates h[];
   ArraySetAsSeries(h, true);
   int n = CopyRates(_Symbol, InpBiasTF, 0, InpBiasMaxBars + 3, h);
   if(n < InpBiasMaxBars + 2) return;
   double dp = InpDecisivePts * Pt();
   Bias nb;
   ZeroMemory(nb);
   for(int i = 1; i <= InpBiasMaxBars && i + 1 < n; i++)
     {
      MqlRates c = h[i], p = h[i + 1];
      int d = 0;
      if(c.low < p.low && c.close > p.high + dp)  d = 1;
      if(c.high > p.high && c.close < p.low - dp) d = -1;
      if(d == 0) continue;
      nb.dir = d; nb.time = c.time; nb.ref = c.close;
      nb.target  = (d > 0) ? c.high : c.low;
      nb.protect = (d > 0) ? c.low : c.high;
      nb.hp = (i == 1);
      //--- still valid? protected extreme not broken and target not reached since
      bool dead = false;
      for(int j = i - 1; j >= 0; j--)
        {
         if(d > 0 && (h[j].low < nb.protect || h[j].high >= nb.target)) dead = true;
         if(d < 0 && (h[j].high > nb.protect || h[j].low <= nb.target)) dead = true;
        }
      if(dead) { nb.dir = 0; continue; }
      break;
     }
   if(nb.dir != g_bias.dir || nb.time != g_bias.time)
     {
      if(nb.dir != 0)
         PrintFormat("%s direction candle %s: line %.2f target %.2f protect %.2f%s", (nb.dir > 0 ? "BULL" : "BEAR"),
                     TimeToString(nb.time), nb.ref, nb.target, nb.protect, (nb.hp ? " [HP]" : ""));
      if(g_box.active) KillBox("bias changed");
     }
   g_bias = nb;
   DrawRef();
  }

//+------------------------------------------------------------------+
//| Step 2: weakness TF rectangle                                    |
//+------------------------------------------------------------------+
bool InFVG(const MqlRates &r[], const int n, const int dir, const double price, const int from)
  {
   for(int j = from + 1; j + 1 < n && j <= from + 20; j++)
     {
      if(dir > 0 && r[j + 1].high < r[j - 1].low && price >= r[j + 1].high && price <= r[j - 1].low)
        {
         bool filled = false;
         for(int x = j - 2; x >= 1; x--) if(r[x].low <= r[j + 1].high) { filled = true; break; }
         if(!filled) return true;
        }
      if(dir < 0 && r[j + 1].low > r[j - 1].high && price <= r[j + 1].low && price >= r[j - 1].high)
        {
         bool filled = false;
         for(int x = j - 2; x >= 1; x--) if(r[x].high >= r[j + 1].low) { filled = true; break; }
         if(!filled) return true;
        }
     }
   return false;
  }

void UpdateBox(void)
  {
   if(g_bias.dir == 0) return;
   MqlRates w[];
   ArraySetAsSeries(w, true);
   int k = InpSwingStrength;
   int n = CopyRates(_Symbol, InpWeaknessTF, 0, InpSwingLookback + 2 * k + 5, w);
   if(n < 2 * k + 6) return;

   //--- an untriggered box expires
   if(g_box.active)
     {
      int age = iBarShift(_Symbol, InpWeaknessTF, g_box.wTime, false);
      if(age > InpBoxMaxBars) KillBox("expired");
     }
   if(w[1].time <= g_bias.time) return;                     // weakness must come after the direction candle

   int d = g_bias.dir;
   MqlRates c = w[1];
   //--- favourable side of the 4H line, not beyond the protected extreme
   if(d > 0 && !(c.low < g_bias.ref && c.low > g_bias.protect)) return;
   if(d < 0 && !(c.high > g_bias.ref && c.high < g_bias.protect)) return;

   for(int s = k + 2; s < n - k; s++)
     {
      if(d > 0 && SwingLow(w, s, k, n))
        {
         double lv = w[s].low;
         if(c.low < lv && c.close > lv && c.time != g_usedBox)
           {
            if(g_box.active) KillBox("replaced by a newer rectangle");
            g_box.active = true; g_box.dir = 1; g_box.top = lv; g_box.bot = c.low;
            g_box.wTime = c.time; g_box.ready = c.time + PeriodSeconds(InpWeaknessTF);
            g_box.fvg = InFVG(w, n, 1, lv, s);
            PrintFormat("BULL rectangle %.2f-%.2f (swept M15 low %.2f)%s", g_box.bot, g_box.top, lv, (g_box.fvg ? " [FVG]" : ""));
            DrawBox(g_box, false);
           }
         return;
        }
      if(d < 0 && SwingHigh(w, s, k, n))
        {
         double lv = w[s].high;
         if(c.high > lv && c.close < lv && c.time != g_usedBox)
           {
            if(g_box.active) KillBox("replaced by a newer rectangle");
            g_box.active = true; g_box.dir = -1; g_box.top = c.high; g_box.bot = lv;
            g_box.wTime = c.time; g_box.ready = c.time + PeriodSeconds(InpWeaknessTF);
            g_box.fvg = InFVG(w, n, -1, lv, s);
            PrintFormat("BEAR rectangle %.2f-%.2f (swept M15 high %.2f)%s", g_box.bot, g_box.top, lv, (g_box.fvg ? " [FVG]" : ""));
            DrawBox(g_box, false);
           }
         return;
        }
     }
  }

//+------------------------------------------------------------------+
//| Orders                                                           |
//+------------------------------------------------------------------+
bool OpenTrade(const int dir)
  {
   double pt    = Pt();
   double price = (dir > 0) ? Ask() : Bid();
   double sl    = (dir > 0) ? g_box.bot - InpSLBufferPts * pt : g_box.top + InpSLBufferPts * pt;
   double minD  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * pt;
   if(dir > 0 && price - sl < minD) sl = price - minD - pt;
   if(dir < 0 && sl - price < minD) sl = price + minD + pt;
   double risk = MathAbs(price - sl);
   if(risk <= 0.0) return false;
   double tp = (dir > 0) ? price + InpRR * risk : price - InpRR * risk;
   if(InpTPMode == TP_CANDLE_TARGET)
     {
      double dist = (dir > 0) ? g_bias.target - price : price - g_bias.target;
      if(dist >= InpMinRR * risk) tp = g_bias.target;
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
   PrintFormat("%s %.2f @ %.2f  SL %.2f  TP %.2f  (rectangle %.2f-%.2f%s%s)", (dir > 0 ? "BUY" : "SELL"), lots, price, sl, tp,
               g_box.bot, g_box.top, (g_bias.hp ? ", HP" : ""), (g_box.fvg ? ", FVG" : ""));
   return true;
  }

//+------------------------------------------------------------------+
//| Management: BE at 1R, then entry-TF swing / ATR trailing         |
//+------------------------------------------------------------------+
double LastEntrySwing(const int dir)
  {
   MqlRates l[];
   ArraySetAsSeries(l, true);
   int n = CopyRates(_Symbol, InpEntryTF, 0, 80, l);
   if(n < 2 * InpEntrySwing + 3) return 0.0;
   for(int s = InpEntrySwing + 1; s < n - InpEntrySwing; s++)
     {
      if(dir > 0 && SwingLow(l, s, InpEntrySwing, n))  return l[s].low;
      if(dir < 0 && SwingHigh(l, s, InpEntrySwing, n)) return l[s].high;
     }
   return 0.0;
  }

void ManagePositions(void)
  {
   double pt     = Pt();
   double stopsD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * pt;
   double frzD   = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * pt;
   double atr = 0.0;
   double buf[];
   ArraySetAsSeries(buf, true);
   if(g_atrHandle != INVALID_HANDLE && CopyBuffer(g_atrHandle, 0, 1, 1, buf) == 1) atr = buf[0];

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
      string gv = GVName(tk);
      double R  = GlobalVariableCheck(gv) ? GlobalVariableGet(gv) : 0.0;
      if(R <= 0.0)
        {
         if(dir > 0 ? (sl >= open) : (sl <= open)) continue;
         R = MathAbs(open - sl);
         GlobalVariableSet(gv, R);
        }
      double px   = (dir > 0) ? Bid() : Ask();
      double prof = (dir > 0) ? px - open : open - px;
      if(prof < R) continue;

      double be    = (dir > 0) ? open + InpBEBufferPts * pt : open - InpBEBufferPts * pt;
      double newSL = be;
      bool   atBE  = (dir > 0) ? (sl >= be - pt * 0.5) : (sl <= be + pt * 0.5);
      if(atBE)
        {
         double cand = (dir > 0) ? -DBL_MAX : DBL_MAX;
         if(atr > 0.0 && InpTrailATR > 0.0) cand = (dir > 0) ? px - InpTrailATR * atr : px + InpTrailATR * atr;
         double sw = LastEntrySwing(dir);
         if(sw > 0.0)
           {
            double swSL = (dir > 0) ? sw - InpSLBufferPts * pt : sw + InpSLBufferPts * pt;
            cand = (dir > 0) ? MathMax(cand, swSL) : MathMin(cand, swSL);
           }
         if(cand == DBL_MAX || cand == -DBL_MAX) continue;
         newSL = (dir > 0) ? MathMax(be, cand) : MathMin(be, cand);
        }
      if(dir > 0 && px - newSL < stopsD) newSL = px - stopsD - pt;
      if(dir < 0 && newSL - px < stopsD) newSL = px + stopsD + pt;
      newSL = Np(newSL);
      bool better = (dir > 0) ? (newSL > sl + pt * 0.5) : (newSL < sl - pt * 0.5);
      if(!better || MathAbs(px - sl) <= frzD) continue;
      if(!trade.PositionModify(tk, newSL, tp))
         PrintFormat("Modify #%I64u failed: %u %s", tk, trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
  }

//+------------------------------------------------------------------+
//| Init / deinit                                                    |
//+------------------------------------------------------------------+
int OnInit(void)
  {
   if(!(PeriodSeconds(InpBiasTF) > PeriodSeconds(InpWeaknessTF) && PeriodSeconds(InpWeaknessTF) > PeriodSeconds(InpEntryTF)))
     {
      Print("Timeframes must be Bias > Weakness > Entry (e.g. H4 > M15 > M1).");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpBiasMaxBars < 1 || InpDecisivePts < 0 || InpSwingStrength < 1 || InpSwingLookback < 5 || InpBoxMaxBars < 1 ||
      InpEntrySwing < 1 || InpRiskPercent <= 0.0 || InpFixedLots <= 0.0 || InpRR <= 0.0 || InpMinRR < 0.0 ||
      InpSLBufferPts < 0 || InpBEBufferPts < 0 || InpTrailATR < 0.0 || InpMaxSpreadPts <= 0 || InpMaxPositions < 1)
     {
      Print("Invalid input value - check the inputs.");
      return INIT_PARAMETERS_INCORRECT;
     }
   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints((ulong)InpSlippagePts);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.LogLevel(LOG_LEVEL_ERRORS);
   g_atrHandle = iATR(_Symbol, InpEntryTF, 14);
   if(g_atrHandle == INVALID_HANDLE)
     {
      Print("ATR handle failed, error ", GetLastError());
      return INIT_FAILED;
     }
   ZeroMemory(g_bias);
   ZeroMemory(g_box);
   g_usedBox = 0; g_lastBar = 0; g_lastWBar = 0; g_day = -1;
   DailyReset();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   if(g_atrHandle != INVALID_HANDLE) IndicatorRelease(g_atrHandle);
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
   ManagePositions();

   datetime bt = iTime(_Symbol, InpEntryTF, 0);
   if(bt == 0 || bt == g_lastBar) return;                  // new entry-TF bar gate
   g_lastBar = bt;

   datetime wt = iTime(_Symbol, InpWeaknessTF, 0);
   if(wt != g_lastWBar)                                     // new weakness-TF bar: bias + rectangle
     {
      g_lastWBar = wt;
      UpdateBias();
      UpdateBox();
     }
   if(!g_box.active || g_bias.dir == 0) return;

   MqlRates m[];
   ArraySetAsSeries(m, true);
   if(CopyRates(_Symbol, InpEntryTF, 0, 3, m) != 3) return;
   if(m[1].time < g_box.ready) return;                      // only after the rectangle candle closed

   int d = g_box.dir;
   //--- invalid: closed beyond the protected extreme
   if(d > 0 && m[1].close < g_bias.protect) { KillBox("protected low broken"); return; }
   if(d < 0 && m[1].close > g_bias.protect) { KillBox("protected high broken"); return; }

   bool trig = (d > 0) ? (m[1].close > g_box.top && m[1].close > m[1].open && m[2].close <= g_box.top)
                       : (m[1].close < g_box.bot && m[1].close < m[1].open && m[2].close >= g_box.bot);
   if(!trig || !canTrade) return;
   long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spr > InpMaxSpreadPts) { PrintFormat("Spread %d > %d - entry skipped.", (int)spr, InpMaxSpreadPts); return; }
   if(CountPositions() >= InpMaxPositions) return;
   if(OpenTrade(d)) KillBox("traded (single use)");
  }
//+------------------------------------------------------------------+
