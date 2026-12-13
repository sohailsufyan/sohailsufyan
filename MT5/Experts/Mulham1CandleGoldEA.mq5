//+------------------------------------------------------------------+
//|                                       Mulham1CandleGoldEA.mq5    |
//|  "1-Candle" Gold scalping (educational / Strategy Tester use)    |
//+------------------------------------------------------------------+
//  WHAT IT DOES (XAUUSD, chart M1 with HTF M15, or chart M5 with HTF H1)
//   1. HTF fresh Break of Structure (BOS): a closed HTF candle with a clean
//      body (body >= InpBodyPct of its range) is the FIRST close beyond the
//      most recent confirmed HTF fractal swing high (buy) / low (sell).
//      Wick-only breaks do not count. The BOS must be at most InpZoneMaxAge
//      HTF bars old.
//   2. Engulfed-candle zone: inside the impulse leg (from the leg's extreme
//      up to the BOS candle) find a strong momentum candle that engulfs the
//      bodies of 1-3 small opposite-colour candles right before it and closes
//      beyond their highs (buy) / lows (sell). The small candles' High/Low is
//      the single-use POI zone. If any HTF bar after the BOS already traded
//      into it, it is mitigated and ignored.
//   3. First tap: the first time price returns into the zone it is marked
//      tapped (mitigated). The zone is used for one trade only.
//   4. LTF trigger on the chart timeframe (either one, OR logic), checked at
//      each new chart bar, market order sent at once:
//        A) MSS: the last closed bar closes beyond the most recent confirmed
//           counter-trend swing (first close beyond it);
//        B) engulfing: strong pro-trend candle engulfing the previous
//           opposite candle, with the pair trading inside the zone.
//      A close beyond the far side of the zone kills it (no trade). After the
//      tap the trigger must come within InpConfirmBars chart bars.
//  RISK / EXITS
//   SL just beyond the zone extreme (+ InpSLBufferPts), TP = InpRR x risk.
//   At 1R profit SL goes to entry + InpBEBufferPts (commission buffer).
//   After break-even SL trails behind the latest chart-TF swing or
//   price - ATR x InpTrailATR, whichever is tighter, only ever forward.
//  PROTECTION (on by default): max open positions, max spread, daily loss %
//   (no new entries until the next server day), equity stop % from the
//   day-start equity (closes this EA's positions), close-all switch,
//   free-margin check before every order.
//  NEVER: martingale, grid, averaging, hedging. Nothing here guarantees
//   profit. Use it in the Strategy Tester ("Every tick based on real ticks")
//   and on demo first.
//+------------------------------------------------------------------+
#property copyright "Educational EA"
#property version   "1.00"
#property description "1-Candle Gold scalping: HTF fresh BOS -> engulfed candle zone -> first tap -> LTF MSS / engulfing."

#include <Trade/Trade.mqh>

enum ENUM_LOT_MODE
  {
   LOT_RISK_PERCENT = 0,   // Risk % of balance
   LOT_FIXED        = 1    // Fixed lots
  };

input group "Timeframes"
input ENUM_TIMEFRAMES InpHTF          = PERIOD_M15;  // HTF (M15 for an M1 chart, H1 for an M5 chart)

input group "Risk"
input ENUM_LOT_MODE   InpLotMode      = LOT_RISK_PERCENT; // Lot mode
input double          InpRiskPercent  = 1.0;   // Risk % per trade (risk mode)
input double          InpFixedLots    = 0.10;  // Fixed lots (fixed mode)
input double          InpRR           = 3.0;   // Take-profit in R (risk multiples)
input int             InpSLBufferPts  = 30;    // SL buffer beyond the zone (points)
input int             InpBEBufferPts  = 20;    // Break-even buffer / commission (points)
input double          InpTrailATR     = 1.5;   // Trail distance = ATR(14) x this (chart TF)

input group "Pattern"
input int             InpHTFSwing     = 2;     // HTF fractal strength (bars each side)
input int             InpLTFSwing     = 2;     // Chart-TF fractal strength (bars each side)
input double          InpBodyPct      = 0.55;  // Strong candle: body >= this part of the range
input int             InpZoneMaxAge   = 40;    // Max age of the BOS (HTF bars)
input int             InpConfirmBars  = 30;    // Bars after the tap to wait for the trigger

input group "Protection"
input long            InpMagic        = 880100; // Magic number
input int             InpMaxSpreadPts = 50;     // Max spread (points)
input int             InpSlippagePts  = 30;     // Slippage (points)
input int             InpMaxPositions = 1;      // Max open positions (this EA)
input double          InpMaxDailyLoss = 3.0;    // Max daily loss % (0 = off)
input double          InpEquityStop   = 10.0;   // Equity stop % from day start (0 = off)
input bool            InpCloseAll     = false;  // Close all this EA's positions now

input group "Visual"
input bool            InpDrawZones    = true;   // Draw zones (rectangles)

#define OBJ_PREFIX "M1C_"
#define HTF_BARS   160
#define LTF_BARS   80
#define COMMENT_TXT "Mulham_1Candle_Gold"

CTrade trade;

struct Zone
  {
   bool     active;
   bool     tapped;
   double   top;
   double   bot;
   datetime t0;        // time of the engulfing (momentum) HTF candle
   datetime tBos;      // time of the BOS HTF candle
   datetime tapTime;
   int      barsSinceTap;
  };

Zone     g_zone[2];            // 0 = buy zone, 1 = sell zone
datetime g_usedT0[2];          // last zone already used / killed (never re-armed)
int      g_atrHandle = INVALID_HANDLE;
datetime g_lastBar   = 0;
int      g_day       = -1;
double   g_dayEquity = 0.0;
bool     g_dayBlocked = false;

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double Pt(void)  { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }
double Bid(void) { return SymbolInfoDouble(_Symbol, SYMBOL_BID); }
double Ask(void) { return SymbolInfoDouble(_Symbol, SYMBOL_ASK); }
double Np(const double p) { return NormalizeDouble(p, _Digits); }

double Body(const MqlRates &r)  { return MathAbs(r.close - r.open); }
double Range(const MqlRates &r) { return r.high - r.low; }
bool   Bull(const MqlRates &r)  { return r.close > r.open; }
bool   Bear(const MqlRates &r)  { return r.close < r.open; }
bool   Strong(const MqlRates &r) { double rg = Range(r); return (rg > 0.0 && Body(r) >= InpBodyPct * rg); }

// Fractal swing on a series array (index 0 = newest). Only bars with k closed bars on the right count.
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

//+------------------------------------------------------------------+
//| Lot size                                                         |
//+------------------------------------------------------------------+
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
   double riskMoney = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0;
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
     }
  }

bool ProtectionOK(void)
  {
   if(g_dayEquity <= 0.0) return true;
   double eq   = AccountInfoDouble(ACCOUNT_EQUITY);
   double loss = (g_dayEquity - eq) / g_dayEquity * 100.0;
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
//| Step 1 + 2: find the freshest HTF BOS and its engulfed-candle    |
//| zone. dir = +1 buy, -1 sell. Returns false if nothing valid.     |
//+------------------------------------------------------------------+
bool FindZone(const int dir, const MqlRates &r[], const int n, Zone &z)
  {
   int k = InpHTFSwing;
   for(int b = 1; b <= InpZoneMaxAge && b < n - 2 * k - 2; b++)
     {
      const MqlRates cb = r[b];
      if(dir > 0 ? !Bull(cb) : !Bear(cb)) continue;
      if(!Strong(cb)) continue;

      //--- most recent swing confirmed before the BOS candle
      int s = -1;
      for(int i = b + k + 1; i < n - k; i++)
         if(dir > 0 ? SwingHigh(r, i, k, n) : SwingLow(r, i, k, n)) { s = i; break; }
      if(s < 0) continue;
      double level = (dir > 0) ? r[s].high : r[s].low;
      if(dir > 0 ? (cb.close <= level) : (cb.close >= level)) continue;

      //--- first body close beyond the level (fresh BOS, not an old one)
      bool older = false;
      for(int i = b + 1; i < s; i++)
         if(dir > 0 ? (r[i].close > level) : (r[i].close < level)) { older = true; break; }
      if(older) continue;

      //--- impulse leg origin: extreme between the swing and the BOS candle
      int o = b;
      for(int i = b; i <= s; i++)
         if(dir > 0 ? (r[i].low < r[o].low) : (r[i].high > r[o].high)) o = i;

      //--- engulfing inside the leg, newest first
      for(int m = b; m < o; m++)
        {
         const MqlRates cm = r[m];
         if(dir > 0 ? !Bull(cm) : !Bear(cm)) continue;
         if(!Strong(cm)) continue;
         double gHi = -DBL_MAX, gLo = DBL_MAX, bTop = -DBL_MAX, bBot = DBL_MAX;
         int c = 0;
         for(int j = m + 1; j <= m + 3 && j <= o; j++)
           {
            const MqlRates cj = r[j];
            if(dir > 0 ? !Bear(cj) : !Bull(cj)) break;
            if(Body(cj) > 0.6 * Body(cm)) break;
            gHi = MathMax(gHi, cj.high);  gLo = MathMin(gLo, cj.low);
            bTop = MathMax(bTop, MathMax(cj.open, cj.close));
            bBot = MathMin(bBot, MathMin(cj.open, cj.close));
            c++;
           }
         if(c == 0) continue;
         bool engulf = (dir > 0) ? (cm.close > gHi && cm.open <= bBot) : (cm.close < gLo && cm.open >= bTop);
         if(!engulf) continue;

         //--- unmitigated: no HTF bar after the BOS traded into the zone
         bool mitigated = false;
         for(int i = b - 1; i >= 1; i--)
            if(dir > 0 ? (r[i].low <= gHi) : (r[i].high >= gLo)) { mitigated = true; break; }
         if(mitigated) break;

         z.active = true; z.tapped = false; z.top = gHi; z.bot = gLo;
         z.t0 = cm.time; z.tBos = cb.time; z.tapTime = 0; z.barsSinceTap = 0;
         return true;
        }
     }
   return false;
  }

//+------------------------------------------------------------------+
//| Chart objects                                                    |
//+------------------------------------------------------------------+
void DrawZone(const int d, const Zone &z)
  {
   if(!InpDrawZones || (MQLInfoInteger(MQL_TESTER) != 0 && MQLInfoInteger(MQL_VISUAL_MODE) == 0)) return;
   string nm = OBJ_PREFIX + (d == 0 ? "BUY_" : "SELL_") + IntegerToString((long)z.t0);
   datetime t2 = TimeCurrent() + PeriodSeconds(InpHTF) * 4;
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_RECTANGLE, 0, z.t0, z.top, t2, z.bot);
      ObjectSetInteger(0, nm, OBJPROP_FILL, true);
      ObjectSetInteger(0, nm, OBJPROP_BACK, true);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, t2);
   color c = z.tapped ? clrDimGray : (d == 0 ? C'20,90,60' : C'110,30,30');
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
  }

void FreezeZone(const int d, const Zone &z)
  {
   string nm = OBJ_PREFIX + (d == 0 ? "BUY_" : "SELL_") + IntegerToString((long)z.t0);
   if(ObjectFind(0, nm) < 0) return;
   ObjectSetInteger(0, nm, OBJPROP_TIME, 1, TimeCurrent());
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clrDimGray);
  }

void KillZone(const int d, const string why)
  {
   if(!g_zone[d].active) return;
   g_usedT0[d] = g_zone[d].t0;
   g_zone[d].active = false;
   FreezeZone(d, g_zone[d]);
   if(why != "") PrintFormat("%s zone %.2f-%.2f closed: %s", (d == 0 ? "Buy" : "Sell"), g_zone[d].bot, g_zone[d].top, why);
  }

//+------------------------------------------------------------------+
//| Step 4: LTF trigger on the last closed chart bar                 |
//+------------------------------------------------------------------+
bool Trigger(const int dir, const MqlRates &l[], const int n, const Zone &z, string &how)
  {
   const MqlRates b1 = l[1], b2 = l[2];
   //--- A) market structure shift
   int k = InpLTFSwing;
   for(int s = k + 2; s < n - k && s <= 40; s++)
     {
      if(dir > 0 ? SwingHigh(l, s, k, n) : SwingLow(l, s, k, n))
        {
         double lv = (dir > 0) ? l[s].high : l[s].low;
         bool brk  = (dir > 0) ? (b1.close > lv && b2.close <= lv && Bull(b1))
                               : (b1.close < lv && b2.close >= lv && Bear(b1));
         if(brk) { how = "MSS"; return true; }
         break;                                   // only the most recent swing
        }
     }
   //--- B) nested engulfing out of the zone
   bool inZone = (dir > 0) ? (MathMin(b1.low, b2.low) <= z.top) : (MathMax(b1.high, b2.high) >= z.bot);
   if(inZone && Strong(b1))
     {
      bool eng = (dir > 0) ? (Bull(b1) && Bear(b2) && b1.close >= b2.open && b1.open <= b2.close)
                           : (Bear(b1) && Bull(b2) && b1.close <= b2.open && b1.open >= b2.close);
      if(eng) { how = "ENGULF"; return true; }
     }
   return false;
  }

bool OpenTrade(const int dir, const Zone &z, const string how)
  {
   double pt    = Pt();
   double price = (dir > 0) ? Ask() : Bid();
   double sl    = (dir > 0) ? z.bot - InpSLBufferPts * pt : z.top + InpSLBufferPts * pt;
   double minD  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * pt;
   if(dir > 0 && price - sl < minD) sl = price - minD - pt;
   if(dir < 0 && sl - price < minD) sl = price + minD + pt;
   double risk = MathAbs(price - sl);
   if(risk <= 0.0) return false;
   double tp = (dir > 0) ? price + InpRR * risk : price - InpRR * risk;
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
   PrintFormat("%s %.2f @ %.2f  SL %.2f  TP %.2f  (zone %.2f-%.2f, trigger %s)",
               (dir > 0 ? "BUY" : "SELL"), lots, price, sl, tp, z.bot, z.top, how);
   return true;
  }

//+------------------------------------------------------------------+
//| Trade management: break-even at 1R, then swing / ATR trailing    |
//+------------------------------------------------------------------+
double LastLTFSwing(const int dir)
  {
   MqlRates l[];
   ArraySetAsSeries(l, true);
   int n = CopyRates(_Symbol, PERIOD_CURRENT, 0, LTF_BARS, l);
   if(n < 2 * InpLTFSwing + 3) return 0.0;
   for(int s = InpLTFSwing + 1; s < n - InpLTFSwing; s++)
     {
      if(dir > 0 && SwingLow(l, s, InpLTFSwing, n))  return l[s].low;
      if(dir < 0 && SwingHigh(l, s, InpLTFSwing, n)) return l[s].high;
     }
   return 0.0;
  }

void ManagePositions(void)
  {
   double pt     = Pt();
   double stopsD = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * pt;
   double frzD   = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * pt;
   double atr    = 0.0;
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
      if(tp <= 0.0 || InpRR <= 0.0) continue;
      double R    = MathAbs(tp - open) / InpRR;       // initial risk distance
      double px   = (dir > 0) ? Bid() : Ask();
      double prof = (dir > 0) ? px - open : open - px;
      if(R <= 0.0 || prof < R) continue;

      double be   = (dir > 0) ? open + InpBEBufferPts * pt : open - InpBEBufferPts * pt;
      double newSL = be;
      bool   atBE = (dir > 0) ? (sl >= be - pt * 0.5) : (sl > 0.0 && sl <= be + pt * 0.5);
      if(atBE)
        {
         double cand = (dir > 0) ? -DBL_MAX : DBL_MAX;
         if(atr > 0.0 && InpTrailATR > 0.0) cand = (dir > 0) ? px - InpTrailATR * atr : px + InpTrailATR * atr;
         double sw = LastLTFSwing(dir);
         if(sw > 0.0)
           {
            double swSL = (dir > 0) ? sw - InpSLBufferPts * pt : sw + InpSLBufferPts * pt;
            cand = (dir > 0) ? MathMax(cand, swSL) : MathMin(cand, swSL);   // tighter of the two
           }
         if(cand == DBL_MAX || cand == -DBL_MAX) continue;
         newSL = (dir > 0) ? MathMax(be, cand) : MathMin(be, cand);
        }
      //--- broker distances
      if(dir > 0 && px - newSL < stopsD) newSL = px - stopsD - pt;
      if(dir < 0 && newSL - px < stopsD) newSL = px + stopsD + pt;
      newSL = Np(newSL);
      bool better = (dir > 0) ? (newSL > sl + pt * 0.5) : (sl <= 0.0 || newSL < sl - pt * 0.5);
      if(!better) continue;
      if(sl > 0.0 && MathAbs(px - sl) <= frzD) continue;
      if(!trade.PositionModify(tk, newSL, tp))
         PrintFormat("Modify #%I64u failed: %u %s", tk, trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
  }

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit(void)
  {
   if(PeriodSeconds(InpHTF) <= PeriodSeconds(PERIOD_CURRENT))
     {
      Print("HTF must be higher than the chart timeframe (M15 for M1, H1 for M5).");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpRiskPercent <= 0.0 || InpFixedLots <= 0.0 || InpRR <= 0.0 || InpHTFSwing < 1 || InpLTFSwing < 1 ||
      InpBodyPct <= 0.0 || InpBodyPct >= 1.0 || InpZoneMaxAge < 2 || InpConfirmBars < 1 || InpMaxPositions < 1 ||
      InpMaxSpreadPts <= 0 || InpSLBufferPts < 0 || InpBEBufferPts < 0 || InpTrailATR < 0.0)
     {
      Print("Invalid input value - check the inputs.");
      return INIT_PARAMETERS_INCORRECT;
     }
   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints((ulong)InpSlippagePts);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.LogLevel(LOG_LEVEL_ERRORS);

   g_atrHandle = iATR(_Symbol, PERIOD_CURRENT, 14);
   if(g_atrHandle == INVALID_HANDLE)
     {
      Print("ATR handle failed, error ", GetLastError());
      return INIT_FAILED;
     }
   for(int d = 0; d < 2; d++) { g_zone[d].active = false; g_zone[d].t0 = 0; g_usedT0[d] = 0; }
   g_lastBar = 0;
   g_day = -1;
   DailyReset();
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   if(g_atrHandle != INVALID_HANDLE) IndicatorRelease(g_atrHandle);
   ObjectsDeleteAll(0, OBJ_PREFIX);
  }

//+------------------------------------------------------------------+
//| Expert tick                                                      |
//+------------------------------------------------------------------+
void OnTick(void)
  {
   DailyReset();
   if(InpCloseAll) { CloseAllMine("close-all switch"); return; }
   bool canTrade = ProtectionOK();

   ManagePositions();                                   // every tick

   //--- first tap, live (every tick)
   for(int d = 0; d < 2; d++)
     {
      if(!g_zone[d].active || g_zone[d].tapped) continue;
      bool tap = (d == 0) ? (Bid() <= g_zone[d].top) : (Ask() >= g_zone[d].bot);
      if(tap) { g_zone[d].tapped = true; g_zone[d].tapTime = TimeCurrent(); g_zone[d].barsSinceTap = 0; DrawZone(d, g_zone[d]); }
     }

   //--- new chart bar gate
   datetime bt = iTime(_Symbol, PERIOD_CURRENT, 0);
   if(bt == 0 || bt == g_lastBar) return;
   g_lastBar = bt;

   MqlRates h[], l[];
   ArraySetAsSeries(h, true);
   ArraySetAsSeries(l, true);
   int nh = CopyRates(_Symbol, InpHTF, 0, HTF_BARS, h);
   int nl = CopyRates(_Symbol, PERIOD_CURRENT, 0, LTF_BARS, l);
   if(nh < 2 * InpHTFSwing + 10 || nl < 2 * InpLTFSwing + 10) return;

   //--- steps 1-2: arm the newest fresh zone per side
   for(int d = 0; d < 2; d++)
     {
      if(g_zone[d].active && g_zone[d].tapped) continue;      // a tapped zone waits for its trigger
      Zone z;
      ZeroMemory(z);
      if(FindZone(d == 0 ? 1 : -1, h, nh, z) && z.t0 != g_usedT0[d] && z.t0 != g_zone[d].t0)
        {
         if(g_zone[d].active) FreezeZone(d, g_zone[d]);
         g_zone[d] = z;
         PrintFormat("%s zone armed %.2f-%.2f (BOS %s)", (d == 0 ? "Buy" : "Sell"), z.bot, z.top, TimeToString(z.tBos));
        }
      if(g_zone[d].active)
        {
         int age = iBarShift(_Symbol, InpHTF, g_zone[d].tBos, false);
         if(!g_zone[d].tapped && age > InpZoneMaxAge) KillZone(d, "expired before the tap");
        }
      if(g_zone[d].active) DrawZone(d, g_zone[d]);
     }

   //--- steps 3-4: tapped zones wait for the LTF trigger
   for(int d = 0; d < 2; d++)
     {
      if(!g_zone[d].active || !g_zone[d].tapped) continue;
      int dir = (d == 0) ? 1 : -1;
      if(dir > 0 ? (l[1].close < g_zone[d].bot) : (l[1].close > g_zone[d].top)) { KillZone(d, "closed through the zone"); continue; }
      g_zone[d].barsSinceTap++;
      if(g_zone[d].barsSinceTap > InpConfirmBars) { KillZone(d, "no trigger in time"); continue; }

      string how = "";
      if(!Trigger(dir, l, nl, g_zone[d], how)) continue;
      if(!canTrade) { KillZone(d, "daily protection active"); continue; }
      long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
      if(spr > InpMaxSpreadPts) { PrintFormat("Spread %d > %d - entry skipped.", (int)spr, InpMaxSpreadPts); continue; }
      if(CountPositions() >= InpMaxPositions) continue;
      if(OpenTrade(dir, g_zone[d], how)) KillZone(d, "used (single-use zone)");
     }
  }
//+------------------------------------------------------------------+
