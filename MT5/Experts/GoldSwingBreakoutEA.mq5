//+------------------------------------------------------------------+
//|                                          GoldSwingBreakoutEA.mq5 |
//|   XAUUSD H1 + H4 breakout swing trader with built-in fast recovery |
//+------------------------------------------------------------------+
#property copyright "sohailsufyan"
#property version   "1.00"
#property description "H1/H4 range breakout swings (closed candle, trend + strength filters) with partial profit,"
#property description "server-side breakeven/trailing, and fast recovery: hedge on failed breakout, hedge DCA,"
#property description "trend-aware hedge banking and a cycle exit that closes everything together only in profit."

/*
 =====================================================================
  ENTRY - H1 and H4 engines (each on its own closed candle)
 =====================================================================
  Range = highest high / lowest low of the last N closed candles before the signal
  candle (H1: 24 = one day, H4: 30 = one week).
  BUY  when the closed candle:
       - closes above range high + buffer (ATR x InpBufferATR)
       - is bullish with body >= InpMinBodyPct % of its range (strong close)
       - is not a news spike (candle range <= InpMaxBreakATR x ATR)
       - trend on that TF is up (EMA fast > EMA slow); H1 also needs H4 up
  SELL is the mirror. Max one open swing per TF per direction.
  Every entry remembers its breakout level, TF and ATR (terminal global variables).

 =====================================================================
  SWING EXITS (always in profit)
 =====================================================================
  - Partial: at InpTP1ATR x ATR in favour, close InpPartialPct %.
  - Breakeven: at InpBEAfterATR x ATR, SL is placed at entry +/- InpBELockUSD on the
    BROKER SERVER (works even if the laptop sleeps).
  - Trailing: then SL follows price at InpTrailATR x ATR (server-side, profit only).

 =====================================================================
  FAST RECOVERY (no stop loss on a failed breakout)
 =====================================================================
  1) Failure detection: a closed candle on the trade's TF closes back inside the
     range (beyond the breakout level by InpFailBufferATR x ATR), or price goes
     InpHardAdverseATR x ATR against the entry. Only trades without a breakeven SL
     can fail.
  2) Hedge at once: opposite trade = failed lots x InpHedgeRatio (no trend wait).
  3) Hedge DCA: every InpHedgeStepATR x ATR(H1) further against -> +InpHedgeAddRatio,
     up to InpHedgeMaxRatio. New failures top the hedge back up.
  4) Hedge bank: hedge profit >= InpBankStartUSD arms a trend-aware trailing
     (H1 + H4 trend with the hedge = loose, mixed = medium, turned = tight).
     Also closes when the trend turns back to the main side and hedge profit >= half
     the start. Only ever closes the hedge in profit. Cooldown afterwards.
  5) Cycle exit: while any trade is in recovery, cycle P/L = floating of all swing
     trades + hedges + every swing/hedge deal CLOSED since the cycle start (partials,
     trailed winners, banked hedges). When the cycle reaches InpCycleStartUSD, a
     trend-aware trailing starts; when it is hit, ALL swing trades and hedges close
     together - always in profit. Losing trades are never closed on their own.

  Magic: InpMagic (swings), InpHedgeMagic (hedges). Other EAs are never touched.
  In the scalper's RecoveryHedgeManager set InpManageAll=false and
  InpWatchMagics=1001,2002,3003 so it does not manage these trades.
  No profit is guaranteed. Test on demo first.
*/

#include <Trade/Trade.mqh>
CTrade trade;

//=== INPUTS =========================================================
input group "General"
input long   InpMagic         = 5005;      // Swing trades magic
input long   InpHedgeMagic    = 5006;      // Hedge trades magic
input double InpLot           = 3.0;       // Lot per swing trade
input double InpMaxSpreadUSD  = 0.80;      // Max spread for new trades ($)
input int    InpDeviationPts  = 50;        // Max slippage (points)

input group "H1 breakout"
input bool   InpUseH1         = true;      // Trade H1 breakouts
input int    InpH1RangeBars   = 24;        // H1 range candles (24 = 1 day)

input group "H4 breakout"
input bool   InpUseH4         = true;      // Trade H4 breakouts
input int    InpH4RangeBars   = 30;        // H4 range candles (30 = 1 week)

input group "Breakout filters"
input double InpBufferATR     = 0.10;      // Close must be beyond the range by ATR x this
input double InpMinBodyPct    = 50.0;      // Breakout candle body >= this % of its range
input double InpMaxBreakATR   = 2.5;       // Skip spike candles larger than ATR x this
input int    InpTrendFast     = 21;        // Trend EMA fast (H1 and H4)
input int    InpTrendSlow     = 50;        // Trend EMA slow (H1 and H4)
input bool   InpNeedHTFAgree  = true;      // H1 trades need the H4 trend in the same direction
input int    InpATRPeriod     = 14;        // ATR period

input group "Swing exits (server-side, always in profit)"
input double InpTP1ATR        = 1.5;       // Partial profit at ATR x this in favour
input double InpPartialPct    = 50.0;      // % of the trade closed at the partial
input double InpBEAfterATR    = 1.0;       // Breakeven SL once ATR x this in favour
input double InpBELockUSD     = 1.0;       // Breakeven SL locks this $ price move
input double InpTrailATR      = 2.0;       // Trailing SL distance = ATR x this
input double InpTrailStepUSD  = 0.50;      // Move SL only when it improves by this $

input group "Fast recovery - hedge"
input double InpFailBufferATR = 0.20;      // Failed breakout: close back inside the level by ATR x this
input double InpHardAdverseATR= 2.0;       // Also failed when price is ATR x this against entry
input double InpHedgeRatio    = 0.7;       // First hedge = failed lots x this
input double InpHedgeStepATR  = 1.0;       // Hedge DCA every ATR(H1) x this further against
input double InpHedgeAddRatio = 0.15;      // Hedge DCA adds this ratio
input double InpHedgeMaxRatio = 1.0;       // Max hedge ratio (1.0 = full lock)

input group "Fast recovery - hedge bank (trend-aware trailing)"
input double InpBankStartUSD  = 1500.0;    // Hedge profit to arm hedge trailing ($)
input double InpBankGiveTrendPct   = 40.0; // Give-back % of peak: H1+H4 trend still with the hedge
input double InpBankGiveNeutralPct = 25.0; // Give-back % of peak: trend mixed
input double InpBankGiveAgainstPct = 12.0; // Give-back % of peak: trend turned against the hedge
input double InpBankMinGiveUSD = 400.0;    // Minimum give-back ($)
input bool   InpBankOnFlip    = true;      // Close hedge when trend turns back to the main side
input int    InpHedgeCooldownMin = 15;     // Minutes before a new hedge after banking

input group "Fast recovery - cycle exit (all together, only in profit)"
input double InpCycleStartUSD = 1000.0;    // Cycle P/L that starts the cycle trailing ($)
input double InpCycleGiveTrendPct   = 40.0;// Give-back % of peak: trend with the net side
input double InpCycleGiveNeutralPct = 30.0;// Give-back % of peak: trend mixed
input double InpCycleGiveAgainstPct = 15.0;// Give-back % of peak: trend against the net side
input double InpCycleMinGiveUSD = 300.0;   // Minimum give-back ($)

input group "Alerts & panel"
input bool   InpAlerts        = true;      // Pop-up alerts
input bool   InpPush          = true;      // Push notifications
input bool   InpShowPanel     = true;      // Panel + range lines

//=== GLOBALS ========================================================
#define PFX "GSB_"
int      g_hF1 = INVALID_HANDLE, g_hS1 = INVALID_HANDLE, g_hF4 = INVALID_HANDLE, g_hS4 = INVALID_HANDLE;
int      g_hA1 = INVALID_HANDLE, g_hA4 = INVALID_HANDLE;
datetime g_lastH1 = 0, g_lastH4 = 0, g_lastGVClean = 0;
datetime g_lastBank = 0;
double   g_hedgePeak = 0.0, g_hedgeLock = 0.0;
bool     g_cycOn = false;
double   g_cycPeak = 0.0, g_cycLock = 0.0, g_cycPL = 0.0, g_realized = 0.0;
datetime g_cycleStart = 0, g_lastHist = 0;
string   g_status = "Waiting for breakout";
double   g_h1Hi = 0, g_h1Lo = 0, g_h4Hi = 0, g_h4Lo = 0;

struct SState
  {
   double sBuy, sSell, sPL; int sCount;        // swing trades
   double fBuy, fSell; int fCount;             // failed (in recovery) swing trades
   double hBuy, hSell, hPL; int hCount;        // hedges
   double hLastPrice; long hLastMsc;
   bool   anyLoss;
  };
SState S;

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpLot <= 0.0 || InpH1RangeBars < 5 || InpH4RangeBars < 5)       { Print("Invalid lot / range"); return INIT_PARAMETERS_INCORRECT; }
   if(InpMagic == InpHedgeMagic)                                        { Print("Magics must differ"); return INIT_PARAMETERS_INCORRECT; }
   if(InpHedgeRatio <= 0.0 || InpHedgeMaxRatio < InpHedgeRatio)         { Print("Invalid hedge ratios"); return INIT_PARAMETERS_INCORRECT; }
   if(InpPartialPct < 0.0 || InpPartialPct >= 100.0)                    { Print("Partial % must be 0-99"); return INIT_PARAMETERS_INCORRECT; }
   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     { Print("Needs a HEDGING account"); return INIT_FAILED; }

   trade.SetDeviationInPoints(InpDeviationPts);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_hF1 = iMA(_Symbol, PERIOD_H1, InpTrendFast, 0, MODE_EMA, PRICE_CLOSE);
   g_hS1 = iMA(_Symbol, PERIOD_H1, InpTrendSlow, 0, MODE_EMA, PRICE_CLOSE);
   g_hF4 = iMA(_Symbol, PERIOD_H4, InpTrendFast, 0, MODE_EMA, PRICE_CLOSE);
   g_hS4 = iMA(_Symbol, PERIOD_H4, InpTrendSlow, 0, MODE_EMA, PRICE_CLOSE);
   g_hA1 = iATR(_Symbol, PERIOD_H1, InpATRPeriod);
   g_hA4 = iATR(_Symbol, PERIOD_H4, InpATRPeriod);
   if(g_hF1 == INVALID_HANDLE || g_hS1 == INVALID_HANDLE || g_hF4 == INVALID_HANDLE ||
      g_hS4 == INVALID_HANDLE || g_hA1 == INVALID_HANDLE || g_hA4 == INVALID_HANDLE)
     { Print("Indicator handle failed"); return INIT_FAILED; }

   if(!MQLInfoInteger(MQL_TESTER) && GlobalVariableCheck(GVCyc()))
      g_cycleStart = (datetime)(long)GlobalVariableGet(GVCyc());
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   int hs[6];
   hs[0] = g_hF1; hs[1] = g_hS1; hs[2] = g_hF4; hs[3] = g_hS4; hs[4] = g_hA1; hs[5] = g_hA4;
   for(int i = 0; i < 6; i++) if(hs[i] != INVALID_HANDLE) IndicatorRelease(hs[i]);
   ObjectsDeleteAll(0, PFX);
   Comment("");
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   //--- new closed candles: failure check + entries
   datetime t1 = iTime(_Symbol, PERIOD_H1, 0);
   if(t1 != 0 && t1 != g_lastH1)
     {
      bool first = (g_lastH1 == 0);                      // on attach: read ranges only, no stale entry
      g_lastH1 = t1;
      CheckFailures(PERIOD_H1);
      if(InpUseH1) TryBreakout(PERIOD_H1, InpH1RangeBars, !first);
     }
   datetime t4 = iTime(_Symbol, PERIOD_H4, 0);
   if(t4 != 0 && t4 != g_lastH4)
     {
      bool first = (g_lastH4 == 0);
      g_lastH4 = t4;
      CheckFailures(PERIOD_H4);
      if(InpUseH4) TryBreakout(PERIOD_H4, InpH4RangeBars, !first);
     }

   //--- per-trade management (partial, breakeven, trailing, hard-adverse failure)
   ManageSwings();

   //--- recovery
   Collect();
   if(CycleExit()) { Panel(); return; }
   if(HedgeBank()) { Panel(); return; }
   ManageHedge();

   if(TimeCurrent() - g_lastGVClean >= 60) { CleanGV(); g_lastGVClean = TimeCurrent(); }
   Panel();
  }

//+------------------------------------------------------------------+
//| Helpers: indicators, GV storage                                  |
//+------------------------------------------------------------------+
double Buf1(const int h)
  {
   double b[];
   if(CopyBuffer(h, 0, 1, 1, b) != 1) return 0.0;
   return b[0];
  }

int TFTrend(const ENUM_TIMEFRAMES tf)
  {
   double f = Buf1(tf == PERIOD_H4 ? g_hF4 : g_hF1), s = Buf1(tf == PERIOD_H4 ? g_hS4 : g_hS1);
   if(f <= 0.0 || s <= 0.0) return 0;
   return (f > s) ? 1 : (f < s ? -1 : 0);
  }

// +1 both H1 and H4 with dir, -1 both against, 0 mixed
int TrendScore(const int dir)
  {
   if(dir == 0) return 0;
   int a = TFTrend(PERIOD_H1), b = TFTrend(PERIOD_H4);
   if(a == dir && b == dir) return 1;
   if(a == -dir && b == -dir) return -1;
   return 0;
  }

double ATRof(const ENUM_TIMEFRAMES tf) { return Buf1(tf == PERIOD_H4 ? g_hA4 : g_hA1); }

string GVKey(const string k, const ulong t) { return StringFormat("GSB%I64d_%s_%I64u", InpMagic, k, t); }
string GVCyc() { return StringFormat("GSB%I64d_CYC_%s", InpMagic, _Symbol); }
double GVGet(const string k, const ulong t, const double def)
  {
   string n = GVKey(k, t);
   return GlobalVariableCheck(n) ? GlobalVariableGet(n) : def;
  }
void GVSet(const string k, const ulong t, const double v) { GlobalVariableSet(GVKey(k, t), v); }

void CleanGV()
  {
   string pre = StringFormat("GSB%I64d_", InpMagic);
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
     {
      string n = GlobalVariableName(i);
      if(StringFind(n, pre) != 0 || StringFind(n, "_CYC_") > 0) continue;
      int p = StringFind(n, "_", StringLen(pre));
      if(p < 0) continue;
      ulong t = (ulong)StringToInteger(StringSubstr(n, p + 1));
      if(t > 0 && !PositionSelectByTicket(t)) GlobalVariableDel(n);
     }
  }

double NormVol(const double v)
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

void Notify(const string msg)
  {
   string full = "[SWING " + _Symbol + "] " + msg;
   Print(full);
   if(MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_OPTIMIZATION)) return;
   if(InpAlerts) Alert(full);
   if(InpPush) SendNotification(full);
  }

bool SpreadOK()
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return false;
   return (tk.ask - tk.bid) <= InpMaxSpreadUSD;
  }

//+------------------------------------------------------------------+
//| ENTRY                                                             |
//+------------------------------------------------------------------+
bool HasOpenSwing(const ENUM_TIMEFRAMES tf, const int dir)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      int d = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      if(d == dir && (int)GVGet("TF", t, (double)PeriodSeconds(PERIOD_H1)) == PeriodSeconds(tf)) return true;
     }
   return false;
  }

void TryBreakout(const ENUM_TIMEFRAMES tf, const int rangeBars, const bool allowTrade)
  {
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, tf, 1, rangeBars + 1, r) != rangeBars + 1) return;   // r[0] = signal candle
   double hi = r[1].high, lo = r[1].low;
   for(int i = 2; i <= rangeBars; i++) { hi = MathMax(hi, r[i].high); lo = MathMin(lo, r[i].low); }
   if(tf == PERIOD_H1) { g_h1Hi = hi; g_h1Lo = lo; } else { g_h4Hi = hi; g_h4Lo = lo; }
   if(!allowTrade) return;

   double atr = ATRof(tf);
   if(atr <= 0.0) return;
   double rng  = r[0].high - r[0].low;
   double body = MathAbs(r[0].close - r[0].open);
   if(rng <= 0.0 || body / rng * 100.0 < InpMinBodyPct || rng > InpMaxBreakATR * atr) return;

   int dir = 0;
   double level = 0.0;
   if(r[0].close > hi + atr * InpBufferATR && r[0].close > r[0].open) { dir = 1;  level = hi; }
   else if(r[0].close < lo - atr * InpBufferATR && r[0].close < r[0].open) { dir = -1; level = lo; }
   if(dir == 0) return;

   if(TFTrend(tf) != dir) { Print(EnumToString(tf), " breakout skipped: trend not with it"); return; }
   if(tf == PERIOD_H1 && InpNeedHTFAgree && TFTrend(PERIOD_H4) != dir) { Print("H1 breakout skipped: H4 trend not with it"); return; }
   if(HasOpenSwing(tf, dir)) return;
   if(!SpreadOK()) { Print("Breakout skipped: spread too wide"); return; }

   trade.SetExpertMagicNumber((ulong)InpMagic);
   string tfs = (tf == PERIOD_H4) ? "H4" : "H1";
   string cmt = StringFormat("SW %s %s %.2f", tfs, dir > 0 ? "B" : "S", level);
   bool ok = (dir > 0) ? trade.Buy(NormVol(InpLot), _Symbol, 0.0, 0.0, 0.0, cmt)
                       : trade.Sell(NormVol(InpLot), _Symbol, 0.0, 0.0, 0.0, cmt);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     { Print("Swing order failed: ", rc, " ", trade.ResultRetcodeDescription()); return; }
   ulong pos = trade.ResultOrder();
   GVSet("LVL", pos, level);
   GVSet("TF",  pos, (double)PeriodSeconds(tf));
   GVSet("ATR", pos, atr);
   Notify(StringFormat("%s BREAKOUT %s %.2f lots | level %.2f | ATR %.2f", tfs, dir > 0 ? "BUY" : "SELL", InpLot, level, atr));
  }

//+------------------------------------------------------------------+
//| Per-trade management                                             |
//+------------------------------------------------------------------+
void ManageSwings()
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double stopsLvl = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      int    dir  = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double vol  = PositionGetDouble(POSITION_VOLUME);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      double pl   = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double atrE = GVGet("ATR", t, ATRof(PERIOD_H1));
      if(atrE <= 0.0) continue;
      double px   = (dir > 0) ? tk.bid : tk.ask;
      double move = (px - open) * dir;                        // $ price move in favour
      bool failed = GVGet("FAIL", t, 0.0) > 0.0;

      //--- hard adverse move -> failed (only while unprotected)
      if(!failed && sl == 0.0 && move <= -InpHardAdverseATR * atrE)
        {
         GVSet("FAIL", t, 1.0);
         Notify(StringFormat("Swing #%I64u FAILED (%.1f ATR against) -> recovery", t, -move / atrE));
         continue;
        }

      //--- partial profit (once)
      if(InpPartialPct > 0.0 && GVGet("P1", t, 0.0) == 0.0 && move >= InpTP1ATR * atrE && pl > 0.0)
        {
         double cl = NormVol(vol * InpPartialPct / 100.0);
         if(cl >= vmin && vol - cl >= vmin && trade.PositionClosePartial(t, cl, InpDeviationPts))
           {
            GVSet("P1", t, 1.0);
            Notify(StringFormat("Swing #%I64u partial %.2f lots closed in profit (+%.2f$ move)", t, cl, move));
            continue;
           }
        }

      //--- breakeven + trailing on the broker server (profit only)
      if(move >= InpBEAfterATR * atrE)
        {
         double be    = NormPrice(open + dir * InpBELockUSD);
         double trail = NormPrice(px - dir * InpTrailATR * atrE);
         double want  = (dir > 0) ? MathMax(be, trail) : MathMin(be, trail);
         bool better  = (sl == 0.0) || (dir > 0 ? want >= sl + InpTrailStepUSD : want <= sl - InpTrailStepUSD);
         bool legal   = (dir > 0) ? (tk.bid - want > stopsLvl) : (want - tk.ask > stopsLvl);
         if(better && legal)
           {
            if(trade.PositionModify(t, want, tp))
              {
               if(sl == 0.0) Notify(StringFormat("Swing #%I64u breakeven SL set at %.2f", t, want));
               if(failed) GVSet("FAIL", t, 0.0);              // recovered on its own
              }
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Failed breakout on a closed candle of the trade's TF             |
//+------------------------------------------------------------------+
void CheckFailures(const ENUM_TIMEFRAMES tf)
  {
   double c1 = iClose(_Symbol, tf, 1);
   if(c1 <= 0.0) return;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if((int)GVGet("TF", t, (double)PeriodSeconds(PERIOD_H1)) != PeriodSeconds(tf)) continue;
      if(GVGet("FAIL", t, 0.0) > 0.0 || PositionGetDouble(POSITION_SL) != 0.0) continue;
      int    dir   = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double level = GVGet("LVL", t, PositionGetDouble(POSITION_PRICE_OPEN));
      double atrE  = GVGet("ATR", t, ATRof(tf));
      bool back = (dir > 0) ? (c1 < level - InpFailBufferATR * atrE) : (c1 > level + InpFailBufferATR * atrE);
      if(back)
        {
         GVSet("FAIL", t, 1.0);
         Notify(StringFormat("Swing #%I64u FAILED breakout (%s close %.2f back inside %.2f) -> recovery",
                             t, tf == PERIOD_H4 ? "H4" : "H1", c1, level));
        }
     }
  }

//+------------------------------------------------------------------+
//| Recovery                                                          |
//+------------------------------------------------------------------+
void Collect()
  {
   ZeroMemory(S);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long   mg  = PositionGetInteger(POSITION_MAGIC);
      if(mg != InpMagic && mg != InpHedgeMagic) continue;
      bool   buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double v   = PositionGetDouble(POSITION_VOLUME);
      double pl  = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(pl < 0.0) S.anyLoss = true;
      if(mg == InpMagic)
        {
         S.sCount++; S.sPL += pl;
         if(buy) S.sBuy += v; else S.sSell += v;
         if(GVGet("FAIL", t, 0.0) > 0.0)
           { S.fCount++; if(buy) S.fBuy += v; else S.fSell += v; }
        }
      else
        {
         S.hCount++; S.hPL += pl;
         if(buy) S.hBuy += v; else S.hSell += v;
         long msc = PositionGetInteger(POSITION_TIME_MSC);
         if(msc > S.hLastMsc) { S.hLastMsc = msc; S.hLastPrice = PositionGetDouble(POSITION_PRICE_OPEN); }
        }
     }
  }

double OpenHedge(const int dir, const double lots, const string cmt)
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = MathMin(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), 50.0);
   double left = NormVol(lots), done = 0.0;
   trade.SetExpertMagicNumber((ulong)InpHedgeMagic);
   for(int g = 0; g < 50 && left >= vmin - 1e-9; g++)
     {
      double v = NormVol(MathMin(left, vmax));
      if(v < vmin) break;
      bool ok = (dir > 0) ? trade.Buy(v, _Symbol, 0.0, 0.0, 0.0, cmt) : trade.Sell(v, _Symbol, 0.0, 0.0, 0.0, cmt);
      if(!ok) { Print(cmt, " failed: ", trade.ResultRetcodeDescription()); break; }
      left -= v; done += v;
     }
   return done;
  }

void ManageHedge()
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double net  = S.fBuy - S.fSell;                       // exposure of FAILED swings
   double hNet = S.hBuy - S.hSell;
   double cover;
   if(net * hNet > 0.0) { net += hNet; cover = 0.0; }    // old hedges now on the same side: count as exposure
   else cover = MathAbs(hNet);
   double absNet = MathAbs(net);
   if(absNet < vmin) return;
   if(TimeCurrent() - g_lastBank < InpHedgeCooldownMin * 60) return;
   if(!SpreadOK()) return;

   int    hDir = (net > 0) ? -1 : 1;
   double cur  = cover / absNet;
   double target;
   string why;
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;

   if(cover < vmin) { target = InpHedgeRatio; why = "HEDGE ON (failed breakout)"; }
   else if(cur < InpHedgeRatio - 0.05) { target = InpHedgeRatio; why = "HEDGE TOP-UP"; }
   else
     {
      double step = ATRof(PERIOD_H1) * InpHedgeStepATR;
      if(step <= 0.0) return;
      bool moved = (net > 0) ? (tk.bid <= S.hLastPrice - step) : (tk.ask >= S.hLastPrice + step);
      if(!moved || cur >= InpHedgeMaxRatio - 1e-6) return;
      target = MathMin(InpHedgeMaxRatio, cur + InpHedgeAddRatio);
      why = "HEDGE DCA";
     }
   double add = NormVol(absNet * target - cover);
   if(add < vmin) return;
   double done = OpenHedge(hDir, add, "SW " + why);
   if(done > 0.0)
      Notify(StringFormat("%s: %s %.2f lots (failed net %.2f, cover %.0f%% -> %.0f%%)", why, hDir > 0 ? "BUY" : "SELL",
                          done, absNet, cur * 100.0, (cover + done) / absNet * 100.0));
  }

bool HedgeBank()
  {
   if(S.hCount == 0) { g_hedgePeak = 0.0; g_hedgeLock = 0.0; return false; }
   if(g_cycOn) return false;                              // cycle trailing handles everything
   if(S.hPL > g_hedgePeak) g_hedgePeak = S.hPL;
   int hDir = (S.hBuy - S.hSell > 0) ? 1 : -1;
   int ts   = TrendScore(hDir);                           // +1 trend with the hedge
   double gp   = (ts > 0) ? InpBankGiveTrendPct : (ts < 0 ? InpBankGiveAgainstPct : InpBankGiveNeutralPct);
   double give = MathMax(InpBankMinGiveUSD, g_hedgePeak * gp / 100.0);
   g_hedgeLock = (g_hedgePeak >= InpBankStartUSD) ? g_hedgePeak - give : 0.0;
   bool trailHit = g_hedgePeak >= InpBankStartUSD && S.hPL <= g_hedgeLock && S.hPL > 0.0;
   bool flipHit  = InpBankOnFlip && ts < 0 && S.hPL >= InpBankStartUSD * 0.5;
   if(!trailHit && !flipHit) return false;
   double hp = S.hPL;
   CloseMagic(InpHedgeMagic, false);
   g_lastBank = TimeCurrent();
   g_hedgePeak = 0.0; g_hedgeLock = 0.0;
   Notify(StringFormat("Hedge banked +$%.0f (%s)", hp, trailHit ? "trend trailing" : "trend back to main side"));
   return true;
  }

//--- cycle P/L from history (swing + hedge magics only)
void UpdateRealized()
  {
   if(g_cycleStart == 0)
     {
      datetime oldest = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
         long mg = PositionGetInteger(POSITION_MAGIC);
         if(mg != InpMagic && mg != InpHedgeMagic) continue;
         datetime ot = (datetime)PositionGetInteger(POSITION_TIME);
         if(oldest == 0 || ot < oldest) oldest = ot;
        }
      if(oldest == 0) return;
      g_cycleStart = oldest;
      if(!MQLInfoInteger(MQL_TESTER)) GlobalVariableSet(GVCyc(), (double)(long)g_cycleStart);
      g_lastHist = 0;
     }
   if(TimeCurrent() - g_lastHist < 5) return;
   g_lastHist = TimeCurrent();
   if(!HistorySelect(g_cycleStart, TimeCurrent() + 60)) return;
   double sum = 0.0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0 || HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      long mg = HistoryDealGetInteger(d, DEAL_MAGIC);
      if(mg != InpMagic && mg != InpHedgeMagic) continue;
      long e = HistoryDealGetInteger(d, DEAL_ENTRY);
      sum += HistoryDealGetDouble(d, DEAL_COMMISSION);
      if(e == DEAL_ENTRY_OUT || e == DEAL_ENTRY_INOUT || e == DEAL_ENTRY_OUT_BY)
         sum += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP);
     }
   g_realized = sum;
  }

void ResetCycle()
  {
   g_cycleStart = 0; g_realized = 0.0;
   g_cycOn = false; g_cycPeak = 0.0; g_cycLock = 0.0; g_cycPL = 0.0;
   if(!MQLInfoInteger(MQL_TESTER) && GlobalVariableCheck(GVCyc())) GlobalVariableDel(GVCyc());
  }

bool CycleExit()
  {
   bool recovery = (S.fCount > 0 || S.hCount > 0) && (S.anyLoss || g_cycOn);
   if(!recovery) { if(g_cycleStart != 0 || g_cycOn) ResetCycle(); return false; }

   UpdateRealized();
   g_cycPL = S.sPL + S.hPL + g_realized;
   if(!g_cycOn)
     {
      if(g_cycPL < InpCycleStartUSD) return false;
      g_cycOn = true; g_cycPeak = g_cycPL;
      Notify(StringFormat("Recovery cycle in profit +$%.0f - cycle trailing ON", g_cycPL));
     }
   if(g_cycPL > g_cycPeak) g_cycPeak = g_cycPL;
   double netAll = (S.sBuy + S.hBuy) - (S.sSell + S.hSell);
   int ts = TrendScore(netAll > 0 ? 1 : (netAll < 0 ? -1 : 0));
   double gp = (ts > 0) ? InpCycleGiveTrendPct : (ts < 0 ? InpCycleGiveAgainstPct : InpCycleGiveNeutralPct);
   double give = MathMax(InpCycleMinGiveUSD, g_cycPeak * gp / 100.0);
   g_cycLock = MathMax(InpCycleStartUSD * 0.5, g_cycPeak - give);

   if(g_cycPL <= 0.0) { g_cycOn = false; g_cycPeak = 0.0; g_cycLock = 0.0; Notify("Cycle fell below 0 before lock - waiting again"); return false; }
   if(g_cycPL > g_cycLock) return false;

   double booked = g_cycPL;
   CloseMagic(InpMagic, true);
   CloseMagic(InpHedgeMagic, true);
   Notify(StringFormat("RECOVERY CYCLE CLOSED IN PROFIT: about +$%.0f (peak +$%.0f)", booked, g_cycPeak));
   ResetCycle();
   return true;
  }

// winnersFirst: profitable positions first, then the rest
void CloseMagic(const long magic, const bool winnersFirst)
  {
   for(int pass = 0; pass < (winnersFirst ? 2 : 1); pass++)
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != magic) continue;
         if(winnersFirst && pass == 0 && PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP) <= 0.0) continue;
         if(!trade.PositionClose(t, InpDeviationPts)) Print("Close failed #", t, ": ", trade.ResultRetcodeDescription());
        }
  }

//+------------------------------------------------------------------+
//| Panel                                                             |
//+------------------------------------------------------------------+
void HLine(const string name, const double price, const color clr)
  {
   if(price <= 0.0) return;
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_HLINE, 0, 0, price);
      ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
     }
   ObjectSetDouble(0, name, OBJPROP_PRICE, price);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
  }

void Panel()
  {
   if(!InpShowPanel || MQLInfoInteger(MQL_OPTIMIZATION)) return;
   if(InpUseH1) { HLine(PFX + "H1HI", g_h1Hi, clrDodgerBlue); HLine(PFX + "H1LO", g_h1Lo, clrDodgerBlue); }
   if(InpUseH4) { HLine(PFX + "H4HI", g_h4Hi, clrOrange);     HLine(PFX + "H4LO", g_h4Lo, clrOrange); }

   string tr1 = TFTrend(PERIOD_H1) > 0 ? "UP" : (TFTrend(PERIOD_H1) < 0 ? "DOWN" : "-");
   string tr4 = TFTrend(PERIOD_H4) > 0 ? "UP" : (TFTrend(PERIOD_H4) < 0 ? "DOWN" : "-");
   string s = "==== GOLD SWING BREAKOUT v1.00 ====\n";
   s += StringFormat("Trend H1: %s | H4: %s | ATR H1 %.2f H4 %.2f\n", tr1, tr4, ATRof(PERIOD_H1), ATRof(PERIOD_H4));
   s += StringFormat("H1 range %.2f - %.2f | H4 range %.2f - %.2f\n", g_h1Lo, g_h1Hi, g_h4Lo, g_h4Hi);
   s += StringFormat("Swings: %d | BUY %.2f | SELL %.2f | P/L $%.0f\n", S.sCount, S.sBuy, S.sSell, S.sPL);
   s += StringFormat("Failed (recovery): %d | BUY %.2f | SELL %.2f\n", S.fCount, S.fBuy, S.fSell);
   s += StringFormat("Hedge: %d | BUY %.2f | SELL %.2f | P/L $%.0f%s\n", S.hCount, S.hBuy, S.hSell, S.hPL,
                     g_hedgeLock > 0.0 ? StringFormat(" | lock +$%.0f", g_hedgeLock) : "");
   if(S.fCount > 0 || S.hCount > 0)
      s += StringFormat("CYCLE: $%.0f (floating $%.0f + closed $%.0f)%s\n", g_cycPL, S.sPL + S.hPL, g_realized,
                        g_cycOn ? StringFormat(" | peak +$%.0f lock +$%.0f", g_cycPeak, g_cycLock) : StringFormat(" | trail at +$%.0f", InpCycleStartUSD));
   s += "Exits: partial / BE / trailing on server, recovery only all together in profit";
   Comment(s);
  }
//+------------------------------------------------------------------+
