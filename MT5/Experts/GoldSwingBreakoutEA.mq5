//+------------------------------------------------------------------+
//|                                          GoldSwingBreakoutEA.mq5 |
//|   XAUUSD H1 + H4 breakout swing trader with built-in fast recovery |
//+------------------------------------------------------------------+
#property copyright "sohailsufyan"
#property version   "1.02"
#property description "H1/H4 range breakout swings (market-structure trend HH/HL/LH/LL, armed breakouts with retest /"
#property description "continuation entry) + Daily open zone (Power of 3) H1 entries, with partial profit,"
#property description "server-side breakeven/trailing, and fast recovery: hedge on failed breakout, hedge DCA,"
#property description "trend-aware hedge banking and a cycle exit that closes everything together only in profit."

/*
 =====================================================================
  ENTRY - H1 and H4 engines (each on its own closed candle)
 =====================================================================
  Range = highest high / lowest low of the last N closed candles before the signal
  candle (H1: 24 = one day, H4: 30 = one week).

  TREND = MARKET STRUCTURE (v1.01, default)
   Swing high / low = candle with InpPivotBars candles on each side (confirmed only
   after those candles close, no repaint). Each new swing is labelled:
     HH = higher high, LH = lower high, HL = higher low, LL = lower low.
   Break of structure on a candle CLOSE:
     close above the last swing high -> UP, close below the last swing low -> DOWN.
   No break in the window: HH+HL = UP, LH+LL = DOWN, else MIXED.
   Labels are drawn on the chart (H1 small, H4 bold). EMA or Both via InpTrendMode.

  BREAKOUT (armed, so a big move is not missed)
   A closed candle beyond range + buffer (ATR x InpBufferATR) ARMS a breakout of that
   level for InpArmBars candles of its TF. Entry when READY:
     - strong candle (body >= InpMinBodyPct %, size <= InpMaxBreakATR x ATR): at once
     - spike / weak candle: on a continuation close beyond the level, or a RETEST
       (price back within InpRetestATR x ATR of the level, still beyond it)
   and: TF structure WITH the trade, H1 trades need H4 not against (InpHTFStrict =
   must agree), price not more than InpMaxChaseATR x ATR beyond the level, spread OK
   (otherwise it keeps retrying while armed).
   Cancelled when a candle closes back inside the level, or after InpArmBars candles.
   Every waiting reason is written once to the Experts log.
   Comment: "SW H1 B 3684.20 BO" (BO = breakout candle, CT = continuation, RT = retest).
   Max one open swing per TF per direction.
   Every entry remembers its breakout level, TF and ATR (terminal global variables).

 =====================================================================
  DAILY OPEN ZONE - POWER OF 3 / AMD (v1.02, H1 entry)
 =====================================================================
   Daily candle = accumulation at the open, manipulation (fake move against the
   day), distribution (real move to the close / high or low).
   Bias: D1 market structure (H4 if D1 is mixed); H4 must not be against.
   BUY day : wait for price to trade D1 ATR x InpPO3MinDepthATR BELOW the daily open
             (the zone, drawn green, ends at D1 ATR x InpPO3MaxDepthATR), then a
             closed H1 candle bullish and closing above the previous H1 high
             -> BUY, if not more than D1 ATR x InpPO3ChaseATR above the open.
   SELL day: mirror above the open (red zone).
   H1 close beyond the zone end cancels that side for the day. Entry window
   InpPO3StartHour-InpPO3EndHour (server time, broker day = daily open).
   Max InpPO3MaxPerDay per side. Comment "SW PO3 B 3650.20" (= the day's sweep low).
   Same magic, exits and fast recovery as the swings; failure = H1 close back
   beyond the sweep low / high.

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
input double InpMinBodyPct    = 50.0;      // Strong candle (enter at once): body >= this % of its range
input double InpMaxBreakATR   = 2.5;       // Spike candle > ATR x this: no instant entry, wait for retest / continuation
input double InpRetestATR     = 0.30;      // Retest entry: price back within ATR x this of the broken level
input double InpMaxChaseATR   = 2.0;       // Never enter more than ATR x this beyond the level (wait for pullback)
input int    InpArmBars       = 6;         // A breakout stays armed this many candles of its TF
input int    InpATRPeriod     = 14;        // ATR period

enum ENUM_TREND_MODE
  {
   TREND_STRUCTURE = 0,   // Market structure HH/HL/LH/LL + break of structure
   TREND_EMA       = 1,   // EMA fast / slow
   TREND_BOTH      = 2    // Both must agree
  };
input group "Trend: market structure (HH / HL / LH / LL)"
input ENUM_TREND_MODE InpTrendMode = TREND_STRUCTURE; // Trend source
input int    InpPivotBars     = 3;         // Swing high/low = candle with this many candles on each side
input int    InpStructBars    = 200;       // Candles scanned for structure
input bool   InpNeedHTFAgree  = true;      // H1 trades: H4 trend must not be against
input bool   InpHTFStrict     = false;     // true = H4 must be WITH the trade (mixed H4 not allowed)
input bool   InpDrawStructure = true;      // Draw HH / HL / LH / LL labels on the chart
input int    InpDrawCount     = 8;         // Swing labels drawn per TF
input int    InpTrendFast     = 21;        // EMA fast (EMA / BOTH mode)
input int    InpTrendSlow     = 50;        // EMA slow (EMA / BOTH mode)

input group "Daily open zone - Power of 3 (H1 entry)"
input bool   InpUsePO3         = true;     // Trade the daily open zone (PO3 / AMD)
input double InpPO3Lot         = 3.0;      // Lot per PO3 trade
input double InpPO3MinDepthATR = 0.10;     // Manipulation: price must go D1 ATR x this past the daily open
input double InpPO3MaxDepthATR = 0.60;     // Zone ends here: an H1 close beyond it cancels that side for the day
input double InpPO3ChaseATR    = 0.25;     // Entry no more than D1 ATR x this past the daily open (other side)
input int    InpPO3StartHour   = 9;        // Entry window start (server hour, H1 candle close)
input int    InpPO3EndHour     = 20;       // Entry window end (server hour)
input int    InpPO3MaxPerDay   = 1;        // Max PO3 trades per direction per day
input bool   InpPO3NeedH4      = true;     // H4 structure must not be against the daily bias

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
int      g_hA1 = INVALID_HANDLE, g_hA4 = INVALID_HANDLE, g_hAD = INVALID_HANDLE;
datetime g_lastH1 = 0, g_lastH4 = 0, g_lastGVClean = 0;
datetime g_lastBank = 0;
double   g_hedgePeak = 0.0, g_hedgeLock = 0.0;
bool     g_cycOn = false;
double   g_cycPeak = 0.0, g_cycLock = 0.0, g_cycPL = 0.0, g_realized = 0.0;
datetime g_cycleStart = 0, g_lastHist = 0;
string   g_status = "Waiting for breakout";
double   g_h1Hi = 0, g_h1Lo = 0, g_h4Hi = 0, g_h4Lo = 0;

// market structure per TF (0 = H1, 1 = H4)
struct SStruct
  {
   int      trend;            // +1 up, -1 down, 0 mixed
   string   hiLbl, loLbl;     // last swing high label (HH/LH) and low label (HL/LL)
   double   swH, swL;         // last confirmed swing high / low
   datetime calcBar;
  };
SStruct g_st[3];                                     // 0 = H1, 1 = H4, 2 = D1

// daily open zone (Power of 3)
datetime g_po3Day = 0;
int      g_po3Cnt[2];                                // trades today: 0 buy, 1 sell
bool     g_po3Dead[2];                               // side cancelled for today (zone broken)
int      g_po3Bias = 0, g_po3Sig = 0;
double   g_po3Open = 0.0, g_po3Atr = 0.0, g_po3Lvl = 0.0;
string   g_po3Status = "-";

// armed breakouts: index = tf*2 + (dir>0 ? 0 : 1), tf 0 = H1, 1 = H4
struct SArm
  {
   bool   on;
   int    dir;
   double level, atr;
   int    left;
   bool   ready;
   string how;                // BO = strong candle, CT = continuation close, RT = retest
   string note;               // last waiting reason (logged once)
  };
SArm g_arm[4];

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
   if(InpPivotBars < 1 || InpStructBars < 4 * InpPivotBars + 10 || InpArmBars < 1)
     { Print("Invalid structure / arm settings"); return INIT_PARAMETERS_INCORRECT; }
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
   g_hAD = iATR(_Symbol, PERIOD_D1, InpATRPeriod);
   if(g_hF1 == INVALID_HANDLE || g_hS1 == INVALID_HANDLE || g_hF4 == INVALID_HANDLE ||
      g_hS4 == INVALID_HANDLE || g_hA1 == INVALID_HANDLE || g_hA4 == INVALID_HANDLE || g_hAD == INVALID_HANDLE)
     { Print("Indicator handle failed"); return INIT_FAILED; }

   for(int i = 0; i < 4; i++) { g_arm[i].on = false; g_arm[i].ready = false; g_arm[i].how = ""; g_arm[i].note = ""; g_arm[i].left = 0; }
   g_po3Cnt[0] = 0; g_po3Cnt[1] = 0; g_po3Dead[0] = false; g_po3Dead[1] = false;
   for(int i = 0; i < 3; i++) { g_st[i].trend = 0; g_st[i].calcBar = 0; g_st[i].hiLbl = "-"; g_st[i].loLbl = "-"; g_st[i].swH = 0; g_st[i].swL = 0; }

   if(!MQLInfoInteger(MQL_TESTER) && GlobalVariableCheck(GVCyc()))
      g_cycleStart = (datetime)(long)GlobalVariableGet(GVCyc());
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   int hs[7];
   hs[0] = g_hF1; hs[1] = g_hS1; hs[2] = g_hF4; hs[3] = g_hS4; hs[4] = g_hA1; hs[5] = g_hA4; hs[6] = g_hAD;
   for(int i = 0; i < 7; i++) if(hs[i] != INVALID_HANDLE) IndicatorRelease(hs[i]);
   ObjectsDeleteAll(0, PFX);
   Comment("");
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   //--- market structure (recalculated once per new candle)
   CalcStructure(PERIOD_H1);
   CalcStructure(PERIOD_H4);
   if(InpUsePO3) CalcStructure(PERIOD_D1);

   //--- new closed candles: failure check + breakout detection
   datetime t1 = iTime(_Symbol, PERIOD_H1, 0);
   if(t1 != 0 && t1 != g_lastH1)
     {
      g_lastH1 = t1;                                     // on attach the last closed candle can arm a breakout;
      CheckFailures(PERIOD_H1);                          // entry still needs price within the chase limit
      if(InpUseH1) TryBreakout(PERIOD_H1, InpH1RangeBars, true);
      if(InpUsePO3) TryPO3();
     }
   datetime t4 = iTime(_Symbol, PERIOD_H4, 0);
   if(t4 != 0 && t4 != g_lastH4)
     {
      g_lastH4 = t4;
      CheckFailures(PERIOD_H4);
      if(InpUseH4) TryBreakout(PERIOD_H4, InpH4RangeBars, true);
     }

   //--- armed breakouts: enter on strong candle, continuation close or retest
   ProcessArms();
   ProcessPO3();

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

int    TfIdx(const ENUM_TIMEFRAMES tf) { return (tf == PERIOD_H4) ? 1 : (tf == PERIOD_D1 ? 2 : 0); }
string TfStr(const ENUM_TIMEFRAMES tf) { return (tf == PERIOD_H4) ? "H4" : (tf == PERIOD_D1 ? "D1" : "H1"); }
string DirStr(const int dir)           { return dir > 0 ? "BUY" : "SELL"; }
string TrendStr(const int t)           { return t > 0 ? "UP" : (t < 0 ? "DOWN" : "MIXED"); }

int EMATrend(const ENUM_TIMEFRAMES tf)
  {
   double f = Buf1(tf == PERIOD_H4 ? g_hF4 : g_hF1), s = Buf1(tf == PERIOD_H4 ? g_hS4 : g_hS1);
   if(f <= 0.0 || s <= 0.0) return 0;
   return (f > s) ? 1 : (f < s ? -1 : 0);
  }

int TFTrend(const ENUM_TIMEFRAMES tf)
  {
   int s = g_st[TfIdx(tf)].trend;
   if(InpTrendMode == TREND_STRUCTURE) return s;
   int e = EMATrend(tf);
   if(InpTrendMode == TREND_EMA) return e;
   return (s == e) ? s : 0;
  }

//+------------------------------------------------------------------+
//| Market structure: swing highs / lows (fractals of InpPivotBars),  |
//| HH / LH and HL / LL labels, break of structure on candle closes.  |
//|   close above last swing high -> UP   (bullish BOS / CHoCH)       |
//|   close below last swing low  -> DOWN (bearish BOS / CHoCH)       |
//| No BOS in the window: HH+HL = UP, LH+LL = DOWN, else MIXED.       |
//| UP but latest swings LH+LL (wick breaks only) -> MIXED (and vice  |
//| versa). Pivots are confirmed only after InpPivotBars closed       |
//| candles on their right, so nothing repaints.                      |
//+------------------------------------------------------------------+
void CalcStructure(const ENUM_TIMEFRAMES tf)
  {
   int k = TfIdx(tf);
   datetime bt = iTime(_Symbol, tf, 0);
   if(bt == 0 || bt == g_st[k].calcBar) return;

   MqlRates r[];
   ArraySetAsSeries(r, false);                                  // oldest first
   int n = CopyRates(_Symbol, tf, 1, InpStructBars, r);         // closed candles only
   int N = InpPivotBars;
   if(n < 4 * N + 10) return;
   bool firstCalc = (g_st[k].calcBar == 0);
   g_st[k].calcBar = bt;

   double swH = 0.0, swL = 0.0, prH = 0.0, prL = 0.0;
   string hiL = "", loL = "";
   int state = 0;

   // swing points kept for drawing
   datetime pT[]; double pP[]; string pL[]; bool pHi[];
   int pc = 0;

   for(int i = N; i < n; i++)
     {
      int j = i - N;                                            // candidate pivot, confirmed at bar i
      if(j >= N)
        {
         bool ph = true, pl = true;
         for(int m = 1; m <= N; m++)
           {
            if(!(r[j].high > r[j - m].high && r[j].high >= r[j + m].high)) ph = false;
            if(!(r[j].low  < r[j - m].low  && r[j].low  <= r[j + m].low))  pl = false;
           }
         if(ph)
           {
            prH = swH; swH = r[j].high;
            hiL = (prH > 0.0) ? (swH > prH ? "HH" : "LH") : "H";
            ArrayResize(pT, pc + 1); ArrayResize(pP, pc + 1); ArrayResize(pL, pc + 1); ArrayResize(pHi, pc + 1);
            pT[pc] = r[j].time; pP[pc] = swH; pL[pc] = hiL; pHi[pc] = true; pc++;
           }
         if(pl)
           {
            prL = swL; swL = r[j].low;
            loL = (prL > 0.0) ? (swL > prL ? "HL" : "LL") : "L";
            ArrayResize(pT, pc + 1); ArrayResize(pP, pc + 1); ArrayResize(pL, pc + 1); ArrayResize(pHi, pc + 1);
            pT[pc] = r[j].time; pP[pc] = swL; pL[pc] = loL; pHi[pc] = false; pc++;
           }
        }
      if(swH > 0.0 && r[i].close > swH)      state = 1;
      else if(swL > 0.0 && r[i].close < swL) state = -1;
     }

   bool bull = (hiL == "HH" && loL == "HL");
   bool bear = (hiL == "LH" && loL == "LL");
   int t = state;
   if(t == 0)              t = bull ? 1 : (bear ? -1 : 0);
   else if(t > 0 && bear)  t = 0;
   else if(t < 0 && bull)  t = 0;

   if(t != g_st[k].trend && !firstCalc)
      Print(TfStr(tf), " structure: ", TrendStr(g_st[k].trend), " -> ", TrendStr(t), " (", hiL, " / ", loL, ")");
   g_st[k].trend = t; g_st[k].hiLbl = hiL; g_st[k].loLbl = loL; g_st[k].swH = swH; g_st[k].swL = swL;

   //--- labels on the chart
   if(!InpDrawStructure || MQLInfoInteger(MQL_OPTIMIZATION)) return;
   if((tf == PERIOD_H1 && !InpUseH1) || (tf == PERIOD_H4 && !InpUseH4) || (tf == PERIOD_D1 && !InpUsePO3)) return;
   string pre = PFX + "ST" + TfStr(tf) + "_";
   ObjectsDeleteAll(0, pre);
   for(int q = (int)MathMax(0, pc - InpDrawCount); q < pc; q++)
     {
      string nm = pre + IntegerToString(q);
      if(!ObjectCreate(0, nm, OBJ_TEXT, 0, pT[q], pP[q])) continue;
      bool up = (pL[q] == "HH" || pL[q] == "HL");
      bool dn = (pL[q] == "LH" || pL[q] == "LL");
      string txt = (tf == PERIOD_H1) ? pL[q] : pL[q] + " (" + TfStr(tf) + ")";
      ObjectSetString(0, nm, OBJPROP_TEXT, txt);
      ObjectSetString(0, nm, OBJPROP_FONT, (tf == PERIOD_H1) ? "Arial" : "Arial Bold");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, (tf == PERIOD_D1) ? 12 : (tf == PERIOD_H4 ? 10 : 8));
      ObjectSetInteger(0, nm, OBJPROP_COLOR, up ? clrLimeGreen : (dn ? clrTomato : clrSilver));
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, pHi[q] ? ANCHOR_LOWER : ANCHOR_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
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

int ArmIdx(const ENUM_TIMEFRAMES tf, const int dir) { return TfIdx(tf) * 2 + (dir > 0 ? 0 : 1); }

// log a waiting reason only when it changes
void ArmNote(const int idx, const string why)
  {
   if(g_arm[idx].note == why) return;
   g_arm[idx].note = why;
   ENUM_TIMEFRAMES tf = (idx < 2) ? PERIOD_H1 : PERIOD_H4;
   Print(StringFormat("%s %s breakout %.2f waiting: %s", TfStr(tf), DirStr(g_arm[idx].dir), g_arm[idx].level, why));
  }

// a closed candle updates an armed breakout: cancel, expire or confirm continuation
void UpdateArm(const int idx, const MqlRates &c)
  {
   if(!g_arm[idx].on) return;
   ENUM_TIMEFRAMES tf = (idx < 2) ? PERIOD_H1 : PERIOD_H4;
   int    dir = g_arm[idx].dir;
   double lv  = g_arm[idx].level, at = g_arm[idx].atr;
   bool back = (dir > 0) ? (c.close < lv - InpFailBufferATR * at) : (c.close > lv + InpFailBufferATR * at);
   if(back)
     {
      Print(StringFormat("%s %s breakout %.2f cancelled: candle closed back inside (%.2f)", TfStr(tf), DirStr(dir), lv, c.close));
      g_arm[idx].on = false; return;
     }
   g_arm[idx].left--;
   if(g_arm[idx].left <= 0)
     {
      Print(StringFormat("%s %s breakout %.2f expired after %d candles without entry", TfStr(tf), DirStr(dir), lv, InpArmBars));
      g_arm[idx].on = false; return;
     }
   bool cont = (dir > 0) ? (c.close > lv + InpBufferATR * at && c.close > c.open)
                         : (c.close < lv - InpBufferATR * at && c.close < c.open);
   if(cont && !g_arm[idx].ready)
     {
      g_arm[idx].ready = true; g_arm[idx].how = "CT";
      Print(StringFormat("%s %s breakout %.2f: continuation candle confirmed", TfStr(tf), DirStr(dir), lv));
     }
  }

// on every new closed candle of tf: range, update arms, detect a new breakout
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

   //--- existing armed breakouts of this TF see the candle that just closed
   UpdateArm(ArmIdx(tf, 1), r[0]);
   UpdateArm(ArmIdx(tf, -1), r[0]);

   //--- new breakout of the range?
   int dir = 0;
   double level = 0.0;
   if(r[0].close > hi + atr * InpBufferATR && r[0].close > r[0].open)      { dir = 1;  level = hi; }
   else if(r[0].close < lo - atr * InpBufferATR && r[0].close < r[0].open) { dir = -1; level = lo; }
   if(dir == 0) return;

   double rng  = r[0].high - r[0].low;
   double body = MathAbs(r[0].close - r[0].open);
   bool spike  = rng > InpMaxBreakATR * atr;
   bool weak   = rng <= 0.0 || body / rng * 100.0 < InpMinBodyPct;
   int idx = ArmIdx(tf, dir);
   g_arm[idx].on    = true;
   g_arm[idx].dir   = dir;
   g_arm[idx].level = level;
   g_arm[idx].atr   = atr;
   g_arm[idx].left  = InpArmBars;
   g_arm[idx].ready = !spike && !weak;
   g_arm[idx].how   = g_arm[idx].ready ? "BO" : "";
   g_arm[idx].note  = "";
   g_arm[ArmIdx(tf, -dir)].on = false;                     // opposite breakout of this TF is void

   string kind = !g_arm[idx].ready
                 ? (spike ? StringFormat("spike candle %.1f ATR - waiting for retest / continuation", rng / atr)
                          : StringFormat("weak body %.0f%% - waiting for retest / continuation", rng > 0.0 ? body / rng * 100.0 : 0.0))
                 : "strong candle - entry now";
   Print(StringFormat("%s %s BREAKOUT of %.2f (close %.2f, ATR %.2f): %s | structure %s %s/%s",
                      TfStr(tf), DirStr(dir), level, r[0].close, atr, kind,
                      TrendStr(TFTrend(tf)), g_st[TfIdx(tf)].hiLbl, g_st[TfIdx(tf)].loLbl));
  }

// every tick: enter armed breakouts when ready + trend + spread + not chasing
void ProcessArms()
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   for(int idx = 0; idx < 4; idx++)
     {
      if(!g_arm[idx].on) continue;
      ENUM_TIMEFRAMES tf = (idx < 2) ? PERIOD_H1 : PERIOD_H4;
      if((tf == PERIOD_H1 && !InpUseH1) || (tf == PERIOD_H4 && !InpUseH4)) { g_arm[idx].on = false; continue; }
      int    dir = g_arm[idx].dir;
      double lv  = g_arm[idx].level, at = g_arm[idx].atr;
      if(HasOpenSwing(tf, dir)) { g_arm[idx].on = false; continue; }

      double beyond = (dir > 0) ? (tk.bid - lv) : (lv - tk.ask);   // $ beyond the broken level
      if(beyond <= 0.0) continue;                              // at / inside the level: candle close decides
      if(!g_arm[idx].ready && beyond <= InpRetestATR * at)
        {
         g_arm[idx].ready = true; g_arm[idx].how = "RT";
         Print(StringFormat("%s %s breakout %.2f: retest of the level", TfStr(tf), DirStr(dir), lv));
        }
      if(!g_arm[idx].ready) { ArmNote(idx, "waiting for retest or continuation candle"); continue; }
      if(beyond > InpMaxChaseATR * at) { ArmNote(idx, StringFormat("price %.1f ATR beyond level - waiting for pullback", beyond / at)); continue; }

      int tt = TFTrend(tf);
      if(tt != dir) { ArmNote(idx, StringFormat("%s structure %s (%s/%s)", TfStr(tf), TrendStr(tt), g_st[TfIdx(tf)].hiLbl, g_st[TfIdx(tf)].loLbl)); continue; }
      if(tf == PERIOD_H1 && InpNeedHTFAgree)
        {
         int t4 = TFTrend(PERIOD_H4);
         if(t4 == -dir || (InpHTFStrict && t4 != dir))
           { ArmNote(idx, StringFormat("H4 structure %s (%s/%s)", TrendStr(t4), g_st[1].hiLbl, g_st[1].loLbl)); continue; }
        }
      if(!SpreadOK()) { ArmNote(idx, "spread too wide - retrying"); continue; }

      if(OpenSwing(tf, dir, lv, at, g_arm[idx].how)) g_arm[idx].on = false;
      else ArmNote(idx, "order failed - retrying");
     }
  }

bool OpenSwing(const ENUM_TIMEFRAMES tf, const int dir, const double level, const double atr, const string how)
  {
   trade.SetExpertMagicNumber((ulong)InpMagic);
   string cmt = StringFormat("SW %s %s %.2f %s", TfStr(tf), dir > 0 ? "B" : "S", level, how);
   bool ok = (dir > 0) ? trade.Buy(NormVol(InpLot), _Symbol, 0.0, 0.0, 0.0, cmt)
                       : trade.Sell(NormVol(InpLot), _Symbol, 0.0, 0.0, 0.0, cmt);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     { Print("Swing order failed: ", rc, " ", trade.ResultRetcodeDescription()); return false; }
   ulong pos = trade.ResultOrder();
   GVSet("LVL", pos, level);
   GVSet("TF",  pos, (double)PeriodSeconds(tf));
   GVSet("ATR", pos, atr);
   string hw = (how == "RT") ? "retest" : (how == "CT" ? "continuation" : "breakout candle");
   Notify(StringFormat("%s BREAKOUT %s %.2f lots | level %.2f | %s | ATR %.2f | structure %s",
                       TfStr(tf), DirStr(dir), InpLot, level, hw, atr, TrendStr(TFTrend(tf))));
   return true;
  }

//+------------------------------------------------------------------+
//| DAILY OPEN ZONE (Power of 3 / AMD) - H1 entry                     |
//|  Bias BUY : D1 structure UP (or D1 mixed and H4 UP), H4 not DOWN. |
//|  Buy zone = below the daily open: price must trade D1 ATR x MinDepth|
//|  under the open (manipulation). Confirmation = closed H1 candle    |
//|  bullish and closing above the previous H1 high, within the entry  |
//|  window, not more than D1 ATR x Chase above the open. An H1 close  |
//|  below open - D1 ATR x MaxDepth cancels buys for the day.          |
//|  SELL is the mirror (zone above the open).                         |
//|  Failure level = the day's low (buy) / high (sell): an H1 close    |
//|  beyond it -> the normal fast recovery (hedge, bank, cycle exit).  |
//+------------------------------------------------------------------+
int PO3Bias()
  {
   int d = g_st[2].trend, h = TFTrend(PERIOD_H4);
   int b = (d != 0) ? d : h;
   if(b == 0) return 0;
   if(InpPO3NeedH4 && h == -b) return 0;
   return b;
  }

void TryPO3()
  {
   datetime day = iTime(_Symbol, PERIOD_D1, 0);
   if(day == 0) return;
   if(day != g_po3Day)
     {
      g_po3Day = day;
      g_po3Cnt[0] = 0; g_po3Cnt[1] = 0; g_po3Dead[0] = false; g_po3Dead[1] = false;
     }
   g_po3Sig = 0;
   double dOpen = iOpen(_Symbol, PERIOD_D1, 0);
   double datr  = Buf1(g_hAD);
   if(dOpen <= 0.0 || datr <= 0.0) return;
   g_po3Open = dOpen; g_po3Atr = datr;
   int bias = PO3Bias();
   g_po3Bias = bias;
   if(bias == 0) { g_po3Status = "no daily bias (structure mixed / H4 against)"; return; }

   MqlRates h[];
   ArraySetAsSeries(h, true);
   if(CopyRates(_Symbol, PERIOD_H1, 1, 2, h) != 2) return;          // h[0] = H1 candle just closed
   if(h[0].time < day) { g_po3Status = "new day - waiting for first H1 close"; return; }

   int    k    = (bias > 0) ? 0 : 1;
   double minD = InpPO3MinDepthATR * datr, maxD = InpPO3MaxDepthATR * datr, chase = InpPO3ChaseATR * datr;
   string bs   = DirStr(bias);

   bool broken = (bias > 0) ? (h[0].close < dOpen - maxD) : (h[0].close > dOpen + maxD);
   if(broken && !g_po3Dead[k])
     {
      g_po3Dead[k] = true;
      Print(StringFormat("PO3 %s zone broken (H1 close %.2f beyond %.2f) - no more %s today", bs, h[0].close,
                         bias > 0 ? dOpen - maxD : dOpen + maxD, bs));
     }
   if(g_po3Dead[k])                       { g_po3Status = bs + " zone broken today"; return; }
   if(g_po3Cnt[k] >= InpPO3MaxPerDay)     { g_po3Status = bs + " done for today"; return; }

   MqlDateTime tm;
   TimeToStruct(h[0].time + PeriodSeconds(PERIOD_H1), tm);          // candle close time
   if(tm.hour < InpPO3StartHour || tm.hour > InpPO3EndHour) { g_po3Status = "outside entry window"; return; }

   double dLow = iLow(_Symbol, PERIOD_D1, 0), dHigh = iHigh(_Symbol, PERIOD_D1, 0);
   bool swept = (bias > 0) ? (dLow <= dOpen - minD) : (dHigh >= dOpen + minD);
   if(!swept) { g_po3Status = StringFormat("%s bias - waiting for price %s %.2f", bs, bias > 0 ? "below" : "above",
                                           bias > 0 ? dOpen - minD : dOpen + minD); return; }

   bool conf = (bias > 0) ? (h[0].close > h[0].open && h[0].close > h[1].high)
                          : (h[0].close < h[0].open && h[0].close < h[1].low);
   if(!conf) { g_po3Status = bs + " zone swept - waiting for H1 reversal candle"; return; }

   bool near = (bias > 0) ? (h[0].close <= dOpen + chase) : (h[0].close >= dOpen - chase);
   if(!near)
     {
      g_po3Status = bs + " reversal too far past the open - skipped";
      Print(StringFormat("PO3 %s skipped: H1 close %.2f is more than %.2f past the daily open %.2f", bs, h[0].close, chase, dOpen));
      return;
     }
   if(HasOpenSwing(PERIOD_D1, bias)) { g_po3Status = bs + " trade already open"; return; }

   g_po3Sig = bias;
   g_po3Lvl = (bias > 0) ? dLow : dHigh;
   g_po3Status = bs + " SIGNAL - entering";
   Print(StringFormat("PO3 %s signal: open %.2f | sweep %s %.2f | H1 reversal close %.2f | D1 %s %s/%s | H4 %s",
                      bs, dOpen, bias > 0 ? "low" : "high", g_po3Lvl, h[0].close,
                      TrendStr(g_st[2].trend), g_st[2].hiLbl, g_st[2].loLbl, TrendStr(TFTrend(PERIOD_H4))));
  }

// every tick until the next H1 candle: enter the PO3 signal (spread / chase retry)
void ProcessPO3()
  {
   if(!InpUsePO3 || g_po3Sig == 0) return;
   int dir = g_po3Sig;
   if(HasOpenSwing(PERIOD_D1, dir)) { g_po3Sig = 0; return; }
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   double px = (dir > 0) ? tk.ask : tk.bid;
   if((dir > 0 && px > g_po3Open + InpPO3ChaseATR * g_po3Atr) ||
      (dir < 0 && px < g_po3Open - InpPO3ChaseATR * g_po3Atr)) return;   // ran away - wait within this hour
   if(!SpreadOK()) return;

   trade.SetExpertMagicNumber((ulong)InpMagic);
   string cmt = StringFormat("SW PO3 %s %.2f", dir > 0 ? "B" : "S", g_po3Lvl);
   bool ok = (dir > 0) ? trade.Buy(NormVol(InpPO3Lot), _Symbol, 0.0, 0.0, 0.0, cmt)
                       : trade.Sell(NormVol(InpPO3Lot), _Symbol, 0.0, 0.0, 0.0, cmt);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     { Print("PO3 order failed: ", rc, " ", trade.ResultRetcodeDescription()); return; }
   ulong pos = trade.ResultOrder();
   GVSet("LVL", pos, g_po3Lvl);
   GVSet("TF",  pos, (double)PeriodSeconds(PERIOD_D1));
   GVSet("ATR", pos, ATRof(PERIOD_H1));
   g_po3Cnt[dir > 0 ? 0 : 1]++;
   g_po3Sig = 0;
   g_po3Status = DirStr(dir) + " entered";
   Notify(StringFormat("PO3 %s %.2f lots | daily open %.2f | sweep %.2f | D1 %s", DirStr(dir), InpPO3Lot,
                       g_po3Open, g_po3Lvl, TrendStr(g_st[2].trend)));
  }

void Rect(const string name, const datetime t1, const double p1, const datetime t2, const double p2, const color clr)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
     }
   ObjectSetInteger(0, name, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, name, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, name, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, name, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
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
      int ttf = (int)GVGet("TF", t, (double)PeriodSeconds(PERIOD_H1));
      bool po3 = (ttf == PeriodSeconds(PERIOD_D1));                 // PO3 trades fail on H1 closes
      if(ttf != PeriodSeconds(tf) && !(po3 && tf == PERIOD_H1)) continue;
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

   if(InpUsePO3 && g_po3Open > 0.0 && g_po3Day > 0)
     {
      HLine(PFX + "D1OPEN", g_po3Open, clrSilver);
      datetime e = g_po3Day + PeriodSeconds(PERIOD_D1);
      double a = InpPO3MinDepthATR * g_po3Atr, b = InpPO3MaxDepthATR * g_po3Atr;
      if(g_po3Bias > 0)      Rect(PFX + "PO3Z", g_po3Day, g_po3Open - a, e, g_po3Open - b, C'20,70,35');
      else if(g_po3Bias < 0) Rect(PFX + "PO3Z", g_po3Day, g_po3Open + a, e, g_po3Open + b, C'80,25,25');
      else ObjectDelete(0, PFX + "PO3Z");
     }

   string md = (InpTrendMode == TREND_STRUCTURE) ? "structure" : (InpTrendMode == TREND_EMA ? "EMA" : "structure+EMA");
   string s = "==== GOLD SWING BREAKOUT v1.02 ====\n";
   s += StringFormat("Trend (%s)  H1: %s %s/%s | H4: %s %s/%s\n", md,
                     TrendStr(TFTrend(PERIOD_H1)), g_st[0].hiLbl, g_st[0].loLbl,
                     TrendStr(TFTrend(PERIOD_H4)), g_st[1].hiLbl, g_st[1].loLbl);
   s += StringFormat("Swing H1 %.2f / %.2f | H4 %.2f / %.2f | ATR H1 %.2f H4 %.2f\n",
                     g_st[0].swH, g_st[0].swL, g_st[1].swH, g_st[1].swL, ATRof(PERIOD_H1), ATRof(PERIOD_H4));
   string arms = "";
   for(int i = 0; i < 4; i++)
      if(g_arm[i].on)
         arms += StringFormat("%s %s %.2f (%s, %d left) ", i < 2 ? "H1" : "H4", DirStr(g_arm[i].dir), g_arm[i].level,
                              g_arm[i].ready ? "ready" : "wait retest", g_arm[i].left);
   s += "Armed: " + (arms == "" ? "none" : arms) + "\n";
   if(InpUsePO3)
      s += StringFormat("PO3: bias %s (D1 %s %s/%s) | open %.2f | today B %d S %d | %s\n",
                        g_po3Bias > 0 ? "BUY" : (g_po3Bias < 0 ? "SELL" : "-"), TrendStr(g_st[2].trend), g_st[2].hiLbl, g_st[2].loLbl,
                        g_po3Open, g_po3Cnt[0], g_po3Cnt[1], g_po3Status);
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
