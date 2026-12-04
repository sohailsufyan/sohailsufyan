//+------------------------------------------------------------------+
//|                                              GoldM1TrendEA.mq5   |
//|  XAUUSD M1 EMA 9/21/50/200 trend SCALPER (Idea 15)                |
//+------------------------------------------------------------------+
//  v1.01 PURE SCALPING: SC entry (micro pullback to EMA9 in a 9>21>50 trend, every M1 close),
//        quick virtual exits (BE $0.8, trail $0.5 after $1), 1 candle between entries, up to 60 trades/hour,
//        30 open trades, spread 40 pts, daily-min-1-trade off. HP setup (legs x lot) unchanged.
//        Optional InpScalpTPUSD = virtual quick profit close (0 = off, no TP on broker).
//  WHAT IT DOES
//  - Trades ONLY with the M1 trend: buys in an M1 uptrend, sells in an M1 downtrend.
//      M1 up   = EMA50 > EMA200 and EMA50 sloping up   (down = mirror)
//      Strong  = EMA9 > EMA21 > EMA50 > EMA200, EMA9/21 sloping the same way
//  - Entries (on the close of an M1 candle):
//      P21  strong trend: pullback into the EMA 9-21 zone + candle closes back in trend direction
//      X921 EMA9 crosses EMA21 in the trend direction (trend restart)
//      P50  normal trend: pullback to EMA50 + rejection candle (close back on the trend side)
//      BOX  small consolidation box (flag) inside the trend, close breaks it in trend direction
//      TS   trend start: range box breaks + fresh EMA50/200 cross the same way (half lot)
//      SC   scalp: EMA9 > 21 > 50, candle dips to EMA9 and closes back above it in trend direction
//  - H1 filter: H1 trend (close vs EMA50 vs EMA200) must agree.
//    H4 lot tier: H4 agrees = full lot, H4 neutral / against = half lot.
//  - Chop filter (votes, >= InpChopVotes = no new trades): EMA50/200 gap small, EMA50 flat,
//    price crossing EMA50 again and again, M5 ADX low, small M1 range on both sides of EMA50.
//  - High probability (HP) setup = strong M1 trend + H1 same + H4 same + no chop + at a level
//    (H1 fib 0.5-0.705, previous day POC/VAH/VAL, D/W/M open-high-low-close, daily standard pivots).
//    HP opens InpHPLegs trades (legs = number of trades), each InpHPLotPerLeg lots (you set both).
//  - Daily min 1 trade: no trade yet after InpMinTradeHour -> H1 neutral (not against) allowed, half lot.
//
//  EXITS - NO SL, NO TP, NEVER CLOSES A TRADE IN LOSS
//  - Smart trailing is virtual (inside the EA, nothing on the broker):
//      BE lock after InpBEStartUSD move, partial close at InpPartialUSD, trailing after InpTrailStartUSD,
//      tighter trail when EMA9 crosses EMA21 against the trade. A close happens only when the
//      position's net profit (profit + swap) >= InpMinProfitUSD.
//  - Losing trades: once price is InpHandoverUSD against a trade, this EA stops touching it.
//    RecoveryHedgeManager manages it - add this magic (7007) to its InpWatchMagics
//    (or keep its InpManageAll = true).
//  - No new trade on a side that already has a handed-over trade (InpNoNewSideInRecovery).
//
//  WARNING: no stop loss means the downside is not limited by this EA. Protection here only
//  stops NEW trades (max floating DD %, max lots, max open trades, margin level, news, spread).
//  Test on demo first.
//
//  ASSUMPTIONS: all $ distances are gold PRICE moves (1.00 = $1 move), not money.
//  Works on any chart timeframe (reads M1 / M5 / H1 / H4 itself). Server time for sessions.
//+------------------------------------------------------------------+
#property copyright   "sohailsufyan"
#property version     "1.01"
#property description "XAUUSD M1 EMA 9/21/50/200 trend-follow. H1 filter, H4 lot tier, HP legs, chop filter."
#property description "No SL / no TP. Never closes in loss - losers go to RecoveryHedgeManager (add magic 7007)."

#include <Trade/Trade.mqh>
CTrade trade;

//--- inputs
input group "General"
input long   InpMagic          = 7007;     // Magic (add this to RecoveryHedgeManager InpWatchMagics)
input string InpComment        = "M1T";    // Order comment prefix
input int    InpDeviationPts   = 50;       // Max slippage (points)

input group "Lot"
input double InpLot            = 1.0;      // Normal trade lot (H1 + H4 agree)
input double InpHalfMult       = 0.5;      // Half setup lot = Lot x this (H4 not agreeing / trend start / fallback)

input group "High probability (HP) setup - you set legs and lot"
input bool   InpUseHP          = true;     // HP setups ON
input int    InpHPLegs         = 3;        // Legs = number of trades for one HP setup
input double InpHPLotPerLeg    = 1.0;      // Lot of EACH leg (you set it)
input double InpHPLegStepUSD   = 0.0;      // $ between legs (0 = all legs at once, > 0 = next leg on next trigger)
input double InpHPMaxLots      = 10.0;     // Max total lots of one HP setup
input bool   InpHPNeedLevel    = true;     // HP needs a level (fib / POC / HTF / pivot)

input group "M1 trend - EMAs and entries"
input int    InpEMA1           = 9;        // EMA fast
input int    InpEMA2           = 21;       // EMA 2
input int    InpEMA3           = 50;       // EMA 3 (trend)
input int    InpEMA4           = 200;      // EMA slow (trend)
input int    InpSlopeBars      = 10;       // Slope look-back (M1 candles)
input double InpTouchATR       = 0.25;     // Pullback touch tolerance (x ATR M1)
input bool   InpUseP21         = true;     // Entry: strong trend pullback to EMA 9-21
input bool   InpUseX921        = true;     // Entry: EMA9/21 cross with the trend
input bool   InpUseP50         = true;     // Entry: pullback to EMA50
input bool   InpUseBox         = true;     // Entry: flag / box breakout
input int    InpBoxBars        = 6;        // Box: candles
input double InpBoxATR         = 3.0;      // Box: range < ATR M1 x this
input bool   InpUseSC          = true;     // Entry: SCALP micro pullback to EMA9 (9 > 21 > 50)
input bool   InpUseTS          = true;     // Entry: trend start (range break + EMA50/200 cross)
input int    InpTSBoxBars      = 30;       // Trend start: range candles before the cross
input double InpTSBoxATR5      = 2.5;      // Trend start: range < ATR M5 x this
input int    InpTSCrossBars    = 20;       // Trend start: EMA50/200 cross not older than (candles)

input group "HTF filter"
input bool   InpNeedH1         = true;     // H1 trend must agree
input bool   InpH4LotTier      = true;     // H4 not agreeing -> half lot

input group "Chop filter (no new trades)"
input bool   InpUseChop        = true;     // Chop filter ON
input int    InpChopVotes      = 2;        // Chop when votes >= this
input double InpChopGapATR     = 1.0;      // Vote: |EMA50 - EMA200| < ATR M1 x this
input double InpChopSlopeATR   = 0.3;      // Vote: EMA50 move over slope bars < ATR M1 x this
input int    InpChopCrossBars  = 30;       // Vote: look-back for EMA50 crosses
input int    InpChopCrosses    = 4;        // Vote: crosses >= this
input double InpADXMin         = 20.0;     // Vote: M5 ADX(14) below this
input int    InpChopRangeBars  = 30;       // Vote: M1 range of N candles ...
input double InpChopRangeATR5  = 2.0;      // ... < ATR M5 x this, price on both sides of EMA50

input group "Levels (for HP setups)"
input double InpLevelTolUSD    = 2.0;      // Price within this $ of a level = at level
input bool   InpUseFib         = true;     // H1 fib golden zone 0.5 - 0.705
input int    InpFibFractal     = 3;        // H1 swing = fractal with N candles each side
input int    InpFibLookback    = 150;      // H1 candles to search swings
input bool   InpUseHTF         = true;     // D / W / M open-high-low-close (previous) + current opens
input bool   InpUsePivots      = true;     // Daily standard pivots P, R1-R3, S1-S3
input bool   InpUsePOC         = true;     // Previous day POC / VAH / VAL (tick volume profile)
input double InpPOCBinUSD      = 1.0;      // POC price bin ($)
input double InpValueAreaPct   = 70.0;     // Value area %
input bool   InpDrawLevels     = true;     // Draw levels near price
input double InpDrawRangeUSD   = 40.0;     // Draw levels within this $ of price

input group "Smart trailing - only in profit (no SL / no TP)"
input double InpBEStartUSD     = 0.8;      // BE lock after this $ move in profit
input double InpBELockUSD      = 0.1;      // BE lock at entry + this $
input bool   InpUsePartial     = false;    // Partial close ON
input double InpPartialUSD     = 1.5;      // Partial close at this $ move
input double InpPartialPct     = 50.0;     // Partial close %
input double InpTrailStartUSD  = 1.0;      // Trailing starts after this $ move
input double InpTrailUSD       = 0.5;      // Trailing distance ($)
input double InpTightTrailUSD  = 0.3;      // Trailing distance when EMA9 crosses EMA21 against ($)
input double InpMinProfitUSD   = 1.0;      // Close only if position net profit >= this (money $)
input double InpScalpTPUSD     = 0.0;      // Quick profit close at this $ move (virtual, only in profit, 0 = off)

input group "Recovery hand-over (RecoveryHedgeManager)"
input double InpHandoverUSD    = 2.0;      // Price $ against -> EA stops managing, recovery manager takes it
input bool   InpNoNewSideInRecovery = true; // No new trade on a side with a handed-over trade

input group "Limits"
input int    InpMaxSpreadPts   = 40;       // Max spread (points)
input int    InpMaxOpen        = 30;       // Max open trades (this EA)
input double InpMaxOwnLots     = 30.0;     // Max open lots (this EA)
input int    InpMaxTradesDay   = 0;        // Max new trades per day (legs count, 0 = off)
input int    InpMaxTradesHour  = 60;       // Max new trades per hour (0 = off)
input int    InpMinBarsBetween = 1;        // Min M1 candles between entries on one side
input double InpMaxAcctDirLots = 0.0;      // Max lots one direction, ALL magics on symbol (0 = off)
input double InpMaxFloatDDPct  = 30.0;     // No new trades when account floating loss > this % of balance (0 = off)
input double InpMinMarginLevel = 300.0;    // No new trades below this margin level % (0 = off)

input group "Daily min 1 trade"
input bool   InpMinOneTrade    = false;    // No trade yet today -> allow H1 neutral (half lot)
input int    InpMinTradeHour   = 16;       // ... from this server hour

input group "Session and news"
input int    InpStartHour      = 0;        // Session start (server hour)
input int    InpEndHour        = 24;       // Session end (server hour)
input int    InpFridayLastHour = 24;       // Friday: no new trades from this hour (24 = off)
input bool   InpUseNews        = true;     // News filter (MT5 calendar, live only)
input int    InpNewsBeforeMin  = 15;       // Minutes before high-impact news
input int    InpNewsAfterMin   = 15;       // Minutes after
input string InpNewsCurrency   = "USD";    // News currency

input group "Alerts and panel"
input bool   InpPush           = false;    // Push notification to phone
input bool   InpShowPanel      = true;     // Panel + buttons

//--- handles
int hE1 = INVALID_HANDLE, hE2 = INVALID_HANDLE, hE3 = INVALID_HANDLE, hE4 = INVALID_HANDLE;
int hATR1 = INVALID_HANDLE, hATR5 = INVALID_HANDLE, hADX5 = INVALID_HANDLE;
int hH1a = INVALID_HANDLE, hH1b = INVALID_HANDLE, hH4a = INVALID_HANDLE, hH4b = INVALID_HANDLE;

//--- M1 data (series: [0] = forming candle)
MqlRates r[];
double e9[], e21[], e50[], e200[];
double g_atr1 = 0.0, g_atr5 = 0.0, g_adx5 = 0.0;
int    g_need = 0;

//--- state
int      g_m1 = 0, g_h1 = 0, g_h4 = 0;
bool     g_strongUp = false, g_strongDn = false;
bool     g_chop = false;
string   g_chopWhy = "";
string   g_lastSig = "-", g_lastGate = "-", g_hpNote = "-";
datetime g_lastBar = 0, g_lastH1 = 0, g_lastD1 = 0, g_tsDone = 0;
datetime g_lastEntry[2] = {0, 0};
int      g_day = -1, g_tradesToday = 0, g_hourKey = -1, g_tradesHour = 0;
bool     g_paused = false;
int      g_hpDir = 0, g_hpLeft = 0;
double   g_hpLast = 0.0, g_hpLots = 0.0;

//--- levels
double   g_lv[];
string   g_lvN[];
double   g_fibBuyLo = 0, g_fibBuyHi = 0, g_fibSellLo = 0, g_fibSellHi = 0;

//--- news
datetime g_newsT[];
string   g_newsN[];
datetime g_newsLoad = 0;

#define PFX "M1T_"

//+------------------------------------------------------------------+
//| small helpers                                                     |
//+------------------------------------------------------------------+
string GVKey(const string k, const ulong t)
  { return "M1T" + IntegerToString(InpMagic) + "_" + k + "_" + IntegerToString((long)t); }
string GVName(const string k)
  { return "M1T" + IntegerToString(InpMagic) + "_" + k + "_" + _Symbol; }
double GVGet(const string n) { return GlobalVariableCheck(n) ? GlobalVariableGet(n) : 0.0; }
void   GVSet(const string n, const double v) { GlobalVariableSet(n, v); }

double NormVol(double v)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(st <= 0.0) st = 0.01;
   v = MathFloor(v / st + 1e-9) * st;
   if(v < mn - 1e-9) return 0.0;
   return NormalizeDouble(v, 2);
  }

void Notify(const string msg)
  {
   Print(msg);
   if(InpPush && !MQLInfoInteger(MQL_TESTER)) SendNotification("M1T " + _Symbol + ": " + msg);
  }

bool Buf(const int h, const int n, double &a[])
  {
   ArraySetAsSeries(a, true);
   return (CopyBuffer(h, 0, 0, n, a) == n);
  }

double Buf1(const int h, const int shift)
  {
   double a[];
   if(CopyBuffer(h, 0, shift, 1, a) != 1) return 0.0;
   return a[0];
  }

//+------------------------------------------------------------------+
//| init / deinit                                                     |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpLot <= 0.0 || InpHPLegs < 1 || InpHPLotPerLeg <= 0.0 || InpEMA1 >= InpEMA2 || InpEMA2 >= InpEMA3 || InpEMA3 >= InpEMA4)
     {
      Print("Inputs wrong: lot / legs must be > 0 and EMA1 < EMA2 < EMA3 < EMA4");
      return INIT_PARAMETERS_INCORRECT;
     }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(InpDeviationPts);
   trade.SetTypeFillingBySymbol(_Symbol);

   hE1   = iMA(_Symbol, PERIOD_M1, InpEMA1, 0, MODE_EMA, PRICE_CLOSE);
   hE2   = iMA(_Symbol, PERIOD_M1, InpEMA2, 0, MODE_EMA, PRICE_CLOSE);
   hE3   = iMA(_Symbol, PERIOD_M1, InpEMA3, 0, MODE_EMA, PRICE_CLOSE);
   hE4   = iMA(_Symbol, PERIOD_M1, InpEMA4, 0, MODE_EMA, PRICE_CLOSE);
   hATR1 = iATR(_Symbol, PERIOD_M1, 14);
   hATR5 = iATR(_Symbol, PERIOD_M5, 14);
   hADX5 = iADX(_Symbol, PERIOD_M5, 14);
   hH1a  = iMA(_Symbol, PERIOD_H1, InpEMA3, 0, MODE_EMA, PRICE_CLOSE);
   hH1b  = iMA(_Symbol, PERIOD_H1, InpEMA4, 0, MODE_EMA, PRICE_CLOSE);
   hH4a  = iMA(_Symbol, PERIOD_H4, InpEMA3, 0, MODE_EMA, PRICE_CLOSE);
   hH4b  = iMA(_Symbol, PERIOD_H4, InpEMA4, 0, MODE_EMA, PRICE_CLOSE);
   if(hE1 == INVALID_HANDLE || hE2 == INVALID_HANDLE || hE3 == INVALID_HANDLE || hE4 == INVALID_HANDLE ||
      hATR1 == INVALID_HANDLE || hATR5 == INVALID_HANDLE || hADX5 == INVALID_HANDLE ||
      hH1a == INVALID_HANDLE || hH1b == INVALID_HANDLE || hH4a == INVALID_HANDLE || hH4b == INVALID_HANDLE)
     {
      Print("Indicator handle failed");
      return INIT_FAILED;
     }

   g_need = MathMax(MathMax(InpChopCrossBars, InpChopRangeBars), MathMax(InpTSBoxBars + InpTSCrossBars, MathMax(InpSlopeBars, InpBoxBars))) + 6;

   g_paused      = (GVGet(GVName("PAUSE")) > 0.5);
   g_day         = (int)GVGet(GVName("DAY"));
   g_tradesToday = (int)GVGet(GVName("TDAY"));
   DayRoll();
   if(InpShowPanel) MakeButtons();
   EventSetTimer(1);
   return INIT_SUCCEEDED;
  }

void Rel(int &h) { if(h != INVALID_HANDLE) IndicatorRelease(h); h = INVALID_HANDLE; }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   Rel(hE1); Rel(hE2); Rel(hE3); Rel(hE4); Rel(hATR1); Rel(hATR5); Rel(hADX5);
   Rel(hH1a); Rel(hH1b); Rel(hH4a); Rel(hH4b);
   ObjectsDeleteAll(0, PFX);
   Comment("");
  }

void OnTimer() { if(InpShowPanel) Panel(); }

//+------------------------------------------------------------------+
//| day / hour counters                                               |
//+------------------------------------------------------------------+
void DayRoll()
  {
   MqlDateTime tm;
   TimeToStruct(TimeCurrent(), tm);
   int d = tm.year * 1000 + tm.day_of_year;
   if(d != g_day)
     {
      g_day = d;
      g_tradesToday = 0;
      GVSet(GVName("DAY"), g_day);
      GVSet(GVName("TDAY"), 0);
     }
   int hk = d * 24 + tm.hour;
   if(hk != g_hourKey) { g_hourKey = hk; g_tradesHour = 0; }
  }

void CountTrade(const int n)
  {
   g_tradesToday += n;
   g_tradesHour  += n;
   GVSet(GVName("TDAY"), g_tradesToday);
  }

//+------------------------------------------------------------------+
//| data                                                              |
//+------------------------------------------------------------------+
bool LoadM1()
  {
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, PERIOD_M1, 0, g_need, r) != g_need) return false;
   if(!Buf(hE1, g_need, e9) || !Buf(hE2, g_need, e21) || !Buf(hE3, g_need, e50) || !Buf(hE4, g_need, e200)) return false;
   g_atr1 = Buf1(hATR1, 1);
   g_atr5 = Buf1(hATR5, 1);
   g_adx5 = Buf1(hADX5, 1);
   return (g_atr1 > 0.0 && g_atr5 > 0.0);
  }

int M1Trend()
  {
   double sl = e50[1] - e50[1 + InpSlopeBars];
   if(e50[1] > e200[1] && sl > 0.0) return 1;
   if(e50[1] < e200[1] && sl < 0.0) return -1;
   return 0;
  }

bool Strong(const int dir)
  {
   if(dir > 0) return (e9[1] > e21[1] && e21[1] > e50[1] && e50[1] > e200[1] && e9[1] > e9[3] && e21[1] > e21[3]);
   return (e9[1] < e21[1] && e21[1] < e50[1] && e50[1] < e200[1] && e9[1] < e9[3] && e21[1] < e21[3]);
  }

int HTFTrend(const ENUM_TIMEFRAMES tf, const int ha, const int hb)
  {
   double a = Buf1(ha, 1), b = Buf1(hb, 1), c = iClose(_Symbol, tf, 1);
   if(a <= 0.0 || b <= 0.0 || c <= 0.0) return 0;
   if(c > a && a > b) return 1;
   if(c < a && a < b) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| chop filter                                                       |
//+------------------------------------------------------------------+
void UpdateChop()
  {
   int v = 0;
   string why = "";
   if(MathAbs(e50[1] - e200[1]) < g_atr1 * InpChopGapATR) { v++; why += "EMA gap "; }
   if(MathAbs(e50[1] - e50[1 + InpSlopeBars]) < g_atr1 * InpChopSlopeATR) { v++; why += "EMA50 flat "; }
   int cr = 0;
   for(int i = 1; i < InpChopCrossBars; i++)
     {
      bool a = (r[i].close > e50[i]), b = (r[i + 1].close > e50[i + 1]);
      if(a != b) cr++;
     }
   if(cr >= InpChopCrosses) { v++; why += "cross x" + IntegerToString(cr) + " "; }
   if(g_adx5 > 0.0 && g_adx5 < InpADXMin) { v++; why += StringFormat("ADX %.0f ", g_adx5); }
   double hh = r[1].high, ll = r[1].low;
   bool above = false, below = false;
   for(int i = 1; i <= InpChopRangeBars; i++)
     {
      hh = MathMax(hh, r[i].high);
      ll = MathMin(ll, r[i].low);
      if(r[i].close > e50[i]) above = true; else below = true;
     }
   if(hh - ll < g_atr5 * InpChopRangeATR5 && above && below) { v++; why += "small range "; }
   g_chop    = (InpUseChop && v >= InpChopVotes);
   g_chopWhy = (v > 0 ? why : "none") + "(" + IntegerToString(v) + "/" + IntegerToString(InpChopVotes) + ")";
  }

//+------------------------------------------------------------------+
//| levels: H1 fib, previous day POC, HTF OHLC, daily pivots          |
//+------------------------------------------------------------------+
void AddLv(const double p, const string n)
  {
   if(p <= 0.0) return;
   int c = ArraySize(g_lv);
   ArrayResize(g_lv, c + 1);
   ArrayResize(g_lvN, c + 1);
   g_lv[c]  = p;
   g_lvN[c] = n;
  }

void AddOHLC(const ENUM_TIMEFRAMES tf, const string t)
  {
   AddLv(iHigh(_Symbol, tf, 1),  "P" + t + "H");
   AddLv(iLow(_Symbol, tf, 1),   "P" + t + "L");
   AddLv(iClose(_Symbol, tf, 1), "P" + t + "C");
   AddLv(iOpen(_Symbol, tf, 1),  "P" + t + "O");
   AddLv(iOpen(_Symbol, tf, 0),  t + "O");
  }

void CalcPivots()
  {
   double h = iHigh(_Symbol, PERIOD_D1, 1), l = iLow(_Symbol, PERIOD_D1, 1), c = iClose(_Symbol, PERIOD_D1, 1);
   if(h <= 0.0 || l <= 0.0 || c <= 0.0) return;
   double p = (h + l + c) / 3.0;
   AddLv(p, "PP");
   AddLv(2.0 * p - l, "R1");
   AddLv(2.0 * p - h, "S1");
   AddLv(p + (h - l), "R2");
   AddLv(p - (h - l), "S2");
   AddLv(h + 2.0 * (p - l), "R3");
   AddLv(l - 2.0 * (h - p), "S3");
  }

void CalcPOC()
  {
   datetime t0 = iTime(_Symbol, PERIOD_D1, 1), t1 = iTime(_Symbol, PERIOD_D1, 0);
   if(t0 <= 0 || t1 <= t0) return;
   MqlRates m[];
   int n = CopyRates(_Symbol, PERIOD_M5, t0, t1 - 1, m);
   if(n < 10) return;
   double lo = m[0].low, hi = m[0].high;
   for(int i = 1; i < n; i++) { lo = MathMin(lo, m[i].low); hi = MathMax(hi, m[i].high); }
   double bin = MathMax(InpPOCBinUSD, _Point);
   int nb = (int)MathFloor((hi - lo) / bin) + 1;
   if(nb < 1 || nb > 5000) return;
   double vol[];
   ArrayResize(vol, nb);
   ArrayInitialize(vol, 0.0);
   double tot = 0.0;
   for(int i = 0; i < n; i++)
     {
      int a = (int)MathFloor((m[i].low - lo) / bin), b = (int)MathFloor((m[i].high - lo) / bin);
      a = MathMax(0, MathMin(nb - 1, a));
      b = MathMax(0, MathMin(nb - 1, b));
      double per = (double)m[i].tick_volume / (double)(b - a + 1);
      for(int k = a; k <= b; k++) vol[k] += per;
      tot += (double)m[i].tick_volume;
     }
   if(tot <= 0.0) return;
   int poc = 0;
   for(int k = 1; k < nb; k++) if(vol[k] > vol[poc]) poc = k;
   double acc = vol[poc];
   int up = poc, dn = poc;
   while(acc < tot * InpValueAreaPct / 100.0 && (up < nb - 1 || dn > 0))
     {
      double vu = (up < nb - 1 ? vol[up + 1] : -1.0), vd = (dn > 0 ? vol[dn - 1] : -1.0);
      if(vu >= vd) { up++; acc += vol[up]; }
      else         { dn--; acc += vol[dn]; }
     }
   AddLv(lo + (poc + 0.5) * bin, "POC");
   AddLv(lo + (up + 1.0) * bin, "VAH");
   AddLv(lo + dn * bin, "VAL");
  }

void CalcFib()
  {
   g_fibBuyLo = g_fibBuyHi = g_fibSellLo = g_fibSellHi = 0.0;
   int n = InpFibLookback, f = InpFibFractal;
   MqlRates h[];
   ArraySetAsSeries(h, true);
   if(CopyRates(_Symbol, PERIOD_H1, 0, n, h) != n) return;
   int sh[], sl[];
   for(int i = f + 1; i < n - f; i++)
     {
      bool isH = true, isL = true;
      for(int k = 1; k <= f; k++)
        {
         if(h[i].high <= h[i - k].high || h[i].high < h[i + k].high) isH = false;
         if(h[i].low  >= h[i - k].low  || h[i].low  > h[i + k].low)  isL = false;
        }
      if(isH) { int c = ArraySize(sh); ArrayResize(sh, c + 1); sh[c] = i; }
      if(isL) { int c = ArraySize(sl); ArrayResize(sl, c + 1); sl[c] = i; }
     }
   // buy: newest swing high and the first swing low older than it (low -> high leg)
   if(ArraySize(sh) > 0)
     {
      int a = sh[0], b = -1;
      for(int j = 0; j < ArraySize(sl); j++) if(sl[j] > a) { b = sl[j]; break; }
      if(b > 0)
        {
         double rg = h[a].high - h[b].low;
         if(rg > 0.0) { g_fibBuyHi = h[a].high - rg * 0.5; g_fibBuyLo = h[a].high - rg * 0.705; }
        }
     }
   // sell: newest swing low and the first swing high older than it (high -> low leg)
   if(ArraySize(sl) > 0)
     {
      int a = sl[0], b = -1;
      for(int j = 0; j < ArraySize(sh); j++) if(sh[j] > a) { b = sh[j]; break; }
      if(b > 0)
        {
         double rg = h[b].high - h[a].low;
         if(rg > 0.0) { g_fibSellLo = h[a].low + rg * 0.5; g_fibSellHi = h[a].low + rg * 0.705; }
        }
     }
  }

void UpdateLevels()
  {
   ArrayResize(g_lv, 0);
   ArrayResize(g_lvN, 0);
   if(InpUseHTF)    { AddOHLC(PERIOD_D1, "D"); AddOHLC(PERIOD_W1, "W"); AddOHLC(PERIOD_MN1, "M"); }
   if(InpUsePivots) CalcPivots();
   if(InpUsePOC)    CalcPOC();
   if(InpUseFib)    CalcFib();
   DrawLevels();
  }

bool NearLevel(const int dir, string &why)
  {
   double px = (dir > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
   double tol = InpLevelTolUSD;
   if(InpUseFib)
     {
      if(dir > 0 && g_fibBuyLo > 0.0 && px >= g_fibBuyLo - tol && px <= g_fibBuyHi + tol) { why = "FIB"; return true; }
      if(dir < 0 && g_fibSellLo > 0.0 && px >= g_fibSellLo - tol && px <= g_fibSellHi + tol) { why = "FIB"; return true; }
     }
   double best = tol + 1.0;
   for(int i = 0; i < ArraySize(g_lv); i++)
     {
      double d = MathAbs(px - g_lv[i]);
      if(d <= tol && d < best) { best = d; why = g_lvN[i]; }
     }
   return (best <= tol);
  }

void DrawLevels()
  {
   ObjectsDeleteAll(0, PFX + "L_");
   if(!InpDrawLevels) return;
   double px = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   for(int i = 0; i < ArraySize(g_lv); i++)
     {
      if(MathAbs(g_lv[i] - px) > InpDrawRangeUSD) continue;
      string n = PFX + "L_" + g_lvN[i];
      color c = clrSilver;
      if(StringFind(g_lvN[i], "POC") >= 0 || StringFind(g_lvN[i], "VA") >= 0) c = clrOrange;
      else if(StringLen(g_lvN[i]) == 2 && (StringGetCharacter(g_lvN[i], 0) == 'R' || StringGetCharacter(g_lvN[i], 0) == 'S' || g_lvN[i] == "PP")) c = clrMediumPurple;
      HLine(n, g_lv[i], c, g_lvN[i]);
     }
   if(InpUseFib && g_fibBuyLo > 0.0)  { HLine(PFX + "L_FibB1", g_fibBuyHi, clrDodgerBlue, "Buy fib 0.5"); HLine(PFX + "L_FibB2", g_fibBuyLo, clrDodgerBlue, "Buy fib 0.705"); }
   if(InpUseFib && g_fibSellLo > 0.0) { HLine(PFX + "L_FibS1", g_fibSellLo, clrTomato, "Sell fib 0.5"); HLine(PFX + "L_FibS2", g_fibSellHi, clrTomato, "Sell fib 0.705"); }
  }

void HLine(const string n, const double p, const color c, const string txt)
  {
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_HLINE, 0, 0, p);
   ObjectSetDouble(0, n, OBJPROP_PRICE, p);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_BACK, true);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
   ObjectSetString(0, n, OBJPROP_TOOLTIP, txt + " " + DoubleToString(p, _Digits));
  }

//+------------------------------------------------------------------+
//| news (MT5 calendar, live only)                                    |
//+------------------------------------------------------------------+
void LoadNews()
  {
   if(g_newsLoad != 0 && TimeCurrent() - g_newsLoad < 600) return;
   g_newsLoad = TimeCurrent();
   ArrayResize(g_newsT, 0);
   ArrayResize(g_newsN, 0);
   datetime now = TimeTradeServer();
   MqlCalendarValue v[];
   int n = CalendarValueHistory(v, now - 3 * 3600, now + 12 * 3600, NULL, InpNewsCurrency);
   for(int i = 0; i < n; i++)
     {
      MqlCalendarEvent ev;
      if(!CalendarEventById(v[i].event_id, ev)) continue;
      if(ev.importance != CALENDAR_IMPORTANCE_HIGH) continue;
      int c = ArraySize(g_newsT);
      ArrayResize(g_newsT, c + 1);
      ArrayResize(g_newsN, c + 1);
      g_newsT[c] = v[i].time;
      g_newsN[c] = ev.name;
     }
  }

bool NewsNow(string &name)
  {
   if(!InpUseNews || MQLInfoInteger(MQL_TESTER)) return false;
   LoadNews();
   datetime now = TimeTradeServer();
   for(int i = 0; i < ArraySize(g_newsT); i++)
      if(now >= g_newsT[i] - InpNewsBeforeMin * 60 && now <= g_newsT[i] + InpNewsAfterMin * 60)
        { name = g_newsN[i] + " " + TimeToString(g_newsT[i], TIME_MINUTES); return true; }
   return false;
  }

//+------------------------------------------------------------------+
//| own positions                                                     |
//+------------------------------------------------------------------+
bool IsOwn()
  { return (PositionGetInteger(POSITION_MAGIC) == InpMagic && PositionGetString(POSITION_SYMBOL) == _Symbol); }

bool HandedOver(const ulong t) { return (GVGet(GVKey("H", t)) > 0.5); }

void OwnStats(int &cnt, double &lots, double &pl, int &hand, bool &recBuy, bool &recSell)
  {
   cnt = 0; lots = 0.0; pl = 0.0; hand = 0; recBuy = false; recSell = false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !IsOwn()) continue;
      cnt++;
      lots += PositionGetDouble(POSITION_VOLUME);
      pl   += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(HandedOver(t))
        {
         hand++;
         if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) recBuy = true; else recSell = true;
        }
     }
  }

double AcctDirLots(const int dir)
  {
   double s = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      bool b = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if((dir > 0) == b) s += PositionGetDouble(POSITION_VOLUME);
     }
   return s;
  }

void CleanGV()
  {
   string pre = "M1T" + IntegerToString(InpMagic) + "_";
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
     {
      string n = GlobalVariableName(i);
      if(StringFind(n, pre) != 0) continue;
      string parts[];
      if(StringSplit(n, '_', parts) != 3) continue;
      if(parts[1] != "L" && parts[1] != "P" && parts[1] != "H") continue;
      ulong t = (ulong)StringToInteger(parts[2]);
      if(!PositionSelectByTicket(t)) GlobalVariableDel(n);
     }
  }

//+------------------------------------------------------------------+
//| gate: reason that blocks a NEW trade ("" = allowed)               |
//+------------------------------------------------------------------+
string Gate(const int dir, const double lots, const int legs)
  {
   if(g_paused) return "PAUSED (button)";
   MqlDateTime tm;
   TimeToStruct(TimeCurrent(), tm);
   if(tm.hour < InpStartHour || tm.hour >= InpEndHour) return "outside session";
   if(tm.day_of_week == 5 && tm.hour >= InpFridayLastHour) return "Friday cutoff";
   if(SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpreadPts) return "spread high";
   string nn = "";
   if(NewsNow(nn)) return "NEWS: " + nn;
   if(InpMinMarginLevel > 0.0 && AccountInfoDouble(ACCOUNT_MARGIN) > 0.0 &&
      AccountInfoDouble(ACCOUNT_MARGIN_LEVEL) < InpMinMarginLevel) return "margin level low";
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(InpMaxFloatDDPct > 0.0 && bal > 0.0)
     {
      double dd = (bal - AccountInfoDouble(ACCOUNT_EQUITY)) / bal * 100.0;
      if(dd > InpMaxFloatDDPct) return StringFormat("account floating DD %.1f%% > %.1f%%", dd, InpMaxFloatDDPct);
     }
   if(InpMaxTradesDay > 0 && g_tradesToday + legs > InpMaxTradesDay) return "max trades today";
   if(InpMaxTradesHour > 0 && g_tradesHour + legs > InpMaxTradesHour) return "max trades this hour";
   int d = (dir > 0 ? 0 : 1);
   if(g_lastEntry[d] > 0 && (iTime(_Symbol, PERIOD_M1, 0) - g_lastEntry[d]) / 60 < InpMinBarsBetween) return "too soon after last entry";
   int cnt, hand; double ol, pl; bool rb, rs;
   OwnStats(cnt, ol, pl, hand, rb, rs);
   if(cnt + legs > InpMaxOpen) return "max open trades";
   if(ol + lots > InpMaxOwnLots + 1e-9) return "max own lots";
   if(InpNoNewSideInRecovery && ((dir > 0 && rb) || (dir < 0 && rs))) return "side in recovery (handed over)";
   if(InpMaxAcctDirLots > 0.0 && AcctDirLots(dir) + lots > InpMaxAcctDirLots) return "account lots cap (all EAs)";
   return "";
  }

//+------------------------------------------------------------------+
//| orders                                                            |
//+------------------------------------------------------------------+
double OpenLots(const int dir, const double total, const string cmt)
  {
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double rem = NormVol(total), done = 0.0;
   int guard = 0;
   while(rem > 0.0 && guard++ < 20)
     {
      double v = NormVol(MathMin(rem, mx));
      if(v <= 0.0) break;
      double px = (dir > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
      double mg = 0.0;
      ENUM_ORDER_TYPE ot = (dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL);
      if(!OrderCalcMargin(ot, _Symbol, v, px, mg) || mg > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
        { Print("Not enough free margin for ", DoubleToString(v, 2), " lots - skipped"); break; }
      bool ok = (dir > 0 ? trade.Buy(v, _Symbol, 0.0, 0.0, 0.0, cmt) : trade.Sell(v, _Symbol, 0.0, 0.0, 0.0, cmt));
      uint rc = trade.ResultRetcode();
      if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
        { Print("Order failed: ", trade.ResultRetcodeDescription()); break; }
      done += v;
      rem = NormVol(rem - v);
     }
   return done;
  }

//+------------------------------------------------------------------+
//| entry triggers (closed candle [1])                                |
//+------------------------------------------------------------------+
string Trigger(const int dir, const bool strong)
  {
   double tol = g_atr1 * InpTouchATR;
   bool bull = (r[1].close > r[1].open), bear = (r[1].close < r[1].open);
   if(dir > 0)
     {
      if(strong && InpUseP21 && r[1].low <= e9[1] + tol && r[1].low > e50[1] && r[1].close > e21[1] && bull) return "P21";
      if(InpUseX921 && e9[1] > e21[1] && e9[2] <= e21[2] && r[1].close > e50[1]) return "X921";
      if(InpUseP50 && r[1].low <= e50[1] + tol && r[1].close > e50[1] && r[1].low > e200[1] && bull) return "P50";
     }
   else
     {
      if(strong && InpUseP21 && r[1].high >= e9[1] - tol && r[1].high < e50[1] && r[1].close < e21[1] && bear) return "P21";
      if(InpUseX921 && e9[1] < e21[1] && e9[2] >= e21[2] && r[1].close < e50[1]) return "X921";
      if(InpUseP50 && r[1].high >= e50[1] - tol && r[1].close < e50[1] && r[1].high < e200[1] && bear) return "P50";
     }
   if(InpUseBox)
     {
      double hh = r[2].high, ll = r[2].low;
      for(int i = 2; i <= InpBoxBars + 1; i++) { hh = MathMax(hh, r[i].high); ll = MathMin(ll, r[i].low); }
      double body = MathAbs(r[1].close - r[1].open);
      if(hh - ll > 0.0 && hh - ll < g_atr1 * InpBoxATR && body >= g_atr1 * 0.3)
        {
         if(dir > 0 && ll > e50[1] - tol && r[1].close > hh && bull) return "BOX";
         if(dir < 0 && hh < e50[1] + tol && r[1].close < ll && bear) return "BOX";
        }
     }
   if(InpUseSC)
     {
      if(dir > 0 && e9[1] > e21[1] && e21[1] > e50[1] && r[1].low <= e9[1] + tol && r[1].close > e9[1] && bull) return "SC";
      if(dir < 0 && e9[1] < e21[1] && e21[1] < e50[1] && r[1].high >= e9[1] - tol && r[1].close < e9[1] && bear) return "SC";
     }
   return "";
  }

// trend start: fresh EMA50/200 cross + close breaks the range before the cross
int TrendStart()
  {
   if(!InpUseTS) return 0;
   for(int i = 1; i <= InpTSCrossBars; i++)
     {
      int dir = 0;
      if(e50[i] > e200[i] && e50[i + 1] <= e200[i + 1]) dir = 1;
      if(e50[i] < e200[i] && e50[i + 1] >= e200[i + 1]) dir = -1;
      if(dir == 0) continue;
      if(r[i].time <= g_tsDone) return 0;
      int a = i + 1, b = MathMin(i + InpTSBoxBars, g_need - 1);
      double hh = r[a].high, ll = r[a].low;
      for(int k = a; k <= b; k++) { hh = MathMax(hh, r[k].high); ll = MathMin(ll, r[k].low); }
      if(hh - ll >= g_atr5 * InpTSBoxATR5) return 0;
      if(dir > 0 && r[1].close > hh && r[1].close > r[1].open) { g_tsDone = r[i].time; return 1; }
      if(dir < 0 && r[1].close < ll && r[1].close < r[1].open) { g_tsDone = r[i].time; return -1; }
      return 0;
     }
   return 0;
  }

//+------------------------------------------------------------------+
//| entries                                                           |
//+------------------------------------------------------------------+
void Entries()
  {
   g_m1 = M1Trend();
   g_strongUp = Strong(1);
   g_strongDn = Strong(-1);
   g_h1 = HTFTrend(PERIOD_H1, hH1a, hH1b);
   g_h4 = HTFTrend(PERIOD_H4, hH4a, hH4b);
   UpdateChop();
   if(g_hpDir != 0 && (g_m1 != g_hpDir || g_chop)) { g_hpDir = 0; g_hpLeft = 0; g_hpNote = "HP ended (trend / chop)"; }
   int dir = 0;
   string sig = "";
   bool ts = false;
   int t = TrendStart();                      // range breakout: allowed even while chop votes are on
   if(t != 0) { dir = t; sig = "TS"; ts = true; }
   else if(g_chop) { g_lastGate = "CHOP: " + g_chopWhy; return; }
   else if(g_m1 != 0)
     {
      dir = g_m1;
      sig = Trigger(dir, dir > 0 ? g_strongUp : g_strongDn);
     }
   if(dir == 0 || sig == "") return;

   MqlDateTime tm;
   TimeToStruct(TimeCurrent(), tm);
   bool fb = false;
   if(InpNeedH1 && g_h1 != dir)
     {
      if(InpMinOneTrade && g_tradesToday == 0 && tm.hour >= InpMinTradeHour && g_h1 != -dir) fb = true;
      else { g_lastGate = "H1 not with " + (dir > 0 ? "BUY" : "SELL") + " (" + sig + ")"; return; }
     }

   bool strong = (dir > 0 ? g_strongUp : g_strongDn);
   string lv = "";
   bool hp = (InpUseHP && !ts && !fb && strong && g_h1 == dir && g_h4 == dir && (!InpHPNeedLevel || NearLevel(dir, lv)));
   bool half = (ts || fb || (InpH4LotTier && g_h4 != dir));
   string side = (dir > 0 ? "B" : "S");
   double px = (dir > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));

   // continuing HP legs (step > 0)
   if(g_hpDir == dir && g_hpLeft > 0 && MathAbs(px - g_hpLast) >= InpHPLegStepUSD)
     {
      double lot = NormVol(InpHPLotPerLeg);
      if(g_hpLots + lot > InpHPMaxLots + 1e-9) { g_hpLeft = 0; g_hpNote = "HP max lots reached"; return; }
      string g = Gate(dir, lot, 1);
      if(g != "") { g_lastGate = g; return; }
      double got = OpenLots(dir, lot, InpComment + " HP " + side + " " + sig + " leg");
      if(got > 0.0)
        {
         g_hpLeft--; g_hpLast = px; g_hpLots += got;
         CountTrade(1);
         g_lastEntry[dir > 0 ? 0 : 1] = iTime(_Symbol, PERIOD_M1, 0);
         g_lastSig = "HP leg " + side + " " + sig;
         g_hpNote = StringFormat("HP %s: %.2f lots, %d legs left", side, g_hpLots, g_hpLeft);
         Notify(StringFormat("HP leg %s %s %.2f lots @%s", side, sig, got, DoubleToString(px, _Digits)));
        }
      return;
     }

   if(hp)
     {
      int legs = InpHPLegs;
      double lot = NormVol(InpHPLotPerLeg);
      if(lot <= 0.0) return;
      int maxLegs = (int)MathFloor(InpHPMaxLots / lot + 1e-9);
      legs = MathMax(1, MathMin(legs, maxLegs));
      int now = (InpHPLegStepUSD > 0.0 ? 1 : legs);
      string g = Gate(dir, lot * now, now);
      if(g != "") { g_lastGate = g; return; }
      int opened = 0;
      double got = 0.0;
      for(int k = 0; k < now; k++)
        {
         double o = OpenLots(dir, lot, InpComment + " HP " + side + " " + sig + " " + lv);
         if(o <= 0.0) break;
         opened++; got += o;
        }
      if(opened == 0) return;
      CountTrade(opened);
      g_lastEntry[dir > 0 ? 0 : 1] = iTime(_Symbol, PERIOD_M1, 0);
      g_hpDir = dir; g_hpLeft = legs - opened; g_hpLast = px; g_hpLots = got;
      g_lastSig = "HP " + side + " " + sig + " @" + lv;
      g_hpNote = StringFormat("HP %s: %d legs x %.2f = %.2f lots (%d left)", side, opened, lot, got, g_hpLeft);
      Notify(StringFormat("HP %s %s at %s: %d legs x %.2f lots @%s", side, sig, lv, opened, lot, DoubleToString(px, _Digits)));
      return;
     }

   double lots = NormVol(half ? InpLot * InpHalfMult : InpLot);
   if(lots <= 0.0) lots = NormVol(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN));
   string g = Gate(dir, lots, 1);
   if(g != "") { g_lastGate = g; return; }
   string tier = (fb ? "FB" : (half ? "half" : "full"));
   double got = OpenLots(dir, lots, InpComment + " " + side + " " + sig + " " + tier);
   if(got <= 0.0) return;
   CountTrade(1);
   g_lastEntry[dir > 0 ? 0 : 1] = iTime(_Symbol, PERIOD_M1, 0);
   g_lastSig = side + " " + sig + " " + tier;
   g_lastGate = "-";
   Notify(StringFormat("%s %s (%s) %.2f lots @%s", (dir > 0 ? "BUY" : "SELL"), sig, tier, got, DoubleToString(px, _Digits)));
  }

//+------------------------------------------------------------------+
//| smart trailing - only in profit, never closes a loss              |
//+------------------------------------------------------------------+
void ManageTrades()
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   bool momUpEnd = false, momDnEnd = false;
   if(ArraySize(e9) > 2 && ArraySize(e21) > 2)
     {
      momUpEnd = (e9[1] < e21[1]);
      momDnEnd = (e9[1] > e21[1]);
     }
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !IsOwn() || HandedOver(t)) continue;
      bool buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double op = PositionGetDouble(POSITION_PRICE_OPEN), vol = PositionGetDouble(POSITION_VOLUME);
      double pl = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double fav = (buy ? bid - op : op - ask);

      if(fav <= -InpHandoverUSD)
        {
         GVSet(GVKey("H", t), 1.0);
         Notify(StringFormat("#%I64u %s handed over to recovery manager ($%.2f against)", t, (buy ? "BUY" : "SELL"), -fav));
         continue;
        }

      if(InpScalpTPUSD > 0.0 && fav >= InpScalpTPUSD && pl >= InpMinProfitUSD)
        {
         if(trade.PositionClose(t)) { Notify(StringFormat("#%I64u scalp profit %.2f", t, pl)); continue; }
         Print("Close failed: ", trade.ResultRetcodeDescription());
        }

      string kL = GVKey("L", t), kP = GVKey("P", t);
      double lock = GVGet(kL);

      if(fav >= InpBEStartUSD)
        {
         double be = (buy ? op + InpBELockUSD : op - InpBELockUSD);
         if(lock <= 0.0 || (buy ? be > lock : be < lock)) lock = be;
        }

      if(InpUsePartial && GVGet(kP) < 0.5 && fav >= InpPartialUSD && pl >= InpMinProfitUSD)
        {
         double part = NormVol(vol * InpPartialPct / 100.0);
         if(part >= mn && vol - part >= mn - 1e-9)
           {
            if(trade.PositionClosePartial(t, part))
              {
               GVSet(kP, 1.0);
               Notify(StringFormat("#%I64u partial %.2f lots in profit", t, part));
              }
            else Print("Partial close failed: ", trade.ResultRetcodeDescription());
           }
         else GVSet(kP, 1.0);
        }

      if(fav >= InpTrailStartUSD)
        {
         double dist = ((buy && momUpEnd) || (!buy && momDnEnd)) ? InpTightTrailUSD : InpTrailUSD;
         double c = (buy ? bid - dist : ask + dist);
         if(lock <= 0.0 || (buy ? c > lock : c < lock)) lock = c;
        }

      if(lock > 0.0)
        {
         GVSet(kL, lock);
         bool hit = (buy ? bid <= lock : ask >= lock);
         if(hit && pl >= InpMinProfitUSD)
           {
            if(trade.PositionClose(t))
               Notify(StringFormat("#%I64u closed in profit %.2f (trail)", t, pl));
            else Print("Close failed: ", trade.ResultRetcodeDescription());
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| buttons and panel                                                 |
//+------------------------------------------------------------------+
void Button(const string n, const string txt, const int y, const color bg)
  {
   if(ObjectFind(0, n) < 0) ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, 190);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, 180);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, 24);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, n, OBJPROP_STATE, false);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
  }

void MakeButtons()
  {
   Button(PFX + "B_PAUSE", g_paused ? "RESUME new trades" : "PAUSE new trades", 30, g_paused ? clrDarkGreen : clrFireBrick);
   Button(PFX + "B_CLOSEP", "Close profit trades", 58, clrSteelBlue);
   Button(PFX + "B_BASKET", "Close all (only if net profit)", 86, clrDarkSlateBlue);
  }

void CloseProfitTrades()
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !IsOwn() || HandedOver(t)) continue;
      double pl = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(pl >= InpMinProfitUSD && trade.PositionClose(t)) n++;
     }
   Notify("Button: closed " + IntegerToString(n) + " profit trades");
  }

void CloseBasketIfProfit()
  {
   double s = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !IsOwn() || HandedOver(t)) continue;
      s += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   if(s < InpMinProfitUSD) { Notify(StringFormat("Button: basket net %.2f - not in profit, NOT closed", s)); return; }
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !IsOwn() || HandedOver(t)) continue;
      if(trade.PositionClose(t)) n++;
     }
   Notify(StringFormat("Button: basket net %.2f closed (%d trades)", s, n));
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(sparam == PFX + "B_PAUSE")
     {
      g_paused = !g_paused;
      GVSet(GVName("PAUSE"), g_paused ? 1.0 : 0.0);
      Notify(g_paused ? "Paused - no new trades" : "Resumed");
      MakeButtons();
     }
   else if(sparam == PFX + "B_CLOSEP") { CloseProfitTrades(); MakeButtons(); }
   else if(sparam == PFX + "B_BASKET") { CloseBasketIfProfit(); MakeButtons(); }
   ChartRedraw();
  }

string Dir(const int d) { return d > 0 ? "UP" : (d < 0 ? "DOWN" : "none"); }

void Panel()
  {
   int cnt, hand; double lots, pl; bool rb, rs;
   OwnStats(cnt, lots, pl, hand, rb, rs);
   string lvB = "", lvS = "";
   bool nb = NearLevel(1, lvB), ns = NearLevel(-1, lvS);
   string s = "GoldM1TrendEA v1.01 SCALPER  magic " + IntegerToString(InpMagic) + (g_paused ? "   [PAUSED]" : "") + "\n";
   s += "M1: " + Dir(g_m1) + (g_strongUp ? " (STRONG up 9>21>50>200)" : (g_strongDn ? " (STRONG down)" : "")) +
        "   H1: " + Dir(g_h1) + "   H4: " + Dir(g_h4) + "\n";
   s += "Chop: " + (g_chop ? "YES - " : "no - ") + g_chopWhy + StringFormat("   ATR M1 %.2f  ADX M5 %.0f", g_atr1, g_adx5) + "\n";
   s += "Level: buy " + (nb ? lvB : "-") + " / sell " + (ns ? lvS : "-") +
        StringFormat("   Fib buy %.2f-%.2f  sell %.2f-%.2f", g_fibBuyLo, g_fibBuyHi, g_fibSellLo, g_fibSellHi) + "\n";
   s += "Last signal: " + g_lastSig + "   Blocked: " + g_lastGate + "\n";
   s += "HP: " + g_hpNote + StringFormat("   (legs %d x %.2f lot)", InpHPLegs, InpHPLotPerLeg) + "\n";
   s += StringFormat("Trades today %d/%d  hour %d/%d   Open %d (%.2f lots)  P/L %.2f   Handed to recovery: %d",
                     g_tradesToday, InpMaxTradesDay, g_tradesHour, InpMaxTradesHour, cnt, lots, pl, hand) + "\n";
   s += "No SL / no TP - closes only in profit. Losers -> RecoveryHedgeManager (watch magic " + IntegerToString(InpMagic) + ")";
   Comment(s);
  }

//+------------------------------------------------------------------+
//| tick                                                              |
//+------------------------------------------------------------------+
void OnTick()
  {
   DayRoll();
   datetime bar = iTime(_Symbol, PERIOD_M1, 0);
   bool newBar = (bar != g_lastBar && bar > 0);
   bool ok = true;
   if(newBar || ArraySize(e9) == 0) ok = LoadM1();
   ManageTrades();                            // trailing runs every tick
   if(!newBar || !ok) return;
   g_lastBar = bar;

   datetime h1 = iTime(_Symbol, PERIOD_H1, 0), d1 = iTime(_Symbol, PERIOD_D1, 0);
   if(h1 != g_lastH1 || d1 != g_lastD1)
     {
      g_lastH1 = h1;
      g_lastD1 = d1;
      UpdateLevels();
      CleanGV();
     }
   Entries();
   if(MQLInfoInteger(MQL_TESTER) && InpShowPanel) Panel();
  }
//+------------------------------------------------------------------+
