//+------------------------------------------------------------------+
//|                                           ICTZoneScalperEA.mq5   |
//|        XAUUSD / BTCUSD  HTF zones + M1 liquidity sweep / BOS      |
//+------------------------------------------------------------------+
//| STRATEGY SUMMARY
//|  1. H1 trend (closed bars only):
//|     UP   = EMA21 > EMA34 on H1 AND last H1 BOS was up (close above the last confirmed
//|            H1 swing high) with no close below the last confirmed H1 swing low since.
//|     DOWN = exact mirror. Anything else = no new trades.
//|     UP = BUY scalps only, DOWN = SELL scalps only.
//|  2. Key levels: previous completed Y / 6M / Q / M / W / 3D / D candle High, Low, Open,
//|     Close + current candle Open. Y / 6M / Q are built from MN1 bars (calendar year,
//|     Jan-Jun / Jul-Dec, calendar quarter). 3D is built from D1 bars in 3-day blocks
//|     counted from Inp3DAnchor.
//|  3. Dynamic levels: EMA21 and EMA34 on H1, H4, D1 (closed bar values).
//|  4. Fibonacci: last confirmed H1 swing leg in the trend direction, reaction zone
//|     50% - 61.8% (78.6% optional).
//|  5. Unfilled M15 / M5 fair value gaps.
//|  6. All of the above become "items". Items closer than 0.25 x ATR(14,H1) merge into one
//|     zone. Zone score = sum of the weights of the distinct sources inside the zone.
//|  7. BUY signal: H1 UP + an M1 or M5 candle wicks below the last swing low or a zone level
//|     and closes back above it, inside a zone with score >= InpMinScore (liquidity sweep)
//|     + within InpBOSWithinBars M1 bars an M1 candle closes above the last confirmed M1
//|     swing high (BOS). SELL = exact mirror.
//|  8. Entry: market on the BOS close, or a limit inside the M1 FVG left by the BOS move.
//|     SL beyond the sweep wick + spread + 0.1 x ATR(M1). TP at the next opposite zone
//|     (or fixed R). Trade skipped if R:R < InpMinRR. At 1R: partial close + breakeven,
//|     then the SL trails behind confirmed M1 swings.
//|  9. FAST MODE (InpStrategy = FAST, v1.10): on every closed M1 candle, enter in the H1 trend
//|     direction (EMA21/34 only by default, or the strict trend). Up to InpFastMaxOpen trades
//|     open at once, SL / TP = ATR(M1) multiples, small risk per trade. Optional filters:
//|     candle must close in the trend direction, price must be inside a zone. All protections
//|     (daily loss, equity stop, spread, session, news) still apply.
//| 10. v1.20 SCALPING: FAST is the default strategy. Entry on every candle or only on an M1
//|     EMA21 pullback (touch + close back in the trend direction). Breakeven after 50% of the
//|     TP distance, time stop after 1 minute, separate tight spread filter for scalping,
//|     max open trades as an input for both strategies, 24 h by default.
//| 11. v1.30: FAST mode trend timeframe input (H1 / M15 / M5) for the EMA21/34 trend.
//|     Smaller timeframe = trend flips sooner (catches fast moves), but more false signals.
//|     Strict trend (EMA + structure) always uses H1.
//|
//| ASSUMPTIONS
//|  - Analysis uses closed bars only (index >= 1). A fractal at bar k with N bars per side
//|    is used only when its right side is closed (k - N >= 1). Swings that must exist before
//|    the sweep / BOS candle need k - N >= 2. Nothing uses bar 0 except prices for orders.
//|  - Current period opens (DO, WO, MO, QO, 6MO, YO, 3DO) are fixed once the period starts.
//|  - Calendar periods follow the broker server time of the MN1 / W1 / D1 bars.
//|  - 3-day blocks are calendar days from Inp3DAnchor. If the previous block has no bars
//|    (weekend), the most recent earlier block with bars is used.
//|  - A previous Y / 6M / Q period is used only when all of its months are in the MN1 history.
//|  - Several levels from the same source (e.g. PDH and PDC) inside one zone count once.
//|    EMA21 and EMA34 of one timeframe are one source.
//|  - Sweep reference levels = last confirmed swing on that timeframe + point levels
//|    (key levels and EMAs). The Fib zone and FVGs add score but are not sweep references.
//|  - TP zone = nearest zone beyond the entry with score >= InpTPZoneMinScore; TP is placed
//|    one spread before it. If there is no such zone, TP = entry + InpFixedRR x risk.
//|  - Daily loss = closed P/L today + floating P/L of this EA on this symbol, measured
//|    against the balance at the start of the server day.
//|  - Equity stop = account equity against equity at the start of the server day
//|    (account-wide), but it closes only this EA's trades on this symbol.
//|  - Day-start values, the lock flag, the signal counter and the initial risk of every
//|    position are kept in terminal global variables, so a restart does not reset them.
//|  - Session times are server time. Defaults assume a GMT+2 / GMT+3 server:
//|    London 09:00-13:00, New York 15:00-20:00.
//|  - Orders above the broker max lot are split; the parts of one signal count as one trade.
//|  - The news filter needs the MT5 economic calendar; it is switched off in the Strategy
//|    Tester because the calendar is not available there.
//+------------------------------------------------------------------+
#property copyright   "ICTZoneScalperEA"
#property version     "1.31"
#property description "HTF key-level zones + M1 liquidity sweep / BOS scalper for XAUUSD and BTCUSD"

#include <Trade/Trade.mqh>

#define PFX      "ICTZS_"
#define NKEY     12
#define K_Y      0
#define K_6M     1
#define K_Q      2
#define K_M      3
#define K_W      4
#define K_3D     5
#define K_D      6
#define K_EMAH1  7
#define K_EMAH4  8
#define K_EMAD1  9
#define K_FIB    10
#define K_FVG    11
#define MAXCHUNK 20
#define PLINES   13

enum ENUM_RUN_MODE   { MODE_SIGNALS = 0, MODE_AUTO = 1 };
enum ENUM_ENTRY_TYPE { ENTRY_MARKET = 0, ENTRY_LIMIT_FVG = 1 };
enum ENUM_TP_MODE    { TP_ZONE = 0, TP_FIXED_R = 1 };
enum ENUM_ASSET      { ASSET_AUTO = 0, ASSET_GOLD = 1, ASSET_CRYPTO = 2, ASSET_OTHER = 3 };
enum ENUM_STRATEGY   { STRAT_ICT = 0, STRAT_FAST = 1 };
enum ENUM_FAST_TREND { FTREND_EMA = 0, FTREND_STRICT = 1 };
enum ENUM_FAST_ENTRY { FENTRY_EVERY = 0, FENTRY_PULLBACK = 1 };
enum ENUM_FAST_TF    { FTF_H1 = 0, FTF_M15 = 1, FTF_M5 = 2 };

//==================== INPUTS ====================
input group "=== General ==="
input ENUM_RUN_MODE   InpMode              = MODE_AUTO;      // Mode: signals only / auto trade
input ENUM_STRATEGY   InpStrategy          = STRAT_FAST;     // Strategy: FAST scalping (M1) / ICT sweep + BOS
input long            InpMagic             = 2612010;        // Magic number
input int             InpDeviation         = 30;             // Max slippage (points)
input ENUM_ASSET      InpAsset             = ASSET_AUTO;     // Asset type (decides the session filter)
input bool            InpDebug             = false;          // Debug: print every M1 check
input bool            InpCloseAllNow       = false;          // Close-all switch (closes everything and blocks trading)

input group "=== Key levels ==="
input bool            InpUseYear           = true;           // Yearly levels
input bool            InpUse6M             = true;           // 6-month levels
input bool            InpUseQuarter        = true;           // Quarterly levels
input bool            InpUseMonth          = true;           // Monthly levels
input bool            InpUseWeek           = true;           // Weekly levels
input bool            InpUse3D             = true;           // 3-day levels
input bool            InpUseDay            = true;           // Daily levels
input datetime        Inp3DAnchor          = D'2024.01.01 00:00'; // 3-day blocks start from this date (server time)
input double          InpLevelPadATR       = 0.05;           // Each level = price +/- this x ATR(H1)
input double          InpMergeATR          = 0.25;           // Merge items closer than this x ATR(H1)
input double          InpMaxZoneATR        = 1.50;           // Max zone width x ATR(H1)
input bool            InpDrawLevels        = true;           // Draw key levels
input bool            InpDrawZones         = true;           // Draw merged zones

input group "=== Zone score weights ==="
input int             InpWYear6M           = 3;              // Weight: Y / 6M levels
input int             InpWQMW              = 2;              // Weight: Q / M / W levels
input int             InpWD3D              = 1;              // Weight: 3D / D levels
input int             InpWEMA              = 2;              // Weight: EMA21/34 (per timeframe)
input int             InpWFib              = 2;              // Weight: Fib zone
input int             InpWFVG              = 1;              // Weight: unfilled M5 / M15 FVG
input int             InpMinScore          = 4;              // Min zone score for a signal
input int             InpTPZoneMinScore    = 2;              // Min zone score for a TP target

input group "=== EMA (H1 / H4 / D1) ==="
input int             InpEMAFast           = 21;             // Fast EMA
input int             InpEMASlow           = 34;             // Slow EMA

input group "=== Fibonacci (H1 swing leg) ==="
input double          InpFibA              = 0.500;          // Zone start level
input double          InpFibB              = 0.618;          // Zone end level
input bool            InpFibUse786         = false;          // Extend the zone to 78.6%
input double          InpFib786            = 0.786;          // Deep level
input double          InpFibMinLegATR      = 1.0;            // Min leg size x ATR(H1)
input bool            InpDrawFib           = true;           // Draw the Fib zone box

input group "=== Structure ==="
input int             InpSwingH1           = 3;              // H1 fractal: bars each side
input int             InpSwingM15          = 2;              // M15 fractal: bars each side
input int             InpSwingM5           = 2;              // M5 fractal: bars each side
input int             InpSwingM1           = 2;              // M1 fractal: bars each side
input int             InpH1Lookback        = 300;            // H1 bars for trend / structure
input double          InpFVGMinATR         = 0.10;           // Min FVG size x ATR of its timeframe
input int             InpFVGMaxBars        = 60;             // FVG tracked for this many bars of its timeframe
input bool            InpDrawFVG           = true;           // Draw unfilled M15 / M5 FVGs
input bool            InpSweepM5           = true;           // Look for sweeps on M5
input bool            InpSweepM1           = true;           // Look for sweeps on M1
input double          InpSweepTolATR       = 0.15;           // Sweep wick may end this x ATR(H1) outside the zone
input int             InpBOSWithinBars     = 10;             // M1 BOS must come within N M1 bars of the sweep

input group "=== Entry & exit ==="
input ENUM_ENTRY_TYPE InpEntryType         = ENTRY_MARKET;   // Entry: market on BOS close / limit at M1 FVG
input double          InpFVGEntryPct       = 50.0;           // Limit inside the M1 FVG: 0 = near edge, 100 = far edge
input int             InpLimitCancelBars   = 5;              // Cancel the limit after N M1 bars
input bool            InpLimitFallbackMkt  = true;           // No valid M1 FVG: enter at market
input double          InpSLBufATR          = 0.10;           // SL buffer = spread + this x ATR(M1)
input double          InpMinSLATR          = 1.0;            // Min SL distance x ATR(M1) (skip if smaller)
input double          InpMaxSLATR          = 12.0;           // Max SL distance x ATR(M1) (skip if bigger)
input ENUM_TP_MODE    InpTPMode            = TP_ZONE;        // TP: next opposite zone / fixed R
input double          InpFixedRR           = 2.0;            // Fixed R (TP mode fixed, or no zone found)
input double          InpMinRR             = 2.0;            // Min R:R (skip if lower)
input double          InpPartialPct        = 50.0;           // Partial close at 1R (%)
input double          InpBEBufATR          = 0.10;           // Breakeven buffer x ATR(M1)
input bool            InpTrailM1           = true;           // After 1R trail behind M1 swings
input double          InpTrailBufATR       = 0.10;           // Trail buffer x ATR(M1)
input bool            InpCloseOnTrendFlip  = false;          // Close trades when the H1 trend flips

input group "=== Risk & protection ==="
input double          InpRiskPct           = 1.0;            // Risk per trade (% of balance)
input double          InpFixedLot          = 0.0;            // Fixed lot (0 = use risk %)
input int             InpMaxSplit          = 5;              // Max orders when the lot is above the broker max
input int             InpMaxTradesDay      = 5;              // ICT: max trades per day
input int             InpMaxOpenICT        = 1;              // ICT: max open trades at once (this symbol)
input double          InpMaxDailyLossPct   = 3.0;            // Max daily loss % (no new trades until next day)
input double          InpEquityStopPct     = 5.0;            // Equity stop % from day-start equity (closes all)
input int             InpCooldownMin       = 15;             // Cooldown after a losing trade (minutes)
input bool            InpOneTradePerZone   = true;           // One trade per zone per day
input double          InpMaxSpreadATR      = 0.60;           // Max spread x ATR(M1)

input group "=== Sessions (server time) ==="
input bool            InpUseSessions       = false;          // Session filter (false = 24 h)
input string          InpLondonStart       = "09:00";        // Gold: London start
input string          InpLondonEnd         = "13:00";        // Gold: London end
input string          InpNYStart           = "15:00";        // Gold: New York start
input string          InpNYEnd             = "20:00";        // Gold: New York end
input bool            InpCryptoWeekend     = true;           // Crypto: trade on Saturday / Sunday

input group "=== News (MQL5 calendar) ==="
input bool            InpUseNews           = true;           // High-impact news filter (off in tester)
input string          InpNewsCurrencies    = "USD";          // Currencies (comma separated)
input int             InpNewsBefore        = 30;             // Minutes before news
input int             InpNewsAfter         = 30;             // Minutes after news

input group "=== Fast mode (Strategy = FAST) ==="
input ENUM_FAST_TREND InpFastTrend         = FTREND_EMA;     // Trend: H1 EMA21/34 only / strict (EMA + structure)
input ENUM_FAST_TF    InpFastTrendTF       = FTF_H1;         // Trend timeframe for EMA21/34 trend: H1 / M15 / M5
input ENUM_FAST_ENTRY InpFastEntry         = FENTRY_EVERY;   // Entry: every M1 candle / only M1 EMA pullback
input int             InpFastEMA           = 21;             // Pullback: M1 EMA period
input double          InpFastPullTolATR    = 0.10;           // Pullback: candle must reach EMA +/- this x ATR(M1)
input bool            InpFastCandleDir     = false;          // Only if the M1 candle closed in the trend direction
input bool            InpFastUseZone       = false;          // Only if price is inside a zone
input int             InpFastMinScore      = 2;              // Zone filter: min zone score
input int             InpFastMaxOpen       = 10;             // Max open trades at once (this symbol)
input double          InpFastRiskPct       = 0.10;           // Risk per trade (% of balance)
input double          InpFastSLATR         = 1.5;            // SL x ATR(M1)
input double          InpFastTPATR         = 1.0;            // TP x ATR(M1)
input double          InpFastBEFrac        = 0.5;            // Breakeven after this part of the TP distance (0 = off)
input int             InpFastMaxMinutes    = 1;              // Time stop: close after N minutes (0 = off)
input double          InpFastMaxSpreadATR  = 0.30;           // Max spread x ATR(M1) for scalping
input int             InpFastMaxTradesDay  = 1000;           // Max trades per day
input int             InpFastCooldownMin   = 0;              // Cooldown after a loss (minutes, 0 = off)

input group "=== Alerts & display ==="
input bool            InpAlertPopup        = true;           // Alert popup on signal
input bool            InpAlertPush         = true;           // Push notification on signal
input bool            InpDrawArrows        = true;           // Signal arrows
input int             InpPanelX            = 10;             // Dashboard X
input int             InpPanelY            = 25;             // Dashboard Y

//==================== TYPES ====================
struct LevelT  { double price; int key; int lbl; datetime t0; };
struct ItemT   { double lo; double hi; double ref; bool pt; int key; int zid; };
struct ZoneT   { double lo; double hi; int mask; int score; };
struct FVGT    { double lo; double hi; int dir; int tf; datetime t; };
struct SwingT  { bool ok; double price; datetime t; };
struct SweepT  { bool on; int dir; int tf; double extreme; double ref; datetime t; int bars; double zlo; double zhi; int zscore; int zmask; };
struct SignalT { bool on; int dir; double extreme; double bos; double fvgLo; double fvgHi; double zlo; double zhi; int score; int mask; datetime t; };

//==================== GLOBALS ====================
CTrade          trade;
ENUM_TIMEFRAMES gEmaTF[3] = {PERIOD_H1, PERIOD_H4, PERIOD_D1};
int             gHEmaF[3];
int             gHEmaS[3];
int             gHAtrH1 = INVALID_HANDLE, gHAtrM1 = INVALID_HANDLE, gHAtrM5 = INVALID_HANDLE, gHAtrM15 = INVALID_HANDLE;
int             gHEmaM1 = INVALID_HANDLE;
int             gHFtF = INVALID_HANDLE, gHFtS = INVALID_HANDLE; // v1.30 FAST trend TF EMAs
MqlRates        gM1[], gM5[], gM15[], gH1[];
datetime        gT_D1 = 0, gT_H1 = 0, gT_M15 = 0, gT_M5 = 0, gT_M1 = 0;
bool            gLevelsOK = false, gH1OK = false, gZonesDirty = true, gM5New = false;
int             gAsset = ASSET_OTHER;
LevelT          gLv[];
int             gNLv = 0;
double          gEmaF[3], gEmaS[3];
double          gAtrH1 = 0, gAtrM1 = 0, gAtrM5 = 0, gAtrM15 = 0;
int             gH1Trend = 0, gH1Struct = 0, gH1TrendEMA = 0;
int             gFastDir = 0, gFastScore = 0, gFastN = 0, gFastIdx = 0;
bool            gFastPlanned = false;
double          gFastLots[MAXCHUNK];
double          gFastSL = 0, gFastTP = 0;
datetime        gFastLastEntry = 0;
datetime        gH1BosT = 0;
double          gH1SH = 0, gH1SL = 0;
bool            gFibOK = false;
double          gFibLo = 0, gFibHi = 0, gLegA = 0, gLegB = 0;
datetime        gLegT0 = 0;
FVGT            gFvg[];
int             gNFvg = 0;
ItemT           gItem[];
int             gNItem = 0;
ZoneT           gZone[];
int             gNZone = 0;
SweepT          gSw;
SignalT         gLastSig;
datetime        gLastAlertBar = 0;
bool            gPend = false, gPlanned = false;
SignalT         gPendSig;
datetime        gPendTime = 0;
bool            gPlanLimit = false;
double          gPlanEntry = 0, gPlanSL = 0, gPlanTP = 0, gPlanRR = 0;
double          gPlanLots[MAXCHUNK];
int             gPlanN = 0, gPlanIdx = 0;
int             gDayKey = -1, gLock = 0, gSignalsToday = 0, gTradesToday = 0;
double          gDayBal = 0, gDayEq = 0, gRealized = 0, gFloating = 0;
datetime        gLastLoss = 0;
bool            gHistDirty = true, gPaused = false;
double          gTzLo[], gTzHi[];
int             gTzDir[];
int             gNTz = 0;
datetime        gNewsT[];
string          gNewsName[];
int             gNNews = 0;
datetime        gNewsRefresh = 0;
string          gLastReject = "-";
uint            gLastPanel = 0;
int             gLonA = -1, gLonB = -1, gNyA = -1, gNyB = -1;

//==================== SMALL HELPERS ====================
double Pt() { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }

double TickSize()
  {
   double t = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   return t > 0 ? t : Pt();
  }

double NormP(double p)
  {
   double ts = TickSize();
   if(ts > 0) p = MathRound(p / ts) * ts;
   return NormalizeDouble(p, _Digits);
  }

double StopsDist()  { return (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * Pt(); }
double FreezeDist() { return (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * Pt(); }
double Spread()     { return SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID); }
string Px(double p) { return DoubleToString(p, _Digits); }
string Dir(int d)   { return d > 0 ? "BUY" : (d < 0 ? "SELL" : "-"); }

// trend used by the active strategy
int FastTfTrend();
bool UseFastTf() { return InpStrategy == STRAT_FAST && InpFastTrend == FTREND_EMA && InpFastTrendTF != FTF_H1; }
string TrendTfName() { return UseFastTf() ? (InpFastTrendTF == FTF_M15 ? "M15" : "M5") : "H1"; }
int StratTrend()
  {
   if(UseFastTf()) return FastTfTrend();
   return (InpStrategy == STRAT_FAST && InpFastTrend == FTREND_EMA) ? gH1TrendEMA : gH1Trend;
  }

double NormVolDown(double v)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0) st = 0.01;
   double r = MathFloor(v / st + 1e-9) * st;
   int dg = (int)MathMax(0.0, MathCeil(-MathLog10(st) - 1e-9));
   return NormalizeDouble(r, dg);
  }

string GVN(string k) { return PFX + IntegerToString(InpMagic) + "_" + _Symbol + "_" + k; }

double GVGet(string k, double def)
  {
   string n = GVN(k);
   return GlobalVariableCheck(n) ? GlobalVariableGet(n) : def;
  }

void GVSet(string k, double v) { GlobalVariableSet(GVN(k), v); }

bool GetBuf(int h, int idx, double &v)
  {
   double b[];
   if(h == INVALID_HANDLE || CopyBuffer(h, 0, idx, 1, b) != 1) return false;
   v = b[0];
   return true;
  }

// v1.30: EMA21/34 trend on the FAST trend timeframe (closed bar)
int FastTfTrend()
  {
   double f = 0, sl = 0;
   if(!GetBuf(gHFtF, 1, f) || !GetBuf(gHFtS, 1, sl)) return 0;
   return f > sl ? 1 : (f < sl ? -1 : 0);
  }

int ParseHHMM(string s)
  {
   string p[];
   if(StringSplit(s, ':', p) != 2) return -1;
   int h = (int)StringToInteger(p[0]), m = (int)StringToInteger(p[1]);
   if(h < 0 || h > 24 || m < 0 || m > 59) return -1;
   return h * 60 + m;
  }

bool InWin(int mins, int a, int b)
  {
   if(a < 0 || b < 0) return false;
   return a <= b ? (mins >= a && mins < b) : (mins >= a || mins < b);
  }

datetime DayStart() { return StringToTime(TimeToString(TimeCurrent(), TIME_DATE)); }

void Reject(string why)
  {
   gLastReject = why;
   Print("Trade rejected: ", why);
  }

//==================== SWINGS ====================
// series arrays: index 0 = forming bar. A fractal at k needs k - N >= 1 (right side closed).
bool IsSwingHigh(const MqlRates &r[], int k, int N)
  {
   int n = ArraySize(r);
   if(k - N < 1 || k + N >= n) return false;
   for(int j = 1; j <= N; j++)
      if(r[k].high <= r[k - j].high || r[k].high <= r[k + j].high) return false;
   return true;
  }

bool IsSwingLow(const MqlRates &r[], int k, int N)
  {
   int n = ArraySize(r);
   if(k - N < 1 || k + N >= n) return false;
   for(int j = 1; j <= N; j++)
      if(r[k].low >= r[k - j].low || r[k].low >= r[k + j].low) return false;
   return true;
  }

// most recent swing whose right side ends at bar minIdx or older
SwingT LastSwingHigh(const MqlRates &r[], int N, int minIdx)
  {
   SwingT s;
   s.ok = false;
   s.price = 0;
   s.t = 0;
   int n = ArraySize(r);
   for(int k = minIdx + N; k + N < n; k++)
      if(IsSwingHigh(r, k, N))
        {
         s.ok = true;
         s.price = r[k].high;
         s.t = r[k].time;
         return s;
        }
   return s;
  }

SwingT LastSwingLow(const MqlRates &r[], int N, int minIdx)
  {
   SwingT s;
   s.ok = false;
   s.price = 0;
   s.t = 0;
   int n = ArraySize(r);
   for(int k = minIdx + N; k + N < n; k++)
      if(IsSwingLow(r, k, N))
        {
         s.ok = true;
         s.price = r[k].low;
         s.t = r[k].time;
         return s;
        }
   return s;
  }

//==================== KEYS / NAMES ====================
int KeyW(int k)
  {
   switch(k)
     {
      case K_Y:
      case K_6M:
         return InpWYear6M;
      case K_Q:
      case K_M:
      case K_W:
         return InpWQMW;
      case K_3D:
      case K_D:
         return InpWD3D;
      case K_EMAH1:
      case K_EMAH4:
      case K_EMAD1:
         return InpWEMA;
      case K_FIB:
         return InpWFib;
      case K_FVG:
         return InpWFVG;
     }
   return 0;
  }

string KName(int k)
  {
   static string nm[NKEY] = {"Y", "6M", "Q", "M", "W", "3D", "D", "EMA-H1", "EMA-H4", "EMA-D1", "FIB", "FVG"};
   return (k >= 0 && k < NKEY) ? nm[k] : "?";
  }

int MaskScore(int mask)
  {
   int s = 0;
   for(int k = 0; k < NKEY; k++)
      if((mask & (1 << k)) != 0) s += KeyW(k);
   return s;
  }

string MaskText(int mask)
  {
   string s = "";
   for(int k = 0; k < NKEY; k++)
      if((mask & (1 << k)) != 0)
         s += (s == "" ? "" : " ") + KName(k) + ":" + IntegerToString(KeyW(k));
   return s == "" ? "-" : s;
  }

// lbl = period * 5 + idx (idx 0..3 = previous H, L, O, C; 4 = current open)
string LvlName(int lbl)
  {
   static string per[7] = {"Y", "6M", "Q", "M", "W", "3D", "D"};
   static string suf[4] = {"H", "L", "O", "C"};
   int p = lbl / 5, i = lbl % 5;
   if(p < 0 || p > 6) return "?";
   return i < 4 ? "P" + per[p] + suf[i] : per[p] + "O";
  }

color LvColor(int key)
  {
   switch(key)
     {
      case K_Y:
      case K_6M:
         return clrMagenta;
      case K_Q:
      case K_M:
         return clrOrange;
      case K_W:
         return clrGold;
      case K_3D:
         return clrDodgerBlue;
     }
   return clrAqua;
  }

//==================== KEY LEVELS ====================
int MNKey(datetime t, int mode)
  {
   MqlDateTime d;
   TimeToStruct(t, d);
   if(mode == 0) return d.year;
   if(mode == 1) return d.year * 2 + (d.mon <= 6 ? 0 : 1);
   return d.year * 4 + (d.mon - 1) / 3;
  }

// mode 0 = year, 1 = half year, 2 = quarter. mn = MN1 series (index 0 = current month)
bool AggMN(const MqlRates &mn[], int mode, double &H, double &L, double &O, double &C, double &curO,
           datetime &tPrev, datetime &tCur)
  {
   int n = ArraySize(mn);
   if(n < 2) return false;
   int cur = MNKey(mn[0].time, mode);
   int prev = -1;
   for(int i = 0; i < n; i++)
     {
      int k = MNKey(mn[i].time, mode);
      if(k < cur && k > prev) prev = k;
     }
   if(prev < 0) return false;
   int need = mode == 0 ? 12 : (mode == 1 ? 6 : 3);
   int cnt = 0;
   H = -DBL_MAX;
   L = DBL_MAX;
   O = 0;
   C = 0;
   curO = 0;
   tPrev = 0;
   tCur = 0;
   datetime tLast = 0;
   for(int i = 0; i < n; i++)
     {
      int k = MNKey(mn[i].time, mode);
      if(k == prev)
        {
         cnt++;
         H = MathMax(H, mn[i].high);
         L = MathMin(L, mn[i].low);
         if(tPrev == 0 || mn[i].time < tPrev)
           {
            tPrev = mn[i].time;
            O = mn[i].open;
           }
         if(mn[i].time > tLast)
           {
            tLast = mn[i].time;
            C = mn[i].close;
           }
        }
      else
         if(k == cur && (tCur == 0 || mn[i].time < tCur))
           {
            tCur = mn[i].time;
            curO = mn[i].open;
           }
     }
   return cnt >= need && tCur > 0;
  }

long Blk3D(datetime t)
  {
   double d = (double)((long)t - (long)Inp3DAnchor);
   return (long)MathFloor(d / (3.0 * 86400.0));
  }

bool Agg3D(const MqlRates &d1[], double &H, double &L, double &O, double &C, double &curO,
           datetime &tPrev, datetime &tCur)
  {
   int n = ArraySize(d1);
   if(n < 2) return false;
   long cur = Blk3D(d1[0].time);
   long prev = LONG_MIN;
   for(int i = 0; i < n; i++)
     {
      long b = Blk3D(d1[i].time);
      if(b < cur && b > prev) prev = b;
     }
   if(prev == LONG_MIN) return false;
   H = -DBL_MAX;
   L = DBL_MAX;
   O = 0;
   C = 0;
   curO = 0;
   tPrev = 0;
   tCur = 0;
   datetime tLast = 0;
   for(int i = 0; i < n; i++)
     {
      long b = Blk3D(d1[i].time);
      if(b == prev)
        {
         H = MathMax(H, d1[i].high);
         L = MathMin(L, d1[i].low);
         if(tPrev == 0 || d1[i].time < tPrev)
           {
            tPrev = d1[i].time;
            O = d1[i].open;
           }
         if(d1[i].time > tLast)
           {
            tLast = d1[i].time;
            C = d1[i].close;
           }
        }
      else
         if(b == cur && (tCur == 0 || d1[i].time < tCur))
           {
            tCur = d1[i].time;
            curO = d1[i].open;
           }
     }
   return tPrev > 0 && tCur > 0;
  }

void AddLevel(double price, int key, int lbl, datetime t0)
  {
   if(price <= 0) return;
   ArrayResize(gLv, gNLv + 1, 64);
   gLv[gNLv].price = price;
   gLv[gNLv].key = key;
   gLv[gNLv].lbl = lbl;
   gLv[gNLv].t0 = t0;
   gNLv++;
  }

void AddPeriod(int p, double H, double L, double O, double C, double curO, datetime tPrev, datetime tCur)
  {
   AddLevel(H, p, p * 5 + 0, tPrev);
   AddLevel(L, p, p * 5 + 1, tPrev);
   AddLevel(O, p, p * 5 + 2, tPrev);
   AddLevel(C, p, p * 5 + 3, tPrev);
   AddLevel(curO, p, p * 5 + 4, tCur);
  }

bool BuildLevels()
  {
   MqlRates mn[], w1[], d1[];
   ArraySetAsSeries(mn, true);
   ArraySetAsSeries(w1, true);
   ArraySetAsSeries(d1, true);
   int nmn = CopyRates(_Symbol, PERIOD_MN1, 0, 30, mn);
   int nw = CopyRates(_Symbol, PERIOD_W1, 0, 3, w1);
   int nd = CopyRates(_Symbol, PERIOD_D1, 0, 15, d1);
   if(nmn < 2 || nw < 2 || nd < 7)
     {
      if(InpDebug) PrintFormat("[DBG] HTF history not ready (MN1 %d, W1 %d, D1 %d), retry next tick", nmn, nw, nd);
      return false;
     }
   gNLv = 0;
   ArrayResize(gLv, 0);
   double H = 0, L = 0, O = 0, C = 0, cO = 0;
   datetime tp = 0, tc = 0;
   if(InpUseYear && AggMN(mn, 0, H, L, O, C, cO, tp, tc)) AddPeriod(K_Y, H, L, O, C, cO, tp, tc);
   if(InpUse6M && AggMN(mn, 1, H, L, O, C, cO, tp, tc)) AddPeriod(K_6M, H, L, O, C, cO, tp, tc);
   if(InpUseQuarter && AggMN(mn, 2, H, L, O, C, cO, tp, tc)) AddPeriod(K_Q, H, L, O, C, cO, tp, tc);
   if(InpUseMonth) AddPeriod(K_M, mn[1].high, mn[1].low, mn[1].open, mn[1].close, mn[0].open, mn[1].time, mn[0].time);
   if(InpUseWeek) AddPeriod(K_W, w1[1].high, w1[1].low, w1[1].open, w1[1].close, w1[0].open, w1[1].time, w1[0].time);
   if(InpUse3D && Agg3D(d1, H, L, O, C, cO, tp, tc)) AddPeriod(K_3D, H, L, O, C, cO, tp, tc);
   if(InpUseDay) AddPeriod(K_D, d1[1].high, d1[1].low, d1[1].open, d1[1].close, d1[0].open, d1[1].time, d1[0].time);
   return true;
  }

void DrawLevels()
  {
   ObjectsDeleteAll(0, PFX + "LV_");
   if(!InpDrawLevels) return;
   datetime tEnd = TimeCurrent() + PeriodSeconds(PERIOD_CURRENT) * 5;
   for(int i = 0; i < gNLv; i++)
     {
      string nm = PFX + "LV_" + IntegerToString(i);
      color c = LvColor(gLv[i].key);
      if(ObjectCreate(0, nm, OBJ_TREND, 0, gLv[i].t0, gLv[i].price, tEnd, gLv[i].price))
        {
         ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
         ObjectSetInteger(0, nm, OBJPROP_STYLE, (gLv[i].lbl % 5 == 4) ? STYLE_DASH : STYLE_SOLID);
         ObjectSetInteger(0, nm, OBJPROP_WIDTH, 1);
         ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, true);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetInteger(0, nm, OBJPROP_BACK, true);
        }
      string tn = nm + "_T";
      if(ObjectCreate(0, tn, OBJ_TEXT, 0, tEnd, gLv[i].price))
        {
         ObjectSetString(0, tn, OBJPROP_TEXT, LvlName(gLv[i].lbl));
         ObjectSetString(0, tn, OBJPROP_FONT, "Arial");
         ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 7);
         ObjectSetInteger(0, tn, OBJPROP_COLOR, c);
         ObjectSetInteger(0, tn, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
         ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
        }
     }
  }

void UpdateLevels()
  {
   datetime d0 = iTime(_Symbol, PERIOD_D1, 0);
   if(d0 == 0) return;
   if(gLevelsOK && d0 == gT_D1) return;
   if(!BuildLevels()) return;
   gT_D1 = d0;
   gLevelsOK = true;
   gZonesDirty = true;
   DrawLevels();
  }

//==================== H1 TREND / STRUCTURE / FIB ====================
void AnalyzeH1()
  {
   int n = ArraySize(gH1);
   int N = InpSwingH1;
   double lastSH = 0, lastSL = 0;
   bool shUsed = true, slUsed = true;
   int st = 0;
   datetime tBos = 0;
   double shP[], slP[];
   datetime shT[], slT[];
   int nsh = 0, nsl = 0;
   // walk the closed bars from old to new: a fractal at k is known at bar t = k - N
   for(int t = n - 1; t >= 1; t--)
     {
      int k = t + N;
      if(k + N <= n - 1)
        {
         if(IsSwingHigh(gH1, k, N))
           {
            lastSH = gH1[k].high;
            shUsed = false;
            ArrayResize(shP, nsh + 1, 64);
            ArrayResize(shT, nsh + 1, 64);
            shP[nsh] = gH1[k].high;
            shT[nsh] = gH1[k].time;
            nsh++;
           }
         if(IsSwingLow(gH1, k, N))
           {
            lastSL = gH1[k].low;
            slUsed = false;
            ArrayResize(slP, nsl + 1, 64);
            ArrayResize(slT, nsl + 1, 64);
            slP[nsl] = gH1[k].low;
            slT[nsl] = gH1[k].time;
            nsl++;
           }
        }
      double c = gH1[t].close;
      if(!shUsed && c > lastSH)
        {
         st = 1;
         shUsed = true;
         tBos = gH1[t].time;
        }
      if(!slUsed && c < lastSL)
        {
         st = -1;
         slUsed = true;
         tBos = gH1[t].time;
        }
     }
   gH1Struct = st;
   gH1BosT = tBos;
   gH1SH = nsh > 0 ? shP[nsh - 1] : 0;
   gH1SL = nsl > 0 ? slP[nsl - 1] : 0;
   bool emaUp = gEmaF[0] > gEmaS[0], emaDn = gEmaF[0] < gEmaS[0];
   gH1Trend = (emaUp && st == 1) ? 1 : ((emaDn && st == -1) ? -1 : 0);
   gH1TrendEMA = emaUp ? 1 : (emaDn ? -1 : 0);
   // Fibonacci: last confirmed H1 leg in the trend direction
   gFibOK = false;
   if(gH1Trend > 0 && nsh > 0)
     {
      double H = shP[nsh - 1], L = 0;
      datetime tH = shT[nsh - 1], tL = 0;
      for(int i = nsl - 1; i >= 0; i--)
         if(slT[i] < tH)
           {
            L = slP[i];
            tL = slT[i];
            break;
           }
      if(tL > 0 && H - L >= InpFibMinLegATR * gAtrH1)
        {
         double rg = H - L;
         gFibHi = H - InpFibA * rg;
         gFibLo = H - (InpFibUse786 ? InpFib786 : InpFibB) * rg;
         gLegA = L;
         gLegB = H;
         gLegT0 = tL;
         gFibOK = true;
        }
     }
   if(gH1Trend < 0 && nsl > 0)
     {
      double L = slP[nsl - 1], H = 0;
      datetime tL = slT[nsl - 1], tH = 0;
      for(int i = nsh - 1; i >= 0; i--)
         if(shT[i] < tL)
           {
            H = shP[i];
            tH = shT[i];
            break;
           }
      if(tH > 0 && H - L >= InpFibMinLegATR * gAtrH1)
        {
         double rg = H - L;
         gFibLo = L + InpFibA * rg;
         gFibHi = L + (InpFibUse786 ? InpFib786 : InpFibB) * rg;
         gLegA = H;
         gLegB = L;
         gLegT0 = tH;
         gFibOK = true;
        }
     }
  }

void DrawFib()
  {
   string nm = PFX + "FIB";
   ObjectDelete(0, nm);
   ObjectDelete(0, nm + "_T");
   if(!InpDrawFib || !gFibOK) return;
   datetime t1 = TimeCurrent() + PeriodSeconds(PERIOD_CURRENT) * 10;
   if(ObjectCreate(0, nm, OBJ_RECTANGLE, 0, gLegT0, gFibLo, t1, gFibHi))
     {
      ObjectSetInteger(0, nm, OBJPROP_COLOR, C'70,70,140');
      ObjectSetInteger(0, nm, OBJPROP_FILL, true);
      ObjectSetInteger(0, nm, OBJPROP_BACK, true);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
   if(ObjectCreate(0, nm + "_T", OBJ_TEXT, 0, t1, gFibHi))
     {
      ObjectSetString(0, nm + "_T", OBJPROP_TEXT, InpFibUse786 ? "FIB 50-78.6" : "FIB 50-61.8");
      ObjectSetInteger(0, nm + "_T", OBJPROP_FONTSIZE, 7);
      ObjectSetInteger(0, nm + "_T", OBJPROP_COLOR, clrSlateBlue);
      ObjectSetInteger(0, nm + "_T", OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
      ObjectSetInteger(0, nm + "_T", OBJPROP_SELECTABLE, false);
     }
  }

bool UpdateH1()
  {
   datetime h0 = iTime(_Symbol, PERIOD_H1, 0);
   if(h0 == 0) return gH1OK;
   if(gH1OK && h0 == gT_H1) return true;
   int need = InpH1Lookback + 2 * InpSwingH1 + 5;
   if(CopyRates(_Symbol, PERIOD_H1, 0, need, gH1) < 2 * InpSwingH1 + 30) return gH1OK;
   double ef[3], es[3];
   for(int t = 0; t < 3; t++)
      if(!GetBuf(gHEmaF[t], 1, ef[t]) || !GetBuf(gHEmaS[t], 1, es[t]))
        {
         if(InpDebug) PrintFormat("[DBG] EMA %s not ready, retry next tick", EnumToString(gEmaTF[t]));
         return gH1OK;
        }
   double a = 0;
   if(!GetBuf(gHAtrH1, 1, a) || a <= 0) return gH1OK;
   for(int t = 0; t < 3; t++)
     {
      gEmaF[t] = ef[t];
      gEmaS[t] = es[t];
     }
   gAtrH1 = a;
   int oldTrend = StratTrend();
   AnalyzeH1();
   gT_H1 = h0;
   gH1OK = true;
   gZonesDirty = true;
   if(!UseFastTf() && oldTrend != StratTrend()) PrintFormat("H1 trend now %s", StratTrend() > 0 ? "UP" : (StratTrend() < 0 ? "DOWN" : "UNCLEAR"));
   DrawLevels();
   DrawFib();
   return true;
  }

//==================== FVG ====================
void AddFVG(double lo, double hi, int dir, int tf, datetime t)
  {
   ArrayResize(gFvg, gNFvg + 1, 32);
   gFvg[gNFvg].lo = lo;
   gFvg[gNFvg].hi = hi;
   gFvg[gNFvg].dir = dir;
   gFvg[gNFvg].tf = tf;
   gFvg[gNFvg].t = t;
   gNFvg++;
  }

// three-candle gap: candle 1 = i + 2 (oldest), candle 3 = i (newest), all closed (i >= 1)
void ScanFVG(const MqlRates &r[], int tf, double minSize)
  {
   int n = ArraySize(r);
   for(int i = 1; i + 2 < n && i <= InpFVGMaxBars; i++)
     {
      if(r[i + 2].high < r[i].low && r[i].low - r[i + 2].high >= minSize)
        {
         double lo = r[i + 2].high, hi = r[i].low;
         bool filled = false;
         for(int j = i - 1; j >= 1; j--)
            if(r[j].low <= lo)
              {
               filled = true;
               break;
              }
         if(!filled) AddFVG(lo, hi, 1, tf, r[i + 2].time);
        }
      if(r[i + 2].low > r[i].high && r[i + 2].low - r[i].high >= minSize)
        {
         double lo = r[i].high, hi = r[i + 2].low;
         bool filled = false;
         for(int j = i - 1; j >= 1; j--)
            if(r[j].high >= hi)
              {
               filled = true;
               break;
              }
         if(!filled) AddFVG(lo, hi, -1, tf, r[i + 2].time);
        }
     }
  }

// most recent unfilled FVG in direction dir whose newest candle index is <= maxIdx
bool FindFVG(const MqlRates &r[], int dir, int maxIdx, double minSize, double &lo, double &hi)
  {
   int n = ArraySize(r);
   for(int i = 1; i + 2 < n && i <= maxIdx; i++)
     {
      if(dir > 0 && r[i + 2].high < r[i].low && r[i].low - r[i + 2].high >= minSize)
        {
         double glo = r[i + 2].high, ghi = r[i].low;
         bool filled = false;
         for(int j = i - 1; j >= 1; j--)
            if(r[j].low <= glo)
              {
               filled = true;
               break;
              }
         if(!filled)
           {
            lo = glo;
            hi = ghi;
            return true;
           }
        }
      if(dir < 0 && r[i + 2].low > r[i].high && r[i + 2].low - r[i].high >= minSize)
        {
         double glo = r[i].high, ghi = r[i + 2].low;
         bool filled = false;
         for(int j = i - 1; j >= 1; j--)
            if(r[j].high >= ghi)
              {
               filled = true;
               break;
              }
         if(!filled)
           {
            lo = glo;
            hi = ghi;
            return true;
           }
        }
     }
   return false;
  }

void DrawFVGs()
  {
   ObjectsDeleteAll(0, PFX + "FVG_");
   if(!InpDrawFVG) return;
   datetime t1 = TimeCurrent() + PeriodSeconds(PERIOD_CURRENT) * 6;
   for(int i = 0; i < gNFvg; i++)
     {
      string nm = PFX + "FVG_" + IntegerToString(gFvg[i].tf) + "_" + IntegerToString(i);
      if(ObjectCreate(0, nm, OBJ_RECTANGLE, 0, gFvg[i].t, gFvg[i].lo, t1, gFvg[i].hi))
        {
         ObjectSetInteger(0, nm, OBJPROP_COLOR, gFvg[i].dir > 0 ? C'20,90,80' : C'110,40,40');
         ObjectSetInteger(0, nm, OBJPROP_FILL, true);
         ObjectSetInteger(0, nm, OBJPROP_BACK, true);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
        }
     }
  }

void RebuildFVG()
  {
   gNFvg = 0;
   ArrayResize(gFvg, 0);
   if(ArraySize(gM15) > 0 && gAtrM15 > 0) ScanFVG(gM15, 15, InpFVGMinATR * gAtrM15);
   if(ArraySize(gM5) > 0 && gAtrM5 > 0) ScanFVG(gM5, 5, InpFVGMinATR * gAtrM5);
   DrawFVGs();
  }

void UpdateM15M5()
  {
   bool ch = false;
   int need = InpFVGMaxBars + 10 > 150 ? InpFVGMaxBars + 10 : 150;
   datetime t15 = iTime(_Symbol, PERIOD_M15, 0), t5 = iTime(_Symbol, PERIOD_M5, 0);
   if(t15 != 0 && t15 != gT_M15)
     {
      double a = 0;
      if(CopyRates(_Symbol, PERIOD_M15, 0, need, gM15) >= 30 && GetBuf(gHAtrM15, 1, a) && a > 0)
        {
         gAtrM15 = a;
         gT_M15 = t15;
         ch = true;
        }
     }
   if(t5 != 0 && t5 != gT_M5)
     {
      double a = 0;
      if(CopyRates(_Symbol, PERIOD_M5, 0, need, gM5) >= 30 && GetBuf(gHAtrM5, 1, a) && a > 0)
        {
         gAtrM5 = a;
         gT_M5 = t5;
         gM5New = true;
         ch = true;
        }
     }
   if(ch)
     {
      RebuildFVG();
      gZonesDirty = true;
     }
  }

//==================== ZONES ====================
void AddItem(double lo, double hi, double ref, bool pt, int key)
  {
   ArrayResize(gItem, gNItem + 1, 64);
   gItem[gNItem].lo = MathMin(lo, hi);
   gItem[gNItem].hi = MathMax(lo, hi);
   gItem[gNItem].ref = ref;
   gItem[gNItem].pt = pt;
   gItem[gNItem].key = key;
   gItem[gNItem].zid = -1;
   gNItem++;
  }

void DrawZones()
  {
   ObjectsDeleteAll(0, PFX + "ZN_");
   if(!InpDrawZones) return;
   datetime t0 = iTime(_Symbol, PERIOD_H1, 24);
   if(t0 == 0) t0 = TimeCurrent() - 86400;
   datetime t1 = TimeCurrent() + PeriodSeconds(PERIOD_CURRENT) * 8;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   for(int z = 0; z < gNZone; z++)
     {
      if(gZone[z].score < InpTPZoneMinScore) continue;
      string nm = PFX + "ZN_" + IntegerToString(z);
      color c = gZone[z].hi < bid ? C'25,70,35' : (gZone[z].lo > bid ? C'85,30,30' : C'70,70,40');
      if(gZone[z].score >= InpMinScore) c = gZone[z].hi < bid ? C'30,110,50' : (gZone[z].lo > bid ? C'130,40,40' : C'110,110,50');
      if(ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t0, gZone[z].lo, t1, gZone[z].hi))
        {
         ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
         ObjectSetInteger(0, nm, OBJPROP_FILL, true);
         ObjectSetInteger(0, nm, OBJPROP_BACK, true);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetString(0, nm, OBJPROP_TOOLTIP, "score " + IntegerToString(gZone[z].score) + ": " + MaskText(gZone[z].mask));
        }
      string tn = nm + "_T";
      if(ObjectCreate(0, tn, OBJ_TEXT, 0, t1, gZone[z].hi))
        {
         ObjectSetString(0, tn, OBJPROP_TEXT, "Z" + IntegerToString(gZone[z].score));
         ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 7);
         ObjectSetInteger(0, tn, OBJPROP_COLOR, clrSilver);
         ObjectSetInteger(0, tn, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
         ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
        }
     }
  }

void BuildZones()
  {
   if(!gLevelsOK || !gH1OK || gAtrH1 <= 0) return;
   gNItem = 0;
   ArrayResize(gItem, 0);
   double pad = InpLevelPadATR * gAtrH1;
   for(int i = 0; i < gNLv; i++)
      AddItem(gLv[i].price - pad, gLv[i].price + pad, gLv[i].price, true, gLv[i].key);
   for(int t = 0; t < 3; t++)
     {
      AddItem(gEmaF[t] - pad, gEmaF[t] + pad, gEmaF[t], true, K_EMAH1 + t);
      AddItem(gEmaS[t] - pad, gEmaS[t] + pad, gEmaS[t], true, K_EMAH1 + t);
     }
   if(gFibOK) AddItem(gFibLo, gFibHi, 0, false, K_FIB);
   for(int i = 0; i < gNFvg; i++) AddItem(gFvg[i].lo, gFvg[i].hi, 0, false, K_FVG);
   // sort by low edge
   for(int i = 1; i < gNItem; i++)
     {
      ItemT x = gItem[i];
      int j = i - 1;
      while(j >= 0 && gItem[j].lo > x.lo)
        {
         gItem[j + 1] = gItem[j];
         j--;
        }
      gItem[j + 1] = x;
     }
   double md = InpMergeATR * gAtrH1, mw = InpMaxZoneATR * gAtrH1;
   gNZone = 0;
   ArrayResize(gZone, 0);
   for(int i = 0; i < gNItem; i++)
     {
      int last = gNZone - 1;
      bool merge = last >= 0 && gItem[i].lo <= gZone[last].hi + md &&
                   MathMax(gZone[last].hi, gItem[i].hi) - gZone[last].lo <= mw;
      if(merge)
        {
         gZone[last].hi = MathMax(gZone[last].hi, gItem[i].hi);
         gZone[last].mask |= (1 << gItem[i].key);
        }
      else
        {
         ArrayResize(gZone, gNZone + 1, 32);
         gZone[gNZone].lo = gItem[i].lo;
         gZone[gNZone].hi = gItem[i].hi;
         gZone[gNZone].mask = (1 << gItem[i].key);
         gZone[gNZone].score = 0;
         gNZone++;
        }
      gItem[i].zid = gNZone - 1;
     }
   for(int z = 0; z < gNZone; z++) gZone[z].score = MaskScore(gZone[z].mask);
   gZonesDirty = false;
   DrawZones();
  }

// best-score zone that contains price (-1 = none)
int ZoneAt(double price)
  {
   int best = -1;
   for(int z = 0; z < gNZone; z++)
      if(price >= gZone[z].lo && price <= gZone[z].hi && (best < 0 || gZone[z].score > gZone[best].score)) best = z;
   return best;
  }

// zone for a sweep: the swept level or the wick must be inside a zone with score >= min
int ZoneForSweep(double ref, double wick)
  {
   double tol = InpSweepTolATR * gAtrH1;
   int best = -1;
   for(int z = 0; z < gNZone; z++)
     {
      if(gZone[z].score < InpMinScore) continue;
      bool in = (ref >= gZone[z].lo && ref <= gZone[z].hi) || (wick >= gZone[z].lo - tol && wick <= gZone[z].hi + tol);
      if(in && (best < 0 || gZone[z].score > gZone[best].score)) best = z;
     }
   return best;
  }

// nearest zone beyond the entry for the take profit
int NextOppositeZone(double entry, int dir)
  {
   int best = -1;
   for(int z = 0; z < gNZone; z++)
     {
      if(gZone[z].score < InpTPZoneMinScore) continue;
      if(dir > 0 && gZone[z].lo > entry && (best < 0 || gZone[z].lo < gZone[best].lo)) best = z;
      if(dir < 0 && gZone[z].hi < entry && (best < 0 || gZone[z].hi > gZone[best].hi)) best = z;
     }
   return best;
  }

// side +1 = nearest support (at or below price), -1 = nearest resistance (at or above price)
int NearestZone(int side, double price)
  {
   int best = -1;
   for(int z = 0; z < gNZone; z++)
     {
      if(gZone[z].score < InpTPZoneMinScore) continue;
      if(side > 0 && gZone[z].lo <= price && (best < 0 || gZone[z].hi > gZone[best].hi)) best = z;
      if(side < 0 && gZone[z].hi >= price && (best < 0 || gZone[z].lo < gZone[best].lo)) best = z;
     }
   return best;
  }

string ZoneText(int z)
  {
   if(z < 0) return "none";
   return StringFormat("%s - %s score %d [%s]", Px(gZone[z].lo), Px(gZone[z].hi), gZone[z].score, MaskText(gZone[z].mask));
  }

//==================== SESSION / NEWS ====================
bool SessionOK(string &why)
  {
   if(!InpUseSessions) return true;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   int mins = t.hour * 60 + t.min;
   if(gAsset == ASSET_CRYPTO)
     {
      if(!InpCryptoWeekend && (t.day_of_week == 0 || t.day_of_week == 6))
        {
         why = "weekend (crypto weekend off)";
         return false;
        }
      return true;
     }
   if(gAsset == ASSET_GOLD)
     {
      if(InWin(mins, gLonA, gLonB) || InWin(mins, gNyA, gNyB)) return true;
      why = "outside London / New York session";
      return false;
     }
   return true;
  }

void RefreshNews()
  {
   if(!InpUseNews || MQLInfoInteger(MQL_TESTER)) return;
   datetime now = TimeTradeServer();
   if(now < gNewsRefresh) return;
   gNewsRefresh = now + 600;
   gNNews = 0;
   ArrayResize(gNewsT, 0);
   ArrayResize(gNewsName, 0);
   string cur[];
   int nc = StringSplit(InpNewsCurrencies, ',', cur);
   for(int c = 0; c < nc; c++)
     {
      string cc = cur[c];
      StringTrimLeft(cc);
      StringTrimRight(cc);
      if(cc == "") continue;
      MqlCalendarValue v[];
      int got = CalendarValueHistory(v, now - 7200, now + 86400, NULL, cc);
      for(int i = 0; i < got; i++)
        {
         MqlCalendarEvent ev;
         if(!CalendarEventById(v[i].event_id, ev)) continue;
         if(ev.importance != CALENDAR_IMPORTANCE_HIGH) continue;
         ArrayResize(gNewsT, gNNews + 1, 16);
         ArrayResize(gNewsName, gNNews + 1, 16);
         gNewsT[gNNews] = v[i].time;
         gNewsName[gNNews] = cc + " " + ev.name;
         gNNews++;
        }
     }
  }

bool NewsBlock(string &why)
  {
   if(!InpUseNews || MQLInfoInteger(MQL_TESTER) || gNNews == 0) return false;
   datetime now = TimeTradeServer();
   for(int i = 0; i < gNNews; i++)
      if(now >= gNewsT[i] - (long)InpNewsBefore * 60 && now <= gNewsT[i] + (long)InpNewsAfter * 60)
        {
         why = "news: " + StringSubstr(gNewsName[i], 0, 40) + " at " + TimeToString(gNewsT[i], TIME_MINUTES);
         return true;
        }
   return false;
  }

//==================== DAY / HISTORY / LOCKS ====================
void CleanTicketGV()
  {
   string pre = GVN("R_");
   string pre2 = GVN("P_");
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
     {
      string nm = GlobalVariableName(i);
      string tks = "";
      if(StringFind(nm, pre) == 0) tks = StringSubstr(nm, StringLen(pre));
      else
         if(StringFind(nm, pre2) == 0) tks = StringSubstr(nm, StringLen(pre2));
         else continue;
      ulong tk = (ulong)StringToInteger(tks);
      if(tk == 0 || !PositionSelectByTicket(tk)) GlobalVariableDel(nm);
     }
  }

void CheckDay()
  {
   // no server time yet (terminal started offline): do not touch the stored day state
   if(TimeCurrent() < D'2020.01.01 00:00') return;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   int key = t.year * 1000 + t.day_of_year;
   if(key == gDayKey) return;
   gDayKey = key;
   if((int)GVGet("DAY", 0) == key)
     {
      gDayBal = GVGet("BAL", AccountInfoDouble(ACCOUNT_BALANCE));
      gDayEq = GVGet("EQ", AccountInfoDouble(ACCOUNT_EQUITY));
      gLock = (int)GVGet("LOCK", 0);
      gSignalsToday = (int)GVGet("SIG", 0);
     }
   else
     {
      gDayBal = AccountInfoDouble(ACCOUNT_BALANCE);
      gDayEq = AccountInfoDouble(ACCOUNT_EQUITY);
      gLock = 0;
      gSignalsToday = 0;
      GVSet("DAY", (double)key);
      GVSet("BAL", gDayBal);
      GVSet("EQ", gDayEq);
      GVSet("LOCK", 0);
      GVSet("SIG", 0);
      PrintFormat("New server day: start balance %.2f, equity %.2f", gDayBal, gDayEq);
     }
   gNTz = 0;
   ArrayResize(gTzLo, 0);
   ArrayResize(gTzHi, 0);
   ArrayResize(gTzDir, 0);
   gHistDirty = true;
   CleanTicketGV();
  }

void UpdateHistory()
  {
   datetime ds = DayStart();
   if(!HistorySelect(ds - 2 * 86400, TimeCurrent() + 86400)) return;
   gRealized = 0;
   gLastLoss = 0;
   datetime seen[];
   int ns = 0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic || HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      datetime t = (datetime)HistoryDealGetInteger(d, DEAL_TIME);
      long en = HistoryDealGetInteger(d, DEAL_ENTRY);
      double pr = HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_COMMISSION);
      if((en == DEAL_ENTRY_OUT || en == DEAL_ENTRY_OUT_BY || en == DEAL_ENTRY_INOUT) && pr < 0 && t > gLastLoss) gLastLoss = t;
      if(t < ds) continue;
      gRealized += pr;
      if(en == DEAL_ENTRY_IN)
        {
         // the split parts of one signal are filled within a few seconds: count them once
         bool found = false;
         for(int k = 0; k < ns; k++)
            if(MathAbs((double)(t - seen[k])) <= 5.0)
              {
               found = true;
               break;
              }
         if(!found)
           {
            ArrayResize(seen, ns + 1, 16);
            seen[ns] = t;
            ns++;
           }
        }
     }
   gTradesToday = ns;
   gHistDirty = false;
  }

int CountMine()
  {
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) == InpMagic && PositionGetString(POSITION_SYMBOL) == _Symbol) c++;
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetInteger(ORDER_MAGIC) == InpMagic && OrderGetString(ORDER_SYMBOL) == _Symbol) c++;
     }
   return c;
  }

void AddSeen(datetime &seen[], int &n, datetime t)
  {
   for(int k = 0; k < n; k++)
      if(MathAbs((double)(t - seen[k])) <= 5.0) return;
   ArrayResize(seen, n + 1, 16);
   seen[n] = t;
   n++;
  }

// open trades of this EA on this symbol; the split parts of one entry count once
int CountTrades()
  {
   datetime seen[];
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      AddSeen(seen, n, (datetime)PositionGetInteger(POSITION_TIME));
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetInteger(ORDER_MAGIC) != InpMagic || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      AddSeen(seen, n, (datetime)OrderGetInteger(ORDER_TIME_SETUP));
     }
   return n;
  }

void CloseAll(string reason)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(trade.PositionClose(tk)) PrintFormat("Closed #%s (%s)", IntegerToString((long)tk), reason);
      else PrintFormat("Close #%s failed: %u %s (retry next tick)", IntegerToString((long)tk), trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetInteger(ORDER_MAGIC) != InpMagic || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if(trade.OrderDelete(tk)) PrintFormat("Deleted order #%s (%s)", IntegerToString((long)tk), reason);
      else PrintFormat("Delete order #%s failed: %u %s (retry next tick)", IntegerToString((long)tk), trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
   gHistDirty = true;
  }

void CheckLocks()
  {
   gFloating = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      gFloating += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   if(gLock == 0 && InpMaxDailyLossPct > 0 && gDayBal > 0 && gRealized + gFloating <= -gDayBal * InpMaxDailyLossPct / 100.0)
     {
      gLock = 1;
      GVSet("LOCK", 1);
      PrintFormat("Daily loss lock: today %.2f <= -%.1f%% of %.2f. No new trades until the next server day.",
                  gRealized + gFloating, InpMaxDailyLossPct, gDayBal);
     }
   if(gLock != 2 && InpEquityStopPct > 0 && gDayEq > 0 &&
      AccountInfoDouble(ACCOUNT_EQUITY) <= gDayEq * (1.0 - InpEquityStopPct / 100.0))
     {
      gLock = 2;
      GVSet("LOCK", 2);
      PrintFormat("Equity stop: equity %.2f <= day start %.2f - %.1f%%. Closing this EA's trades.",
                  AccountInfoDouble(ACCOUNT_EQUITY), gDayEq, InpEquityStopPct);
     }
   if(gLock == 2 && CountMine() > 0) CloseAll("equity stop");
  }

bool ZoneTraded(double lo, double hi, int dir)
  {
   for(int i = 0; i < gNTz; i++)
      if(gTzDir[i] == dir && MathMax(lo, gTzLo[i]) < MathMin(hi, gTzHi[i])) return true;
   return false;
  }

void RecordZone(double lo, double hi, int dir)
  {
   ArrayResize(gTzLo, gNTz + 1, 8);
   ArrayResize(gTzHi, gNTz + 1, 8);
   ArrayResize(gTzDir, gNTz + 1, 8);
   gTzLo[gNTz] = lo;
   gTzHi[gNTz] = hi;
   gTzDir[gNTz] = dir;
   gNTz++;
  }

//==================== SIGNALS ====================
void TrySweepRef(double ref, int dir, double lo, double hi, double cl, int &bestZ, double &bestRef)
  {
   bool swept = dir > 0 ? (lo < ref && cl > ref) : (hi > ref && cl < ref);
   if(!swept) return;
   int z = ZoneForSweep(ref, dir > 0 ? lo : hi);
   if(z < 0) return;
   if(bestZ < 0 || gZone[z].score > gZone[bestZ].score)
     {
      bestZ = z;
      bestRef = ref;
     }
  }

// liquidity sweep on the last closed candle of r (series): wick beyond a swing / level, close back inside
bool DetectSweep(const MqlRates &r[], int N, int dir, int tf, SweepT &out, string &dbg)
  {
   int n = ArraySize(r);
   if(n < N * 2 + 10)
     {
      dbg = "no data";
      return false;
     }
   double lo = r[1].low, hi = r[1].high, cl = r[1].close;
   int bestZ = -1;
   double bestRef = 0;
   SwingT s = dir > 0 ? LastSwingLow(r, N, 2) : LastSwingHigh(r, N, 2);
   if(s.ok) TrySweepRef(s.price, dir, lo, hi, cl, bestZ, bestRef);
   for(int i = 0; i < gNItem; i++)
      if(gItem[i].pt) TrySweepRef(gItem[i].ref, dir, lo, hi, cl, bestZ, bestRef);
   if(bestZ < 0)
     {
      dbg = "NO";
      return false;
     }
   out.on = true;
   out.dir = dir;
   out.tf = tf;
   out.extreme = dir > 0 ? lo : hi;
   out.ref = bestRef;
   out.t = r[1].time;
   out.bars = 0;
   out.zlo = gZone[bestZ].lo;
   out.zhi = gZone[bestZ].hi;
   out.zscore = gZone[bestZ].score;
   out.zmask = gZone[bestZ].mask;
   dbg = StringFormat("YES (wick %s, level %s, zone score %d)", Px(out.extreme), Px(bestRef), out.zscore);
   return true;
  }

void AcceptSweep(const SweepT &ns)
  {
   double ext = ns.extreme;
   if(gSw.on && gSw.dir == ns.dir) ext = ns.dir > 0 ? MathMin(gSw.extreme, ns.extreme) : MathMax(gSw.extreme, ns.extreme);
   gSw = ns;
   gSw.extreme = ext;
  }

void DrawArrow(const SignalT &sg)
  {
   if(!InpDrawArrows) return;
   string nm = PFX + "ARW_" + IntegerToString((long)sg.t);
   double y = sg.dir > 0 ? sg.extreme - 0.5 * gAtrM1 : sg.extreme + 0.5 * gAtrM1;
   if(ObjectCreate(0, nm, OBJ_ARROW, 0, sg.t, y))
     {
      ObjectSetInteger(0, nm, OBJPROP_ARROWCODE, sg.dir > 0 ? 233 : 234);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, sg.dir > 0 ? clrLime : clrRed);
      ObjectSetInteger(0, nm, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, sg.dir > 0 ? ANCHOR_TOP : ANCHOR_BOTTOM);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
  }

void OnSignal(const SignalT &sg)
  {
   gLastSig = sg;
   gSignalsToday++;
   GVSet("SIG", (double)gSignalsToday);
   DrawArrow(sg);
   string msg = StringFormat("%s %s signal | zone %s-%s score %d [%s] | sweep wick %s | BOS close %s | M1 FVG %s",
                             _Symbol, Dir(sg.dir), Px(sg.zlo), Px(sg.zhi), sg.score, MaskText(sg.mask), Px(sg.extreme), Px(sg.bos),
                             sg.fvgHi > sg.fvgLo ? Px(sg.fvgLo) + "-" + Px(sg.fvgHi) : "none");
   Print(msg);
   if(gLastAlertBar != sg.t && !MQLInfoInteger(MQL_TESTER))
     {
      gLastAlertBar = sg.t;
      if(InpAlertPopup) Alert(msg);
      if(InpAlertPush && !SendNotification(StringSubstr(msg, 0, 255))) Print("Push notification failed (set the MetaQuotes ID in Tools > Options > Notifications)");
     }
   if(InpMode == MODE_AUTO)
     {
      gPendSig = sg;
      gPend = true;
      gPlanned = false;
      gPendTime = TimeCurrent();
      TryEntry();
     }
  }

void SignalCheck()
  {
   int dir = gH1Trend;
   string dbgM1 = "-", dbgM5 = "-", dbgPend = "", dbgBos = "-";
   if(dir == 0)
     {
      if(gSw.on) gSw.on = false;
      gM5New = false;
      if(InpDebug) PrintFormat("[DBG %s] H1 trend UNCLEAR (EMA21 %s / EMA34 %s, structure %d): no trades",
                                  TimeToString(gM1[1].time, TIME_MINUTES), Px(gEmaF[0]), Px(gEmaS[0]), gH1Struct);
      return;
     }
   if(gSw.on && gSw.dir != dir) gSw.on = false;
   // 1) keep / drop the pending sweep with the newly closed M1 candle
   if(gSw.on)
     {
      gSw.bars++;
      if(dir > 0 && gM1[1].close < gSw.ref)
        {
         gSw.on = false;
         dbgPend = "sweep failed (M1 closed back below the level)";
        }
      else
         if(dir < 0 && gM1[1].close > gSw.ref)
           {
            gSw.on = false;
            dbgPend = "sweep failed (M1 closed back above the level)";
           }
         else
            gSw.extreme = dir > 0 ? MathMin(gSw.extreme, gM1[1].low) : MathMax(gSw.extreme, gM1[1].high);
      if(gSw.on && gSw.bars > InpBOSWithinBars)
        {
         gSw.on = false;
         dbgPend = StringFormat("sweep expired (no BOS within %d bars)", InpBOSWithinBars);
        }
     }
   // 2) new sweeps on the last closed M1 / M5 candle
   SweepT ns;
   ZeroMemory(ns);
   if(InpSweepM1 && DetectSweep(gM1, InpSwingM1, dir, 1, ns, dbgM1)) AcceptSweep(ns);
   if(InpSweepM5 && gM5New && ArraySize(gM5) > 0)
     {
      ZeroMemory(ns);
      if(DetectSweep(gM5, InpSwingM5, dir, 5, ns, dbgM5)) AcceptSweep(ns);
     }
   gM5New = false;
   if(gSw.on && dbgPend == "")
      dbgPend = StringFormat("%s sweep on M%d, wick %s, %d/%d bars", Dir(gSw.dir), gSw.tf, Px(gSw.extreme), gSw.bars, InpBOSWithinBars);
   if(dbgPend == "") dbgPend = "none";
   // 3) M1 BOS
   bool bos = false;
   if(gSw.on)
     {
      SwingT s = dir > 0 ? LastSwingHigh(gM1, InpSwingM1, 2) : LastSwingLow(gM1, InpSwingM1, 2);
      if(!s.ok) dbgBos = "NO (no confirmed M1 swing)";
      else
        {
         bos = dir > 0 ? gM1[1].close > s.price : gM1[1].close < s.price;
         dbgBos = StringFormat("%s (close %s %s swing %s)", bos ? "YES" : "NO", Px(gM1[1].close), dir > 0 ? ">" : "<", Px(s.price));
        }
     }
   if(InpDebug)
     {
      double wick = dir > 0 ? gM1[1].low : gM1[1].high;
      int z = ZoneAt(wick);
      PrintFormat("[DBG %s] H1 %s | M1 %s %s in zone: %s | sweep M1: %s | sweep M5: %s | pending: %s | BOS: %s",
                  TimeToString(gM1[1].time, TIME_MINUTES), dir > 0 ? "UP" : "DOWN", dir > 0 ? "low" : "high", Px(wick), ZoneText(z),
                  dbgM1, dbgM5, dbgPend, dbgBos);
     }
   if(!bos) return;
   SignalT sg;
   ZeroMemory(sg);
   sg.on = true;
   sg.dir = dir;
   sg.extreme = gSw.extreme;
   sg.bos = gM1[1].close;
   sg.zlo = gSw.zlo;
   sg.zhi = gSw.zhi;
   sg.score = gSw.zscore;
   sg.mask = gSw.zmask;
   sg.t = gM1[1].time;
   double flo = 0, fhi = 0;
   if(FindFVG(gM1, dir, gSw.bars + 2, InpFVGMinATR * gAtrM1, flo, fhi))
     {
      sg.fvgLo = flo;
      sg.fvgHi = fhi;
     }
   gSw.on = false;
   OnSignal(sg);
  }

void UpdateM1()
  {
   datetime t1 = iTime(_Symbol, PERIOD_M1, 0);
   if(t1 == 0 || t1 == gT_M1) return;
   if(!gH1OK) return;
   bool needZones = InpStrategy == STRAT_ICT || InpFastUseZone;
   if(needZones && (!gLevelsOK || gNZone == 0)) return;
   if(CopyRates(_Symbol, PERIOD_M1, 0, 200, gM1) < 60) return;
   double a = 0;
   if(!GetBuf(gHAtrM1, 1, a) || a <= 0) return;
   gAtrM1 = a;
   gT_M1 = t1;
   gHistDirty = true;
   if(InpStrategy == STRAT_FAST) FastCheck();
   else SignalCheck();
  }

//==================== TRADING ====================
double LotForRisk(double slDist, double pct)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tv <= 0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(ts <= 0 || tv <= 0 || slDist <= 0) return 0;
   double risk = AccountInfoDouble(ACCOUNT_BALANCE) * pct / 100.0;
   double lossPerLot = slDist / ts * tv;
   return lossPerLot > 0 ? risk / lossPerLot : 0;
  }

// margin, volume limit, broker min / max and split into orders (max InpMaxSplit)
bool SizeLots(double total, bool buy, double entry, double &lots[], int &n, double &used, string &why)
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double m1 = 0;
   n = 0;
   used = 0;
   if(!OrderCalcMargin(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, 1.0, entry, m1) || m1 <= 0)
     {
      why = "margin calculation failed";
      return false;
     }
   double byMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.95 / m1;
   if(total > byMargin)
     {
      PrintFormat("Lot %.2f reduced to %.2f (free margin)", total, byMargin);
      total = byMargin;
     }
   double vlim = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
   if(vlim > 0 && total > vlim) total = vlim;
   total = NormVolDown(total);
   if(total < vmin)
     {
      why = StringFormat("lot %.4f below broker min %.4f (risk too small for this SL)", total, vmin);
      return false;
     }
   int maxSplit = InpMaxSplit < 1 ? 1 : (InpMaxSplit > MAXCHUNK ? MAXCHUNK : InpMaxSplit);
   double rem = total;
   while(rem >= vmin - 1e-9 && n < maxSplit)
     {
      double c = NormVolDown(vmax > 0 ? MathMin(vmax, rem) : rem);
      if(c < vmin) break;
      lots[n] = c;
      n++;
      rem = NormVolDown(rem - c);
     }
   if(n == 0)
     {
      why = "lot could not be split into valid orders";
      return false;
     }
   if(rem >= vmin) PrintFormat("Lot capped by max split orders: %.2f not used", rem);
   used = total - rem;
   return true;
  }

// 0 = ok, 1 = wait (retry next tick), 2 = rejected
int CanTrade(const SignalT &sg, string &why)
  {
   if(gPaused)
     {
      why = "paused";
      return 2;
     }
   if(gLock == 1)
     {
      why = "daily loss lock";
      return 2;
     }
   if(gLock == 2)
     {
      why = "equity stop lock";
      return 2;
     }
   if(gH1Trend != sg.dir)
     {
      why = TrendTfName() + " trend changed";
      return 2;
     }
   string w = "";
   if(!SessionOK(w))
     {
      why = w;
      return 2;
     }
   if(NewsBlock(w))
     {
      why = w;
      return 2;
     }
   if(gTradesToday >= InpMaxTradesDay)
     {
      why = StringFormat("max trades per day (%d) reached", InpMaxTradesDay);
      return 2;
     }
   if(CountTrades() >= InpMaxOpenICT)
     {
      why = StringFormat("max open trades (%d) on this symbol", InpMaxOpenICT);
      return 2;
     }
   if(InpCooldownMin > 0 && gLastLoss > 0 && TimeCurrent() - gLastLoss < (long)InpCooldownMin * 60)
     {
      why = StringFormat("cooldown after a loss (%d min)", InpCooldownMin);
      return 2;
     }
   if(InpOneTradePerZone && ZoneTraded(sg.zlo, sg.zhi, sg.dir))
     {
      why = "this zone was already traded today";
      return 2;
     }
   double sp = Spread();
   if(gAtrM1 > 0 && sp > InpMaxSpreadATR * gAtrM1)
     {
      why = StringFormat("spread %s > max %s", Px(sp), Px(InpMaxSpreadATR * gAtrM1));
      return 1;
     }
   return 0;
  }

bool PlanTrade(const SignalT &sg, string &why)
  {
   bool buy = sg.dir > 0;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0 || bid <= 0)
     {
      why = "no price";
      return false;
     }
   double sp = ask - bid;
   double stopsD = StopsDist();
   double sl = buy ? sg.extreme - sp - InpSLBufATR * gAtrM1 : sg.extreme + sp + InpSLBufATR * gAtrM1;
   // entry price
   gPlanLimit = false;
   double entry = buy ? ask : bid;
   bool hasFvg = sg.fvgHi > sg.fvgLo;
   if(InpEntryType == ENTRY_LIMIT_FVG)
     {
      if(hasFvg)
        {
         double w = sg.fvgHi - sg.fvgLo;
         double lp = buy ? sg.fvgHi - w * InpFVGEntryPct / 100.0 : sg.fvgLo + w * InpFVGEntryPct / 100.0;
         lp = NormP(lp);
         bool valid = buy ? (lp < ask - stopsD - Pt()) : (lp > bid + stopsD + Pt());
         if(valid)
           {
            gPlanLimit = true;
            entry = lp;
           }
         else
            if(!InpLimitFallbackMkt)
              {
               why = "M1 FVG limit price is no longer valid (price already through it)";
               return false;
              }
        }
      else
         if(!InpLimitFallbackMkt)
           {
            why = "no M1 FVG left by the BOS move";
            return false;
           }
     }
   double slDist = buy ? entry - sl : sl - entry;
   if(slDist <= 0)
     {
      why = "SL would be on the wrong side of the entry";
      return false;
     }
   // market BUY: SL is checked against bid (entry is ask), so the spread counts too (mirror for SELL)
   double minStop = stopsD + Pt() + (gPlanLimit ? 0.0 : sp);
   if(slDist < minStop)
     {
      slDist = minStop;
      sl = buy ? entry - slDist : entry + slDist;
     }
   if(slDist < InpMinSLATR * gAtrM1)
     {
      why = StringFormat("SL %s < min %s (%.1f x ATR M1)", Px(slDist), Px(InpMinSLATR * gAtrM1), InpMinSLATR);
      return false;
     }
   if(slDist > InpMaxSLATR * gAtrM1)
     {
      why = StringFormat("SL %s > max %s (%.1f x ATR M1)", Px(slDist), Px(InpMaxSLATR * gAtrM1), InpMaxSLATR);
      return false;
     }
   // take profit
   double tp = 0;
   string tpSrc = "fixed R";
   if(InpTPMode == TP_ZONE)
     {
      int z = NextOppositeZone(entry, sg.dir);
      if(z >= 0)
        {
         tp = buy ? gZone[z].lo - sp : gZone[z].hi + sp;
         tpSrc = "zone " + Px(gZone[z].lo) + "-" + Px(gZone[z].hi) + " score " + IntegerToString(gZone[z].score);
         if(buy ? tp <= entry : tp >= entry) tp = 0;
        }
     }
   if(tp == 0)
     {
      tp = buy ? entry + InpFixedRR * slDist : entry - InpFixedRR * slDist;
      tpSrc = "fixed R";
     }
   double rr = MathAbs(tp - entry) / slDist;
   if(rr < InpMinRR - 1e-9)
     {
      why = StringFormat("R:R %.2f < min %.2f (TP %s)", rr, InpMinRR, tpSrc);
      return false;
     }
   if(MathAbs(tp - entry) < stopsD + Pt())
     {
      why = "TP inside the stops level";
      return false;
     }
   // lot
   double total = InpFixedLot > 0 ? InpFixedLot : LotForRisk(slDist, InpRiskPct);
   double used = 0;
   if(!SizeLots(total, buy, entry, gPlanLots, gPlanN, used, why)) return false;
   gPlanEntry = entry;
   gPlanSL = NormP(sl);
   gPlanTP = NormP(tp);
   gPlanRR = rr;
   PrintFormat("Plan %s %s: entry %s SL %s TP %s (%s) R:R %.2f lots %.2f in %d order(s)", Dir(sg.dir),
               gPlanLimit ? "LIMIT" : "MARKET", Px(entry), Px(gPlanSL), Px(gPlanTP), tpSrc, rr, used, gPlanN);
   return true;
  }

bool Transient(uint rc)
  {
   return rc == TRADE_RETCODE_REQUOTE || rc == TRADE_RETCODE_PRICE_CHANGED || rc == TRADE_RETCODE_PRICE_OFF ||
          rc == TRADE_RETCODE_TIMEOUT || rc == TRADE_RETCODE_CONNECTION || rc == TRADE_RETCODE_TOO_MANY_REQUESTS ||
          rc == TRADE_RETCODE_LOCKED || rc == TRADE_RETCODE_FROZEN || rc == TRADE_RETCODE_INVALID_PRICE;
  }

bool SendPlanOrder(int c, bool buy, string cm)
  {
   bool ok = false;
   if(gPlanLimit)
      ok = buy ? trade.BuyLimit(gPlanLots[c], gPlanEntry, _Symbol, gPlanSL, gPlanTP, ORDER_TIME_GTC, 0, cm)
           : trade.SellLimit(gPlanLots[c], gPlanEntry, _Symbol, gPlanSL, gPlanTP, ORDER_TIME_GTC, 0, cm);
   else
      ok = buy ? trade.Buy(gPlanLots[c], _Symbol, 0.0, gPlanSL, gPlanTP, cm)
           : trade.Sell(gPlanLots[c], _Symbol, 0.0, gPlanSL, gPlanTP, cm);
   uint rc = trade.ResultRetcode();
   return ok && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_PLACED || rc == TRADE_RETCODE_DONE_PARTIAL);
  }

void TryEntry()
  {
   if(!gPend) return;
   if(TimeCurrent() - gPendTime > 55)
     {
      gPend = false;
      if(gPlanned && gPlanIdx > 0) RecordZone(gPendSig.zlo, gPendSig.zhi, gPendSig.dir);
      Reject("entry window (55 s) passed: " + gLastReject);
      return;
     }
   if(!gPlanned)
     {
      string why = "";
      int c = CanTrade(gPendSig, why);
      if(c == 1)
        {
         gLastReject = "waiting: " + why;
         return;
        }
      if(c == 2)
        {
         gPend = false;
         Reject(why);
         return;
        }
      if(!PlanTrade(gPendSig, why))
        {
         gPend = false;
         Reject(why);
         return;
        }
      gPlanned = true;
      gPlanIdx = 0;
     }
   bool buy = gPendSig.dir > 0;
   string cm = StringFormat("ICTZS %s s%d", buy ? "B" : "S", gPendSig.score);
   for(int c = gPlanIdx; c < gPlanN; c++)
     {
      bool ok = SendPlanOrder(c, buy, cm);
      if(!ok && gPlanLimit && trade.ResultRetcode() == TRADE_RETCODE_INVALID_FILL)
        {
         trade.SetTypeFilling(ORDER_FILLING_RETURN);
         ok = SendPlanOrder(c, buy, cm);
         trade.SetTypeFillingBySymbol(_Symbol);
        }
      if(ok)
        {
         gPlanIdx = c + 1;
         continue;
        }
      uint rc = trade.ResultRetcode();
      PrintFormat("Order %d/%d failed: %u %s", c + 1, gPlanN, rc, trade.ResultRetcodeDescription());
      if(Transient(rc)) return;
      gPend = false;
      Reject(StringFormat("broker rejected the order (%u %s)", rc, trade.ResultRetcodeDescription()));
      if(gPlanIdx > 0) RecordZone(gPendSig.zlo, gPendSig.zhi, gPendSig.dir);
      return;
     }
   gPend = false;
   RecordZone(gPendSig.zlo, gPendSig.zhi, gPendSig.dir);
   gHistDirty = true;
   gLastReject = "-";
   PrintFormat("%s %s placed: %d order(s), SL %s TP %s R:R %.2f", Dir(gPendSig.dir), gPlanLimit ? "limit" : "market",
               gPlanN, Px(gPlanSL), Px(gPlanTP), gPlanRR);
  }

//==================== FAST MODE ====================
// 0 = ok, 1 = wait (retry this bar), 2 = skip this bar
int FastCan(string &why)
  {
   if(gPaused)
     {
      why = "paused";
      return 2;
     }
   if(gLock != 0)
     {
      why = gLock == 1 ? "daily loss lock" : "equity stop lock";
      return 2;
     }
   if(StratTrend() != gFastDir)
     {
      why = TrendTfName() + " trend changed";
      return 2;
     }
   string w = "";
   if(!SessionOK(w))
     {
      why = w;
      return 2;
     }
   if(NewsBlock(w))
     {
      why = w;
      return 2;
     }
   if(gTradesToday >= InpFastMaxTradesDay)
     {
      why = StringFormat("max trades per day (%d) reached", InpFastMaxTradesDay);
      return 2;
     }
   if(CountTrades() >= InpFastMaxOpen)
     {
      why = StringFormat("max open trades (%d)", InpFastMaxOpen);
      return 2;
     }
   if(InpFastCooldownMin > 0 && gLastLoss > 0 && TimeCurrent() - gLastLoss < (long)InpFastCooldownMin * 60)
     {
      why = StringFormat("cooldown after a loss (%d min)", InpFastCooldownMin);
      return 2;
     }
   double sp = Spread();
   if(gAtrM1 > 0 && sp > InpFastMaxSpreadATR * gAtrM1)
     {
      why = StringFormat("spread %s > scalping max %s", Px(sp), Px(InpFastMaxSpreadATR * gAtrM1));
      return 1;
     }
   return 0;
  }

// M1 EMA pullback: the closed candle reached the EMA and closed back in the trend direction
bool FastPullback(int dir)
  {
   double e = 0;
   if(!GetBuf(gHEmaM1, 1, e) || gAtrM1 <= 0) return false;
   double tol = InpFastPullTolATR * gAtrM1;
   if(dir > 0) return gM1[1].low <= e + tol && gM1[1].close > e && gM1[1].close > gM1[1].open;
   return gM1[1].high >= e - tol && gM1[1].close < e && gM1[1].close < gM1[1].open;
  }

// called once per closed M1 candle
void FastCheck()
  {
   gFastDir = 0;
   gFastPlanned = false;
   int dir = StratTrend();
   static int lastTfTrend = 99; // v1.31: log M15 / M5 trend changes with the right timeframe name
   if(UseFastTf() && dir != lastTfTrend)
     {
      if(lastTfTrend != 99) PrintFormat("%s trend now %s", TrendTfName(), dir > 0 ? "UP" : (dir < 0 ? "DOWN" : "UNCLEAR"));
      lastTfTrend = dir;
     }
   string why = "";
   int score = 0;
   if(dir == 0) why = TrendTfName() + " trend unclear";
   else
      if(InpFastCandleDir && (dir > 0 ? gM1[1].close <= gM1[1].open : gM1[1].close >= gM1[1].open))
         why = "M1 candle closed against the trend";
      else
         if(InpFastEntry == FENTRY_PULLBACK && !FastPullback(dir))
            why = StringFormat("no M1 EMA%d pullback", InpFastEMA);
         else
         if(InpFastUseZone)
           {
            int z = ZoneAt(gM1[1].close);
            if(z < 0 || gZone[z].score < InpFastMinScore) why = StringFormat("price not inside a zone with score >= %d", InpFastMinScore);
            else score = gZone[z].score;
           }
   if(InpDebug)
      PrintFormat("[DBG %s] FAST | H1 %s trend %s | M1 close %s | %s", TimeToString(gM1[1].time, TIME_MINUTES),
                  InpFastTrend == FTREND_EMA ? "EMA" : "strict", dir > 0 ? "UP" : (dir < 0 ? "DOWN" : "UNCLEAR"),
                  Px(gM1[1].close), why == "" ? (InpMode == MODE_AUTO ? "entry " + Dir(dir) : "signal " + Dir(dir) + " (signals only)") : "skip: " + why);
   if(why != "")
     {
      gLastReject = why;
      return;
     }
   if(InpMode != MODE_AUTO) return;
   gFastDir = dir;
   gFastScore = score;
   FastTry();
  }

// every tick while the current M1 bar still allows the entry
void FastTry()
  {
   if(gFastDir == 0) return;
   if(iTime(_Symbol, PERIOD_M1, 0) != gT_M1)
     {
      gFastDir = 0;
      return;
     }
   bool buy = gFastDir > 0;
   if(!gFastPlanned)
     {
      string why = "";
      int c = FastCan(why);
      if(c == 1)
        {
         gLastReject = "waiting: " + why;
         return;
        }
      if(c == 2)
        {
         gFastDir = 0;
         gLastReject = why;
         if(InpDebug) Print("[DBG] FAST skip: ", why);
         return;
        }
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      if(ask <= 0 || bid <= 0 || gAtrM1 <= 0) return;
      double sp = ask - bid;
      double slD = InpFastSLATR * gAtrM1, tpD = InpFastTPATR * gAtrM1;
      double minStop = StopsDist() + Pt() + sp;
      if(slD < minStop) slD = minStop;
      if(tpD < StopsDist() + Pt()) tpD = StopsDist() + Pt();
      double entry = buy ? ask : bid;
      double total = InpFixedLot > 0 ? InpFixedLot : LotForRisk(slD, InpFastRiskPct);
      double used = 0;
      if(!SizeLots(total, buy, entry, gFastLots, gFastN, used, why))
        {
         gFastDir = 0;
         Reject("FAST: " + why);
         return;
        }
      gFastSL = NormP(buy ? entry - slD : entry + slD);
      gFastTP = NormP(buy ? entry + tpD : entry - tpD);
      gFastIdx = 0;
      gFastPlanned = true;
     }
   string cm = StringFormat("ICTZS F%s", buy ? "B" : "S");
   for(int c = gFastIdx; c < gFastN; c++)
     {
      bool ok = buy ? trade.Buy(gFastLots[c], _Symbol, 0.0, gFastSL, gFastTP, cm) : trade.Sell(gFastLots[c], _Symbol, 0.0, gFastSL, gFastTP, cm);
      uint rc = trade.ResultRetcode();
      if(ok && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED))
        {
         gFastIdx = c + 1;
         continue;
        }
      PrintFormat("FAST order %d/%d failed: %u %s", c + 1, gFastN, rc, trade.ResultRetcodeDescription());
      if(Transient(rc)) return;
      gFastDir = 0;
      Reject(StringFormat("FAST: broker rejected the order (%u %s)", rc, trade.ResultRetcodeDescription()));
      return;
     }
   gFastDir = 0;
   gFastLastEntry = TimeCurrent();
   gHistDirty = true;
   gLastReject = "-";
   if(InpDebug) PrintFormat("[DBG] FAST %s placed: %d order(s), SL %s TP %s", buy ? "BUY" : "SELL", gFastN, Px(gFastSL), Px(gFastTP));
  }

//==================== MANAGEMENT ====================
bool ModifySL(ulong tk, bool buy, double nsl, double sl, double tp, double bid, double ask)
  {
   double stopsD = StopsDist(), frz = FreezeDist();
   if(buy)
     {
      if(bid - nsl <= stopsD) return false;
      if(frz > 0 && ((sl > 0 && bid - sl <= frz) || (tp > 0 && tp - bid <= frz))) return false;
     }
   else
     {
      if(nsl - ask <= stopsD) return false;
      if(frz > 0 && ((sl > 0 && sl - ask <= frz) || (tp > 0 && ask - tp <= frz))) return false;
     }
   if(!trade.PositionModify(tk, nsl, tp) || trade.ResultRetcode() != TRADE_RETCODE_DONE)
     {
      PrintFormat("SL modify #%s failed: %u %s (retry next tick)", IntegerToString((long)tk), trade.ResultRetcode(), trade.ResultRetcodeDescription());
      return false;
     }
   return true;
  }

void ManagePositions()
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0 || ask <= 0) return;
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      bool buy = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL);
      double tp = PositionGetDouble(POSITION_TP);
      double vol = PositionGetDouble(POSITION_VOLUME);
      string tks = IntegerToString((long)tk);
      if(InpCloseOnTrendFlip && gH1OK && StratTrend() == (buy ? -1 : 1))
        {
         if(trade.PositionClose(tk)) PrintFormat("Closed #%s: H1 trend flipped", tks);
         else PrintFormat("Close #%s failed: %u %s", tks, trade.ResultRetcode(), trade.ResultRetcodeDescription());
         continue;
        }
      if(InpStrategy == STRAT_FAST)
        {
         if(InpFastMaxMinutes > 0 && TimeCurrent() - (datetime)PositionGetInteger(POSITION_TIME) >= (long)InpFastMaxMinutes * 60)
           {
            if(trade.PositionClose(tk)) PrintFormat("Closed #%s: time stop %d min", tks, InpFastMaxMinutes);
            else PrintFormat("Time stop close #%s failed: %u %s (retry next tick)", tks, trade.ResultRetcode(), trade.ResultRetcodeDescription());
            continue;
           }
         if(InpFastBEFrac > 0 && tp > 0 && gAtrM1 > 0)
           {
            double tpD = MathAbs(tp - op);
            double prof = buy ? bid - op : op - ask;
            if(prof >= InpFastBEFrac * tpD)
              {
               double be = NormP(buy ? op + InpBEBufATR * gAtrM1 : op - InpBEBufATR * gAtrM1);
               bool better = buy ? (sl <= 0 || be > sl + Pt() * 0.5) : (sl <= 0 || be < sl - Pt() * 0.5);
               if(better) ModifySL(tk, buy, be, sl, tp, bid, ask);
              }
           }
         continue;
        }
      double R = GVGet("R_" + tks, 0);
      if(R <= 0)
        {
         if(sl <= 0) continue;
         R = MathAbs(op - sl);
         GVSet("R_" + tks, R);
        }
      double cur = buy ? bid : ask;
      double prof = buy ? cur - op : op - cur;
      bool part = GVGet("P_" + tks, 0) > 0.5;
      if(!part && prof >= R)
        {
         double pv = NormVolDown(vol * InpPartialPct / 100.0);
         if(InpPartialPct > 0 && pv >= vmin && NormVolDown(vol - pv) >= vmin)
           {
            if(trade.PositionClosePartial(tk, pv))
              {
               GVSet("P_" + tks, 1);
               PrintFormat("#%s at 1R: closed %.2f of %.2f", tks, pv, vol);
              }
            else
               PrintFormat("Partial close #%s failed: %u %s (retry next tick)", tks, trade.ResultRetcode(), trade.ResultRetcodeDescription());
            continue;
           }
         GVSet("P_" + tks, 1);
         part = true;
        }
      if(!part || gAtrM1 <= 0) continue;
      double be = buy ? op + InpBEBufATR * gAtrM1 : op - InpBEBufATR * gAtrM1;
      double target = be;
      if(InpTrailM1 && ArraySize(gM1) > 0)
        {
         SwingT s = buy ? LastSwingLow(gM1, InpSwingM1, 1) : LastSwingHigh(gM1, InpSwingM1, 1);
         if(s.ok)
           {
            double tsl = buy ? s.price - InpTrailBufATR * gAtrM1 : s.price + InpTrailBufATR * gAtrM1;
            target = buy ? MathMax(be, tsl) : MathMin(be, tsl);
           }
        }
      target = NormP(target);
      bool better = buy ? (sl <= 0 || target > sl + Pt() * 0.5) : (sl <= 0 || target < sl - Pt() * 0.5);
      if(better) ModifySL(tk, buy, target, sl, tp, bid, ask);
     }
  }

void ManagePending()
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double frz = FreezeDist();
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetInteger(ORDER_MAGIC) != InpMagic || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      long ot = OrderGetInteger(ORDER_TYPE);
      bool buy = (ot == ORDER_TYPE_BUY_LIMIT || ot == ORDER_TYPE_BUY_STOP);
      datetime setup = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
      double op = OrderGetDouble(ORDER_PRICE_OPEN);
      string reason = "";
      if(TimeCurrent() - setup >= (long)InpLimitCancelBars * 60) reason = StringFormat("not filled in %d M1 bars", InpLimitCancelBars);
      else
         if(gH1OK && StratTrend() != (buy ? 1 : -1)) reason = TrendTfName() + " trend changed";
         else
            if(gLock != 0 || gPaused) reason = "lock / paused";
      if(reason == "") continue;
      if(frz > 0 && MathAbs((buy ? ask : bid) - op) <= frz) continue;
      if(trade.OrderDelete(tk)) PrintFormat("Limit #%s cancelled: %s", IntegerToString((long)tk), reason);
      else PrintFormat("Cancel #%s failed: %u %s (retry next tick)", IntegerToString((long)tk), trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
  }

//==================== DASHBOARD ====================
void PLabel(int i, string text, color c)
  {
   string nm = PFX + "P_" + IntegerToString(i);
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, InpPanelX + 8);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, InpPanelY + 6 + i * 16);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetString(0, nm, OBJPROP_TEXT, text == "" ? " " : text);
  }

void PButton(string id, int x, string text, color bg)
  {
   string nm = PFX + id;
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, nm, OBJPROP_XSIZE, 100);
      ObjectSetInteger(0, nm, OBJPROP_YSIZE, 20);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, clrWhite);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, InpPanelX + x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, InpPanelY + 12 + PLINES * 16);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetString(0, nm, OBJPROP_TEXT, text);
  }

string OpenTradeText()
  {
   int np = 0, no = 0;
   double lots = 0, pl = 0, rr = 0;
   int dir = 0;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      np++;
      bool buy = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
      dir = buy ? 1 : -1;
      lots += PositionGetDouble(POSITION_VOLUME);
      pl += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double R = GVGet("R_" + IntegerToString((long)tk), 0);
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      if(R > 0) rr = (buy ? bid - op : op - ask) / R;
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0) continue;
      if(OrderGetInteger(ORDER_MAGIC) == InpMagic && OrderGetString(ORDER_SYMBOL) == _Symbol) no++;
     }
   if(np == 0 && no == 0) return "Open trade: none";
   if(np == 0) return StringFormat("Open trade: %d limit order(s) waiting", no);
   return StringFormat("Open trade: %s %.2f lots in %d pos | P/L %+.2f | %+.2fR%s", Dir(dir), lots, np, pl, rr,
                       no > 0 ? " | +" + IntegerToString(no) + " limit" : "");
  }

void Panel(bool force)
  {
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;
   uint now = GetTickCount();
   if(!force && now - gLastPanel < 1000) return;
   gLastPanel = now;
   string bg = PFX + "P_BG";
   if(ObjectFind(0, bg) < 0)
     {
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpPanelX);
      ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, InpPanelY);
      ObjectSetInteger(0, bg, OBJPROP_XSIZE, 720);
      ObjectSetInteger(0, bg, OBJPROP_YSIZE, PLINES * 16 + 40);
      ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'18,22,30');
      ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, bg, OBJPROP_COLOR, C'60,70,90');
      ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
     }
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   string mode = InpMode == MODE_AUTO ? (gPaused ? "AUTO (PAUSED)" : "AUTO TRADE") : "SIGNALS ONLY";
   bool fast = InpStrategy == STRAT_FAST;
   PLabel(0, StringFormat("ICT ZONE SCALPER v1.31 | %s | %s | %s | magic %s", _Symbol, fast ? "SCALPING" : "ICT", mode, IntegerToString(InpMagic)), clrOrange);
   int stt = StratTrend();
   string tr = stt > 0 ? "UP (BUY only)" : (stt < 0 ? "DOWN (SELL only)" : "UNCLEAR (no trades)");
   color tc = stt > 0 ? clrLime : (stt < 0 ? clrTomato : clrGold);
   PLabel(1, StringFormat("%s trend%s: %s | H1 EMA21 %s / EMA34 %s | last BOS %s", TrendTfName(), (fast && InpFastTrend == FTREND_EMA) ? " (EMA)" : "", tr, Px(gEmaF[0]), Px(gEmaS[0]),
                          gH1Struct > 0 ? "up" : (gH1Struct < 0 ? "down" : "-")), tc);
   PLabel(2, gFibOK ? StringFormat("Fib zone: %s - %s (leg %s -> %s)", Px(gFibLo), Px(gFibHi), Px(gLegA), Px(gLegB)) : "Fib zone: none", clrSilver);
   PLabel(3, "Support   : " + ZoneText(NearestZone(1, bid)), clrMediumSeaGreen);
   PLabel(4, "Resistance: " + ZoneText(NearestZone(-1, ask)), clrIndianRed);
   double sp = ask - bid;
   double spMax = (fast ? InpFastMaxSpreadATR : InpMaxSpreadATR) * gAtrM1;
   PLabel(5, StringFormat("Spread %s (max %s) | ATR H1 %s | ATR M1 %s | zones %d", Px(sp), Px(spMax),
                          Px(gAtrH1), Px(gAtrM1), gNZone), (gAtrM1 > 0 && sp > spMax) ? clrTomato : clrSilver);
   if(fast)
      PLabel(6, StringFormat("Scalp: %s | open %d/%d | risk %.2f%% | SL %.1f / TP %.1f ATR | BE %.0f%% | time %s | last %s",
                             InpFastEntry == FENTRY_PULLBACK ? "EMA pullback" : "every candle", CountTrades(), InpFastMaxOpen, InpFastRiskPct,
                             InpFastSLATR, InpFastTPATR, 100.0 * InpFastBEFrac, InpFastMaxMinutes > 0 ? IntegerToString(InpFastMaxMinutes) + "m" : "off",
                             gFastLastEntry > 0 ? TimeToString(gFastLastEntry, TIME_MINUTES) : "-"), clrSilver);
   else
      PLabel(6, gSw.on ? StringFormat("Sweep: %s on M%d, wick %s, level %s, %d/%d bars, zone score %d", Dir(gSw.dir), gSw.tf,
                                      Px(gSw.extreme), Px(gSw.ref), gSw.bars, InpBOSWithinBars, gSw.zscore) : "Sweep: none", clrSilver);
   PLabel(7, gLastSig.on ? StringFormat("Last signal: %s %s score %d | signals today %d", TimeToString(gLastSig.t, TIME_DATE | TIME_MINUTES),
                                        Dir(gLastSig.dir), gLastSig.score, gSignalsToday)
          : StringFormat("Last signal: - | signals today %d", gSignalsToday), clrWhite);
   PLabel(8, OpenTradeText(), clrWhite);
   double dayPL = gRealized + gFloating;
   double pct = gDayBal > 0 ? 100.0 * dayPL / gDayBal : 0;
   string cd = "-";
   if(InpCooldownMin > 0 && gLastLoss > 0 && TimeCurrent() - gLastLoss < (long)InpCooldownMin * 60)
      cd = IntegerToString((int)(((long)gLastLoss + (long)InpCooldownMin * 60 - (long)TimeCurrent()) / 60) + 1) + " min";
   PLabel(9, StringFormat("Today P/L %+.2f (%+.2f%%) | trades %d/%d | cooldown %s", dayPL, pct, gTradesToday,
                          fast ? InpFastMaxTradesDay : InpMaxTradesDay, cd),
          dayPL >= 0 ? clrLime : clrTomato);
   string lk = gLock == 1 ? "DAILY LOSS LOCK" : (gLock == 2 ? "EQUITY STOP" : "none");
   string w = "";
   string sess = SessionOK(w) ? "open" : "closed (" + w + ")";
   string news = NewsBlock(w) ? w : (InpUseNews && !MQLInfoInteger(MQL_TESTER) ? "clear" : "off");
   PLabel(10, StringFormat("Lock: %s | session %s", lk, sess), gLock != 0 ? clrTomato : clrSilver);
   PLabel(11, "News: " + news, clrSilver);
   PLabel(12, "Last reject: " + gLastReject, clrGold);
   PButton("B_PAUSE", 8, gPaused ? "RESUME" : "PAUSE", gPaused ? C'120,90,0' : C'50,60,80');
   PButton("B_CLOSE", 114, "CLOSE ALL", C'130,30,30');
   ChartRedraw();
  }

//==================== EVENTS ====================
int OnInit()
  {
   for(int t = 0; t < 3; t++)
     {
      gHEmaF[t] = INVALID_HANDLE;
      gHEmaS[t] = INVALID_HANDLE;
     }
   gHEmaM1 = INVALID_HANDLE;
   gHFtF = INVALID_HANDLE;
   gHFtS = INVALID_HANDLE;
   if((InpRiskPct <= 0 && InpFixedLot <= 0) || InpSwingH1 < 1 || InpSwingM15 < 1 || InpSwingM5 < 1 || InpSwingM1 < 1 ||
      InpFibA <= 0 || InpFibB <= InpFibA || (InpFibUse786 && InpFib786 <= InpFibB) || InpMinSLATR <= 0 ||
      InpMaxSLATR <= InpMinSLATR || InpMinRR <= 0 || InpFixedRR <= 0 || InpEMAFast < 1 || InpEMASlow <= InpEMAFast ||
      InpBOSWithinBars < 1 || InpLimitCancelBars < 1 || InpMergeATR < 0 || InpMaxZoneATR <= 0 || InpH1Lookback < 50 ||
      InpFastMaxOpen < 1 || (InpFastRiskPct <= 0 && InpFixedLot <= 0) || InpFastSLATR <= 0 || InpFastTPATR <= 0 || InpFastMaxTradesDay < 1 ||
      InpMaxOpenICT < 1 || InpFastEMA < 2 || InpFastBEFrac < 0 || InpFastBEFrac >= 1 || InpFastMaxMinutes < 0 || InpFastMaxSpreadATR <= 0)
     {
      Print("Inputs invalid: check risk / lot, swings >= 1, Fib A < B (< 78.6), min SL < max SL, R values > 0, EMA fast < slow");
      return(INIT_PARAMETERS_INCORRECT);
     }
   gLonA = ParseHHMM(InpLondonStart);
   gLonB = ParseHHMM(InpLondonEnd);
   gNyA = ParseHHMM(InpNYStart);
   gNyB = ParseHHMM(InpNYEnd);
   if(InpUseSessions && (gLonA < 0 || gLonB < 0 || gNyA < 0 || gNyB < 0))
     {
      Print("Session times must look like 09:00");
      return(INIT_PARAMETERS_INCORRECT);
     }
   gAsset = (int)InpAsset;
   if(InpAsset == ASSET_AUTO)
     {
      string s = _Symbol;
      StringToUpper(s);
      if(StringFind(s, "XAU") >= 0 || StringFind(s, "GOLD") >= 0) gAsset = ASSET_GOLD;
      else
         if(StringFind(s, "BTC") >= 0 || StringFind(s, "ETH") >= 0) gAsset = ASSET_CRYPTO;
         else gAsset = ASSET_OTHER;
     }
   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints((ulong)InpDeviation);
   trade.SetTypeFillingBySymbol(_Symbol);
   for(int t = 0; t < 3; t++)
     {
      gHEmaF[t] = iMA(_Symbol, gEmaTF[t], InpEMAFast, 0, MODE_EMA, PRICE_CLOSE);
      gHEmaS[t] = iMA(_Symbol, gEmaTF[t], InpEMASlow, 0, MODE_EMA, PRICE_CLOSE);
      if(gHEmaF[t] == INVALID_HANDLE || gHEmaS[t] == INVALID_HANDLE)
        {
         Print("EMA handle failed");
         return(INIT_FAILED);
        }
     }
   gHAtrH1 = iATR(_Symbol, PERIOD_H1, 14);
   gHAtrM1 = iATR(_Symbol, PERIOD_M1, 14);
   gHAtrM5 = iATR(_Symbol, PERIOD_M5, 14);
   gHAtrM15 = iATR(_Symbol, PERIOD_M15, 14);
   gHEmaM1 = iMA(_Symbol, PERIOD_M1, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
   if(gHEmaM1 == INVALID_HANDLE)
     {
      Print("M1 EMA handle failed");
      return(INIT_FAILED);
     }
   if(UseFastTf())
     {
      ENUM_TIMEFRAMES ftf = InpFastTrendTF == FTF_M15 ? PERIOD_M15 : PERIOD_M5;
      gHFtF = iMA(_Symbol, ftf, InpEMAFast, 0, MODE_EMA, PRICE_CLOSE);
      gHFtS = iMA(_Symbol, ftf, InpEMASlow, 0, MODE_EMA, PRICE_CLOSE);
      if(gHFtF == INVALID_HANDLE || gHFtS == INVALID_HANDLE)
        {
         Print("Fast trend EMA handle failed");
         return(INIT_FAILED);
        }
     }
   if(gHAtrH1 == INVALID_HANDLE || gHAtrM1 == INVALID_HANDLE || gHAtrM5 == INVALID_HANDLE || gHAtrM15 == INVALID_HANDLE)
     {
      Print("ATR handle failed");
      return(INIT_FAILED);
     }
   ArraySetAsSeries(gM1, true);
   ArraySetAsSeries(gM5, true);
   ArraySetAsSeries(gM15, true);
   ArraySetAsSeries(gH1, true);
   ZeroMemory(gSw);
   ZeroMemory(gLastSig);
   ZeroMemory(gPendSig);
   gDayKey = -1;
   CheckDay();
   PrintFormat("ICTZoneScalperEA started on %s | strategy %s | asset %s | mode %s | digits %d | tick size %s | min lot %.4f | max lot %.2f | step %.4f",
               _Symbol, InpStrategy == STRAT_FAST ? "SCALPING" : "ICT", gAsset == ASSET_GOLD ? "GOLD" : (gAsset == ASSET_CRYPTO ? "CRYPTO" : "OTHER"),
               InpMode == MODE_AUTO ? "AUTO" : "SIGNALS", _Digits, DoubleToString(TickSize(), _Digits),
               SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX),
               SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP));
   Panel(true);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   for(int t = 0; t < 3; t++)
     {
      if(gHEmaF[t] != INVALID_HANDLE) IndicatorRelease(gHEmaF[t]);
      if(gHEmaS[t] != INVALID_HANDLE) IndicatorRelease(gHEmaS[t]);
     }
   if(gHAtrH1 != INVALID_HANDLE) IndicatorRelease(gHAtrH1);
   if(gHAtrM1 != INVALID_HANDLE) IndicatorRelease(gHAtrM1);
   if(gHAtrM5 != INVALID_HANDLE) IndicatorRelease(gHAtrM5);
   if(gHAtrM15 != INVALID_HANDLE) IndicatorRelease(gHAtrM15);
   if(gHEmaM1 != INVALID_HANDLE) IndicatorRelease(gHEmaM1);
   if(gHFtF != INVALID_HANDLE) IndicatorRelease(gHFtF);
   if(gHFtS != INVALID_HANDLE) IndicatorRelease(gHFtS);
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

void OnTick()
  {
   CheckDay();
   if(gHistDirty) UpdateHistory();
   CheckLocks();
   if(InpCloseAllNow)
     {
      if(CountMine() > 0) CloseAll("close-all switch");
      gLastReject = "close-all switch is ON";
      Panel(false);
      return;
     }
   RefreshNews();
   UpdateLevels();
   UpdateH1();
   UpdateM15M5();
   if(gZonesDirty) BuildZones();
   UpdateM1();
   TryEntry();
   FastTry();
   ManagePositions();
   ManagePending();
   Panel(false);
  }

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
  {
   if(trans.type == TRADE_TRANSACTION_DEAL_ADD) gHistDirty = true;
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(sparam == PFX + "B_PAUSE")
     {
      gPaused = !gPaused;
      PrintFormat("Trading %s", gPaused ? "paused" : "resumed");
     }
   else
      if(sparam == PFX + "B_CLOSE") CloseAll("CLOSE ALL button");
      else return;
   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   Panel(true);
  }
//+------------------------------------------------------------------+
