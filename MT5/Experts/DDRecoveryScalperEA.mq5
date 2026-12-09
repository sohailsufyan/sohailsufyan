//+------------------------------------------------------------------+
//|                                        DDRecoveryScalperEA.mq5   |
//|  Trend scalper that pays down the oldest losing trades           |
//|  Gold / BTC / ETH / US Oil - one chart per symbol                |
//+------------------------------------------------------------------+
//
//  WHAT IT IS
//   Runs on its OWN chart next to the main EA (SMCTrendHedgeEA) on the
//   same symbol. It scalps the trend and every profit it books goes into a
//   recovery pool that closes the OLDEST losing trade on this symbol (main
//   EA trades included) piece by piece. No SL, no TP: exits are only in
//   profit (smart trail, group exit, pool-paid cuts).
//
//  INPUTS (only these - everything else is managed inside)
//   Lot, High-probability multiplier (5X), Max DD % (0 = off), Magic.
//
//  TREND (the only direction rule)
//   M5 EMA 9/21/50 stack + H1 close vs EMA50 must agree, else NO TREND.
//   STRONG = EMA21-EMA50 gap >= 1 x ATR(M5) and M15 on the same side.
//   Scalps are opened ONLY in the trend direction. Every indicator / price
//   action below only ADDS setups (any one is enough), AI features and lot
//   size - none of them is a condition that blocks a trade.
//
//  MATHS (v1.03)
//   * Kalman filter (local linear trend on M1 closes, lambda 3e-4): slope in
//     ATR(M1) per candle. >= 0.17 = direction, >= 0.30 = strong move.
//   * Hurst exponent (M1, 1024 closes, lags 4..64): >= 0.55 trending,
//     <= 0.45 mean-reverting, else random.
//   * Kelly: W / L (average win / loss in ATR) come from replaying the smart
//     trail on history; f = p - (1 - p) / (W / L). f <= 0 -> half lot;
//     f > 0 -> 1X, up to 5X only for the proven 5X rule (full at f = 0.20).
//   * Lot factors multiply: Kalman against x0.5, Hurst <= 0.45 x0.5, target
//     (0.6 ATR M5) < 3 x spread x0.5. Never below 0.25X.
//
//  REACTION ZONES (slow: every H1 bar; fast: every M5 bar)
//   H4 last 5 / D / 3D / W / 1M / 3M / 6M / Y HLOC, sessions, M15 + H1 + H4
//   swing S/R (2+ reactions, S/R flip), H1 range top / bottom, Fibonacci
//   38.2 / 50 / 61.8 / 70.5 / 78.6 / 88.6 of the last M15 / H1 / H4 leg and
//   the 3-month range, H1 / H4 order blocks (origin "A" weighted higher),
//   H1 / H4 supply / demand bases (RBR / DBR / DBD / RBD), breakers (edge +
//   50%), inverse FVGs, H1 / M15 FVGs, QML / MPL (Quasimodo), equal highs /
//   lows (liquidity), CRT (previous M15 / H1 / H4 / D1 candle high, low,
//   50%), volume profile (previous day POC, week POC + HVN), H1 trendlines,
//   M15 chart-pattern necklines / boundaries, broken M5 / M15 structure,
//   VWAP, round numbers. Zone weight + confluence + touch count -> AI.
//
//  SETUPS (each closed M1 candle, trend direction only, any one is enough)
//   PB BO LVL SWP BRT VWAP FVG OB  (v1.02)  SRSI (Stoch RSI cross out of
//   oversold / overbought)  SQZ (Bollinger-in-Keltner squeeze breakout)
//   FIB (OTE 61.8-88.6)  BOS (M5 / M15 break of structure)  QM  TL  VP  IFVG
//   BRK (breaker)  CDL (hammer / star / engulfing, grouped candles)  CISD
//   TRI (asc / desc triangle)  CRT  TBS (turtle body soup)  RSITL (RSI
//   trendline break)  MAX (SMA 10/20 cross, SMA200 side)  PAT (double
//   top / bottom, H&S, wedges, flags, pennants, rectangle, symmetric
//   triangle)  FO (fake-out of the M15 range)  WK (multiple wick
//   rejections, 2R / 2S)  CP (compression into a zone)  3D (three drives)
//   SD (supply / demand)  STR (pullback to broken structure)  ABS (volume
//   absorption)  HTF (H4 sweep + M5 shift + FVG).
//   +DIV +VOL +MACD = confirmations. A+ = sweep + BOS + FIB + OB/SD/breaker,
//   or HTF -> counts as the 5X rule (5X only when proven by learning).
//   Skipped when a W-or-bigger HLOC zone sits right ahead (unless BO / BRT).
//
//  NEWS FILTER (MT5 economic calendar, live only - off in the Strategy Tester)
//   High-impact news of USD (and the symbol's currencies): no new scalps /
//   shield from 15 min before to 30 min after; winning scalps are booked
//   before the news. Hedges for protection and recovery keep running.
//
//  LEARNING (in the background: starts ~1 min after loading, again every day)
//   Replay of the last ~30 days of M1 with the same rules and zones; every
//   signal judged the EA's way (WIN = trail starts before a hedge, spread
//   included) and its trail result measured (Kelly W / L). Setup win rates,
//   5X rule, AI (logistic regression on 71 features, tested on the newest
//   20%, used only if it beats the plain win rate), live trades teach it,
//   optional ONNX model (MT5\Python\DDR_TrainONNX.py). Until the first
//   learning run is done: 1X.
//
//  EXITS (profit only, no fixed $ amount anywhere) - 4 trail levels
//   TIGHT  0.15 ATR: trend against / gone, Kalman against, CHoCH or a
//          reversal pattern against the trade (trail also starts at 0.25 ATR)
//   NORMAL 0.35 ATR or 10% of the peak
//   WIDE   0.6 ATR or 20% of the peak: strong trend or Hurst trending
//   SUPER  0.9 ATR or 30% of the peak: strong + Hurst trending + Kalman with
//   Trail starts at 0.6 ATR profit; at least 0.15 ATR (max half the peak)
//   is kept. Profit is counted after commission.
//
//  RECOVERY
//   * Pool: 100% of every booked profit cuts the OLDEST losing trade on the
//     symbol (daily pool, 2% kept for slippage). A fresh scalp is never cut.
//   * First-Last, scalp hedge (2 x ATR M5 against), group exit - as v1.02.
//   * TREND SHIELD (magic+1): this symbol in floating loss and price moving
//     hard against the net position (Kalman >= 0.30 + Hurst >= 0.55 + EMA
//     trend the same way) -> 60% of the net lot on the trend side, without
//     waiting for DD. Also at account DD >= 15% (trend side only). One at a
//     time, 5 min pause after it is booked, trails on ATR(M15), books in
//     profit into the pool.
//   * Spike pause: M1 candle > 3 x ATR(M1) -> no new scalps / shield; ends
//     when volatility is normal again (min 5, max 15 min).
//   * Runs 24 hours: no daily stop. Only the news and spike pauses stop new scalps for a short time.
//   * Friday: from 20:00 server no new scalps and winning scalps are booked before the weekend gap -
//     only on symbols that close for the weekend (Gold, Oil). 24/7 symbols (BTC, ETH) keep trading.
//
//  RISK: no stop-loss. Floating loss is capped only by Max DD (0 = off).
//  Hedging account required. Nothing here guarantees profit - demo first.
//+------------------------------------------------------------------+
#property copyright "DDRecoveryScalperEA"
#property version   "1.03"
#property description "Trend scalper on its own chart: profit-only smart trailing, profits pay down the oldest losing trades. Kalman / Hurst / Kelly maths, trend shield, price-action zones, self-learning AI lot sizing."

#include <Trade/Trade.mqh>

//--- inputs (only these)
input double InpLot          = 1.00;    // Lot (every scalp)
input double InpHighProbMult = 5.0;     // High-probability lot multiplier (5X rule + proven by learning)
input double InpMaxDD        = 0.0;     // Max DD % -> close this EA's trades + stop (0 = off)
input long   InpMagic        = 990200;  // Magic (shield / DD hedge = Magic+1) - different on every chart

//--- managed inside
#define TRAIL_START      0.6    // trail starts at this x ATR profit
#define TRAIL_SUPER      0.9    // super trend: x ATR ...
#define TRAIL_SUPER_PK   0.30   // ... or this part of the peak
#define TRAIL_STRONG     0.6    // wide (strong trend / Hurst trending)
#define TRAIL_STRONG_PK  0.20
#define TRAIL_NORMAL     0.35
#define TRAIL_NORMAL_PK  0.10
#define TRAIL_TIGHT      0.15   // trend / Kalman / structure against
#define TRAIL_START_FLIP 0.25   // something turned against the trade: trail starts this early (x ATR)
#define TRAIL_LOCK       0.15   // once trailing, at least this x ATR profit is kept (max half the peak)
#define FAIL_COOL_SEC    10     // a failed order / close waits this long before a retry
#define HEDGE_ATR        2.0    // scalp hedge after this x ATR(M5) against
#define DPH_DD           15.0   // account DD % that arms the shield too
#define DPH_PCT          0.60   // shield = this part of the net lot imbalance
#define SHIELD_COOL_SEC  300    // no new shield this long after one was booked
#define SPIKE_ATR        3.0    // M1 candle range > this x ATR(M1) = spike
#define PAUSE_SEC        900    // spike pause: at most 15 min ...
#define PAUSE_MIN_SEC    300    // ... at least 5 min
#define SPIKE_CALM       1.5    // volatility normal again: last 3 M1 ranges <= this x pre-spike ATR(M1)
#define FRI_HOUR         20     // Friday from this server hour: no new scalps, winners booked (weekend-closed symbols)
#define STRONG_GAP       1.0    // EMA21-EMA50 gap (x ATR M5) for a strong trend
#define SLIPPAGE_PTS     500
#define LV_MAX           300    // stored levels (slow or fast set)
#define ALL_MAX          640    // all zones of one candle
#define LN_MAX           16     // trendlines / pattern lines
#define SW_MAX           60     // swings kept per timeframe
#define PANEL_LINES      18
//--- maths
#define KAL_LAMBDA       0.0003 // Kalman local-linear-trend: process / measurement noise
#define KAL_DIR          0.17   // |slope| >= this x ATR(M1) per candle = Kalman direction
#define KAL_SHIELD       0.30   // |slope| >= this = strong move (trend shield)
#define KAL_WARM         2000   // M1 candles the live filter runs over
#define HURST_WIN        1024   // M1 closes for the Hurst exponent
#define HURST_HI         0.55
#define HURST_LO         0.45
#define SPREAD_X         3.0    // 0.6 ATR(M5) target < this x spread -> half lot
#define KELLY_FULL       0.20   // Kelly f where the 5X cap is reached
#define LOT_FLOOR        0.25   // lot never below this x Lot
#define REV_SEC          900    // a CHoCH / reversal pattern against a trade keeps its trail tight this long
//--- news
#define NEWS_BEFORE_MIN  15     // no new scalps from this many minutes before a high-impact news ...
#define NEWS_AFTER_MIN   30     // ... until this many minutes after it
#define NEWS_REFRESH_SEC 300
//--- learning
#define NC               35     // continuous features
#define NT               36     // setup tags (one feature each)
#define NF               71     // features per signal = NC + NT
#define LEARN_BARS       43200  // M1 candles judged (~30 days 24/7, ~6 weeks Gold)
#define LEARN_WARM       1100   // extra M1 candles before them (Hurst / Kalman warm-up)
#define LEARN_HORIZON    240    // a replayed signal is judged over the next 4 hours
#define LEARN_MIN_N      300    // signals needed before the AI model is trained
#define TAG_MIN_N        30     // signals needed before a setup's own win rate counts
#define SAMPLES_MAX      40000
#define LEARN_SLICE_MS   40     // learning work per timer call (the EA stays responsive)
#define TIMER_MS         200
#define LR_EPOCHS        300
#define LR_RATE          0.30
#define LR_L2            0.001
#define LR_ONLINE        0.02   // one live result moves the model this much
#define HP_EDGE          0.08   // AI test: "top pick" = probability >= base win rate + this
//--- zone types
#define ZT_GEN   0    // sessions, S/R, round numbers, ranges, CRT 50% ... -> LVL
#define ZT_HL    1    // H4 / D / 3D / W / M / Y HLOC -> LVL (W+ ones block entries right in front)
#define ZT_VWAP  2
#define ZT_FIB   3    // Fibonacci OTE 61.8 .. 88.6 -> FIB
#define ZT_FIBL  4    // Fibonacci 38.2 / 50 -> LVL
#define ZT_QM    5
#define ZT_TL    6    // trendline (moves with time)
#define ZT_VP    7    // volume profile POC / HVN
#define ZT_SD    8    // supply / demand base
#define ZT_OB    9    // H1 / H4 order block
#define ZT_BRK   10   // breaker
#define ZT_CRT   11   // previous candle high / low (candle range theory)
#define ZT_LIQ   12   // equal highs / lows
#define ZT_STR   13   // broken structure (pullback to it)
#define ZT_PAT   14   // chart pattern neckline / boundary
#define ZT_TRI   15   // ascending / descending triangle flat side
#define ZT_IFVG  16   // inverse FVG
#define ZT_FVGZ  17   // H1 / M15 FVG

//+------------------------------------------------------------------+
//| Globals                                                          |
//+------------------------------------------------------------------+
struct KLevel
  {
   double p;
   int    w;        // weight: 1 small ... 5 yearly
   int    ty;       // zone type (ZT_*)
   int    dr;       // +1 only for buys, -1 only for sells, 0 both
   int    tc;       // touches in history
   string nm;
  };

struct LevelSet     // stored levels
  {
   KLevel lv[LV_MAX];
   int    n;
  };

struct TLine        // sloped line: price = p0 + sl * el, el = seconds into the forming candle (t0 = its open)
  {
   long   t0;
   double p0;
   double sl;       // price per second
   int    tf;       // candle length in seconds (gaps never extend the line past one candle)
   int    w;
   int    ty;
   int    dr;
   string nm;
  };

struct LineSet
  {
   TLine  l[LN_MAX];
   int    n;
  };

struct ZoneSet      // every zone for one candle
  {
   double p[ALL_MAX];
   int    w[ALL_MAX];
   int    ty[ALL_MAX];
   int    dr[ALL_MAX];
   int    tc[ALL_MAX];
   string nm[ALL_MAX];
   int    n;
  };

struct SwL          // alternating swing highs / lows, newest first
  {
   double p[SW_MAX];
   int    i[SW_MAX];    // bar index in its rates array
   int    t[SW_MAX];    // +1 high, -1 low
   int    n;
  };

struct KF           // Kalman local linear trend
  {
   double l;
   double s;
   double p00;
   double p01;
   double p11;
   bool   on;
  };

// Everything one setup check needs - filled live from the chart, or from history in the replay.
// (The M5 / M15 / H4 / D1 candles are separate arrays: g_m5 ... live, r_m5 ... in the replay.)
struct SigCtx
  {
   int      d;              // trend direction
   int      lvl;            // trend level (2 strong)
   double   a1;             // ATR M1 / M5 / M15
   double   a5;
   double   a15;
   double   e9m1;           // M1 EMA9 at the signal candle
   double   gs;             // M5 EMA21 - EMA50
   double   gf;             // M5 EMA9 - EMA21
   double   h1d;            // H1 close - H1 EMA50
   double   vwap;
   MqlRates b[60];          // M1 candles, newest first; b[0] = the signal candle
   double   rsi[60];        // M1 RSI, newest first
   int      nrsi;
   double   mcd[4];         // M1 MACD main / signal, newest first
   double   msg[4];
   int      nmac;
   int      n5;             // candles in the M5 / M15 / H4 / D1 arrays
   int      n15;
   int      nh4;
   int      nd1;
   double   ks;             // Kalman slope / ATR(M1)
   double   hurst;          // -1 = not known
   double   spr;            // spread (price)
   double   rsi5;           // M5 RSI (0 = not known)
   double   s10[4];         // M5 SMA 10 / 20 (closed candles, newest first), SMA 200
   double   s20[4];
   double   s200;
   double   smtB;           // SMT vs the correlated symbol, for buys / for sells (+1 supports)
   double   smtS;
   //--- from the M5 analysis (index 0 = up / buys, 1 = down / sells)
   int      bos5[2];        // candles since a break of structure (-1 none)
   int      bos15[2];
   int      fvg5[2];        // an M5 FVG formed in the last 6 candles
   int      fo[2];          // fake-out of the M15 range
   int      td3[2];         // three drives completed
   int      hsw[2];         // H4 sweep
   int      rev;            // reversal signal on M5 / M15 (+1 up, -1 down, 0 none)
   double   rHi;            // H4 dealing range
   double   rLo;
   int      d1t;            // D1 close vs SMA20
   long     ds;             // day / H4 start (server) and their open / high / low so far
   long     hs;
   double   dO;
   double   dH;
   double   dL;
   double   hO;
   double   hH;
   double   hL;
  };

struct DP
  {
   ulong  tk;
   long   mg;
   int    kind;     // 0 = other trade on this symbol (main EA / manual), 1 = scalp, 2 = scalp hedge, 3 = shield / DD hedge,
                    // -1 = trade of another DDRecovery chart (never touched)
   int    dir;
   double vol;
   double open;
   double money;    // profit + swap
   double dist;     // price distance in profit (negative = loss)
   long   tmsc;
   long   pid;      // position identifier (commission lookup)
   ulong  parent;   // scalp hedge: its scalp
   ulong  cpar;     // parent ticket read from the hedge comment (backup of the GV link)
   int    hIdx;     // scalp: index of its live hedge (-1 none)
  };

CTrade   trade;
int      hE9_1 = INVALID_HANDLE, hRSI_1 = INVALID_HANDLE, hATR_1 = INVALID_HANDLE, hMACD_1 = INVALID_HANDLE;
int      hE9_5 = INVALID_HANDLE, hE21_5 = INVALID_HANDLE, hE50_5 = INVALID_HANDLE, hATR_5 = INVALID_HANDLE;
int      hRSI_5 = INVALID_HANDLE, hS10_5 = INVALID_HANDLE, hS20_5 = INVALID_HANDLE, hS200_5 = INVALID_HANDLE;
int      hE50_15 = INVALID_HANDLE, hATR_15 = INVALID_HANDLE, hE50_60 = INVALID_HANDLE;

double   g_atr1 = 0, g_atr5 = 0, g_atr15 = 0;
int      g_tDir = 0, g_tLvl = 0;        // trend direction; level 2 strong, 1 normal, 0 none
double   g_gs = 0, g_gf = 0, g_h1d = 0; // trend gaps (features)
double   g_vwap = 0;
double   g_ks = 0;                       // Kalman slope / ATR(M1) at the last closed M1 candle
double   g_hurst = -1;                   // Hurst exponent (-1 = not known yet)
int      g_revDir = 0;                   // last CHoCH / reversal pattern ...
datetime g_revUntil = 0;                 // ... keeps trails against it tight until then
datetime g_lastM1 = 0, g_lastH1 = 0, g_lastM5 = 0;
bool     g_pend = false;
datetime g_pauseUntil = 0;
datetime g_spT = 0;                      // last spike and the ATR(M1) before it
double   g_spRef = 0;
bool     g_halted = false;
bool     g_algoOff = false;              // Algo Trading switched off: nothing is sent
string   g_last = "-", g_state = "starting";
string   g_symTag = "";
double   g_round = 0;
long     g_gmtOff = 0;                   // server time - GMT (seconds)
bool     g_nyClose = false;              // tester: server assumed New-York close (NY + 7 h)
bool     g_friRule = true;               // Friday rule: false on symbols that trade on Saturday (24/7 crypto)
string   g_smt = "";                     // correlated symbol for SMT ("" = none)
double   g_lastF = 0, g_lastM = 1;       // last Kelly f and lot multiplier

LevelSet g_L;                            // live zones: slow (H1) and fast (M5)
LevelSet g_F;
LineSet  g_TL;                           // H1 trendlines
LineSet  g_PL;                           // M15 pattern lines
ZoneSet  g_Z;
SigCtx   g_sc;
MqlRates g_m5[], g_m15[], g_h4[], g_d1[];

DP       g_p[];
int      g_n = 0;
int      g_foreign = 0;                  // trades of another DDRecovery chart on this symbol
ulong    g_cTk[];                        // commission cache: position id -> commission per lot
double   g_cVal[];
datetime g_sendCool = 0;                 // after a rejected order
ulong    g_coolTk = 0;                   // after a rejected close of this ticket
datetime g_coolUntil = 0;

//--- news
datetime g_nwT[];                        // high-impact news times (server) and names
string   g_nwN[];
int      g_nwCnt = 0;
datetime g_nwNext = 0;
int      g_nwState = 0;                  // 0 loading, 1 ok, -1 calendar not available, -2 tester
string   g_nwCur[];                      // currencies watched
ulong    g_evId[];                       // event importance cache
int      g_evImp[];
string   g_evNm[];

//--- learning: replay
string   TGN[NT] = {"PB", "BO", "LVL", "SWP", "BRT", "VWAP", "FVG", "OB", "DIV", "VOL",
                    "SRSI", "MACD", "SQZ", "FIB", "BOS", "QM", "TL", "VP", "IFVG", "BRK",
                    "CDL", "CISD", "TRI", "CRT", "TBS", "RSITL", "MAX", "PAT", "FO", "WK",
                    "CP", "3D", "SD", "STR", "ABS", "HTF"};
int      L_state = 0;                    // 0 idle, 1 load history, 2 replay, 3 train, 4 save samples
datetime L_next = 0;
long     L_dayDone = -1;                 // day of the last learning start
bool     L_failMsg = false;
MqlRates rM1[];                          // replayed M1 candles (oldest first) + M1 indicators
double   rE9[], rRsi[], rA1[], rMcd[], rMsg[];
int      rN = 0, L_i = 0;
datetime L_m5 = 0, L_m15 = 0, L_h1 = 0, L_h4 = 0, L_d1 = 0;
bool     L_ok = false;
int      L_dir = 0, L_lvl = 0;
double   L_a5 = 0, L_a15 = 0, L_gs = 0, L_gf = 0, L_h1d = 0;
long     L_day = -1;
double   L_pv = 0, L_v = 0;
datetime L_pause = 0, L_spT = 0;
double   L_spRef = 0;
bool     L_warned = false;
KF       L_kf;
double   L_hurst = -1;
LevelSet r_L;
LevelSet r_F;
LineSet  r_TL;
LineSet  r_PL;
ZoneSet  r_Z;
SigCtx   r_sc;
MqlRates r_m5[], r_m15[], r_h4[], r_d1[];
double   S_x[][NF];                      // replayed signals: features, result, trail result, 5X rule
int      S_y[];
double   S_r[];
int      S_hp[];
int      S_n = 0;
//--- learning: training
int      T_ph = 0, T_ep = 0, T_ntr = 0;
double   T_z[][NF];
double   t_w[NF + 1], t_mu[NF], t_sd[NF];
double   t_base = 0, t_tagR[NT], t_hpR = 0, t_W = 0, t_L = 0;
int      t_tagN[NT], t_hpN = 0;
bool     t_ok = false;
double   t_lift = 0, t_vAll = 0, t_vTop = 0;
int      t_vTopN = 0;
//--- the model in use
bool     g_mOk = false;                  // AI beat the plain win rate on unseen data
double   g_w[NF + 1], g_mu[NF], g_sd[NF];
double   g_base = 0.0;                   // plain win rate of all replayed signals (0 = not learned yet)
int      g_samples = 0;
double   g_tagR[NT];
int      g_tagN[NT];
double   g_hpR = 0;
int      g_hpN = 0;
double   g_W = 0, g_L2 = 0;              // Kelly: average win / loss of the replayed trail (x ATR M5)
double   g_lift = 0, g_vAll = 0, g_vTop = 0;
int      g_vTopN = 0;
long     g_onnx = INVALID_HANDLE;
int      E_h = INVALID_HANDLE, E_i = 0;
//--- live results
ulong    g_fxTk[];                       // open scalp -> its features at entry
double   g_fxV[][NF];
double   g_curX[NF];
bool     g_recX = false;
string   g_sig = "-";

const string OBJ = "DDRS_";

//+------------------------------------------------------------------+
//| Small helpers                                                    |
//+------------------------------------------------------------------+
double Bid(void) { return SymbolInfoDouble(_Symbol, SYMBOL_BID); }
double Ask(void) { return SymbolInfoDouble(_Symbol, SYMBOL_ASK); }

double Buf(const int h, const int sh)
  {
   double b[];
   if(h == INVALID_HANDLE || sh < 0 || CopyBuffer(h, 0, sh, 1, b) != 1) return 0.0;
   if(b[0] == EMPTY_VALUE) return 0.0;
   return b[0];
  }

double Clip(const double v, const double lo, const double hi) { return MathMax(lo, MathMin(hi, v)); }

double Sig(const double z)
  {
   if(z > 35.0)  return 1.0;
   if(z < -35.0) return 0.0;
   return 1.0 / (1.0 + MathExp(-z));
  }

double Sgn(const double v) { return (v > 0.0) ? 1.0 : ((v < 0.0) ? -1.0 : 0.0); }

long DayNum(const datetime t) { return (long)t / 86400; }

int LotDigits(void)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0.0) st = 0.01;
   return (int)MathMax(0.0, MathCeil(-MathLog10(st) - 1e-9));
  }

double FloorLot(const double v)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0.0) st = 0.01;
   return NormalizeDouble(MathFloor(v / st + 1e-9) * st, LotDigits());
  }

double DDPct(void)
  {
   double bal = AccountInfoDouble(ACCOUNT_BALANCE), eq = AccountInfoDouble(ACCOUNT_EQUITY);
   return (bal > 0.0) ? MathMax(0.0, (bal - eq) / bal * 100.0) : 0.0;
  }

string GK(const string tag, const ulong tk) { return "DDR_" + IntegerToString(InpMagic) + "_" + tag + "_" + IntegerToString((long)tk); }
string GS(const string tag)                 { return "DDR_" + IntegerToString(InpMagic) + "_" + tag; }
double GGet(const string k, const double def) { return GlobalVariableCheck(k) ? GlobalVariableGet(k) : def; }
void   GSet(const string k, const double v)   { GlobalVariableSet(k, v); }

double Pool(void)                { return GGet(GS("POOL"), 0.0); }
void   PoolAdd(const double m)   { GSet(GS("POOL"), MathMax(0.0, Pool() + m)); }
void   DayAdd(const string k, const double m) { GSet(GS(k), GGet(GS(k), 0.0) + m); }

// Symbol name usable as a file name.
string SymSafe(void)
  {
   string s = _Symbol;
   int n = StringLen(s);
   for(int i = 0; i < n; i++)
     {
      ushort ch = StringGetCharacter(s, i);
      bool ok = (ch >= '0' && ch <= '9') || (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z');
      if(!ok) StringSetCharacter(s, i, '_');
     }
   return s;
  }

// Index of the last bar of tf (symbol sym) that was already closed at time t (-1 if none).
int ClosedShiftS(const string sym, const ENUM_TIMEFRAMES tf, const datetime t)
  {
   int s = iBarShift(sym, tf, t);
   if(s < 0) return -1;
   datetime o = iTime(sym, tf, s);
   if(o == 0) return -1;
   bool open;
   if(tf == PERIOD_MN1)
     {
      MqlDateTime a, b;
      TimeToStruct(o, a);
      TimeToStruct(t, b);
      open = (a.year == b.year && a.mon == b.mon);
     }
   else open = (o + PeriodSeconds(tf) > t);
   return open ? s + 1 : s;
  }

int ClosedShift(const ENUM_TIMEFRAMES tf, const datetime t) { return ClosedShiftS(_Symbol, tf, t); }

void DelGV(const ulong tk)
  {
   GlobalVariableDel(GK("P", tk));
   GlobalVariableDel(GK("H", tk));
   GlobalVariableDel(GK("A", tk));
  }

void DayCheck(void)
  {
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   double id = t.year * 1000.0 + t.day_of_year;
   if(GGet(GS("DAY"), 0.0) != id)
     {
      GSet(GS("DAY"), id);
      GSet(GS("DB"), 0.0);
      GSet(GS("DR"), 0.0);
      GSet(GS("POOL"), 0.0);                                  // pool is daily: a cut never spends yesterday's profit
     }
   //--- learning again every day (every week in the tester): walk-forward
   long every = MQLInfoInteger(MQL_TESTER) ? 7 : 1;
   if(L_state == 0 && L_dayDone >= 0 && DayNum(TimeCurrent()) - L_dayDone >= every)
     {
      L_state = 1;
      L_next  = TimeCurrent() + 60;
     }
  }

void CleanupGV(void)
  {
   string tags[3] = {"P", "H", "A"};
   for(int t = 0; t < 3; t++)
     {
      string pre = "DDR_" + IntegerToString(InpMagic) + "_" + tags[t] + "_";
      for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
        {
         string nm = GlobalVariableName(i);
         if(StringFind(nm, pre) != 0) continue;
         ulong tk = (ulong)StringToInteger(StringSubstr(nm, StringLen(pre)));
         if(!PositionSelectByTicket(tk)) GlobalVariableDel(nm);
        }
     }
  }

bool HasTag(const string tags, const string t) { return (StringFind("+" + tags + "+", "+" + t + "+") >= 0); }
void Tag(string &tags, const string t)
  {
   if(HasTag(tags, t)) return;
   tags = (tags == "") ? t : tags + "+" + t;
  }

// Commission + fee per lot of the opening deal(s), <= 0. Cached per position.
double CommPerLot(const long pid)
  {
   int n = ArraySize(g_cTk);
   for(int i = 0; i < n; i++) if(g_cTk[i] == (ulong)pid) return g_cVal[i];
   double comm = 0.0, vol = 0.0;
   if(HistorySelectByPosition(pid))
     {
      int deals = HistoryDealsTotal();
      for(int d = 0; d < deals; d++)
        {
         ulong dt = HistoryDealGetTicket(d);
         if(dt == 0) continue;
         ENUM_DEAL_ENTRY en = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dt, DEAL_ENTRY);
         if(en != DEAL_ENTRY_IN && en != DEAL_ENTRY_INOUT) continue;
         comm += HistoryDealGetDouble(dt, DEAL_COMMISSION) + HistoryDealGetDouble(dt, DEAL_FEE);
         vol  += HistoryDealGetDouble(dt, DEAL_VOLUME);
        }
     }
   if(vol <= 0.0) return 0.0;                                 // history not there yet: try again later
   double cpl = MathMin(0.0, comm / vol);
   if(n >= 400) { ArrayResize(g_cTk, 0); ArrayResize(g_cVal, 0); n = 0; }
   ArrayResize(g_cTk, n + 1);
   ArrayResize(g_cVal, n + 1);
   g_cTk[n]  = (ulong)pid;
   g_cVal[n] = cpl;
   return cpl;
  }

bool Cooling(const ulong tk) { return (tk == g_coolTk && TimeCurrent() < g_coolUntil); }

// Symbols that trade on Saturday (24/7 crypto) have no weekend gap: no Friday rule for them.
void FridayInit(void)
  {
   datetime f = 0, t = 0;
   g_friRule = !(SymbolInfoSessionTrade(_Symbol, SATURDAY, 0, f, t) && t > f);
  }

// Friday from FRI_HOUR (server time) on a symbol that closes for the weekend.
bool FridayWindow(const datetime t)
  {
   if(!g_friRule) return false;
   MqlDateTime d;
   TimeToStruct(t, d);
   return (d.day_of_week == 5 && d.hour >= FRI_HOUR);
  }

//+------------------------------------------------------------------+
//| Maths: Kalman filter, Hurst exponent                             |
//+------------------------------------------------------------------+
void KfReset(KF &k)
  {
   k.l = 0.0; k.s = 0.0;
   k.p00 = 1e6; k.p01 = 0.0; k.p11 = 1e6;
   k.on = false;
  }

// One close into the local-linear-trend filter (measurement noise 1, process noise lambda: scale-free).
void KfStep(KF &k, const double x)
  {
   if(!k.on)
     {
      k.l = x; k.s = 0.0;
      k.p00 = 1e6; k.p01 = 0.0; k.p11 = 1e6;
      k.on = true;
      return;
     }
   double L   = k.l + k.s, S = k.s;
   double q00 = k.p00 + 2.0 * k.p01 + k.p11 + KAL_LAMBDA / 3.0;
   double q01 = k.p01 + k.p11 + KAL_LAMBDA / 2.0;
   double q11 = k.p11 + KAL_LAMBDA;
   double sv  = q00 + 1.0;
   double k0  = q00 / sv, k1 = q01 / sv, e = x - L;
   k.l   = L + k0 * e;
   k.s   = S + k1 * e;
   k.p00 = q00 - k0 * q00;
   k.p01 = q01 - k0 * q01;
   k.p11 = q11 - k1 * q01;
  }

// Hurst exponent of the closes r[end-win+1 .. end] (oldest-first array): slope of log RMS(c[t] - c[t-k]) on log k.
double HurstR(const MqlRates &r[], const int end, const int win)
  {
   int st = end - win + 1;
   if(st < 0 || end >= ArraySize(r)) return -1.0;
   int lags[5] = {4, 8, 16, 32, 64};
   double sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0;
   for(int a = 0; a < 5; a++)
     {
      int    k  = lags[a];
      double ss = 0.0;
      int    cnt = 0;
      for(int t = st + k; t <= end; t++)
        {
         double dd = r[t].close - r[t - k].close;
         ss += dd * dd;
         cnt++;
        }
      if(cnt < 10 || ss <= 0.0) return -1.0;
      double x = MathLog((double)k), y = 0.5 * MathLog(ss / cnt);
      sx += x; sy += y; sxx += x * x; sxy += x * y;
     }
   double den = 5.0 * sxx - sx * sx;
   if(den <= 0.0) return -1.0;
   return (5.0 * sxy - sx * sy) / den;
  }

// Live: Kalman slope over the last closed M1 candles (in ATR(M1) per candle).
void KalmanLive(void)
  {
   MqlRates r[];
   int n = CopyRates(_Symbol, PERIOD_M1, 1, KAL_WARM, r);     // oldest first
   if(n < 200 || g_atr1 <= 0.0) return;
   KF k;
   KfReset(k);
   for(int i = 0; i < n; i++) KfStep(k, r[i].close);
   g_ks = k.s / g_atr1;
  }

void HurstLive(void)
  {
   MqlRates r[];
   int n = CopyRates(_Symbol, PERIOD_M1, 1, HURST_WIN, r);
   if(n < HURST_WIN) return;
   double h = HurstR(r, n - 1, HURST_WIN);
   if(h > 0.0) g_hurst = h;
  }

//+------------------------------------------------------------------+
//| Time (New York) and SMT                                          |
//+------------------------------------------------------------------+
bool UsDst(const long utc)
  {
   MqlDateTime t;
   TimeToStruct((datetime)utc, t);
   if(t.mon < 3 || t.mon > 11) return false;
   if(t.mon > 3 && t.mon < 11) return true;
   int dow1    = (t.day_of_week - (t.day - 1) % 7 + 7) % 7;  // weekday of the 1st of the month
   int firstSu = 1 + (7 - dow1) % 7;
   if(t.mon == 3) return (t.day >= firstSu + 7);               // from the 2nd Sunday of March
   return (t.day < firstSu);                                   // until the 1st Sunday of November
  }

// Minutes since New York midnight for a server time.
int NyMinute(const datetime server)
  {
   long ny;
   if(g_nyClose) ny = (long)server - 7 * 3600;
   else
     {
      long utc = (long)server - g_gmtOff;
      ny = utc - 5 * 3600 + (UsDst(utc) ? 3600 : 0);
     }
   long m   = ny % 86400;
   if(m < 0) m += 86400;
   return (int)(m / 60);
  }

// ICT kill zones (NY time): London 2-5, NY AM 7-10, NY PM 13:30-16.
bool KillZone(const datetime t)
  {
   int m = NyMinute(t);
   return ((m >= 120 && m < 300) || (m >= 420 && m < 600) || (m >= 810 && m < 960));
  }

// ICT macro windows (NY time).
bool MacroTime(const datetime t)
  {
   int m = NyMinute(t);
   int a[8] = {153, 243, 530, 590, 650, 710, 790, 915};
   int b[8] = {180, 270, 550, 610, 670, 730, 820, 945};
   for(int i = 0; i < 8; i++) if(m >= a[i] && m < b[i]) return true;
   return false;
  }

// Correlated symbol for SMT: Gold <-> Silver, BTC <-> ETH (same broker suffix).
void SmtInit(void)
  {
   g_smt = "";
   string s = _Symbol, up = _Symbol;
   StringToUpper(up);
   string cand = "";
   int p = StringFind(up, "XAU");
   if(p >= 0) cand = StringSubstr(s, 0, p) + "XAG" + StringSubstr(s, p + 3);
   else
     {
      p = StringFind(up, "GOLD");
      if(p >= 0) cand = StringSubstr(s, 0, p) + "SILVER" + StringSubstr(s, p + 4);
      else
        {
         p = StringFind(up, "BTC");
         if(p >= 0) cand = StringSubstr(s, 0, p) + "ETH" + StringSubstr(s, p + 3);
         else
           {
            p = StringFind(up, "ETH");
            if(p >= 0) cand = StringSubstr(s, 0, p) + "BTC" + StringSubstr(s, p + 3);
           }
        }
     }
   bool cu = false;
   if(cand != "" && SymbolExist(cand, cu) && SymbolSelect(cand, true)) g_smt = cand;
  }

// SMT on M5 at time t: higher low / lower high of this symbol vs the other one over the last 5 vs the 15 before.
void SmtCalc(const datetime t, const MqlRates &a[], const int na, double &bull, double &bear)
  {
   bull = 0.0; bear = 0.0;
   if(g_smt == "" || na < 20) return;
   int sh = ClosedShiftS(g_smt, PERIOD_M5, t);
   if(sh < 0) return;
   MqlRates b[];
   ArraySetAsSeries(b, true);
   if(CopyRates(g_smt, PERIOD_M5, sh, 20, b) < 20) return;
   double aLr = DBL_MAX, aLp = DBL_MAX, aHr = -DBL_MAX, aHp = -DBL_MAX;
   double bLr = DBL_MAX, bLp = DBL_MAX, bHr = -DBL_MAX, bHp = -DBL_MAX;
   for(int i = 0; i < 20; i++)
     {
      if(i < 5)
        {
         aLr = MathMin(aLr, a[i].low); aHr = MathMax(aHr, a[i].high);
         bLr = MathMin(bLr, b[i].low); bHr = MathMax(bHr, b[i].high);
        }
      else
        {
         aLp = MathMin(aLp, a[i].low); aHp = MathMax(aHp, a[i].high);
         bLp = MathMin(bLp, b[i].low); bHp = MathMax(bHp, b[i].high);
        }
     }
   bool aHL = (aLr > aLp), bHL = (bLr > bLp), aLH = (aHr < aHp), bLH = (bHr < bHp);
   if(aHL && !bHL) bull = 1.0; else if(!aHL && bHL) bull = -1.0;
   if(aLH && !bLH) bear = 1.0; else if(!aLH && bLH) bear = -1.0;
  }

//+------------------------------------------------------------------+
//| News filter (MT5 economic calendar)                              |
//+------------------------------------------------------------------+
void NewsCurrencies(void)
  {
   ArrayResize(g_nwCur, 0);
   string c[3];
   c[0] = "USD";
   c[1] = SymbolInfoString(_Symbol, SYMBOL_CURRENCY_PROFIT);
   c[2] = SymbolInfoString(_Symbol, SYMBOL_CURRENCY_BASE);
   for(int i = 0; i < 3; i++)
     {
      if(StringLen(c[i]) != 3) continue;
      bool dup = false;
      for(int j = 0; j < ArraySize(g_nwCur); j++) if(g_nwCur[j] == c[i]) { dup = true; break; }
      if(dup) continue;
      int n = ArraySize(g_nwCur);
      ArrayResize(g_nwCur, n + 1);
      g_nwCur[n] = c[i];
     }
  }

// Importance of a calendar event (cached); -1 when unknown.
int EventImp(const ulong id, string &nm)
  {
   int n = ArraySize(g_evId);
   for(int i = 0; i < n; i++) if(g_evId[i] == id) { nm = g_evNm[i]; return g_evImp[i]; }
   MqlCalendarEvent ev;
   if(!CalendarEventById(id, ev)) { nm = ""; return -1; }
   if(n >= 3000) { ArrayResize(g_evId, 0); ArrayResize(g_evImp, 0); ArrayResize(g_evNm, 0); n = 0; }
   ArrayResize(g_evId, n + 1);
   ArrayResize(g_evImp, n + 1);
   ArrayResize(g_evNm, n + 1);
   g_evId[n]  = id;
   g_evImp[n] = (int)ev.importance;
   g_evNm[n]  = ev.name;
   nm = ev.name;
   return g_evImp[n];
  }

// Reloads the high-impact news of the next 24 hours (every 5 min).
void NewsRefresh(void)
  {
   if(MQLInfoInteger(MQL_TESTER)) { g_nwState = -2; return; }
   datetime now = TimeTradeServer();
   if(now < g_nwNext) return;
   g_nwNext = now + NEWS_REFRESH_SEC;
   datetime tt[];
   string   nn[];
   int  cnt = 0;
   bool any = false;
   for(int c = 0; c < ArraySize(g_nwCur); c++)
     {
      MqlCalendarValue v[];
      ResetLastError();
      int got = (int)CalendarValueHistory(v, now - 2 * 3600, now + 24 * 3600, NULL, g_nwCur[c]);
      int err = GetLastError();
      if(got < 0 || (ArraySize(v) == 0 && err != 0)) continue;
      any = true;
      for(int i = 0; i < ArraySize(v); i++)
        {
         string nm = "";
         if(EventImp(v[i].event_id, nm) != (int)CALENDAR_IMPORTANCE_HIGH) continue;
         ArrayResize(tt, cnt + 1);
         ArrayResize(nn, cnt + 1);
         tt[cnt] = v[i].time;
         nn[cnt] = g_nwCur[c] + " " + StringSubstr(nm, 0, 34);
         cnt++;
        }
     }
   if(!any)
     {
      if(g_nwState != 1) g_nwState = -1;                      // keep the last good list
      g_nwNext = now + 60;
      return;
     }
   ArrayResize(g_nwT, cnt);
   ArrayResize(g_nwN, cnt);
   for(int i = 0; i < cnt; i++) { g_nwT[i] = tt[i]; g_nwN[i] = nn[i]; }
   g_nwCnt   = cnt;
   g_nwState = 1;
  }

// 1 = a high-impact news is due within NEWS_BEFORE_MIN, 2 = it came out less than NEWS_AFTER_MIN ago, 0 = none.
int NewsPhase(string &what)
  {
   what = "";
   if(g_nwState != 1) return 0;
   datetime now = TimeTradeServer();
   for(int i = 0; i < g_nwCnt; i++)
     {
      if(now >= g_nwT[i] - NEWS_BEFORE_MIN * 60 && now < g_nwT[i])
        {
         what = g_nwN[i] + " " + TimeToString(g_nwT[i], TIME_MINUTES);
         return 1;
        }
      if(now >= g_nwT[i] && now < g_nwT[i] + NEWS_AFTER_MIN * 60)
        {
         what = g_nwN[i] + " " + TimeToString(g_nwT[i], TIME_MINUTES);
         return 2;
        }
     }
   return 0;
  }

string NewsLine(void)
  {
   if(g_nwState == -2) return "News     : off in the Strategy Tester";
   if(g_nwState == 0)  return "News     : loading calendar ...";
   if(g_nwState == -1) return "News     : calendar not available - no news filter";
   string w = "";
   int ph = NewsPhase(w);
   if(ph == 1) return "News     : PAUSE - due " + w + " (winners booked)";
   if(ph == 2) return "News     : PAUSE - after " + w;
   datetime now = TimeTradeServer(), best = 0;
   string   bn  = "";
   for(int i = 0; i < g_nwCnt; i++)
      if(g_nwT[i] > now && (best == 0 || g_nwT[i] < best)) { best = g_nwT[i]; bn = g_nwN[i]; }
   if(best == 0) return "News     : no high-impact news in the next 24h";
   int mins = (int)((best - now) / 60);
   return StringFormat("News     : next %s %s (in %dh%02dm)", bn, TimeToString(best, TIME_MINUTES), mins / 60, mins % 60);
  }

//+------------------------------------------------------------------+
//| Live results: every scalp teaches the model                      |
//+------------------------------------------------------------------+
void FxAdd(const ulong tk)
  {
   int n = ArraySize(g_fxTk);
   if(n >= 500) { ArrayResize(g_fxTk, 0); ArrayResize(g_fxV, 0); n = 0; }
   ArrayResize(g_fxTk, n + 1);
   ArrayResize(g_fxV, n + 1);
   g_fxTk[n] = tk;
   for(int k = 0; k < NF; k++) g_fxV[n][k] = g_curX[k];
  }

// y = 1: booked without ever needing a hedge; y = 0: needed a hedge. Counted, and the AI learns it.
void LiveResult(const ulong tk, const int y)
  {
   string key = GS((y > 0) ? "LW" : "LH");
   GSet(key, GGet(key, 0.0) + 1.0);
   int n = ArraySize(g_fxTk);
   for(int i = 0; i < n; i++)
     {
      if(g_fxTk[i] != tk) continue;
      g_fxTk[i] = 0;
      if(!g_mOk) return;
      double xs[NF];
      double zz = g_w[NF];
      for(int k = 0; k < NF; k++) { xs[k] = (g_fxV[i][k] - g_mu[k]) / g_sd[k]; zz += g_w[k] * xs[k]; }
      double e = Sig(zz) - y;
      for(int k = 0; k < NF; k++) g_w[k] -= LR_ONLINE * e * xs[k];
      g_w[NF] -= LR_ONLINE * e;
      return;
     }
  }

//+------------------------------------------------------------------+
//| Orders                                                           |
//+------------------------------------------------------------------+
bool OkRc(void)
  {
   uint rc = trade.ResultRetcode();
   return (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED);
  }

// One market order (vol must be <= volume max). Returns the new position ticket or 0.
// Hedges skip the margin pre-check (a hedge needs less margin; the broker decides).
ulong SendOne(const long magic, const int dir, const double vol, const string cmt, const bool chkMargin)
  {
   if(TimeCurrent() < g_sendCool) return 0;
   double price = (dir > 0) ? Ask() : Bid(), margin = 0.0;
   ENUM_ORDER_TYPE ot = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(chkMargin && (!OrderCalcMargin(ot, _Symbol, vol, price, margin) || margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE)))
     {
      PrintFormat("Not enough free margin for %.2f lots - skipped.", vol);
      return 0;
     }
   trade.SetExpertMagicNumber((ulong)magic);
   bool ok = (dir > 0) ? trade.Buy(vol, _Symbol, 0.0, 0.0, 0.0, cmt) : trade.Sell(vol, _Symbol, 0.0, 0.0, 0.0, cmt);
   if(!ok || !OkRc())
     {
      PrintFormat("%s %.2f failed: %u %s", (dir > 0 ? "Buy" : "Sell"), vol, trade.ResultRetcode(), trade.ResultRetcodeDescription());
      g_sendCool = TimeCurrent() + FAIL_COOL_SEC;
      return 0;
     }
   ulong deal = trade.ResultDeal();           // position ticket from the deal, order ticket as fallback
   if(deal > 0 && HistoryDealSelect(deal))
     {
      long pid = HistoryDealGetInteger(deal, DEAL_POSITION_ID);
      if(pid > 0) return (ulong)pid;
     }
   return trade.ResultOrder();
  }

// Any volume, split into broker-size chunks. True if at least one chunk was filled.
bool SendSplit(const long magic, const int dir, const double lot, const string cmt, const bool chkMargin)
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double rest = FloorLot(lot);
   if(rest < vmin) rest = vmin;
   bool any = false;
   for(int guard = 0; guard < 50 && rest >= vmin - 1e-9; guard++)
     {
      double v = FloorLot((vmax > 0.0) ? MathMin(rest, vmax) : rest);
      if(v < vmin) break;
      ulong tk = SendOne(magic, dir, v, cmt, chkMargin);
      if(tk == 0) break;
      if(g_recX) FxAdd(tk);                                  // scalp: remember its features for the live result
      any = true;
      rest -= v;
     }
   return any;
  }

bool CloseFull(const ulong tk, const string why)
  {
   bool ok = trade.PositionClose(tk, (ulong)SLIPPAGE_PTS);
   if(!ok || !OkRc())
     {
      PrintFormat("Close #%I64u (%s) failed: %u %s", tk, why, trade.ResultRetcode(), trade.ResultRetcodeDescription());
      g_coolTk = tk; g_coolUntil = TimeCurrent() + FAIL_COOL_SEC;
      return false;
     }
   return true;
  }

bool ClosePart(const ulong tk, const double v, const string why)
  {
   bool ok = trade.PositionClosePartial(tk, v, (ulong)SLIPPAGE_PTS);
   if(!ok || !OkRc())
     {
      PrintFormat("Partial close #%I64u %.2f (%s) failed: %u %s", tk, v, why, trade.ResultRetcode(), trade.ResultRetcodeDescription());
      g_coolTk = tk; g_coolUntil = TimeCurrent() + FAIL_COOL_SEC;
      return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
//| Positions snapshot                                               |
//+------------------------------------------------------------------+
void ReadAll(void)
  {
   g_n = 0;
   g_foreign = 0;
   ArrayResize(g_p, PositionsTotal());
   double bid = Bid(), ask = Ask();
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      DP p;
      p.tk     = tk;
      p.mg     = PositionGetInteger(POSITION_MAGIC);
      p.dir    = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      p.vol    = PositionGetDouble(POSITION_VOLUME);
      p.open   = PositionGetDouble(POSITION_PRICE_OPEN);
      p.money  = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      p.dist   = (p.dir > 0) ? bid - p.open : p.open - ask;
      p.tmsc   = PositionGetInteger(POSITION_TIME_MSC);
      p.pid    = PositionGetInteger(POSITION_IDENTIFIER);
      p.parent = 0;
      p.cpar   = 0;
      p.hIdx   = -1;
      string cm = PositionGetString(POSITION_COMMENT);
      if(StringFind(cm, "DDRH") == 0 && StringLen(cm) > 4) p.cpar = (ulong)StringToInteger(StringSubstr(cm, 4));
      if(p.mg == InpMagic)          p.kind = GlobalVariableCheck(GK("H", tk)) ? 2 : 1;
      else if(p.mg == InpMagic + 1) p.kind = 3;
      else if(StringFind(cm, "DDR") == 0) { p.kind = -1; g_foreign++; }   // another DDRecovery chart
      else                          p.kind = 0;
      if(p.kind == 2) p.parent = (ulong)GlobalVariableGet(GK("H", tk));
      if(p.kind > 0) p.money += 2.0 * CommPerLot(p.pid) * p.vol;    // own trades: open + close commission
      g_p[g_n] = p;
      g_n++;
     }
   //--- GV link lost (terminal crash): restore it from the hedge comment while its scalp is open
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].cpar == 0 || GlobalVariableCheck(GK("A", g_p[i].tk))) continue;
      for(int j = 0; j < g_n; j++)
         if(j != i && g_p[j].kind == 1 && g_p[j].tk == g_p[i].cpar)
           {
            g_p[i].kind = 2;
            g_p[i].parent = g_p[i].cpar;
            GSet(GK("H", g_p[i].tk), (double)g_p[i].cpar);
            break;
           }
     }
   //--- link scalp hedges; an orphan hedge becomes a normal scalp (anchored, so the pool can cut it)
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 2) continue;
      int o = -1;
      for(int j = 0; j < g_n; j++) if(g_p[j].kind == 1 && g_p[j].tk == g_p[i].parent) { o = j; break; }
      if(o < 0 || g_p[o].hIdx >= 0)
        {
         GlobalVariableDel(GK("H", g_p[i].tk));
         if(!GlobalVariableCheck(GK("A", g_p[i].tk))) GSet(GK("A", g_p[i].tk), (g_p[i].dir > 0) ? bid : ask);
         g_p[i].kind = 1;
         g_p[i].parent = 0;
         continue;
        }
      g_p[o].hIdx = i;
     }
  }

//+------------------------------------------------------------------+
//| Trend                                                            |
//+------------------------------------------------------------------+
// Trend from closed-bar values (shared by the live EA and the replay).
void TrendCore(const double e9, const double e21, const double e50, const double h1e, const double h1c,
               const double m15e, const double m15c, const double a5, int &dir, int &lvl)
  {
   int m5  = (e9 > e21 && e21 > e50) ? 1 : ((e9 < e21 && e21 < e50) ? -1 : 0);
   int h1  = (h1e <= 0.0 || h1c <= 0.0) ? 0 : ((h1c > h1e) ? 1 : ((h1c < h1e) ? -1 : 0));
   int m15 = (m15e <= 0.0 || m15c <= 0.0) ? 0 : ((m15c > m15e) ? 1 : ((m15c < m15e) ? -1 : 0));
   if(e50 <= 0.0) m5 = 0;
   dir = (m5 != 0 && m5 == h1) ? m5 : 0;
   lvl = 0;
   if(dir != 0)
     {
      lvl = 1;
      if(a5 > 0.0 && MathAbs(e21 - e50) >= STRONG_GAP * a5 && m15 == dir) lvl = 2;
     }
  }

void CalcTrend(void)
  {
   double a1 = Buf(hATR_1, 1), a5 = Buf(hATR_5, 1), a15 = Buf(hATR_15, 1);
   if(a1 > 0.0)  g_atr1  = a1;                                // keep the last good value if a copy fails
   if(a5 > 0.0)  g_atr5  = a5;
   if(a15 > 0.0) g_atr15 = a15;
   double e9 = Buf(hE9_5, 1), e21 = Buf(hE21_5, 1), e50 = Buf(hE50_5, 1);
   double h1e = Buf(hE50_60, 1), h1c = iClose(_Symbol, PERIOD_H1, 1);
   double m15e = Buf(hE50_15, 1), m15c = iClose(_Symbol, PERIOD_M15, 1);
   TrendCore(e9, e21, e50, h1e, h1c, m15e, m15c, g_atr5, g_tDir, g_tLvl);
   g_gs  = (e21 > 0.0 && e50 > 0.0) ? e21 - e50 : 0.0;
   g_gf  = (e9 > 0.0 && e21 > 0.0) ? e9 - e21 : 0.0;
   g_h1d = (h1e > 0.0 && h1c > 0.0) ? h1c - h1e : 0.0;
  }

// Something turned against a trade in direction dir: its trail starts early and is tight.
bool EarlyStart(const int dir)
  {
   if(g_tDir == -dir) return true;                                   // EMA trend turned
   if(g_ks * dir <= -KAL_DIR) return true;                           // Kalman slope against
   if(g_revDir == -dir && TimeCurrent() < g_revUntil) return true;   // CHoCH / reversal pattern against
   return false;
  }

// Trail level for a trade in direction dir: 0 TIGHT, 1 NORMAL, 2 WIDE, 3 SUPER.
int TrailLevel(const int dir)
  {
   if(g_tDir != dir || EarlyStart(dir)) return 0;
   bool hT = (g_hurst >= HURST_HI);
   if(g_tLvl == 2 && hT && g_ks * dir >= KAL_DIR) return 3;
   if(g_tLvl == 2 || hT) return 2;
   return 1;
  }

// Trail distance (no fixed money anywhere).
double TrailDist(const int dir, const double atr, const double peak)
  {
   int lv = TrailLevel(dir);
   if(lv == 3) return MathMax(TRAIL_SUPER * atr, TRAIL_SUPER_PK * peak);
   if(lv == 2) return MathMax(TRAIL_STRONG * atr, TRAIL_STRONG_PK * peak);
   if(lv == 1) return MathMax(TRAIL_NORMAL * atr, TRAIL_NORMAL_PK * peak);
   return TRAIL_TIGHT * atr;
  }

// Updates the peak; true when the trail is hit with the trade still in profit.
bool TrailHit(const DP &p, const double atr)
  {
   if(atr <= 0.0) return false;
   string k = GK("P", p.tk);
   double pk = GGet(k, 0.0);
   if(p.dist > pk) { pk = p.dist; GSet(k, pk); }
   if(pk < (EarlyStart(p.dir) ? TRAIL_START_FLIP : TRAIL_START) * atr) return false;
   if(p.dist <= 0.0 || p.money <= 0.0) return false;
   double lvl = MathMax(pk - TrailDist(p.dir, atr, pk), MathMin(TRAIL_LOCK * atr, 0.5 * pk));
   return (p.dist <= lvl);
  }

string TrailName(const int lv)
  {
   if(lv == 3) return "SUPER";
   if(lv == 2) return "WIDE";
   if(lv == 1) return "NORMAL";
   return "TIGHT";
  }

string TrailMode(void)
  {
   if(g_tDir == 0) return "TIGHT (no trend)";
   return TrailName(TrailLevel(g_tDir));
  }

//+------------------------------------------------------------------+
//| Zone building blocks                                             |
//+------------------------------------------------------------------+
void AddLv(LevelSet &ls, const double p, const int w, const string nm, const int ty = ZT_GEN, const int dr = 0)
  {
   if(p <= 0.0 || ls.n >= LV_MAX) return;
   ls.lv[ls.n].p  = p;
   ls.lv[ls.n].w  = MathMax(1, MathMin(5, w));
   ls.lv[ls.n].ty = ty;
   ls.lv[ls.n].dr = dr;
   ls.lv[ls.n].tc = 0;
   ls.lv[ls.n].nm = nm;
   ls.n++;
  }

void AddLine(LineSet &ln, const long t0, const int tf, const double p0, const double sl, const int w, const int ty, const int dr, const string nm)
  {
   if(p0 <= 0.0 || tf <= 0 || ln.n >= LN_MAX) return;
   ln.l[ln.n].t0 = t0;
   ln.l[ln.n].tf = tf;
   ln.l[ln.n].p0 = p0;
   ln.l[ln.n].sl = sl;
   ln.l[ln.n].w  = MathMax(1, MathMin(5, w));
   ln.l[ln.n].ty = ty;
   ln.l[ln.n].dr = dr;
   ln.l[ln.n].nm = nm;
   ln.n++;
  }

// Line value at time t. The line is built per candle, so a weekend / daily-break gap must not
// stretch it: past one candle length the position inside the current candle is used instead.
double LineAt(const TLine &ln, const datetime t)
  {
   long el = (long)t - ln.t0;
   if(ln.tf > 0 && (el < 0 || el >= ln.tf)) el = (long)t % ln.tf;
   if(el < 0) el = 0;
   return ln.p0 + ln.sl * (double)el;
  }

void AddHLOC(LevelSet &ls, const string tag, const double o, const double h, const double l, const double c, const int w)
  {
   AddLv(ls, h, w, tag + " H", ZT_HL);
   AddLv(ls, l, w, tag + " L", ZT_HL);
   AddLv(ls, o, w, tag + " O", ZT_HL);
   AddLv(ls, c, w, tag + " C", ZT_HL);
  }

// Aggregate cnt closed bars of tf starting at shift 'from' into one candle.
bool Agg(const ENUM_TIMEFRAMES tf, const int from, const int cnt, double &o, double &h, double &l, double &c)
  {
   if(from < 1) return false;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, tf, from, cnt, r) < cnt) return false;
   o = r[cnt - 1].open; c = r[0].close; h = r[0].high; l = r[0].low;
   for(int i = 1; i < cnt; i++) { h = MathMax(h, r[i].high); l = MathMin(l, r[i].low); }
   return true;
  }

// Average true range of a newest-first rates array.
double AtrR(const MqlRates &r[], const int n, const int from, const int per)
  {
   if(per < 1 || n < from + per + 1) return 0.0;
   double s = 0.0;
   for(int i = from; i < from + per; i++)
      s += MathMax(r[i].high, r[i + 1].close) - MathMin(r[i].low, r[i + 1].close);
   return s / per;
  }

void SwPush(SwL &s, const double p, const int i, const int t)
  {
   if(s.n > 0 && s.t[s.n - 1] == t)                              // same side twice: keep the extreme one
     {
      if((t > 0 && p > s.p[s.n - 1]) || (t < 0 && p < s.p[s.n - 1])) { s.p[s.n - 1] = p; s.i[s.n - 1] = i; }
      return;
     }
   if(s.n >= SW_MAX) return;
   s.p[s.n] = p;
   s.i[s.n] = i;
   s.t[s.n] = t;
   s.n++;
  }

// Alternating fractal swings (k candles each side) of a newest-first array, newest first.
void ZigZag(const MqlRates &r[], const int n, const int k, SwL &s)
  {
   s.n = 0;
   for(int i = k; i < n - k && s.n < SW_MAX; i++)
     {
      bool hi = true, lo = true;
      for(int j = 1; j <= k; j++)
        {
         if(!(r[i].high >= r[i - j].high && r[i].high > r[i + j].high)) hi = false;
         if(!(r[i].low <= r[i - j].low && r[i].low < r[i + j].low))     lo = false;
        }
      if(hi) SwPush(s, r[i].high, i, 1);
      if(lo) SwPush(s, r[i].low, i, -1);
     }
  }

// +1 higher highs and higher lows, -1 lower highs and lower lows, 0 mixed.
int StructDir(const SwL &s)
  {
   int h0 = -1, h1 = -1, l0 = -1, l1 = -1;
   for(int q = 0; q < s.n; q++)
     {
      if(s.t[q] > 0) { if(h0 < 0) h0 = q; else if(h1 < 0) h1 = q; }
      else           { if(l0 < 0) l0 = q; else if(l1 < 0) l1 = q; }
      if(h1 >= 0 && l1 >= 0) break;
     }
   if(h1 < 0 || l1 < 0) return 0;
   if(s.p[h0] > s.p[h1] && s.p[l0] > s.p[l1]) return 1;
   if(s.p[h0] < s.p[h1] && s.p[l0] < s.p[l1]) return -1;
   return 0;
  }

// Candles since the first close beyond the latest swing high (dir > 0) / low (dir < 0) older than it (-1 none).
int BosAge(const MqlRates &r[], const int n, const SwL &s, const int dir, const int maxAge)
  {
   for(int j = 0; j <= maxAge && j + 1 < n; j++)
     {
      double lv  = 0.0;
      bool   got = false;
      for(int q = 0; q < s.n; q++) if(s.t[q] == dir && s.i[q] > j + 1) { lv = s.p[q]; got = true; break; }
      if(!got) continue;
      if((dir > 0) ? (r[j].close > lv && r[j + 1].close <= lv) : (r[j].close < lv && r[j + 1].close >= lv)) return j;
     }
   return -1;
  }

// Reversal candles on the last closed candles: +1 bullish, -1 bearish, 0 none.
int RevCandle(const MqlRates &r[], const int n, const double atr)
  {
   if(n < 12 || atr <= 0.0) return 0;
   double kb = r[0].close - r[0].open, pb = r[1].close - r[1].open, ab = r[2].close - r[2].open;
   //--- engulfing with a real body
   if(pb < 0.0 && kb > 0.0 && r[0].close > r[1].open && r[0].open <= r[1].close && kb >= 0.5 * atr)  return 1;
   if(pb > 0.0 && kb < 0.0 && r[0].close < r[1].open && r[0].open >= r[1].close && -kb >= 0.5 * atr) return -1;
   //--- morning / evening star
   if(ab < 0.0 && -ab >= 0.8 * atr && MathAbs(pb) <= 0.3 * (-ab) && kb > 0.0 && r[0].close > (r[2].open + r[2].close) / 2.0) return 1;
   if(ab > 0.0 && ab >= 0.8 * atr && MathAbs(pb) <= 0.3 * ab && kb < 0.0 && r[0].close < (r[2].open + r[2].close) / 2.0)    return -1;
   //--- hammer at a local low / shooting star at a local high
   double rg = r[0].high - r[0].low, bd = MathAbs(kb);
   if(rg >= 0.8 * atr)
     {
      double lw = MathMin(r[0].open, r[0].close) - r[0].low, uw = r[0].high - MathMax(r[0].open, r[0].close);
      bool lowest = true, highest = true;
      for(int j = 1; j <= 10; j++)
        {
         if(r[j].low < r[0].low)   lowest  = false;
         if(r[j].high > r[0].high) highest = false;
        }
      if(lowest && lw >= 2.0 * bd && uw <= bd + 0.1 * rg)  return 1;
      if(highest && uw >= 2.0 * bd && lw <= bd + 0.1 * rg) return -1;
     }
   return 0;
  }

//+------------------------------------------------------------------+
//| Zones: price action / SMC / ICT levels                           |
//+------------------------------------------------------------------+
void AddSessions(LevelSet &ls, const datetime t)
  {
   int sh = ClosedShift(PERIOD_M15, t);
   if(sh < 1) return;
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int n = CopyRates(_Symbol, PERIOD_M15, sh, 220, m);
   if(n < 50) return;
   datetime day = (datetime)((long)t - (long)t % 86400);
   int    ss[3] = {1, 9, 15};
   int    se[3] = {9, 15, 23};
   string sn[3] = {"ASIA", "LONDON", "NY"};
   for(int off = 0; off < 2; off++)
      for(int k = 0; k < 3; k++)
        {
         datetime st = day - off * 86400 + ss[k] * 3600, en = day - off * 86400 + se[k] * 3600;
         if(st > t) continue;
         double hi = -DBL_MAX, lo = DBL_MAX;
         for(int i = 0; i < n; i++)
            if(m[i].time >= st && m[i].time < en) { hi = MathMax(hi, m[i].high); lo = MathMin(lo, m[i].low); }
         if(lo == DBL_MAX) continue;
         string tg = (off == 0 ? "" : "y") + sn[k];
         AddLv(ls, hi, 1, tg + " H");
         AddLv(ls, lo, 1, tg + " L");
        }
  }

void AddSR(LevelSet &ls, const datetime t, const double atr15)
  {
   if(atr15 <= 0.0) return;
   int sh = ClosedShift(PERIOD_M15, t);
   if(sh < 1) return;
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int n = CopyRates(_Symbol, PERIOD_M15, sh, 300, m);
   if(n < 50) return;
   double sw[];
   int ns = 0;
   ArrayResize(sw, 2 * n);
   for(int i = 2; i < n - 2; i++)
     {
      if(m[i].high > m[i-1].high && m[i].high > m[i-2].high && m[i].high >= m[i+1].high && m[i].high >= m[i+2].high) sw[ns++] = m[i].high;
      if(m[i].low < m[i-1].low && m[i].low < m[i-2].low && m[i].low <= m[i+1].low && m[i].low <= m[i+2].low)         sw[ns++] = m[i].low;
     }
   double tol = 0.3 * atr15;
   int added = 0;
   for(int i = 0; i < ns && added < 20; i++)
     {
      int touch = 0;
      for(int j = 0; j < ns; j++) if(j != i && MathAbs(sw[j] - sw[i]) <= tol) touch++;
      if(touch < 1) continue;                                  // 2+ touches = support / resistance
      bool dup = false;
      for(int k = 0; k < ls.n; k++) if(ls.lv[k].nm == "SR" && MathAbs(ls.lv[k].p - sw[i]) <= tol) { dup = true; break; }
      if(dup) continue;
      AddLv(ls, sw[i], 2, "SR");
      added++;
     }
  }

// H1 / H4 swing support / resistance: 2+ reactions; highs and lows at one price = S/R flip (stronger).
void AddSwingSR(LevelSet &ls, const SwL &s, const double atr, const int w, const string nm)
  {
   if(atr <= 0.0) return;
   double tol = 0.25 * atr;
   bool used[SW_MAX];
   for(int q = 0; q < SW_MAX; q++) used[q] = false;
   int added = 0;
   for(int a = 0; a < s.n && added < 12; a++)
     {
      if(used[a]) continue;
      double sum = s.p[a];
      int    cnt = 1;
      bool   hi  = (s.t[a] > 0), lo = (s.t[a] < 0);
      for(int b = a + 1; b < s.n; b++)
        {
         if(used[b] || MathAbs(s.p[b] - s.p[a]) > tol) continue;
         used[b] = true;
         sum += s.p[b];
         cnt++;
         if(s.t[b] > 0) hi = true; else lo = true;
        }
      if(cnt < 2) continue;
      bool flip = (hi && lo);
      AddLv(ls, sum / cnt, w + (flip ? 1 : 0) + ((cnt >= 4) ? 1 : 0), nm + (flip ? " FLIP" : " SR"), ZT_GEN, 0);
      added++;
     }
  }

// Range top / bottom: the last 'bars' candles stayed inside 3.5 ATR.
void AddRange(LevelSet &ls, const MqlRates &r[], const int n, const double atr, const int bars, const string nm, const int w)
  {
   if(atr <= 0.0 || n < bars) return;
   double hi = -DBL_MAX, lo = DBL_MAX;
   for(int i = 0; i < bars; i++) { hi = MathMax(hi, r[i].high); lo = MathMin(lo, r[i].low); }
   if(hi - lo > 3.5 * atr) return;
   AddLv(ls, hi, w, nm + " RNG H");
   AddLv(ls, lo, w, nm + " RNG L");
  }

// Fibonacci retracement of a leg: dir +1 = up leg (levels below the high, for buys), -1 = down leg (for sells).
void FibLevels(LevelSet &ls, const double hi, const double lo, const int dir, const int wAdd, const string nm)
  {
   if(hi <= lo) return;
   double rr[6] = {0.382, 0.5, 0.618, 0.705, 0.786, 0.886};
   int    ww[6] = {1, 2, 3, 4, 4, 4};                         // 38.2 low, 61.8 good, 70.5-88.6 very good
   for(int j = 0; j < 6; j++)
     {
      double p = (dir > 0) ? hi - rr[j] * (hi - lo) : lo + rr[j] * (hi - lo);
      AddLv(ls, p, ww[j] + wAdd, nm + " " + DoubleToString(rr[j] * 100.0, 1), (j < 2) ? ZT_FIBL : ZT_FIB, dir);
     }
  }

// Fibonacci of the latest leg of at least 2 ATR, each direction.
void AddFibLeg(LevelSet &ls, const SwL &s, const double atr, const int wAdd, const string nm)
  {
   if(atr <= 0.0) return;
   for(int dir = 1; dir >= -1; dir -= 2)
     {
      int lim = MathMin(s.n - 1, 6);
      for(int q = 0; q < lim; q++)
        {
         if(s.t[q] != dir || s.t[q + 1] != -dir) continue;
         double a = s.p[q], b = s.p[q + 1];                   // leg end (newer) and start (older)
         if(dir * (a - b) < 2.0 * atr) continue;               // too small: try an older leg
         if(q > 0 && dir * (s.p[q - 1] - b) < 0.0) break;      // price went back past the start: leg is dead
         FibLevels(ls, MathMax(a, b), MathMin(a, b), dir, wAdd, nm);
         break;
        }
     }
  }

// Unbroken order blocks: the last opposite candle before a displacement. The origin of the leg ("A") weighs more.
void AddOBs(LevelSet &ls, const MqlRates &r[], const int n, const double atr, const string nm, const int wA, const int wB)
  {
   if(atr <= 0.0) return;
   int got[2] = {0, 0};
   for(int i = 2; i < n - 6 && (got[0] < 2 || got[1] < 2); i++)
     {
      for(int dir = 1; dir >= -1; dir -= 2)
        {
         int g = (dir > 0) ? 0 : 1;
         if(got[g] >= 2) continue;
         bool isOb = (dir > 0) ? (r[i].close < r[i].open && r[i-1].close - r[i-1].open >= 1.2 * atr && r[i-1].close > r[i].high)
                               : (r[i].close > r[i].open && r[i-1].open - r[i-1].close >= 1.2 * atr && r[i-1].close < r[i].low);
         if(!isOb) continue;
         bool broken = false;
         for(int j = i - 2; j >= 0; j--) if((dir > 0) ? (r[j].close < r[i].low) : (r[j].close > r[i].high)) { broken = true; break; }
         if(broken) continue;
         bool origin = true;
         for(int j = i + 1; j <= i + 5; j++) if((dir > 0) ? (r[j].low < r[i].low) : (r[j].high > r[i].high)) { origin = false; break; }
         string tg = nm + (origin ? " OB-A" : " OB") + ((dir > 0) ? "+" : "-");
         int    w  = origin ? wA : wB;
         AddLv(ls, (dir > 0) ? r[i].high : r[i].low, w, tg, ZT_OB, dir);
         AddLv(ls, (r[i].high + r[i].low) / 2.0, w, tg + " 50", ZT_OB, dir);
         got[g]++;
        }
     }
  }

// Supply / demand bases: 1-3 small candles between a leg in and an impulsive leg out (RBR / DBR / DBD / RBD).
void AddSD(LevelSet &ls, const MqlRates &r[], const int n, const double atr, const string nm, const int wAdd)
  {
   if(atr <= 0.0) return;
   int got[2] = {0, 0};
   for(int i = 1; i < n - 4 && (got[0] < 2 || got[1] < 2); i++)
     {
      double outB = r[i - 1].close - r[i - 1].open;            // leg out (newer)
      if(MathAbs(outB) < 1.2 * atr) continue;
      int dir = (outB > 0.0) ? 1 : -1;
      int g   = (dir > 0) ? 0 : 1;
      if(got[g] >= 2) continue;
      int    nb = 0;
      double bh = -DBL_MAX, bl = DBL_MAX, bt = -DBL_MAX, bb = DBL_MAX;
      for(int j = i; j < i + 3 && j < n - 1; j++)
        {
         double rg = r[j].high - r[j].low, bd = MathAbs(r[j].close - r[j].open);
         if(rg > 0.8 * atr && bd > 0.5 * rg) break;           // not a base candle
         nb++;
         bh = MathMax(bh, r[j].high); bl = MathMin(bl, r[j].low);
         bt = MathMax(bt, MathMax(r[j].open, r[j].close)); bb = MathMin(bb, MathMin(r[j].open, r[j].close));
        }
      if(nb == 0 || i + nb >= n) continue;
      double inB = r[i + nb].close - r[i + nb].open;          // leg in (older)
      if(MathAbs(inB) < 0.6 * atr) continue;
      string ty = (inB > 0.0) ? "R" : "D";
      ty += "B";
      ty += (dir > 0) ? "R" : "D";
      double prox = (dir > 0) ? bt : bb, dist = (dir > 0) ? bl : bh;
      bool   broken = false;
      int    tests  = 0;
      for(int j = i - 2; j >= 0; j--)
        {
         if((dir > 0) ? (r[j].close < dist) : (r[j].close > dist)) { broken = true; break; }
         if((dir > 0) ? (r[j].low <= prox) : (r[j].high >= prox)) tests++;
        }
      if(broken) continue;
      int w = 2 + wAdd + ((tests == 0) ? 1 : 0);              // fresh zone weighs more
      AddLv(ls, prox, w, nm + " " + ty, ZT_SD, dir);
      AddLv(ls, dist, w, nm + " " + ty + " far", ZT_SD, dir);
      got[g]++;
     }
  }

// Breakers: an order block that price closed through and held -> flips side (edge + 50%).
void AddBreakers(LevelSet &ls, const MqlRates &r[], const int n, const double atr, const int w, const string nm)
  {
   if(atr <= 0.0) return;
   int got[2] = {0, 0};
   for(int i = 2; i < n - 1 && (got[0] < 1 || got[1] < 1); i++)
     {
      //--- bullish breaker: up candle before a displacement down, later closed above its high
      if(got[0] < 1 && r[i].close > r[i].open && r[i-1].open - r[i-1].close >= 1.2 * atr && r[i-1].close < r[i].low)
        {
         int br = -1;
         for(int j = i - 2; j >= 0; j--) if(r[j].close > r[i].high) { br = j; break; }
         if(br >= 0)
           {
            bool held = true;
            for(int j = br - 1; j >= 0; j--) if(r[j].close < r[i].low) { held = false; break; }
            if(held)
              {
               AddLv(ls, r[i].high, w, nm + " BRK+", ZT_BRK, 1);
               AddLv(ls, (r[i].high + r[i].low) / 2.0, w, nm + " BRK+ 50", ZT_BRK, 1);
               got[0]++;
              }
           }
        }
      //--- bearish breaker: down candle before a displacement up, later closed below its low
      if(got[1] < 1 && r[i].close < r[i].open && r[i-1].close - r[i-1].open >= 1.2 * atr && r[i-1].close > r[i].high)
        {
         int br = -1;
         for(int j = i - 2; j >= 0; j--) if(r[j].close < r[i].low) { br = j; break; }
         if(br >= 0)
           {
            bool held = true;
            for(int j = br - 1; j >= 0; j--) if(r[j].close > r[i].high) { held = false; break; }
            if(held)
              {
               AddLv(ls, r[i].low, w, nm + " BRK-", ZT_BRK, -1);
               AddLv(ls, (r[i].high + r[i].low) / 2.0, w, nm + " BRK- 50", ZT_BRK, -1);
               got[1]++;
              }
           }
        }
     }
  }

// Inverse FVG: a gap that price closed through flips side.
void AddIFVG(LevelSet &ls, const MqlRates &r[], const int n, const int w, const string nm)
  {
   int got[2] = {0, 0};
   for(int i = 1; i < n - 1 && i < 80 && (got[0] < 1 || got[1] < 1); i++)
     {
      //--- bearish gap closed above -> support
      double top = r[i + 1].low, bot = r[i - 1].high;
      if(got[0] < 1 && top > bot)
        {
         int br = -1;
         for(int j = i - 2; j >= 0; j--) if(r[j].close > top) { br = j; break; }
         if(br >= 0)
           {
            bool held = true;
            for(int j = br - 1; j >= 0; j--) if(r[j].close < bot) { held = false; break; }
            if(held) { AddLv(ls, top, w, nm + " IFVG+", ZT_IFVG, 1); got[0]++; }
           }
        }
      //--- bullish gap closed below -> resistance
      double top2 = r[i - 1].low, bot2 = r[i + 1].high;
      if(got[1] < 1 && top2 > bot2)
        {
         int br = -1;
         for(int j = i - 2; j >= 0; j--) if(r[j].close < bot2) { br = j; break; }
         if(br >= 0)
           {
            bool held = true;
            for(int j = br - 1; j >= 0; j--) if(r[j].close > top2) { held = false; break; }
            if(held) { AddLv(ls, bot2, w, nm + " IFVG-", ZT_IFVG, -1); got[1]++; }
           }
        }
     }
  }

// Unfilled FVGs (internal range liquidity): near edge + 50%.
void AddFVGZ(LevelSet &ls, const MqlRates &r[], const int n, const int w, const string nm)
  {
   int got[2] = {0, 0};
   for(int i = 1; i < n - 1 && i < 60 && (got[0] < 2 || got[1] < 2); i++)
     {
      double lo = r[i + 1].high, hi = r[i - 1].low;            // bullish gap
      if(got[0] < 2 && hi > lo)
        {
         bool filled = false;
         for(int j = i - 2; j >= 0; j--) if(r[j].low <= lo) { filled = true; break; }
         if(!filled)
           {
            AddLv(ls, hi, w, nm + " FVG+", ZT_FVGZ, 1);
            AddLv(ls, (hi + lo) / 2.0, w, nm + " FVG+ 50", ZT_FVGZ, 1);
            got[0]++;
           }
        }
      double hi2 = r[i + 1].low, lo2 = r[i - 1].high;          // bearish gap
      if(got[1] < 2 && hi2 > lo2)
        {
         bool filled = false;
         for(int j = i - 2; j >= 0; j--) if(r[j].high >= hi2) { filled = true; break; }
         if(!filled)
           {
            AddLv(ls, lo2, w, nm + " FVG-", ZT_FVGZ, -1);
            AddLv(ls, (hi2 + lo2) / 2.0, w, nm + " FVG- 50", ZT_FVGZ, -1);
            got[1]++;
           }
        }
     }
  }

// Quasimodo: L1 H1 LL HH (bullish) -> QML = L1, MPL = the lower low. Also one swing later (late retest).
void AddQM(LevelSet &ls, const SwL &s, const int w, const string nm)
  {
   for(int q = 0; q <= 1 && q + 3 < s.n; q++)
     {
      if(s.t[q] > 0)
        {
         if(s.p[q] > s.p[q + 2] && s.p[q + 1] < s.p[q + 3])   // HH at q, LL at q+1, H1 at q+2, L1 at q+3
           {
            AddLv(ls, s.p[q + 3], w, nm + " QML+", ZT_QM, 1);
            AddLv(ls, s.p[q + 1], w - 1, nm + " MPL+", ZT_QM, 1);
           }
        }
      else
        {
         if(s.p[q] < s.p[q + 2] && s.p[q + 1] > s.p[q + 3])   // LL at q, HH at q+1, L1 at q+2, H1 at q+3
           {
            AddLv(ls, s.p[q + 3], w, nm + " QML-", ZT_QM, -1);
            AddLv(ls, s.p[q + 1], w - 1, nm + " MPL-", ZT_QM, -1);
           }
        }
     }
  }

// Equal highs / lows = resting liquidity.
void AddEQ(LevelSet &ls, const SwL &s, const double atr, const int w, const string nm)
  {
   if(atr <= 0.0) return;
   int lim = MathMin(s.n, 12), got = 0;
   for(int a = 0; a < lim && got < 4; a++)
      for(int b = a + 1; b < lim; b++)
        {
         if(s.t[a] != s.t[b] || MathAbs(s.p[a] - s.p[b]) > 0.1 * atr) continue;
         double lv = (s.t[a] > 0) ? MathMax(s.p[a], s.p[b]) : MathMin(s.p[a], s.p[b]);
         AddLv(ls, lv, w, nm + ((s.t[a] > 0) ? " EQH" : " EQL"), ZT_LIQ, 0);
         got++;
         break;
        }
  }

// Candle range theory: previous candle high / low (sweep levels) and 50%.
void AddCRT(LevelSet &ls, const MqlRates &c, const int w, const string nm)
  {
   AddLv(ls, c.high, w, nm + " H", ZT_CRT, 0);
   AddLv(ls, c.low, w, nm + " L", ZT_CRT, 0);
   AddLv(ls, (c.high + c.low) / 2.0, MathMax(1, w - 1), nm + " 50", ZT_GEN, 0);
  }

// Broken structure: the newest swing high (buys) / low (sells) that price closed beyond and held (old resistance = support).
void AddStr(LevelSet &ls, const MqlRates &r[], const int n, const SwL &s, const int w, const string nm)
  {
   for(int dir = 1; dir >= -1; dir -= 2)
      for(int q = 0; q < s.n && q < 10; q++)
        {
         if(s.t[q] != dir || s.i[q] >= n) continue;
         int br = -1;
         for(int j = s.i[q] - 1; j >= 0; j--) if((dir > 0) ? (r[j].close > s.p[q]) : (r[j].close < s.p[q])) { br = j; break; }
         if(br < 0) continue;                                    // not broken yet: an older one may be
         bool held = true;
         for(int j = br - 1; j >= 0; j--) if((dir > 0) ? (r[j].close < s.p[q]) : (r[j].close > s.p[q])) { held = false; break; }
         if(!held) continue;
         AddLv(ls, s.p[q], w, nm + ((dir > 0) ? "+" : "-"), ZT_STR, dir);
         break;                                                  // newest broken + held swing only
        }
  }

// Trendlines through the last two rising lows / falling highs (touch + no close through).
// A line broken in the last 12 candles flips side (retest of the broken trendline).
void AddTL(LineSet &tl, const MqlRates &r[], const int n, const SwL &s, const double atr, const int tfSec, const string nm, const int w)
  {
   if(atr <= 0.0 || n < 10 || tfSec <= 0) return;
   long t0 = (long)r[0].time + tfSec;                         // open of the forming candle
   for(int dir = 1; dir >= -1; dir -= 2)                       // +1 support through lows, -1 resistance through highs
     {
      int a = -1, b = -1;
      for(int q = 0; q < s.n; q++)
        {
         if(s.t[q] != -dir) continue;
         if(a < 0) a = q;
         else { b = q; break; }
        }
      if(a < 0 || b < 0) continue;
      double pa = s.p[a], pb = s.p[b];
      int    ia = s.i[a], ib = s.i[b];
      if(ib <= ia || ib >= n || ((dir > 0) ? (pa <= pb) : (pa >= pb))) continue;
      double slb = (pa - pb) / (double)(ib - ia);              // per candle toward the newer side
      int    brk = -1, touch = 0;
      bool   inz = false;
      for(int j = ib; j >= 0; j--)
        {
         double lv = pb + slb * (ib - j);
         if((dir > 0) ? (r[j].close < lv - 0.1 * atr) : (r[j].close > lv + 0.1 * atr)) { brk = j; break; }
         bool t = (dir > 0) ? (r[j].low <= lv + 0.15 * atr) : (r[j].high >= lv - 0.15 * atr);
         if(t && !inz) touch++;
         inz = t;
        }
      if(touch < 2) continue;
      double v0 = pb + slb * (ib + 1);
      if(brk < 0)       AddLine(tl, t0, tfSec, v0, slb / tfSec, w + ((touch >= 3) ? 1 : 0), ZT_TL, dir, nm + ((dir > 0) ? " TL+" : " TL-"));
      else if(brk <= 12) AddLine(tl, t0, tfSec, v0, slb / tfSec, w, ZT_TL, -dir, nm + " TL broken");
     }
  }

// Chart patterns on alternating swings: double top / bottom, (inverse) head & shoulders, rectangle,
// ascending / descending triangle, symmetrical triangle / pennant, wedges, flags / channels.
void AddPatterns(LevelSet &fs, LineSet &pl, const MqlRates &r[], const int n, const SwL &s, const double atr, const int tfSec)
  {
   if(atr <= 0.0 || s.n < 5 || n < 10 || tfSec <= 0) return;
   long t0 = (long)r[0].time + tfSec;
   //--- double bottom / top -> neckline
   for(int a = 0; a <= 1 && a + 2 < s.n; a++)
     {
      if(MathAbs(s.p[a] - s.p[a + 2]) > 0.3 * atr) continue;
      if(s.t[a] < 0 && s.p[a + 1] - MathMax(s.p[a], s.p[a + 2]) >= atr) AddLv(fs, s.p[a + 1], 3, "PAT W", ZT_PAT, 1);
      if(s.t[a] > 0 && MathMin(s.p[a], s.p[a + 2]) - s.p[a + 1] >= atr) AddLv(fs, s.p[a + 1], 3, "PAT M", ZT_PAT, -1);
     }
   //--- (inverse) head & shoulders -> neckline
   for(int a = 0; a <= 1 && a + 4 < s.n; a++)
     {
      double sh1 = s.p[a], hd = s.p[a + 2], sh2 = s.p[a + 4];
      if(MathAbs(sh1 - sh2) > atr) continue;
      if(s.t[a] < 0 && hd < sh1 - 0.3 * atr && hd < sh2 - 0.3 * atr) AddLv(fs, MathMax(s.p[a + 1], s.p[a + 3]), 3, "PAT IHS", ZT_PAT, 1);
      if(s.t[a] > 0 && hd > sh1 + 0.3 * atr && hd > sh2 + 0.3 * atr) AddLv(fs, MathMin(s.p[a + 1], s.p[a + 3]), 3, "PAT HS", ZT_PAT, -1);
     }
   //--- lines through the last two highs and the last two lows
   int h0 = -1, h1 = -1, l0 = -1, l1 = -1;
   for(int q = 0; q < s.n && q < 8; q++)
     {
      if(s.t[q] > 0) { if(h0 < 0) h0 = q; else if(h1 < 0) h1 = q; }
      else           { if(l0 < 0) l0 = q; else if(l1 < 0) l1 = q; }
     }
   if(h0 < 0 || h1 < 0 || l0 < 0 || l1 < 0) return;
   double ph0 = s.p[h0], ph1 = s.p[h1], pl0 = s.p[l0], pl1 = s.p[l1];
   int    ih0 = s.i[h0], ih1 = s.i[h1], il0 = s.i[l0], il1 = s.i[l1];
   if(ih1 <= ih0 || il1 <= il0) return;
   double sH = (ph0 - ph1) / (double)(ih1 - ih0), sL = (pl0 - pl1) / (double)(il1 - il0);   // per candle
   double dH = ph0 - ph1, dL = pl0 - pl1, f = 0.25 * atr;
   bool   flatH = (MathAbs(dH) <= f), flatL = (MathAbs(dL) <= f);
   double vH = ph1 + sH * (ih1 + 1), vL = pl1 + sL * (il1 + 1);   // lines at the forming candle
   if(flatH && flatL && MathMax(ph0, ph1) - MathMin(pl0, pl1) >= 1.5 * atr)
     {
      AddLv(fs, MathMax(ph0, ph1), 3, "PAT RECT H", ZT_PAT, 1);
      AddLv(fs, MathMin(pl0, pl1), 3, "PAT RECT L", ZT_PAT, -1);
     }
   else if(flatH && dL > f) AddLv(fs, MathMax(ph0, ph1), 3, "TRI ASC", ZT_TRI, 1);
   else if(flatL && dH < -f) AddLv(fs, MathMin(pl0, pl1), 3, "TRI DESC", ZT_TRI, -1);
   else if(dH < -f && dL > f)                                   // symmetrical triangle / pennant
     {
      AddLine(pl, t0, tfSec, vH, sH / tfSec, 3, ZT_PAT, 1, "PAT SYM H");
      AddLine(pl, t0, tfSec, vL, sL / tfSec, 3, ZT_PAT, -1, "PAT SYM L");
     }
   else if(dH < -f && dL < -f)                                  // falling: wedge (converging) or bull flag / channel
      AddLine(pl, t0, tfSec, vH, sH / tfSec, (sH < sL) ? 3 : 2, ZT_PAT, 1, (sH < sL) ? "PAT FWEDGE" : "PAT FLAG+");
   else if(dH > f && dL > f)                                    // rising: wedge (converging) or bear flag / channel
      AddLine(pl, t0, tfSec, vL, sL / tfSec, (sL > sH) ? 3 : 2, ZT_PAT, -1, (sL > sH) ? "PAT RWEDGE" : "PAT FLAG-");
  }

// Volume profile (tick volume) of [from, to): POC (+ HVN).
void VPOne(LevelSet &ls, const MqlRates &m[], const int n, const long from, const long to, const string nm, const int w, const bool hvn)
  {
   double hi = -DBL_MAX, lo = DBL_MAX;
   int    cnt = 0;
   for(int i = 0; i < n; i++)
     {
      long tt = (long)m[i].time;
      if(tt < from || tt >= to) continue;
      hi = MathMax(hi, m[i].high);
      lo = MathMin(lo, m[i].low);
      cnt++;
     }
   if(cnt < 8 || hi <= lo) return;
   double v[48];
   ArrayInitialize(v, 0.0);
   double bw = (hi - lo) / 48.0;
   for(int i = 0; i < n; i++)
     {
      long tt = (long)m[i].time;
      if(tt < from || tt >= to) continue;
      int b0 = (int)MathFloor((m[i].low - lo) / bw), b1 = (int)MathFloor((m[i].high - lo) / bw);
      b0 = MathMax(0, MathMin(47, b0));
      b1 = MathMax(0, MathMin(47, b1));
      double per = (double)m[i].tick_volume / (double)(b1 - b0 + 1);
      for(int b = b0; b <= b1; b++) v[b] += per;
     }
   int    pk = 0;
   double mean = 0.0;
   for(int b = 0; b < 48; b++) { mean += v[b]; if(v[b] > v[pk]) pk = b; }
   mean /= 48.0;
   AddLv(ls, lo + (pk + 0.5) * bw, w, nm, ZT_VP, 0);
   if(!hvn) return;
   int added = 0;
   for(int b = 1; b < 47 && added < 3; b++)
     {
      if(MathAbs(b - pk) <= 2 || v[b] < 1.3 * mean || v[b] < v[b - 1] || v[b] < v[b + 1]) continue;
      AddLv(ls, lo + (b + 0.5) * bw, MathMax(1, w - 1), nm + " HVN", ZT_VP, 0);
      added++;
     }
  }

// Previous day POC, this week POC + HVN (M15 tick volume).
void AddVP(LevelSet &ls, const datetime t)
  {
   int sh = ClosedShift(PERIOD_M15, t);
   if(sh < 1) return;
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int n = CopyRates(_Symbol, PERIOD_M15, sh, 700, m);
   if(n < 50) return;
   long day = (long)t - (long)t % 86400;
   MqlDateTime dt;
   TimeToStruct(t, dt);
   long wk = day - (long)((dt.day_of_week + 6) % 7) * 86400;  // Monday 00:00 server
   VPOne(ls, m, n, day - 86400, day, "PD POC", 3, false);
   VPOne(ls, m, n, wk, (long)t, "W POC", 3, true);
  }

// How many separate times price visited every level (newest-first candles).
void TouchCounts(LevelSet &ls, const MqlRates &r[], const int n, const double atr)
  {
   if(atr <= 0.0) return;
   double tol = 0.2 * atr;
   int    lim = MathMin(n, 240);
   for(int k = 0; k < ls.n; k++)
     {
      double L = ls.lv[k].p;
      int    c = 0;
      bool   inz = false;
      for(int j = lim - 1; j >= 0; j--)
        {
         bool t = (r[j].high >= L - tol && r[j].low <= L + tol);
         if(t && !inz) c++;
         inz = t;
        }
      ls.lv[k].tc = c;
     }
  }

//+------------------------------------------------------------------+
//| Slow zones (every H1 bar) - as they were at time t               |
//+------------------------------------------------------------------+
bool BuildLevels(LevelSet &ls, LineSet &tl, const datetime t, const double atr15)
  {
   ls.n = 0;
   tl.n = 0;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int s4 = ClosedShift(PERIOD_H4, t);
   int n  = (s4 >= 1) ? CopyRates(_Symbol, PERIOD_H4, s4, 5, r) : 0;
   for(int i = 0; i < n; i++) AddHLOC(ls, "H4-" + IntegerToString(i + 1), r[i].open, r[i].high, r[i].low, r[i].close, 1);
   double o, h, l, c;
   int sd = ClosedShift(PERIOD_D1, t), sw = ClosedShift(PERIOD_W1, t), sm = ClosedShift(PERIOD_MN1, t);
   if(Agg(PERIOD_D1, sd, 1, o, h, l, c))   AddHLOC(ls, "D", o, h, l, c, 2);
   if(Agg(PERIOD_D1, sd, 3, o, h, l, c))   AddHLOC(ls, "3D", o, h, l, c, 2);
   if(Agg(PERIOD_W1, sw, 1, o, h, l, c))   AddHLOC(ls, "W", o, h, l, c, 3);
   if(Agg(PERIOD_MN1, sm, 1, o, h, l, c))  AddHLOC(ls, "1M", o, h, l, c, 3);
   if(Agg(PERIOD_MN1, sm, 3, o, h, l, c))
     {
      AddHLOC(ls, "3M", o, h, l, c, 4);
      FibLevels(ls, h, l, 1, 1, "FIB 3M");                     // 3-month range Fibonacci, both ways
      FibLevels(ls, h, l, -1, 1, "FIB 3M");
     }
   if(Agg(PERIOD_MN1, sm, 6, o, h, l, c))  AddHLOC(ls, "6M", o, h, l, c, 4);
   if(Agg(PERIOD_MN1, sm, 12, o, h, l, c)) AddHLOC(ls, "Y", o, h, l, c, 5);
   AddSessions(ls, t);
   AddSR(ls, t, atr15);
   //--- H1 / H4 / D1 structure
   MqlRates h1[], h4[], d1[];
   ArraySetAsSeries(h1, true);
   ArraySetAsSeries(h4, true);
   ArraySetAsSeries(d1, true);
   int s1 = ClosedShift(PERIOD_H1, t);
   int n1 = (s1 >= 1) ? CopyRates(_Symbol, PERIOD_H1, s1, 300, h1) : 0;
   int n4 = (s4 >= 1) ? CopyRates(_Symbol, PERIOD_H4, s4, 200, h4) : 0;
   int nd = (sd >= 1) ? CopyRates(_Symbol, PERIOD_D1, sd, 2, d1) : 0;
   double a1h = (n1 > 20) ? AtrR(h1, n1, 0, 14) : 0.0, a4h = (n4 > 20) ? AtrR(h4, n4, 0, 14) : 0.0;
   if(n1 > 60 && a1h > 0.0)
     {
      SwL sh1;
      ZigZag(h1, n1, 3, sh1);
      AddSwingSR(ls, sh1, a1h, 3, "H1");
      AddRange(ls, h1, n1, a1h, 24, "H1", 3);
      AddFibLeg(ls, sh1, a1h, 0, "FIB H1");
      AddOBs(ls, h1, n1, a1h, "H1", 4, 2);
      AddSD(ls, h1, n1, a1h, "H1", 0);
      AddBreakers(ls, h1, n1, a1h, 3, "H1");
      AddIFVG(ls, h1, n1, 3, "H1");
      AddFVGZ(ls, h1, n1, 3, "H1");
      AddQM(ls, sh1, 4, "H1");
      AddEQ(ls, sh1, a1h, 3, "H1");
      AddCRT(ls, h1[0], 2, "CRT H1");
      AddTL(tl, h1, n1, sh1, a1h, 3600, "H1", 3);
     }
   if(n4 > 40 && a4h > 0.0)
     {
      SwL sh4;
      ZigZag(h4, n4, 2, sh4);
      AddSwingSR(ls, sh4, a4h, 4, "H4");
      AddFibLeg(ls, sh4, a4h, 1, "FIB H4");
      AddOBs(ls, h4, n4, a4h, "H4", 5, 3);
      AddSD(ls, h4, n4, a4h, "H4", 1);
      AddCRT(ls, h4[0], 3, "CRT H4");
     }
   if(nd >= 1) AddCRT(ls, d1[0], 3, "CRT D1");
   AddVP(ls, t);
   if(n1 > 60 && a1h > 0.0) TouchCounts(ls, h1, n1, a1h);
   return (ls.n > 0);
  }

//+------------------------------------------------------------------+
//| Fast analysis (every M5 bar): structure, patterns, M15 zones     |
//+------------------------------------------------------------------+
void Analyze(SigCtx &c, const MqlRates &m5[], const MqlRates &m15[], const MqlRates &h4[], const MqlRates &d1[],
             LevelSet &fs, LineSet &pl, const datetime te)
  {
   fs.n = 0;
   pl.n = 0;
   for(int g = 0; g < 2; g++) { c.bos5[g] = -1; c.bos15[g] = -1; c.fvg5[g] = 0; c.fo[g] = 0; c.td3[g] = 0; c.hsw[g] = 0; }
   c.rev = 0; c.rHi = 0.0; c.rLo = 0.0; c.d1t = 0;
   //--- day / H4 candle so far (closed M15 candles; the signal adds the newest M1 candles)
   c.ds = (long)te - (long)te % 86400;
   c.hs = (long)te - (long)te % 14400;
   c.dO = 0.0; c.dH = -DBL_MAX; c.dL = DBL_MAX;
   c.hO = 0.0; c.hH = -DBL_MAX; c.hL = DBL_MAX;
   for(int i = c.n15 - 1; i >= 0; i--)
     {
      long tt = (long)m15[i].time;
      if(tt >= c.ds) { if(c.dO == 0.0) c.dO = m15[i].open; c.dH = MathMax(c.dH, m15[i].high); c.dL = MathMin(c.dL, m15[i].low); }
      if(tt >= c.hs) { if(c.hO == 0.0) c.hO = m15[i].open; c.hH = MathMax(c.hH, m15[i].high); c.hL = MathMin(c.hL, m15[i].low); }
     }
   //--- H4 dealing range and sweep of the previous H4 candle
   if(c.nh4 >= 3)
     {
      int lim = MathMin(c.nh4, 30);
      double hi = -DBL_MAX, lo = DBL_MAX;
      for(int i = 0; i < lim; i++) { hi = MathMax(hi, h4[i].high); lo = MathMin(lo, h4[i].low); }
      c.rHi = hi; c.rLo = lo;
      for(int j = 0; j <= 1; j++)
        {
         if(h4[j].low < h4[j + 1].low && h4[j].close > h4[j + 1].low)    c.hsw[0] = 1;
         if(h4[j].high > h4[j + 1].high && h4[j].close < h4[j + 1].high) c.hsw[1] = 1;
        }
     }
   //--- D1 trend: close vs SMA20
   if(c.nd1 >= 21)
     {
      double sm = 0.0;
      for(int i = 0; i < 20; i++) sm += d1[i].close;
      c.d1t = (int)Sgn(d1[0].close - sm / 20.0);
     }
   if(c.n5 < 30 || c.n15 < 40) return;
   double a15 = AtrR(m15, c.n15, 0, 14), a5 = AtrR(m5, c.n5, 0, 14);
   if(a15 <= 0.0 || a5 <= 0.0) return;
   SwL s5, s15;
   ZigZag(m5, c.n5, 2, s5);
   ZigZag(m15, c.n15, 2, s15);
   //--- break of structure (BOS / MSS)
   c.bos5[0]  = BosAge(m5, c.n5, s5, 1, 6);
   c.bos5[1]  = BosAge(m5, c.n5, s5, -1, 6);
   c.bos15[0] = BosAge(m15, c.n15, s15, 1, 2);
   c.bos15[1] = BosAge(m15, c.n15, s15, -1, 2);
   //--- an M5 FVG formed in the last 6 candles
   for(int i = 1; i <= 6 && i + 1 < c.n5; i++)
     {
      if(m5[i + 1].high < m5[i - 1].low) c.fvg5[0] = 1;
      if(m5[i + 1].low > m5[i - 1].high) c.fvg5[1] = 1;
     }
   //--- fast zones
   AddFibLeg(fs, s15, a15, 0, "FIB M15");
   AddCRT(fs, m15[0], 1, "CRT M15");
   AddStr(fs, m5, c.n5, s5, 1, "STR M5");
   AddStr(fs, m15, c.n15, s15, 2, "STR M15");
   AddEQ(fs, s15, a15, 2, "M15");
   AddQM(fs, s15, 3, "M15");
   AddBreakers(fs, m15, c.n15, a15, 3, "M15");
   AddIFVG(fs, m15, c.n15, 2, "M15");
   AddFVGZ(fs, m15, c.n15, 2, "M15");
   AddPatterns(fs, pl, m15, c.n15, s15, a15, 900);
   TouchCounts(fs, m15, c.n15, a15);
   //--- fake-out of the M15 range (candles 4..35 inside 4 ATR)
   double rh = -DBL_MAX, rl = DBL_MAX;
   for(int i = 4; i < 36; i++) { rh = MathMax(rh, m15[i].high); rl = MathMin(rl, m15[i].low); }
   if(rh - rl <= 4.0 * a15)
      for(int j = 1; j <= 3; j++)
        {
         if(m15[j].close < rl && m15[0].close > rl) c.fo[0] = 1;
         if(m15[j].close > rh && m15[0].close < rh) c.fo[1] = 1;
        }
   //--- three drives, then a close beyond the last swing between them
   for(int a = 0; a <= 1 && a + 4 < s15.n; a++)
     {
      if(s15.t[a] < 0 && s15.p[a] < s15.p[a + 2] && s15.p[a + 2] < s15.p[a + 4] && s15.p[a + 1] < s15.p[a + 3] &&
         m15[0].close > s15.p[a + 1]) c.td3[0] = 1;
      if(s15.t[a] > 0 && s15.p[a] > s15.p[a + 2] && s15.p[a + 2] > s15.p[a + 4] && s15.p[a + 1] > s15.p[a + 3] &&
         m15[0].close < s15.p[a + 1]) c.td3[1] = 1;
     }
   //--- reversal signal for the trails: CHoCH (break against the old structure), reversal candles, pattern break
   int sd5 = StructDir(s5), sd15 = StructDir(s15);
   if((c.bos5[0] >= 0 && c.bos5[0] <= 1 && sd5 < 0) || (c.bos15[0] == 0 && sd15 < 0)) c.rev = 1;
   if((c.bos5[1] >= 0 && c.bos5[1] <= 1 && sd5 > 0) || (c.bos15[1] == 0 && sd15 > 0)) c.rev = -1;
   int rc = RevCandle(m5, c.n5, a5);
   if(rc != 0) c.rev = rc;
   for(int k = 0; k < fs.n; k++)
     {
      if(fs.lv[k].ty != ZT_PAT && fs.lv[k].ty != ZT_TRI) continue;
      double L = fs.lv[k].p;
      if(fs.lv[k].dr > 0 && m15[0].close > L && m15[1].close <= L) c.rev = 1;
      if(fs.lv[k].dr < 0 && m15[0].close < L && m15[1].close >= L) c.rev = -1;
     }
  }

//+------------------------------------------------------------------+
//| All zones of one candle                                          |
//+------------------------------------------------------------------+
void CalcVWAP(void)
  {
   datetime now = TimeCurrent();
   datetime d0  = (datetime)((long)now - (long)now % 86400);
   MqlRates m[];
   int n = CopyRates(_Symbol, PERIOD_M1, d0, now, m);
   double pv = 0.0, v = 0.0;
   for(int i = 0; i < n; i++)
     {
      double vol = (double)m[i].tick_volume;
      pv += (m[i].high + m[i].low + m[i].close) / 3.0 * vol;
      v  += vol;
     }
   g_vwap = (v > 0.0) ? pv / v : 0.0;
  }

void AddZ(ZoneSet &z, const double p, const int w, const string nm, const int ty, const int dr, const int tc)
  {
   if(p <= 0.0 || z.n >= ALL_MAX) return;
   z.p[z.n]  = p;
   z.w[z.n]  = w;
   z.ty[z.n] = ty;
   z.dr[z.n] = dr;
   z.tc[z.n] = tc;
   z.nm[z.n] = nm;
   z.n++;
  }

// Slow + fast levels, lines at time t, VWAP, round numbers around price.
void BuildAll(ZoneSet &z, const LevelSet &ls, const LevelSet &fs, const LineSet &tl, const LineSet &pl,
              const double vwap, const double price, const datetime t)
  {
   z.n = 0;
   for(int i = 0; i < ls.n; i++) AddZ(z, ls.lv[i].p, ls.lv[i].w, ls.lv[i].nm, ls.lv[i].ty, ls.lv[i].dr, ls.lv[i].tc);
   for(int i = 0; i < fs.n; i++) AddZ(z, fs.lv[i].p, fs.lv[i].w, fs.lv[i].nm, fs.lv[i].ty, fs.lv[i].dr, fs.lv[i].tc);
   for(int i = 0; i < tl.n; i++)
      AddZ(z, LineAt(tl.l[i], t), tl.l[i].w, tl.l[i].nm, tl.l[i].ty, tl.l[i].dr, 2);
   for(int i = 0; i < pl.n; i++)
      AddZ(z, LineAt(pl.l[i], t), pl.l[i].w, pl.l[i].nm, pl.l[i].ty, pl.l[i].dr, 2);
   if(vwap > 0.0) AddZ(z, vwap, 2, "VWAP", ZT_VWAP, 0, 0);
   if(g_round > 0.0 && price > 0.0)
     {
      double base = MathFloor(price / g_round) * g_round;
      for(int k = -2; k <= 3; k++)
        {
         double rp = base + k * g_round;
         long   ix = (long)MathRound(rp / g_round);
         AddZ(z, rp, (ix % 5 == 0) ? 2 : 1, "RN", ZT_GEN, 0, 0);
        }
     }
  }
//+------------------------------------------------------------------+
//| Setups (one code for live and replay)                            |
//+------------------------------------------------------------------+
// Price inside the newest unfilled M5 FVG of the trend direction.
bool InFVG(const int d, const MqlRates &m5[], const int n, const MqlRates &k)
  {
   if(n < 10) return false;
   for(int i = 1; i < n - 1 && i < 40; i++)                   // m5[i-1] newer, m5[i+1] older
     {
      if(d > 0)
        {
         double gLo = m5[i + 1].high, gHi = m5[i - 1].low;
         if(gHi <= gLo) continue;
         for(int j = 0; j < i - 1; j++) if(m5[j].low <= gLo) return false;    // newest gap already filled
         return (k.low <= gHi && k.close > gLo);
        }
      double sHi = m5[i + 1].low, sLo = m5[i - 1].high;
      if(sHi <= sLo) continue;
      for(int j = 0; j < i - 1; j++) if(m5[j].high >= sHi) return false;
      return (k.high >= sLo && k.close < sHi);
     }
   return false;
  }

// Price inside the newest unbroken M15 order block of the trend direction.
bool InOB(const int d, const MqlRates &m15[], const int n, const double a15, const MqlRates &k)
  {
   if(a15 <= 0.0 || n < 20) return false;
   for(int i = 2; i < n; i++)
     {
      MqlRates ob = m15[i];                                   // last opposite candle
      MqlRates x  = m15[i - 1];                               // displacement candle
      if(d > 0)
        {
         if(!(ob.close < ob.open) || x.close - x.open < 1.2 * a15 || x.close <= ob.high) continue;
         for(int j = 0; j < i - 1; j++) if(m15[j].close < ob.low) return false;   // newest OB broken
         return (k.low <= ob.high && k.close >= ob.low);
        }
      if(!(ob.close > ob.open) || x.open - x.close < 1.2 * a15 || x.close >= ob.low) continue;
      for(int j = 0; j < i - 1; j++) if(m15[j].close > ob.high) return false;
      return (k.high >= ob.low && k.close <= ob.high);
     }
   return false;
  }

bool Divergence(const int d, const SigCtx &c)
  {
   if(c.nrsi < 30) return false;
   int ri = 0, pi = 5;
   if(d > 0)
     {
      for(int i = 0; i < 5; i++)  if(c.b[i].low < c.b[ri].low) ri = i;
      for(int i = 5; i < 30; i++) if(c.b[i].low < c.b[pi].low) pi = i;
      return ((c.b[ri].low < c.b[pi].low && c.rsi[ri] > c.rsi[pi]) || (c.b[ri].low > c.b[pi].low && c.rsi[ri] < c.rsi[pi]));
     }
   for(int i = 0; i < 5; i++)  if(c.b[i].high > c.b[ri].high) ri = i;
   for(int i = 5; i < 30; i++) if(c.b[i].high > c.b[pi].high) pi = i;
   return ((c.b[ri].high > c.b[pi].high && c.rsi[ri] < c.rsi[pi]) || (c.b[ri].high < c.b[pi].high && c.rsi[ri] > c.rsi[pi]));
  }

// Setup tag of a zone type.
string ZTag(const int ty)
  {
   switch(ty)
     {
      case ZT_VWAP: return "VWAP";
      case ZT_FIB:  return "FIB";
      case ZT_QM:   return "QM";
      case ZT_TL:   return "TL";
      case ZT_VP:   return "VP";
      case ZT_SD:   return "SD";
      case ZT_OB:   return "OB";
      case ZT_BRK:  return "BRK";
      case ZT_CRT:  return "CRT";
      case ZT_STR:  return "STR";
      case ZT_PAT:  return "PAT";
      case ZT_TRI:  return "TRI";
      case ZT_IFVG: return "IFVG";
      case ZT_FVGZ: return "FVG";
     }
   return "LVL";
  }

// Point of interest (incl. trendline liquidity): a sweep into it counts as a strong zone.
bool IsPOI(const int ty)
  {
   return (ty == ZT_OB || ty == ZT_SD || ty == ZT_BRK || ty == ZT_FIB || ty == ZT_QM || ty == ZT_LIQ ||
           ty == ZT_CRT || ty == ZT_IFVG || ty == ZT_FVGZ || ty == ZT_HL || ty == ZT_TL);
  }

// Candle patterns on M1: grouped candles (last 2 / 3 as one) forming a pin bar, morning / evening star,
// tweezer bottom / top, piercing line / dark cloud. (Engulfing and the single pin bar are checked apart.)
bool CdlPattern(const int d, const SigCtx &c)
  {
   double a = c.a1;
   if(a <= 0.0) return false;
   for(int g = 2; g <= 3; g++)
     {
      double o = c.b[g - 1].open, cl = c.b[0].close, h = -DBL_MAX, l = DBL_MAX;
      for(int j = 0; j < g; j++) { h = MathMax(h, c.b[j].high); l = MathMin(l, c.b[j].low); }
      double bd = MathAbs(cl - o), rg = h - l;
      if(rg < 0.8 * a) continue;
      double lw = MathMin(o, cl) - l, uw = h - MathMax(o, cl);
      if(d > 0 && lw >= 2.0 * bd && lw >= 0.6 * rg) return true;
      if(d < 0 && uw >= 2.0 * bd && uw >= 0.6 * rg) return true;
     }
   double b2 = c.b[2].close - c.b[2].open, b1 = c.b[1].close - c.b[1].open, b0 = c.b[0].close - c.b[0].open;
   double mid2 = (c.b[2].open + c.b[2].close) / 2.0, mid1 = (c.b[1].open + c.b[1].close) / 2.0;
   if(d > 0)
     {
      if(b2 < 0.0 && -b2 >= 0.6 * a && MathAbs(b1) <= 0.35 * (-b2) && b0 > 0.0 && c.b[0].close > mid2) return true;
      if(b1 < 0.0 && b0 > 0.0 && MathAbs(c.b[0].low - c.b[1].low) <= 0.1 * a) return true;
      if(b1 < 0.0 && -b1 >= 0.5 * a && c.b[0].open <= c.b[1].close && c.b[0].close > mid1 && c.b[0].close < c.b[1].open) return true;
      return false;
     }
   if(b2 > 0.0 && b2 >= 0.6 * a && MathAbs(b1) <= 0.35 * b2 && b0 < 0.0 && c.b[0].close < mid2) return true;
   if(b1 > 0.0 && b0 < 0.0 && MathAbs(c.b[0].high - c.b[1].high) <= 0.1 * a) return true;
   if(b1 > 0.0 && b1 >= 0.5 * a && c.b[0].open >= c.b[1].close && c.b[0].close < mid1 && c.b[0].close > c.b[1].open) return true;
   return false;
  }

// Wick rejections of level L in the last 10 M1 candles (2R / 2S = 2 or more).
int WickCount(const int d, const SigCtx &c, const double L, const double tol)
  {
   int n = 0;
   for(int j = 0; j < 10; j++)
     {
      double wk = (d > 0) ? MathMin(c.b[j].open, c.b[j].close) - c.b[j].low : c.b[j].high - MathMax(c.b[j].open, c.b[j].close);
      bool   t  = (d > 0) ? (c.b[j].low <= L + tol && c.b[j].close > L) : (c.b[j].high >= L - tol && c.b[j].close < L);
      if(t && wk >= 0.25 * c.a1) n++;
     }
   return n;
  }

// Compression into the zone: small overlapping candles stepping toward it from at least 1 ATR away.
bool Compression(const int d, const SigCtx &c, const double L)
  {
   if(c.a1 <= 0.0) return false;
   int    steps = 0;
   double rs    = 0.0;
   for(int j = 1; j <= 6; j++)
     {
      rs += c.b[j].high - c.b[j].low;
      if((d > 0) ? (c.b[j].high < c.b[j + 1].high) : (c.b[j].low > c.b[j + 1].low)) steps++;
     }
   if(steps < 4 || rs / 6.0 > 0.9 * c.a1) return false;
   double far = (d > 0) ? c.b[6].high - L : L - c.b[6].low;
   return (far >= c.a1);
  }

double SrsiRaw(const SigCtx &c, const int j)
  {
   double mn = DBL_MAX, mx = -DBL_MAX;
   for(int q = j; q < j + 14; q++) { mn = MathMin(mn, c.rsi[q]); mx = MathMax(mx, c.rsi[q]); }
   return (mx - mn > 1e-9) ? (c.rsi[j] - mn) / (mx - mn) : 0.5;
  }

// Stoch RSI (14, 14, 3, 3) of the M1 RSI at shift s: K and D in 0..1.
bool SrsiKD(const SigCtx &c, const int s, double &k, double &dd)
  {
   if(c.nrsi < s + 18) return false;
   double kk[3];
   for(int a = 0; a < 3; a++) kk[a] = (SrsiRaw(c, s + a) + SrsiRaw(c, s + a + 1) + SrsiRaw(c, s + a + 2)) / 3.0;
   k  = kk[0];
   dd = (kk[0] + kk[1] + kk[2]) / 3.0;
   return true;
  }

// K crosses D coming out of oversold (buys) / overbought (sells).
bool SrsiCross(const int d, const SigCtx &c, double &k0)
  {
   double d0 = 0.5, k1 = 0.5, d1 = 0.5;
   k0 = 0.5;
   if(!SrsiKD(c, 0, k0, d0) || !SrsiKD(c, 1, k1, d1)) return false;
   if(d > 0) return (k1 <= d1 && k0 > d0 && MathMin(k1, d1) < 0.2);
   return (k1 >= d1 && k0 < d0 && MathMax(k1, d1) > 0.8);
  }

// Bollinger (20, 2) inside Keltner (20, 1.5 ATR) in the last 6 M1 candles, now a close outside the band.
bool Squeeze(const int d, const SigCtx &c, double &ratio)
  {
   ratio = 0.0;
   if(c.a1 <= 0.0) return false;
   bool   sq  = false;
   double up0 = 0.0, dn0 = 0.0;
   for(int s = 0; s <= 6; s++)
     {
      double m = 0.0, q = 0.0;
      for(int j = s; j < s + 20; j++) m += c.b[j].close;
      m /= 20.0;
      for(int j = s; j < s + 20; j++) q += (c.b[j].close - m) * (c.b[j].close - m);
      double sd = MathSqrt(q / 20.0);
      if(s == 0) { up0 = m + 2.0 * sd; dn0 = m - 2.0 * sd; continue; }
      if(s == 1) ratio = Clip(2.0 * sd / (1.5 * c.a1), 0.0, 3.0);
      if(2.0 * sd < 1.5 * c.a1) sq = true;
     }
   if(!sq) return false;
   return (d > 0) ? (c.b[0].close > up0) : (c.b[0].close < dn0);
  }

// CISD on M1: 2+ candles of the opposite delivery, then a close through the open of the first one.
bool CisdM1(const int d, const SigCtx &c)
  {
   int j = 1, run = 0;
   while(j < 12 && ((d > 0) ? (c.b[j].close < c.b[j].open) : (c.b[j].close > c.b[j].open))) { run++; j++; }
   if(run < 2) return false;
   double lv = c.b[j - 1].open;
   return (d > 0) ? (c.b[0].close > lv) : (c.b[0].close < lv);
  }

// CISD on the last closed M5 candle.
bool CisdM5(const int d, const MqlRates &r[], const int n)
  {
   if(n < 14) return false;
   if(!((d > 0) ? (r[0].close > r[0].open) : (r[0].close < r[0].open))) return false;
   int j = 1, run = 0;
   while(j < 12 && ((d > 0) ? (r[j].close < r[j].open) : (r[j].close > r[j].open))) { run++; j++; }
   if(run < 2) return false;
   double lv = r[j - 1].open;
   return (d > 0) ? (r[0].close > lv) : (r[0].close < lv);
  }

// RSI trendline break: the line through the last two falling RSI highs (buys) / rising RSI lows (sells) is crossed.
bool RsiTL(const int d, const SigCtx &c)
  {
   if(c.nrsi < 45) return false;
   int a = -1, b = -1;
   for(int j = 3; j < 42; j++)
     {
      bool pv = (d > 0) ? (c.rsi[j] > c.rsi[j - 1] && c.rsi[j] > c.rsi[j - 2] && c.rsi[j] >= c.rsi[j + 1] && c.rsi[j] >= c.rsi[j + 2])
                        : (c.rsi[j] < c.rsi[j - 1] && c.rsi[j] < c.rsi[j - 2] && c.rsi[j] <= c.rsi[j + 1] && c.rsi[j] <= c.rsi[j + 2]);
      if(!pv) continue;
      if(a < 0) a = j;
      else { b = j; break; }
     }
   if(a < 0 || b < 0) return false;
   if((d > 0) ? (c.rsi[a] >= c.rsi[b]) : (c.rsi[a] <= c.rsi[b])) return false;
   double sl = (c.rsi[a] - c.rsi[b]) / (double)(b - a);          // per candle toward the newer side
   double l0 = c.rsi[a] + sl * a, l1 = c.rsi[a] + sl * (a - 1);
   return (d > 0) ? (c.rsi[0] > l0 && c.rsi[1] <= l1) : (c.rsi[0] < l0 && c.rsi[1] >= l1);
  }

// SMA 10 / 20 cross (last 3 M5 candles) or a pullback to SMA20 with 10 > 20, on the right side of SMA200.
bool MaCross(const int d, const SigCtx &c, const MqlRates &k, const double tol)
  {
   if(c.s10[0] <= 0.0 || c.s20[0] <= 0.0) return false;
   if(c.s200 > 0.0 && ((d > 0) ? (k.close < c.s200) : (k.close > c.s200))) return false;
   bool now = (d > 0) ? (c.s10[0] > c.s20[0]) : (c.s10[0] < c.s20[0]);
   if(!now) return false;
   for(int j = 1; j <= 3; j++)
     {
      if(c.s10[j] <= 0.0 || c.s20[j] <= 0.0) break;
      if((d > 0) ? (c.s10[j] <= c.s20[j]) : (c.s10[j] >= c.s20[j])) return true;
     }
   return (d > 0) ? (k.low <= c.s20[0] + tol && k.close > c.s20[0]) : (k.high >= c.s20[0] - tol && k.close < c.s20[0]);
  }

// Volume absorption: a high-volume candle at the extreme that could not push further, then a close through it.
bool Absorb(const int d, const SigCtx &c)
  {
   double avg = 0.0;
   for(int i = 4; i <= 23; i++) avg += (double)c.b[i].tick_volume;
   avg /= 20.0;
   if(avg <= 0.0 || c.a1 <= 0.0) return false;
   for(int j = 1; j <= 3; j++)
     {
      double rg = c.b[j].high - c.b[j].low;
      if((double)c.b[j].tick_volume < 1.8 * avg || rg <= 0.0 || rg > 1.5 * c.a1) continue;   // big effort, small result
      bool ext = true;
      for(int m = 0; m <= j + 10; m++)
        {
         if(m == j) continue;
         if((d > 0) ? (c.b[m].low < c.b[j].low) : (c.b[m].high > c.b[j].high)) { ext = false; break; }
        }
      if(!ext) continue;
      double pos = (c.b[j].close - c.b[j].low) / rg;
      if(((d > 0) ? (pos >= 0.5) : (pos <= 0.5)) && ((d > 0) ? (c.b[0].close > c.b[j].high) : (c.b[0].close < c.b[j].low))) return true;
     }
   return false;
  }

// Setup check of the closed M1 candle c.b[0] in direction c.d (m5 / m15 = closed candles, newest first).
// tags = setups found ("" = none), hp = 5X rule met, x = features for the score / AI.
void EvalCore(const SigCtx &c, const MqlRates &m5[], const MqlRates &m15[], const ZoneSet &z, string &tags, bool &hp, double &x[])
  {
   tags = ""; hp = false;
   int d = c.d;
   if(d == 0 || c.a1 <= 0.0 || c.a5 <= 0.0) return;
   MqlRates k = c.b[0];
   double body = MathAbs(k.close - k.open), rng = k.high - k.low;
   bool   pro  = (d > 0) ? (k.close > k.open) : (k.close < k.open);
   if(!pro || rng <= 0.0) return;
   int    g   = (d > 0) ? 0 : 1;
   double tol = 0.25 * c.a5;

   //--- PB: pullback to M1 EMA9, close back with the trend
   if(c.e9m1 > 0.0 && ((d > 0) ? (k.low <= c.e9m1 && k.close > c.e9m1) : (k.high >= c.e9m1 && k.close < c.e9m1))) Tag(tags, "PB");
   //--- BO: close beyond the previous 5 candles
   double hh = -DBL_MAX, ll = DBL_MAX;
   for(int i = 1; i <= 5; i++) { hh = MathMax(hh, c.b[i].high); ll = MathMin(ll, c.b[i].low); }
   if(body >= 0.3 * c.a1 && ((d > 0) ? (k.close > hh) : (k.close < ll))) Tag(tags, "BO");

   //--- zones: rejection / candle pattern / wicks / compression, sweep, break & retest, pattern breakout
   double wick = (d > 0) ? MathMin(k.open, k.close) - k.low : k.high - MathMax(k.open, k.close);
   bool   rej  = (wick >= 1.5 * body && wick >= 0.3 * c.a1);
   bool   eng  = (d > 0) ? (c.b[1].close < c.b[1].open && k.close > c.b[1].open && k.open <= c.b[1].close)
                         : (c.b[1].close > c.b[1].open && k.close < c.b[1].open && k.open >= c.b[1].close);
   bool   cdl  = CdlPattern(d, c);
   double pk   = 0.05 * c.a1;
   int    bigW = 0, best = -1;
   bool   fibT = false, obT = false;
   for(int i = 0; i < z.n; i++)
     {
      if(z.dr[i] != 0 && z.dr[i] != d) continue;
      double L = z.p[i];
      if(MathAbs(k.close - L) > 3.0 * c.a5) continue;           // far away: nothing to check
      int  ty  = z.ty[i];
      int  wz  = z.w[i];
      bool hit = false;
      bool touch = (d > 0) ? (k.low <= L + tol && k.close > L) : (k.high >= L - tol && k.close < L);
      if(touch)
        {
         bool wk = (WickCount(d, c, L, tol) >= 2);
         bool cp = Compression(d, c, L);
         if(rej || eng || cdl || wk || cp)
           {
            Tag(tags, ZTag(ty));
            if(cdl) Tag(tags, "CDL");
            if(wk)  Tag(tags, "WK");
            if(cp)  Tag(tags, "CP");
            hit = true;
           }
         for(int kk = 2; kk <= 15; kk++)                           // break & retest
           {
            bool brk = (d > 0) ? (c.b[kk].close > L && c.b[kk + 1].close <= L) : (c.b[kk].close < L && c.b[kk + 1].close >= L);
            if(!brk) continue;
            bool held = true;
            for(int j = 1; j < kk; j++) if((d > 0) ? (c.b[j].close < L - tol) : (c.b[j].close > L + tol)) { held = false; break; }
            if(held) { Tag(tags, "BRT"); hit = true; }
            break;
           }
        }
      bool swp = (d > 0) ? (k.low < L - pk && k.close > L && c.b[1].low >= L - pk)
                         : (k.high > L + pk && k.close < L && c.b[1].high <= L + pk);
      if(swp)
        {
         Tag(tags, "SWP");
         if(ty == ZT_CRT) Tag(tags, "CRT");
         if(IsPOI(ty)) wz = MathMax(wz, 4);                         // liquidity taken at a point of interest
         hit = true;
        }
      if(ty == ZT_CRT && ((d > 0) ? (k.close > L) : (k.close < L)))   // turtle body soup: came from inside, a body closed
        {                                                               // beyond the candle range, now back inside
         int jo = -1;
         for(int j = 1; j <= 5; j++) if((d > 0) ? (c.b[j].close < L - pk) : (c.b[j].close > L + pk)) { jo = j; break; }
         bool from = false;
         if(jo > 0)
            for(int m = jo + 1; m <= jo + 10; m++) if((d > 0) ? (c.b[m].close > L) : (c.b[m].close < L)) { from = true; break; }
         if(from) { Tag(tags, "TBS"); hit = true; }
        }
      if((ty == ZT_PAT || ty == ZT_TRI) && body >= 0.3 * c.a1 &&
         ((d > 0) ? (k.close > L + pk && c.b[1].close <= L) : (k.close < L - pk && c.b[1].close >= L)))
        {
         Tag(tags, ZTag(ty));                                        // pattern breakout
         hit = true;
        }
      if(!hit) continue;
      if(ty == ZT_FIB) fibT = true;
      if(ty == ZT_OB || ty == ZT_SD || ty == ZT_BRK) obT = true;
      if(best < 0 || wz > bigW) { bigW = wz; best = i; }
     }
   //--- confluence (zones stacked at the reaction level) and how often it was visited
   int conf = 0, tcz = 0;
   if(best >= 0)
     {
      for(int j = 0; j < z.n; j++) if(MathAbs(z.p[j] - z.p[best]) <= tol) conf++;
      tcz = z.tc[best];
      if(conf >= 3) bigW = MathMin(5, bigW + 1);
     }
   //--- other setups
   if(InFVG(d, m5, c.n5, k))           Tag(tags, "FVG");
   if(InOB(d, m15, c.n15, c.a15, k))   Tag(tags, "OB");
   double srK = 0.5, sqR = 0.0;
   if(SrsiCross(d, c, srK))            Tag(tags, "SRSI");
   if(Squeeze(d, c, sqR))              Tag(tags, "SQZ");
   bool bos = ((c.bos5[g] >= 0 && c.bos5[g] <= 2) || (c.bos15[g] >= 0 && c.bos15[g] <= 1));
   if(bos)                             Tag(tags, "BOS");
   if(CisdM1(d, c) || CisdM5(d, m5, c.n5)) Tag(tags, "CISD");
   if(RsiTL(d, c))                     Tag(tags, "RSITL");
   if(MaCross(d, c, k, tol))           Tag(tags, "MAX");
   if(c.fo[g] == 1)                    Tag(tags, "FO");
   if(c.td3[g] == 1)                   Tag(tags, "3D");
   if(Absorb(d, c))                    Tag(tags, "ABS");
   bool aHTF = (c.hsw[g] == 1 && c.bos5[g] >= 0 && c.bos5[g] <= 6 && c.fvg5[g] == 1);
   if(aHTF)                            Tag(tags, "HTF");
   if(tags == "") return;

   //--- room to the nearest W-or-bigger HLOC zone ahead (x ATR M5): no entry straight into it (breakouts excepted)
   double room = 3.0;
   for(int i = 0; i < z.n; i++)
     {
      if(z.ty[i] != ZT_HL || z.w[i] < 3) continue;
      double dist = (d > 0) ? z.p[i] - k.close : k.close - z.p[i];
      if(dist > 0.0) room = MathMin(room, dist / c.a5);
     }
   if(room < 0.5 && !HasTag(tags, "BO") && !HasTag(tags, "BRT")) { tags = ""; return; }

   //--- confirmations (shown in the comment, learned as features)
   if(Divergence(d, c)) tags += "+DIV";
   double avg = 0.0;
   for(int i = 1; i <= 20; i++) avg += (double)c.b[i].tick_volume;
   double vr = (avg > 0.0) ? (double)k.tick_volume / (avg / 20.0) : 1.0;
   if(avg > 0.0 && vr >= 1.5) tags += "+VOL";
   double hist0 = 0.0;
   if(c.nmac >= 2)
     {
      hist0 = c.mcd[0] - c.msg[0];
      double hist1 = c.mcd[1] - c.msg[1];
      if(d * hist0 > 0.0 && (d * hist1 <= 0.0 || MathAbs(hist0) > MathAbs(hist1))) tags += "+MACD";
     }

   //--- 5X rule: strong trend + big zone reaction, or A+ (sweep + BOS + FIB + OB / SD / breaker, or the HTF model)
   bool aplus = aHTF || (HasTag(tags, "SWP") && bos && fibT && obT);
   hp = (c.lvl == 2 && bigW >= 3 && best >= 0) || aplus;

   //--- day / H4 candle so far (closed M15 + the newest M1 candles) -> OHLC / OLHC phase
   double dH = c.dH, dL = c.dL, hH = c.hH, hL = c.hL;
   for(int j = 0; j < 15; j++)
     {
      if((long)c.b[j].time >= c.ds) { dH = MathMax(dH, c.b[j].high); dL = MathMin(dL, c.b[j].low); }
      if((long)c.b[j].time >= c.hs) { hH = MathMax(hH, c.b[j].high); hL = MathMin(hL, c.b[j].low); }
     }
   double po3D = 0.0, po3H = 0.0;
   if(c.dO > 0.0 && dH > dL) po3D = 0.5 * Sgn((c.dO - dL) - (dH - c.dO)) + 0.5 * Sgn(k.close - c.dO);
   if(c.hO > 0.0 && hH > hL) po3H = 0.5 * Sgn((c.hO - hL) - (hH - c.hO)) + 0.5 * Sgn(k.close - c.hO);

   //--- features (all scale-free) for the setup score / AI
   datetime ts = k.time + 60;
   double hr = (double)((long)ts % 86400) / 3600.0;
   x[0]  = Clip(d * c.gs / c.a5, -5.0, 5.0);
   x[1]  = Clip(d * c.gf / c.a5, -5.0, 5.0);
   x[2]  = (c.lvl == 2) ? 1.0 : 0.0;
   x[3]  = (c.a15 > 0.0) ? Clip(d * c.h1d / c.a15, -10.0, 10.0) : 0.0;
   x[4]  = Clip(body / c.a1, 0.0, 5.0);
   x[5]  = Clip(wick / c.a1, 0.0, 5.0);
   x[6]  = Clip(rng / c.a1, 0.0, 8.0);
   x[7]  = Clip(c.a1 / c.a5, 0.0, 3.0);
   x[8]  = (c.nrsi > 0 && c.rsi[0] > 0.0 && c.rsi[0] <= 100.0) ? d * (c.rsi[0] - 50.0) / 50.0 : 0.0;
   x[9]  = (c.vwap > 0.0) ? Clip(d * (k.close - c.vwap) / c.a5, -10.0, 10.0) : 0.0;
   x[10] = bigW / 5.0;
   x[11] = room / 3.0;
   x[12] = Clip(vr, 0.0, 5.0);
   x[13] = MathSin(2.0 * M_PI * hr / 24.0);
   x[14] = MathCos(2.0 * M_PI * hr / 24.0);
   x[15] = Clip(d * c.ks, -3.0, 3.0);
   x[16] = (c.hurst > 0.0) ? Clip(c.hurst - 0.5, -0.5, 0.5) : 0.0;
   x[17] = (c.spr > 0.0) ? Clip(c.spr / (0.6 * c.a5), 0.0, 3.0) : 0.0;
   x[18] = (c.rsi5 > 0.0 && c.rsi5 <= 100.0) ? d * (c.rsi5 - 50.0) / 50.0 : 0.0;
   x[19] = d * (srK - 0.5) * 2.0;
   x[20] = Clip(d * hist0 / c.a1, -5.0, 5.0);
   x[21] = sqR;
   x[22] = Clip(conf / 5.0, 0.0, 2.0);
   x[23] = Clip(tcz / 10.0, 0.0, 2.0);
   x[24] = (c.rHi > c.rLo) ? Clip(d * (0.5 - (k.close - c.rLo) / (c.rHi - c.rLo)) * 2.0, -2.0, 2.0) : 0.0;   // discount for buys
   x[25] = KillZone(ts) ? 1.0 : 0.0;
   x[26] = MacroTime(ts) ? 1.0 : 0.0;
   x[27] = (d > 0) ? c.smtB : c.smtS;
   x[28] = (c.s200 > 0.0) ? Clip(d * (k.close - c.s200) / c.a5, -10.0, 10.0) : 0.0;
   x[29] = (c.s10[0] > 0.0 && c.s20[0] > 0.0) ? d * Sgn(c.s10[0] - c.s20[0]) : 0.0;
   x[30] = d * c.d1t;
   x[31] = d * po3D;
   x[32] = d * po3H;
   x[33] = c.hsw[g];
   x[34] = aplus ? 1.0 : 0.0;
   for(int t = 0; t < NT; t++) x[NC + t] = HasTag(tags, TGN[t]) ? 1.0 : 0.0;
  }

// Live context: the M1 candle that just closed (+ the M5 analysis kept from LiveM5).
bool FillLive(const int d)
  {
   MqlRates t1[];
   ArraySetAsSeries(t1, true);
   if(CopyRates(_Symbol, PERIOD_M1, 1, 60, t1) < 60) return false;
   for(int k = 0; k < 60; k++) g_sc.b[k] = t1[k];
   double r[];
   ArraySetAsSeries(r, true);
   g_sc.nrsi = (CopyBuffer(hRSI_1, 0, 1, 60, r) == 60) ? 60 : 0;
   for(int k = 0; k < g_sc.nrsi; k++) g_sc.rsi[k] = r[k];
   double mm[], ms[];
   ArraySetAsSeries(mm, true);
   ArraySetAsSeries(ms, true);
   g_sc.nmac = (CopyBuffer(hMACD_1, 0, 1, 4, mm) == 4 && CopyBuffer(hMACD_1, 1, 1, 4, ms) == 4) ? 4 : 0;
   for(int k = 0; k < g_sc.nmac; k++) { g_sc.mcd[k] = mm[k]; g_sc.msg[k] = ms[k]; }
   g_sc.d     = d;
   g_sc.lvl   = g_tLvl;
   g_sc.a1    = g_atr1;
   g_sc.a5    = g_atr5;
   g_sc.a15   = g_atr15;
   g_sc.e9m1  = Buf(hE9_1, 1);
   g_sc.gs    = g_gs;
   g_sc.gf    = g_gf;
   g_sc.h1d   = g_h1d;
   g_sc.vwap  = g_vwap;
   g_sc.ks    = g_ks;
   g_sc.hurst = g_hurst;
   g_sc.spr   = MathMax(0.0, Ask() - Bid());
   return true;
  }

// Every new M5 candle: higher-timeframe candles, M5 indicators, Hurst, SMT, structure / patterns / fast zones.
void LiveM5(void)
  {
   ArraySetAsSeries(g_m5, true);
   ArraySetAsSeries(g_m15, true);
   ArraySetAsSeries(g_h4, true);
   ArraySetAsSeries(g_d1, true);
   g_sc.n5  = MathMax(0, CopyRates(_Symbol, PERIOD_M5, 1, 100, g_m5));
   g_sc.n15 = MathMax(0, CopyRates(_Symbol, PERIOD_M15, 1, 100, g_m15));
   g_sc.nh4 = MathMax(0, CopyRates(_Symbol, PERIOD_H4, 1, 40, g_h4));
   g_sc.nd1 = MathMax(0, CopyRates(_Symbol, PERIOD_D1, 1, 30, g_d1));
   HurstLive();
   g_sc.rsi5 = Buf(hRSI_5, 1);
   for(int j = 0; j < 4; j++) { g_sc.s10[j] = Buf(hS10_5, 1 + j); g_sc.s20[j] = Buf(hS20_5, 1 + j); }
   g_sc.s200 = Buf(hS200_5, 1);
   SmtCalc(TimeCurrent(), g_m5, g_sc.n5, g_sc.smtB, g_sc.smtS);
   Analyze(g_sc, g_m5, g_m15, g_h4, g_d1, g_F, g_PL, TimeCurrent());
   if(g_sc.rev != 0) { g_revDir = g_sc.rev; g_revUntil = TimeCurrent() + REV_SEC; }
  }

void Evaluate(const int d, string &tags, bool &hp, double &x[])
  {
   tags = ""; hp = false;
   if(!FillLive(d)) return;
   EvalCore(g_sc, g_m5, g_m15, g_Z, tags, hp, x);
  }

//+------------------------------------------------------------------+
//| Probability of a signal and the lot it gets                      |
//+------------------------------------------------------------------+
double ProbLR(const double &x[])
  {
   if(!g_mOk) return -1.0;
   double zz = g_w[NF];
   for(int k = 0; k < NF; k++) zz += g_w[k] * (x[k] - g_mu[k]) / g_sd[k];
   return Sig(zz);
  }

double ProbOnnx(const double &x[])
  {
   if(g_onnx == INVALID_HANDLE) return -1.0;
   matrixf mi(1, NF);
   matrixf mo(1, 2);
   for(int k = 0; k < NF; k++) mi[0][k] = (float)x[k];
   if(!OnnxRun(g_onnx, 0, mi, mo))
     {
      PrintFormat("ONNX run failed (%d) - ONNX model switched off, built-in AI only.", GetLastError());
      OnnxRelease(g_onnx);
      g_onnx = INVALID_HANDLE;
      return -1.0;
     }
   return Clip((double)mo[0][1], 0.0, 1.0);
  }

// Average win rate of the setups in this signal (only setups with enough history).
double ProbTags(const double &x[])
  {
   double s = 0.0;
   int    n = 0;
   for(int t = 0; t < NT; t++)
      if(x[NC + t] > 0.5 && g_tagN[t] >= TAG_MIN_N) { s += g_tagR[t]; n++; }
   return (n > 0) ? s / n : -1.0;
  }

// AI (and ONNX) when they proved an edge, else the setup statistics. -1 = nothing learned yet.
double SignalProb(const double &x[], string &src)
  {
   src = "";
   double s = 0.0;
   int    n = 0;
   double a = ProbLR(x);
   if(a >= 0.0) { s += a; n++; src = "AI"; }
   double o = ProbOnnx(x);
   if(o >= 0.0) { s += o; n++; src += (src == "") ? "ONNX" : "+ONNX"; }
   if(n > 0) return s / n;
   double t = ProbTags(x);
   if(t >= 0.0) src = "setup stats";
   return t;
  }

// Kelly lot multiplier x the maths factors. Never below LOT_FLOOR.
double LotMult(const bool hp, const double p, const double ksd, const double hurst, const double spr, const double a5, string &why)
  {
   double m = 1.0;
   g_lastF = 0.0;
   if(g_base <= 0.0 || p < 0.0 || g_W <= 0.0 || g_L2 <= 0.0)
      why = hp ? "5X waits (not proven yet) 1X" : "1X (still learning)";
   else
     {
      double b      = g_W / g_L2;
      double f      = p - (1.0 - p) / b;
      bool   proven = (hp && g_hpN >= TAG_MIN_N && g_hpR >= g_base);
      double cap    = proven ? InpHighProbMult : 1.0;
      g_lastF = f;
      if(f <= 0.0) { m = 0.5; why = StringFormat("Kelly f %.2f -> half", f); }
      else
        {
         m   = 1.0 + (cap - 1.0) * MathMin(1.0, f / KELLY_FULL);
         why = proven ? StringFormat("Kelly f %.2f, 5X rule proven -> x%.2f", f, m) : StringFormat("Kelly f %.2f -> 1X", f);
        }
     }
   if(ksd <= -KAL_DIR)                             { m *= 0.5; why += " | Kalman against x0.5"; }
   if(hurst > 0.0 && hurst <= HURST_LO)           { m *= 0.5; why += " | Hurst mean-rev x0.5"; }
   if(spr > 0.0 && a5 > 0.0 && 0.6 * a5 < SPREAD_X * spr) { m *= 0.5; why += " | spread x0.5"; }
   if(m < LOT_FLOOR) m = LOT_FLOOR;
   g_lastM = m;
   return m;
  }

void TryEntry(void)
  {
   if(g_halted)                      { g_state = "HALTED (Max DD)"; return; }
   if(g_tDir == 0)                   { g_state = "no trend - waiting"; return; }
   if(TimeCurrent() < g_pauseUntil)  { g_state = "spike pause"; return; }
   string nw = "";
   if(NewsPhase(nw) > 0)             { g_state = "news pause"; return; }
   if(FridayWindow(TimeCurrent()))   { g_state = "Friday close - no new scalps (weekend)"; return; }
   string tags = "";
   bool   hp   = false;
   double x[NF];
   ArrayInitialize(x, 0.0);
   Evaluate(g_tDir, tags, hp, x);
   if(tags == "") { g_state = "waiting for setup"; return; }
   string src = "", why = "";
   double p    = SignalProb(x, src);
   double mult = LotMult(hp, p, g_ks * g_tDir, g_hurst, g_sc.spr, g_atr5, why);
   double lot  = InpLot * mult;
   string ps   = (p >= 0.0) ? StringFormat("p%d|", (int)MathRound(p * 100.0)) : "";
   string mk   = (mult > 1.0) ? "HP|" : ((mult < 1.0) ? "LO|" : "");
   string cmt  = StringSubstr("DDR|" + mk + ps + tags, 0, 30);
   g_sig = StringFormat("%s %s | %s | %s", (g_tDir > 0 ? "BUY" : "SELL"), tags,
                        (p >= 0.0 ? StringFormat("p %.0f%% (%s)", p * 100.0, src) : "p -"), why);
   ArrayCopy(g_curX, x);
   g_recX = true;
   bool ok = SendSplit(InpMagic, g_tDir, lot, cmt, true);
   g_recX = false;
   if(ok)
     {
      g_last  = StringFormat("%s %.2f (x%.2f) %s", (g_tDir > 0 ? "BUY" : "SELL"), FloorLot(lot), mult, tags);
      g_state = "scalp sent";
      PrintFormat("Scalp: %s | %s", g_last, g_sig);
     }
  }
//+------------------------------------------------------------------+
//| Learning: replay history -> setup score, Kelly W / L, AI model   |
//+------------------------------------------------------------------+
bool LearnLoad(void)
  {
   int want = MathMin(LEARN_BARS + LEARN_WARM, Bars(_Symbol, PERIOD_M1) - 2);
   int calc = MathMin(MathMin(BarsCalculated(hE9_1), BarsCalculated(hRSI_1)), MathMin(BarsCalculated(hATR_1), BarsCalculated(hMACD_1))) - 2;
   want = MathMin(want, calc);
   if(want < 3000 + LEARN_WARM)
     {
      if(!L_warned) { PrintFormat("Learning: waiting for M1 history (at least %d candles) ...", 3000 + LEARN_WARM); L_warned = true; }
      return false;
     }
   ArrayFree(rM1); ArrayFree(rE9); ArrayFree(rRsi); ArrayFree(rA1); ArrayFree(rMcd); ArrayFree(rMsg);
   rN = CopyRates(_Symbol, PERIOD_M1, 1, want, rM1);          // oldest first
   if(rN < 3000 + LEARN_WARM) return false;
   datetime t0 = rM1[0].time, t1 = rM1[rN - 1].time;
   if(CopyBuffer(hE9_1, 0, t0, t1, rE9) != rN || CopyBuffer(hRSI_1, 0, t0, t1, rRsi) != rN ||
      CopyBuffer(hATR_1, 0, t0, t1, rA1) != rN || CopyBuffer(hMACD_1, 0, t0, t1, rMcd) != rN ||
      CopyBuffer(hMACD_1, 1, t0, t1, rMsg) != rN)
     {
      if(!L_failMsg) { Print("Learning: M1 indicator history not complete yet - retrying every 30 s ..."); L_failMsg = true; }
      return false;
     }
   S_n = 0; L_i = 0; L_m5 = 0; L_m15 = 0; L_h1 = 0; L_h4 = 0; L_d1 = 0; L_ok = false;
   L_day = -1; L_pv = 0.0; L_v = 0.0; L_pause = 0; L_spT = 0; L_spRef = 0.0; T_ph = 0;
   L_hurst = -1.0;
   KfReset(L_kf);
   r_L.n = 0; r_F.n = 0; r_TL.n = 0; r_PL.n = 0; r_Z.n = 0;
   PrintFormat("Learning: replaying %d M1 candles (%s .. %s) ...", rN - LEARN_WARM, TimeToString(rM1[LEARN_WARM].time), TimeToString(t1));
   return true;
  }

// Trend, higher-timeframe candles and the M5 analysis as the live EA had them at time te (cached per M5 bar).
bool ReplayHTF(const datetime te, const int i)
  {
   datetime o5 = (datetime)((long)te - (long)te % 300);
   if(o5 == L_m5) return L_ok;
   L_m5 = o5;
   L_ok = false;
   int s5 = ClosedShift(PERIOD_M5, te), s15 = ClosedShift(PERIOD_M15, te), s60 = ClosedShift(PERIOD_H1, te);
   if(s5 < 1 || s15 < 1 || s60 < 1) return false;
   double e9 = Buf(hE9_5, s5), e21 = Buf(hE21_5, s5), e50 = Buf(hE50_5, s5);
   L_a5  = Buf(hATR_5, s5);
   L_a15 = Buf(hATR_15, s15);
   double h1e = Buf(hE50_60, s60), h1c = iClose(_Symbol, PERIOD_H1, s60);
   double m15e = Buf(hE50_15, s15), m15c = iClose(_Symbol, PERIOD_M15, s15);
   TrendCore(e9, e21, e50, h1e, h1c, m15e, m15c, L_a5, L_dir, L_lvl);
   L_gs  = (e21 > 0.0 && e50 > 0.0) ? e21 - e50 : 0.0;
   L_gf  = (e9 > 0.0 && e21 > 0.0) ? e9 - e21 : 0.0;
   L_h1d = (h1e > 0.0 && h1c > 0.0) ? h1c - h1e : 0.0;
   //--- candles (newest first)
   ArraySetAsSeries(r_m5, true);
   r_sc.n5 = MathMax(0, CopyRates(_Symbol, PERIOD_M5, s5, 100, r_m5));
   datetime o15 = (datetime)((long)te - (long)te % 900);
   if(o15 != L_m15)
     {
      L_m15 = o15;
      ArraySetAsSeries(r_m15, true);
      r_sc.n15 = MathMax(0, CopyRates(_Symbol, PERIOD_M15, s15, 100, r_m15));
     }
   datetime o4 = (datetime)((long)te - (long)te % 14400);
   if(o4 != L_h4)
     {
      L_h4 = o4;
      int s4 = ClosedShift(PERIOD_H4, te);
      ArraySetAsSeries(r_h4, true);
      r_sc.nh4 = (s4 >= 1) ? MathMax(0, CopyRates(_Symbol, PERIOD_H4, s4, 40, r_h4)) : 0;
     }
   datetime od = (datetime)((long)te - (long)te % 86400);
   if(od != L_d1)
     {
      L_d1 = od;
      int sd = ClosedShift(PERIOD_D1, te);
      ArraySetAsSeries(r_d1, true);
      r_sc.nd1 = (sd >= 1) ? MathMax(0, CopyRates(_Symbol, PERIOD_D1, sd, 30, r_d1)) : 0;
     }
   //--- M5 indicators, Hurst, SMT, structure / patterns / fast zones
   double h = HurstR(rM1, i, HURST_WIN);
   if(h > 0.0) L_hurst = h;
   r_sc.rsi5 = Buf(hRSI_5, s5);
   for(int j = 0; j < 4; j++) { r_sc.s10[j] = Buf(hS10_5, s5 + j); r_sc.s20[j] = Buf(hS20_5, s5 + j); }
   r_sc.s200 = Buf(hS200_5, s5);
   SmtCalc(te, r_m5, r_sc.n5, r_sc.smtB, r_sc.smtS);
   Analyze(r_sc, r_m5, r_m15, r_h4, r_d1, r_F, r_PL, te);
   L_ok = (L_a5 > 0.0 && L_a15 > 0.0);
   return L_ok;
  }

// A replayed scalp, managed the EA's way (spread included):
//  2 ATR against before the trail starts = hedge -> y 0, R -2;
//  0.6 ATR in profit = trail on, then the NORMAL trail books it -> y 1, R = booked profit / ATR;
//  4 hours over: trailing -> y 1 (R = open profit), never started -> y 0 (R = open result). -1 = too recent.
int SimTrade(const int i, const int d, const double a5, const double pt, double &R)
  {
   R = 0.0;
   if(a5 <= 0.0) return -1;
   double entry = (d > 0) ? rM1[i].close + rM1[i].spread * pt : rM1[i].close;   // buy at ask, sell at bid
   int    last  = MathMin(rN - 1, i + LEARN_HORIZON);
   bool   on    = false;
   double pkv   = 0.0;
   for(int j = i + 1; j <= last; j++)
     {
      double sp  = rM1[j].spread * pt;
      double fav = (d > 0) ? rM1[j].high - entry : entry - (rM1[j].low + sp);
      double adv = (d > 0) ? entry - rM1[j].low : (rM1[j].high + sp) - entry;
      if(!on)
        {
         if(adv >= HEDGE_ATR * a5) { R = -HEDGE_ATR; return 0; }       // hedge first (both in one candle = worst case)
         if(fav >= TRAIL_START * a5) { on = true; pkv = fav; }
         continue;
        }
      double lvl = MathMax(pkv - MathMax(TRAIL_NORMAL * a5, TRAIL_NORMAL_PK * pkv), MathMin(TRAIL_LOCK * a5, 0.5 * pkv));
      if(-adv <= lvl) { R = lvl / a5; return 1; }                   // worst price of the candle first
      if(fav > pkv) pkv = fav;
     }
   double cl = (d > 0) ? rM1[last].close - entry : entry - (rM1[last].close + rM1[last].spread * pt);
   if(on) { R = cl / a5; return 1; }
   if(i + LEARN_HORIZON <= rN - 1) { R = cl / a5; return 0; }
   return -1;
  }

void AddSample(const double &x[], const int y, const double r, const bool hp)
  {
   if(S_n >= SAMPLES_MAX) return;
   if(S_n >= ArraySize(S_y))
     {
      int nz = S_n + 2000;
      ArrayResize(S_y, nz);
      ArrayResize(S_r, nz);
      ArrayResize(S_hp, nz);
      ArrayResize(S_x, nz);
     }
   for(int k = 0; k < NF; k++) S_x[S_n][k] = x[k];
   S_y[S_n]  = y;
   S_r[S_n]  = r;
   S_hp[S_n] = hp ? 1 : 0;
   S_n++;
  }

void LearnScan(void)
  {
   uint   t0 = GetTickCount();
   double pt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   while(L_i < rN && GetTickCount() - t0 < LEARN_SLICE_MS)
     {
      int i = L_i;
      L_i++;
      MqlRates k = rM1[i];
      KfStep(L_kf, k.close);                                  // Kalman runs over every candle
      //--- daily VWAP up to this candle
      long dn = DayNum(k.time);
      if(dn != L_day) { L_day = dn; L_pv = 0.0; L_v = 0.0; }
      L_pv += (k.high + k.low + k.close) / 3.0 * (double)k.tick_volume;
      L_v  += (double)k.tick_volume;
      if(i < LEARN_WARM || i >= rN - 1) continue;
      datetime te = k.time + 60;                              // live checks this candle when the next one opens
      //--- spike pause: starts on a spike, ends when volatility is normal again (min 5, max 15 min)
      double ref = (rA1[i - 1] > 0.0) ? rA1[i - 1] : rA1[i];
      if(ref > 0.0 && k.high - k.low > SPIKE_ATR * ref) { L_pause = te + PAUSE_SEC; L_spT = te; L_spRef = ref; }
      else if(te < L_pause && te >= L_spT + PAUSE_MIN_SEC && L_spRef > 0.0)
        {
         bool calm = true;
         for(int j = 0; j < 3; j++) if(rM1[i - j].high - rM1[i - j].low > SPIKE_CALM * L_spRef) { calm = false; break; }
         if(calm) L_pause = 0;
        }
      if(te < L_pause) continue;
      if(FridayWindow(te)) continue;                          // Friday close window: no new scalps
      if(!ReplayHTF(te, i) || L_dir == 0) continue;
      if(!((L_dir > 0) ? (k.close > k.open) : (k.close < k.open))) continue;
      if(rA1[i] <= 0.0) continue;
      //--- slow zones as the live EA had them this hour
      datetime h1 = (datetime)((long)te - (long)te % 3600);
      if(h1 != L_h1)
        {
         L_h1 = h1;
         int s15 = ClosedShift(PERIOD_M15, h1);
         BuildLevels(r_L, r_TL, h1, (s15 >= 1) ? Buf(hATR_15, s15) : 0.0);
        }
      double vw = (L_v > 0.0) ? L_pv / L_v : 0.0;
      BuildAll(r_Z, r_L, r_F, r_TL, r_PL, vw, k.close, te);
      //--- the same context the live EA builds
      for(int j = 0; j < 60; j++) { r_sc.b[j] = rM1[i - j]; r_sc.rsi[j] = rRsi[i - j]; }
      r_sc.nrsi = 60;
      for(int j = 0; j < 4; j++) { r_sc.mcd[j] = rMcd[i - j]; r_sc.msg[j] = rMsg[i - j]; }
      r_sc.nmac  = 4;
      r_sc.d     = L_dir;
      r_sc.lvl   = L_lvl;
      r_sc.a1    = rA1[i];
      r_sc.a5    = L_a5;
      r_sc.a15   = L_a15;
      r_sc.e9m1  = rE9[i];
      r_sc.gs    = L_gs;
      r_sc.gf    = L_gf;
      r_sc.h1d   = L_h1d;
      r_sc.vwap  = vw;
      r_sc.ks    = L_kf.s / rA1[i];
      r_sc.hurst = L_hurst;
      r_sc.spr   = k.spread * pt;
      string tags = "";
      bool   hp   = false;
      double x[NF];
      ArrayInitialize(x, 0.0);
      EvalCore(r_sc, r_m5, r_m15, r_Z, tags, hp, x);
      if(tags == "") continue;
      double R = 0.0;
      int    y = SimTrade(i, L_dir, L_a5, pt, R);
      if(y < 0) continue;
      AddSample(x, y, R, hp);
     }
   if(L_i < rN) return;
   ArrayFree(rM1); ArrayFree(rE9); ArrayFree(rRsi); ArrayFree(rA1); ArrayFree(rMcd); ArrayFree(rMsg);
   T_ph = 0;
   L_state = 3;
  }

void LrInit(const int to)
  {
   ArrayInitialize(t_w, 0.0);
   double w = 0.0;
   for(int s = 0; s < to; s++) w += S_y[s];
   double b = Clip(w / MathMax(1.0, (double)to), 0.02, 0.98);
   t_w[NF] = MathLog(b / (1.0 - b));
  }

// One full-batch gradient step of the logistic regression on samples [0, to).
void GDEpoch(const int to)
  {
   double gr[NF + 1];
   ArrayInitialize(gr, 0.0);
   for(int s = 0; s < to; s++)
     {
      double zz = t_w[NF];
      for(int k = 0; k < NF; k++) zz += t_w[k] * T_z[s][k];
      double e = Sig(zz) - S_y[s];
      for(int k = 0; k < NF; k++) gr[k] += e * T_z[s][k];
      gr[NF] += e;
     }
   double n = MathMax(1.0, (double)to);
   for(int k = 0; k < NF; k++) t_w[k] -= LR_RATE * (gr[k] / n + LR_L2 * t_w[k]);
   t_w[NF] -= LR_RATE * gr[NF] / n;
  }

// Test on the newest 20% (never seen in training): does the AI beat the plain win rate?
void LrValidate(void)
  {
   double w = 0.0;
   for(int s = 0; s < T_ntr; s++) w += S_y[s];
   double base = Clip(w / MathMax(1.0, (double)T_ntr), 0.02, 0.98);
   double ll = 0.0, llb = 0.0;
   int    nv = 0, vw = 0, tn = 0, tw = 0;
   for(int s = T_ntr; s < S_n; s++)
     {
      double zz = t_w[NF];
      for(int k = 0; k < NF; k++) zz += t_w[k] * T_z[s][k];
      double p = Clip(Sig(zz), 1e-6, 1.0 - 1e-6);
      int    y = S_y[s];
      ll  -= (y == 1) ? MathLog(p) : MathLog(1.0 - p);
      llb -= (y == 1) ? MathLog(base) : MathLog(1.0 - base);
      nv++;
      vw += y;
      if(p >= base + HP_EDGE) { tn++; tw += y; }
     }
   t_ok    = (nv >= 100 && ll < 0.995 * llb);
   t_lift  = (llb > 0.0) ? (llb - ll) / llb * 100.0 : 0.0;
   t_vAll  = (nv > 0) ? (double)vw / nv : 0.0;
   t_vTop  = (tn > 0) ? (double)tw / tn : 0.0;
   t_vTopN = tn;
  }

void OnnxTryLoad(void)
  {
   if(g_onnx != INVALID_HANDLE) { OnnxRelease(g_onnx); g_onnx = INVALID_HANDLE; }
   string f = "DDR\\" + SymSafe() + "_model.onnx";
   if(!FileIsExist(f, FILE_COMMON)) return;
   long h = OnnxCreate(f, ONNX_COMMON_FOLDER);
   if(h == INVALID_HANDLE)
     {
      PrintFormat("ONNX model %s could not be loaded (%d) - built-in AI only.", f, GetLastError());
      return;
     }
   const ulong ish[] = {1, NF};
   const ulong osh[] = {1, 2};
   if(OnnxGetInputCount(h) != 1 || OnnxGetOutputCount(h) != 1 || !OnnxSetInputShape(h, 0, ish) || !OnnxSetOutputShape(h, 0, osh))
     {
      PrintFormat("ONNX model %s does not fit the %d features (%d) - train it again with DDR_TrainONNX.py. Built-in AI only.", f, NF, GetLastError());
      OnnxRelease(h);
      return;
     }
   g_onnx = h;
   PrintFormat("ONNX model loaded: Common\\Files\\%s", f);
  }

void LearnDone(void)
  {
   ArrayFree(S_x); ArrayFree(S_y); ArrayFree(S_r); ArrayFree(S_hp);
   S_n = 0;
   OnnxTryLoad();
   L_state = 0;
  }

// The new results replace the old ones in one step; then the samples are saved for the ONNX trainer.
void LearnCommit(void)
  {
   ArrayCopy(g_w, t_w);
   ArrayCopy(g_mu, t_mu);
   ArrayCopy(g_sd, t_sd);
   ArrayCopy(g_tagR, t_tagR);
   ArrayCopy(g_tagN, t_tagN);
   g_mOk = t_ok; g_base = t_base; g_samples = S_n;
   g_hpR = t_hpR; g_hpN = t_hpN;
   g_W = t_W; g_L2 = t_L;
   g_lift = t_lift; g_vAll = t_vAll; g_vTop = t_vTop; g_vTopN = t_vTopN;
   ArrayFree(T_z);
   T_ph = 0;
   PrintFormat("Learning done: %d signals, plain win rate %.1f%%, 5X rule %.1f%% (n %d), Kelly W %.2f / L %.2f ATR. AI %s (test: %+.1f%% vs plain rate, top picks %.0f%% of %d vs %.0f%%).",
               S_n, g_base * 100.0, g_hpR * 100.0, g_hpN, g_W, g_L2, (g_mOk ? "ON" : "no edge - setup stats used"),
               g_lift, g_vTop * 100.0, g_vTopN, g_vAll * 100.0);
   //--- samples for the optional ONNX model (MT5\Python\DDR_TrainONNX.py)
   E_i = 0;
   E_h = INVALID_HANDLE;
   if(!MQLInfoInteger(MQL_TESTER) && S_n > 0)
     {
      FolderCreate("DDR", FILE_COMMON);
      E_h = FileOpen("DDR\\" + SymSafe() + "_samples.csv", FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(E_h != INVALID_HANDLE)
        {
         string hd = "";
         for(int k = 0; k < NF; k++) hd += "f" + IntegerToString(k) + ",";
         FileWriteString(E_h, hd + "label\r\n");
        }
     }
   if(E_h != INVALID_HANDLE) L_state = 4;
   else                      LearnDone();
  }

void LearnTrain(void)
  {
   uint t0 = GetTickCount();
   if(T_ph == 0)
     {
      //--- plain win rates: all signals, every setup tag, the 5X rule (smoothed toward the base rate)
      int    w = 0, hn = 0, hw = 0, nl = 0;
      double rw = 0.0, rl = 0.0;
      int    tn[NT], tw[NT];
      ArrayInitialize(tn, 0);
      ArrayInitialize(tw, 0);
      for(int s = 0; s < S_n; s++)
        {
         w += S_y[s];
         if(S_y[s] == 1) rw += S_r[s];
         else            { rl -= S_r[s]; nl++; }
         if(S_hp[s] == 1) { hn++; hw += S_y[s]; }
         for(int t = 0; t < NT; t++) if(S_x[s][NC + t] > 0.5) { tn[t]++; tw[t] += S_y[s]; }
        }
      t_base = (S_n > 0) ? (double)w / S_n : 0.0;
      for(int t = 0; t < NT; t++) { t_tagN[t] = tn[t]; t_tagR[t] = (tw[t] + 10.0 * t_base) / (tn[t] + 10.0); }
      t_hpN = hn;
      t_hpR = (hw + 10.0 * t_base) / (hn + 10.0);
      //--- Kelly: average win / loss of the replayed trail (x ATR M5), guarded
      t_W = (w > 0)  ? MathMax(0.05, rw / w)  : 0.0;
      t_L = (nl > 0) ? MathMax(0.25, rl / nl) : 0.0;
      t_ok = false; t_lift = 0.0; t_vAll = 0.0; t_vTop = 0.0; t_vTopN = 0;
      if(S_n < LEARN_MIN_N || w == 0 || w == S_n) { LearnCommit(); return; }   // too few / one-sided: stats only
      //--- standardize the features
      for(int k = 0; k < NF; k++)
        {
         double m = 0.0, q = 0.0;
         for(int s = 0; s < S_n; s++) m += S_x[s][k];
         m /= S_n;
         for(int s = 0; s < S_n; s++) q += (S_x[s][k] - m) * (S_x[s][k] - m);
         t_mu[k] = m;
         t_sd[k] = MathMax(MathSqrt(q / S_n), 1e-6);
        }
      ArrayResize(T_z, S_n);
      for(int s = 0; s < S_n; s++)
         for(int k = 0; k < NF; k++) T_z[s][k] = (S_x[s][k] - t_mu[k]) / t_sd[k];
      T_ntr = (int)(S_n * 0.8);
      LrInit(T_ntr);
      T_ep = 0;
      T_ph = 1;                                               // phase 1: train on the older 80%
      return;
     }
   int to = (T_ph == 1) ? T_ntr : S_n;
   while(T_ep < LR_EPOCHS && GetTickCount() - t0 < LEARN_SLICE_MS) { GDEpoch(to); T_ep++; }
   if(T_ep < LR_EPOCHS) return;
   if(T_ph == 1)
     {
      LrValidate();                                           // test on the newest 20%
      LrInit(S_n);
      T_ep = 0;
      T_ph = 2;                                               // phase 2: final model on everything
      return;
     }
   LearnCommit();
  }

void LearnExport(void)
  {
   uint t0 = GetTickCount();
   while(E_i < S_n && GetTickCount() - t0 < LEARN_SLICE_MS)
     {
      string ln = "";
      for(int k = 0; k < NF; k++) ln += DoubleToString(S_x[E_i][k], 4) + ",";
      FileWriteString(E_h, ln + IntegerToString(S_y[E_i]) + "\r\n");
      E_i++;
     }
   if(E_i < S_n) return;
   FileClose(E_h);
   E_h = INVALID_HANDLE;
   LearnDone();
  }

void LearnStep(void)
  {
   if(L_state == 1)
     {
      if(TimeCurrent() < L_next) return;
      if(!LearnLoad()) { L_next = TimeCurrent() + 30; return; }
      L_dayDone = DayNum(TimeCurrent());
      L_failMsg = false;
      L_state = 2;
      return;
     }
   if(L_state == 2)      LearnScan();
   else if(L_state == 3) LearnTrain();
   else if(L_state == 4) LearnExport();
  }
//+------------------------------------------------------------------+
//| Management (one action per tick, re-read next tick)              |
//+------------------------------------------------------------------+
// Real result of the last close: profit + swap + commission + fee of the closing deal
// (+ the opening commission when asked). Estimate while the deal is not in history yet.
double LastCloseNet(const double fallback, const double openComm)
  {
   ulong deal = trade.ResultDeal();
   if(deal == 0 || !HistoryDealSelect(deal)) return fallback;
   return HistoryDealGetDouble(deal, DEAL_PROFIT) + HistoryDealGetDouble(deal, DEAL_SWAP) +
          HistoryDealGetDouble(deal, DEAL_COMMISSION) + HistoryDealGetDouble(deal, DEAL_FEE) + openComm;
  }

// Close v lots of position i (all of it when v covers it). real = money it really made / lost.
bool CloseVol(const int i, const double v, const string why, const bool addOpenComm, double &real)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0.0) st = 0.01;
   bool   full = (v >= g_p[i].vol - st * 0.5);
   double part = full ? g_p[i].vol : v;
   double cpl  = CommPerLot(g_p[i].pid);
   double est  = (g_p[i].money / g_p[i].vol + ((g_p[i].kind == 0) ? (addOpenComm ? 2.0 : 1.0) * cpl : 0.0)) * part;
   bool ok = full ? CloseFull(g_p[i].tk, why) : ClosePart(g_p[i].tk, part, why);
   if(!ok) return false;
   real = LastCloseNet(est, addOpenComm ? cpl * part : 0.0);
   if(full) DelGV(g_p[i].tk);
   return true;
  }

// Book a whole trade into the pool.
bool Book(const int i, const string why)
  {
   if(Cooling(g_p[i].tk)) return false;
   double real = 0.0;
   if(!CloseVol(i, g_p[i].vol, why, true, real)) return false;
   PoolAdd(real);
   if(real >= 0.0) DayAdd("DB", real); else DayAdd("DR", -real);
   g_last = StringFormat("%s: #%I64u %+.2f -> pool", why, g_p[i].tk, real);
   return true;
  }

// Book an unhedged scalp; one that never needed a hedge counts as a clean win.
bool BookScalp(const int i, const string why)
  {
   ulong tk    = g_p[i].tk;
   bool  clean = !GlobalVariableCheck(GK("A", tk));
   if(!Book(i, why)) return false;
   if(clean) LiveResult(tk, 1);
   return true;
  }

// Scalp 2 ATR against -> one same-lot hedge.
bool ScalpHedges(void)
  {
   if(g_halted || g_atr5 <= 0.0) return false;
   double bid = Bid(), ask = Ask();
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].hIdx >= 0) continue;
      double anchor  = GGet(GK("A", g_p[i].tk), g_p[i].open);
      double against = (g_p[i].dir > 0) ? anchor - bid : ask - anchor;
      if(against < HEDGE_ATR * g_atr5) continue;
      bool  first = !GlobalVariableCheck(GK("A", g_p[i].tk));   // its first hedge = a live "loss" for learning
      ulong htk = SendOne(InpMagic, -g_p[i].dir, g_p[i].vol, "DDRH" + IntegerToString((long)g_p[i].tk), false);
      if(htk == 0) continue;
      GSet(GK("H", htk), (double)g_p[i].tk);
      GlobalVariableDel(GK("P", htk));
      GlobalVariableDel(GK("P", g_p[i].tk));          // the scalp's trail restarts after the hedge
      if(first) LiveResult(g_p[i].tk, 0);
      g_last = StringFormat("hedge %.2f for #%I64u (%.2f against)", g_p[i].vol, g_p[i].tk, against);
      Print(g_last);
      return true;
     }
   return false;
  }

// Pool -> cut the OLDEST losing trade: other trades on the symbol, the DD hedge, or a scalp whose
// hedge was already booked (anchor set). A fresh scalp is never cut - it gets its own trail / hedge.
int OldestLoser(void)
  {
   int o = -1;
   for(int i = 0; i < g_n; i++)
     {
      bool cand = (g_p[i].kind == 0) || (g_p[i].kind == 3) ||
                  (g_p[i].kind == 1 && g_p[i].hIdx < 0 && GlobalVariableCheck(GK("A", g_p[i].tk)));
      if(!cand || g_p[i].money >= 0.0 || g_p[i].vol <= 0.0 || Cooling(g_p[i].tk)) continue;
      if(o < 0 || g_p[i].tmsc < g_p[o].tmsc) o = i;
     }
   return o;
  }

bool PayDown(void)
  {
   double pool = Pool();
   if(pool <= 0.0) return false;
   int o = OldestLoser();
   if(o < 0) return false;
   double lpl = -g_p[o].money / g_p[o].vol;                   // loss per lot
   if(g_p[o].kind == 0) lpl -= CommPerLot(g_p[o].pid);        // + its closing commission
   if(lpl <= 0.0) return false;
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(st <= 0.0) st = 0.01;
   double vol = g_p[o].vol;
   double v = FloorLot(pool / (lpl * 1.02));                  // 2% kept for slippage
   if(v < mn - 1e-9) return false;                            // pool too small yet
   if(v >= vol - st * 0.5) v = vol;
   else if(vol - v < mn - 1e-9)
     {
      v = FloorLot(vol - mn);                                 // leave a valid remainder
      if(v < mn - 1e-9) return false;
     }
   double real = 0.0;
   if(!CloseVol(o, v, "recovery cut", false, real)) return false;
   PoolAdd(real);
   if(real < 0.0) DayAdd("DR", -real); else DayAdd("DB", real);
   g_last = StringFormat("recovery: cut %.2f of oldest #%I64u (%.2f loss paid)", v, g_p[o].tk, -real);
   Print(g_last);
   return true;
  }

// Scalp + its hedge. Net in profit -> both closed. Locked in loss -> the pool left after the
// older losers pays it down, the same lots from both legs (profit leg first), so the day stays >= 0.
bool GroupExit(void)
  {
   double pool = Pool();
   int    ol   = OldestLoser();
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(st <= 0.0) st = 0.01;
   for(int i = 0; i < g_n; i++)
     {
      int h = g_p[i].hIdx;
      if(g_p[i].kind != 1 || h < 0 || Cooling(g_p[i].tk) || Cooling(g_p[h].tk)) continue;
      double v      = MathMin(g_p[i].vol, g_p[h].vol);                  // the same lots from both legs
      double perLot = g_p[i].money / g_p[i].vol + g_p[h].money / g_p[h].vol;
      if(perLot <= 0.0)
        {
         double avail = (ol < 0 || g_p[ol].tmsc > g_p[i].tmsc) ? pool : 0.0;   // older losers are paid first
         double lpl   = -perLot;
         if(avail <= 0.0 || lpl <= 0.0) continue;
         double can = FloorLot(avail / (lpl * 1.02));
         if(can < mn - 1e-9) continue;
         if(can < v - st * 0.5)
           {
            v = can;
            if(g_p[i].vol - v < mn - 1e-9 || g_p[h].vol - v < mn - 1e-9)      // both legs keep a valid rest
              {
               v = FloorLot(MathMin(g_p[i].vol, g_p[h].vol) - mn);
               if(v < mn - 1e-9) continue;
              }
           }
        }
      int a = (g_p[i].money / g_p[i].vol >= g_p[h].money / g_p[h].vol) ? i : h;   // profit leg first
      int b = (a == i) ? h : i;
      double va = (g_p[a].vol - v < mn - 1e-9) ? g_p[a].vol : v;          // a rest below the minimum lot goes too
      double vb = (g_p[b].vol - v < mn - 1e-9) ? g_p[b].vol : v;
      double ra = 0.0, rb = 0.0;
      if(!CloseVol(a, va, "group exit", true, ra)) return false;
      PoolAdd(ra);
      if(ra >= 0.0) DayAdd("DB", ra); else DayAdd("DR", -ra);
      if(!CloseVol(b, vb, "group exit", true, rb))
        {
         if(g_p[a].vol - va <= st * 0.5)                     // a is gone: b stands alone, anchored (pool cuts it later)
           {
            GlobalVariableDel(GK("H", g_p[b].tk));
            GSet(GK("A", g_p[b].tk), (g_p[b].dir > 0) ? Bid() : Ask());
           }
         return true;                                        // else the pair stays linked; retried after the cooldown
        }
      PoolAdd(rb);
      if(rb >= 0.0) DayAdd("DB", rb); else DayAdd("DR", -rb);
      //--- one leg left over (unequal lots): unlink it and anchor it
      bool aLeft = (g_p[a].vol - va > st * 0.5), bLeft = (g_p[b].vol - vb > st * 0.5);
      if(aLeft != bLeft)
        {
         int r = aLeft ? a : b;
         GlobalVariableDel(GK("H", g_p[r].tk));
         GSet(GK("A", g_p[r].tk), (g_p[r].dir > 0) ? Bid() : Ask());
        }
      g_last = StringFormat("group exit #%I64u + hedge: %.2f lots, %+.2f", g_p[i].tk, v, ra + rb);
      Print(g_last);
      return true;
     }
   return false;
  }

// Scalp hedges and the shield trail and book in profit.
bool HedgeTrails(void)
  {
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind == 2 && TrailHit(g_p[i], g_atr5))
        {
         ulong par = g_p[i].parent;
         int   o   = -1;
         for(int j = 0; j < g_n; j++) if(g_p[j].tk == par) { o = j; break; }
         if(!Book(i, "hedge booked")) return false;
         if(o >= 0) GSet(GK("A", par), (g_p[o].dir > 0) ? Bid() : Ask());   // next hedge needs a fresh move
         return true;
        }
      if(g_p[i].kind == 3 && TrailHit(g_p[i], g_atr15))
        {
         if(!Book(i, "shield booked")) return false;
         GSet(GS("SHC"), (double)(TimeCurrent() + SHIELD_COOL_SEC));
         return true;
        }
     }
   return false;
  }

// A shield that went away any other way (pool cut, closed by hand) also starts the cooldown.
void ShieldTrack(void)
  {
   static bool had = false;
   bool has = false;
   for(int i = 0; i < g_n; i++) if(g_p[i].kind == 3) { has = true; break; }
   if(had && !has && GGet(GS("SHC"), 0.0) < (double)TimeCurrent()) GSet(GS("SHC"), (double)(TimeCurrent() + SHIELD_COOL_SEC));
   had = has;
  }

int ShieldCoolMin(void)
  {
   double until = GGet(GS("SHC"), 0.0);
   return (until > (double)TimeCurrent()) ? (int)((until - (double)TimeCurrent()) / 60.0) + 1 : 0;
  }

// TREND SHIELD: this symbol in floating loss and price moving hard against the net position
// (Kalman >= 0.30 + Hurst >= 0.55 + EMA trend the same way) -> 60% of the net lot on the trend side.
// Also at account DD >= 15% (trend side only). One at a time, cooldown after it is gone.
bool OpenShield(void)
  {
   if(g_halted || TimeCurrent() < g_pauseUntil) return false;
   string nw = "";
   if(NewsPhase(nw) > 0) return false;
   for(int i = 0; i < g_n; i++) if(g_p[i].kind == 3) return false;
   if(ShieldCoolMin() > 0) return false;
   double net = 0.0, sym = 0.0;
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind < 0) continue;                           // another DDRecovery chart's trades: not ours
      net += g_p[i].dir * g_p[i].vol;
      sym += g_p[i].money;
     }
   if(sym >= 0.0 || MathAbs(net) < 1e-9) return false;        // DD comes from other symbols / nothing to shield
   int hdir = (net > 0.0) ? -1 : 1;
   if(g_tDir != hdir) return false;                            // trend side only
   bool dd = (DDPct() >= DPH_DD);
   bool mv = (g_ks * hdir >= KAL_SHIELD && g_hurst >= HURST_HI);
   if(!dd && !mv) return false;
   double v = FloorLot(MathAbs(net) * DPH_PCT);
   if(v < SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN)) return false;
   if(!SendSplit(InpMagic + 1, hdir, v, mv ? "DDR|SHIELD" : "DDR|DDHEDGE", false)) return false;
   g_last = StringFormat("shield %s %.2f (%s, net %.2f lots, Kalman %.2f, Hurst %.2f, DD %.1f%%)", (hdir > 0 ? "BUY" : "SELL"), v,
                         mv ? "strong move against" : "DD", net, g_ks, g_hurst, DDPct());
   Print(g_last);
   return true;
  }

// Unhedged scalps: smart trail, book in profit.
bool ScalpTrails(void)
  {
   for(int i = 0; i < g_n; i++)
      if(g_p[i].kind == 1 && g_p[i].hIdx < 0 && TrailHit(g_p[i], g_atr5)) return BookScalp(i, "scalp booked");
   return false;
  }

// First-Last: newest other trade in profit, its trail hit -> book it into the pool (pool cuts the oldest loser).
bool FirstLast(void)
  {
   int nw = -1;
   for(int i = 0; i < g_n; i++) if(g_p[i].kind == 0 && (nw < 0 || g_p[i].tmsc > g_p[nw].tmsc)) nw = i;
   if(nw < 0 || g_p[nw].money <= 0.0) return false;
   bool loser = false;
   for(int i = 0; i < g_n; i++) if(i != nw && g_p[i].kind == 0 && g_p[i].money < 0.0) { loser = true; break; }
   if(!loser) return false;                                   // nothing to recover: leave it to its own EA
   DP q = g_p[nw];                                            // judged net of open + close commission
   q.money += 2.0 * CommPerLot(q.pid) * q.vol;
   if(!TrailHit(q, g_atr5)) return false;
   return Book(nw, "first-last");
  }

// A high-impact news is due: winning scalps are booked before it.
bool NewsBook(void)
  {
   string nw = "";
   if(NewsPhase(nw) != 1) return false;
   for(int i = 0; i < g_n; i++)
      if(g_p[i].kind == 1 && g_p[i].hIdx < 0 && g_p[i].money > 0.0 && g_p[i].dist > 0.0) return BookScalp(i, "news ahead");
   return false;
  }

// Friday evening (symbols that close for the weekend): winning scalps are booked, no weekend gap on them.
// Losing scalps, hedges and the shield stay (they protect each other over the weekend).
bool FridayBook(void)
  {
   if(!FridayWindow(TimeCurrent())) return false;
   for(int i = 0; i < g_n; i++)
      if(g_p[i].kind == 1 && g_p[i].hIdx < 0 && g_p[i].money > 0.0 && g_p[i].dist > 0.0) return BookScalp(i, "weekend close");
   return false;
  }

bool Manage(void)
  {
   ShieldTrack();
   if(ScalpHedges()) return true;      // protection first
   if(PayDown())     return true;      // fast recovery
   if(GroupExit())   return true;
   if(HedgeTrails()) return true;
   if(OpenShield())  return true;
   if(ScalpTrails()) return true;
   if(FirstLast())   return true;
   if(NewsBook())    return true;
   if(FridayBook())  return true;
   return false;
  }

void MaxDDCheck(void)
  {
   if(g_halted || InpMaxDD <= 0.0 || DDPct() < InpMaxDD) return;
   PrintFormat("MAX DD %.2f%% >= %.2f%%: closing this EA's trades, EA stopped until reloaded.", DDPct(), InpMaxDD);
   for(int i = 0; i < g_n; i++)
      if(g_p[i].kind > 0 && CloseFull(g_p[i].tk, "Max DD")) DelGV(g_p[i].tk);
   g_halted = true;
   g_last = "Max DD hit - stopped";
  }

//+------------------------------------------------------------------+
//| Panel                                                            |
//+------------------------------------------------------------------+
bool CanDraw(void) { return (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE)); }

void CreatePanel(void)
  {
   if(!CanDraw()) return;
   string bg = OBJ + "BG";
   if(ObjectFind(0, bg) < 0) ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, 8);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, 22);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 740);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, 17 * PANEL_LINES + 12);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'18,22,30');
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
   for(int i = 0; i < PANEL_LINES; i++)
     {
      string nm = OBJ + IntegerToString(i);
      if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, 16);
      ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, 28 + i * 17);
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_COLOR, clrWhiteSmoke);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetString(0, nm, OBJPROP_TEXT, " ");
     }
  }

void PL(const int i, const string txt, const color clr)
  {
   string nm = OBJ + IntegerToString(i);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
  }

string AiShort(void)
  {
   string s = StringFormat("%d signals, win %.0f%%", g_samples, g_base * 100.0);
   if(g_mOk) s += StringFormat(" | AI ON: test %+.1f%%, top picks %.0f%% (n %d)", g_lift, g_vTop * 100.0, g_vTopN);
   else      s += " | AI no edge -> setup stats";
   if(g_onnx != INVALID_HANDLE) s += " | ONNX ON";
   return s;
  }

string AiLine(void)
  {
   string old = (g_base > 0.0) ? " | " + AiShort() : "";
   if(L_state == 1) return "AI       : loading history ..." + old;
   if(L_state == 2)
     {
      int tot = rN - LEARN_WARM, done = L_i - LEARN_WARM;
      return StringFormat("AI       : learning - replay %d%%", (tot > 0) ? MathMax(0, done) * 100 / tot : 0) + old;
     }
   if(L_state == 3)
     {
      int pc = (T_ph == 0) ? 0 : ((T_ph - 1) * LR_EPOCHS + T_ep) * 100 / (2 * LR_EPOCHS);
      return StringFormat("AI       : training model %d%%", pc) + old;
     }
   if(L_state == 4)    return "AI       : saving samples for ONNX ..." + old;
   if(g_base <= 0.0)   return "AI       : -";
   return "AI       : " + AiShort();
  }

void UpdatePanel(void)
  {
   if(!CanDraw()) return;
   static uint last = 0;
   uint now = GetTickCount();
   if(now - last < 500) return;
   last = now;

   int    ns = 0, nh = 0, nd = 0;
   double sl = 0, sNet = 0, dl = 0, dNet = 0, mb = 0, ms = 0, mNet = 0;
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind == 1) { ns++; sl += g_p[i].vol; sNet += g_p[i].money; }
      if(g_p[i].kind == 2) { nh++; sNet += g_p[i].money; }
      if(g_p[i].kind == 3) { nd++; dl += g_p[i].vol; dNet += g_p[i].money; }
      if(g_p[i].kind == 0) { if(g_p[i].dir > 0) mb += g_p[i].vol; else ms += g_p[i].vol; mNet += g_p[i].money; }
     }
   //--- nearest zones above / below
   double px = Bid(), up = DBL_MAX, dn = -DBL_MAX;
   string upN = "-", dnN = "-";
   for(int i = 0; i < g_Z.n; i++)
     {
      if(g_Z.p[i] > px && g_Z.p[i] < up) { up = g_Z.p[i]; upN = g_Z.nm[i]; }
      if(g_Z.p[i] < px && g_Z.p[i] > dn) { dn = g_Z.p[i]; dnN = g_Z.nm[i]; }
     }
   string tr = "NO TREND";
   if(g_tDir != 0)
     {
      tr  = (g_tDir > 0) ? "BUY " : "SELL ";
      tr += (g_tLvl == 2) ? "STRONG (5X rule ready)" : "NORMAL";
     }
   int    pauseMin = (TimeCurrent() < g_pauseUntil) ? (int)((g_pauseUntil - TimeCurrent()) / 60) + 1 : 0;
   string cur = AccountInfoString(ACCOUNT_CURRENCY);
   //--- maths
   string hs = (g_hurst > 0.0) ? StringFormat("%.2f %s", g_hurst, (g_hurst >= HURST_HI ? "trending" : (g_hurst <= HURST_LO ? "mean-rev" : "random"))) : "-";
   string ks = StringFormat("%+.2f %s", g_ks, (g_ks >= KAL_DIR ? "up" : (g_ks <= -KAL_DIR ? "down" : "flat")));
   string rv = (g_revDir != 0 && TimeCurrent() < g_revUntil) ? (g_revDir > 0 ? " | reversal UP seen" : " | reversal DOWN seen") : "";
   //--- live results and the best setup
   double lw = GGet(GS("LW"), 0.0), lh = GGet(GS("LH"), 0.0);
   string best = "-";
   double br   = -1.0;
   for(int t = 0; t < NT; t++)
      if(g_tagN[t] >= TAG_MIN_N && g_tagR[t] > br) { br = g_tagR[t]; best = StringFormat("%s %.0f%% (n %d)", TGN[t], br * 100.0, g_tagN[t]); }
   string hpS = (g_hpN >= TAG_MIN_N) ? StringFormat("%.0f%% (n %d)", g_hpR * 100.0, g_hpN) : "n/a";
   string nwTxt = "";
   int    nwPh  = NewsPhase(nwTxt);
   int    shc   = ShieldCoolMin();
   string kel   = (g_W > 0.0 && g_L2 > 0.0) ? StringFormat("Kelly    : W %.2f / L %.2f ATR (b %.2f) | last f %.2f -> lot x%.2f", g_W, g_L2, g_W / g_L2, g_lastF, g_lastM)
                                            : StringFormat("Kelly    : learning ... (1X until then) | last lot x%.2f", g_lastM);

   PL(0,  StringFormat("DD RECOVERY SCALPER v1.03  [%s]  %s", g_symTag, _Symbol), clrGold);
   PL(1,  "Trend    : " + tr + " | trail " + TrailMode(), (g_tDir > 0) ? clrDodgerBlue : (g_tDir < 0) ? clrOrange : clrSilver);
   PL(2,  "Maths    : Kalman " + ks + " | Hurst " + hs + rv, clrSilver);
   PL(3,  StringFormat("Scalps   : %d open %.2f lots | hedges %d | net %.2f", ns, sl, nh, sNet), sNet >= 0 ? clrLimeGreen : clrTomato);
   PL(4,  (nd > 0) ? StringFormat("Shield   : %d x %.2f lots | net %.2f", nd, dl, dNet)
                   : ((shc > 0) ? StringFormat("Shield   : cooldown %d min", shc)
                                : StringFormat("Shield   : ready (Kalman %.2f + Hurst %.2f against net, or DD %.0f%%)", KAL_SHIELD, HURST_HI, DPH_DD)), clrWhiteSmoke);
   PL(5,  StringFormat("Main     : buy %.2f / sell %.2f lots | net %.2f %s", mb, ms, mNet, cur), mNet >= 0 ? clrLimeGreen : clrTomato);
   PL(6,  StringFormat("Pool     : %.2f | Today booked +%.2f | recovered %.2f", Pool(), GGet(GS("DB"), 0.0), GGet(GS("DR"), 0.0)), clrLimeGreen);
   PL(7,  StringFormat("DD       : %.2f%% | Max DD %s", DDPct(), (InpMaxDD > 0.0 ? StringFormat("%.1f%%", InpMaxDD) : "OFF")),
          g_halted ? clrTomato : clrWhiteSmoke);
   string stt = g_state;
   if(FridayWindow(TimeCurrent())) stt = StringFormat("FRIDAY %d:00+ : no new scalps, winners booked (weekend)", FRI_HOUR);
   if(nwPh > 0)       stt = "NEWS PAUSE: " + nwTxt;
   if(pauseMin > 0)   stt = StringFormat("spike pause (max %d min, ends early when calm)", pauseMin);
   if(g_foreign > 0)  stt = StringFormat("WARNING: %d trades of another DDRecovery chart here", g_foreign);
   if(g_algoOff)      stt = "Algo Trading OFF - nothing sent";
   if(g_halted)       stt = "HALTED (Max DD)";
   PL(8,  "Status   : " + stt, (g_algoOff || g_halted || g_foreign > 0) ? clrTomato : (nwPh > 0 ? clrOrange : clrSilver));
   PL(9,  AiLine(), g_mOk ? clrAqua : clrSilver);
   PL(10, kel, clrSilver);
   PL(11, "Signal   : " + g_sig, clrSilver);
   PL(12, StringFormat("Live     : %.0f clean / %.0f hedged%s | best setup %s | 5X rule %s", lw, lh,
                       (lw + lh > 0.0 ? StringFormat(" (%.0f%%)", lw * 100.0 / (lw + lh)) : ""), best, hpS), clrSilver);
   PL(13, NewsLine(), (nwPh > 0) ? clrOrange : clrSilver);
   PL(14, (up < DBL_MAX)  ? StringFormat("Above    : %s %s (+%s)", upN, DoubleToString(up, _Digits), DoubleToString(up - px, _Digits)) : "Above    : -", clrSilver);
   PL(15, (dn > -DBL_MAX) ? StringFormat("Below    : %s %s (-%s)", dnN, DoubleToString(dn, _Digits), DoubleToString(px - dn, _Digits)) : "Below    : -", clrSilver);
   PL(16, "Last     : " + g_last, clrSilver);
   PL(17, StringFormat("Lot %.2f | 5X x%.1f (proven + Kelly) | Magic %I64d (+1 shield) | zones %d%s", InpLot, InpHighProbMult, InpMagic, g_Z.n,
                       (g_smt != "" ? " | SMT " + g_smt : "")), clrDimGray);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Init / Deinit                                                    |
//+------------------------------------------------------------------+
// Server time - GMT (whole half hours). In the Strategy Tester GMT is not known: a New-York-close server is assumed.
void GmtOffset(void)
  {
   if(MQLInfoInteger(MQL_TESTER)) { g_nyClose = true; return; }
   g_nyClose = false;
   g_gmtOff  = (long)MathRound(((double)TimeTradeServer() - (double)TimeGMT()) / 1800.0) * 1800;
  }

int OnInit(void)
  {
   if(InpLot <= 0.0 || InpHighProbMult < 1.0 || InpMaxDD < 0.0 || InpMaxDD >= 100.0 || InpMagic <= 0)
     {
      Print("Invalid inputs: Lot > 0, multiplier >= 1, Max DD 0..99, Magic > 0.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      Print("A HEDGING account is required.");
      return INIT_FAILED;
     }
   string up = _Symbol;
   StringToUpper(up);
   if(StringFind(up, "XAU") >= 0 || StringFind(up, "GOLD") >= 0)  { g_symTag = "GOLD"; g_round = 10.0; }
   else if(StringFind(up, "BTC") >= 0)                            { g_symTag = "BTC";  g_round = 1000.0; }
   else if(StringFind(up, "ETH") >= 0)                            { g_symTag = "ETH";  g_round = 50.0; }
   else if(StringFind(up, "USO") >= 0 || StringFind(up, "WTI") >= 0 || StringFind(up, "XTI") >= 0 || StringFind(up, "OIL") >= 0)
                                                                  { g_symTag = "OIL";  g_round = 1.0; }
   else
     {
      g_symTag = "OTHER";
      double p = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      g_round = (p > 0.0) ? MathPow(10.0, MathFloor(MathLog10(p)) - 1.0) : 0.0;
     }

   hE9_1   = iMA(_Symbol, PERIOD_M1, 9, 0, MODE_EMA, PRICE_CLOSE);
   hRSI_1  = iRSI(_Symbol, PERIOD_M1, 14, PRICE_CLOSE);
   hATR_1  = iATR(_Symbol, PERIOD_M1, 14);
   hMACD_1 = iMACD(_Symbol, PERIOD_M1, 12, 26, 9, PRICE_CLOSE);
   hE9_5   = iMA(_Symbol, PERIOD_M5, 9, 0, MODE_EMA, PRICE_CLOSE);
   hE21_5  = iMA(_Symbol, PERIOD_M5, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE50_5  = iMA(_Symbol, PERIOD_M5, 50, 0, MODE_EMA, PRICE_CLOSE);
   hATR_5  = iATR(_Symbol, PERIOD_M5, 14);
   hRSI_5  = iRSI(_Symbol, PERIOD_M5, 14, PRICE_CLOSE);
   hS10_5  = iMA(_Symbol, PERIOD_M5, 10, 0, MODE_SMA, PRICE_CLOSE);
   hS20_5  = iMA(_Symbol, PERIOD_M5, 20, 0, MODE_SMA, PRICE_CLOSE);
   hS200_5 = iMA(_Symbol, PERIOD_M5, 200, 0, MODE_SMA, PRICE_CLOSE);
   hE50_15 = iMA(_Symbol, PERIOD_M15, 50, 0, MODE_EMA, PRICE_CLOSE);
   hATR_15 = iATR(_Symbol, PERIOD_M15, 14);
   hE50_60 = iMA(_Symbol, PERIOD_H1, 50, 0, MODE_EMA, PRICE_CLOSE);
   if(hE9_1 == INVALID_HANDLE || hRSI_1 == INVALID_HANDLE || hATR_1 == INVALID_HANDLE || hMACD_1 == INVALID_HANDLE ||
      hE9_5 == INVALID_HANDLE || hE21_5 == INVALID_HANDLE || hE50_5 == INVALID_HANDLE || hATR_5 == INVALID_HANDLE ||
      hRSI_5 == INVALID_HANDLE || hS10_5 == INVALID_HANDLE || hS20_5 == INVALID_HANDLE || hS200_5 == INVALID_HANDLE ||
      hE50_15 == INVALID_HANDLE || hATR_15 == INVALID_HANDLE || hE50_60 == INVALID_HANDLE)
     {
      Print("Indicator handles failed, error ", GetLastError());
      return INIT_FAILED;
     }
   trade.SetDeviationInPoints((ulong)SLIPPAGE_PTS);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.LogLevel(LOG_LEVEL_ERRORS);
   ArraySetAsSeries(g_m5, true);
   ArraySetAsSeries(g_m15, true);
   ArraySetAsSeries(g_h4, true);
   ArraySetAsSeries(g_d1, true);
   g_halted = false;
   g_lastM1 = 0; g_lastH1 = 0; g_lastM5 = 0; g_pend = false; g_pauseUntil = 0; g_spT = 0; g_spRef = 0.0;
   g_ks = 0.0; g_hurst = -1.0; g_revDir = 0; g_revUntil = 0;
   g_L.n = 0; g_F.n = 0; g_TL.n = 0; g_PL.n = 0; g_Z.n = 0;
   g_sc.n5 = 0; g_sc.n15 = 0; g_sc.nh4 = 0; g_sc.nd1 = 0;
   GmtOffset();
   SmtInit();
   FridayInit();
   DayCheck();
   CleanupGV();
   CreatePanel();
   //--- news filter + learning run in the background on the timer
   NewsCurrencies();
   g_nwState = MQLInfoInteger(MQL_TESTER) ? -2 : 0;
   g_nwNext  = 0;
   L_state   = 1;                                             // first learning run shortly after start
   L_next    = TimeCurrent() + 3;
   L_warned  = false;
   L_failMsg = false;
   OnnxTryLoad();
   EventSetMillisecondTimer(TIMER_MS);
   PrintFormat("DDRecoveryScalperEA v1.03 on %s [%s]: lot %.2f, 5X x%.1f (proven + Kelly), Max DD %s, magic %I64d, SMT %s, Friday rule %s. Learning starts in the background.",
               _Symbol, g_symTag, InpLot, InpHighProbMult, (InpMaxDD > 0.0 ? DoubleToString(InpMaxDD, 1) + "%" : "OFF"), InpMagic,
               (g_smt != "" ? g_smt : "off"), (g_friRule ? StringFormat("ON (from %d:00 server)", FRI_HOUR) : "OFF (trades on Saturday)"));
   return INIT_SUCCEEDED;
  }

void Rel(int &h) { if(h != INVALID_HANDLE) IndicatorRelease(h); h = INVALID_HANDLE; }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(E_h != INVALID_HANDLE) { FileClose(E_h); E_h = INVALID_HANDLE; }
   if(g_onnx != INVALID_HANDLE) { OnnxRelease(g_onnx); g_onnx = INVALID_HANDLE; }
   Rel(hE9_1); Rel(hRSI_1); Rel(hATR_1); Rel(hMACD_1);
   Rel(hE9_5); Rel(hE21_5); Rel(hE50_5); Rel(hATR_5); Rel(hRSI_5); Rel(hS10_5); Rel(hS20_5); Rel(hS200_5);
   Rel(hE50_15); Rel(hATR_15); Rel(hE50_60);
   ObjectsDeleteAll(0, OBJ);
  }

void OnTimer(void)
  {
   NewsRefresh();
   LearnStep();
   if(L_state != 0) UpdatePanel();                            // learning progress on the panel
  }

//+------------------------------------------------------------------+
//| Main loop                                                        |
//+------------------------------------------------------------------+
void OnTick(void)
  {
   DayCheck();
   ReadAll();

   //--- new M1 bar: trend, Kalman, VWAP, zones, M5 analysis, spike check, entry check queued
   datetime m1 = iTime(_Symbol, PERIOD_M1, 0);
   if(m1 != 0 && m1 != g_lastM1)
     {
      g_lastM1 = m1;
      datetime now = TimeCurrent();
      CalcTrend();
      KalmanLive();
      CalcVWAP();
      datetime h1 = iTime(_Symbol, PERIOD_H1, 0);
      if(h1 != 0 && h1 != g_lastH1 && BuildLevels(g_L, g_TL, now, g_atr15)) { g_lastH1 = h1; CleanupGV(); GmtOffset(); }
      datetime m5 = iTime(_Symbol, PERIOD_M5, 0);
      if(m5 != 0 && m5 != g_lastM5) { g_lastM5 = m5; LiveM5(); }
      BuildAll(g_Z, g_L, g_F, g_TL, g_PL, g_vwap, Bid(), now);
      //--- spike pause: starts on a spike, ends when volatility is normal again (min 5, max 15 min)
      double rng = iHigh(_Symbol, PERIOD_M1, 1) - iLow(_Symbol, PERIOD_M1, 1);
      double ref = Buf(hATR_1, 2);                            // ATR before the spike candle
      if(ref <= 0.0) ref = g_atr1;
      if(ref > 0.0 && rng > SPIKE_ATR * ref)
        {
         g_pauseUntil = now + PAUSE_SEC;
         g_spT        = now;
         g_spRef      = ref;
         g_last = StringFormat("spike %.2f (> %.1f x ATR) - new trades paused until calm (5-15 min)", rng, SPIKE_ATR);
        }
      else if(now < g_pauseUntil && now >= g_spT + PAUSE_MIN_SEC && g_spRef > 0.0)
        {
         bool calm = true;
         for(int j = 1; j <= 3; j++)
            if(iHigh(_Symbol, PERIOD_M1, j) - iLow(_Symbol, PERIOD_M1, j) > SPIKE_CALM * g_spRef) { calm = false; break; }
         if(calm) { g_pauseUntil = 0; g_last = "volatility normal again - spike pause ended"; }
        }
      g_pend = true;
     }

   g_algoOff = (!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED));
   if(g_algoOff) { g_pend = false; UpdatePanel(); return; }   // no stale entry later; analysis and panel keep running
   MaxDDCheck();
   if(!g_halted && Manage()) { ReadAll(); UpdatePanel(); return; }
   if(g_pend) { g_pend = false; TryEntry(); ReadAll(); }
   UpdatePanel();
  }
//+------------------------------------------------------------------+
