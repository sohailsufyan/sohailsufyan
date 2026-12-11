//+------------------------------------------------------------------+
//|                                          ScalpSwingMasterEA.mq5  |
//|  Main EA: trend scalps + H1/H4 swings, smart DCA, maths hedge     |
//|  Gold / BTC / ETH / US Oil - one chart per symbol                 |
//+------------------------------------------------------------------+
//
//  WHAT IT IS
//   The MAIN EA of a symbol, on its own chart. DDRecoveryScalperEA (v1.05+)
//   runs on a second chart of the same symbol: it adds the survival shield
//   and pays down the oldest losers. This EA trades two families:
//    * SCALPS (M1 / M5, in the M5 + H1 trend): the DDRecovery setup engine
//      (zones, ~40 setups, self-learning AI, Kelly) + the M5 EMA 9/21 system.
//    * SWINGS (on H1 / H4 closes, in the H4 trend = H4 EMA21/50 + D1 EMA50
//      side): strong H1 / H4 closes with relative volume, H1 / H4 wick
//      setups (closed + live inside the candle), H1 EMA21/50 pullbacks,
//      Fibonacci cluster rejections, H1 break of structure, order block /
//      supply-demand and volume-profile reactions.
//   Any one setup is enough. Indicators never block a trade: they only add
//   setups, AI features and lot weight. No SL, no TP, no spread / margin rule.
//   Manual trades (magic 0, phone included) are managed like its own.
//   v1.01: the open trades of SMCTrendHedgeEA (the EA this one replaces)
//   are taken over like manual trades once it runs nowhere: no chart of
//   this terminal runs it on this symbol, it opened / closed none of its
//   trades for 30 min (another terminal / VPS) and the first minute after
//   start is over. Its hedges stay linked to their trades (no 2nd hedge).
//   While it runs, its trades - and this EA's hedges / DCA legs of them -
//   are left alone.
//   v1.02: fakeout re-entry (FR). The H1 and H4 trends (EMA21 vs EMA50)
//   agree, the M5 EMAs turned against them for a while (or are mixed), a
//   level was swept and taken back (M5 / M15 swing, day / week / month /
//   session high-low, equal highs / lows, candle range, support /
//   resistance), then an M1 / M5 CISD: a scalp opens with the H1 / H4 trend
//   (usual lot, never 5X; on CISD candles only, one per M5 candle). Up to
//   1 hour - until the M5 trend is back - scalps that way keep their normal
//   trail and DCA; the other way gets the tight trail and no DCA. It fails
//   on an M1 close beyond the sweep extreme, an M5 close back beyond the
//   level or a strong M5 trend against (then none that way for 30 min).
//
//  INPUTS (11): scalp lot, swing lot, high-probability multiplier (5X),
//   strong DCA leg multiplier (2X), Max DD %, mode, day target %,
//   compounding, Telegram token + chat ID, SMCTrendHedgeEA magic to take
//   over (0 = its presets 770100 / 770200 / 770300 / 770400, swing = +1;
//   -1 = off). The magic number is automatic (from the symbol name) and
//   far away from DDRecovery's.
//
//  MATHS HEDGE (no stop loss)
//   Scalp: Cornish-Fisher 95% tail x GARCH sigma of the next 30 min,
//   1.5 .. 4 x ATR(M5), moved just past a strong zone inside it.
//   Swing: the same over one day, 1.5 .. 4 x ATR(H4), H4 / D1 zones.
//   One same-lot hedge per trade (manual trade: its own lot). While a
//   DDRecovery shield is open, a hedge waits until it cannot flip the symbol
//   net past zero (no over-hedge). Hedges are never rate-limited.
//
//  SMART DCA (scalps + swings)
//   Levels: the 3 strongest zones / Fibonacci clusters between 0.4 and 0.85
//   of the hedge distance, >= 0.15 apart (else 0.5 / 0.618 / 0.786), moved
//   out of low-volume nodes. A leg needs an M1 rejection or micro break of
//   structure and the trend still with it (trend flip = DCA OFF on that
//   side). Lot: what the pool + basket profit can pay down to the hedge
//   level (floor 0.25X), scaled down with DD. 2X legs (input) only with
//   trend + Kalman + strong zone + rejection + calm volatility + learning
//   positive, and how many by the trend score T (< 0.4: 0, < 0.7: 1,
//   < 0.85: 2, else 3). LIFO: the newest leg is booked when price is back at
//   the previous leg. A hedge booked at a strong zone: trend still with the
//   trade -> its profit funds one leg; trend turned -> it pays the trade down.
//
//  SWING MANAGEMENT
//   Swing + legs trail as one on the average price: ATR(H4) trend-score
//   trail + H1 structure trail (the farther in a strong trend, the nearer in
//   a weak one). 1/3 booked at the first zone / liquidity / 1.272 extension,
//   1/3 at 1.618, the rest runs. Pullback harvest: a winning swing that
//   retraces 50 .. 78.6% of its impulse with an M5 rejection adds a leg that
//   is booked at the impulse high / low. Friday (weekend-closed symbols):
//   winners keep a locked trail, losers are fully hedged. No new swing in
//   news. The scalp group-profit close never touches a swing.
//
//  ZONES: the DDRecovery zone map, Fibonacci 50 / 61.8 / 70.5 / 78.6 of the
//   M15 / H1 / H4 / D1 legs (D1 > H4 > H1 > M15, clusters strongest),
//   previous-day POC / VAH / VAL, naked POCs, low-volume nodes, value-area
//   acceptance, developing POC, buy / sell imbalance (lot weight).
//
//  WITH DDRecoveryScalperEA v1.05 (same terminal, other chart, same symbol)
//   One owner per trade; heartbeats both ways (DDRecovery off -> red panel +
//   push); one new entry per M1 candle and direction for both EAs; one DCA
//   leg per M1 candle on the symbol; busy lock during group / basket closes;
//   a lock DDRecovery paid down on one side is trimmed back to even.
//
//  RATE LIMITS: 1 new scalp per M1 candle (fakeout re-entry: 1 per M5
//   candle), 1 swing per H1 candle, 1 DCA leg per M1 candle (symbol),
//   1 pullback leg per M1 candle. Hedges: never.
//
//  BROKER SAFETY: volume step / min / max / limit, filling mode fallback,
//   trade mode (close-only, long-only ...), trade permissions, market
//   sessions, retcode-specific cooldowns, no partial close below the minimum
//   lot, comments <= 31 characters, margin pre-check on new trades.
//
//  RISK: no stop-loss. Floating loss is capped only by Max DD (0 = off).
//  Hedging account required. Nothing here guarantees profit - demo first.
//+------------------------------------------------------------------+
#property copyright "ScalpSwingMasterEA"
#property version   "1.02"
#property description "Main EA: trend scalps + fakeout re-entry + H1/H4 swings, smart DCA (pool-paid, 2X by trend, LIFO), GARCH + Cornish-Fisher maths hedge, swing trails + partials, pullback harvest, manual + old SMCTrendHedgeEA trades managed. Works with DDRecoveryScalperEA v1.05 on a second chart."

enum ENUM_SSM_MODE
  {
   SSM_BOTH  = 0,   // Scalp + Swing
   SSM_SCALP = 1,   // Scalp only
   SSM_SWING = 2    // Swing only
  };

//--- inputs (only these)
input double        InpScalpLot      = 1.00;      // Scalp lot
input double        InpSwingLot      = 1.00;      // Swing lot
input double        InpHighProbMult  = 5.0;       // High-probability multiplier (scalp + swing)
input double        InpStrongDcaMult = 2.0;       // Strong DCA leg multiplier
input double        InpMaxDD         = 0.0;       // Max DD % -> close this EA's trades + stop (0 = off)
input ENUM_SSM_MODE InpMode          = SSM_BOTH;  // Mode
input double        InpDayTarget     = 3.0;       // Day target % of balance (0 = off): after it the lot halves for the day
input bool          InpCompound      = false;     // Compounding (lot x balance / start balance)
input string        InpTgToken       = "";        // Telegram bot token (blank = off)
input string        InpTgChat        = "";        // Telegram chat ID (blank = off)
input long          InpSmcMagic      = 0;         // SMCTrendHedgeEA magic to take over (0 = its presets, -1 = off)

//--- managed inside
#define TRAIL_START      0.6    // trail starts at this x ATR profit (best trend) ...
#define TRAIL_START_LO   0.45   // ... down to this (weak trend)
#define TR_A0            0.20   // trail distance = max((TR_A0 + TR_A1 x T) x ATR, (TR_P0 + TR_P1 x T) x peak),
#define TR_A1            0.80   //   T = trend score 0..1: the better the trend, the wider the trail
#define TR_P0            0.08
#define TR_P1            0.25
#define TRAIL_NORMAL     0.35   // replay (learning) trail
#define TRAIL_NORMAL_PK  0.10
#define TRAIL_TIGHT      0.15   // trend / Kalman / structure against
#define TRAIL_START_FLIP 0.25   // something turned against the trade: trail starts this early (x ATR)
#define TRAIL_LOCK       0.15   // once trailing, at least this x ATR profit is kept (max half the peak)
#define FAIL_COOL_SEC    10     // a failed order / close waits this long before a retry (default)
#define HEDGE_ATR        2.0    // scalp hedge distance (x ATR M5) until the volatility model is ready
//--- maths hedge (GARCH + Cornish-Fisher)
#define HD_H             6      // scalp hedge horizon: M5 candles (30 min)
#define HD_Z             1.645  // 95% one-sided normal quantile (skew / fat tails added by Cornish-Fisher)
#define HD_MIN           1.5    // hedge distance clamp (x ATR M5; swing: x ATR H4)
#define HD_MAX           4.0
#define HD_CAP           4.5    // after the move past a strong zone
#define GAP_SEC          900    // M5 returns over a gap longer than this are skipped (weekend / session break)
#define GA_BARS          2000   // M5 candles the GARCH model is fitted on
#define SW_HD_H          288    // swing hedge horizon: M5 candles (1 day)
#define SW_HEDGE_ATR     2.5    // swing hedge distance (x ATR H4) until the volatility model is ready
//--- smart DCA
#define DCA_LEGS         3      // live legs per basket
#define DCA_TOTAL        9      // legs opened per basket in total (a LIFO exit may re-open its level)
#define DCA_LO           0.40   // level candidates between 0.40 ...
#define DCA_HI           0.85   // ... and 0.85 x hedge distance
#define DCA_SPACE        0.15   // legs at least this x hedge distance apart
#define VR_CALM          1.5    // 2X leg: volatility ratio at most this
#define VOL_MIN_F        0.5    // volatility targeting: lot x clip(normal vol / current vol, 0.5, 1)
#define ER_TREND         0.5    // Kaufman efficiency ratio >= this = clean move
//--- group profit (scalp family only)
#define GP_MIN_N         3
#define GP_MIN_ATR       0.10
#define GP_GIVE          0.30
#define GX_SEC           120
#define SPIKE_ATR        3.0    // M1 candle range > this x ATR(M1) = spike
#define PAUSE_SEC        900    // spike pause: at most 15 min ...
#define PAUSE_MIN_SEC    300    // ... at least 5 min
#define SPIKE_CALM       1.5
#define FRI_HOUR         20     // Friday from this server hour (weekend-closed symbols)
#define STRONG_GAP       1.0    // EMA21-EMA50 gap (x ATR M5) for a strong trend
#define SLIPPAGE_PTS     500
#define LV_MAX           320    // stored levels (slow or fast set)
#define ALL_MAX          700    // all zones of one candle
#define LN_MAX           16
#define SW_MAX           60
#define PANEL_LINES      24
//--- swing
#define SW_GAP           0.8    // H4 EMA21-EMA50 gap (x ATR H4) for a strong swing trend
#define HTF_BODY         0.60   // strong close: body >= 60% of the range ...
#define HTF_CLOSE        0.25   // ... close in the top / bottom 25% ... (+ beyond the previous high / low)
#define RVOL_HI          1.5    // relative volume (same hour over 20 days): high ...
#define RVOL_LO          0.7    // ... low
#define WICK_MIN         0.40   // wick setup: wick >= 40% of the range ...
#define WICK_CLOSE       0.30   // ... and the close in the trend-side 30%
#define HTF_KEEP_SEC     14400  // a strong H1 / H4 close counts this long
#define T1_FRAC          0.3333 // swing partials: 1/3 at the first target, 1/3 at the second
//--- coordination with DDRecoveryScalperEA (shared terminal global variables)
#define HB_SEC           5      // heartbeat written every 5 s ...
#define HB_STALE         30     // ... older than 30 s = that EA is off
#define HG_WAIT          10     // a hedge just sent may need a few seconds to show in the trade list
#define SMC_QUIET        1800   // SMCTrendHedgeEA counts as running while it traded in the last 30 min (other terminal / VPS)
#define SMC_START        60     // first minute after start: its trades wait (the other charts are still loading)
#define SMC_SCAN_MS      5000   // SMCTrendHedgeEA check every 5 s
#define BUSY_BX_SEC      15     // busy lock while a basket closes
//--- maths
#define KAL_LAMBDA       0.0003
#define KAL_DIR          0.17   // |slope| >= this x ATR(M1) per candle = Kalman direction
#define KAL_SHIELD       0.30   // |slope| >= this = strong move
#define KAL_WARM         2000
#define HURST_WIN        1024
#define HURST_HI         0.55
#define HURST_LO         0.45
#define KELLY_FULL       0.20
#define LOT_FLOOR        0.25   // lot never below this x the input lot
#define REV_SEC          900
//--- fakeout re-entry (v1.02)
#define FR_LOOK          30     // the sweep: its extreme within the last 30 closed M1 candles ...
#define FR_PRE           20     // ... price on the trend side of the level within 20 candles before the extreme ...
#define FR_DEEP          3.0    // ... and at most this x ATR M5 beyond the level
#define FR_SEC           3600   // it runs at most 1 hour (ends sooner when the M5 trend is back)
#define FR_COOL          1800   // after a failed one: none that way for 30 min
#define FR_BACK          0.25   // an M5 close this x ATR M5 back beyond the level = failed
#define FR_T             0.35   // trend score floor while it runs (normal trail, not the tight one)
//--- news
#define NEWS_BEFORE_MIN  15
#define NEWS_AFTER_MIN   30
#define NEWS_REFRESH_SEC 300
//--- learning (scalp family)
#define NC               35     // continuous features
#define NT               37     // setup tags (one feature each)
#define NF               72     // features per signal = NC + NT
#define LEARN_BARS       43200
#define LEARN_WARM       1100
#define LEARN_HORIZON    240
#define LEARN_MIN_N      300
#define TAG_MIN_N        30
#define SAMPLES_MAX      40000
#define LEARN_SLICE_MS   40
#define TIMER_MS         200
#define LR_EPOCHS        300
#define LR_RATE          0.30
#define LR_L2            0.001
#define LR_ONLINE        0.02
#define HP_EDGE          0.08
//--- zone types
#define ZT_GEN   0
#define ZT_HL    1
#define ZT_VWAP  2
#define ZT_FIB   3    // Fibonacci 61.8 / 70.5 / 78.6 -> FIB
#define ZT_FIBL  4    // Fibonacci 50 -> LVL
#define ZT_QM    5
#define ZT_TL    6
#define ZT_VP    7    // volume profile POC / VAH / VAL / HVN / naked POC
#define ZT_SD    8
#define ZT_OB    9
#define ZT_BRK   10
#define ZT_CRT   11
#define ZT_LIQ   12
#define ZT_STR   13
#define ZT_PAT   14
#define ZT_TRI   15
#define ZT_IFVG  16
#define ZT_FVGZ  17
#define LVN_MAX  8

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
   int    fr;       // Fibonacci ratio x 1000 (500 / 618 / 705 / 786), 0 = not a Fibonacci level
   string nm;
  };

struct LevelSet
  {
   KLevel lv[LV_MAX];
   int    n;
  };

struct TLine
  {
   long   t0;
   double p0;
   double sl;
   int    tf;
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

struct ZoneSet
  {
   double p[ALL_MAX];
   int    w[ALL_MAX];
   int    ty[ALL_MAX];
   int    dr[ALL_MAX];
   int    tc[ALL_MAX];
   int    fr[ALL_MAX];
   string nm[ALL_MAX];
   int    n;
  };

struct SwL
  {
   double p[SW_MAX];
   int    i[SW_MAX];
   int    t[SW_MAX];
   int    n;
  };

struct KF
  {
   double l;
   double s;
   double p00;
   double p01;
   double p11;
   bool   on;
  };

struct GP
  {
   double a;
   double b;
   double v;
   double s;
   double k;
   bool   ok;
  };

struct SigCtx
  {
   int      d;
   int      lvl;
   double   a1;
   double   a5;
   double   a15;
   double   e9m1;
   double   gs;
   double   gf;
   double   h1d;
   double   vwap;
   MqlRates b[60];
   double   rsi[60];
   int      nrsi;
   double   mcd[4];
   double   msg[4];
   int      nmac;
   int      n5;
   int      n15;
   int      nh4;
   int      nd1;
   double   ks;
   double   hurst;
   double   spr;
   double   vr;
   double   sgH;
   double   rsi5;
   double   s10[4];
   double   s20[4];
   double   s200;
   double   smtB;
   double   smtS;
   double   e9m5[3];        // M5 EMA9 / EMA21 of the last 3 closed M5 candles (EMA 9/21 system)
   double   e21m5[3];
   int      bos5[2];
   int      bos15[2];
   int      fvg5[2];
   int      fo[2];
   int      td3[2];
   int      hsw[2];
   int      rev;
   double   rHi;
   double   rLo;
   int      d1t;
   long     ds;
   long     hs;
   double   dO;
   double   dH;
   double   dL;
   double   hO;
   double   hH;
   double   hL;
  };

// One position on this symbol, as this EA sees it.
struct DP
  {
   ulong  tk;
   long   mg;
   int    kind;     // 1 = own trade or adopted manual trade, 2 = own hedge, -1 = DDRecovery trade (never touched),
                    // -2 = trade of another EA, or waiting (hold) (never touched)
   bool   man;      // manual trade (magic 0) or SMCTrendHedgeEA trade taken over: managed like an own trade,
                    // never closed by Max DD
   bool   smc;      // SMCTrendHedgeEA trade (its magic)
   bool   hold;     // waits untouched: SMCTrendHedgeEA still runs (its trade, or this EA's hedge / DCA leg of one)
   bool   ddrShield;// DDRecovery shield (comment DDR|SHIELD)
   int    fam;      // 1 = scalp family, 2 = swing family (own + manual trades)
   int    lt;       // 0 = first trade, 1 = DCA leg, 2 = pullback leg
   int    dir;
   double vol;
   double open;
   double money;    // profit + swap (+ open / close commission for own trades)
   double dist;     // price distance in profit (negative = loss)
   long   tmsc;
   long   pid;
   ulong  parent;   // hedge: its trade
   ulong  cpar;     // parent ticket read from the comment (backup of the GV link)
   int    hIdx;     // trade: index of its live hedge (-1 none)
   bool   anch;     // trade: anchored (its hedge was booked before / orphan / adopted beyond its hedge)
   ulong  dpar;     // DCA leg: its basket's first trade (0 = not a leg)
   int    par;      // DCA leg: index of that trade (-1 none)
   int    nLeg;     // basket parent: live DCA legs
   double bVol;     // basket parent: lots / money / average price of parent + legs
   double bMoney;
   double bPx;
   bool   bHedged;  // basket parent: a member is hedged or anchored -> members are managed one by one
  };

int      hE9_1 = INVALID_HANDLE, hRSI_1 = INVALID_HANDLE, hATR_1 = INVALID_HANDLE, hMACD_1 = INVALID_HANDLE;
int      hE9_5 = INVALID_HANDLE, hE21_5 = INVALID_HANDLE, hE50_5 = INVALID_HANDLE, hATR_5 = INVALID_HANDLE;
int      hRSI_5 = INVALID_HANDLE, hS10_5 = INVALID_HANDLE, hS20_5 = INVALID_HANDLE, hS200_5 = INVALID_HANDLE;
int      hE50_15 = INVALID_HANDLE, hATR_15 = INVALID_HANDLE, hE50_60 = INVALID_HANDLE;
int      hE21_60 = INVALID_HANDLE, hATR_60 = INVALID_HANDLE;                       // swing: H1
int      hE21_240 = INVALID_HANDLE, hE50_240 = INVALID_HANDLE, hATR_240 = INVALID_HANDLE;   // swing: H4
int      hE50_D1 = INVALID_HANDLE;                                                 // swing: D1

long     g_magic = 0;                    // automatic (from the symbol name)
double   g_atr1 = 0, g_atr5 = 0, g_atr15 = 0;
int      g_tDir = 0, g_tLvl = 0;         // scalp trend: direction; level 2 strong, 1 normal, 0 none
double   g_gs = 0, g_gf = 0, g_h1d = 0;
double   g_vwap = 0;
double   g_ks = 0;
double   g_hurst = -1;
int      g_revDir = 0;
datetime g_revUntil = 0;
int      g_frDir = 0;                    // v1.02 fakeout re-entry: direction (0 = none) ...
datetime g_frT = 0;                      // ... start time ...
datetime g_frUntil = 0;                  // ... ends at the latest ...
double   g_frLvl = 0;                    // ... level swept and taken back ...
double   g_frExt = 0;                    // ... sweep extreme ...
string   g_frNm = "";                    // ... level name
datetime g_frM5 = 0;                     // M5 candle of the last fakeout re-entry scalp
datetime g_frCool[2] = {0, 0};           // after a failed one: none that way until then (buys, sells)
datetime g_lastM1 = 0, g_lastH1 = 0, g_lastM5 = 0, g_lastSwH1 = 0;
bool     g_pend = false;                 // new M1 candle: scalp entry check due
bool     g_pendSw = false;               // new H1 candle: swing entry check due
bool     g_m5New = false;                // new M5 candle: EMA exits / live wick check due
datetime g_pauseUntil = 0;
datetime g_spT = 0;
double   g_spRef = 0;
bool     g_halted = false;
bool     g_algoOff = false;
string   g_last = "-", g_state = "starting", g_swState = "-";
string   g_symTag = "";
double   g_round = 0;
long     g_gmtOff = 0;
bool     g_nyClose = false;
bool     g_friRule = true;
string   g_smt = "";
double   g_lastF = 0, g_lastM = 1;
int      g_m5Dir = 0;
double   g_er = 0;
int      g_h4Dir = 0;
GP       g_gp;
double   g_vr = 1.0;
double   g_sgH = 0;                      // GARCH sigma over the next 30 min (price)
double   g_sgD = 0;                      // GARCH sigma over the next day (price) - swing hedge
double   g_hd[2] = {0, 0};
double   g_zcf[2] = {0, 0};
int      g_spDir = 0;
double   g_newHD = 0;                    // SendSplit: hedge distance stored on the new trade
ulong    g_newPar = 0;                   // SendSplit: basket of the new DCA leg
int      g_newFam = 0;                   // SendSplit: family of the new trade (1 scalp, 2 swing)
ulong    g_newPB = 0;                    // SendSplit: swing of the new pullback leg
double   g_newTG = 0;                    // SendSplit: target of the new pullback leg
bool     g_newE9 = false;                // SendSplit: EMA 9/21 scalp
bool     g_new2X = false;                // SendSplit: 2X DCA leg
datetime g_lastGa = 0;
//--- swing state (every H1 candle)
int      g_swDir = 0, g_swLvl = 0;       // H4 trend: direction; level 2 strong, 1 normal, 0 none
double   g_atrH1 = 0, g_atr4 = 0, g_atrD1 = 0;
double   g_e21H1 = 0, g_e50H1 = 0, g_e21H4 = 0, g_e50H4 = 0, g_e50D1 = 0;
double   g_erH1 = 0;                     // efficiency ratio, H1 20 candles, signed
int      g_htfDir = 0;                   // last strong H1 / H4 close: direction ...
datetime g_htfT = 0;                     // ... its close time ...
double   g_htfRv = 0;                    // ... and its relative volume
string   g_htfTf = "";
double   g_rvH1 = 1.0;                   // relative volume of the last closed H1 candle
int      g_vaAcc = 0;                    // value-area acceptance: +1 two H1 closes above PD VAH, -1 below PD VAL
int      g_dpoc = 0;                     // developing POC migration: +1 up, -1 down
double   g_imb = 0;                      // buy / sell imbalance today (-1 .. +1)
double   g_pdVah = 0, g_pdVal = 0, g_pdPoc = 0;
double   g_lvnLo[LVN_MAX], g_lvnHi[LVN_MAX];
int      g_lvnN = 0;
SwL      g_swH1;                         // H1 swings (structure trail, extensions)
SwL      g_swH4;
MqlRates g_h1r[];                        // closed H1 candles, newest first
int      g_nh1 = 0;
datetime g_lastSwing = 0;                // H1 candle of the last swing entry (1 per H1 candle)
datetime g_lastPbM1 = 0;                 // M1 candle of the last pullback leg
datetime g_wklH1 = 0;                    // H1 candle of the last live wick check that fired
//--- coordination with DDRecoveryScalperEA
bool     g_ddrAlive = false;
bool     g_ddrWarned = false;
datetime g_ddrSince = 0;                 // first time this EA ran (no warning in the first minute)
uint     g_hbLast = 0;
int      g_ddrN = 0;                     // DDRecovery trades on this symbol
double   g_ddrShieldV = 0;               // DDRecovery shield lots on this symbol
int      g_otherN = 0;                   // trades of other EAs on this symbol
//--- SMCTrendHedgeEA (the EA this one replaces): its open trades are taken over once it runs nowhere
bool     g_smcHold = true;               // its trades (+ this EA's hedges / DCA legs of them) wait untouched now
int      g_smcWhyK = -1;                 // why: 0 = free (taken over), 1 = input off, 2 = its chart, 3 = it traded lately,
                                         //      4 = start check
int      g_smcSaid = -1;                 // the state last announced (with its trades open)
string   g_smcWhy = "";
datetime g_smcT0 = 0;                    // start (GMT)
uint     g_smcScanT = 0;
int      g_smcN = 0;                     // its trades managed now
int      g_smcWaitN = 0;                 // positions waiting (its trades + this EA's hedges / legs of them)
double   g_smcWaitV = 0;
string   g_hedgeWait = "";               // a hedge waits for the DDRecovery shield (panel)
//--- day / risk
bool     g_dayHit = false;               // day target reached: lot halves for the rest of the day
double   g_sb = 0;                       // start balance (compounding)
bool     g_userPause = false;            // panel PAUSE button: no new trades
int      g_cmd = 0;                      // panel command running: 1 close profit, 2 close all
datetime g_cmdUntil = 0;
string   g_armBtn = "";                  // panel button armed by the first click ...
datetime g_armUntil = 0;                 // ... until then
//--- broker
datetime g_sendCool = 0;                 // after a rejected order (opens)
ulong    g_cTkC[];                       // per-ticket close cooldowns
datetime g_cUntil[];
int      g_fillIdx = 0;                  // filling mode in use: 0 FOK, 1 IOC, 2 RETURN (FillPref in OnInit)
string   g_brokerMsg = "";

LevelSet g_L;
LevelSet g_F;
LineSet  g_TL;
LineSet  g_PL;
ZoneSet  g_Z;
SigCtx   g_sc;
MqlRates g_m5[], g_m15[], g_h4[], g_d1[];

DP       g_p[];
int      g_n = 0;
ulong    g_cTk[];                        // commission cache: position id -> commission per lot
double   g_cVal[];

//--- news
datetime g_nwT[];
string   g_nwN[];
int      g_nwCnt = 0;
datetime g_nwNext = 0;
int      g_nwState = 0;
string   g_nwCur[];
ulong    g_evId[];
int      g_evImp[];
string   g_evNm[];

//--- Telegram / push / log
string   g_tgQ[];
uint     g_tgLast = 0;
bool     g_tgOff = false;
datetime g_pushLast = 0;
int      g_logH = INVALID_HANDLE;
long     g_logDay = -1;

//--- learning: replay
string   TGN[NT] = {"PB", "BO", "LVL", "SWP", "BRT", "VWAP", "FVG", "OB", "DIV", "VOL",
                    "SRSI", "MACD", "SQZ", "FIB", "BOS", "QM", "TL", "VP", "IFVG", "BRK",
                    "CDL", "CISD", "TRI", "CRT", "TBS", "RSITL", "MAX", "PAT", "FO", "WK",
                    "CP", "3D", "SD", "STR", "ABS", "HTF", "E921"};
int      L_state = 0;
datetime L_next = 0;
long     L_dayDone = -1;
bool     L_failMsg = false;
MqlRates rM1[];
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
GP       L_gp;
double   L_vr = 1.0, L_sgH = 0;
LevelSet r_L;
LevelSet r_F;
LineSet  r_TL;
LineSet  r_PL;
ZoneSet  r_Z;
SigCtx   r_sc;
MqlRates r_m5[], r_m15[], r_h4[], r_d1[];
double   S_x[][NF];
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
bool     g_mOk = false;
double   g_w[NF + 1], g_mu[NF], g_sd[NF];
double   g_base = 0.0;
int      g_samples = 0;
double   g_tagR[NT];
int      g_tagN[NT];
double   g_hpR = 0;
int      g_hpN = 0;
double   g_W = 0, g_L2 = 0;
double   g_lift = 0, g_vAll = 0, g_vTop = 0;
int      g_vTopN = 0;
long     g_onnx = INVALID_HANDLE;
int      E_h = INVALID_HANDLE, E_i = 0;
//--- live results
ulong    g_fxTk[];
double   g_fxV[][NF];
double   g_curX[NF];
bool     g_recX = false;
string   g_sig = "-", g_swSig = "-";

const string OBJ = "SSMS_";

// Forward declarations (defined further down).
void TgSend(const string txt);
void Push(const string txt);
void LogAct(const string act, const ulong tk, const int dir, const double vol, const string why);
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

string GK(const string tag, const ulong tk) { return "SSM_" + IntegerToString(g_magic) + "_" + tag + "_" + IntegerToString((long)tk); }
string GS(const string tag)                 { return "SSM_" + IntegerToString(g_magic) + "_" + tag; }
double GGet(const string k, const double def) { return GlobalVariableCheck(k) ? GlobalVariableGet(k) : def; }
void   GSet(const string k, const double v)   { GlobalVariableSet(k, v); }

double Pool(void)                { return GGet(GS("POOL"), 0.0); }
void   PoolAdd(const double m)   { GSet(GS("POOL"), MathMax(0.0, Pool() + m)); }
void   DayAdd(const string k, const double m) { GSet(GS(k), GGet(GS(k), 0.0) + m); }
bool   GroupClosing(void)        { return (GGet(GS("GX"), 0.0) > (double)TimeCurrent()); }   // group profit close running

// Order comment: the trade server keeps at most 31 characters.
string Cmt(const string s) { return StringSubstr(s, 0, 31); }

//--- shared with DDRecoveryScalperEA v1.05 (the same names are used there)
string XHb(const string who)   { return "XHB_" + who + "_" + _Symbol; }          // heartbeat (TimeGMT: no DST jump)
string XBusy(const string who) { return "XBUSY_" + who + "_" + _Symbol; }        // busy until (server time)
string XEnt(const int dir)     { return "XENT_" + _Symbol + ((dir > 0) ? "_B" : "_S"); }   // last M1 candle with a new entry
string XDca(void)              { return "XDCA_" + _Symbol; }                     // last M1 candle with a DCA leg

// Atomic claim of the current M1 candle in a shared key: true only for the first EA (GlobalVariableSetOnCondition).
bool ClaimCandle(const string k)
  {
   double t = (double)iTime(_Symbol, PERIOD_M1, 0);
   if(t <= 0.0) return false;
   if(!GlobalVariableCheck(k)) GlobalVariableSet(k, 0.0);
   double cur = GlobalVariableGet(k);
   if(cur >= t) return false;
   return GlobalVariableSetOnCondition(k, t, cur);
  }

bool CandleTaken(const string k) { return (GGet(k, 0.0) >= (double)iTime(_Symbol, PERIOD_M1, 0)); }

void MarkCandle(const string k)
  {
   double t = (double)iTime(_Symbol, PERIOD_M1, 0);
   if(t > GGet(k, 0.0)) GSet(k, t);
  }

bool DdrBusy(void) { return (GGet(XBusy("DDR"), 0.0) > (double)TimeCurrent()); }   // DDRecovery closes a group / basket

void SetBusy(const int sec)
  {
   double u = (double)(TimeCurrent() + sec);
   if(u > GGet(XBusy("SSM"), 0.0)) GSet(XBusy("SSM"), u);
  }

// Automatic magic number from the symbol name: 73,100,000 + hash (fits a 32-bit int, far from DDRecovery's 990xxx).
long AutoMagic(void)
  {
   long h = 0;
   int  n = StringLen(_Symbol);
   for(int i = 0; i < n; i++) h = (h * 31 + (long)StringGetCharacter(_Symbol, i)) % 99991;
   return 73100000 + h;
  }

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

// Per-trade GVs: P trail peak, H hedge -> trade, A anchor, D DCA leg -> basket, HD hedge distance, BP basket peak,
// BX basket closing, DT last DCA time, DN DCA legs opened, F family (1 scalp, 2 swing), T1 / T2 swing targets,
// TD swing partials done, TG pullback-leg target, PB pullback leg -> swing, LK lock-DCA funding, LP targeted pay-down,
// E9 EMA 9/21 scalp, FL Friday lock price, FH Friday hedge done, X2 2X leg, AD adopted manual trade,
// PH swing impulse already harvested by a pullback leg, HG time this trade's hedge was sent.
#define GV_TAGS 24
string   GVT[GV_TAGS] = {"P", "H", "A", "D", "HD", "BP", "BX", "DT", "DN", "F", "T1", "T2", "TD", "TG", "PB",
                         "LK", "LP", "E9", "FL", "FH", "X2", "AD", "PH", "HG"};

void DelGV(const ulong tk)
  {
   for(int t = 0; t < GV_TAGS; t++) GlobalVariableDel(GK(GVT[t], tk));
  }

// Server day change: daily pool / counters reset, day-start balance for the day target, daily report.
void DayCheck(void)
  {
   if(TimeCurrent() < D'2020.01.01') return;                  // server time not known yet (terminal start)
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   double id = t.year * 1000.0 + t.day_of_year;
   double old = GGet(GS("DAY"), 0.0);
   if(old != id)
     {
      if(old > 0.0)
         TgSend(StringFormat("%s day closed: booked +%.2f, recovered %.2f, net %+.2f %s | DD %.1f%%", _Symbol, GGet(GS("DB"), 0.0),
                             GGet(GS("DR"), 0.0), GGet(GS("DNET"), 0.0), AccountInfoString(ACCOUNT_CURRENCY), DDPct()));
      GSet(GS("DAY"), id);
      GSet(GS("DB"), 0.0);
      GSet(GS("DR"), 0.0);
      GSet(GS("DNET"), 0.0);
      GSet(GS("DTN"), 0.0);
      GSet(GS("DSB"), AccountInfoDouble(ACCOUNT_BALANCE));
      GSet(GS("POOL"), 0.0);                                  // pool is daily: a cut never spends yesterday's profit
     }
   //--- start balance (compounding) and day-start balance, once the balance is known
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(bal > 0.0)
     {
      if(g_sb <= 0.0) { g_sb = bal; GSet(GS("SB"), g_sb); }
      if(GGet(GS("DSB"), 0.0) <= 0.0) GSet(GS("DSB"), bal);
     }
   //--- day target: this EA's net booked today >= target % of the day-start balance -> lot halves for the day
   double dsb = GGet(GS("DSB"), 0.0);
   g_dayHit = (InpDayTarget > 0.0 && dsb > 0.0 && GGet(GS("DNET"), 0.0) >= InpDayTarget / 100.0 * dsb);
   if(g_dayHit && GGet(GS("DTN"), 0.0) == 0.0)
     {
      GSet(GS("DTN"), 1.0);
      string m = StringFormat("%s: day target %.1f%% reached (net %+.2f) - lot halved for the rest of the day.", _Symbol,
                              InpDayTarget, GGet(GS("DNET"), 0.0));
      Print(m);
      TgSend(m);
      Push(m);
     }
   //--- learning again every day (every week in the tester): walk-forward
   long every = MQLInfoInteger(MQL_TESTER) ? 7 : 1;
   if(L_state == 0 && L_dayDone >= 0 && DayNum(TimeCurrent()) - L_dayDone >= every)
     {
      L_state = 1;
      L_next  = TimeCurrent() + 60;
     }
  }

// A position is closed for sure: not in the trade list and its exit deals in the history cover its entries.
// Missing from the list without that proof (terminal start: the trade list is not loaded yet) = not closed.
bool TkClosed(const ulong tk)
  {
   if(tk == 0) return true;
   if(PositionSelectByTicket(tk) || !HistorySelectByPosition((long)tk)) return false;
   double vin = 0.0, vout = 0.0;
   int    n   = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      ENUM_DEAL_ENTRY e = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(d, DEAL_ENTRY);
      double          v = HistoryDealGetDouble(d, DEAL_VOLUME);
      if(e == DEAL_ENTRY_IN) vin += v;
      else if(e == DEAL_ENTRY_OUT || e == DEAL_ENTRY_OUT_BY) vout += v;
     }
   return (vin > 0.0 && vout >= vin - 1e-8);
  }

// Per-trade values of closed positions are removed (each ticket checked once per run).
void CleanupGV(void)
  {
   string base = "SSM_" + IntegerToString(g_magic) + "_";
   ulong  seen[];
   bool   gone[];
   int    ns = 0;
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
     {
      string nm = GlobalVariableName(i);
      if(StringFind(nm, base) != 0) continue;
      for(int t = 0; t < GV_TAGS; t++)
        {
         string pre = base + GVT[t] + "_";
         if(StringFind(nm, pre) != 0) continue;
         ulong tk = (ulong)StringToInteger(StringSubstr(nm, StringLen(pre)));
         int   k  = -1;
         for(int j = 0; j < ns; j++) if(seen[j] == tk) { k = j; break; }
         if(k < 0)
           {
            ArrayResize(seen, ns + 1);
            ArrayResize(gone, ns + 1);
            seen[ns] = tk;
            gone[ns] = TkClosed(tk);
            k = ns;
            ns++;
           }
         if(gone[k]) GlobalVariableDel(nm);
         break;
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

// Per-ticket cooldown after a rejected close (each ticket its own, several at once).
bool Cooling(const ulong tk)
  {
   int n = ArraySize(g_cTkC);
   for(int i = 0; i < n; i++) if(g_cTkC[i] == tk) return (TimeCurrent() < g_cUntil[i]);
   return false;
  }

void CoolTk(const ulong tk, const int sec)
  {
   int n = ArraySize(g_cTkC), k = -1;
   for(int i = 0; i < n && k < 0; i++) if(g_cTkC[i] == tk) k = i;
   for(int i = 0; i < n && k < 0; i++) if(TimeCurrent() >= g_cUntil[i]) k = i;   // reuse an expired slot
   if(k < 0)
     {
      if(n >= 64) k = 0;
      else
        {
         ArrayResize(g_cTkC, n + 1);
         ArrayResize(g_cUntil, n + 1);
         k = n;
        }
     }
   g_cTkC[k]   = tk;
   g_cUntil[k] = TimeCurrent() + sec;
  }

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
//| Maths: GARCH(1,1) volatility + Cornish-Fisher tail quantile      |
//+------------------------------------------------------------------+
// GARCH(1,1) on M5 log returns of r[from .. to] (oldest-first array):
//   h(t+1) = w + a r(t)^2 + b h(t),  w = V (1 - a - b)  (variance targeting: V = sample variance)
// a / b by maximum likelihood on a grid (a 0.02..0.16, b 0.80..0.97, a + b < 0.995). Returns over a gap
// (weekend, session break) are skipped. Skew / excess kurtosis of r / sqrt(h) describe the tails left
// after the volatility clustering is taken out.
bool GarchFit(const MqlRates &r[], const int from, const int to, GP &g)
  {
   g.ok = false;
   int nr = to - from;
   if(from < 0 || to >= ArraySize(r) || nr < 300) return false;
   double ret[];
   ArrayResize(ret, nr);
   int    n = 0;
   double m = 0.0;
   for(int t = from + 1; t <= to; t++)
     {
      if(r[t].close <= 0.0 || r[t - 1].close <= 0.0) continue;
      if((long)r[t].time - (long)r[t - 1].time > GAP_SEC) continue;
      ret[n] = MathLog(r[t].close / r[t - 1].close);
      m += ret[n];
      n++;
     }
   if(n < 300) return false;
   m /= n;
   double V = 0.0;
   for(int t = 0; t < n; t++) { ret[t] -= m; V += ret[t] * ret[t]; }
   V /= n;
   if(V <= 0.0) return false;
   double bestL = -DBL_MAX, ba = 0.05, bb = 0.90;
   for(int ia = 0; ia <= 7; ia++)
     {
      double a = 0.02 + 0.02 * ia;
      for(int ib = 0; ib <= 17; ib++)
        {
         double b = 0.80 + 0.01 * ib;
         if(a + b >= 0.995) continue;
         double w = V * (1.0 - a - b), h = V, L = 0.0;
         for(int t = 0; t < n; t++)
           {
            L -= 0.5 * (MathLog(h) + ret[t] * ret[t] / h);
            h  = w + a * ret[t] * ret[t] + b * h;
           }
         if(L > bestL) { bestL = L; ba = a; bb = b; }
        }
     }
   //--- shape of the standardized residuals
   double wz = V * (1.0 - ba - bb), hz = V, s2 = 0.0, s3 = 0.0, s4 = 0.0;
   for(int t = 0; t < n; t++)
     {
      double z = ret[t] / MathSqrt(hz);
      s2 += z * z; s3 += z * z * z; s4 += z * z * z * z;
      hz = wz + ba * ret[t] * ret[t] + bb * hz;
     }
   s2 /= n; s3 /= n; s4 /= n;
   if(s2 <= 0.0) return false;
   g.a  = ba;
   g.b  = bb;
   g.v  = V;
   g.s  = Clip(s3 / MathPow(s2, 1.5), -1.0, 1.0);
   g.k  = Clip(s4 / (s2 * s2) - 3.0, 0.0, 8.0);
   g.ok = true;
   return true;
  }

// Variance of the sum of the next H returns, h1 = next-candle variance:
//   sigma^2(H) = sum k=1..H of [ V + (a + b)^(k-1) (h1 - V) ]   (mean reversion to the long-run V)
double GarchVarH(const GP &g, const double h1, const int H)
  {
   double p = g.a + g.b, f = 1.0, s = 0.0;
   for(int k = 1; k <= H; k++) { s += g.v + f * (h1 - g.v); f *= p; }
   return MathMax(0.0, s);
  }

// GARCH state on closed M5 candles (newest first): sigma over the next HD_H candles (price), over the next day
// (SW_HD_H candles, swing hedge) and the volatility ratio now / long-run. No model yet: ratio from the M5 ranges
// (last 12 vs last 100), sigmas 0 (ATR fallback).
void VolState(const MqlRates &m[], const int n, const GP &g, double &sgH, double &vr, double &sgD)
  {
   sgH = 0.0;
   sgD = 0.0;
   vr  = 1.0;
   if(n < 30) return;
   if(g.ok && g.v > 0.0)
     {
      double h = g.v, w = g.v * (1.0 - g.a - g.b);
      for(int j = MathMin(n, 100) - 2; j >= 0; j--)                  // oldest -> newest
        {
         if(m[j].close <= 0.0 || m[j + 1].close <= 0.0) continue;
         if((long)m[j].time - (long)m[j + 1].time > GAP_SEC) continue;
         double r = MathLog(m[j].close / m[j + 1].close);
         h = w + g.a * r * r + g.b * h;
        }
      sgH = MathSqrt(GarchVarH(g, h, HD_H)) * m[0].close;
      sgD = MathSqrt(GarchVarH(g, h, SW_HD_H)) * m[0].close;
      vr  = Clip(MathSqrt(h / g.v), 0.3, 4.0);
      return;
     }
   double s12 = 0.0, sAll = 0.0;
   int    nA  = MathMin(n, 100);
   for(int j = 0; j < nA; j++) { double rg = m[j].high - m[j].low; sAll += rg; if(j < 12) s12 += rg; }
   if(sAll > 0.0) vr = Clip((s12 / 12.0) / (sAll / nA), 0.3, 4.0);
  }

// Cornish-Fisher quantile: the normal z corrected for skew S and excess kurtosis K,
//   z + (z^2 - 1) S / 6 + (z^3 - 3z) K / 24 - (2z^3 - 5z) S^2 / 36
double CornishFisher(const double z, const double S, const double K)
  {
   return z + (z * z - 1.0) * S / 6.0 + (z * z * z - 3.0 * z) * K / 24.0 - (2.0 * z * z * z - 5.0 * z) * S * S / 36.0;
  }

// Tail quantile for an ADVERSE move of H candles against a trade in direction dir.
double TailZH(const int dir, const GP &g, const int H)
  {
   if(!g.ok || H < 1) return HD_Z;
   double sh = MathSqrt((double)H);
   return Clip(CornishFisher(HD_Z, -dir * g.s / sh, g.k / H), 1.2, 3.5);
  }

// The same for the scalp horizon (HD_H candles).
// (A buy loses on a down move: skew of -returns = -S. Over H candles skew ~ S / sqrt(H), kurtosis ~ K / H.)
double TailZ(const int dir, const GP &g) { return TailZH(dir, g, HD_H); }

// Live: refit the GARCH model on the last GA_BARS closed M5 candles (every hour).
bool GarchLive(void)
  {
   MqlRates r[];
   int n = CopyRates(_Symbol, PERIOD_M5, 1, GA_BARS, r);          // oldest first
   if(n < 400) return false;
   GP g;
   if(!GarchFit(r, 0, n - 1, g)) return false;
   bool first = !g_gp.ok;
   g_gp = g;
   if(first) PrintFormat("GARCH(1,1) M5: alpha %.2f beta %.2f, long-run sigma %.4f%% per M5, skew %+.2f, excess kurtosis %.2f",
                         g.a, g.b, MathSqrt(g.v) * 100.0, g.s, g.k);
   return true;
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
   g_m5Dir = (e50 <= 0.0) ? 0 : ((e9 > e21 && e21 > e50) ? 1 : ((e9 < e21 && e21 < e50) ? -1 : 0));
   g_gs  = (e21 > 0.0 && e50 > 0.0) ? e21 - e50 : 0.0;
   g_gf  = (e9 > 0.0 && e21 > 0.0) ? e9 - e21 : 0.0;
   g_h1d = (h1e > 0.0 && h1c > 0.0) ? h1c - h1e : 0.0;
  }

//+------------------------------------------------------------------+
//| Zone building blocks                                             |
//+------------------------------------------------------------------+
void AddLv(LevelSet &ls, const double p, const int w, const string nm, const int ty = ZT_GEN, const int dr = 0, const int fr = 0)
  {
   if(p <= 0.0 || ls.n >= LV_MAX) return;
   ls.lv[ls.n].p  = p;
   ls.lv[ls.n].w  = MathMax(1, MathMin(5, w));
   ls.lv[ls.n].ty = ty;
   ls.lv[ls.n].dr = dr;
   ls.lv[ls.n].tc = 0;
   ls.lv[ls.n].fr = fr;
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
// Only 50 / 61.8 / 70.5 / 78.6 (23.6, 38.2 and 88.6 are not used).
void FibLevels(LevelSet &ls, const double hi, const double lo, const int dir, const int wAdd, const string nm)
  {
   if(hi <= lo) return;
   double rr[4] = {0.5, 0.618, 0.705, 0.786};
   int    ww[4] = {2, 3, 4, 4};                               // 50 fair, 61.8 good, 70.5 / 78.6 very good
   int    fc[4] = {500, 618, 705, 786};
   for(int j = 0; j < 4; j++)
     {
      double p = (dir > 0) ? hi - rr[j] * (hi - lo) : lo + rr[j] * (hi - lo);
      AddLv(ls, p, ww[j] + wAdd, nm + " " + DoubleToString(rr[j] * 100.0, 1), (j == 0) ? ZT_FIBL : ZT_FIB, dir, fc[j]);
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

#define VP_BINS 64
// Volume profile histogram (tick volume spread over each candle's range) of [from, to), newest-first candles.
// False when there are too few candles.
bool VPHist(const MqlRates &m[], const int n, const long from, const long to, double &v[], double &lo, double &bw)
  {
   double hi = -DBL_MAX;
   lo = DBL_MAX;
   bw = 0.0;
   int cnt = 0;
   for(int i = 0; i < n; i++)
     {
      long tt = (long)m[i].time;
      if(tt < from || tt >= to) continue;
      hi = MathMax(hi, m[i].high);
      lo = MathMin(lo, m[i].low);
      cnt++;
     }
   if(cnt < 8 || hi <= lo) return false;
   for(int b = 0; b < VP_BINS; b++) v[b] = 0.0;
   bw = (hi - lo) / VP_BINS;
   for(int i = 0; i < n; i++)
     {
      long tt = (long)m[i].time;
      if(tt < from || tt >= to) continue;
      int b0 = (int)MathFloor((m[i].low - lo) / bw), b1 = (int)MathFloor((m[i].high - lo) / bw);
      b0 = MathMax(0, MathMin(VP_BINS - 1, b0));
      b1 = MathMax(0, MathMin(VP_BINS - 1, b1));
      double per = (double)m[i].tick_volume / (double)(b1 - b0 + 1);
      for(int b = b0; b <= b1; b++) v[b] += per;
     }
   return true;
  }

int VPPoc(const double &v[])
  {
   int pk = 0;
   for(int b = 1; b < VP_BINS; b++) if(v[b] > v[pk]) pk = b;
   return pk;
  }

// Value area: 70% of the volume around the POC -> bins [a, b].
void VPArea(const double &v[], const int pk, int &a, int &b)
  {
   double tot = 0.0;
   for(int i = 0; i < VP_BINS; i++) tot += v[i];
   a = pk;
   b = pk;
   double s = v[pk];
   while(s < 0.7 * tot && (a > 0 || b < VP_BINS - 1))
     {
      double up = (b < VP_BINS - 1) ? v[b + 1] : -1.0, dn = (a > 0) ? v[a - 1] : -1.0;
      if(up >= dn) { b++; s += v[b]; }
      else         { a--; s += v[a]; }
     }
  }

// Low-volume nodes (live): runs of bins below 30% of the mean inside the profile -> price ranges.
void VPLvn(const double &v[], const double lo, const double bw)
  {
   double mean = 0.0;
   for(int b = 0; b < VP_BINS; b++) mean += v[b];
   mean /= VP_BINS;
   int b = 3;
   while(b < VP_BINS - 3 && g_lvnN < LVN_MAX)
     {
      if(v[b] >= 0.3 * mean) { b++; continue; }
      int e = b;
      while(e + 1 < VP_BINS - 3 && v[e + 1] < 0.3 * mean) e++;
      g_lvnLo[g_lvnN] = lo + b * bw;
      g_lvnHi[g_lvnN] = lo + (e + 1) * bw;
      g_lvnN++;
      b = e + 1;
     }
  }

// Previous day POC / VAH / VAL, naked POCs of the 4 days before, this week's POC + HVN (M15 tick volume).
// Live only: low-volume nodes, developing POC migration, today's buy / sell imbalance.
void AddVP(LevelSet &ls, const datetime t, const double atr15, const bool live)
  {
   int sh = ClosedShift(PERIOD_M15, t);
   if(sh < 1) return;
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int n = CopyRates(_Symbol, PERIOD_M15, sh, 800, m);
   if(n < 50) return;
   long day = (long)t - (long)t % 86400;
   MqlDateTime dt;
   TimeToStruct(t, dt);
   long wk = day - (long)((dt.day_of_week + 6) % 7) * 86400;  // Monday 00:00 server
   double v[VP_BINS];
   double lo = 0.0, bw = 0.0;
   int    a = 0, b = 0;
   if(live) { g_lvnN = 0; g_pdPoc = 0.0; g_pdVah = 0.0; g_pdVal = 0.0; }
   //--- previous day: POC + value area
   if(VPHist(m, n, day - 86400, day, v, lo, bw))
     {
      int pk = VPPoc(v);
      VPArea(v, pk, a, b);
      double poc = lo + (pk + 0.5) * bw, vah = lo + (b + 1) * bw, val = lo + a * bw;
      AddLv(ls, poc, 3, "PD POC", ZT_VP, 0);
      AddLv(ls, vah, 2, "PD VAH", ZT_VP, 0);
      AddLv(ls, val, 2, "PD VAL", ZT_VP, 0);
      if(live) { g_pdPoc = poc; g_pdVah = vah; g_pdVal = val; VPLvn(v, lo, bw); }
     }
   //--- naked POCs: POC of an older day that price never traded through again (magnet)
   for(int k = 2; k <= 5; k++)
     {
      long d0 = day - k * 86400;
      if(!VPHist(m, n, d0, d0 + 86400, v, lo, bw)) continue;
      double poc = lo + (VPPoc(v) + 0.5) * bw;
      bool   hit = false;
      for(int i = 0; i < n && !hit; i++)
         if((long)m[i].time >= d0 + 86400 && m[i].low <= poc && m[i].high >= poc) hit = true;
      if(!hit) AddLv(ls, poc, 3, "nPOC", ZT_VP, 0);
     }
   //--- this week: POC + HVN
   if(VPHist(m, n, wk, (long)t, v, lo, bw))
     {
      int pk = VPPoc(v);
      double mean = 0.0;
      for(int q = 0; q < VP_BINS; q++) mean += v[q];
      mean /= VP_BINS;
      AddLv(ls, lo + (pk + 0.5) * bw, 3, "W POC", ZT_VP, 0);
      int added = 0;
      for(int q = 1; q < VP_BINS - 1 && added < 3; q++)
        {
         if(MathAbs(q - pk) <= 3 || v[q] < 1.3 * mean || v[q] < v[q - 1] || v[q] < v[q + 1]) continue;
         AddLv(ls, lo + (q + 0.5) * bw, 2, "W POC HVN", ZT_VP, 0);
         added++;
        }
      if(live) VPLvn(v, lo, bw);
     }
   if(!live) return;
   //--- today: developing POC now vs 3 hours ago, buy / sell imbalance (close position inside each candle)
   g_dpoc = 0;
   double pNow = 0.0, pOld = 0.0;
   if(VPHist(m, n, day, (long)t, v, lo, bw))          pNow = lo + (VPPoc(v) + 0.5) * bw;
   if(VPHist(m, n, day, (long)t - 3 * 3600, v, lo, bw)) pOld = lo + (VPPoc(v) + 0.5) * bw;
   if(pNow > 0.0 && pOld > 0.0 && atr15 > 0.0 && MathAbs(pNow - pOld) >= 0.5 * atr15) g_dpoc = (pNow > pOld) ? 1 : -1;
   double bv = 0.0, tv = 0.0;
   for(int i = 0; i < n; i++)
     {
      if((long)m[i].time < day) break;
      double rg = m[i].high - m[i].low, vol = (double)m[i].tick_volume;
      double fb = (rg > 0.0) ? (m[i].close - m[i].low) / rg : 0.5;
      bv += fb * vol;
      tv += vol;
     }
   g_imb = (tv > 0.0) ? Clip(2.0 * bv / tv - 1.0, -1.0, 1.0) : 0.0;
  }

// Inside a low-volume node: price moves fast through it - no DCA leg / hedge level is placed there.
bool InLvn(const double p, double &edgeLo, double &edgeHi)
  {
   for(int i = 0; i < g_lvnN; i++)
      if(p >= g_lvnLo[i] && p <= g_lvnHi[i]) { edgeLo = g_lvnLo[i]; edgeHi = g_lvnHi[i]; return true; }
   return false;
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
bool BuildLevels(LevelSet &ls, LineSet &tl, const datetime t, const double atr15, const bool live = false)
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
   int nd = (sd >= 1) ? CopyRates(_Symbol, PERIOD_D1, sd, 150, d1) : 0;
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
   double a1d = (nd > 20) ? AtrR(d1, nd, 0, 14) : 0.0;
   if(nd > 40 && a1d > 0.0)
     {
      SwL sd1;
      ZigZag(d1, nd, 2, sd1);
      AddFibLeg(ls, sd1, a1d, 2, "FIB D1");                    // D1 legs weigh the most
     }
   AddVP(ls, t, atr15, live);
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
   AddFibLeg(fs, s15, a15, -1, "FIB M15");                   // weight M15 < H1 < H4 < D1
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

void AddZ(ZoneSet &z, const double p, const int w, const string nm, const int ty, const int dr, const int tc, const int fr = 0)
  {
   if(p <= 0.0 || z.n >= ALL_MAX) return;
   z.p[z.n]  = p;
   z.w[z.n]  = w;
   z.ty[z.n] = ty;
   z.dr[z.n] = dr;
   z.tc[z.n] = tc;
   z.fr[z.n] = fr;
   z.nm[z.n] = nm;
   z.n++;
  }

// Slow + fast levels, lines at time t, VWAP, round numbers around price.
void BuildAll(ZoneSet &z, const LevelSet &ls, const LevelSet &fs, const LineSet &tl, const LineSet &pl,
              const double vwap, const double price, const datetime t)
  {
   z.n = 0;
   for(int i = 0; i < ls.n; i++) AddZ(z, ls.lv[i].p, ls.lv[i].w, ls.lv[i].nm, ls.lv[i].ty, ls.lv[i].dr, ls.lv[i].tc, ls.lv[i].fr);
   for(int i = 0; i < fs.n; i++) AddZ(z, fs.lv[i].p, fs.lv[i].w, fs.lv[i].nm, fs.lv[i].ty, fs.lv[i].dr, fs.lv[i].tc, fs.lv[i].fr);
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

//+------------------------------------------------------------------+
//| Maths hedge distance and DCA levels                              |
//+------------------------------------------------------------------+
// Hedge distance for a trade in direction dir opened at px (price units):
//   D = Cornish-Fisher tail quantile x GARCH sigma of the next 30 min (95%: a move this big against the trade
//       is rare unless the market really turned), clamped to 1.5 .. 4 x ATR(M5). No model yet: 2 x ATR(M5).
//   Snap: the strongest point of interest (weight 3+) on the adverse side within [0.7 D, D + 0.6 ATR] ->
//       the hedge goes just BEYOND it (zone + 0.3 ATR, max 4.5 ATR): a bounce at the zone needs no hedge,
//       a break through it means the move is real.
//   Swing: the same with ATR(H4), the 1-day sigma, fallback 2.5 x ATR(H4) and only zones of weight 4+.
double HedgeDistCore(const int dir, const double px, const double a5, const double sig, const double zq, const ZoneSet &z,
                     const double fbMult = HEDGE_ATR, const int minW = 3)
  {
   if(a5 <= 0.0 || px <= 0.0) return 0.0;
   double D = (sig > 0.0 && zq > 0.0) ? zq * sig : fbMult * a5;
   D = Clip(D, HD_MIN * a5, HD_MAX * a5);
   double best = -1.0;
   int    bw   = 0;
   for(int i = 0; i < z.n; i++)
     {
      if(z.w[i] < minW || !IsPOI(z.ty[i]) || z.dr[i] == -dir) continue;
      double ds = (dir > 0) ? px - z.p[i] : z.p[i] - px;              // zone on the adverse side
      if(ds < 0.7 * D || ds > D + 0.6 * a5) continue;
      if(z.w[i] > bw || (z.w[i] == bw && ds > best)) { bw = z.w[i]; best = ds; }
     }
   if(best > 0.0) D = MathMin(best + 0.3 * a5, HD_CAP * a5);
   return D;
  }

// Live (every new M1 candle): hedge distances for a new buy / sell.
void HedgeCalc(void)
  {
   for(int s = 0; s < 2; s++)
     {
      int d = (s == 0) ? 1 : -1;
      g_zcf[s] = TailZ(d, g_gp);
      g_hd[s]  = HedgeDistCore(d, (d > 0) ? Ask() : Bid(), g_atr5, g_sgH, g_zcf[s], g_Z);
     }
  }

// Hedge distance for a trade in direction d right now (fallback 2 x ATR(M5)).
double HedgeLive(const int d)
  {
   double h = g_hd[(d > 0) ? 0 : 1];
   return (h > 0.0) ? h : HEDGE_ATR * g_atr5;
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
// M5 EMA 9/21 system, checked when the signal M1 candle closes an M5 candle (m5[0] = that M5 candle): pullback
// into the EMA 9-21 band and a close back beyond EMA9, or EMA9 crossing EMA21 again with the trend.
bool E921(const int d, const SigCtx &c, const MqlRates &m5[])
  {
   if(c.n5 < 3 || c.a5 <= 0.0 || c.e9m5[0] <= 0.0 || c.e21m5[0] <= 0.0 || c.e9m5[1] <= 0.0 || c.e21m5[1] <= 0.0) return false;
   if(((long)c.b[0].time + 60) % 300 != 0) return false;       // only on the M5 close
   double e9 = c.e9m5[0], e21 = c.e21m5[0];
   if(d * (e9 - e21) <= 0.0) return false;                     // EMA9 on the trend side of EMA21
   MqlRates k = m5[0];
   bool pb = (d > 0) ? (k.low <= e9 && k.low >= e21 - 0.3 * c.a5 && k.close > e9)
                     : (k.high >= e9 && k.high <= e21 + 0.3 * c.a5 && k.close < e9);
   bool rx = (d * (c.e9m5[1] - c.e21m5[1]) <= 0.0);            // EMA9 was on the other side one candle before
   return (pb || rx);
  }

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
   if(E921(d, c, m5))                  Tag(tags, "E921");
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
   x[17] = Clip(c.vr, 0.0, 4.0);                                       // GARCH volatility ratio (v1.04: spread out)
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
   g_sc.lvl   = (d == g_tDir) ? g_tLvl : 0;      // the trend level counts only for the trend's own side (v1.02)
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
   g_sc.vr    = g_vr;
   g_sc.sgH   = g_sgH;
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
   for(int j = 0; j < 3; j++) { g_sc.e9m5[j] = Buf(hE9_5, 1 + j); g_sc.e21m5[j] = Buf(hE21_5, 1 + j); }
   SmtCalc(TimeCurrent(), g_m5, g_sc.n5, g_sc.smtB, g_sc.smtS);
   Analyze(g_sc, g_m5, g_m15, g_h4, g_d1, g_F, g_PL, TimeCurrent());
   if(g_sc.rev != 0) { g_revDir = g_sc.rev; g_revUntil = TimeCurrent() + REV_SEC; }
   //--- v1.04: volatility model state, efficiency ratio, H4 side
   VolState(g_m5, g_sc.n5, g_gp, g_sgH, g_vr, g_sgD);
   g_er = 0.0;
   if(g_sc.n5 >= 21)
     {
      double path = 0.0;
      for(int j = 0; j < 20; j++) path += MathAbs(g_m5[j].close - g_m5[j + 1].close);
      if(path > 0.0) g_er = (g_m5[0].close - g_m5[20].close) / path;
     }
   g_h4Dir = 0;
   if(g_sc.nh4 >= 20)
     {
      double sm = 0.0;
      for(int j = 0; j < 20; j++) sm += g_h4[j].close;
      sm /= 20.0;
      g_h4Dir = (g_h4[0].close > sm) ? 1 : ((g_h4[0].close < sm) ? -1 : 0);
     }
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

// Volatility targeting (as funds size by risk): volatility above normal -> smaller lot, never bigger.
double VolFactor(const double vr) { return (vr > 0.0) ? Clip(1.0 / vr, VOL_MIN_F, 1.0) : 1.0; }

// Kelly lot multiplier x the maths factors. Never below LOT_FLOOR. Only sizes the lot - never blocks a trade.
double LotMult(const bool hp, const double p, const double ksd, const double hurst, const double vr, string &why)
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
   double vf = VolFactor(vr);
   if(vf < 0.999)                                 { m *= vf;  why += StringFormat(" | vol x%.2f", vf); }
   if(m < LOT_FLOOR) m = LOT_FLOOR;
   g_lastM = m;
   return m;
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
   //--- GARCH model as it was before the replay window (no look-ahead); else the live one
   L_gp.ok = false;
   L_vr = 1.0; L_sgH = 0.0;
   int s5 = ClosedShift(PERIOD_M5, rM1[LEARN_WARM].time);
   MqlRates g5[];
   int n5 = (s5 >= 1) ? CopyRates(_Symbol, PERIOD_M5, s5, GA_BARS, g5) : 0;   // oldest first
   if(n5 < 400 || !GarchFit(g5, 0, n5 - 1, L_gp)) L_gp = g_gp;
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
   for(int j = 0; j < 3; j++) { r_sc.e9m5[j] = Buf(hE9_5, s5 + j); r_sc.e21m5[j] = Buf(hE21_5, s5 + j); }
   SmtCalc(te, r_m5, r_sc.n5, r_sc.smtB, r_sc.smtS);
   Analyze(r_sc, r_m5, r_m15, r_h4, r_d1, r_F, r_PL, te);
   double sgDr = 0.0;
   VolState(r_m5, r_sc.n5, L_gp, L_sgH, L_vr, sgDr);
   L_ok = (L_a5 > 0.0 && L_a15 > 0.0);
   return L_ok;
  }

// A replayed scalp, managed the EA's way (spread included):
//  the maths hedge distance hd against before the trail starts = hedge -> y 0, R = -hd / ATR;
//  0.6 ATR in profit = trail on, then the NORMAL trail books it -> y 1, R = booked profit / ATR;
//  4 hours over: trailing -> y 1 (R = open profit), never started -> y 0 (R = open result). -1 = too recent.
int SimTrade(const int i, const int d, const double a5, const double pt, const double hd, double &R)
  {
   R = 0.0;
   if(a5 <= 0.0 || hd <= 0.0) return -1;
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
         if(adv >= hd) { R = -hd / a5; return 0; }                     // hedge first (both in one candle = worst case)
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
      r_sc.vr    = L_vr;
      r_sc.sgH   = L_sgH;
      string tags = "";
      bool   hp   = false;
      double x[NF];
      ArrayInitialize(x, 0.0);
      EvalCore(r_sc, r_m5, r_m15, r_Z, tags, hp, x);
      if(tags == "") continue;
      double ent = (L_dir > 0) ? k.close + k.spread * pt : k.close;
      double hd  = HedgeDistCore(L_dir, ent, L_a5, L_sgH, TailZ(L_dir, L_gp), r_Z);
      double R = 0.0;
      int    y = SimTrade(i, L_dir, L_a5, pt, hd, R);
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
   string f = "SSM\\" + SymSafe() + "_v100_model.onnx";            // this EA's 72 features (E921 = f71)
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
      PrintFormat("ONNX model %s does not fit the %d features (%d) - train it again with DDR_TrainONNX.py (SSM folder). Built-in AI only.", f, NF, GetLastError());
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
   if(L_gp.ok)
      PrintFormat("Learning: replay hedge = GARCH(1,1) alpha %.2f beta %.2f + Cornish-Fisher (skew %+.2f, kurtosis %.2f): z buy %.2f / sell %.2f.",
                  L_gp.a, L_gp.b, L_gp.s, L_gp.k, TailZ(1, L_gp), TailZ(-1, L_gp));
   //--- samples for the optional ONNX model (MT5\Python\DDR_TrainONNX.py, folder Common\Files\SSM)
   E_i = 0;
   E_h = INVALID_HANDLE;
   if(!MQLInfoInteger(MQL_TESTER) && S_n > 0)
     {
      FolderCreate("SSM", FILE_COMMON);
      E_h = FileOpen("SSM\\" + SymSafe() + "_v100_samples.csv", FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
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
//| Broker layer: permissions, volumes, filling mode, retcodes       |
//+------------------------------------------------------------------+
datetime g_hedgeCool  = 0;               // after a rejected hedge (short, hedges are never rate-limited)
datetime g_dirCool[2] = {0, 0};          // "long only" / "short only" answers: that side waits
string   g_tradeWhy   = "";              // why nothing can be sent now (panel)
bool     g_sessKnown  = true;            // the symbol lists trade sessions
ulong    g_lastDeal   = 0;               // deal of the last filled request
double   g_doneVol    = 0;               // lots the last filled request really dealt (a partial fill deals less)
double   g_lastReal   = 0;               // money of the last Book / BookPart
double   g_symNet     = 0;               // net lots on this symbol, every EA + manual
double   g_newT1 = 0, g_newT2 = 0;       // SendSplit: swing targets
bool     g_ddClose    = false;           // Max DD: still closing this EA's trades
MqlRates g_h4c[];                        // closed H4 candles, newest first
int      g_nh4c   = 0;
bool     g_h4Just = false;               // an H4 candle closed with the last H1 candle
double   g_rvH4   = 1.0;                 // relative volume of the last closed H4 candle
int      g_d1Side = 0;                   // last D1 close vs D1 EMA50

double VStep(void) { double s = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP); return (s > 0.0) ? s : 0.01; }
double VMin(void)  { double v = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);  return (v > 0.0) ? v : VStep(); }
double VMax(void)  { return SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX); }

// Money per 1.0 price move per lot (loss side).
double ValuePerPrice(void)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS), ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0.0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   return (tv > 0.0 && ts > 0.0) ? tv / ts : 0.0;
  }

// Terminal / EA / account permissions. why = the reason when nothing can be sent.
bool PermOk(string &why)
  {
   why = "";
   if(!MQLInfoInteger(MQL_TESTER) && !TerminalInfoInteger(TERMINAL_CONNECTED)) { why = "terminal not connected to the broker"; return false; }
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)) { why = "Algo Trading button is OFF"; return false; }
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED))           { why = "Allow Algo Trading is OFF in this EA's settings"; return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_ALLOWED))   { why = "trading not allowed on this account (investor password?)"; return false; }
   if(!AccountInfoInteger(ACCOUNT_TRADE_EXPERT))    { why = "the broker does not allow EA trading on this account"; return false; }
   return true;
  }

// Seconds since midnight of the session bounds (24:00 = 86400).
void SessBounds(const datetime f, const datetime t, long &a, long &b)
  {
   a = (long)f % 86400;
   b = (long)t % 86400;
   if(b == 0) b = 86400;
  }

void SessInit(void)
  {
   int cnt = 0;
   datetime f = 0, t = 0;
   for(int d = 0; d < 7; d++)
      for(uint i = 0; i < 10; i++)
        {
         if(!SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)d, i, f, t)) break;
         cnt++;
        }
   g_sessKnown = (cnt > 0);
  }

// Inside a trade session of the symbol now (server time)? No sessions listed at all = not known = yes.
bool InSession(void)
  {
   if(!g_sessKnown) return true;
   datetime now = MQLInfoInteger(MQL_TESTER) ? TimeCurrent() : TimeTradeServer();
   MqlDateTime t;
   TimeToStruct(now, t);
   long sec = t.hour * 3600 + t.min * 60 + t.sec;
   datetime f = 0, to = 0;
   for(uint i = 0; i < 10; i++)
     {
      if(!SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)t.day_of_week, i, f, to)) break;
      long a = 0, b = 0;
      SessBounds(f, to, a, b);
      if(a < b ? (sec >= a && sec < b) : (sec >= a || sec < b)) return true;
     }
   return false;
  }

// The symbol takes a NEW position in direction dir now: trade mode, market orders, session.
bool SymOpenOk(const int dir, string &why)
  {
   long m = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(m == SYMBOL_TRADE_MODE_DISABLED)             { why = "symbol trading disabled by the broker"; return false; }
   if(m == SYMBOL_TRADE_MODE_CLOSEONLY)            { why = "symbol is close-only"; return false; }
   if(m == SYMBOL_TRADE_MODE_LONGONLY && dir < 0)  { why = "symbol is long-only (no sell / sell hedge)"; return false; }
   if(m == SYMBOL_TRADE_MODE_SHORTONLY && dir > 0) { why = "symbol is short-only (no buy / buy hedge)"; return false; }
   if((SymbolInfoInteger(_Symbol, SYMBOL_ORDER_MODE) & SYMBOL_ORDER_MARKET) == 0) { why = "market orders not allowed on this symbol"; return false; }
   if(!InSession())                                { why = "market closed (outside the symbol's trade session)"; return false; }
   return true;
  }

// The symbol takes a close now.
bool SymCloseOk(string &why)
  {
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED) { why = "symbol trading disabled by the broker"; return false; }
   if(!InSession()) { why = "market closed (outside the symbol's trade session)"; return false; }
   return true;
  }

string RcText(const uint rc)
  {
   switch(rc)
     {
      case TRADE_RETCODE_REQUOTE:            return "requote";
      case TRADE_RETCODE_REJECT:             return "rejected";
      case TRADE_RETCODE_TIMEOUT:            return "timeout";
      case TRADE_RETCODE_INVALID:            return "invalid request";
      case TRADE_RETCODE_INVALID_VOLUME:     return "invalid volume";
      case TRADE_RETCODE_INVALID_PRICE:      return "invalid price";
      case TRADE_RETCODE_TRADE_DISABLED:     return "trade disabled";
      case TRADE_RETCODE_MARKET_CLOSED:      return "market closed";
      case TRADE_RETCODE_NO_MONEY:           return "not enough money";
      case TRADE_RETCODE_PRICE_CHANGED:      return "price changed";
      case TRADE_RETCODE_PRICE_OFF:          return "no quotes";
      case TRADE_RETCODE_TOO_MANY_REQUESTS:  return "too many requests";
      case TRADE_RETCODE_SERVER_DISABLES_AT: return "autotrading disabled by the server";
      case TRADE_RETCODE_CLIENT_DISABLES_AT: return "autotrading disabled in the terminal";
      case TRADE_RETCODE_LOCKED:             return "locked";
      case TRADE_RETCODE_FROZEN:             return "frozen (freeze level)";
      case TRADE_RETCODE_INVALID_FILL:       return "filling mode not supported";
      case TRADE_RETCODE_CONNECTION:         return "no connection";
      case TRADE_RETCODE_ONLY_REAL:          return "allowed for real accounts only";
      case TRADE_RETCODE_LIMIT_ORDERS:       return "orders limit of the account";
      case TRADE_RETCODE_INVALID_ORDER:      return "order type not allowed";
      case TRADE_RETCODE_INVALID_CLOSE_VOLUME: return "close volume above the position volume";
      case TRADE_RETCODE_CLOSE_ORDER_EXIST:  return "a close order already exists";
      case TRADE_RETCODE_LIMIT_VOLUME:       return "volume limit of the symbol";
      case TRADE_RETCODE_POSITION_CLOSED:    return "position already closed";
      case TRADE_RETCODE_LIMIT_POSITIONS:    return "open positions limit";
      case TRADE_RETCODE_LONG_ONLY:          return "long only";
      case TRADE_RETCODE_SHORT_ONLY:         return "short only";
      case TRADE_RETCODE_CLOSE_ONLY:         return "close only";
      case TRADE_RETCODE_FIFO_CLOSE:         return "FIFO close rule";
      case TRADE_RETCODE_HEDGE_PROHIBITED:   return "hedging prohibited";
     }
   return "error";
  }

// Wait (seconds) after a rejected request, by its retcode: no request storm, no hammering of a broker rule.
int RcCool(const uint rc)
  {
   switch(rc)
     {
      case TRADE_RETCODE_REQUOTE:
      case TRADE_RETCODE_PRICE_CHANGED:
      case TRADE_RETCODE_PRICE_OFF:
      case TRADE_RETCODE_INVALID_CLOSE_VOLUME: return 2;
      case TRADE_RETCODE_TIMEOUT:
      case TRADE_RETCODE_CONNECTION:
      case TRADE_RETCODE_LOCKED:
      case TRADE_RETCODE_FROZEN:
      case TRADE_RETCODE_CLOSE_ORDER_EXIST:  return 5;
      case TRADE_RETCODE_TOO_MANY_REQUESTS:  return 30;
      case TRADE_RETCODE_NO_MONEY:
      case TRADE_RETCODE_MARKET_CLOSED:
      case TRADE_RETCODE_TRADE_DISABLED:
      case TRADE_RETCODE_SERVER_DISABLES_AT:
      case TRADE_RETCODE_CLIENT_DISABLES_AT: return 60;
      case TRADE_RETCODE_INVALID_VOLUME:
      case TRADE_RETCODE_LIMIT_VOLUME:
      case TRADE_RETCODE_LIMIT_ORDERS:
      case TRADE_RETCODE_LIMIT_POSITIONS:    return 120;
      case TRADE_RETCODE_ONLY_REAL:
      case TRADE_RETCODE_INVALID_ORDER:
      case TRADE_RETCODE_LONG_ONLY:
      case TRADE_RETCODE_SHORT_ONLY:
      case TRADE_RETCODE_CLOSE_ONLY:
      case TRADE_RETCODE_FIFO_CLOSE:
      case TRADE_RETCODE_HEDGE_PROHIBITED:   return 600;
     }
   return FAIL_COOL_SEC;
  }

bool RcOk(const uint rc) { return (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED); }

// Filling modes 0 FOK, 1 IOC, 2 RETURN. RETURN is never used with market execution (the broker would reject it).
ENUM_ORDER_TYPE_FILLING FillOf(const int k) { return (k == 1) ? ORDER_FILLING_IOC : ((k == 2) ? ORDER_FILLING_RETURN : ORDER_FILLING_FOK); }
bool FillAllowed(const int k) { return (k != 2 || SymbolInfoInteger(_Symbol, SYMBOL_TRADE_EXEMODE) != SYMBOL_TRADE_EXECUTION_MARKET); }

// The symbol's own filling mode (its flags), used first.
int FillPref(void)
  {
   long fm = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fm & SYMBOL_FILLING_FOK) != 0) return 0;
   if((fm & SYMBOL_FILLING_IOC) != 0) return 1;
   return FillAllowed(2) ? 2 : 0;
  }

// One market deal: open (pos = 0) or close (pos = position ticket) vol lots, direction dir of the DEAL.
// "Invalid filling" -> the next filling mode at once (kept for later requests). Returns the retcode.
uint Deal(const int dir, const double vol, const ulong pos, const string cmt, MqlTradeResult &res)
  {
   uint rc = TRADE_RETCODE_ERROR;
   g_lastDeal = 0;
   g_doneVol  = 0.0;
   for(int att = 0; att < 3; att++)
     {
      MqlTradeRequest rq;
      ZeroMemory(rq);
      ZeroMemory(res);
      rq.action       = TRADE_ACTION_DEAL;
      rq.symbol       = _Symbol;
      rq.volume       = vol;
      rq.type         = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      rq.price        = NormalizeDouble((dir > 0) ? Ask() : Bid(), _Digits);
      rq.deviation    = (ulong)SLIPPAGE_PTS;
      rq.magic        = (ulong)g_magic;
      rq.position     = pos;
      rq.comment      = cmt;
      rq.type_filling = FillOf(g_fillIdx);
      ResetLastError();
      bool sent = OrderSend(rq, res);
      rc = res.retcode;
      if(sent && RcOk(rc))
        {
         g_lastDeal = res.deal;
         g_doneVol  = (rc == TRADE_RETCODE_DONE_PARTIAL && res.volume > 0.0 && res.volume < vol) ? res.volume : vol;
         return rc;
        }
      if(rc == 0) rc = TRADE_RETCODE_ERROR;
      if(rc != TRADE_RETCODE_INVALID_FILL) return rc;
      int k = g_fillIdx;
      for(int j = 1; j <= 2; j++)
        {
         int c = (g_fillIdx + j) % 3;
         if(FillAllowed(c)) { k = c; break; }
        }
      if(k == g_fillIdx) return rc;
      PrintFormat("Broker refused filling %s - using %s from now on.", EnumToString(FillOf(g_fillIdx)), EnumToString(FillOf(k)));
      g_fillIdx = k;
     }
   return rc;
  }

// Room left under the symbol's volume limit in direction dir (positions + pending orders of everyone). -1 = no limit.
double LimitRoom(const int dir)
  {
   double lim = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
   if(lim <= 0.0) return -1.0;
   double used = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      int d = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      if(d == dir) used += PositionGetDouble(POSITION_VOLUME);
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong ot = OrderGetTicket(i);
      if(ot == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      ENUM_ORDER_TYPE ty = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);
      bool buy = (ty == ORDER_TYPE_BUY || ty == ORDER_TYPE_BUY_LIMIT || ty == ORDER_TYPE_BUY_STOP || ty == ORDER_TYPE_BUY_STOP_LIMIT);
      if((buy ? 1 : -1) == dir) used += OrderGetDouble(ORDER_VOLUME_CURRENT);
     }
   return MathMax(0.0, lim - used);
  }

// One market order opening vol lots (<= volume max). hedge = no margin pre-check and its own short cooldown.
// Returns the new position ticket (0 = not sent / rejected).
ulong SendOne(const int dir, const double vol, const string cmt, const bool hedge)
  {
   datetime now = TimeCurrent();
   int      s   = (dir > 0) ? 0 : 1;
   if(now < (hedge ? g_hedgeCool : g_sendCool) || now < g_dirCool[s]) return 0;
   string why = "";
   if(!SymOpenOk(dir, why)) { g_brokerMsg = why; return 0; }
   double price = (dir > 0) ? Ask() : Bid(), margin = 0.0;
   if(price <= 0.0 || vol <= 0.0) return 0;
   if(!hedge)
     {
      ENUM_ORDER_TYPE ot = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(!OrderCalcMargin(ot, _Symbol, vol, price, margin) || margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
        {
         g_brokerMsg = StringFormat("not enough free margin for %.2f lots - new trade skipped", vol);
         g_sendCool  = now + 30;
         return 0;
        }
     }
   MqlTradeResult res;
   uint rc = Deal(dir, vol, 0, Cmt(cmt), res);
   if(!RcOk(rc))
     {
      int cool = RcCool(rc);
      if(rc == TRADE_RETCODE_LONG_ONLY || rc == TRADE_RETCODE_SHORT_ONLY) g_dirCool[s] = now + cool;
      else if(hedge) g_hedgeCool = now + ((cool >= 60) ? cool : MathMin(cool, 5));
      else           g_sendCool  = now + cool;
      g_brokerMsg = StringFormat("%s %s %.2f rejected: %u %s (waits %d s)", (hedge ? "hedge" : "order"), (dir > 0 ? "BUY" : "SELL"),
                                 vol, rc, RcText(rc), cool);
      Print(g_brokerMsg);
      return 0;
     }
   g_brokerMsg = "";
   if(res.deal > 0 && HistoryDealSelect(res.deal))           // position ticket from the deal, order ticket as fallback
     {
      long pid = HistoryDealGetInteger(res.deal, DEAL_POSITION_ID);
      if(pid > 0) return (ulong)pid;
     }
   return res.order;
  }

// Any volume: floored to the volume step, kept under the volume limit, split into broker-size chunks.
// True if at least one chunk was filled. The g_new* values are written on every new position.
// A partial fill (IOC) counts what was really dealt; the rest gets one more try, then the call stops.
bool SendSplit(const int dir, const double lot, const string cmt, const bool hedge)
  {
   double vmin = VMin(), vmax = VMax();
   double rest = FloorLot(lot);
   if(rest < vmin) rest = vmin;
   double room = LimitRoom(dir);
   if(room >= 0.0 && rest > room)
     {
      rest = FloorLot(room);
      if(rest < vmin - 1e-9) { g_brokerMsg = "symbol volume limit reached - not sent"; return false; }
     }
   bool any = false;
   int  parts = 0;
   for(int guard = 0; guard < 50 && rest >= vmin - 1e-9; guard++)
     {
      double v = FloorLot((vmax > 0.0) ? MathMin(rest, vmax) : rest);
      if(v < vmin - 1e-9) break;
      ulong tk = SendOne(dir, v, cmt, hedge);
      if(tk == 0) break;
      if(g_recX)        FxAdd(tk);                                  // scalp: features for its live result
      if(g_newHD > 0.0) GSet(GK("HD", tk), g_newHD);                // maths hedge distance (from its open)
      if(g_newPar > 0)  GSet(GK("D", tk), (double)g_newPar);        // DCA leg: its basket
      if(g_newFam > 0)  GSet(GK("F", tk), (double)g_newFam);        // family
      if(g_newPB > 0)   { GSet(GK("PB", tk), (double)g_newPB); GSet(GK("TG", tk), g_newTG); }   // pullback leg
      if(g_newE9)       GSet(GK("E9", tk), 1.0);                    // EMA 9/21 scalp
      if(g_new2X)       GSet(GK("X2", tk), 1.0);                    // 2X DCA leg
      if(g_newT1 > 0.0) { GSet(GK("T1", tk), g_newT1); GSet(GK("T2", tk), g_newT2); }   // swing targets
      double got = (g_doneVol > 0.0) ? g_doneVol : v;
      LogAct("open", tk, dir, got, cmt);
      any  = true;
      rest = NormalizeDouble(rest - got, LotDigits());
      if(got < v - VStep() * 0.5 && ++parts >= 2) break;
     }
   return any;
  }

// Close v lots of position tk (all of it when v covers it). False = not done (that ticket cools down).
bool CloseTk(const ulong tk, const double v, const string why)
  {
   if(Cooling(tk) || !PositionSelectByTicket(tk)) return false;
   string w = "";
   if(!SymCloseOk(w)) { g_brokerMsg = w; return false; }
   int    dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
   double vol = PositionGetDouble(POSITION_VOLUME);
   double cv  = MathMin(v, vol);
   if(cv <= 0.0) return false;
   MqlTradeResult res;
   uint rc = Deal(-dir, cv, tk, "", res);
   if(RcOk(rc)) return true;
   int cool = (rc == TRADE_RETCODE_POSITION_CLOSED) ? 2 : RcCool(rc);
   CoolTk(tk, cool);
   g_brokerMsg = StringFormat("close #%I64u %.2f (%s) rejected: %u %s (waits %d s)", tk, cv, why, rc, RcText(rc), cool);
   Print(g_brokerMsg);
   return false;
  }

//+------------------------------------------------------------------+
//| Positions snapshot                                               |
//+------------------------------------------------------------------+
// Family a trade gets: scalp, or swing when the H4 trend is its way.
int FamOf(const int dir) { return (g_swDir == dir) ? 2 : 1; }

double SwingHD(const int d, const double px);
double FamHD(const int fam, const int d);
void   SwingTargets(const int d, const double px, double &t1, double &t2);

// SMCTrendHedgeEA magics: the input (+1 = its swing engine), or its presets Gold / BTC / ETH / Oil (scalp, swing).
bool SmcMagic(const long mg)
  {
   if(InpSmcMagic > 0) return (mg == InpSmcMagic || mg == InpSmcMagic + 1);
   return (mg == 770100 || mg == 770101 || mg == 770200 || mg == 770201 ||
           mg == 770300 || mg == 770301 || mg == 770400 || mg == 770401);
  }

// Its swing engine (magic + 1) -> swing family; its scalps like manual trades (swing when the H4 trend is their way).
bool SmcSwing(const long mg) { return (InpSmcMagic > 0) ? (mg == InpSmcMagic + 1) : (mg % 2 == 1); }

int ManFam(const DP &p) { return (p.smc && SmcSwing(p.mg)) ? 2 : FamOf(p.dir); }

// A manual trade (magic 0) or a SMCTrendHedgeEA trade is taken over: family (H4 trend; its swing engine = swing), its
// maths hedge distance from its open; if it is already past that distance it is anchored at the current price (its
// hedge needs a fresh move). A trade taken over with its own hedge keeps it (no anchor: it is locked).
void Adopt(DP &p, const double bid, const double ask)
  {
   if(g_atr5 <= 0.0) return;                                  // volatility not known yet: next tick
   int    d   = p.dir;
   int    fam = ManFam(p);
   double hd  = FamHD(fam, d);
   if(hd <= 0.0) return;
   GSet(GK("F", p.tk), (double)fam);
   GSet(GK("HD", p.tk), hd);
   if(fam == 2)
     {
      double t1 = 0.0, t2 = 0.0;
      SwingTargets(d, p.open, t1, t2);
      if(t1 > 0.0) { GSet(GK("T1", p.tk), t1); GSet(GK("T2", p.tk), t2); }
     }
   double against = (d > 0) ? p.open - bid : ask - p.open;
   bool   hedged  = (p.hIdx >= 0);
   if(!hedged && against >= hd) { GSet(GK("A", p.tk), (d > 0) ? bid : ask); p.anch = true; }
   GSet(GK("AD", p.tk), 1.0);
   p.fam = fam;
   string m = StringFormat("%s %s %.2f #%I64u taken over as %s (hedge %.1f ATR%s)%s", (p.smc ? "SMCTrendHedgeEA" : "manual"),
                           (d > 0 ? "BUY" : "SELL"), p.vol, p.tk,
                           (fam == 2 ? "SWING" : "SCALP"), (fam == 2 ? hd / MathMax(g_atr4, 1e-9) : hd / g_atr5), (fam == 2 ? "4" : "5"),
                           (hedged ? " - keeps its hedge" : (p.anch ? " - already past it: anchored here" : "")));
   Print(m);
   g_last = m;
   LogAct("adopt", p.tk, d, p.vol, m);
  }

void ReadAll(void)
  {
   g_n = 0;
   g_ddrN = 0;
   g_ddrShieldV = 0.0;
   g_otherN = 0;
   g_symNet = 0.0;
   int tot = PositionsTotal();                                // read once: the list can grow while it is read
   ArrayResize(g_p, tot);
   double bid = Bid(), ask = Ask();
   for(int i = tot - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      DP p;
      p.tk        = tk;
      p.mg        = PositionGetInteger(POSITION_MAGIC);
      p.dir       = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      p.vol       = PositionGetDouble(POSITION_VOLUME);
      p.open      = PositionGetDouble(POSITION_PRICE_OPEN);
      p.money     = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      p.dist      = (p.dir > 0) ? bid - p.open : p.open - ask;
      p.tmsc      = PositionGetInteger(POSITION_TIME_MSC);
      p.pid       = PositionGetInteger(POSITION_IDENTIFIER);
      p.kind      = -2;
      p.man       = false;
      p.smc       = false;
      p.hold      = false;
      p.ddrShield = false;
      p.fam       = 1;
      p.lt        = 0;
      p.parent    = 0;
      p.cpar      = 0;
      p.hIdx      = -1;
      p.anch      = false;
      p.dpar      = 0;
      p.par       = -1;
      p.nLeg      = 0;
      p.bVol      = 0.0;
      p.bMoney    = 0.0;
      p.bPx       = 0.0;
      p.bHedged   = false;
      g_symNet   += p.dir * p.vol;
      string cm = PositionGetString(POSITION_COMMENT);
      if(p.mg == g_magic)
        {
         p.kind = GlobalVariableCheck(GK("H", tk)) ? 2 : 1;
         if(StringFind(cm, "SSMH") == 0 && StringLen(cm) > 4) p.cpar = (ulong)StringToInteger(StringSubstr(cm, 4));
        }
      else if(p.mg == 0)                  { p.kind = 1; p.man = true; }
      else if(StringFind(cm, "DDR") == 0)
        {
         p.kind = -1;
         p.ddrShield = (StringFind(cm, "DDR|SHIELD") == 0);
         g_ddrN++;
         if(p.ddrShield) g_ddrShieldV += p.vol;
        }
      else if(SmcMagic(p.mg))                                 // SMCTrendHedgeEA trade
        {
         p.smc = true;
         if(g_smcHold) p.hold = true;                         // it still runs (or the start check): waits untouched
         else
           {
            p.man  = true;
            p.kind = GlobalVariableCheck(GK("H", tk)) ? 2 : 1;
            if(p.kind == 1 && StringFind(cm, "H") == 0 && StringLen(cm) > 1)
               p.cpar = (ulong)StringToInteger(StringSubstr(cm, 1));      // its hedge: "H" + its trade's ticket
           }
        }
      else                                { p.kind = -2; g_otherN++; }
      if(p.kind == 2)
        {
         p.parent = (ulong)GlobalVariableGet(GK("H", tk));
         p.fam    = (int)GGet(GK("F", tk), 1.0);
        }
      if(p.kind == 1)
        {
         if(p.man && !p.smc && !GlobalVariableCheck(GK("AD", tk))) Adopt(p, bid, ask);   // SMC trades: after the links
         p.anch = GlobalVariableCheck(GK("A", tk));
         if(GlobalVariableCheck(GK("F", tk)))       p.fam = (int)GlobalVariableGet(GK("F", tk));
         else if(StringFind(cm, "SSM|W|") == 0)     { p.fam = 2; GSet(GK("F", tk), 2.0); }
         else if(p.man)                             p.fam = ManFam(p);
         if(GlobalVariableCheck(GK("D", tk))) p.dpar = (ulong)GlobalVariableGet(GK("D", tk));
         else if(!p.anch && !p.man && StringFind(cm, "SSMD") == 0 && StringLen(cm) > 4)   // GV lost: link from the comment
           {
            p.dpar = (ulong)StringToInteger(StringSubstr(cm, 4));
            if(p.dpar > 0) GSet(GK("D", tk), (double)p.dpar);
           }
         if(p.dpar > 0) p.lt = 1;
         else if(GlobalVariableCheck(GK("PB", tk)) || (!p.man && StringFind(cm, "SSMP") == 0)) { p.lt = 2; p.fam = 1; }
        }
      if(p.kind > 0) p.money += 2.0 * CommPerLot(p.pid) * p.vol;    // managed trades: open + close commission
      g_p[g_n] = p;
      g_n++;
     }
   //--- SMCTrendHedgeEA still runs: this EA's hedges / DCA legs of its trades (and their hedges) wait with them, so
   //    no link is lost (they are not made orphans); they are managed again when its trades are taken over
   if(g_smcHold)
      for(int pass = 0; pass < 4; pass++)
        {
         bool more = false;
         for(int i = 0; i < g_n; i++)
           {
            if(g_p[i].kind != 1 && g_p[i].kind != 2) continue;
            ulong lk = (g_p[i].kind == 2) ? g_p[i].parent : ((g_p[i].dpar > 0) ? g_p[i].dpar : g_p[i].cpar);
            if(lk == 0) continue;
            for(int j = 0; j < g_n; j++)
               if(g_p[j].hold && g_p[j].tk == lk)
                 {
                  g_p[i].kind = -2;
                  g_p[i].hold = true;
                  more = true;
                  break;
                 }
           }
         if(!more) break;
        }
   //--- GV link lost (terminal crash): restore a hedge from its comment while its trade is open. A SMCTrendHedgeEA
   //    hedge ("H" + its trade's ticket) taken over is linked to its trade the same way (no second hedge).
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].cpar == 0 || (g_p[i].man && !g_p[i].smc) || GlobalVariableCheck(GK("A", g_p[i].tk))) continue;
      bool sNew = (g_p[i].smc && !GlobalVariableCheck(GK("AD", g_p[i].tk)));
      for(int j = 0; j < g_n; j++)
         if(j != i && g_p[j].kind == 1 && g_p[j].tk == g_p[i].cpar && g_p[j].dir == -g_p[i].dir)
           {
            g_p[i].kind   = 2;
            g_p[i].parent = g_p[i].cpar;
            g_p[i].lt     = 0;
            g_p[i].dpar   = 0;
            GSet(GK("H", g_p[i].tk), (double)g_p[i].cpar);
            if(sNew)
              {
               GSet(GK("AD", g_p[i].tk), 1.0);
               string m = StringFormat("SMCTrendHedgeEA hedge %s %.2f #%I64u taken over with its trade #%I64u", (g_p[i].dir > 0 ? "BUY" : "SELL"),
                                       g_p[i].vol, g_p[i].tk, g_p[i].cpar);
               Print(m);
               g_last = m;
               LogAct("adopt", g_p[i].tk, g_p[i].dir, g_p[i].vol, m);
              }
            break;
           }
     }
   //--- link hedges; an orphan hedge (its trade gone) becomes a normal trade, anchored (the pool can cut it)
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 2) continue;
      int o = -1;
      for(int j = 0; j < g_n; j++) if(g_p[j].kind == 1 && g_p[j].tk == g_p[i].parent) { o = j; break; }
      if(o < 0 || g_p[o].hIdx >= 0)
        {
         GlobalVariableDel(GK("H", g_p[i].tk));
         if(!GlobalVariableCheck(GK("A", g_p[i].tk))) GSet(GK("A", g_p[i].tk), (g_p[i].dir > 0) ? bid : ask);
         g_p[i].kind   = 1;
         g_p[i].parent = 0;
         g_p[i].anch   = true;
         continue;
        }
      g_p[o].hIdx = i;
      g_p[i].fam  = g_p[o].fam;
     }
   //--- SMCTrendHedgeEA trades not taken over yet (its hedges without their trade too): like manual trades
   for(int i = 0; i < g_n; i++)
      if(g_p[i].kind == 1 && g_p[i].smc && !GlobalVariableCheck(GK("AD", g_p[i].tk)))
        {
         Adopt(g_p[i], bid, ask);
         int h = g_p[i].hIdx;
         if(h >= 0) g_p[h].fam = g_p[i].fam;
        }
   //--- a trade whose hedge is gone without this EA booking it (closed by hand, stop-out, DDRecovery pay-down) is
   //    anchored here: its next hedge needs a fresh move (no instant re-hedge). A hedge just sent is waited for.
   double sv = (double)TimeCurrent();
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].hIdx >= 0) continue;
      double hg = GGet(GK("HG", g_p[i].tk), 0.0);
      if(hg <= 0.0 || sv - hg < HG_WAIT) continue;
      GlobalVariableDel(GK("HG", g_p[i].tk));
      if(!g_p[i].anch) { GSet(GK("A", g_p[i].tk), (g_p[i].dir > 0) ? bid : ask); g_p[i].anch = true; }
     }
   //--- DCA baskets: leg -> its first trade. An orphan leg (first trade gone) becomes a normal trade, anchored here.
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].dpar == 0) continue;
      int o = -1;
      for(int j = 0; j < g_n; j++)
         if(j != i && g_p[j].kind == 1 && g_p[j].dpar == 0 && g_p[j].tk == g_p[i].dpar && g_p[j].dir == g_p[i].dir) { o = j; break; }
      if(o < 0)
        {
         GlobalVariableDel(GK("D", g_p[i].tk));
         if(!g_p[i].anch) GSet(GK("A", g_p[i].tk), (g_p[i].dir > 0) ? bid : ask);
         g_p[i].anch = true;
         g_p[i].dpar = 0;
         g_p[i].lt   = 0;
         continue;
        }
      g_p[i].par = o;
      g_p[i].fam = g_p[o].fam;
      g_p[o].nLeg++;
     }
   for(int o = 0; o < g_n; o++)
     {
      if(g_p[o].kind != 1 || g_p[o].nLeg == 0) continue;
      double v = g_p[o].vol, m = g_p[o].money, pv = g_p[o].vol * g_p[o].open;
      bool   hd = (g_p[o].hIdx >= 0 || g_p[o].anch);
      for(int i = 0; i < g_n; i++)
        {
         if(g_p[i].par != o) continue;
         v  += g_p[i].vol;
         m  += g_p[i].money;
         pv += g_p[i].vol * g_p[i].open;
         if(g_p[i].hIdx >= 0 || g_p[i].anch) hd = true;
        }
      g_p[o].bVol    = v;
      g_p[o].bMoney  = m;
      g_p[o].bPx     = (v > 0.0) ? pv / v : g_p[o].open;
      g_p[o].bHedged = hd;
     }
   //--- SMCTrendHedgeEA trades managed / waiting (panel)
   g_smcN     = 0;
   g_smcWaitN = 0;
   g_smcWaitV = 0.0;
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].hold)                       { g_smcWaitN++; g_smcWaitV += g_p[i].vol; }
      else if(g_p[i].smc && g_p[i].kind > 0) g_smcN++;
     }
  }

//+------------------------------------------------------------------+
//| Trend scores and the smart trail                                 |
//+------------------------------------------------------------------+
// A strong H1 / H4 close in direction dir within the last 4 hours, with relative volume >= rvMin.
bool HtfWith(const int dir, const double rvMin)
  {
   return (dir != 0 && g_htfDir == dir && TimeCurrent() - g_htfT <= HTF_KEEP_SEC && g_htfRv >= rvMin);
  }

// v1.02: a fakeout re-entry runs in direction dir.
bool FrOn(const int dir) { return (dir != 0 && g_frDir == dir && TimeCurrent() < g_frUntil); }

// v1.02: H1 and H4 trend together (EMA21 vs EMA50 of the closed candles on both); 0 when they differ or data is missing.
int HtfDir(void)
  {
   if(g_e21H1 <= 0.0 || g_e50H1 <= 0.0 || g_e21H4 <= 0.0 || g_e50H4 <= 0.0) return 0;
   int h1 = (g_e21H1 > g_e50H1) ? 1 : ((g_e21H1 < g_e50H1) ? -1 : 0);
   int h4 = (g_e21H4 > g_e50H4) ? 1 : ((g_e21H4 < g_e50H4) ? -1 : 0);
   return (h1 != 0 && h1 == h4) ? h1 : 0;
  }

// Something turned against a scalp in direction dir: its trail starts early and is tight.
// v1.02: a fakeout re-entry the other way counts as against; one this way overrides the M5 / Kalman / CHoCH turn.
bool EarlyStart(const int dir)
  {
   if(FrOn(-dir)) return true;                                       // fakeout re-entry the other way
   if(FrOn(dir))  return false;                                      // the turn against was the fakeout
   if(g_tDir == -dir) return true;                                   // EMA trend turned
   if(g_ks * dir <= -KAL_DIR) return true;                           // Kalman slope against
   if(g_revDir == -dir && TimeCurrent() < g_revUntil) return true;   // CHoCH / reversal pattern against
   return false;
  }

// Higher-timeframe context: strong H1 / H4 close with high volume, value-area acceptance, developing POC.
double CtxBonus(const int dir)
  {
   double b = 0.0;
   if(HtfWith(dir, RVOL_HI)) b += 0.10;
   if(g_vaAcc == dir)        b += 0.05;
   if(g_dpoc == dir)         b += 0.05;
   return b;
  }

// Scalp trend score 0..1: the better the trend, the wider the trail.
//   T = 0.30 EMA gap + 0.25 Kalman + 0.15 Hurst + 0.15 efficiency ratio + 0.15 H4 side (+ context bonus)
//   0 when anything is against, x0.6 while H1 has not turned yet, >= 0.5 in a strong trend,
//   >= FR_T during a fakeout re-entry this way (v1.02).
double TrendScore(const int dir)
  {
   if(dir == 0) return 0.0;
   double gap = (g_atr5 > 0.0) ? Clip(dir * g_gs / (STRONG_GAP * g_atr5), 0.0, 1.0) : 0.0;
   double kal = Clip(dir * g_ks / KAL_SHIELD, 0.0, 1.0);
   double hur = (g_hurst > 0.0) ? Clip((g_hurst - HURST_LO) / 0.15, 0.0, 1.0) : 0.3;
   double er  = Clip((dir * g_er - 0.2) / (ER_TREND - 0.2), 0.0, 1.0);
   double h4  = (g_h4Dir == dir) ? 1.0 : 0.0;
   double T   = 0.30 * gap + 0.25 * kal + 0.15 * hur + 0.15 * er + 0.15 * h4 + CtxBonus(dir);
   if(EarlyStart(dir)) return 0.0;
   if(FrOn(dir)) return Clip(MathMax(T, FR_T), 0.0, 1.0);          // fakeout re-entry: the M5 EMAs lag behind it
   if(g_tDir != dir)
     {
      if(g_m5Dir != dir) return Clip(T * 0.3, 0.0, 1.0);
      T *= 0.6;                                                       // M5 turned, H1 not yet
     }
   else if(g_tLvl == 2) T = MathMax(T, 0.5);
   return Clip(T, 0.0, 1.0);
  }

// The swing trend turned against a swing in direction dir (H4 trend, or a strong H1 / H4 close against on high volume).
bool SwingAgainst(const int dir)
  {
   return (g_swDir == -dir || HtfWith(-dir, RVOL_HI));
  }

// Swing trend score 0..1: 0.35 H4 EMA21/50 gap + 0.20 D1 side + 0.15 H1 EMA side + 0.15 efficiency ratio H1
//   + 0.15 strong close with it (+ value area / developing POC). 0 against the H4 trend, x0.5 without it,
//   x0.5 after a strong close against.
double SwingScore(const int dir)
  {
   if(dir == 0 || g_atr4 <= 0.0 || g_swDir == -dir) return 0.0;
   double gap = Clip(dir * (g_e21H4 - g_e50H4) / (SW_GAP * g_atr4), 0.0, 1.0);
   double d1  = (g_d1Side == dir) ? 1.0 : 0.0;
   double h1  = (dir * (g_e21H1 - g_e50H1) > 0.0) ? 1.0 : 0.0;
   double er  = Clip((dir * g_erH1 - 0.2) / (ER_TREND - 0.2), 0.0, 1.0);
   double htf = HtfWith(dir, RVOL_HI) ? 1.0 : (HtfWith(dir, 0.0) ? 0.5 : 0.0);
   double T   = 0.35 * gap + 0.20 * d1 + 0.15 * h1 + 0.15 * er + 0.15 * htf;
   if(g_vaAcc == dir) T += 0.05;
   if(g_dpoc == dir)  T += 0.05;
   if(g_swDir != dir)        T *= 0.5;
   if(HtfWith(-dir, 0.0))    T *= 0.5;
   return Clip(T, 0.0, 1.0);
  }

// The trend is still with a trade of this family (else no DCA on that side). v1.02: a fakeout re-entry counts as trend.
bool TrendWith(const int fam, const int d)
  {
   if(fam == 2) return (g_swDir == d && !SwingAgainst(d));
   if(FrOn(d)) return true;
   return (g_tDir == d && !EarlyStart(d));
  }

// Continuous smart trail. key = GV of the peak (trade or basket). Updates the peak; true when the trail is hit with the
// trade still in profit. mode 0 = scalp (trend score, ATR M5), 2 = swing (swing score, ATR H4). No fixed money.
//   start    = 0.45 .. 0.6 x ATR (0.25 when something turned against it)
//   distance = max((0.20 + 0.80 T) x ATR, (0.08 + 0.25 T) x peak), 0.15 x ATR when against
//   at least 0.15 x ATR (max half the peak) is kept
bool TrailHitK(const string key, const int dir, const double dist, const double money, const double atr, const int mode)
  {
   if(atr <= 0.0) return false;
   double pk = GGet(key, 0.0);
   if(dist > pk) { pk = dist; GSet(key, pk); }
   double T   = (mode == 2) ? SwingScore(dir) : TrendScore(dir);
   bool   ag  = (mode == 2) ? SwingAgainst(dir) : EarlyStart(dir);
   double st  = ag ? TRAIL_START_FLIP : TRAIL_START_LO + (TRAIL_START - TRAIL_START_LO) * T;
   if(pk < st * atr) return false;
   if(dist <= 0.0 || money <= 0.0) return false;
   double d   = ag ? TRAIL_TIGHT * atr : MathMax((TR_A0 + TR_A1 * T) * atr, (TR_P0 + TR_P1 * T) * pk);
   double lvl = MathMax(pk - d, MathMin(TRAIL_LOCK * atr, 0.5 * pk));
   return (dist <= lvl);
  }

// H1 structure trail of a swing in direction dir: the latest H1 swing low (buy) / high (sell) = near level, the one
// before it = far level. Hit = the last closed H1 candle closed beyond it.
bool StructHit(const int dir, const bool far)
  {
   if(g_nh1 < 2) return false;
   int seen = 0;
   for(int q = 0; q < g_swH1.n; q++)
     {
      if(g_swH1.t[q] != -dir) continue;
      seen++;
      if(seen < (far ? 2 : 1)) continue;
      double lv = g_swH1.p[q];
      return (dir > 0) ? (g_h1r[0].close < lv) : (g_h1r[0].close > lv);
     }
   return false;
  }

// Swing exit (single swing, or swing basket on its average price): ATR(H4) trail + H1 structure trail.
// Strong swing trend (score >= 0.6): only when both are hit (far structure level); weak: either (near level).
// The structure exit counts once the peak reached the trail start. Only in profit.
bool SwingExitHit(const string key, const int dir, const double dist, const double money)
  {
   bool tr = TrailHitK(key, dir, dist, money, g_atr4, 2);
   if(money <= 0.0 || dist <= 0.0 || g_atr4 <= 0.0) return false;
   double T = SwingScore(dir);
   if(T >= 0.6) return (tr && StructHit(dir, true));
   if(tr) return true;
   return (GGet(key, 0.0) >= TRAIL_START_LO * g_atr4 && StructHit(dir, false));
  }

string TrailName(const double T, const bool against)
  {
   if(against)   return "TIGHT";
   if(T < 0.25)  return "NORMAL-";
   if(T < 0.50)  return "NORMAL";
   if(T < 0.75)  return "WIDE";
   return "SUPER";
  }

string TrailMode(void)
  {
   int d = (g_tDir != 0) ? g_tDir : g_m5Dir;
   if(FrOn(g_frDir)) d = g_frDir;
   if(d == 0) return "TIGHT (no trend)";
   double T = TrendScore(d);
   return StringFormat("%s (T %.2f, %.2f ATR)", TrailName(T, EarlyStart(d)), T, EarlyStart(d) ? TRAIL_TIGHT : TR_A0 + TR_A1 * T);
  }

//+------------------------------------------------------------------+
//| Lot scaling                                                      |
//+------------------------------------------------------------------+
// Compounding factor: balance / start balance (0.25 .. 100), 1 when compounding is off.
double CompF(void)
  {
   if(!InpCompound || g_sb <= 0.0) return 1.0;
   return Clip(AccountInfoDouble(ACCOUNT_BALANCE) / g_sb, 0.25, 100.0);
  }

// Drawdown scale: 1 up to 5% DD, then down to 0.5 at 25% DD.
double DDScale(void) { return Clip(1.0 - (DDPct() - 5.0) / 20.0 * 0.5, 0.5, 1.0); }

// Every lot: compounding x day target (half after it) x drawdown scale.
double LotScale(void) { return CompF() * (g_dayHit ? 0.5 : 1.0) * DDScale(); }

// Lowest lot of a family (0.25 x its input lot, x compounding).
double LotFloor(const double famLot) { return LOT_FLOOR * famLot * CompF(); }

// Entry lot weight from the context: strong H1 / H4 close with it on high volume x1.25, quiet market (low relative
// volume) x0.75, buy / sell imbalance today +-10%, EMA 9/21 scalp in a strong trend x1.25.
double EntryWeight(const int d, const bool e921, string &why)
  {
   double w = 1.0;
   if(HtfWith(d, RVOL_HI))         { w *= 1.25; why += " | HTF close + volume x1.25"; }
   else if(g_rvH1 < RVOL_LO)       { w *= 0.75; why += StringFormat(" | low volume (RVOL %.2f) x0.75", g_rvH1); }
   if(g_imb * d >= 0.3)            { w *= 1.10; why += " | imbalance with x1.10"; }
   else if(g_imb * d <= -0.3)      { w *= 0.90; why += " | imbalance against x0.90"; }
   if(e921 && g_tLvl == 2 && g_tDir == d) { w *= 1.25; why += " | EMA9/21 strong x1.25"; }
   return w;
  }
//+------------------------------------------------------------------+
//| Swing engine: H4 / D1 trend, strong closes, relative volume      |
//+------------------------------------------------------------------+
// Strong close of candle r[j] in direction d: body >= 60% of the range, close in the top / bottom 25%, beyond the
// previous candle's high / low.
bool StrongClose(const MqlRates &r[], const int n, const int j, const int d)
  {
   if(j + 1 >= n) return false;
   double rg = r[j].high - r[j].low, body = r[j].close - r[j].open;
   if(rg <= 0.0 || d * body <= 0.0 || MathAbs(body) < HTF_BODY * rg) return false;
   if(d > 0) return (r[j].close >= r[j].high - HTF_CLOSE * rg && r[j].close > r[j + 1].high);
   return (r[j].close <= r[j].low + HTF_CLOSE * rg && r[j].close < r[j + 1].low);
  }

// Relative volume of closed candle r[j]: its tick volume / the average of the same hour slot on the 20 days before.
double RVol(const MqlRates &r[], const int n, const int j)
  {
   if(j >= n) return 1.0;
   MqlDateTime a;
   TimeToStruct(r[j].time, a);
   double s = 0.0;
   int    c = 0;
   for(int i = j + 1; i < n && c < 20; i++)
     {
      MqlDateTime b;
      TimeToStruct(r[i].time, b);
      if(b.hour != a.hour) continue;
      s += (double)r[i].tick_volume;
      c++;
     }
   if(c < 5 || s <= 0.0) return 1.0;
   return (double)r[j].tick_volume / (s / c);
  }

// Every new H1 candle: swing trend (H4 EMA21 / EMA50 + D1 EMA50 side), ATRs, H1 / H4 structure, strong closes with
// relative volume, value-area acceptance. False while the data is not there yet.
bool SwingState(void)
  {
   double v;
   v = Buf(hATR_60, 1);  if(v > 0.0) g_atrH1 = v;
   v = Buf(hATR_240, 1); if(v > 0.0) g_atr4  = v;
   g_e21H1 = Buf(hE21_60, 1);
   g_e50H1 = Buf(hE50_60, 1);
   g_e21H4 = Buf(hE21_240, 1);
   g_e50H4 = Buf(hE50_240, 1);
   g_e50D1 = Buf(hE50_D1, 1);
   ArraySetAsSeries(g_h1r, true);
   ArraySetAsSeries(g_h4c, true);
   g_nh1  = MathMax(0, CopyRates(_Symbol, PERIOD_H1, 1, 520, g_h1r));
   g_nh4c = MathMax(0, CopyRates(_Symbol, PERIOD_H4, 1, 140, g_h4c));
   if(g_nh1 < 60 || g_nh4c < 30 || g_atrH1 <= 0.0 || g_atr4 <= 0.0) return false;
   ZigZag(g_h1r, g_nh1, 3, g_swH1);
   ZigZag(g_h4c, g_nh4c, 2, g_swH4);
   //--- efficiency ratio H1 (20 candles, signed)
   double path = 0.0;
   for(int j = 0; j < 20; j++) path += MathAbs(g_h1r[j].close - g_h1r[j + 1].close);
   g_erH1 = (path > 0.0) ? (g_h1r[0].close - g_h1r[20].close) / path : 0.0;
   //--- D1 ATR + side
   double d1c = iClose(_Symbol, PERIOD_D1, 1);
   g_d1Side = (g_e50D1 > 0.0 && d1c > 0.0) ? ((d1c > g_e50D1) ? 1 : ((d1c < g_e50D1) ? -1 : 0)) : 0;
   MqlRates d1[];
   ArraySetAsSeries(d1, true);
   int nd = CopyRates(_Symbol, PERIOD_D1, 1, 20, d1);
   if(nd > 15) g_atrD1 = AtrR(d1, nd, 0, 14);
   //--- swing trend
   int h4 = (g_e21H4 > 0.0 && g_e50H4 > 0.0) ? ((g_e21H4 > g_e50H4) ? 1 : ((g_e21H4 < g_e50H4) ? -1 : 0)) : 0;
   g_swDir = (h4 != 0 && h4 == g_d1Side) ? h4 : 0;
   g_swLvl = 0;
   if(g_swDir != 0)
     {
      g_swLvl = 1;
      int h1s = (g_e21H1 > g_e50H1) ? 1 : ((g_e21H1 < g_e50H1) ? -1 : 0);
      if(MathAbs(g_e21H4 - g_e50H4) >= SW_GAP * g_atr4 && h1s == g_swDir) g_swLvl = 2;
     }
   //--- relative volume, strong closes (an H4 candle that closed with this H1 candle counts first)
   g_rvH1   = RVol(g_h1r, g_nh1, 0);
   g_rvH4   = RVol(g_h4c, g_nh4c, 0);
   g_h4Just = (iTime(_Symbol, PERIOD_H4, 0) == iTime(_Symbol, PERIOD_H1, 0));
   for(int d = 1; d >= -1; d -= 2)
     {
      if(g_h4Just && StrongClose(g_h4c, g_nh4c, 0, d))
        { g_htfDir = d; g_htfT = g_h4c[0].time + 14400; g_htfRv = g_rvH4; g_htfTf = "H4"; break; }
      if(StrongClose(g_h1r, g_nh1, 0, d))
        { g_htfDir = d; g_htfT = g_h1r[0].time + 3600; g_htfRv = g_rvH1; g_htfTf = "H1"; break; }
     }
   //--- value-area acceptance: the last two H1 closes above the previous day's VAH / below its VAL
   g_vaAcc = 0;
   if(g_pdVah > 0.0 && g_h1r[0].close > g_pdVah && g_h1r[1].close > g_pdVah) g_vaAcc = 1;
   if(g_pdVal > 0.0 && g_h1r[0].close < g_pdVal && g_h1r[1].close < g_pdVal) g_vaAcc = -1;
   return true;
  }

//+------------------------------------------------------------------+
//| Swing hedge distance, targets, DCA levels                        |
//+------------------------------------------------------------------+
// ATR(H4), or an estimate from ATR(M5) while H4 data is missing.
double A4(void) { return (g_atr4 > 0.0) ? g_atr4 : 7.0 * g_atr5; }

// Swing maths hedge distance for a trade in direction d at px: Cornish-Fisher tail x GARCH sigma of the next day,
// 1.5 .. 4 x ATR(H4), just past a strong (weight 4+) zone inside it. No model yet: 2.5 x ATR(H4).
double SwingHD(const int d, const double px)
  {
   double a4 = A4();
   if(a4 <= 0.0) return 0.0;
   return HedgeDistCore(d, px, a4, g_sgD, TailZH(d, g_gp, SW_HD_H), g_Z, SW_HEDGE_ATR, 4);
  }

// Live hedge distance of a family for a trade in direction d now.
double FamHD(const int fam, const int d)
  {
   if(fam != 2) return HedgeLive(d);
   double h = SwingHD(d, (d > 0) ? Ask() : Bid());
   return (h > 0.0) ? h : SW_HEDGE_ATR * A4();
  }

// Extension r of the latest leg in direction d of the swings s (A = leg start, B = leg end): A + r (B - A).
// 0 = no leg of at least 1 ATR.
double ExtLeg(const SwL &s, const int d, const double r, const double atr)
  {
   if(atr <= 0.0) return 0.0;
   for(int q = 0; q + 1 < s.n && q < 6; q++)
     {
      if(s.t[q] != d || s.t[q + 1] != -d) continue;
      double B = s.p[q], A = s.p[q + 1];
      if(d * (B - A) < atr) continue;
      return A + r * (B - A);
     }
   return 0.0;
  }

// Swing partial targets from entry px: T1 = the closer of the nearest zone (weight 3+, at least 1 x ATR(H4) away) and
// the 1.272 extension of the last H1 leg; T2 = the 1.618 extension of the last H4 leg (else T1 + 1.5 x ATR(H4)).
void SwingTargets(const int d, const double px, double &t1, double &t2)
  {
   double a4 = A4();
   t1 = 0.0;
   t2 = 0.0;
   if(a4 <= 0.0 || px <= 0.0) return;
   double best = DBL_MAX;
   for(int i = 0; i < g_Z.n; i++)
     {
      if(g_Z.w[i] < 3) continue;
      double ds = d * (g_Z.p[i] - px);
      if(ds >= a4 && ds < best) best = ds;
     }
   double e1 = ExtLeg(g_swH1, d, 1.272, g_atrH1);
   if(e1 > 0.0)
     {
      double ds = d * (e1 - px);
      if(ds >= 0.5 * a4 && ds < best) best = ds;
     }
   t1 = (best < DBL_MAX) ? px + d * best : px + d * 1.5 * a4;
   double e2 = ExtLeg(g_swH4, d, 1.618, g_atr4);
   t2 = (e2 > 0.0 && d * (e2 - t1) >= 0.5 * a4) ? e2 : t1 + d * 1.5 * a4;
  }

// A zone of weight 4+ within 0.3 x atr of px.
bool AtStrongZone(const double px, const double atr)
  {
   if(atr <= 0.0) return false;
   for(int i = 0; i < g_Z.n; i++) if(g_Z.w[i] >= 4 && MathAbs(g_Z.p[i] - px) <= 0.3 * atr) return true;
   return false;
  }

// Smart DCA levels of a basket (trade in direction dir opened at op, hedge distance hd), as distances from op:
// the 3 best zones on the adverse side between 0.40 and 0.85 x hd, scored by weight + Fibonacci + cluster (zones
// within 0.3 x atr, max 2) + trend depth (strong trend: 50%, normal: 61.8 / 70.5%, weak: 78.6%), at least 0.15 x hd
// apart; missing ones from 0.5 / 0.618 / 0.786 x hd. Ascending. A level inside a low-volume node moves to its far
// edge (max 0.9 x hd). strong[k] = weight 4+ or a cluster.
void DcaLevels(const int dir, const double op, const double hd, const double atr, const double T, double &lv[], bool &strong[])
  {
   double cd[64], cs[64];
   bool   cst[64];
   int    nc = 0;
   int    p1 = (T >= 0.7) ? 500 : ((T >= 0.4) ? 618 : 786);
   int    p2 = (T >= 0.4 && T < 0.7) ? 705 : p1;
   for(int i = 0; i < g_Z.n && nc < 64; i++)
     {
      if(g_Z.w[i] < 2 || g_Z.dr[i] == -dir) continue;
      if(!IsPOI(g_Z.ty[i]) && g_Z.ty[i] != ZT_FIBL) continue;
      double ds = (dir > 0) ? op - g_Z.p[i] : g_Z.p[i] - op;
      if(ds < DCA_LO * hd || ds > DCA_HI * hd) continue;
      int cl = 0;
      for(int j = 0; j < g_Z.n && cl < 2; j++) if(j != i && MathAbs(g_Z.p[j] - g_Z.p[i]) <= 0.3 * atr) cl++;
      cd[nc]  = ds;
      cs[nc]  = g_Z.w[i] + ((g_Z.fr[i] > 0) ? 1.0 : 0.0) + cl + ((g_Z.fr[i] > 0 && (g_Z.fr[i] == p1 || g_Z.fr[i] == p2)) ? 2.0 : 0.0);
      cst[nc] = (g_Z.w[i] >= 4 || cl >= 2);
      nc++;
     }
   int k = 0;
   while(k < 3)
     {
      int b = -1;
      for(int c = 0; c < nc; c++)
        {
         if(cs[c] < 0.0) continue;
         bool ok = true;
         for(int q = 0; q < k; q++) if(MathAbs(cd[c] - lv[q]) < DCA_SPACE * hd) ok = false;
         if(!ok) { cs[c] = -1.0; continue; }
         if(b < 0 || cs[c] > cs[b]) b = c;
        }
      if(b < 0) break;
      lv[k] = cd[b];
      strong[k] = cst[b];
      cs[b] = -1.0;
      k++;
     }
   double fr[3] = {0.5, 0.618, 0.786};
   for(int pass = 0; pass < 2 && k < 3; pass++)
      for(int f = 0; f < 3 && k < 3; f++)
        {
         double ds = fr[f] * hd;
         bool ok = true;
         for(int q = 0; q < k; q++)
            if(MathAbs(ds - lv[q]) < ((pass == 0) ? DCA_SPACE * hd : 1e-9 * hd)) ok = false;
         if(!ok) continue;
         lv[k] = ds;
         strong[k] = false;
         k++;
        }
   while(k < 3) { lv[k] = fr[k] * hd; strong[k] = false; k++; }
   //--- low-volume node: price runs through it -> the level moves to its far edge
   for(int q = 0; q < 3; q++)
     {
      double p = op - dir * lv[q], lo = 0.0, hi = 0.0;
      if(!InLvn(p, lo, hi)) continue;
      double edge = (dir > 0) ? op - lo : hi - op;
      if(edge > lv[q]) lv[q] = MathMin(edge, 0.9 * hd);
     }
   //--- ascending
   for(int a = 0; a < 2; a++)
      for(int b = 0; b < 2 - a; b++)
         if(lv[b] > lv[b + 1])
           {
            double t = lv[b]; lv[b] = lv[b + 1]; lv[b + 1] = t;
            bool  s = strong[b]; strong[b] = strong[b + 1]; strong[b + 1] = s;
           }
  }

// Last closed M1 candle turned in direction d: rejection wick (>= 1.5 x body and >= 0.3 x ATR(M1)) or a micro break
// of structure (close beyond the high / low of the 3 candles before).
bool M1Turn(const int d)
  {
   double o = iOpen(_Symbol, PERIOD_M1, 1), h = iHigh(_Symbol, PERIOD_M1, 1), l = iLow(_Symbol, PERIOD_M1, 1), c = iClose(_Symbol, PERIOD_M1, 1);
   if(o <= 0.0 || h <= 0.0 || l <= 0.0 || c <= 0.0) return false;
   double body = MathAbs(c - o);
   double wick = (d > 0) ? MathMin(o, c) - l : h - MathMax(o, c);
   if(wick >= 1.5 * body && wick >= 0.3 * g_atr1 && g_atr1 > 0.0) return true;
   double ext = (d > 0) ? -DBL_MAX : DBL_MAX;
   for(int j = 2; j <= 4; j++)
     {
      double hh = iHigh(_Symbol, PERIOD_M1, j), ll = iLow(_Symbol, PERIOD_M1, j);
      if(hh <= 0.0 || ll <= 0.0) return false;
      ext = (d > 0) ? MathMax(ext, hh) : MathMin(ext, ll);
     }
   return (d > 0) ? (c > ext) : (c < ext);
  }

// Last closed M5 candle turned in direction d: closed its way with a rejection wick (>= 40% of its range) or beyond
// the candle before.
bool M5Turn(const int d)
  {
   if(g_sc.n5 < 2) return false;
   MqlRates k = g_m5[0];
   double rg = k.high - k.low;
   if(rg <= 0.0 || d * (k.close - k.open) <= 0.0) return false;
   double wick = (d > 0) ? MathMin(k.open, k.close) - k.low : k.high - MathMax(k.open, k.close);
   if(wick >= WICK_MIN * rg) return true;
   return (d > 0) ? (k.close > g_m5[1].high) : (k.close < g_m5[1].low);
  }

//+------------------------------------------------------------------+
//| Swing setups (any one is enough, only with the swing trend)      |
//+------------------------------------------------------------------+
// Candle k touched level L from the trade side and closed back on it, near it (rejection).
bool LevelReject(const MqlRates &k, const int d, const double a, const double L)
  {
   if(L <= 0.0 || a <= 0.0) return false;
   if(d > 0) return (k.low <= L + 0.1 * a && k.close > L && k.close - L <= a);
   return (k.high >= L - 0.1 * a && k.close < L && L - k.close <= a);
  }

// Wick setup: the wick against the trend >= 40% of the range and the close in the trend-side 30%.
bool WickSetup(const MqlRates &k, const int d)
  {
   double rg = k.high - k.low;
   if(rg <= 0.0) return false;
   if(d > 0) return (MathMin(k.open, k.close) - k.low >= WICK_MIN * rg && k.close >= k.high - WICK_CLOSE * rg);
   return (k.high - MathMax(k.open, k.close) >= WICK_MIN * rg && k.close <= k.low + WICK_CLOSE * rg);
  }

// Liquidity sweep: beyond the candle before and closed back inside.
bool Swept(const MqlRates &k, const MqlRates &p, const int d)
  {
   if(d > 0) return (k.low < p.low && k.close > p.low);
   return (k.high > p.high && k.close < p.high);
  }

// Fibonacci zones of the H4 / D1 / 3-month legs rejected by candle k: how many in the best cluster (0 none).
int FibTouch(const MqlRates &k, const int d, const double a)
  {
   double ps[16];
   int    n = 0;
   for(int i = 0; i < g_Z.n && n < 16; i++)
     {
      if((g_Z.ty[i] != ZT_FIB && g_Z.ty[i] != ZT_FIBL) || g_Z.dr[i] == -d) continue;
      string nm = g_Z.nm[i];
      if(StringFind(nm, "FIB H4") < 0 && StringFind(nm, "FIB D1") < 0 && StringFind(nm, "FIB 3M") < 0) continue;
      if(!LevelReject(k, d, a, g_Z.p[i])) continue;
      ps[n] = g_Z.p[i];
      n++;
     }
   int best = 0;
   for(int i = 0; i < n; i++)
     {
      int c = 0;
      for(int j = 0; j < n; j++) if(MathAbs(ps[j] - ps[i]) <= 0.3 * a) c++;
      best = MathMax(best, c);
     }
   return best;
  }

// H1 / H4 order block or supply / demand zone rejected by candle k.
bool ObReject(const MqlRates &k, const int d, const double a)
  {
   for(int i = 0; i < g_Z.n; i++)
     {
      if((g_Z.ty[i] != ZT_OB && g_Z.ty[i] != ZT_SD) || g_Z.dr[i] == -d) continue;
      if(StringFind(g_Z.nm[i], "H1") < 0 && StringFind(g_Z.nm[i], "H4") < 0) continue;
      if(LevelReject(k, d, a, g_Z.p[i])) return true;
     }
   return false;
  }

// The swing setups on the last closed H1 candle (+ the H4 candle that closed with it), direction d = swing trend.
void SwingSetups(const int d, string &tags, bool &hp)
  {
   tags = "";
   hp   = false;
   if(g_nh1 < 30) return;
   MqlRates k = g_h1r[0], p = g_h1r[1];
   double   a = g_atrH1;
   //--- strong close (H4 first) with relative volume
   bool   s4 = (g_h4Just && StrongClose(g_h4c, g_nh4c, 0, d));
   bool   s1 = StrongClose(g_h1r, g_nh1, 0, d);
   double rv = s4 ? g_rvH4 : g_rvH1;
   if(s4 || s1) { Tag(tags, "HTFC"); if(rv >= RVOL_HI) Tag(tags, "RV"); }
   //--- wick setups: H1, and the H4 candle that just closed
   bool sweep = false;
   double rvW = 0.0;
   if(WickSetup(k, d))
     {
      bool sw = Swept(k, p, d);
      Tag(tags, sw ? "WSWP" : "WICK");
      if(sw) { sweep = true; rvW = g_rvH1; }
     }
   if(g_h4Just && g_nh4c >= 2 && WickSetup(g_h4c[0], d))
     {
      bool sw = Swept(g_h4c[0], g_h4c[1], d);
      Tag(tags, sw ? "WSWP" : "WICK");
      if(sw) { sweep = true; rvW = MathMax(rvW, g_rvH4); }
     }
   //--- H1 EMA21 / EMA50 pullback
   if(g_e21H1 > 0.0 && g_e50H1 > 0.0 && d * (g_e21H1 - g_e50H1) > 0.0)
     {
      bool pb = (d > 0) ? (k.low <= g_e21H1 + 0.1 * a && k.low >= g_e50H1 - 0.3 * a && k.close > g_e21H1)
                        : (k.high >= g_e21H1 - 0.1 * a && k.high <= g_e50H1 + 0.3 * a && k.close < g_e21H1);
      if(pb) Tag(tags, "EPB");
     }
   //--- Fibonacci zone / cluster (H4 / D1 / 3M legs) rejection
   int nf = FibTouch(k, d, a);
   if(nf >= 2) Tag(tags, "FIBC"); else if(nf == 1) Tag(tags, "FIBZ");
   //--- H1 break of structure
   if(BosAge(g_h1r, g_nh1, g_swH1, d, 0) == 0) Tag(tags, "BOSH");
   //--- previous day POC / VAH / VAL rejection
   if(LevelReject(k, d, a, g_pdPoc) || LevelReject(k, d, a, g_pdVah) || LevelReject(k, d, a, g_pdVal)) Tag(tags, "VPZ");
   //--- H1 / H4 order block, supply / demand rejection
   if(ObReject(k, d, a)) Tag(tags, "OBZ");
   //--- 5X: sweep wick + high volume + H4 with it, or strong close + high volume + strong swing trend + confluence
   hp = (sweep && rvW >= RVOL_HI && g_h4Dir == d) ||
        ((s4 || s1) && rv >= RVOL_HI && g_swLvl == 2 && (HasTag(tags, "FIBC") || HasTag(tags, "OBZ")));
  }

// Live early wick (checked on every M5 close): inside the forming H1 candle price swept the previous H1 low (buy) /
// high (sell), is back inside with a 40% wick so far, and M5 broke structure its way (0 .. 1 candle ago).
bool WickLive(const int d)
  {
   if(g_nh1 < 2) return false;
   double o = iOpen(_Symbol, PERIOD_H1, 0), h = iHigh(_Symbol, PERIOD_H1, 0), l = iLow(_Symbol, PERIOD_H1, 0);
   double px = (d > 0) ? Bid() : Ask(), rg = h - l;
   if(o <= 0.0 || rg <= 0.0 || px <= 0.0) return false;
   MqlRates p = g_h1r[0];
   int g = (d > 0) ? 0 : 1;
   bool bos = (g_sc.bos5[g] >= 0 && g_sc.bos5[g] <= 1);
   if(d > 0) return (l < p.low && px > p.low && MathMin(o, px) - l >= WICK_MIN * rg && bos);
   return (h > p.high && px < p.high && h - MathMax(o, px) >= WICK_MIN * rg && bos);
  }

//+------------------------------------------------------------------+
//| Fakeout re-entry (v1.02)                                         |
//+------------------------------------------------------------------+
// One level for FrSweep: swept by the extreme x (M1 candle jx) by more than 0.05 x ATR M1 and at most FR_DEEP x ATR M5,
// taken back by the last close, price on the trend side of it within FR_PRE candles before the extreme.
// Keeps the strongest level (then the one nearest to the extreme).
void FrLevel(const int d, const double L, const double x, const int jx, const int w, const string nm, int &bw, double &bp, string &bn)
  {
   if(L <= 0.0 || w <= 0) return;
   double pk = 0.05 * g_sc.a1;
   if((d > 0) ? (x >= L - pk) : (x <= L + pk)) return;                  // not swept
   if(MathAbs(L - x) > FR_DEEP * g_atr5) return;                        // crashed through it: no fakeout
   double c0 = g_sc.b[0].close;
   if((d > 0) ? (c0 <= L) : (c0 >= L)) return;                          // not taken back
   bool from = false;
   for(int m = jx + 1; m <= jx + FR_PRE && m < 60; m++)
      if((d > 0) ? (g_sc.b[m].close > L) : (g_sc.b[m].close < L)) { from = true; break; }
   if(!from) return;
   if(w > bw || (w == bw && MathAbs(L - x) < MathAbs(bp - x))) { bw = w; bp = L; bn = nm; }
  }

// The fakeout for a scalp in direction d inside the last FR_LOOK closed M1 candles (g_sc, filled for d): buys = a dip
// below a level, then a close back above it (sells mirrored). Levels: M5 / M15 swing lows (buys) / highs (sells) older
// than the dip, and the hourly levels of the liquidity kind (period / session high-low-open-close, equal highs / lows,
// candle ranges, QM, support / resistance). lv = level, ext = sweep extreme, nm = level name.
bool FrSweep(const int d, double &lv, double &ext, string &nm)
  {
   lv = 0.0; ext = 0.0; nm = "";
   if(g_sc.a1 <= 0.0 || g_atr5 <= 0.0) return false;
   int    jx = 0;
   double x  = (d > 0) ? g_sc.b[0].low : g_sc.b[0].high;
   for(int j = 1; j < FR_LOOK; j++)
     {
      double v = (d > 0) ? g_sc.b[j].low : g_sc.b[j].high;
      if((d > 0) ? (v < x) : (v > x)) { x = v; jx = j; }
     }
   if(x <= 0.0) return false;
   datetime tx = g_sc.b[jx].time;
   int      bw = 0;
   double   bp = 0.0;
   string   bn = "";
   for(int f = 0; f < 2; f++)                                          // M5 / M15 swings from before the dip
     {
      int n = (f == 0) ? g_sc.n5 : g_sc.n15;
      if(n < 10) continue;
      SwL s;
      if(f == 0) ZigZag(g_m5, n, 2, s);
      else       ZigZag(g_m15, n, 2, s);
      for(int q = 0; q < s.n && q < 10; q++)
        {
         if(s.t[q] != -d || s.i[q] < 0 || s.i[q] >= n) continue;
         datetime ts = (f == 0) ? g_m5[s.i[q]].time : g_m15[s.i[q]].time;
         if(ts >= tx) continue;
         FrLevel(d, s.p[q], x, jx, (f == 0) ? 2 : 3, (f == 0) ? "M5 swing" : "M15 swing", bw, bp, bn);
        }
     }
   for(int i = 0; i < g_L.n; i++)                                      // hourly levels of the liquidity kind
     {
      int ty = g_L.lv[i].ty;
      if(ty != ZT_HL && ty != ZT_LIQ && ty != ZT_CRT && ty != ZT_QM && ty != ZT_GEN) continue;
      if(g_L.lv[i].dr != 0 && g_L.lv[i].dr != d) continue;
      FrLevel(d, g_L.lv[i].p, x, jx, g_L.lv[i].w, g_L.lv[i].nm, bw, bp, bn);
     }
   if(bw <= 0) return false;
   lv = bp; ext = x; nm = bn;
   return true;
  }

// Every new M1 candle, after the trend, zones and M5 analysis. Starts when the H1 and H4 trends agree, the M5 trend is
// not with them (and not strongly against), a level was swept and taken back (FrSweep) and the M1 candle that just
// closed went with the trend as a CISD on M1 / M5. Ends when the M5 trend is back, after FR_SEC, when H1 / H4 part,
// or failed: an M1 close beyond the sweep extreme, an M5 close FR_BACK x ATR back beyond the level or a strong M5 trend
// against (then none that way for FR_COOL).
void FrUpdate(void)
  {
   datetime now = TimeCurrent();
   int      hd  = HtfDir();
   if(g_frDir != 0)
     {
      int    d   = g_frDir;
      string why = "";
      bool   bad = false;
      double c1  = iClose(_Symbol, PERIOD_M1, 1);
      if(g_tDir == d)            why = "the scalp trend is back with it";
      else if(now >= g_frUntil)  why = "1 hour over";
      else if(hd != d)           why = "H1 / H4 trends not together any more";
      else if(c1 > 0.0 && ((d > 0) ? (c1 < g_frExt) : (c1 > g_frExt)))
        { why = "M1 close beyond the sweep extreme"; bad = true; }
      else if(g_sc.n5 > 0 && g_atr5 > 0.0 && (long)g_m5[0].time + 300 > (long)g_frT &&
              ((d > 0) ? (g_m5[0].close < g_frLvl - FR_BACK * g_atr5) : (g_m5[0].close > g_frLvl + FR_BACK * g_atr5)))
        { why = "M5 close back beyond the level"; bad = true; }
      else if(g_tDir == -d && g_tLvl == 2)
        { why = "strong M5 trend against"; bad = true; }
      if(why == "") return;
      if(bad) g_frCool[(d > 0) ? 0 : 1] = now + FR_COOL;
      g_last = StringFormat("fakeout re-entry %s ended: %s%s", (d > 0 ? "BUY" : "SELL"), why, (bad ? " - none that way for 30 min" : ""));
      Print(g_last);
      g_frDir = 0; g_frT = 0; g_frUntil = 0; g_frLvl = 0.0; g_frExt = 0.0; g_frNm = "";
     }
   if(hd == 0 || g_tDir == hd) return;                                 // no H1 / H4 trend, or the M5 trend is with it
   if(g_tDir == -hd && g_tLvl == 2) return;                            // strong M5 trend against: no short fakeout
   if(now < g_frCool[(hd > 0) ? 0 : 1] || g_atr1 <= 0.0 || g_atr5 <= 0.0) return;
   if(!FillLive(hd)) return;
   MqlRates k = g_sc.b[0];
   if((hd > 0) ? (k.close <= k.open) : (k.close >= k.open)) return;   // the candle closed with the trend
   if(!CisdM1(hd, g_sc) && !CisdM5(hd, g_m5, g_sc.n5)) return;        // change in state of delivery
   double lv = 0.0, ext = 0.0;
   string nm = "";
   if(!FrSweep(hd, lv, ext, nm)) return;
   g_frDir   = hd;
   g_frT     = now;
   g_frUntil = now + FR_SEC;
   g_frLvl   = lv;
   g_frExt   = ext;
   g_frNm    = nm;
   if(g_revDir == -hd) { g_revDir = 0; g_revUntil = 0; }              // that reversal signal was the fakeout
   g_last = StringFormat("FAKEOUT RE-ENTRY %s: %s %s swept to %s and taken back + CISD | H1 + H4 trend with it, scalp trend not yet",
                         (hd > 0 ? "BUY" : "SELL"), nm, DoubleToString(lv, _Digits), DoubleToString(ext, _Digits));
   Print(g_last);
  }

//+------------------------------------------------------------------+
//| Entries                                                          |
//+------------------------------------------------------------------+
// Scalp (every new M1 candle): the DDRecovery setup engine + EMA 9/21, in the M5 + H1 trend. Any setup is enough.
// v1.02: during a fakeout re-entry the scalps go its way (H1 / H4 trend) on CISD candles, one per M5 candle, never 5X.
void TryEntry(void)
  {
   if(InpMode == SSM_SWING)          { g_state = "Swing-only mode: no scalps"; return; }
   if(g_halted)                      { g_state = "HALTED (Max DD)"; return; }
   if(g_userPause)                   { g_state = "PAUSED from the panel - no new trades"; return; }
   int  d  = g_tDir;
   bool fr = (g_frDir != g_tDir && FrOn(g_frDir));
   if(fr) d = g_frDir;
   if(d == 0)                        { g_state = "no scalp trend - waiting"; return; }
   if(TimeCurrent() < g_pauseUntil)  { g_state = "spike pause"; return; }
   string nw = "";
   if(NewsPhase(nw) > 0)             { g_state = "news pause"; return; }
   if(FridayWindow(TimeCurrent()))   { g_state = "Friday close - no new trades (weekend)"; return; }
   if(GroupClosing())                { g_state = "group profit close running"; return; }
   if(DdrBusy())                     { g_state = "DDRecovery is closing a group - waiting"; return; }
   string tags = "";
   bool   hp   = false;
   double x[NF];
   ArrayInitialize(x, 0.0);
   Evaluate(d, tags, hp, x);
   if(fr && !HasTag(tags, "CISD"))   { g_state = "fakeout re-entry: waiting for a CISD candle"; return; }
   if(tags == "") { g_state = "waiting for a scalp setup"; return; }
   datetime m5 = iTime(_Symbol, PERIOD_M5, 0);
   if(fr && m5 != 0 && m5 == g_frM5) { g_state = "fakeout re-entry: one scalp per M5 candle"; return; }
   if(fr) hp = false;                                                  // never 5X before the M5 trend is back
   string src = "", why = "";
   double p    = SignalProb(x, src);
   double mult = LotMult(hp, p, g_ks * d, g_hurst, g_vr, why);
   bool   e9   = (!fr && HasTag(tags, "E921"));                        // FR: no EMA 9/21 exit (the M5 EMAs still lag)
   double w    = EntryWeight(d, e9, why);
   double lot  = MathMax(InpScalpLot * mult * w * LotScale(), LotFloor(InpScalpLot));
   if(!ClaimCandle(XEnt(d))) { g_state = "this M1 candle already has a new entry (DDRecovery)"; return; }
   string ps   = (p >= 0.0) ? StringFormat("p%d|", (int)MathRound(p * 100.0)) : "";
   string mk   = (mult > 1.0) ? "HP|" : ((mult < 1.0) ? "LO|" : "");
   string fk   = fr ? "FR|" : "";
   g_sig = StringFormat("%s %s%s | %s | %s", (d > 0 ? "BUY" : "SELL"), (fr ? "FAKEOUT RE-ENTRY " : ""), tags,
                        (p >= 0.0 ? StringFormat("p %.0f%% (%s)", p * 100.0, src) : "p -"), why);
   ArrayCopy(g_curX, x);
   double hd = HedgeLive(d);
   g_recX   = true;
   g_newHD  = hd;
   g_newFam = 1;
   g_newE9  = e9;
   bool ok  = SendSplit(d, lot, "SSM|S|" + fk + mk + ps + tags, false);
   g_recX   = false;
   g_newHD  = 0.0;
   g_newFam = 0;
   g_newE9  = false;
   if(ok)
     {
      if(fr) g_frM5 = m5;
      g_last  = StringFormat("%s %s %.2f (x%.2f) %s | hedge %.1f ATR", (fr ? "FAKEOUT RE-ENTRY SCALP" : "SCALP"), (d > 0 ? "BUY" : "SELL"),
                             FloorLot(lot), lot / InpScalpLot, tags, (g_atr5 > 0.0 ? hd / g_atr5 : 0.0));
      g_state = "scalp sent";
      PrintFormat("Scalp: %s | %s", g_last, g_sig);
     }
  }

// Swing (every new H1 candle; live = the early-wick check on every M5 close), only with the H4 / D1 trend.
void TrySwing(const bool live)
  {
   if(InpMode == SSM_SCALP) { g_swState = "Scalp-only mode: no swings"; return; }
   if(g_halted || g_userPause) { g_swState = g_halted ? "HALTED" : "PAUSED"; return; }
   int d = g_swDir;
   if(d == 0) { g_swState = "no swing trend (H4 EMA21/50 + D1 EMA50 not together)"; return; }
   string nw = "";
   if(NewsPhase(nw) > 0)            { g_swState = "news - no new swing"; return; }
   if(FridayWindow(TimeCurrent()))  { g_swState = "Friday close - no new swing"; return; }
   if(TimeCurrent() < g_pauseUntil) { g_swState = "spike pause"; return; }
   if(DdrBusy())                    { g_swState = "DDRecovery is closing a group - waiting"; return; }
   if(g_nh1 < 30 || g_atrH1 <= 0.0 || g_atr4 <= 0.0) { g_swState = "loading H1 / H4 data"; return; }
   datetime h1 = iTime(_Symbol, PERIOD_H1, 0);
   if(h1 == 0 || h1 == g_lastSwing) return;                            // one swing per H1 candle
   string tags = "";
   bool   hp   = false;
   if(live)
     {
      if(g_wklH1 == h1 || !WickLive(d)) return;
      g_wklH1 = h1;
      tags = "WKL";
     }
   else SwingSetups(d, tags, hp);
   if(tags == "") { g_swState = "waiting for a swing setup (H1 / H4 close)"; return; }
   //--- lot: swing lot (x5X on a high-probability setup) x context x scale, never below 0.25X
   string why = "";
   double m   = hp ? InpHighProbMult : 1.0;
   if(hp) why = StringFormat("5X setup x%.1f", InpHighProbMult);
   if(!hp && HtfWith(d, RVOL_HI))  { m *= 1.25; why += " HTF close + volume x1.25"; }
   else if(!hp && g_rvH1 < RVOL_LO) { m *= 0.75; why += StringFormat(" low volume (RVOL %.2f) x0.75", g_rvH1); }
   if(g_ks * d <= -KAL_DIR)         { m *= 0.75; why += " Kalman against x0.75"; }
   double lot = MathMax(InpSwingLot * m * LotScale(), LotFloor(InpSwingLot));
   double px  = (d > 0) ? Ask() : Bid();
   double hd  = SwingHD(d, px);
   if(hd <= 0.0) hd = SW_HEDGE_ATR * A4();
   double t1 = 0.0, t2 = 0.0;
   SwingTargets(d, px, t1, t2);
   g_swSig  = StringFormat("%s %s%s | score %.2f | RVOL H1 %.2f%s", (d > 0 ? "BUY" : "SELL"), tags, (hp ? " (5X)" : ""), SwingScore(d),
                           g_rvH1, (why != "" ? " | " + why : ""));
   g_newHD  = hd;
   g_newFam = 2;
   g_newT1  = t1;
   g_newT2  = t2;
   string cm = "SSM|W|";
   if(hp) cm += "HP|";
   bool ok  = SendSplit(d, lot, cm + tags, false);
   g_newHD  = 0.0;
   g_newFam = 0;
   g_newT1  = 0.0;
   g_newT2  = 0.0;
   if(!ok) return;
   g_lastSwing = h1;
   MarkCandle(XEnt(d));
   g_last = StringFormat("SWING %s %.2f %s | hedge %.1f ATR(H4) | T1 %s T2 %s", (d > 0 ? "BUY" : "SELL"), FloorLot(lot), tags,
                         hd / A4(), DoubleToString(t1, _Digits), DoubleToString(t2, _Digits));
   g_swState = "swing sent";
   Print("Swing: ", g_last, " | ", g_swSig);
   TgSend(_Symbol + " " + g_last);
  }
//+------------------------------------------------------------------+
//| Management (one action per tick, re-read next tick)              |
//+------------------------------------------------------------------+
// Real result of the last close: profit + swap + commission + fee of the closing deal (+ the opening commission
// share when asked). The estimate while the deal is not in the history yet.
double LastCloseNet(const double fallback, const double openComm)
  {
   ulong deal = g_lastDeal;
   if(deal == 0 || !HistoryDealSelect(deal)) return fallback;
   return HistoryDealGetDouble(deal, DEAL_PROFIT) + HistoryDealGetDouble(deal, DEAL_SWAP) +
          HistoryDealGetDouble(deal, DEAL_COMMISSION) + HistoryDealGetDouble(deal, DEAL_FEE) + openComm;
  }

// Close v lots of position i (all of it when v covers it). A part close never leaves less than the minimum lot:
// a winner then closes in full, a loser closes less (or nothing). real = money it really made / lost.
// Afterwards g_doneVol = the lots really closed (a partial fill closes less: the rest stays open, its links stay).
bool CloseVol(const int i, const double v, const string why, const bool addOpenComm, double &real)
  {
   double st = VStep(), mn = VMin(), vol = g_p[i].vol;
   if(vol <= 0.0) return false;
   bool   full = (v >= vol - st * 0.5);
   double part = full ? vol : FloorLot(v);
   if(!full && vol - part < mn - 1e-9)
     {
      if(g_p[i].money > 0.0) { full = true; part = vol; }
      else part = FloorLot(vol - mn);
     }
   if(!full && part < mn - 1e-9) return false;
   double cpl = CommPerLot(g_p[i].pid);
   if(!CloseTk(g_p[i].tk, part, why)) return false;
   if(g_doneVol > 0.0 && g_doneVol < part - st * 0.5) { part = g_doneVol; full = false; }
   g_doneVol = part;
   real = LastCloseNet(g_p[i].money / vol * part, addOpenComm ? cpl * part : 0.0);
   if(full) DelGV(g_p[i].tk);
   LogAct(full ? "close" : "close part", g_p[i].tk, g_p[i].dir, part, StringFormat("%s %+.2f", why, real));
   return true;
  }

// Booked money -> pool (daily), booked / recovered / net today.
void Booked(const double real)
  {
   PoolAdd(real);
   if(real >= 0.0) DayAdd("DB", real); else DayAdd("DR", -real);
   DayAdd("DNET", real);
  }

int ParentIdx(const int h)
  {
   for(int j = 0; j < g_n; j++) if(g_p[j].kind == 1 && g_p[j].tk == g_p[h].parent) return j;
   return -1;
  }

// Book a whole trade into the pool. A booked hedge anchors its trade (its next hedge needs a fresh move).
bool Book(const int i, const string why)
  {
   if(Cooling(g_p[i].tk)) return false;
   double real = 0.0;
   if(!CloseVol(i, g_p[i].vol, why, true, real)) return false;
   Booked(real);
   g_lastReal = real;
   if(g_p[i].kind == 2 && g_doneVol >= g_p[i].vol - VStep() * 0.5)
     {
      int o = ParentIdx(i);
      if(o >= 0) GSet(GK("A", g_p[o].tk), (g_p[o].dir > 0) ? Bid() : Ask());
     }
   g_last = StringFormat("%s: #%I64u %+.2f -> pool", why, g_p[i].tk, real);
   return true;
  }

// Book part of a trade into the pool (the rest keeps running).
bool BookPart(const int i, const double v, const string why)
  {
   if(Cooling(g_p[i].tk)) return false;
   double real = 0.0;
   if(!CloseVol(i, v, why, true, real)) return false;
   Booked(real);
   g_lastReal = real;
   g_last = StringFormat("%s: #%I64u %.2f lots %+.2f -> pool", why, g_p[i].tk, g_doneVol, real);
   return true;
  }

// Book a trade; a scalp that never needed a hedge and is booked in profit is a clean win for learning.
bool BookScalp(const int i, const string why)
  {
   ulong tk    = g_p[i].tk;
   bool  clean = (g_p[i].fam == 1 && g_p[i].lt == 0 && !g_p[i].man && !g_p[i].anch && g_p[i].money > 0.0);
   if(!Book(i, why)) return false;
   if(clean) LiveResult(tk, 1);
   return true;
  }

// Maths hedge: a trade the hedge distance against -> one hedge of the same lots.
//   fresh trade: its distance stored at entry (scalp: 30 min, swing: 1 day) from its open;
//   DCA leg: its basket's distance from the basket's first trade (the whole basket is hedged at one price);
//   anchored trade (hedge booked before / orphan / taken over past it): the live distance from the anchor.
//   Friday evening (weekend-closed symbols): a losing swing gets its full hedge now.
//   While a DDRecovery shield is open, a hedge waits when it would flip the symbol net past zero (no over-hedge).
bool Hedges(void)
  {
   g_hedgeWait = "";
   if(g_atr5 <= 0.0) return false;
   double bid = Bid(), ask = Ask(), mn = VMin();
   bool   fri = FridayWindow(TimeCurrent());
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].hIdx >= 0) continue;
      ulong  tk  = g_p[i].tk;
      double hg  = GGet(GK("HG", tk), 0.0);
      if(hg > 0.0 && (double)TimeCurrent() - hg < HG_WAIT) continue;    // its hedge was just sent (not listed yet)
      int    d   = g_p[i].dir, fam = g_p[i].fam;
      double base, hd;
      if(g_p[i].anch)               { base = GGet(GK("A", tk), g_p[i].open); hd = FamHD(fam, d); }
      else if(g_p[i].par >= 0)
        {
         int o = g_p[i].par;
         base = g_p[o].anch ? GGet(GK("A", g_p[o].tk), g_p[o].open) : g_p[o].open;
         hd   = g_p[o].anch ? FamHD(fam, d) : GGet(GK("HD", g_p[o].tk), FamHD(fam, d));
        }
      else                          { base = g_p[i].open; hd = GGet(GK("HD", tk), FamHD(fam, d)); }
      double against = (d > 0) ? base - bid : ask - base;
      bool   friLock = (fri && fam == 2 && g_p[i].money < 0.0 && !GlobalVariableCheck(GK("FH", tk)));
      if(!friLock && (hd <= 0.0 || against < hd)) continue;
      double v = g_p[i].vol;
      if(g_ddrShieldV > 0.0 && d * g_symNet < v - 1e-9)
        {
         g_hedgeWait = StringFormat("hedge for #%I64u waits: DDRecovery shield %.2f lots already covers the net", tk, g_ddrShieldV);
         continue;
        }
      double room = LimitRoom(-d);
      if(room >= 0.0 && room < v)
        {
         v = FloorLot(room);
         if(v < mn - 1e-9) { g_hedgeWait = "symbol volume limit: no room for a hedge"; continue; }
        }
      ulong htk = SendOne(-d, v, "SSMH" + IntegerToString((long)tk), true);
      if(htk == 0) continue;
      GSet(GK("H", htk), (double)tk);
      GSet(GK("F", htk), (double)fam);
      GSet(GK("HG", tk), (double)TimeCurrent());
      GlobalVariableDel(GK("P", htk));
      GlobalVariableDel(GK("P", tk));                         // the trade's trail restarts after the hedge
      if(friLock) GSet(GK("FH", tk), 1.0);
      if(fam == 1 && g_p[i].lt == 0 && !g_p[i].man && !g_p[i].anch) LiveResult(tk, 0);   // its first hedge: a loss to learn
      string why = friLock ? "Friday: losing swing locked for the weekend"
                           : StringFormat("%.2f against = %.1f ATR%s maths distance", against, hd / MathMax((fam == 2 ? A4() : g_atr5), 1e-9),
                                          (fam == 2 ? "(H4)" : ""));
      g_last = StringFormat("hedge %.2f for %s #%I64u (%s)", v, (fam == 2 ? "swing" : "scalp"), tk, why);
      Print(g_last);
      LogAct("hedge", htk, -d, v, g_last);
      TgSend(_Symbol + " " + g_last);
      return true;
     }
   return false;
  }

// A trade + hedge whose lots differ (DDRecovery paid one leg down, a manual part close, a hedge cut by the volume
// limit): when the bigger leg is winning, its extra lots are booked into the pool -> the lock is even again.
bool LockEven(void)
  {
   double mn = VMin();
   for(int i = 0; i < g_n; i++)
     {
      int h = g_p[i].hIdx;
      if(g_p[i].kind != 1 || h < 0) continue;
      double diff = g_p[i].vol - g_p[h].vol;
      if(MathAbs(diff) < mn - 1e-9) continue;
      int b = (diff > 0.0) ? i : h;
      if(g_p[b].money <= 0.0 || Cooling(g_p[b].tk)) continue;
      double v = FloorLot(MathAbs(diff));
      if(v < mn - 1e-9) continue;
      if(BookPart(b, v, "lock trimmed to even")) return true;
     }
   return false;
  }

// GROUP PROFIT (scalp family only): scalps + their hedges (3+, at least one losing) in net profit -> the peak is
// tracked; when the net gives back 30% of it (still > 0) all of them are closed together. Swings never take part.
bool InGroup(const int i) { return ((g_p[i].kind == 1 || g_p[i].kind == 2) && g_p[i].fam == 1); }

bool BookGroup(void)
  {
   double vpp = ValuePerPrice();
   int    n = 0, nl = 0;
   double net = 0.0, lots = 0.0;
   for(int i = 0; i < g_n; i++)
     {
      if(!InGroup(i)) continue;
      n++;
      net  += g_p[i].money;
      lots += g_p[i].vol;
      if(g_p[i].money < 0.0) nl++;
     }
   if(GroupClosing())
     {
      if(n == 0) { GSet(GS("GX"), 0.0); return false; }
      SetBusy(10);
      bool any = false;
      int  done = 0;
      for(int pass = 0; pass < 2 && done < 5; pass++)          // winners first, then losers: the pool (never below 0)
         for(int i = 0; i < g_n && done < 5; i++)              // must hold the profit before a loss is taken out of it
           {
            if(!InGroup(i)) continue;
            if((pass == 0) != (g_p[i].money >= 0.0)) continue;
            bool ok = (g_p[i].kind == 1) ? BookScalp(i, "group profit") : Book(i, "group profit");
            if(ok) { any = true; done++; }
           }
      return any;
     }
   if(n < GP_MIN_N || nl == 0 || vpp <= 0.0 || g_atr5 <= 0.0 || net <= 0.0)
     {
      if(GGet(GS("GPK"), 0.0) != 0.0) GSet(GS("GPK"), 0.0);
      return false;
     }
   double minPk = GP_MIN_ATR * g_atr5 * vpp * lots;
   double pk = GGet(GS("GPK"), 0.0);
   if(GGet(GS("GPN"), 0.0) != (double)n) { GSet(GS("GPN"), (double)n); pk = 0.0; }   // group changed: peak restarts
   if(net > pk) { pk = net; GSet(GS("GPK"), pk); }
   if(pk < minPk || net > (1.0 - GP_GIVE) * pk) return false;
   GSet(GS("GX"), (double)(TimeCurrent() + GX_SEC));
   GSet(GS("GPK"), 0.0);
   SetBusy(GX_SEC);
   g_last = StringFormat("GROUP PROFIT: %d scalp-family trades (%d losing) net %+.2f (peak %.2f) - closing all together", n, nl, net, pk);
   Print(g_last);
   TgSend(_Symbol + " " + g_last);
   return true;
  }

// Pool -> cut the oldest losing trade whose hedge was already booked (anchored). A fresh trade / DCA basket is never
// cut - it gets its own trail / hedge. A trade marked for a targeted pay-down (GV LP) goes first.
int OldestLoser(void)
  {
   int o = -1;
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].hIdx >= 0 || !g_p[i].anch) continue;
      if(g_p[i].money >= 0.0 || g_p[i].vol <= 0.0 || Cooling(g_p[i].tk)) continue;
      if(o < 0 || g_p[i].tmsc < g_p[o].tmsc) o = i;
     }
   return o;
  }

int PayTarget(void)
  {
   int o = -1;
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].hIdx >= 0 || g_p[i].money >= 0.0 || Cooling(g_p[i].tk)) continue;
      if(GGet(GK("LP", g_p[i].tk), 0.0) <= 0.0) continue;
      if(o < 0 || g_p[i].tmsc < g_p[o].tmsc) o = i;
     }
   return (o >= 0) ? o : OldestLoser();
  }

bool PayDown(void)
  {
   if(DdrBusy()) return false;                                // DDRecovery is closing: no cut now
   double pool = Pool();
   if(pool <= 0.0) return false;
   int o = PayTarget();
   if(o < 0) return false;
   double lpl = -g_p[o].money / g_p[o].vol;                   // loss per lot (commission included)
   if(lpl <= 0.0) return false;
   double mn = VMin(), st = VStep(), vol = g_p[o].vol;
   double v = FloorLot(pool / (lpl * 1.02));                  // 2% kept for slippage
   if(v < mn - 1e-9) return false;                            // pool too small yet
   if(v >= vol - st * 0.5) v = vol;
   else if(vol - v < mn - 1e-9)
     {
      v = FloorLot(vol - mn);                                 // leave a valid remainder
      if(v < mn - 1e-9) return false;
     }
   ulong  tk = g_p[o].tk;
   double lp = GGet(GK("LP", tk), 0.0);
   double real = 0.0;
   if(!CloseVol(o, v, "recovery cut", false, real)) return false;
   Booked(real);
   v = g_doneVol;
   if(lp > 0.0 && v < vol - st * 0.5)
     {
      if(lp + real <= 0.0) GlobalVariableDel(GK("LP", tk)); else GSet(GK("LP", tk), lp + real);
     }
   g_last = StringFormat("recovery: cut %.2f of %s#%I64u (%.2f loss paid)", v, (lp > 0.0 ? "targeted " : "oldest "), tk, -real);
   Print(g_last);
   return true;
  }

// Trade + its hedge. Net in profit -> both closed. Locked in loss -> the pool left after the older losers pays it
// down, the same lots from both legs (profit leg first).
bool GroupExit(void)
  {
   double pool = Pool();
   int    ol   = OldestLoser();
   double st = VStep(), mn = VMin();
   for(int i = 0; i < g_n; i++)
     {
      int h = g_p[i].hIdx;
      if(g_p[i].kind != 1 || h < 0 || Cooling(g_p[i].tk) || Cooling(g_p[h].tk)) continue;
      double v      = MathMin(g_p[i].vol, g_p[h].vol);
      double perLot = g_p[i].money / g_p[i].vol + g_p[h].money / g_p[h].vol;
      if(perLot <= 0.0)
        {
         if(DdrBusy()) continue;
         double avail = (ol < 0 || g_p[ol].tmsc > g_p[i].tmsc) ? pool : 0.0;
         double lpl   = -perLot;
         if(avail <= 0.0 || lpl <= 0.0) continue;
         double can = FloorLot(avail / (lpl * 1.02));
         if(can < mn - 1e-9) continue;
         if(can < v - st * 0.5)
           {
            v = can;
            if(g_p[i].vol - v < mn - 1e-9 || g_p[h].vol - v < mn - 1e-9)
              {
               v = FloorLot(MathMin(g_p[i].vol, g_p[h].vol) - mn);
               if(v < mn - 1e-9) continue;
              }
           }
        }
      int a = (g_p[i].money / g_p[i].vol >= g_p[h].money / g_p[h].vol) ? i : h;   // profit leg first
      int b = (a == i) ? h : i;
      double va = (g_p[a].vol - v < mn - 1e-9) ? g_p[a].vol : v;
      double vb = (g_p[b].vol - v < mn - 1e-9) ? g_p[b].vol : v;
      double ra = 0.0, rb = 0.0;
      if(!CloseVol(a, va, "trade + hedge exit", true, ra)) return false;
      Booked(ra);
      double da = g_doneVol;
      bool aGone = (g_p[a].vol - da <= st * 0.5);
      if(da < va - st * 0.5)                                 // partial fill: the other leg closes the same lots
         vb = (g_p[b].vol - da < mn - 1e-9) ? g_p[b].vol : FloorLot(da);
      if(!CloseVol(b, vb, "trade + hedge exit", true, rb))
        {
         if(aGone)                                           // a is gone: b stands alone, anchored (pool cuts it later)
           {
            GlobalVariableDel(GK("H", g_p[b].tk));
            GSet(GK("A", g_p[b].tk), (g_p[b].dir > 0) ? Bid() : Ask());
           }
         return true;
        }
      Booked(rb);
      double db = g_doneVol;
      bool aLeft = !aGone, bLeft = (g_p[b].vol - db > st * 0.5);
      if(aLeft != bLeft)                                     // one leg left over (unequal lots): unlink + anchor it
        {
         int r = aLeft ? a : b;
         GlobalVariableDel(GK("H", g_p[r].tk));
         GSet(GK("A", g_p[r].tk), (g_p[r].dir > 0) ? Bid() : Ask());
        }
      g_last = StringFormat("trade + hedge exit #%I64u: %.2f + %.2f lots, %+.2f", g_p[i].tk, da, db, ra + rb);
      Print(g_last);
      return true;
     }
   return false;
  }

// Hedges trail and book in profit (scalp: ATR M5 + trend score, swing: ATR H4 + swing score). A hedge booked at a
// strong zone: the trend still with the trade -> its profit funds one DCA leg now (lock DCA, GV LK);
// the trend turned -> the trade goes first in the pool's pay-down (GV LP).
bool HedgeTrails(void)
  {
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 2 || Cooling(g_p[i].tk)) continue;
      int  fam = g_p[i].fam;
      bool hit = (fam == 2) ? TrailHitK(GK("P", g_p[i].tk), g_p[i].dir, g_p[i].dist, g_p[i].money, A4(), 2)
                            : TrailHitK(GK("P", g_p[i].tk), g_p[i].dir, g_p[i].dist, g_p[i].money, g_atr5, 0);
      if(!hit) continue;
      int  o   = ParentIdx(i);
      double px = (g_p[i].dir > 0) ? Bid() : Ask();
      bool sz  = AtStrongZone(px, (fam == 2) ? g_atrH1 : g_atr5);
      if(!Book(i, "hedge booked")) return false;
      if(o >= 0 && sz && g_lastReal > 0.0)
        {
         int d = g_p[o].dir;
         if(TrendWith(fam, d)) { GSet(GK("LK", g_p[o].tk), g_lastReal); g_last += " | strong zone, trend with it: funds one DCA leg"; }
         else                  { GSet(GK("LP", g_p[o].tk), g_lastReal); g_last += " | strong zone, trend turned: targeted pay-down"; }
        }
      Print(g_last);
      return true;
     }
   return false;
  }

// Swing partials: 1/3 at T1 (first zone / 1.272 extension), 1/3 at T2 (1.618 extension), the rest runs.
bool SwingPartials(void)
  {
   double bid = Bid(), ask = Ask(), mn = VMin();
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].fam != 2 || g_p[i].lt != 0 || g_p[i].hIdx >= 0 || Cooling(g_p[i].tk)) continue;
      ulong tk = g_p[i].tk;
      int done = (int)GGet(GK("TD", tk), 0.0);
      if(done >= 2) continue;
      double tg = GGet(GK((done == 0) ? "T1" : "T2", tk), 0.0);
      if(tg <= 0.0) continue;
      int    d  = g_p[i].dir;
      double px = (d > 0) ? bid : ask;
      if(d * (px - tg) < 0.0 || g_p[i].money <= 0.0 || g_p[i].dist <= 0.0) continue;
      double part = FloorLot(g_p[i].vol * ((done == 0) ? T1_FRAC : 0.5));
      if(part < mn - 1e-9 || g_p[i].vol - part < mn - 1e-9) { GSet(GK("TD", tk), (double)(done + 1)); continue; }   // too small to split
      if(!BookPart(i, part, (done == 0) ? "swing T1: 1/3 booked" : "swing T2: 1/3 booked")) return false;
      GSet(GK("TD", tk), (double)(done + 1));
      TgSend(_Symbol + " " + g_last);
      return true;
     }
   return false;
  }

// Pullback legs: booked at the impulse extreme they were opened for (GV TG).
bool PullbackTargets(void)
  {
   double bid = Bid(), ask = Ask();
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].lt != 2 || g_p[i].hIdx >= 0 || Cooling(g_p[i].tk)) continue;
      double tg = GGet(GK("TG", g_p[i].tk), 0.0);
      int    d  = g_p[i].dir;
      if(tg <= 0.0 || g_p[i].money <= 0.0 || d * (((d > 0) ? bid : ask) - tg) < 0.0) continue;
      return Book(i, "pullback leg at the impulse extreme");
     }
   return false;
  }

// LIFO: the newest DCA leg in profit is booked when price is back at the previous leg's open (the first trade's open
// for leg 1): the pool keeps its profit and the level can be used again.
bool LifoExit(void)
  {
   double bid = Bid(), ask = Ask();
   for(int o = 0; o < g_n; o++)
     {
      if(g_p[o].kind != 1 || g_p[o].nLeg == 0 || g_p[o].bHedged) continue;
      if(GlobalVariableCheck(GK("BX", g_p[o].tk))) continue;
      int nw = -1;
      for(int i = 0; i < g_n; i++) if(g_p[i].par == o && (nw < 0 || g_p[i].tmsc > g_p[nw].tmsc)) nw = i;
      if(nw < 0 || g_p[nw].hIdx >= 0 || Cooling(g_p[nw].tk) || g_p[nw].money <= 0.0) continue;
      int pv = o;
      for(int i = 0; i < g_n; i++)
         if(g_p[i].par == o && i != nw && g_p[i].tmsc < g_p[nw].tmsc && (pv == o || g_p[i].tmsc > g_p[pv].tmsc)) pv = i;
      int d = g_p[o].dir;
      if(d * (((d > 0) ? bid : ask) - g_p[pv].open) < 0.0) continue;
      return Book(nw, "LIFO: newest DCA leg booked");
     }
   return false;
  }

// EMA 9/21 scalps: booked in profit when an M5 candle that closed after the entry closes against EMA21 (strong
// trend) / EMA9 (normal).
bool EmaExits(void)
  {
   if(g_sc.n5 < 1) return false;
   double e9 = g_sc.e9m5[0], e21 = g_sc.e21m5[0], c = g_m5[0].close;
   long   endT = (long)g_m5[0].time + 300;
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].fam != 1 || g_p[i].hIdx >= 0 || Cooling(g_p[i].tk)) continue;
      if(g_p[i].par >= 0 && !g_p[g_p[i].par].bHedged) continue;
      if(g_p[i].nLeg > 0 && !g_p[i].bHedged) continue;
      if(!GlobalVariableCheck(GK("E9", g_p[i].tk))) continue;
      if(g_p[i].money <= 0.0 || g_p[i].dist <= 0.0 || endT <= g_p[i].tmsc / 1000) continue;
      int    d  = g_p[i].dir;
      double lv = (g_tLvl == 2 && g_tDir == d) ? e21 : e9;
      if(lv <= 0.0 || c <= 0.0) continue;
      if(d * (c - lv) < 0.0) return BookScalp(i, (lv == e21) ? "EMA 9/21: M5 close past EMA21" : "EMA 9/21: M5 close past EMA9");
     }
   return false;
  }

// Single trades (no basket, no hedge): scalps on the trend-score trail, swings on the ATR(H4) + H1 structure trail.
bool Trails(void)
  {
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].hIdx >= 0 || Cooling(g_p[i].tk)) continue;
      if(g_p[i].par >= 0 && !g_p[g_p[i].par].bHedged) continue;          // basket leg
      if(g_p[i].nLeg > 0 && !g_p[i].bHedged) continue;                   // basket parent
      if(g_p[i].fam == 2)
        {
         if(SwingExitHit(GK("P", g_p[i].tk), g_p[i].dir, g_p[i].dist, g_p[i].money))
           {
            if(!Book(i, "swing booked (trail)")) return false;
            TgSend(_Symbol + " " + g_last);
            return true;
           }
        }
      else if(TrailHitK(GK("P", g_p[i].tk), g_p[i].dir, g_p[i].dist, g_p[i].money, g_atr5, 0)) return BookScalp(i, "scalp booked (trail)");
     }
   return false;
  }

// DCA BASKET EXIT: first trade + its legs trail as ONE trade on the average price (scalp: trend-score trail; swing:
// ATR(H4) + H1 structure); hit in profit -> the legs, then the first trade, are closed (GV BX keeps it going).
bool BasketExit(void)
  {
   double bid = Bid(), ask = Ask();
   for(int o = 0; o < g_n; o++)
     {
      if(g_p[o].kind != 1 || g_p[o].dpar != 0) continue;
      string bx = GK("BX", g_p[o].tk);
      if(!GlobalVariableCheck(bx))
        {
         if(g_p[o].nLeg == 0 || g_p[o].bHedged) continue;
         int    d    = g_p[o].dir;
         double dist = (d > 0) ? bid - g_p[o].bPx : g_p[o].bPx - ask;
         bool   hit  = (g_p[o].fam == 2) ? SwingExitHit(GK("BP", g_p[o].tk), d, dist, g_p[o].bMoney)
                                         : TrailHitK(GK("BP", g_p[o].tk), d, dist, g_p[o].bMoney, g_atr5, 0);
         if(!hit) continue;
         GSet(bx, 1.0);
         g_last = StringFormat("basket #%I64u: %d legs, %.2f lots, %+.2f - trail hit, closing", g_p[o].tk, g_p[o].nLeg, g_p[o].bVol, g_p[o].bMoney);
         Print(g_last);
         TgSend(_Symbol + " " + g_last);
        }
      SetBusy(BUSY_BX_SEC);
      for(int i = 0; i < g_n; i++)                                       // legs first (a hedged leg stays with its hedge)
         if(g_p[i].par == o && g_p[i].hIdx < 0) return Book(i, "basket booked");
      if(g_p[o].hIdx >= 0) { GlobalVariableDel(bx); continue; }          // first trade hedged meanwhile: stays with its hedge
      return BookScalp(o, "basket booked");
     }
   return false;
  }

// SMART DCA on a fresh trade (not hedged / anchored) in loss, while its trend is still with it (trend flip = OFF):
//   leg k at the k-th smart level (DcaLevels), >= 0.15 x hd beyond the deepest leg, below the hedge level,
//   on an M1 rejection / micro break; 1 leg per M1 candle on the symbol (shared with DDRecovery).
//   Lot: what the pool + basket profit can pay down to the hedge level (floor 0.25X), x scale; 2X only with trend +
//   Kalman + strong zone + calm volatility + learning positive + pool, as many as the trend score allows.
// LOCK DCA: a hedge booked at a strong zone with the trend still with the trade funds one leg at once (GV LK).
bool AutoDCA(void)
  {
   if(g_halted || g_userPause || g_atr5 <= 0.0 || TimeCurrent() < g_pauseUntil || FridayWindow(TimeCurrent()) || GroupClosing() || DdrBusy())
      return false;
   string nw = "";
   if(NewsPhase(nw) > 0) return false;
   if(CandleTaken(XDca())) return false;
   double bid = Bid(), ask = Ask(), vpp = ValuePerPrice();
   //--- lock DCA
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].hIdx >= 0) continue;
      double lk = GGet(GK("LK", g_p[i].tk), 0.0);
      if(lk <= 0.0) continue;
      GlobalVariableDel(GK("LK", g_p[i].tk));                 // one leg only, sent or not
      int    d   = g_p[i].dir, fam = g_p[i].fam;
      ulong  bp  = (g_p[i].dpar > 0) ? g_p[i].dpar : g_p[i].tk;
      if(!TrendWith(fam, d)) continue;
      int    dn  = (int)GGet(GK("DN", bp), 0.0);
      if(dn >= DCA_TOTAL) continue;
      double famLot = (fam == 2) ? InpSwingLot : InpScalpLot;
      double base   = famLot * LotScale();
      double hd     = FamHD(fam, d);
      double pay    = (hd > 0.0 && vpp > 0.0) ? (lk + Pool()) / (hd * vpp) : base;
      double lot    = MathMax(MathMin(base, pay), LotFloor(famLot));
      if(!ClaimCandle(XDca())) return false;
      g_newPar = bp;
      g_newFam = fam;
      bool ok = SendSplit(d, lot, "SSMD" + IntegerToString((long)bp), false);
      g_newPar = 0;
      g_newFam = 0;
      if(!ok) return false;
      GSet(GK("DN", bp), (double)(dn + 1));
      g_last = StringFormat("LOCK DCA %s %.2f on #%I64u (hedge profit %.2f at a strong zone funds it)", (d > 0 ? "BUY" : "SELL"), FloorLot(lot), bp, lk);
      Print(g_last);
      return true;
     }
   //--- smart DCA
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].lt != 0 || g_p[i].dpar != 0 || g_p[i].hIdx >= 0 || g_p[i].anch || g_p[i].bHedged) continue;
      int   d  = g_p[i].dir, fam = g_p[i].fam;
      ulong tk = g_p[i].tk;
      if(!TrendWith(fam, d)) continue;                                   // trend flipped: DCA off on this side
      if(GlobalVariableCheck(GK("BX", tk))) continue;
      int k  = g_p[i].nLeg;
      int dn = (int)GGet(GK("DN", tk), 0.0);
      if(k >= DCA_LEGS || dn >= DCA_TOTAL) continue;
      double hd      = GGet(GK("HD", tk), FamHD(fam, d));
      double against = (d > 0) ? g_p[i].open - bid : ask - g_p[i].open;
      if(hd <= 0.0 || against < DCA_LO * hd || against >= hd) continue;
      double T   = (fam == 2) ? SwingScore(d) : TrendScore(d);
      double atr = (fam == 2) ? g_atrH1 : g_atr5;
      double lv[3];
      bool   strong[3];
      DcaLevels(d, g_p[i].open, hd, atr, T, lv, strong);
      if(against < lv[k]) continue;
      double deep = 0.0;
      for(int j = 0; j < g_n; j++)
         if(g_p[j].par == i) deep = MathMax(deep, (d > 0) ? g_p[i].open - g_p[j].open : g_p[j].open - g_p[i].open);
      if(k > 0 && against < deep + DCA_SPACE * hd) continue;            // legs never bunch at one price
      if(!M1Turn(d)) continue;                                          // rejection / micro break first
      //--- lot
      double famLot = (fam == 2) ? InpSwingLot : InpScalpLot;
      double base   = famLot * LotScale();
      double loss1  = (hd - against) * vpp;                             // a leg's loss per lot if price goes on to the hedge
      double fund   = Pool() + MathMax(0.0, (k > 0) ? g_p[i].bMoney : g_p[i].money);
      double pay    = (loss1 > 0.0) ? fund / loss1 : base;
      double lot    = MathMin(base, pay);
      bool   x2     = false;
      string why    = (pay < base) ? StringFormat("pool-paid %.2f", pay) : "1X";
      if(InpStrongDcaMult > 1.0 && strong[k] && g_ks * d > -KAL_DIR && g_vr <= VR_CALM && g_base > 0.0 && g_W > 0.0 && g_L2 > 0.0)
        {
         double f     = g_base - (1.0 - g_base) / (g_W / g_L2);
         int    allow = (T < 0.4) ? 0 : ((T < 0.7) ? 1 : ((T < 0.85) ? 2 : 3));
         int    used  = (int)GGet(GK("X2", tk), 0.0);
         double l2    = base * InpStrongDcaMult;
         if(f > 0.0 && used < allow && l2 <= pay) { lot = l2; x2 = true; why = StringFormat("2X (T %.2f, %d/%d)", T, used + 1, allow); }
        }
      lot = MathMax(lot, LotFloor(famLot));
      if(!ClaimCandle(XDca())) return false;
      g_newPar = tk;
      g_newFam = fam;
      g_new2X  = x2;
      bool ok = SendSplit(d, lot, "SSMD" + IntegerToString((long)tk), false);
      g_newPar = 0;
      g_newFam = 0;
      g_new2X  = false;
      if(!ok) return false;
      GSet(GK("DN", tk), (double)(dn + 1));
      GSet(GK("DT", tk), (double)TimeCurrent());
      if(x2) GSet(GK("X2", tk), GGet(GK("X2", tk), 0.0) + 1.0);
      g_last = StringFormat("DCA leg %d %s %.2f (%s) on %s #%I64u | %.1f%% of hedge distance%s", k + 1, (d > 0 ? "BUY" : "SELL"), FloorLot(lot), why,
                            (fam == 2 ? "swing" : "scalp"), tk, against / hd * 100.0, (strong[k] ? ", strong zone" : ""));
      Print(g_last);
      return true;
     }
   return false;
  }

// PULLBACK HARVEST: a winning swing whose impulse is >= 1.5 x ATR(H1) and that pulls back 50 .. 78.6% of it with an
// M5 turn (trend still with it) adds one scalp-family leg, booked at the impulse extreme (GV TG). One open per
// swing; the next one needs a new extreme (GV PH); one per M1 candle.
bool Pullbacks(void)
  {
   if(g_halted || g_userPause || g_atrH1 <= 0.0 || TimeCurrent() < g_pauseUntil || FridayWindow(TimeCurrent()) || GroupClosing() || DdrBusy())
      return false;
   string nw = "";
   if(NewsPhase(nw) > 0) return false;
   datetime m1 = iTime(_Symbol, PERIOD_M1, 0);
   if(m1 == 0 || m1 == g_lastPbM1) return false;
   double bid = Bid(), ask = Ask();
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].fam != 2 || g_p[i].lt != 0 || g_p[i].hIdx >= 0 || g_p[i].anch) continue;
      if(g_p[i].money <= 0.0 || g_p[i].dist <= 0.0) continue;
      int   d  = g_p[i].dir;
      ulong tk = g_p[i].tk;
      if(!TrendWith(2, d)) continue;
      bool has = false;
      for(int j = 0; j < g_n && !has; j++)
         if(g_p[j].kind == 1 && g_p[j].lt == 2 && (ulong)GGet(GK("PB", g_p[j].tk), 0.0) == tk) has = true;
      if(has) continue;
      int sh = iBarShift(_Symbol, PERIOD_M5, (datetime)(g_p[i].tmsc / 1000));
      if(sh < 3) continue;
      int    xi  = (d > 0) ? iHighest(_Symbol, PERIOD_M5, MODE_HIGH, sh + 1, 0) : iLowest(_Symbol, PERIOD_M5, MODE_LOW, sh + 1, 0);
      if(xi < 0) continue;
      double ext = (d > 0) ? iHigh(_Symbol, PERIOD_M5, xi) : iLow(_Symbol, PERIOD_M5, xi);
      double imp = d * (ext - g_p[i].open);
      if(ext <= 0.0 || imp < 1.5 * g_atrH1) continue;
      double ph = GGet(GK("PH", tk), 0.0);
      if(ph > 0.0 && d * (ext - ph) <= 0.0) continue;                     // this impulse was harvested already
      double px = (d > 0) ? bid : ask;
      double rt = d * (ext - px) / imp;
      if(rt < 0.5 || rt > 0.786) continue;
      if(!M5Turn(d)) continue;
      double lot = MathMax(InpScalpLot * LotScale(), LotFloor(InpScalpLot));
      g_newPB  = tk;
      g_newTG  = ext;
      g_newFam = 1;
      g_newHD  = HedgeLive(d);
      bool ok = SendSplit(d, lot, "SSMP" + IntegerToString((long)tk), false);
      g_newPB  = 0;
      g_newTG  = 0.0;
      g_newFam = 0;
      g_newHD  = 0.0;
      g_lastPbM1 = m1;
      if(!ok) return false;
      GSet(GK("PH", tk), ext);
      MarkCandle(XEnt(d));
      g_last = StringFormat("PULLBACK leg %s %.2f on swing #%I64u (%.0f%% retrace of %.1f ATR(H1)), target %s", (d > 0 ? "BUY" : "SELL"),
                            FloorLot(lot), tk, rt * 100.0, imp / g_atrH1, DoubleToString(ext, _Digits));
      Print(g_last);
      return true;
     }
   return false;
  }

// Winning single trades of a family are booked; a basket in net profit is closed as one (BasketExit).
bool BookWinners(const string why, const int fam)
  {
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].fam != fam || g_p[i].hIdx >= 0 || Cooling(g_p[i].tk)) continue;
      if(g_p[i].nLeg > 0 && !g_p[i].bHedged)
        {
         if(g_p[i].bMoney > 0.0 && !GlobalVariableCheck(GK("BX", g_p[i].tk)))
           {
            GSet(GK("BX", g_p[i].tk), 1.0);
            SetBusy(BUSY_BX_SEC);
            g_last = StringFormat("%s: basket #%I64u %+.2f closing", why, g_p[i].tk, g_p[i].bMoney);
            return true;
           }
         continue;
        }
      if(g_p[i].par >= 0 && !g_p[g_p[i].par].bHedged) continue;          // basket leg: closed with its basket
      if(g_p[i].money > 0.0 && g_p[i].dist > 0.0) return BookScalp(i, why);
     }
   return false;
  }

// A high-impact news is due: winning scalps are booked before it (swings ride through it).
bool NewsBook(void)
  {
   string nw = "";
   if(NewsPhase(nw) != 1) return false;
   return BookWinners("news ahead", 1);
  }

// Friday evening (weekend-closed symbols): winning scalps are booked; a winning swing gets a locked trail (half of
// its best open profit, GV FL) and is booked if price comes back to it; losing swings were hedged (Hedges).
// Outside the window the Friday marks are cleared.
bool FridayBook(void)
  {
   if(!FridayWindow(TimeCurrent()))
     {
      for(int i = 0; i < g_n; i++)
        {
         if(g_p[i].kind != 1) continue;
         if(GlobalVariableCheck(GK("FL", g_p[i].tk))) GlobalVariableDel(GK("FL", g_p[i].tk));
         if(GlobalVariableCheck(GK("FH", g_p[i].tk))) GlobalVariableDel(GK("FH", g_p[i].tk));
        }
      return false;
     }
   if(BookWinners("weekend close", 1)) return true;
   double bid = Bid(), ask = Ask();
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 || g_p[i].fam != 2 || g_p[i].hIdx >= 0 || Cooling(g_p[i].tk)) continue;
      if(g_p[i].par >= 0 && !g_p[g_p[i].par].bHedged) continue;
      bool   bsk = (g_p[i].nLeg > 0 && !g_p[i].bHedged);
      int    d   = g_p[i].dir;
      double ref = bsk ? g_p[i].bPx : g_p[i].open;
      double m   = bsk ? g_p[i].bMoney : g_p[i].money;
      double ds  = (d > 0) ? bid - ref : ref - ask;
      string k   = GK("FL", g_p[i].tk);
      if(m > 0.0 && ds > 0.0)
        {
         double nl = ref + d * 0.5 * ds;
         if(!GlobalVariableCheck(k) || d * (nl - GlobalVariableGet(k)) > 0.0) GSet(k, nl);
        }
      if(!GlobalVariableCheck(k)) continue;
      double fl = GlobalVariableGet(k), px = (d > 0) ? bid : ask;
      if(d * (px - fl) > 0.0) continue;
      if(bsk)
        {
         if(GlobalVariableCheck(GK("BX", g_p[i].tk))) continue;
         GSet(GK("BX", g_p[i].tk), 1.0);
         SetBusy(BUSY_BX_SEC);
         g_last = StringFormat("Friday lock hit: swing basket #%I64u closing", g_p[i].tk);
         return true;
        }
      return Book(i, "Friday lock hit (swing)");
     }
   return false;
  }

// Panel commands: 1 = close every winning trade (this EA + manual), 2 = close all of them. A closed hedge anchors its
// trade. Runs until done (2 minutes max).
bool RunCmd(void)
  {
   if(g_cmd == 0) return false;
   if(TimeGMT() > g_cmdUntil) { g_last = "panel command stopped (2 min)"; g_cmd = 0; return false; }
   SetBusy(10);
   bool left = false;
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind != 1 && g_p[i].kind != 2) continue;
      if(g_cmd == 1 && g_p[i].money <= 0.0) continue;
      if(Cooling(g_p[i].tk)) { left = true; continue; }
      if(Book(i, (g_cmd == 1) ? "panel CLOSE PROFIT" : "panel CLOSE ALL")) return true;
      left = true;
     }
   if(!left)
     {
      g_last = (g_cmd == 1) ? "CLOSE PROFIT done" : "CLOSE ALL done";
      Print(g_last);
      g_cmd = 0;
     }
   return false;
  }

// One action per tick, then everything is read again.
bool Manage(void)
  {
   if(RunCmd())          return true;      // panel command first
   if(g_halted)          return false;
   if(Hedges())          return true;      // protection first: maths hedge (+ Friday swing locks)
   if(LockEven())        return true;
   if(BookGroup())       return true;      // scalp group profit
   if(PayDown())         return true;      // pool -> oldest anchored loser
   if(BasketExit())      return true;      // DCA basket trails as one
   if(GroupExit())       return true;      // trade + hedge
   if(HedgeTrails())     return true;
   if(SwingPartials())   return true;
   if(PullbackTargets()) return true;
   if(LifoExit())        return true;
   if(EmaExits())        return true;
   if(Trails())          return true;
   if(AutoDCA())         return true;
   if(Pullbacks())       return true;
   if(NewsBook())        return true;
   if(FridayBook())      return true;
   return false;
  }

// Max DD: this EA's own trades are closed (manual trades and the hedges of manual trades stay), then it stops.
void MaxDDCheck(void)
  {
   if(!g_halted && InpMaxDD > 0.0 && DDPct() >= InpMaxDD)
     {
      g_halted  = true;
      g_ddClose = true;
      string m = StringFormat("%s MAX DD %.2f%% >= %.2f%%: closing this EA's trades (manual trades stay), EA stopped until reloaded.",
                              _Symbol, DDPct(), InpMaxDD);
      Print(m);
      TgSend(m);
      Push(m);
      g_last = "Max DD hit - stopped";
     }
   if(!g_ddClose) return;
   int sent = 0;
   bool left = false;
   for(int i = 0; i < g_n && sent < 10; i++)
     {
      bool mine = (g_p[i].kind == 1 && !g_p[i].man);
      if(g_p[i].kind == 2)
        {
         int o = ParentIdx(i);
         mine = (o < 0 || !g_p[o].man);
        }
      if(!mine) continue;
      if(Cooling(g_p[i].tk)) { left = true; continue; }
      if(CloseTk(g_p[i].tk, g_p[i].vol, "Max DD"))
        {
         LogAct("close", g_p[i].tk, g_p[i].dir, g_doneVol, "Max DD");
         if(g_doneVol >= g_p[i].vol - VStep() * 0.5) DelGV(g_p[i].tk); else left = true;   // partial fill: rest next tick
        }
      else left = true;
      sent++;
     }
   if(!left && sent == 0) g_ddClose = false;
  }
//+------------------------------------------------------------------+
//| Telegram, phone push, action log                                 |
//+------------------------------------------------------------------+
string   g_tgTok  = "";                  // Telegram token / chat ID (trimmed)
string   g_tgCh   = "";
int      g_tgFail = 0;                   // failed sends in a row (back-off)
string   g_pushQ[];                      // phone push queue
bool     g_dup    = false;               // another chart already runs this EA on this symbol: this one stands by
bool     g_claimWait = false;            // this chart just claimed the symbol: active from the next check (5 s)
double   g_inst   = 0;                   // this chart's key in the shared heartbeat

// Removes the first message of a queue.
void QPop(string &q[])
  {
   int n = ArraySize(q);
   if(n <= 0) return;
   for(int i = 1; i < n; i++) q[i - 1] = q[i];
   ArrayResize(q, n - 1);
  }

// Queues a Telegram message (sent from the timer). Blank token / chat = off. Not in the Strategy Tester.
void TgSend(const string txt)
  {
   if(g_tgTok == "" || g_tgCh == "" || g_tgOff || MQLInfoInteger(MQL_TESTER)) return;
   int n = ArraySize(g_tgQ);
   if(n >= 30) return;                                        // queue full: no message storm
   ArrayResize(g_tgQ, n + 1);
   g_tgQ[n] = StringSubstr(txt, 0, 3500);
  }

// URL encoding (UTF-8) for a form body.
string UrlEnc(const string s)
  {
   uchar  b[];
   int    n = StringToCharArray(s, b, 0, WHOLE_ARRAY, CP_UTF8);
   string o = "";
   for(int i = 0; i < n; i++)
     {
      uchar c = b[i];
      if(c == 0) break;
      bool keep = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.' || c == '~';
      if(keep)          o += CharToString(c);
      else if(c == ' ') o += "+";
      else              o += StringFormat("%%%02X", (int)c);
     }
   return o;
  }

// One queued Telegram message per call, at most one every 3 s (longer after failures). WebRequest needs
// https://api.telegram.org in Tools > Options > Expert Advisors > "Allow WebRequest for listed URL".
void TgPump(void)
  {
   if(ArraySize(g_tgQ) == 0 || g_tgOff) return;
   uint now  = GetTickCount();
   uint wait = (uint)MathMin(120000.0, 3000.0 * MathPow(2.0, (double)g_tgFail));
   if(g_tgLast != 0 && now - g_tgLast < wait) return;
   g_tgLast = now;
   uchar u[];
   int   n = StringToCharArray("chat_id=" + UrlEnc(g_tgCh) + "&text=" + UrlEnc(g_tgQ[0]), u, 0, WHOLE_ARRAY, CP_UTF8);
   if(n > 0 && u[n - 1] == 0) n--;                            // without the terminating zero
   char data[], res[];
   ArrayResize(data, MathMax(n, 0));
   for(int i = 0; i < n; i++) data[i] = (char)u[i];
   string rh = "";
   ResetLastError();
   int code = WebRequest("POST", "https://api.telegram.org/bot" + g_tgTok + "/sendMessage",
                         "Content-Type: application/x-www-form-urlencoded\r\n", 3000, data, res, rh);
   if(code == -1)
     {
      int err = GetLastError();
      if(err == 4014)
        {
         g_tgOff = true;
         ArrayResize(g_tgQ, 0);
         Print("Telegram OFF: add https://api.telegram.org in Tools > Options > Expert Advisors > 'Allow WebRequest for listed URL', then reload the EA.");
         return;
        }
      g_tgFail++;
      PrintFormat("Telegram not reached (error %d) - tried again later.", err);
      if(g_tgFail >= 6) { QPop(g_tgQ); g_tgFail = 0; }        // no endless retry of one message
      return;
     }
   g_tgFail = 0;
   if(code != 200)
     {
      int   m = ArraySize(res);
      uchar r[];
      ArrayResize(r, m);
      for(int i = 0; i < m; i++) r[i] = (uchar)res[i];
      PrintFormat("Telegram answered HTTP %d: %s", code, StringSubstr(CharArrayToString(r, 0, WHOLE_ARRAY, CP_UTF8), 0, 200));
      if(code == 429) { g_tgFail = 3; return; }               // too many requests: wait, the message stays queued
      if(code == 400 || code == 401 || code == 403 || code == 404)
        {
         g_tgOff = true;
         ArrayResize(g_tgQ, 0);
         Print("Telegram OFF: check the bot token and the chat ID (send /start to your bot once), then reload the EA.");
         return;
        }
     }
   QPop(g_tgQ);
  }

// Phone push (MetaQuotes ID in Tools > Options > Notifications): queued, one every 7 s (terminal limit). Not in the tester.
void Push(const string txt)
  {
   if(MQLInfoInteger(MQL_TESTER)) return;
   int n = ArraySize(g_pushQ);
   if(n >= 10) return;
   ArrayResize(g_pushQ, n + 1);
   g_pushQ[n] = StringSubstr(txt, 0, 255);
  }

void PushPump(void)
  {
   if(ArraySize(g_pushQ) == 0) return;
   datetime now = TimeGMT();
   if(now - g_pushLast < 7) return;
   g_pushLast = now;
   string m = g_pushQ[0];
   QPop(g_pushQ);
   if(!TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED) || !TerminalInfoInteger(TERMINAL_MQID)) return;   // push not set up
   ResetLastError();
   if(!SendNotification(m)) PrintFormat("Push not sent (error %d)", GetLastError());
  }

// Action log: one CSV per symbol and day in MQL5\Files\SSM_logs (time; action; ticket; side; lots; bid; ask; why;
// pool; DD %). Not in the non-visual Strategy Tester.
void LogAct(const string act, const ulong tk, const int dir, const double vol, const string why)
  {
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;
   datetime now = TimeCurrent();
   long     day = DayNum(now);
   if(g_logH == INVALID_HANDLE || day != g_logDay)
     {
      if(g_logH != INVALID_HANDLE) { FileClose(g_logH); g_logH = INVALID_HANDLE; }
      string d = TimeToString(now, TIME_DATE);
      StringReplace(d, ".", "");
      FolderCreate("SSM_logs");
      g_logH = FileOpen("SSM_logs\\" + SymSafe() + "_" + d + ".csv", FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
      if(g_logH == INVALID_HANDLE) return;
      g_logDay = day;
      FileSeek(g_logH, 0, SEEK_END);
      if(FileTell(g_logH) == 0) FileWriteString(g_logH, "time;action;ticket;side;lots;bid;ask;why;pool;dd%\r\n");
     }
   string w = why;
   StringReplace(w, ";", ",");
   FileWriteString(g_logH, StringFormat("%s;%s;%I64u;%s;%.2f;%s;%s;%s;%.2f;%.2f\r\n", TimeToString(now, TIME_DATE | TIME_SECONDS), act, tk,
                                        (dir > 0 ? "BUY" : (dir < 0 ? "SELL" : "-")), vol, DoubleToString(Bid(), _Digits),
                                        DoubleToString(Ask(), _Digits), w, Pool(), DDPct()));
   FileFlush(g_logH);
  }

//+------------------------------------------------------------------+
//| Coordination: heartbeats, duplicate chart                        |
//+------------------------------------------------------------------+
// This chart's key (fits a terminal global variable exactly).
double ChartKey(void) { return (double)(ChartID() % 2147483647) + 1.0; }

// Every 5 s: this EA's heartbeat for DDRecoveryScalperEA. Another chart already running this EA on this symbol (fresh
// heartbeat, other key) -> this one stands by and takes over by itself when that one stops (atomic claim).
// A claim becomes active only at the next check, when the key is still this chart's: two charts starting at the
// same moment (terminal start) can both claim, but only the last claim stays - never two active charts.
// DDRecovery's heartbeat older than 30 s -> red panel line + push + Telegram (once per change, not in the first minute).
void Coord(void)
  {
   uint now = GetTickCount();
   if(g_hbLast != 0 && now - g_hbLast < (uint)(HB_SEC * 1000)) return;
   g_hbLast = now;
   if(MQLInfoInteger(MQL_TESTER)) { g_dup = false; g_ddrAlive = false; return; }
   double tl = (double)TimeGMT();
   string hk = XHb("SSM"), ck = hk + "_CH";
   if(!GlobalVariableCheck(ck)) GlobalVariableSet(ck, 0.0);
   double oth = GlobalVariableGet(ck);
   bool   dup, claim = false;
   if(oth == g_inst)                                          dup = false;
   else if(oth != 0.0 && tl - GGet(hk, 0.0) <= HB_STALE)      dup = true;              // the other chart is alive
   else                                                                                 // free: claim it
     {
      claim = GlobalVariableSetOnCondition(ck, g_inst, oth);
      if(claim) GSet(hk, tl);                                 // claimed: others wait; active from the next check
      dup = true;
     }
   if(dup != g_dup && !claim)
     {
      string m = dup ? StringFormat("%s: another chart already runs ScalpSwingMasterEA on this symbol - this chart stands by (does nothing).", _Symbol)
                     : StringFormat("%s: ScalpSwingMasterEA on this chart is active.", _Symbol);
      Print(m);
     }
   g_dup       = dup;
   g_claimWait = claim;
   if(g_dup) return;
   GSet(hk, tl);
   //--- DDRecovery on this symbol
   double dhb = GGet(XHb("DDR"), 0.0);
   g_ddrAlive = (dhb > 0.0 && tl - dhb <= HB_STALE);
   if(g_ddrAlive)
     {
      if(g_ddrWarned)
        {
         g_ddrWarned = false;
         string m = _Symbol + ": DDRecoveryScalperEA is running again (heartbeat back).";
         Print(m);
         TgSend(m);
        }
      return;
     }
   if(g_ddrWarned || TimeGMT() - g_ddrSince < 60) return;
   g_ddrWarned = true;
   string m = StringFormat("%s: DDRecoveryScalperEA NOT running here (no heartbeat: not loaded, Max DD stop or its Algo Trading off) - "
                           "survival shield + pay-down OFF. Open / check DDRecoveryScalperEA v1.05 on a 2nd %s chart.", _Symbol, _Symbol);
   Print(m);
   TgSend(m);
   Push(m);
  }

// SMCTrendHedgeEA (the EA this one replaces) still runs -> its trades wait untouched. Checked every 5 s:
//   input -1 = takeover off; a chart of this terminal runs it on this symbol; it opened / closed one of its trades in
//   the last 30 min (another terminal / VPS); the first minute after start (the other charts are still loading).
//   Strategy Tester: nothing of it can run there -> never waits.
void SmcScan(void)
  {
   int    k   = 0, mins = 0;
   string why = "";
   if(InpSmcMagic < 0) { k = 1; why = "takeover OFF (input)"; }
   else if(!MQLInfoInteger(MQL_TESTER))
     {
      uint t = GetTickCount();
      if(g_smcWhyK >= 0 && t - g_smcScanT < (uint)SMC_SCAN_MS) return;
      g_smcScanT = t;
      long id = ChartFirst();
      for(int c = 0; id >= 0 && c < 1000; c++)
        {
         if(ChartSymbol(id) == _Symbol && StringFind(ChartGetString(id, CHART_EXPERT_NAME), "SMCTrendHedge") >= 0)
           {
            k   = 2;
            why = "SMCTrendHedgeEA on a " + _Symbol + " chart: remove it";
            break;
           }
         id = ChartNext(id);
        }
      if(k == 0)
        {
         datetime tn = TimeCurrent();
         if(tn > 0 && HistorySelect(tn - SMC_QUIET, tn + 60))
           {
            for(int d = HistoryDealsTotal() - 1; d >= 0; d--)
              {
               ulong dl = HistoryDealGetTicket(d);
               if(dl == 0 || HistoryDealGetString(dl, DEAL_SYMBOL) != _Symbol) continue;
               if(!SmcMagic(HistoryDealGetInteger(dl, DEAL_MAGIC)) || HistoryDealGetInteger(dl, DEAL_REASON) != DEAL_REASON_EXPERT) continue;
               long ago = (long)(tn - (datetime)HistoryDealGetInteger(dl, DEAL_TIME));
               k    = 3;
               mins = (int)((ago > 0) ? ago / 60 : 0);
               why  = StringFormat("its last trade %d min ago: waits 30 min quiet", mins);
               break;
              }
           }
        }
      if(k == 0 && TimeGMT() - g_smcT0 < SMC_START) { k = 4; why = "start check (1 min)"; }
     }
   g_smcHold = (k != 0);
   g_smcWhyK = k;
   g_smcWhy  = why;
   //--- announced once per state while it has trades open (counts: the last position read)
   if(k == g_smcSaid || k == 4 || g_smcN + g_smcWaitN == 0) return;
   g_smcSaid = k;
   string m = "";
   if(k == 0)      m = StringFormat("%s: SMCTrendHedgeEA runs nowhere now - ScalpSwingMasterEA manages its open trades like manual "
                                    "trades (hedge, trail, DCA, pool); its hedges stay with their trades.", _Symbol);
   else if(k == 1) m = StringFormat("%s: SMCTrendHedgeEA takeover is OFF (input) - its trades are left alone.", _Symbol);
   else if(k == 2) m = StringFormat("%s: SMCTrendHedgeEA runs on a %s chart - its trades (and this EA's hedges / DCA legs of them) are "
                                    "left alone. Remove it (keep its trades open): ScalpSwingMasterEA then takes them over.", _Symbol, _Symbol);
   else            m = StringFormat("%s: SMCTrendHedgeEA traded here %d min ago - its trades wait until it has been quiet for 30 min "
                                    "(if it still runs on a VPS / another terminal, stop it there too: two EAs on the same trades fight).", _Symbol, mins);
   Print(m);
   if(GGet(GS("SMCK"), -1.0) != (double)k) TgSend(m);       // Telegram only when it changed (not on every restart)
   GSet(GS("SMCK"), (double)k);
  }

//+------------------------------------------------------------------+
//| Panel + buttons                                                  |
//+------------------------------------------------------------------+
bool CanDraw(void) { return (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE)); }

string ModeName(void) { return (InpMode == SSM_SCALP) ? "scalp only" : ((InpMode == SSM_SWING) ? "swing only" : "scalp + swing"); }

void Btn(const string id, const int x, const int y, const int w)
  {
   string nm = OBJ + id;
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, 24);
   ObjectSetString(0, nm, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, nm, OBJPROP_BORDER_COLOR, clrDimGray);
   ObjectSetInteger(0, nm, OBJPROP_STATE, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, nm, OBJPROP_ZORDER, 10);
  }

void BtnSet(const string id, const string txt, const color bg)
  {
   string nm = OBJ + id;
   if(ObjectFind(0, nm) < 0) return;
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
  }

void ButtonsText(void)
  {
   if(!CanDraw()) return;
   bool a1 = (g_armBtn == OBJ + "B_CLP"), a2 = (g_armBtn == OBJ + "B_CLA");
   BtnSet("B_PAUSE", g_userPause ? "RESUME (paused)" : "PAUSE new trades", g_userPause ? clrFireBrick : clrDarkSlateGray);
   BtnSet("B_CLP", a1 ? "CLICK AGAIN: CLOSE PROFIT" : "CLOSE PROFIT", a1 ? clrDarkOrange : clrDarkGreen);
   BtnSet("B_CLA", a2 ? "CLICK AGAIN: CLOSE ALL" : "CLOSE ALL", a2 ? clrDarkOrange : clrMaroon);
  }

void CreatePanel(void)
  {
   if(!CanDraw()) return;
   string bg = OBJ + "BG";
   if(ObjectFind(0, bg) < 0) ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, 8);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, 22);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 900);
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
   int by = 22 + 17 * PANEL_LINES + 12 + 6;                    // buttons under the panel
   Btn("B_PAUSE", 8, by, 150);
   Btn("B_CLP", 166, by, 190);
   Btn("B_CLA", 364, by, 190);
   ButtonsText();
  }

void PL(const int i, const string txt, const color clr)
  {
   string nm = OBJ + IntegerToString(i);
   ObjectSetString(0, nm, OBJPROP_TEXT, (txt == "") ? " " : txt);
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
      return StringFormat("AI       : learning (scalp setups) - replay %d%%", (tot > 0) ? MathMax(0, done) * 100 / tot : 0) + old;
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

void UpdatePanel(const bool force = false)
  {
   if(!CanDraw()) return;
   static uint     last = 0;
   static string   bMsg = "";
   static datetime bT   = 0;
   uint now = GetTickCount();
   if(!force && now - last < 500) return;
   last = now;
   if(g_dup)
     {
      PL(0, StringFormat("SCALP SWING MASTER v1.02  [%s]  %s", g_symTag, _Symbol), clrGold);
      if(g_claimWait)
        {
         PL(1, "STARTING : checking that no other chart runs ScalpSwingMasterEA on this symbol (5 s) ...", clrSilver);
         PL(2, " ", clrSilver);
        }
      else
        {
         PL(1, "STANDBY  : another chart already runs ScalpSwingMasterEA on this symbol - this chart does nothing.", clrTomato);
         PL(2, "           Remove one of them. This one takes over by itself when the other one stops.", clrTomato);
        }
      for(int i = 3; i < PANEL_LINES; i++) PL(i, " ", clrSilver);
      ChartRedraw(0);
      return;
     }
   //--- a broker message older than 10 minutes is cleared
   if(g_brokerMsg != bMsg) { bMsg = g_brokerMsg; bT = TimeGMT(); }
   else if(bMsg != "" && TimeGMT() - bT > 600) { g_brokerMsg = ""; bMsg = ""; }
   //--- trades by family (manual trades are counted in their family too)
   int    nS = 0, nSb = 0, nSlg = 0, nSh = 0, nW = 0, nWb = 0, nWlg = 0, nWh = 0, nPb = 0, nM = 0;
   double vS = 0.0, mS = 0.0, vW = 0.0, mW = 0.0, vM = 0.0, mM = 0.0;
   for(int i = 0; i < g_n; i++)
     {
      if(g_p[i].kind == 2)
        {
         if(g_p[i].fam == 2) { nWh++; mW += g_p[i].money; } else { nSh++; mS += g_p[i].money; }
         continue;
        }
      if(g_p[i].kind != 1) continue;
      if(g_p[i].man) { nM++; vM += g_p[i].vol; mM += g_p[i].money; }
      if(g_p[i].lt == 2) { nPb++; vW += g_p[i].vol; mW += g_p[i].money; continue; }   // pullback legs: with their swing
      if(g_p[i].fam == 2)
        {
         if(g_p[i].lt == 0) nW++;
         vW += g_p[i].vol;
         mW += g_p[i].money;
         if(g_p[i].nLeg > 0) { nWb++; nWlg += g_p[i].nLeg; }
        }
      else
        {
         if(g_p[i].lt == 0) nS++;
         vS += g_p[i].vol;
         mS += g_p[i].money;
         if(g_p[i].nLeg > 0) { nSb++; nSlg += g_p[i].nLeg; }
        }
     }
   //--- nearest zones above / below
   double px = Bid(), up = DBL_MAX, dn = -DBL_MAX;
   string upN = "-", dnN = "-";
   for(int i = 0; i < g_Z.n; i++)
     {
      if(g_Z.p[i] > px && g_Z.p[i] < up) { up = g_Z.p[i]; upN = g_Z.nm[i]; }
      if(g_Z.p[i] < px && g_Z.p[i] > dn) { dn = g_Z.p[i]; dnN = g_Z.nm[i]; }
     }
   //--- trends
   string tr = "NO TREND";
   if(g_tDir != 0)
     {
      tr  = (g_tDir > 0) ? "BUY " : "SELL ";
      tr += (g_tLvl == 2) ? "STRONG" : "NORMAL";
     }
   int trD = g_tDir;                                           // v1.02: a fakeout re-entry runs while the M5 EMAs lag
   if(g_frDir != g_tDir && FrOn(g_frDir))
     {
      trD = g_frDir;
      tr  = StringFormat("FAKEOUT RE-ENTRY %s (%s taken back, %s, %d min left)", (g_frDir > 0 ? "BUY" : "SELL"), g_frNm,
                         (g_m5Dir == g_frDir ? "M5 EMAs with it, H1 close not" : (g_m5Dir == 0 ? "M5 EMAs mixed" : "M5 EMAs against")),
                         (int)((g_frUntil - TimeCurrent()) / 60) + 1);
     }
   string sw = "NO SWING TREND (H4 EMA21/50 + D1 EMA50 not together)";
   if(g_swDir != 0)
     {
      sw  = (g_swDir > 0) ? "BUY " : "SELL ";
      sw += (g_swLvl == 2) ? "STRONG" : "NORMAL";
      double sT = SwingScore(g_swDir);
      sw += StringFormat(" | score %.2f -> trail %s", sT, TrailName(sT, SwingAgainst(g_swDir)));
     }
   string htf = (g_htfDir != 0 && TimeCurrent() - g_htfT <= HTF_KEEP_SEC)
                ? StringFormat(" | strong %s close %s, RVOL %.1f", g_htfTf, (g_htfDir > 0 ? "UP" : "DOWN"), g_htfRv) : "";
   string va  = (g_vaAcc > 0) ? " | VA accepted above" : ((g_vaAcc < 0) ? " | VA accepted below" : "");
   string dp  = (g_dpoc > 0) ? " | dPOC up" : ((g_dpoc < 0) ? " | dPOC down" : "");
   int    pauseMin = (TimeCurrent() < g_pauseUntil) ? (int)((g_pauseUntil - TimeCurrent()) / 60) + 1 : 0;
   string cur = AccountInfoString(ACCOUNT_CURRENCY);
   //--- maths
   string hs = (g_hurst > 0.0) ? StringFormat("%.2f %s", g_hurst, (g_hurst >= HURST_HI ? "trending" : (g_hurst <= HURST_LO ? "mean-rev" : "random"))) : "-";
   string ks = StringFormat("%+.2f %s", g_ks, (g_ks >= KAL_DIR ? "up" : (g_ks <= -KAL_DIR ? "down" : "flat")));
   string rv = (g_revDir != 0 && TimeCurrent() < g_revUntil) ? (g_revDir > 0 ? " | reversal UP seen" : " | reversal DOWN seen") : "";
   double a4 = A4();
   string gaS = g_gp.ok ? StringFormat("GARCH a %.2f b %.2f", g_gp.a, g_gp.b) : "GARCH fitting ...";
   string sgS = (g_sgH > 0.0 && g_atr5 > 0.0) ? StringFormat("sigma 30m %.2f ATR5", g_sgH / g_atr5) : "sigma 30m -";
   string sdS = (g_sgD > 0.0 && a4 > 0.0) ? StringFormat("1d %.2f ATR4", g_sgD / a4) : "1d -";
   string hdS = (g_atr5 > 0.0) ? StringFormat("hedge scalp B %.1f / S %.1f ATR5", HedgeLive(1) / g_atr5, HedgeLive(-1) / g_atr5) : "hedge scalp -";
   string hwS = (a4 > 0.0) ? StringFormat("swing B %.1f / S %.1f ATR4", FamHD(2, 1) / a4, FamHD(2, -1) / a4) : "swing -";
   //--- DDRecovery
   string ddr;
   color  ddrC;
   if(MQLInfoInteger(MQL_TESTER))            { ddr = "DDR      : not checked in the Strategy Tester"; ddrC = clrSilver; }
   else if(g_ddrAlive)                       { ddr = StringFormat("DDR      : ON | its trades %d, shield %.2f lots", g_ddrN, g_ddrShieldV); ddrC = clrLimeGreen; }
   else if(TimeGMT() - g_ddrSince < 60)      { ddr = "DDR      : checking DDRecoveryScalperEA heartbeat ..."; ddrC = clrSilver; }
   else { ddr = "DDR      : OFF (no heartbeat: not loaded / Max DD stop / its Algo Trading off) - shield + pay-down NOT running!"; ddrC = clrTomato; }
   if(g_otherN > 0) ddr += StringFormat(" | other EAs: %d trades (never touched)", g_otherN);
   if(g_hedgeWait != "") { ddr += " | " + g_hedgeWait; if(ddrC != clrTomato) ddrC = clrOrange; }
   //--- live results and the best setup
   double lw = GGet(GS("LW"), 0.0), lh = GGet(GS("LH"), 0.0);
   string best = "-";
   double br   = -1.0;
   for(int t = 0; t < NT; t++)
      if(g_tagN[t] >= TAG_MIN_N && g_tagR[t] > br) { br = g_tagR[t]; best = StringFormat("%s %.0f%% (n %d)", TGN[t], br * 100.0, g_tagN[t]); }
   string hpS = (g_hpN >= TAG_MIN_N) ? StringFormat("%.0f%% (n %d)", g_hpR * 100.0, g_hpN) : "n/a";
   string kel = (g_W > 0.0 && g_L2 > 0.0) ? StringFormat("Kelly    : W %.2f / L %.2f ATR (b %.2f) | last f %.2f -> lot x%.2f", g_W, g_L2, g_W / g_L2, g_lastF, g_lastM)
                                          : StringFormat("Kelly    : learning ... (1X until then) | last lot x%.2f", g_lastM);
   string nwTxt = "";
   int    nwPh  = NewsPhase(nwTxt);
   //--- day / risk
   double dsb = GGet(GS("DSB"), 0.0), dnet = GGet(GS("DNET"), 0.0);
   string dt  = (InpDayTarget > 0.0 && dsb > 0.0) ? StringFormat(" | day target %.1f%%: %+.2f / %.2f%s", InpDayTarget, dnet, InpDayTarget / 100.0 * dsb,
                                                                 (g_dayHit ? " HIT (lot x0.5)" : "")) : " | day target OFF";
   //--- status
   string stt = g_state;
   if(FridayWindow(TimeCurrent())) stt = StringFormat("FRIDAY %d:00+: no new trades, scalp winners booked, swing winners locked, losing swings hedged", FRI_HOUR);
   if(nwPh > 0)       stt = "NEWS PAUSE: " + nwTxt + " (no new trades / DCA)";
   if(pauseMin > 0)   stt = StringFormat("spike pause (max %d min, ends early when calm)", pauseMin);
   if(g_userPause)    stt = "PAUSED from the panel: no new trades / DCA (hedges + exits keep running)";
   if(g_cmd != 0)     stt = (g_cmd == 1) ? "panel CLOSE PROFIT running ..." : "panel CLOSE ALL running ...";
   if(g_algoOff)      stt = "NOTHING SENT: " + g_tradeWhy;
   if(g_halted)       stt = g_ddClose ? "HALTED (Max DD) - closing this EA's trades" : "HALTED (Max DD) - reload the EA to start again";
   color sttC = (g_algoOff || g_halted) ? clrTomato : ((nwPh > 0 || g_userPause || pauseMin > 0 || g_cmd != 0) ? clrOrange : clrSilver);
   //--- broker
   double lim = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
   string bk  = (g_brokerMsg != "") ? g_brokerMsg
                : StringFormat("ok | %s | lots %s..%s step %s%s | %s", EnumToString(FillOf(g_fillIdx)), DoubleToString(VMin(), LotDigits()),
                               DoubleToString(VMax(), LotDigits()), DoubleToString(VStep(), LotDigits()),
                               (lim > 0.0 ? " limit " + DoubleToString(lim, LotDigits()) : ""),
                               (g_sessKnown ? (InSession() ? "market open" : "market closed") : "sessions not listed"));

   PL(0,  StringFormat("SCALP SWING MASTER v1.02  [%s]  %s  | %s", g_symTag, _Symbol, ModeName()), clrGold);
   PL(1,  "Scalp    : " + tr + " | trail " + TrailMode(), (trD > 0) ? clrDodgerBlue : (trD < 0) ? clrOrange : clrSilver);
   PL(2,  "Swing    : " + sw + htf + va + dp, (g_swDir > 0) ? clrDodgerBlue : (g_swDir < 0) ? clrOrange : clrSilver);
   PL(3,  "Maths    : Kalman " + ks + " | Hurst " + hs + StringFormat(" | ER M5 %+.2f H1 %+.2f | H4 %s | RVOL H1 %.2f", g_er, g_erH1,
                                                                       (g_h4Dir > 0 ? "up" : (g_h4Dir < 0 ? "down" : "-")), g_rvH1) + rv, clrSilver);
   PL(4,  StringFormat("Risk     : %s | %s, %s | vol x%.2f | %s | %s", gaS, sgS, sdS, g_vr, hdS, hwS), clrSilver);
   PL(5,  StringFormat("Scalps   : %d open %.2f lots | DCA baskets %d (%d legs) | hedges %d | net %.2f %s", nS, vS, nSb, nSlg, nSh, mS, cur),
          mS >= 0.0 ? clrLimeGreen : clrTomato);
   PL(6,  StringFormat("Swings   : %d open %.2f lots | DCA baskets %d (%d legs) | pullback legs %d | hedges %d | net %.2f %s", nW, vW, nWb, nWlg, nPb, nWh, mW, cur),
          mW >= 0.0 ? clrLimeGreen : clrTomato);
   if(g_smcWaitN > 0)                                          // SMCTrendHedgeEA trades wait (it still runs / start)
      PL(7, StringFormat("Manual   : %d trades %.2f lots | SMC wait: %d (%.2f lots) - %s", nM, vM, g_smcWaitN, g_smcWaitV, g_smcWhy), clrOrange);
   else
      PL(7, StringFormat("Manual   : %d trades %.2f lots%s, managed like this EA's (never closed by Max DD) | net %.2f", nM, vM,
                         (g_smcN > 0 ? StringFormat(" (SMC %d)", g_smcN) : ""), mM),
             (nM == 0) ? clrSilver : (mM >= 0.0 ? clrLimeGreen : clrTomato));
   PL(8,  ddr, ddrC);
   PL(9,  StringFormat("Pool     : %.2f | today booked +%.2f, recovered %.2f, net %+.2f%s%s", Pool(), GGet(GS("DB"), 0.0), GGet(GS("DR"), 0.0), dnet, dt,
                       (GroupClosing() ? " | GROUP PROFIT CLOSE" : "")), clrLimeGreen);
   PL(10, StringFormat("DD       : %.2f%% | Max DD %s | lot scale x%.2f (compounding x%.2f, DD x%.2f%s)", DDPct(),
                       (InpMaxDD > 0.0 ? StringFormat("%.1f%%", InpMaxDD) : "OFF"), LotScale(), CompF(), DDScale(), (g_dayHit ? ", day target x0.5" : "")),
          g_halted ? clrTomato : clrWhiteSmoke);
   PL(11, "Status   : " + stt, sttC);
   PL(12, "Swing st : " + g_swState, clrSilver);
   PL(13, AiLine(), g_mOk ? clrAqua : clrSilver);
   PL(14, kel, clrSilver);
   PL(15, StringFormat("Live     : %.0f clean / %.0f hedged%s | best setup %s | 5X rule %s", lw, lh,
                       (lw + lh > 0.0 ? StringFormat(" (%.0f%%)", lw * 100.0 / (lw + lh)) : ""), best, hpS), clrSilver);
   PL(16, "Signal   : " + g_sig, clrSilver);
   PL(17, "Swing sig: " + g_swSig, clrSilver);
   PL(18, NewsLine(), (nwPh > 0) ? clrOrange : clrSilver);
   PL(19, (up < DBL_MAX)  ? StringFormat("Above    : %s %s (+%s)", upN, DoubleToString(up, _Digits), DoubleToString(up - px, _Digits)) : "Above    : -", clrSilver);
   PL(20, (dn > -DBL_MAX) ? StringFormat("Below    : %s %s (-%s)", dnN, DoubleToString(dn, _Digits), DoubleToString(px - dn, _Digits)) : "Below    : -", clrSilver);
   PL(21, "Last     : " + g_last, clrSilver);
   PL(22, "Broker   : " + bk, (g_brokerMsg != "") ? clrOrange : clrDimGray);
   PL(23, StringFormat("Lots     : scalp %.2f | swing %.2f | 5X x%.1f | 2X DCA x%.1f | DCA %d legs | magic %I64d | zones %d%s", InpScalpLot, InpSwingLot,
                       InpHighProbMult, InpStrongDcaMult, DCA_LEGS, g_magic, g_Z.n, (g_smt != "" ? " | SMT " + g_smt : "")), clrDimGray);
   ChartRedraw(0);
  }

// Panel buttons: PAUSE toggles at once; CLOSE PROFIT / CLOSE ALL need a second click within 5 s.
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK || StringFind(sparam, OBJ + "B_") != 0) return;
   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   if(g_dup) return;
   if(sparam == OBJ + "B_PAUSE")
     {
      g_userPause = !g_userPause;
      GSet(GS("PAUSE"), g_userPause ? 1.0 : 0.0);
      g_armBtn = "";
      g_last   = g_userPause ? "PAUSED from the panel: no new trades / DCA (hedges + exits keep running)" : "RESUMED from the panel";
      Print(_Symbol, ": ", g_last);
      ButtonsText();
      UpdatePanel(true);
      return;
     }
   if(sparam != OBJ + "B_CLP" && sparam != OBJ + "B_CLA") return;
   if(g_armBtn != sparam || TimeGMT() > g_armUntil)          // first click: arm
     {
      g_armBtn   = sparam;
      g_armUntil = TimeGMT() + 5;
      ButtonsText();
      ChartRedraw(0);
      return;
     }
   g_armBtn   = "";                                            // second click within 5 s: run
   g_cmd      = (sparam == OBJ + "B_CLP") ? 1 : 2;
   g_cmdUntil = TimeGMT() + 120;
   g_last     = (g_cmd == 1) ? "panel: CLOSE PROFIT (this EA + manual) running" : "panel: CLOSE ALL (this EA + manual) running";
   Print(_Symbol, ": ", g_last);
   ButtonsText();
   UpdatePanel(true);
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

void Rel(int &h) { if(h != INVALID_HANDLE) IndicatorRelease(h); h = INVALID_HANDLE; }

int OnInit(void)
  {
   if(InpScalpLot <= 0.0 || InpSwingLot <= 0.0 || InpHighProbMult < 1.0 || InpStrongDcaMult < 1.0 ||
      InpMaxDD < 0.0 || InpMaxDD >= 100.0 || InpDayTarget < 0.0)
     {
      Print("Invalid inputs: lots > 0, multipliers >= 1, Max DD 0..99 (0 = off), day target >= 0 (0 = off).");
      return INIT_PARAMETERS_INCORRECT;
     }
   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      Print("A HEDGING account is required (trades are hedged with opposite positions).");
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
   g_magic = AutoMagic();
   g_inst  = ChartKey();
   g_tgTok = InpTgToken;
   StringTrimLeft(g_tgTok);
   StringTrimRight(g_tgTok);
   if(StringFind(g_tgTok, "bot") == 0) g_tgTok = StringSubstr(g_tgTok, 3);
   g_tgCh  = InpTgChat;
   StringTrimLeft(g_tgCh);
   StringTrimRight(g_tgCh);
   g_tgOff  = false;
   g_tgFail = 0;
   g_tgLast = 0;
   ArrayResize(g_tgQ, 0);
   ArrayResize(g_pushQ, 0);

   hE9_1    = iMA(_Symbol, PERIOD_M1, 9, 0, MODE_EMA, PRICE_CLOSE);
   hRSI_1   = iRSI(_Symbol, PERIOD_M1, 14, PRICE_CLOSE);
   hATR_1   = iATR(_Symbol, PERIOD_M1, 14);
   hMACD_1  = iMACD(_Symbol, PERIOD_M1, 12, 26, 9, PRICE_CLOSE);
   hE9_5    = iMA(_Symbol, PERIOD_M5, 9, 0, MODE_EMA, PRICE_CLOSE);
   hE21_5   = iMA(_Symbol, PERIOD_M5, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE50_5   = iMA(_Symbol, PERIOD_M5, 50, 0, MODE_EMA, PRICE_CLOSE);
   hATR_5   = iATR(_Symbol, PERIOD_M5, 14);
   hRSI_5   = iRSI(_Symbol, PERIOD_M5, 14, PRICE_CLOSE);
   hS10_5   = iMA(_Symbol, PERIOD_M5, 10, 0, MODE_SMA, PRICE_CLOSE);
   hS20_5   = iMA(_Symbol, PERIOD_M5, 20, 0, MODE_SMA, PRICE_CLOSE);
   hS200_5  = iMA(_Symbol, PERIOD_M5, 200, 0, MODE_SMA, PRICE_CLOSE);
   hE50_15  = iMA(_Symbol, PERIOD_M15, 50, 0, MODE_EMA, PRICE_CLOSE);
   hATR_15  = iATR(_Symbol, PERIOD_M15, 14);
   hE50_60  = iMA(_Symbol, PERIOD_H1, 50, 0, MODE_EMA, PRICE_CLOSE);
   hE21_60  = iMA(_Symbol, PERIOD_H1, 21, 0, MODE_EMA, PRICE_CLOSE);
   hATR_60  = iATR(_Symbol, PERIOD_H1, 14);
   hE21_240 = iMA(_Symbol, PERIOD_H4, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE50_240 = iMA(_Symbol, PERIOD_H4, 50, 0, MODE_EMA, PRICE_CLOSE);
   hATR_240 = iATR(_Symbol, PERIOD_H4, 14);
   hE50_D1  = iMA(_Symbol, PERIOD_D1, 50, 0, MODE_EMA, PRICE_CLOSE);
   if(hE9_1 == INVALID_HANDLE || hRSI_1 == INVALID_HANDLE || hATR_1 == INVALID_HANDLE || hMACD_1 == INVALID_HANDLE ||
      hE9_5 == INVALID_HANDLE || hE21_5 == INVALID_HANDLE || hE50_5 == INVALID_HANDLE || hATR_5 == INVALID_HANDLE ||
      hRSI_5 == INVALID_HANDLE || hS10_5 == INVALID_HANDLE || hS20_5 == INVALID_HANDLE || hS200_5 == INVALID_HANDLE ||
      hE50_15 == INVALID_HANDLE || hATR_15 == INVALID_HANDLE || hE50_60 == INVALID_HANDLE || hE21_60 == INVALID_HANDLE ||
      hATR_60 == INVALID_HANDLE || hE21_240 == INVALID_HANDLE || hE50_240 == INVALID_HANDLE || hATR_240 == INVALID_HANDLE ||
      hE50_D1 == INVALID_HANDLE)
     {
      Print("Indicator handles failed, error ", GetLastError());
      return INIT_FAILED;
     }
   ArraySetAsSeries(g_m5, true);
   ArraySetAsSeries(g_m15, true);
   ArraySetAsSeries(g_h4, true);
   ArraySetAsSeries(g_d1, true);
   ArraySetAsSeries(g_h1r, true);
   ArraySetAsSeries(g_h4c, true);
   g_fillIdx = FillPref();
   SessInit();
   //--- state (an EA keeps its globals over a chart / timeframe change: everything starts fresh here)
   g_halted = false; g_ddClose = false; g_algoOff = false;
   g_lastM1 = 0; g_lastH1 = 0; g_lastM5 = 0; g_lastSwH1 = 0; g_lastGa = 0;
   g_pend = false; g_pendSw = false; g_m5New = false;
   g_pauseUntil = 0; g_spT = 0; g_spRef = 0.0; g_spDir = 0;
   g_ks = 0.0; g_hurst = -1.0; g_revDir = 0; g_revUntil = 0;
   g_frDir = 0; g_frT = 0; g_frUntil = 0; g_frLvl = 0.0; g_frExt = 0.0; g_frNm = ""; g_frM5 = 0; g_frCool[0] = 0; g_frCool[1] = 0;
   g_m5Dir = 0; g_er = 0.0; g_h4Dir = 0; g_gp.ok = false; g_vr = 1.0; g_sgH = 0.0; g_sgD = 0.0;
   g_hd[0] = 0.0; g_hd[1] = 0.0; g_zcf[0] = 0.0; g_zcf[1] = 0.0;
   g_newHD = 0.0; g_newPar = 0; g_newFam = 0; g_newPB = 0; g_newTG = 0.0; g_newE9 = false; g_new2X = false; g_newT1 = 0.0; g_newT2 = 0.0;
   g_recX = false;
   g_L.n = 0; g_F.n = 0; g_TL.n = 0; g_PL.n = 0; g_Z.n = 0;
   g_sc.n5 = 0; g_sc.n15 = 0; g_sc.nh4 = 0; g_sc.nd1 = 0;
   g_swDir = 0; g_swLvl = 0; g_nh1 = 0; g_nh4c = 0; g_swH1.n = 0; g_swH4.n = 0; g_htfDir = 0; g_htfT = 0; g_htfRv = 0.0;
   g_atrH1 = 0.0; g_atr4 = 0.0; g_atrD1 = 0.0; g_d1Side = 0; g_h4Just = false; g_vaAcc = 0;
   g_lastSwing = 0; g_lastPbM1 = 0; g_wklH1 = 0;
   g_cmd = 0; g_armBtn = ""; g_armUntil = 0;
   g_sendCool = 0; g_hedgeCool = 0; g_dirCool[0] = 0; g_dirCool[1] = 0; g_brokerMsg = ""; g_tradeWhy = ""; g_hedgeWait = "";
   g_ddrAlive = false; g_ddrWarned = false; g_ddrSince = TimeGMT(); g_hbLast = 0; g_dup = false; g_claimWait = false;
   g_smcHold = true; g_smcWhyK = -1; g_smcSaid = -1; g_smcWhy = ""; g_smcT0 = TimeGMT(); g_smcScanT = 0;
   g_smcN = 0; g_smcWaitN = 0; g_smcWaitV = 0.0;
   g_state = "starting"; g_swState = "waiting for the next H1 candle"; g_last = "-"; g_sig = "-"; g_swSig = "-";
   //--- another account used this terminal before: start balance, pool, day values and group close start fresh
   long lg = AccountInfoInteger(ACCOUNT_LOGIN);
   if(lg > 0)
     {
      double was = GGet(GS("ACC"), 0.0);
      if(was > 0.0 && was != (double)lg)
        {
         GlobalVariableDel(GS("SB"));
         GSet(GS("DAY"), 0.0);
         GlobalVariableDel(GS("GX"));
         GSet(GS("GPK"), 0.0);
         GSet(GS("GPN"), 0.0);
         PrintFormat("Account changed (%I64d -> %I64d): start balance, pool and day values start fresh.", (long)was, lg);
        }
      GSet(GS("ACC"), (double)lg);
     }
   //--- start balance (compounding; set by DayCheck once the balance is known), panel pause
   if(GGet(GS("SB"), 0.0) <= 0.0 && AccountInfoDouble(ACCOUNT_BALANCE) > 0.0) GSet(GS("SB"), AccountInfoDouble(ACCOUNT_BALANCE));
   g_sb        = GGet(GS("SB"), 0.0);
   g_userPause = (GGet(GS("PAUSE"), 0.0) > 0.0);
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
   L_state   = 1;
   L_next    = TimeCurrent() + 3;
   L_warned  = false;
   L_failMsg = false;
   OnnxTryLoad();
   Coord();                                                    // first heartbeat + duplicate-chart check
   SmcScan();                                                  // SMCTrendHedgeEA trades wait until checked (1 min)
   if(!EventSetMillisecondTimer(TIMER_MS)) Print("Timer could not start - Telegram / push / learning / heartbeat need it. Reload the EA.");
   //--- what the broker allows
   double vmin = VMin(), vmax = VMax(), vst = VStep(), lim = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
   PrintFormat("ScalpSwingMasterEA v1.02 on %s [%s], %s: scalp lot %.2f, swing lot %.2f, 5X x%.1f, 2X DCA x%.1f, Max DD %s, day target %s, compounding %s, Telegram %s, magic %I64d (automatic).",
               _Symbol, g_symTag, ModeName(), InpScalpLot, InpSwingLot, InpHighProbMult, InpStrongDcaMult,
               (InpMaxDD > 0.0 ? DoubleToString(InpMaxDD, 1) + "%" : "OFF"), (InpDayTarget > 0.0 ? DoubleToString(InpDayTarget, 1) + "%" : "OFF"),
               (InpCompound ? "ON" : "OFF"), ((g_tgTok != "" && g_tgCh != "") ? "ON" : "OFF"), g_magic);
   PrintFormat("Broker: execution %s, filling %s, lots min %s / step %s / max %s%s, trade mode %s, stops level %I64d, freeze level %I64d, trade sessions %s.",
               EnumToString((ENUM_SYMBOL_TRADE_EXECUTION)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_EXEMODE)), EnumToString(FillOf(g_fillIdx)),
               DoubleToString(vmin, LotDigits()), DoubleToString(vst, LotDigits()), DoubleToString(vmax, LotDigits()),
               (lim > 0.0 ? ", symbol volume limit " + DoubleToString(lim, LotDigits()) : ""),
               EnumToString((ENUM_SYMBOL_TRADE_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE)),
               SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL), SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL),
               (g_sessKnown ? "listed" : "not listed (always open)"));
   if(InpScalpLot * LOT_FLOOR < vmin || InpSwingLot * LOT_FLOOR < vmin)
      PrintFormat("Note: the lowest lot (0.25 x input) is below the broker minimum %s - the minimum is used then.", DoubleToString(vmin, LotDigits()));
   if(!g_friRule) Print("This symbol trades on Saturday: no Friday weekend rule.");
   if(InpSmcMagic >= 0)
      PrintFormat("SMCTrendHedgeEA trades (magic %s) are taken over like manual trades once it runs nowhere (no chart of it on %s, "
                  "none of its trades opened / closed by it for 30 min, not in the first minute).",
                  (InpSmcMagic > 0 ? StringFormat("%I64d / %I64d", InpSmcMagic, InpSmcMagic + 1) : "770100..770401"), _Symbol);
   if(UninitializeReason() != REASON_CHARTCHANGE)
      TgSend(StringFormat("ScalpSwingMasterEA v1.02 started on %s (%s, magic %I64d).", _Symbol, ModeName(), g_magic));
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(g_logH != INVALID_HANDLE) { FileClose(g_logH); g_logH = INVALID_HANDLE; }
   g_logDay = -1;
   if(E_h != INVALID_HANDLE) { FileClose(E_h); E_h = INVALID_HANDLE; }
   if(g_onnx != INVALID_HANDLE) { OnnxRelease(g_onnx); g_onnx = INVALID_HANDLE; }
   Rel(hE9_1); Rel(hRSI_1); Rel(hATR_1); Rel(hMACD_1);
   Rel(hE9_5); Rel(hE21_5); Rel(hE50_5); Rel(hATR_5); Rel(hRSI_5); Rel(hS10_5); Rel(hS20_5); Rel(hS200_5);
   Rel(hE50_15); Rel(hATR_15); Rel(hE50_60); Rel(hE21_60); Rel(hATR_60);
   Rel(hE21_240); Rel(hE50_240); Rel(hATR_240); Rel(hE50_D1);
   ObjectsDeleteAll(0, OBJ);
   ChartRedraw(0);
   //--- this chart stops for good: its heartbeat + claim go (DDRecovery + a standby chart see it at once)
   if(!MQLInfoInteger(MQL_TESTER) && reason != REASON_CHARTCHANGE && reason != REASON_PARAMETERS && reason != REASON_RECOMPILE)
     {
      string hk = XHb("SSM");
      if(GGet(hk + "_CH", 0.0) == g_inst) { GlobalVariableDel(hk); GlobalVariableDel(hk + "_CH"); }
     }
  }

void OnTimer(void)
  {
   Coord();
   if(g_dup) { UpdatePanel(); return; }
   SmcScan();
   static uint flushT = 0;                                     // global variables to disk once a minute (a crash
   if(!MQLInfoInteger(MQL_TESTER) && (flushT == 0 || GetTickCount() - flushT >= 60000))   // keeps links + pool)
     {
      flushT = GetTickCount();
      GlobalVariablesFlush();
     }
   TgPump();
   PushPump();
   NewsRefresh();
   LearnStep();
   if(g_armBtn != "" && TimeGMT() > g_armUntil) { g_armBtn = ""; ButtonsText(); ChartRedraw(0); }
   if(g_cmd != 0)                                              // a panel command keeps running between ticks
     {
      g_algoOff = !PermOk(g_tradeWhy);
      if(!g_algoOff)
        {
         ReadAll();
         if(RunCmd()) ReadAll();
        }
     }
   UpdatePanel();
  }

//+------------------------------------------------------------------+
//| Main loop                                                        |
//+------------------------------------------------------------------+
void OnTick(void)
  {
   if(g_dup) { UpdatePanel(); return; }                        // another chart runs this EA on this symbol
   DayCheck();
   //--- new M1 candle: trend, Kalman, VWAP, zones, M5 analysis, swing state, spike check; entry checks queued
   datetime m1 = iTime(_Symbol, PERIOD_M1, 0);
   if(m1 != 0 && m1 != g_lastM1)
     {
      g_lastM1 = m1;
      datetime now = TimeCurrent();
      CalcTrend();
      KalmanLive();
      CalcVWAP();
      datetime h1 = iTime(_Symbol, PERIOD_H1, 0);
      if(h1 != 0 && h1 != g_lastH1 && BuildLevels(g_L, g_TL, now, g_atr15, true)) { g_lastH1 = h1; CleanupGV(); GmtOffset(); }
      if(h1 != 0 && h1 != g_lastGa && GarchLive()) { g_lastGa = h1; g_lastM5 = 0; }   // refit -> volatility state again now
      datetime m5 = iTime(_Symbol, PERIOD_M5, 0);
      if(m5 != 0 && m5 != g_lastM5) { g_lastM5 = m5; LiveM5(); g_m5New = true; }
      if(h1 != 0 && h1 != g_lastSwH1 && SwingState())
        {
         if(g_lastSwH1 != 0) g_pendSw = true;                  // not on the first hour after start (old candle)
         g_lastSwH1 = h1;
        }
      BuildAll(g_Z, g_L, g_F, g_TL, g_PL, g_vwap, Bid(), now);
      HedgeCalc();                                             // maths hedge distances for new scalps
      FrUpdate();                                              // v1.02: fakeout re-entry starts / ends
      //--- spike pause: starts on a spike, ends when volatility is normal again (min 5, max 15 min)
      double rng = iHigh(_Symbol, PERIOD_M1, 1) - iLow(_Symbol, PERIOD_M1, 1);
      double ref = Buf(hATR_1, 2);                             // ATR before the spike candle
      if(ref <= 0.0) ref = g_atr1;
      if(ref > 0.0 && rng > SPIKE_ATR * ref)
        {
         g_pauseUntil = now + PAUSE_SEC;
         g_spT        = now;
         g_spRef      = ref;
         g_spDir      = (iClose(_Symbol, PERIOD_M1, 1) >= iOpen(_Symbol, PERIOD_M1, 1)) ? 1 : -1;
         g_last = StringFormat("spike %s %s (> %.1f x ATR) - new trades / DCA paused until calm (5-15 min), hedges stay armed",
                               DoubleToString(rng, _Digits), (g_spDir > 0 ? "UP" : "DOWN"), SPIKE_ATR);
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

   SmcScan();                                                  // (every 5 s) SMCTrendHedgeEA still runs?
   ReadAll();
   g_algoOff = !PermOk(g_tradeWhy);
   if(g_algoOff) { g_pend = false; g_pendSw = false; g_m5New = false; UpdatePanel(); return; }   // nothing can be sent
   MaxDDCheck();
   if(Manage()) { ReadAll(); UpdatePanel(); return; }          // one action per tick
   if(g_pend) { g_pend = false; TryEntry(); ReadAll(); }
   if(g_pendSw)      { g_pendSw = false; g_m5New = false; TrySwing(false); ReadAll(); }
   else if(g_m5New)  { g_m5New = false; TrySwing(true); ReadAll(); }
   UpdatePanel();
  }
//+------------------------------------------------------------------+
