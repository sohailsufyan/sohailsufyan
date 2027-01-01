//+------------------------------------------------------------------+
//|                                          M1TrendScalperEA.mq5     |
//|   1-minute trend scalper for Gold (XAUUSD) and Bitcoin (BTCUSD).  |
//+------------------------------------------------------------------+
//| ENTRY (M1 candles, only in the direction of the bias)             |
//|   Bias   : H1 and H4 agree (structure + EMA 7/21 of each).        |
//|   Setup  : M1 EMA 7/21 and M1 structure (HH/HL or LH/LL) the same |
//|            way as the bias -> first trade at once.                |
//|   Again  : break of the last candle, EMA 7-21 pullback, 38-62%    |
//|            retracement, rejection wick at a zone / EMA 21 / HL /  |
//|            VWAP / POC. One trade per candle and side, spaced.     |
//|   No clear bias = no new trade.                                   |
//| EXIT                                                              |
//|   No stop loss and no take profit at entry. A trade in profit     |
//|   gets a trailing stop on the PROFIT side only: loose in a strong |
//|   trend, tight when the trend turns.                              |
//|   Trades in loss: DCA at zones, martingale lots, hedge, recovery. |
//| ZONES                                                             |
//|   High/Low/Open/Close of the last closed Y, 6M, 3M, M, W, 3D, D.  |
//| BASKET SYSTEM                                                     |
//|   CUSTOM = the above. 1-10 and MASTER = fixed-dollar DCA / hedge /|
//|   trail plans; the EA's own entry starts them (one cycle at a     |
//|   time), their own start rules are not used.                      |
//| LEARNING                                                          |
//|   10 indicators never open a trade; the 30 setups open trades     |
//|   from v1.05. All are written down at every entry; after 30       |
//|   closed trades a tag's win rate changes its weight in the score. |
//|   Built in: if 30 trades opened with 4+ of 7 sideways votes lost  |
//|   money in total, such markets are skipped; every 24 h 10 test    |
//|   trades at the smallest lot decide whether that stays.           |
//| PROTECTION                                                        |
//|   Equity stop (closes all EA trades), max total lot, max legs,    |
//|   loss projected to the next zone before every new order.         |
//| WHAT CAN GO WRONG                                                 |
//|   There is no stop loss. A long one-way move hurts every open     |
//|   leg, martingale makes it faster, and a gap can jump past the    |
//|   equity stop. A hedge freezes a loss, it does not remove it.     |
//|   No profit is guaranteed. Test on a demo account first.          |
//|   Needs a HEDGING account.                                        |
//| v1.03                                                             |
//|   Trend mode 1 (default): the H1 trend decides the side           |
//|   (structure + EMA 7/21, EMA 7/21 alone when they disagree); an   |
//|   entry needs M1 EMA 7/21 on the same side. No H4 and no M1       |
//|   structure condition. Mode 0 = the old H1 + H4 + M1 rule.        |
//|   The first trade of a side is not stopped by the next-zone loss  |
//|   check (it still guards DCA / martingale). Learned sideways      |
//|   block OFF by default. Equity stop starts again after 24 h by    |
//|   default. The reason for "no trade" is written to the Experts    |
//|   tab (at most once a minute). No order or close request is sent  |
//|   while algo trading is off, and a hedge that cannot close yet no |
//|   longer writes a log line on every tick.                         |
//|   Only 8 inputs: lot, max DD %, max total lot, max DCA legs,      |
//|   martingale, hedge, news filter, magic. The rest is fixed at the |
//|   old defaults (DCA lot = lot, max martingale leg = 10 x lot).    |
//| v1.04                                                             |
//|   Added: Max DD in $, and a DCA step in $ for Gold and for BTC.   |
//|   The EA sees the chart's symbol and uses the matching step       |
//|   (0 = auto, 1 x ATR M15). The panel shows the step and the ATR.  |
//| v1.05                                                             |
//|   The 30 scalping setups (MASTER, S1-S10, I1-I20) open trades,    |
//|   not only teach: 1 = with the H1 trend, 2 = both sides. A setup  |
//|   that the learning shows losing trades only every 10th signal.   |
//|   Smart hedge: also on a strong M5 close through a W+ level (60%) |
//|   or at 8% drawdown (100% freeze); never while the bias is with   |
//|   the basket; hedge profit goes in full to the recovery bank.     |
//|   Smart trail: tight near a W / M / 3M / 6M / Y level ahead.      |
//|   Fast mode: trail from 1.0 ATR, basket target 0.7 ATR M5, small- |
//|   profit exit from 3 legs, recovery from 2 legs with 100% profit. |
//|   Recovery cuts only legs that are at least 1 x ATR M1 against.   |
//| v1.06                                                             |
//|   Inputs: lot, legs, DCA lot, DCA increment, max DD %, max DD $,  |
//|   DCA $ Gold, DCA $ BTC, max total lot, magic. DCA increment 0 =  |
//|   martingale x1.3 (max 10 x DCA lot); above 0 = DCA lot + n x add.|
//|   Hedge, setups (with trend) and fast mode ON, news OFF (fixed).  |
//| v1.07                                                             |
//|   High probability: score >= input and H1, H4 and M1 structure    |
//|   the same way -> trend / setup lot x input (cut to max total lot;|
//|   the normal lot if the big one fails a check). 1 = OFF.          |
//| v1.08                                                             |
//|   M15 trend + M1 entry (tags M15-1 ... M15-5, learned like all):  |
//|   1 M15 close vs EMA 50 + M1 EMA 9/21 cross                       |
//|   2 M15 EMA 20 vs 50 + M1 EMA 20 touch, candle closes that way    |
//|   3 M15 structure HH/HL (LH/LL) + M1 close beyond 5-candle high   |
//|   4 M15 ADX(14) > 22 with DI + M1 RSI(14) back over 35 / under 65 |
//|   5 M15 Bollinger opening, price in that half + M1 SMA 20 bounce  |
//|   They follow the M15 trend (not the H1 filter of the 30 setups). |
//| v1.09                                                             |
//|   12 more (N1 ... N20, closed HTF candles, no repaint):           |
//|   N1 H1 EMA 50 + M1 micro sweep   N2 M15 structure + M1 FVG 50%   |
//|   N3 M15 order block 1st touch + M1 engulfing                     |
//|   N8 M15 ADX + M1 Stoch RSI 20/80 N9 M5 Supertrend + M1 pullback  |
//|   N10 H1 MACD hist + M1 VWAP hold N11 M15 CRT sweep + M1 back in  |
//|   N14 3D / W level 1st-2nd touch  N16 H1 + M15 colour + M1 flag   |
//|   N17 M15 S/R flip + inside bar   N19 M15 double bottom / top     |
//|   N20 H1 trend + M1 box sweep                                     |
//|   Left out as duplicates: N4 (I12), N5 (I9), N6 (M15-2),          |
//|   N7 (M15-4), N12 (I4), N13 (S7), N15 (I1), N18 (S5).             |
//| v1.10                                                             |
//|   Trend keeps running: a side with DCA legs still takes new trades|
//|   when it is the H1 trend side (not while hedged), and only trend |
//|   trades in loss count for the max of 3 open per side.            |
//+------------------------------------------------------------------+
#property copyright "M1TrendScalper"
#property version   "1.10"
#property description "1-minute trend scalper for Gold and BTC: EMA 7/21 + structure, zones, smart trailing."
#property description "No stop loss: DCA (own lot + increment), smart hedge, recovery, high-probability lot. 12 inputs. Hedging account only."

#include <Trade/Trade.mqh>

enum ENUM_SYS
{
   SYS_CUSTOM = 0,  // CUSTOM (zone DCA, smart trailing)
   SYS_1  = 1,      // 1 Fixed-dollar step DCA
   SYS_2  = 2,      // 2 Dual-side straddle
   SYS_3  = 3,      // 3 Zone recovery
   SYS_4  = 4,      // 4 Expanding gap + partial hedge
   SYS_5  = 5,      // 5 Profit-skim hedge
   SYS_6  = 6,      // 6 Candle-close confirmed DCA
   SYS_7  = 7,      // 7 Breakout lock + pullback adds
   SYS_8  = 8,      // 8 Split buy / sell baskets
   SYS_9  = 9,      // 9 Delta-neutral hedge
   SYS_10 = 10,     // 10 Micro step + account guard
   SYS_MASTER = 11  // MASTER (HLOC level DCA + level hedge)
};

input double   InpStartLot    = 0.01;       // 1. Lot size (trend trades)
input int      InpMaxLegs     = 10;         // 2. Max DCA legs per side
input double   InpDcaLot      = 0.01;       // 3. DCA lot: lot of the 1st DCA leg (0 = same as lot size)
input double   InpDcaAdd      = 0.00;       // 4. DCA increment: add this lot on every next DCA leg (0 = martingale x1.3)
input double   InpEqStop      = 20.0;       // 5. Max DD %: close all EA trades at this drop (0 = OFF)
input double   InpMaxDDMoney  = 0.0;        // 6. Max DD $: close all EA trades when equity is this many $ below the top balance (0 = OFF)
input double   InpDcaGold     = 5.0;        // 7. DCA step on Gold: price move in $ (0 = auto, 1 x ATR M15)
input double   InpDcaBtc      = 200.0;      // 8. DCA step on BTC: price move in $ (0 = auto, 1 x ATR M15)
input double   InpMaxLots     = 0.20;       // 9. Max total lot (open EA trades on this symbol)
input double   InpHpMult      = 1.0;        // 10. High probability: lot x this (1 = OFF, e.g. 5 = 5 x lot)
input int      InpHpScore     = 90;         // 11. High probability: min score 0-100 (and H1 + H4 + M1 the same way)
input ulong    InpMagic       = 721000;     // 12. Magic number (uses +0, +1, +2)

//--- fixed (inputs before v1.05 final; change here in the code if needed)
const bool     InpMart        = true;       // Martingale ON (DCA lot x1.3 from the 2nd DCA leg, max 10x lot)
const bool     InpHedge       = true;       // Smart hedge ON
const bool     InpNews        = false;      // News filter: no new trade or DCA 15 min around high-impact USD news
const int      InpStrat       = 1;          // Scalping setups open trades: 0 = OFF, 1 = only with the H1 trend, 2 = both sides
const bool     InpFast        = true;       // Fast mode: earlier trail, faster recovery and basket exit
const bool     InpM15         = true;       // M15 trend + M1 entry setups (M15-1 ... M15-5) open trades

//--- fixed settings (inputs before, same values as the old defaults)
const bool     InpBuy         = true;       // Allow BUY
const bool     InpSell        = true;       // Allow SELL
const ENUM_SYS InpSystem      = SYS_CUSTOM; // Basket system
const int      InpTrendMode   = 1;          // Trend: 1 = H1 trend + M1 EMA 7/21 same side, 0 = old H1 + H4 + M1 structure

const bool     InpContin      = true;       // Re-entry: break of the last candle
const bool     InpPullback    = true;       // Re-entry: EMA 7-21 pullback
const bool     InpRetrace     = true;       // Re-entry: 38-62% retracement
const bool     InpReject      = true;       // Re-entry: rejection wick at zone / EMA21 / HL
const bool     InpVwapPoc     = true;       // Re-entry: rejection wick at VWAP / POC
const int      InpMaxTrend    = 3;          // Max open trend trades in loss per side (winning and locked ones do not count)
const double   InpSpacing     = 1.0;        // Min gap between trades (x ATR M1; half in a strong trend)

const bool     InpTrail       = true;       // Smart trailing ON
const double   InpTrailStart  = 1.5;        // Start: profit (x ATR M1)
const double   InpTrailSpread = 3.0;        // Start: and at least this many spreads
const double   InpTrailLoose  = 2.0;        // Strong trend: loose distance (x ATR M1)
const double   InpTrailNormal = 1.2;        // Normal distance (x ATR M1)
const double   InpTrailTight  = 0.4;        // Trend turned: tight distance (x ATR M1)

const bool     InpDca         = true;       // DCA ON
const double   InpDcaStep     = 1.0;        // Min distance from the last leg (x ATR M15)
const double   InpDcaNoZone   = 2.0;        // Without a zone: this many steps needed
const double   InpBasketTP    = 1.0;        // Basket profit that starts its trail (x ATR M5)
const int      InpBeLegs      = 5;          // From this many legs: close at a small profit

const double   InpMartMult    = 1.3;        // Lot multiplier
const int      InpMartFrom    = 2;          // From which DCA leg

const double   InpHedgePct    = 50.0;       // Hedge size (% of the basket lots)
const double   InpHedgeMin    = 1.0;        // Only if price is this far beyond the average (x ATR M15)

const bool     InpRecov       = true;       // Recovery ON (new profit closes old losers)
const int      InpRecLegs     = 3;          // From this many legs (or when hedged)
const double   InpRecPct      = 50.0;       // Part of new profit used (%)

const double   InpSysStep     = 1.0;        // Dollar step multiplier
const double   InpSysTarget   = 1.0;        // Dollar target / trail multiplier

const int      InpStopHours   = 24;         // After the equity stop: start again after hours (0 = RESUME button)
const bool     InpProject     = true;       // Check the loss at the next zone before each order
const double   InpDayLoss     = 0.0;        // Max daily loss %: no new trades (0 = OFF)
const double   InpDayLock     = 0.0;        // Daily profit % to lock: no new trades after giving back 30% (0 = OFF)

const bool     InpSpreadGuard = false;      // No new trade when the spread is 2x normal
const bool     InpWeekend     = false;      // Gold: no new trade in the last 2 hours of Friday
const bool     InpScoreLot    = false;      // Smaller lot when the score is weak
const bool     InpSideBlock   = false;      // Learned sideways block (skips sideways markets after 30 losing trades)

const bool     InpDraw        = true;       // Draw zones, VWAP, POC and the panel
const bool     InpPush        = true;       // Alert + phone push (equity stop, hedge, 5 legs)
const int      InpTesterGmt   = 2;          // Strategy Tester only: server time minus GMT (hours)

//--- constants
#define NTF     8
#define NSTR    30
#define NIND    10
#define NTAG    57
#define NM15    17      // HTF trend + M1 entry setups: tags 40-56 (M15-1..5, N1..N20 without duplicates)
#define NSW     8
#define VPB     4000
#define ROLE_T  0
#define ROLE_D  1
#define ROLE_H  2
#define T1M     0
#define T5M     2
#define T15M    3
#define T1H     5
#define T4H     6
#define T1D     7
const int FR = 2;             // a swing needs 2 candles on each side
const int SIG_LIFE = 15 * 60; // a strategy signal counts for 15 minutes
const int LEARN_MIN = 30;

ENUM_TIMEFRAMES TFS[NTF] = {PERIOD_M1, PERIOD_M3, PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1, PERIOD_H4, PERIOD_D1};
string TAGN[NTAG] = {"MASTER", "S1", "S2", "S4", "S5", "S6", "S7", "S8", "S9", "S10",
                     "I1", "I2", "I3", "I4", "I5", "I6", "I7", "I8", "I9", "I10",
                     "I11", "I12", "I13", "I14", "I15", "I16", "I17", "I18", "I19", "I20",
                     "MACD", "RSI", "STOCHRSI", "DIV7", "PIVOT", "EMA50/200", "VOLUME", "VWAP", "POC", "D1",
                     "M15-1", "M15-2", "M15-3", "M15-4", "M15-5",
                     "N1", "N2", "N3", "N8", "N9", "N10", "N11", "N14", "N16", "N17", "N19", "N20"};

struct TfData
{
   datetime bar;
   bool     ok;
   double   e7, e21, e50, e200, macd, sig, rsi, k, d, atr;
   int      div7;
   int      st;      // structure: 1 up, -1 down, 0 none
   double   strong;  // up: last protected low, down: last protected high
   double   weak;    // up: highest high, down: lowest low since then
   int      dir;     // structure and EMA 7/21 together
};
TfData gT[NTF];

struct Zone { double px; int tier; string nm; }; // tier 0 Y, 1 6M, 2 3M, 3 M, 4 W, 5 3D, 6 D
Zone   gZ[32];
int    gZn = 0;

struct Pos { ulong tk; long id; int type; int role; int side; double lots; double open; double sl; double net; double pts; datetime tm; };
Pos    gP[];
int    gPn = 0;

struct Cyc // open trades of one side (without the ones whose profit is locked)
{
   int    nT, nD, nH, n;      // trend, DCA, hedge orders, n = nT + nD
   double lots, hlots;        // main lots, hedge lots
   double net, netMain, netH; // after swap and commission
   double avg, worst, first;  // average, most adverse leg, oldest leg
   int    oldest;
   datetime lastT;            // time of the newest order
};
Cyc    gC[2];                 // 0 buy, 1 sell

CTrade   trade;
string   gPfx = "", gObj = "";
bool     gBtc = false;
double   gPt = 0.0, gTs = 0.0;
double   gBid = 0.0, gAsk = 0.0;
long     gNow = 0;             // tick time in ms
datetime gBar = 0;
bool     gReady = false;

//--- M1 and M5 closed candles, series (0 = last closed)
MqlRates m1[], m5[], m15[];
double   aE7[], aE21[], aE200[], aRsi[];
int      n1 = 0, n5 = 0, n15 = 0;
double   gAdx = 0.0, gBbU = 0.0, gBbL = 0.0, gBbM = 0.0, gBbRank = 1.0;
double   gSpAvg = 0.0;

int      gBias = 0, gSetup = 0, gPrevGo = 0, gVotes = 0, gTrend = 0, gGo = 0;
datetime gEntBar[2];
long     gRetry = 0, gSent[2], gCloseRetry = 0;
bool     gClosing[2];
bool     gCloseAll = false;
double   gHedgeCool[2];
int      gLegAlert[2];

//--- VWAP and volume profile (tick volume)
int      gVday = -1;
double   gVpv = 0.0, gVpv2 = 0.0, gVv = 0.0, gVwap = 0.0, gVsd = 0.0, gPoc = 0.0, gPocY = 0.0, gVpBase = 0.0, gVpBin = 0.0;
double   gVp[VPB];
datetime gVlast = 0;
double   gVwHist[20];

//--- sessions: 0 Asia, 1 London, 2 New York (last completed)
double   gSesH[3], gSesL[3];
datetime gSesE[3];
int      gSesLast = -1;
double   gPivP = 0.0, gPivR[3], gPivS[3];
double   gDayOpen = 0.0, gWeekOpen = 0.0, gMonOpen = 0.0, gWeekPrevC = 0.0;

//--- strategy memory
datetime gSig[NSTR][2];
int      gStSkip[NSTR];
datetime gStLast[NSTR][2];
datetime gM15Last[NM15][2];
int      gM15Skip[NM15];
double   gHedgeDd[2];
datetime gMajT[2];
double   gMajLvl[2];
datetime gSwT[NSW][2];
datetime gFvgT[2], gMssT[2];
double   gFvgTop[2], gFvgBot[2], gMssLvl[2];
double   gBrkLvl[2];
datetime gBrkT[2];
double   gB5Lvl[2];
datetime gB5T[2];
double   gIfTop[2], gIfBot[2];
datetime gIfT[2];
double   gObTop[2], gObBot[2];
datetime gObT[2];
double   gMbTop[2], gMbBot[2];
datetime gMbT[2];
double   gJudasH = 0.0, gJudasL = 0.0;
int      gJudasDay = -1;
datetime gAccT = 0;
double   gAccH = 0.0, gAccL = 0.0;
string   gSmt = "";

//--- learning
int      gW[NTAG], gL[NTAG];
int      gAllW = 0, gAllL = 0;
int      gSbState = 0, gSbN = 0;     // 0 collecting, 1 blocked, 2 testing
double   gSbPL = 0.0;
datetime gSbUntil = 0;
int      gSbSent = 0;
int      gTagDir[NTAG];

//--- account state
double   gDepMs = 0.0, gBalOld = 0.0, gBalNew = 0.0, gBalDrop = 0.0; // deposits counted up to here, balance last seen
long     gBalAt = 0;
double   gRef = 0.0, gDayEq = 0.0, gDayPeak = 0.0, gBank = 0.0, gCommLot = 0.0;
int      gDay = -1;
bool     gStopped = false, gPaused = false;
datetime gStopAt = 0;
string   gStatus = "STARTING", gLastEnt = "-", gSaid = "";
long     gSaidMs = 0;
int      gScore = 50;
long     gPanelMs = 0, gSaveMs = 0;
datetime gNewsT[];
datetime gNewsRead = 0;
bool     gVis = true;

//+------------------------------------------------------------------+
//| small helpers                                                     |
//+------------------------------------------------------------------+
int    Ix(int dir) { return (dir > 0) ? 0 : 1; }
int    Sd(int ix)  { return (ix == 0) ? 1 : -1; }
double Gv(string k, double def) { return GlobalVariableCheck(gPfx + k) ? GlobalVariableGet(gPfx + k) : def; }
void   GvSet(string k, double v) { GlobalVariableSet(gPfx + k, v); }
void   GvDel(string k) { if(GlobalVariableCheck(gPfx + k)) GlobalVariableDel(gPfx + k); }
string PK(long id, string k) { return "P" + IntegerToString(id) + "_" + k; }
bool   Hit(double lo, double hi, double a, double b) { return (hi >= a && lo <= b); }
int    Sgn(double v) { return (v > 0.0) ? 1 : ((v < 0.0) ? -1 : 0); }
bool   Fresh(datetime t, int sec) { return (t > 0 && n1 > 0 && m1[0].time - t <= sec && m1[0].time >= t); }

double NormPx(double p) { return NormalizeDouble(MathRound(p / gTs) * gTs, _Digits); }

double ValLot(double dist) // money of a price move for 1 lot
{
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   return dist / gTs * tv;
}

double NormLot(double v)
{
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(st <= 0.0) st = 0.01;
   double r = MathRound(v / st) * st;
   if(r < mn) r = mn;
   if(r > mx) r = mx;
   return NormalizeDouble(r, 8);
}

double StopsDist()
{
   long a = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL), b = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return (double)MathMax(a, b) * gPt;
}

void Note(string s)
{
   Print("M1TS: ", s);
   if(MQLInfoInteger(MQL_TESTER) || !InpPush) return;
   Alert(_Symbol + ": " + s);
   SendNotification(_Symbol + ": " + s);
}

//--- time
int GmtOff()
{
   if(MQLInfoInteger(MQL_TESTER)) return InpTesterGmt * 3600;
   static int off = 0;
   static bool have = false;
   long d = (long)TimeTradeServer() - (long)TimeGMT();
   if(d > -50400 && d < 50400) { off = (int)(MathRound((double)d / 1800.0) * 1800); have = true; }
   return have ? off : InpTesterGmt * 3600;
}
datetime ToGmt(datetime t) { return t - GmtOff(); }

datetime NthSunday(int year, int mon, int nth) // nth 1..4, 5 = last
{
   MqlDateTime d;
   ZeroMemory(d);
   d.year = year; d.mon = mon; d.day = 1;
   datetime t = StructToTime(d);
   TimeToStruct(t, d);
   int first = 1 + (7 - d.day_of_week) % 7;
   int day = first + (nth - 1) * 7;
   if(nth == 5) { day = first + 28; if(day > 31) day -= 7; } // used for March and October (31 days)
   return t + (day - 1) * 86400;
}
int NyHour(datetime gmt, int &mn)
{
   MqlDateTime d;
   TimeToStruct(gmt, d);
   bool dst = (gmt >= NthSunday(d.year, 3, 2) + 7 * 3600 && gmt < NthSunday(d.year, 11, 1) + 6 * 3600);
   TimeToStruct(gmt - (dst ? 4 : 5) * 3600, d);
   mn = d.min;
   return d.hour;
}
int LdnHour(datetime gmt, int &mn)
{
   MqlDateTime d;
   TimeToStruct(gmt, d);
   bool dst = (gmt >= NthSunday(d.year, 3, 5) + 3600 && gmt < NthSunday(d.year, 10, 5) + 3600);
   TimeToStruct(gmt + (dst ? 3600 : 0), d);
   mn = d.min;
   return d.hour;
}

//+------------------------------------------------------------------+
//| indicator math on closed candles (oldest first)                   |
//+------------------------------------------------------------------+
void EmaArr(const double &c[], int n, int p, double &o[])
{
   ArrayResize(o, n);
   double a = 2.0 / (p + 1.0), s = 0.0;
   int seed = MathMin(p, n);
   for(int i = 0; i < n; i++)
   {
      if(i < seed) { s += c[i]; o[i] = s / (i + 1); }
      else o[i] = o[i - 1] + a * (c[i] - o[i - 1]);
   }
}

void RsiArr(const double &c[], int n, int p, double &o[])
{
   ArrayResize(o, n);
   double g = 0.0, l = 0.0;
   if(n > 0) o[0] = 50.0;
   for(int i = 1; i < n; i++)
   {
      double d = c[i] - c[i - 1], u = MathMax(d, 0.0), v = MathMax(-d, 0.0);
      if(i <= p) { g += u / p; l += v / p; }
      else { g = (g * (p - 1) + u) / p; l = (l * (p - 1) + v) / p; }
      if(i < p) o[i] = 50.0;
      else o[i] = (g + l > 0.0) ? 100.0 * g / (g + l) : 50.0;
   }
}

// structure by closes: a close beyond the last swing (2 candles each side) is a break
void StructCalc(const MqlRates &r[], int n, TfData &t)
{
   t.st = 0; t.strong = 0.0; t.weak = 0.0;
   int from = MathMax(0, n - 250);
   int dir = 0, last = from, shi = from, sli = from;
   double sh = 0.0, sl = 0.0, strong = 0.0, weak = 0.0;
   for(int i = from + FR * 2; i < n; i++)
   {
      int j = i - FR;
      bool fh = true, fl = true;
      for(int k = 1; k <= FR; k++)
      {
         if(r[j].high <= r[j - k].high || r[j].high < r[j + k].high) fh = false;
         if(r[j].low >= r[j - k].low || r[j].low > r[j + k].low) fl = false;
      }
      if(fh) { sh = r[j].high; shi = j; }
      if(fl) { sl = r[j].low; sli = j; }
      double c = r[i].close;
      bool up = (dir >= 0 && sh > 0.0 && c > sh) || (dir < 0 && strong > 0.0 && c > strong);
      bool dn = (dir <= 0 && sl > 0.0 && c < sl) || (dir > 0 && strong > 0.0 && c < strong);
      if(up)
      {
         int q0 = (dir != 0) ? last : shi;
         double lo = r[q0].low;
         for(int q = q0; q <= i; q++) lo = MathMin(lo, r[q].low);
         dir = 1; strong = lo; weak = r[i].high; last = i; sh = 0.0;
      }
      else if(dn)
      {
         int q0 = (dir != 0) ? last : sli;
         double hi = r[q0].high;
         for(int q = q0; q <= i; q++) hi = MathMax(hi, r[q].high);
         dir = -1; strong = hi; weak = r[i].low; last = i; sl = 0.0;
      }
      else
      {
         if(dir > 0) weak = MathMax(weak, r[i].high);
         if(dir < 0) weak = MathMin(weak, r[i].low);
      }
   }
   if(n - 1 - last > 60) dir = 0; // nothing broken for 60 candles: range
   t.st = dir; t.strong = strong; t.weak = weak;
}

// last two swings of price against an oscillator (arrays oldest first)
int Diverg(const MqlRates &r[], const double &o[], int n, int maxAge, int minGap, int maxGap, int &sepIx)
{
   for(int s = 0; s < 2; s++)
   {
      bool hi = (s == 0);
      int a = -1, b = -1;
      for(int j = n - 1 - FR; j >= MathMax(FR, n - 1 - maxAge - maxGap) && b < 0; j--)
      {
         bool f = true;
         for(int k = 1; k <= FR && f; k++)
         {
            if(hi)  { if(r[j].high <= r[j - k].high || r[j].high < r[j + k].high) f = false; }
            else    { if(r[j].low >= r[j - k].low || r[j].low > r[j + k].low) f = false; }
         }
         if(!f) continue;
         if(a < 0) { if(n - 1 - j > maxAge) break; a = j; }
         else if(a - j >= minGap) b = j;
      }
      if(a < 0 || b < 0 || a - b > maxGap) continue;
      sepIx = b;
      if(hi && r[a].high > r[b].high && o[a] < o[b]) return -1;
      if(!hi && r[a].low < r[b].low && o[a] > o[b]) return 1;
   }
   return 0;
}

bool CalcTf(int ix)
{
   datetime bt = iTime(_Symbol, TFS[ix], 1);
   if(bt == 0) return gT[ix].ok;
   if(gT[ix].ok && gT[ix].bar == bt) return true;
   MqlRates r[];
   int n = CopyRates(_Symbol, TFS[ix], 1, (ix >= T1H) ? 400 : 600, r);
   if(n < 60) { gT[ix].ok = false; return false; }
   double c[], a[], b[], e[], rs[];
   ArrayResize(c, n);
   for(int i = 0; i < n; i++) c[i] = r[i].close;
   TfData t;
   ZeroMemory(t);
   double e7[], e21[], e200[];
   EmaArr(c, n, 7, e7);     t.e7 = e7[n - 1];
   EmaArr(c, n, 21, e21);   t.e21 = e21[n - 1];
   EmaArr(c, n, 50, a);     t.e50 = a[n - 1];
   EmaArr(c, n, 200, e200); t.e200 = e200[n - 1];
   EmaArr(c, n, 12, a);
   EmaArr(c, n, 26, b);
   for(int i = 0; i < n; i++) a[i] -= b[i];
   EmaArr(a, n, 9, e);      t.macd = a[n - 1]; t.sig = e[n - 1];
   RsiArr(c, n, 14, rs);    t.rsi = rs[n - 1];
   double kk[5];
   for(int q = 0; q < 5; q++)
   {
      double lo = 101.0, hi = -1.0;
      for(int z = 0; z < 14; z++) { lo = MathMin(lo, rs[n - 1 - q - z]); hi = MathMax(hi, rs[n - 1 - q - z]); }
      kk[q] = (hi > lo) ? 100.0 * (rs[n - 1 - q] - lo) / (hi - lo) : 50.0;
   }
   t.k = (kk[0] + kk[1] + kk[2]) / 3.0;
   t.d = (t.k + (kk[1] + kk[2] + kk[3]) / 3.0 + (kk[2] + kk[3] + kk[4]) / 3.0) / 3.0;
   RsiArr(c, n, 7, a);
   int sep = 0;
   t.div7 = Diverg(r, a, n, 10, 5, 50, sep);
   double s = 0.0;
   for(int i = n - 14; i < n; i++) s += MathMax(r[i].high, r[i - 1].close) - MathMin(r[i].low, r[i - 1].close);
   t.atr = s / 14.0;
   StructCalc(r, n, t);
   int ed = Sgn(t.e7 - t.e21);
   t.dir = (t.st == 0) ? ed : ((t.st == ed) ? ed : 0);
   t.bar = bt;
   t.ok = (t.atr > 0.0);
   gT[ix] = t;
   if(ix == T1M || ix == T5M || ix == T15M)
   {
      int keep = MathMin(n, 320);
      MqlRates w[];
      ArrayResize(w, keep);
      for(int i = 0; i < keep; i++) w[i] = r[n - 1 - i];
      if(ix == T5M)  { ArrayResize(m5, keep);  for(int i = 0; i < keep; i++) m5[i] = w[i];  n5 = keep; }
      if(ix == T15M) { ArrayResize(m15, keep); for(int i = 0; i < keep; i++) m15[i] = w[i]; n15 = keep; }
      if(ix == T1M)
      {
         ArrayResize(m1, keep); ArrayResize(aE7, keep); ArrayResize(aE21, keep); ArrayResize(aE200, keep); ArrayResize(aRsi, keep);
         for(int i = 0; i < keep; i++)
         {
            m1[i] = w[i]; aE7[i] = e7[n - 1 - i]; aE21[i] = e21[n - 1 - i]; aE200[i] = e200[n - 1 - i]; aRsi[i] = rs[n - 1 - i];
         }
         n1 = keep;
      }
   }
   return t.ok;
}

double A1()  { return gT[T1M].atr; }
double A5()  { return gT[T5M].atr; }
double A15() { return gT[T15M].atr; }
double DcaUsd() { return gBtc ? InpDcaBtc : InpDcaGold; } // the step input of this chart's symbol (0 = auto)
double DcaStep() // price distance between DCA legs
{
   double s = (DcaUsd() > 0.0) ? DcaUsd() : InpDcaStep * A15();
   return MathMax(s, 3.0 * (gAsk - gBid)); // never closer than 3 spreads
}
bool   DdOn() { return (InpEqStop > 0.0 || InpMaxDDMoney > 0.0); }
double DdLimit() // equity at which the equity stop fires (the tighter of % and $)
{
   double lim = -DBL_MAX;
   if(InpEqStop > 0.0) lim = gRef * (1.0 - InpEqStop / 100.0);
   if(InpMaxDDMoney > 0.0) lim = MathMax(lim, gRef - InpMaxDDMoney);
   return lim;
}
//--- fast mode: the same rules, quicker
double TrailStartM() { return InpFast ? 1.0 : InpTrailStart; }     // trail starts at this profit (x ATR M1)
double BasketTPm()   { return InpFast ? 0.7 : InpBasketTP; }       // basket trail starts at this profit (x ATR M5)
int    BeLegs()      { return InpFast ? 3 : InpBeLegs; }           // from this many legs: close at a small profit
int    RecLegs()     { return InpFast ? 2 : InpRecLegs; }          // recovery from this many legs
double RecPct()      { return InpFast ? 100.0 : InpRecPct; }       // part of new profit that closes old losers
double DdNow()       { return (gRef > 0.0) ? (gRef - AccountInfoDouble(ACCOUNT_EQUITY)) / gRef : 0.0; }

//+------------------------------------------------------------------+
//| candle patterns (series arrays)                                   |
//+------------------------------------------------------------------+
int Engulf(const MqlRates &r[], int i)
{
   if(r[i].close > r[i].open && r[i + 1].close < r[i + 1].open && r[i].close >= r[i + 1].open && r[i].open <= r[i + 1].close) return 1;
   if(r[i].close < r[i].open && r[i + 1].close > r[i + 1].open && r[i].close <= r[i + 1].open && r[i].open >= r[i + 1].close) return -1;
   return 0;
}
int PinBar(const MqlRates &r[], int i, double atr)
{
   double rg = r[i].high - r[i].low, body = MathAbs(r[i].close - r[i].open);
   if(rg < 0.5 * atr || rg <= 0.0) return 0;
   double up = r[i].high - MathMax(r[i].close, r[i].open), dn = MathMin(r[i].close, r[i].open) - r[i].low;
   if(dn >= 2.0 * body && dn > 2.0 * up && r[i].close > r[i].low + 0.6 * rg) return 1;
   if(up >= 2.0 * body && up > 2.0 * dn && r[i].close < r[i].high - 0.6 * rg) return -1;
   return 0;
}
int RejDir(const MqlRates &r[], int i, double atr) { int p = PinBar(r, i, atr); return (p != 0) ? p : Engulf(r, i); }
int StrongBar(const MqlRates &r[], int i, double atr)
{
   double rg = r[i].high - r[i].low, b = r[i].close - r[i].open;
   if(rg < atr || MathAbs(b) < 0.6 * rg) return 0;
   return Sgn(b);
}
int Fvg(const MqlRates &r[], int i, double &top, double &bot) // 3 candles i+2, i+1, i
{
   if(r[i].low > r[i + 2].high)  { top = r[i].low; bot = r[i + 2].high; return 1; }
   if(r[i].high < r[i + 2].low)  { top = r[i + 2].low; bot = r[i].high; return -1; }
   return 0;
}
// swings of a series array, newest first
int Swings(const MqlRates &r[], int n, bool hi, int want, double &px[], int &ix[])
{
   int c = 0;
   for(int j = FR; j + FR < n && c < want; j++)
   {
      bool f = true;
      for(int k = 1; k <= FR && f; k++)
      {
         if(hi) { if(r[j].high < r[j - k].high || r[j].high <= r[j + k].high) f = false; }
         else   { if(r[j].low > r[j - k].low || r[j].low >= r[j + k].low) f = false; }
      }
      if(f) { px[c] = hi ? r[j].high : r[j].low; ix[c] = j; c++; }
   }
   return c;
}
// the last closed candle closes through the last swing
int BreakDir(const MqlRates &r[], int n, double &lvl)
{
   double p[1];
   int x[1];
   if(Swings(r, n, true, 1, p, x) > 0 && r[0].close > p[0] && r[1].close <= p[0]) { lvl = p[0]; return 1; }
   if(Swings(r, n, false, 1, p, x) > 0 && r[0].close < p[0] && r[1].close >= p[0]) { lvl = p[0]; return -1; }
   return 0;
}

//+------------------------------------------------------------------+
//| zones: High/Low/Open/Close of closed Y, 6M, 3M, M, W, 3D, D       |
//+------------------------------------------------------------------+
void AddZone(double px, int tier, string nm)
{
   if(px <= 0.0 || gZn >= 32) return;
   gZ[gZn].px = px; gZ[gZn].tier = tier; gZ[gZn].nm = nm;
   gZn++;
}
void AddHloc(const MqlRates &r[], int a, int b, int tier, string nm) // r oldest first, a..b
{
   double hi = r[a].high, lo = r[a].low;
   for(int i = a; i <= b; i++) { hi = MathMax(hi, r[i].high); lo = MathMin(lo, r[i].low); }
   AddZone(hi, tier, nm + " H");
   AddZone(lo, tier, nm + " L");
   AddZone(r[a].open, tier, nm + " O");
   AddZone(r[b].close, tier, nm + " C");
}
void BuildZones()
{
   gZn = 0;
   MqlRates r[];
   int n = CopyRates(_Symbol, PERIOD_MN1, 1, 25, r);
   if(n > 0)
   {
      datetime cur = iTime(_Symbol, PERIOD_MN1, 0);
      MqlDateTime d;
      TimeToStruct(cur, d);
      int cm = d.year * 12 + d.mon - 1; // running month number
      int len[3] = {12, 6, 3};
      string nm[3] = {"Y", "6M", "3M"};
      for(int g = 0; g < 3; g++)
      {
         int en = (cm / len[g]) * len[g] - 1, st = en - len[g] + 1; // last closed calendar block
         int a = -1, b = -1, c = 0;
         for(int i = 0; i < n; i++)
         {
            TimeToStruct(r[i].time, d);
            int m = d.year * 12 + d.mon - 1;
            if(m < st || m > en) continue;
            if(a < 0) a = i;
            b = i;
            c++;
         }
         if(c == len[g]) AddHloc(r, a, b, g, nm[g]);
      }
      AddHloc(r, n - 1, n - 1, 3, "M");
   }
   n = CopyRates(_Symbol, PERIOD_W1, 1, 1, r);
   if(n == 1) { AddHloc(r, 0, 0, 4, "W"); gWeekPrevC = r[0].close; }
   n = CopyRates(_Symbol, PERIOD_D1, 1, 3, r);
   if(n == 3) AddHloc(r, 0, 2, 5, "3D");
   if(n > 0)
   {
      AddHloc(r, n - 1, n - 1, 6, "D");
      double h = r[n - 1].high, l = r[n - 1].low, c = r[n - 1].close;
      gPivP = (h + l + c) / 3.0;
      gPivR[0] = 2.0 * gPivP - l; gPivS[0] = 2.0 * gPivP - h;
      gPivR[1] = gPivP + (h - l); gPivS[1] = gPivP - (h - l);
      gPivR[2] = h + 2.0 * (gPivP - l); gPivS[2] = l - 2.0 * (h - gPivP);
   }
   gDayOpen  = iOpen(_Symbol, PERIOD_D1, 0);
   gWeekOpen = iOpen(_Symbol, PERIOD_W1, 0);
   gMonOpen  = iOpen(_Symbol, PERIOD_MN1, 0);
}

double ZoneW() { return 0.25 * A15(); } // half width of a zone

double ZoneLvl(int tier, int k) // k: 0 high, 1 low, 2 open, 3 close
{
   int c = 0;
   for(int i = 0; i < gZn; i++) if(gZ[i].tier == tier) { if(c == k) return gZ[i].px; c++; }
   return 0.0;
}

// a price range touches a HLOC zone of tier a..b
int ZoneAt(double lo, double hi, int a, int b)
{
   double w = ZoneW();
   for(int i = 0; i < gZn; i++)
      if(gZ[i].tier >= a && gZ[i].tier <= b && Hit(lo, hi, gZ[i].px - w, gZ[i].px + w)) return i;
   return -1;
}
bool VwPocAt(double lo, double hi, string &nm)
{
   double w = ZoneW();
   if(gVwap > 0.0 && Hit(lo, hi, gVwap - w, gVwap + w)) { nm = "VWAP"; return true; }
   if(gPoc > 0.0 && Hit(lo, hi, gPoc - w, gPoc + w))    { nm = "POC"; return true; }
   if(gPocY > 0.0 && Hit(lo, hi, gPocY - w, gPocY + w)) { nm = "POC-Y"; return true; }
   return false;
}
bool SesAt(double lo, double hi)
{
   double w = ZoneW();
   if(gSesLast < 0) return false;
   return Hit(lo, hi, gSesH[gSesLast] - w, gSesH[gSesLast] + w) || Hit(lo, hi, gSesL[gSesLast] - w, gSesL[gSesLast] + w);
}
// distance to the next zone beyond px in direction dir (0 = none)
double NextZoneDist(int dir, double px, double minD, int a, int b)
{
   double best = 0.0;
   for(int i = 0; i < gZn; i++)
   {
      if(gZ[i].tier < a || gZ[i].tier > b) continue;
      double d = dir * (gZ[i].px - px);
      if(d >= minD && (best == 0.0 || d < best)) best = d;
   }
   return best;
}

//+------------------------------------------------------------------+
//| VWAP and volume profile of the server day (tick volume)           |
//+------------------------------------------------------------------+
void VpAdd(const MqlRates &b)
{
   int day = (int)((long)b.time / 86400);
   if(day != gVday)
   {
      gPocY = gPoc;
      gVday = day;
      gVpv = 0.0; gVpv2 = 0.0; gVv = 0.0; gPoc = 0.0;
      ArrayInitialize(gVp, 0.0);
      gVpBin  = MathMax(b.open * 0.0001, gTs);          // 0.01% of the price per bin: 20% above and below the open
      gVpBase = b.open - gVpBin * VPB / 2;
   }
   double v = (double)MathMax(b.tick_volume, 1), tp = (b.high + b.low + b.close) / 3.0;
   gVpv += tp * v; gVpv2 += tp * tp * v; gVv += v;
   int i0 = (int)MathFloor((b.low - gVpBase) / gVpBin), i1 = (int)MathFloor((b.high - gVpBase) / gVpBin);
   i0 = (int)MathMax(0, MathMin(VPB - 1, i0));
   i1 = (int)MathMax(i0, MathMin(VPB - 1, i1));
   for(int i = i0; i <= i1; i++) gVp[i] += v / (i1 - i0 + 1);
   gVwap = gVpv / gVv;
   gVsd  = MathSqrt(MathMax(gVpv2 / gVv - gVwap * gVwap, 0.0));
   for(int i = 19; i > 0; i--) gVwHist[i] = gVwHist[i - 1];
   gVwHist[0] = gVwap;
}
void VpPoc()
{
   int best = 0;
   for(int i = 1; i < VPB; i++) if(gVp[i] > gVp[best]) best = i;
   gPoc = (gVp[best] > 0.0) ? gVpBase + (best + 0.5) * gVpBin : 0.0;
}
void VpUpdate()
{
   if(n1 <= 0) return;
   MqlRates r[];
   if(gVlast == 0) // first run: yesterday and today
   {
      int n = CopyRates(_Symbol, PERIOD_M1, 1, 2880, r);
      int day0 = (n > 0) ? (int)((long)r[n - 1].time / 86400) : 0;
      for(int i = 0; i < n; i++)
      {
         int d = (int)((long)r[i].time / 86400);
         if(d < day0 - 3) continue;
         if(d != gVday && gVday >= 0) VpPoc();
         VpAdd(r[i]);
         gVlast = r[i].time;
      }
   }
   else
   {
      int cnt = 0;
      while(cnt < n1 && m1[cnt].time > gVlast) cnt++;
      for(int i = cnt - 1; i >= 0; i--)
      {
         if((int)((long)m1[i].time / 86400) != gVday) VpPoc();
         VpAdd(m1[i]);
         gVlast = m1[i].time;
      }
   }
   VpPoc();
}

//+------------------------------------------------------------------+
//| sessions in GMT: Asia 0-7, London 7-12, New York 12-21            |
//+------------------------------------------------------------------+
void BuildSessions()
{
   int a[3] = {0, 7, 12}, b[3] = {7, 12, 21};
   MqlRates r[];
   int n = CopyRates(_Symbol, PERIOD_M5, 1, 576, r);
   if(n < 1) return;
   datetime g = ToGmt(r[n - 1].time + 300);
   gSesLast = -1;
   for(int s = 0; s < 3; s++)
   {
      datetime day = g - (datetime)((long)g % 86400);
      gSesH[s] = 0.0; gSesL[s] = 0.0; gSesE[s] = 0;
      for(int back = 0; back < 5 && gSesH[s] == 0.0; back++)
      {
         datetime f = day - back * 86400 + a[s] * 3600, t = day - back * 86400 + b[s] * 3600;
         if(t > g) continue;
         for(int i = 0; i < n; i++)
         {
            datetime x = ToGmt(r[i].time);
            if(x < f || x >= t) continue;
            if(gSesH[s] == 0.0) { gSesH[s] = r[i].high; gSesL[s] = r[i].low; }
            gSesH[s] = MathMax(gSesH[s], r[i].high);
            gSesL[s] = MathMin(gSesL[s], r[i].low);
         }
         if(gSesH[s] > 0.0) gSesE[s] = t;
      }
      if(gSesH[s] > 0.0 && (gSesLast < 0 || gSesE[s] > gSesE[gSesLast])) gSesLast = s;
   }
}

//+------------------------------------------------------------------+
//| sideways votes (0-7) on M1, learning only                         |
//+------------------------------------------------------------------+
double CalcAdx()
{
   int n = MathMin(n1 - 1, 150);
   if(n < 40) return 0.0;
   double tr = 0.0, pd = 0.0, md = 0.0, adx = 0.0;
   int c = 0;
   for(int i = n - 1; i >= 0; i--)
   {
      double up = m1[i].high - m1[i + 1].high, dn = m1[i + 1].low - m1[i].low;
      double p = (up > dn && up > 0.0) ? up : 0.0, m = (dn > up && dn > 0.0) ? dn : 0.0;
      double t = MathMax(m1[i].high, m1[i + 1].close) - MathMin(m1[i].low, m1[i + 1].close);
      tr += (t - tr) / 14.0; pd += (p - pd) / 14.0; md += (m - md) / 14.0;
      c++;
      if(c < 14 || tr <= 0.0 || pd + md <= 0.0) continue;
      double dx = 100.0 * MathAbs(pd - md) / (pd + md);
      adx += (dx - adx) / 14.0;
   }
   return adx;
}
void CalcBands()
{
   double wid[100], cur = 0.0;
   int less = 0, tot = 0;
   for(int q = 0; q < 100 && q + 20 <= n1; q++)
   {
      double s = 0.0, s2 = 0.0;
      for(int i = q; i < q + 20; i++) s += m1[i].close;
      s /= 20.0;
      for(int i = q; i < q + 20; i++) s2 += (m1[i].close - s) * (m1[i].close - s);
      double sd = MathSqrt(s2 / 20.0);
      wid[q] = sd;
      if(q == 0) { gBbM = s; gBbU = s + 2.0 * sd; gBbL = s - 2.0 * sd; cur = sd; }
      tot++;
      if(wid[q] < cur) less++;
   }
   gBbRank = (tot > 0) ? (double)less / tot : 1.0;
}
int CalcVotes()
{
   if(n1 < 60) return 0;
   int v = 0;
   double atr = A1();
   if(gAdx < 20.0) v++;
   double tr = 0.0, hi = m1[0].high, lo = m1[0].low;
   for(int i = 0; i < 14; i++)
   {
      tr += MathMax(m1[i].high, m1[i + 1].close) - MathMin(m1[i].low, m1[i + 1].close);
      hi = MathMax(hi, m1[i].high); lo = MathMin(lo, m1[i].low);
   }
   if(hi > lo && tr > 0.0 && 100.0 * MathLog10(tr / (hi - lo)) / MathLog10(14.0) > 61.8) v++;
   double path = 0.0;
   for(int i = 0; i < 20; i++) path += MathAbs(m1[i].close - m1[i + 1].close);
   if(path > 0.0 && MathAbs(m1[0].close - m1[20].close) / path < 0.25) v++;
   int cr = 0, vc = 0;
   for(int i = 0; i < 20; i++)
   {
      if((aE7[i] - aE21[i]) * (aE7[i + 1] - aE21[i + 1]) < 0.0) cr++;
      if(gVwap > 0.0 && (m1[i].close - gVwap) * (m1[i + 1].close - gVwap) < 0.0) vc++;
   }
   if(cr >= 3 || MathAbs(aE7[0] - aE21[0]) < 0.15 * atr) v++;
   if(gT[T1M].st == 0) v++;
   if(gBbRank <= 0.20) v++;
   if(vc >= 4 && MathAbs(gVwHist[0] - gVwHist[19]) < 0.5 * atr) v++;
   return v;
}

//+------------------------------------------------------------------+
//| the 30 strategies: signals (they open trades when InpStrat > 0)   |
//+------------------------------------------------------------------+
void Sig(int k, int dir)
{
   if(dir == 0 || k < 0 || k >= NSTR) return;
   gSig[k][Ix(dir)] = m1[0].time;
}
int SigDir(int k) // the newest live signal of a strategy
{
   datetime b = gSig[k][0], s = gSig[k][1];
   bool fb = Fresh(b, SIG_LIFE), fs = Fresh(s, SIG_LIFE);
   if(fb && (!fs || b > s)) return 1;
   if(fs && (!fb || s > b)) return -1;
   return 0;
}
void Sweep(int k, double hi, double lo) // wick through the level, close back inside
{
   if(lo > 0.0 && m1[0].low < lo && m1[0].close > lo && m1[1].close > lo) gSwT[k][0] = m1[0].time;
   if(hi > 0.0 && m1[0].high > hi && m1[0].close < hi && m1[1].close < hi) gSwT[k][1] = m1[0].time;
}
bool Swept(int k, int dir, int minutes) { return Fresh(gSwT[k][Ix(dir)], minutes * 60); }

void Detect(bool newM5)
{
   if(n1 < 120 || n5 < 60) return;
   double a1 = A1(), a5 = A5(), c0 = m1[0].close;
   datetime now = m1[0].time;
   double top = 0.0, bot = 0.0, lv = 0.0;
   int rej = RejDir(m1, 0, a1), strong = StrongBar(m1, 0, a1), eng = Engulf(m1, 0), pin = PinBar(m1, 0, a1);
   int mn = 0;

   //--- shared memory: sweeps, gaps, breaks, order blocks
   Sweep(0, gSesH[0], gSesL[0]);                                       // Asia
   if(gSesLast >= 0) Sweep(1, gSesH[gSesLast], gSesL[gSesLast]);       // last session
   Sweep(2, ZoneLvl(6, 0), ZoneLvl(6, 1));                             // D
   Sweep(3, ZoneLvl(5, 0), ZoneLvl(5, 1));                             // 3D
   Sweep(4, ZoneLvl(4, 0), ZoneLvl(4, 1));                             // W
   for(int i = 0; i < gZn; i++) if(gZ[i].tier <= 2) Sweep(5, gZ[i].px, gZ[i].px); // 3M, 6M, Y
   double ph[6], pl[6];
   int xh[6], xl[6];
   int nh = Swings(m1, n1, true, 6, ph, xh), nl = Swings(m1, n1, false, 6, pl, xl);
   for(int i = 1; i < nh; i++) if(MathAbs(ph[i] - ph[i - 1]) < 0.15 * a1) { Sweep(6, MathMax(ph[i], ph[i - 1]), 0.0); break; }
   for(int i = 1; i < nl; i++) if(MathAbs(pl[i] - pl[i - 1]) < 0.15 * a1) { Sweep(6, 0.0, MathMin(pl[i], pl[i - 1])); break; }

   int fv = Fvg(m1, 0, top, bot);
   int mid = StrongBar(m1, 1, a1);
   if(fv != 0 && mid == fv)
   {
      int q = Ix(fv);
      int o = Ix(-fv);
      // balanced price range: a fresh opposite gap overlaps this one
      if(Fresh(gFvgT[o], 30 * 60) && Hit(bot, top, gFvgBot[o], gFvgTop[o]) && gBias != 0) Sig(24, gBias);
      gFvgT[q] = now; gFvgTop[q] = top; gFvgBot[q] = bot;
      // order block: last opposite candle before the move
      for(int i = 2; i < 8; i++)
         if(Sgn(m1[i].close - m1[i].open) == -fv) { gObTop[q] = m1[i].high; gObBot[q] = m1[i].low; gObT[q] = now; break; }
   }
   for(int s = 0; s < 2; s++) // a strong candle through an opposite gap turns it (inversion gap)
   {
      int o = 1 - s, d = Sd(s);
      if(strong == d && Fresh(gFvgT[o], 60 * 60) && gFvgT[o] < now && ((d > 0) ? c0 > gFvgTop[o] : c0 < gFvgBot[o]))
      { gIfT[s] = now; gIfTop[s] = gFvgTop[o]; gIfBot[s] = gFvgBot[o]; gFvgT[o] = 0; }
   }
   int ms = BreakDir(m1, n1, lv);
   if(ms != 0)
   {
      int q = Ix(ms);
      gMssT[q] = now; gMssLvl[q] = lv;
      // mitigation block: the last swing did not make a new extreme before the break
      bool fail = (ms > 0) ? (nl >= 2 && pl[0] > pl[1]) : (nh >= 2 && ph[0] < ph[1]);
      if(fail)
         for(int i = 1; i < 12; i++)
            if(Sgn(m1[i].close - m1[i].open) == -ms) { gMbTop[q] = m1[i].high; gMbBot[q] = m1[i].low; gMbT[q] = now; break; }
   }
   if(newM5)
   {
      int b5 = BreakDir(m5, n5, lv);
      if(b5 != 0) { gB5T[Ix(b5)] = now; gB5Lvl[Ix(b5)] = lv; }
      int s5 = StrongBar(m5, 0, a5); // strong M5 close through a HLOC level (role reversal)
      if(s5 != 0)
         for(int i = 0; i < gZn; i++)
         {
            if(gZ[i].tier < 4) continue;
            if(s5 * (m5[0].close - gZ[i].px) > 0.0 && s5 * (m5[1].close - gZ[i].px) <= 0.0)
            { gBrkT[Ix(s5)] = now; gBrkLvl[Ix(s5)] = gZ[i].px; break; }
         }
      if(s5 != 0) // strong M5 close through a W / M / 3M / 6M / Y level (smart hedge)
         for(int i = 0; i < gZn; i++)
         {
            if(gZ[i].tier > 4) continue;
            if(s5 * (m5[0].close - gZ[i].px) > 0.0 && s5 * (m5[1].close - gZ[i].px) <= 0.0)
            { gMajT[Ix(s5)] = now; gMajLvl[Ix(s5)] = gZ[i].px; break; }
         }
      // accumulation: 12 quiet M5 candles
      double h = m5[0].high, l = m5[0].low;
      for(int i = 0; i < 12; i++) { h = MathMax(h, m5[i].high); l = MathMin(l, m5[i].low); }
      if(h - l < 3.0 * a5) { gAccT = now; gAccH = h; gAccL = l; }
      // inside-bar compression: 2-3 candles inside the mother candle, false break, close through the other side
      for(int k = 3; k <= 5; k++)
      {
         double mh = m5[k].high, ml = m5[k].low;
         bool ins = (m5[k - 1].high <= mh && m5[k - 1].low >= ml && m5[k - 2].high <= mh && m5[k - 2].low >= ml);
         if(!ins || ZoneAt(ml, mh, 5, 6) < 0) continue;
         bool lowSw = false, hiSw = false;
         for(int i = 1; i <= k - 3; i++) { if(m5[i].low < ml) lowSw = true; if(m5[i].high > mh) hiSw = true; }
         if(m5[0].low < ml) lowSw = true;
         if(m5[0].high > mh) hiSw = true;
         if(lowSw && m5[0].close > mh) Sig(26, 1);
         if(hiSw && m5[0].close < ml) Sig(26, -1);
      }
   }

   //--- regime
   bool flat200 = (n1 > 21 && MathAbs(aE200[0] - aE200[20]) < 0.5 * a1);
   bool range = (gAdx < 20.0 && flat200);
   datetime gm = ToGmt(now);
   int ny = NyHour(gm, mn), ld = LdnHour(gm, mn), ldM = mn;
   int dayN = (int)((long)gm / 86400);
   if(ld == 8 && ldM < 30) // first 30 minutes of London
   {
      if(gJudasDay != dayN) { gJudasDay = dayN; gJudasH = m1[0].high; gJudasL = m1[0].low; }
      gJudasH = MathMax(gJudasH, m1[0].high); gJudasL = MathMin(gJudasL, m1[0].low);
   }
   int h1 = gT[T1H].dir;
   double legS = gT[T1H].strong, legW = gT[T1H].weak;

   for(int s = 0; s < 2; s++)
   {
      int d = Sd(s);
      bool trig = (rej == d);
      // 0 MASTER: sweep -> displacement gap -> structure shift -> rejection, all within 60 minutes
      datetime sw = (datetime)MathMax((long)gSwT[2][s], MathMax((long)gSwT[3][s], (long)gSwT[4][s]));
      if(Fresh(sw, 3600) && gFvgT[s] >= sw && gMssT[s] >= sw && trig && ZoneAt(m1[0].low, m1[0].high, 0, 6) >= 0) Sig(0, d);
      // 1 S1 EMA pullback continuation
      if(d * (m1[1].close - aE200[1]) > 0.0 && d * (aE21[1] - aE200[1]) > 0.0 && m1[1].low <= aE21[1] && m1[1].high >= aE21[1] &&
         ((d > 0) ? m1[0].high > m1[1].high : m1[0].low < m1[1].low)) Sig(1, d);
      // 2 S2 last-session sweep + reversal candle
      if(Swept(1, d, 5) && trig) Sig(2, d);
      // 3 S4 VWAP mean reversion
      if(range && gVsd > 0.0 && strong == d)
         for(int i = 1; i < 10; i++) if(d * (gVwap - m1[i].close) > 2.0 * gVsd) { Sig(3, d); break; }
      // 4 S5 Bollinger squeeze breakout
      if(gBbRank <= 0.35 && strong == d && ((d > 0) ? c0 > gBbU : c0 < gBbL) &&
         MathAbs(c0 - m1[0].open) > 0.5 * (m1[0].high - m1[0].low)) Sig(4, d);
      // 6 S7 and 25 I-16: role reversal on M5 / D, 3D, W levels
      if(Fresh(gBrkT[s], 100 * 60) && gBrkT[s] < now)
      {
         double w = ZoneW(), L = gBrkLvl[s];
         if(newM5 && Hit(m5[0].low, m5[0].high, L - w, L + w) && RejDir(m5, 0, a5) == d && d * (m5[0].close - L) > 0.0) Sig(6, d);
         if(Hit(m1[0].low, m1[0].high, L - w, L + w) && trig && d * (c0 - L) > 0.0) Sig(25, d);
      }
      // 7 S8 quiet base + 1.8 ATR expansion body in the busy hours
      if(d * (c0 - m1[0].open) >= 1.8 * a1)
      {
         double h = m1[1].high, l = m1[1].low;
         for(int i = 1; i <= 12; i++) { h = MathMax(h, m1[i].high); l = MathMin(l, m1[i].low); }
         MqlDateTime t;
         TimeToStruct(gm, t);
         if(h - l < 2.5 * a1 && ((t.hour >= 7 && t.hour < 10) || (t.hour >= 12 && t.hour < 16))) Sig(7, d);
      }
      // 8 S9 H1 zone + M1 trigger
      if(h1 == d && d * (gT[T1H].e50 - gT[T1H].e200) > 0.0)
      {
         double za = MathMin(gT[T1H].e21, gT[T1H].e50), zb = MathMax(gT[T1H].e21, gT[T1H].e50);
         bool inZ = Hit(m1[0].low, m1[0].high, za, zb);
         double leg = legW - legS;
         double f1 = legW - 0.5 * leg, f2 = legW - 0.618 * leg;
         if(Hit(m1[0].low, m1[0].high, MathMin(f1, f2), MathMax(f1, f2))) inZ = true;
         if(inZ && (eng == d || ms == d)) Sig(8, d);
      }
      // 9 S10 range extreme
      if(range && ((d > 0) ? (c0 < gBbL && aRsi[0] < 25.0) : (c0 > gBbU && aRsi[0] > 75.0))) Sig(9, d);
      // 10 I-1 Asian range sweep
      if(gSwT[0][s] == now) Sig(10, d);
      // 11 I-2 Judas swing: first 30 minutes of London went the wrong way through the D or W open
      if(gJudasDay == dayN && ((ld == 8 && ldM >= 30) || ld == 9) && ms == d)
      {
         bool dO = (d > 0) ? (gJudasL < gDayOpen && c0 > gDayOpen) : (gJudasH > gDayOpen && c0 < gDayOpen);
         bool wO = (d > 0) ? (gJudasL < gWeekOpen && c0 > gWeekOpen) : (gJudasH > gWeekOpen && c0 < gWeekOpen);
         if(dO || wO) Sig(11, d);
      }
      // 12 I-3 New York 10-11 h: half of a fresh gap near D / 3D
      if(ny == 10 && Fresh(gFvgT[s], 30 * 60) && gFvgT[s] < now)
      {
         double ce = (gFvgTop[s] + gFvgBot[s]) / 2.0;
         if(Hit(m1[0].low, m1[0].high, ce, ce) && ZoneAt(gFvgBot[s] - a5, gFvgTop[s] + a5, 5, 6) >= 0) Sig(12, d);
      }
      // 13 I-4 daily sweep + engulfing, 15 I-6 weekly sweep + pin bar
      if(Swept(2, d, 15) && eng == d) Sig(13, d);
      if(Swept(4, d, 15) && pin == d) Sig(15, d);
      // 14 I-5 3D sweep, M5 shift, retest of the broken level
      if(Swept(3, d, 120) && gB5T[s] >= gSwT[3][s] && gB5T[s] < now && Hit(m1[0].low, m1[0].high, gB5Lvl[s], gB5Lvl[s]) &&
         d * (c0 - gB5Lvl[s]) > 0.0) Sig(14, d);
      // 16 I-7 monthly open magnet
      if(gMonOpen > 0.0 && d * (gMonOpen - c0) > 2.0 * A15() && (Swept(2, d, 30) || Swept(3, d, 30)) && ms == d) Sig(16, d);
      // 17 I-8 macro level sweep + engulfing
      if(Swept(5, d, 30) && eng == d) Sig(17, d);
      // 18 I-9 OTE of the last M5 leg on a W / D level
      if(gT[T5M].st == d)
      {
         double leg = gT[T5M].weak - gT[T5M].strong;
         double o1 = gT[T5M].weak - 0.618 * leg, o2 = gT[T5M].weak - 0.786 * leg;
         if(Hit(m1[0].low, m1[0].high, MathMin(o1, o2), MathMax(o1, o2)) &&
            (ZoneAt(MathMin(o1, o2), MathMax(o1, o2), 4, 4) >= 0 || ZoneAt(MathMin(o1, o2), MathMax(o1, o2), 6, 6) >= 0)) Sig(18, d);
      }
      // 19 I-10 order block retest near D / 3D
      if(Fresh(gObT[s], 90 * 60) && now - gObT[s] >= 120 && Hit(m1[0].low, m1[0].high, gObBot[s], gObTop[s]) &&
         d * (c0 - ((d > 0) ? gObTop[s] : gObBot[s])) > 0.0 && ZoneAt(gObBot[s], gObTop[s], 5, 6) >= 0) Sig(19, d);
      // 20 I-11 inversion gap retest
      if(Fresh(gIfT[s], 60 * 60) && gIfT[s] < now && Hit(m1[0].low, m1[0].high, gIfBot[s], gIfTop[s]) &&
         d * (c0 - ((d > 0) ? gIfBot[s] : gIfTop[s])) > 0.0) Sig(20, d);
      // 21 I-12 equal highs / lows sweep near D / W
      if(gSwT[6][s] == now && (ZoneAt(m1[0].low, m1[0].high, 4, 4) >= 0 || ZoneAt(m1[0].low, m1[0].high, 6, 6) >= 0)) Sig(21, d);
      // 22 I-13 mitigation block touch
      if(Fresh(gMbT[s], 60 * 60) && now - gMbT[s] >= 120 && Hit(m1[0].low, m1[0].high, gMbBot[s], gMbTop[s])) Sig(22, d);
      // 23 I-14 accumulation, wick through the day open, distribution candle
      if(Fresh(gAccT, 90 * 60) && strong == d && gDayOpen > 0.0)
      {
         double ext = (d > 0) ? m1[0].low : m1[0].high;
         for(int i = 1; i < 30; i++) ext = (d > 0) ? MathMin(ext, m1[i].low) : MathMax(ext, m1[i].high);
         if(d * (gDayOpen - ext) > 0.0 && d * (c0 - gDayOpen) > 0.0 && ((d > 0) ? ext < gAccL : ext > gAccH)) Sig(23, d);
      }
      // 28 I-19 new week opening gap fill
      if(gWeekPrevC > 0.0 && gWeekOpen > 0.0 && MathAbs(gWeekOpen - gWeekPrevC) > a5)
      {
         double gl = MathMin(gWeekOpen, gWeekPrevC), gh = MathMax(gWeekOpen, gWeekPrevC);
         if(trig && ((d > 0) ? (c0 < gl && gl - c0 < 6.0 * a5) : (c0 > gh && c0 - gh < 6.0 * a5))) Sig(28, d);
      }
      // 29 I-20 sweep in the discount (buy) / premium (sell) half of the D, 3D or W range
      for(int k = 2; k <= 4; k++)
      {
         int tier = (k == 2) ? 6 : ((k == 3) ? 5 : 4);
         double eq = (ZoneLvl(tier, 0) + ZoneLvl(tier, 1)) / 2.0;
         if(gSwT[k][s] == now && d * (eq - c0) > 0.0) Sig(29, d);
      }
   }
   // 5 S6 RSI(14) divergence + break of the swing between the two extremes
   {
      MqlRates o[];
      double rs[];
      int n = MathMin(n1, 120);
      ArrayResize(o, n);
      ArrayResize(rs, n);
      for(int i = 0; i < n; i++) { o[i] = m1[n - 1 - i]; rs[i] = aRsi[n - 1 - i]; }
      int sep = 0, dv = Diverg(o, rs, n, 20, 5, 50, sep);
      if(dv != 0 && ms == dv) Sig(5, dv);
   }
   // 27 I-18 SMT: the sister symbol does not confirm the new extreme
   if(gSmt != "" && ms != 0)
   {
      MqlRates q[];
      int n = CopyRates(gSmt, PERIOD_M1, 1, 60, q); // oldest first
      if(n == 60 && MathAbs((long)q[59].time - (long)now) <= 120)
      {
         double g1 = m1[0].high, g0 = m1[30].high, l1 = m1[0].low, l0 = m1[30].low;
         double x1 = q[59].high, x0 = q[29].high, y1 = q[59].low, y0 = q[29].low;
         for(int i = 0; i < 30; i++)
         {
            g1 = MathMax(g1, m1[i].high); g0 = MathMax(g0, m1[30 + i].high); l1 = MathMin(l1, m1[i].low); l0 = MathMin(l0, m1[30 + i].low);
            x1 = MathMax(x1, q[59 - i].high); x0 = MathMax(x0, q[29 - i].high); y1 = MathMin(y1, q[59 - i].low); y0 = MathMin(y0, q[29 - i].low);
         }
         if(ms < 0 && g1 > g0 && x1 < x0) Sig(27, -1);
         if(ms > 0 && l1 < l0 && y1 > y0) Sig(27, 1);
      }
   }
}

// every tag's opinion now: 1 buy, -1 sell, 0 none
void TagsNow()
{
   for(int k = 0; k < NSTR; k++) gTagDir[k] = SigDir(k);
   int s[6];
   ArrayInitialize(s, 0);
   for(int i = 0; i < NTF; i++)
   {
      if(!gT[i].ok) continue;
      s[0] += Sgn(gT[i].macd - gT[i].sig);
      s[1] += (gT[i].rsi > 52.0) ? 1 : ((gT[i].rsi < 48.0) ? -1 : 0);
      s[2] += Sgn(gT[i].k - gT[i].d);
      s[3] += gT[i].div7;
      s[4] += Sgn(gT[i].e50 - gT[i].e200);
   }
   double c = (n1 > 0) ? m1[0].close : 0.0;
   gTagDir[30] = (MathAbs(s[0]) >= 2) ? Sgn(s[0]) : 0;
   gTagDir[31] = (MathAbs(s[1]) >= 2) ? Sgn(s[1]) : 0;
   gTagDir[32] = (MathAbs(s[2]) >= 2) ? Sgn(s[2]) : 0;
   gTagDir[33] = Sgn(s[3]);
   gTagDir[34] = (gPivP > 0.0) ? Sgn(c - gPivP) : 0;
   double w = ZoneW();
   for(int i = 0; i < 3 && gPivP > 0.0; i++)
   {
      if(MathAbs(c - gPivS[i]) < w) gTagDir[34] = 1;
      if(MathAbs(c - gPivR[i]) < w) gTagDir[34] = -1;
   }
   gTagDir[35] = (MathAbs(s[4]) >= 2) ? Sgn(s[4]) : 0;
   double av = 0.0;
   for(int i = 1; i <= 20 && n1 > 21; i++) av += (double)m1[i].tick_volume / 20.0;
   gTagDir[36] = (n1 > 21 && (double)m1[0].tick_volume > av) ? Sgn(m1[0].close - m1[0].open) : 0;
   gTagDir[37] = (gVwap > 0.0) ? Sgn(c - gVwap) : 0;
   gTagDir[38] = (gPoc > 0.0) ? Sgn(c - gPoc) : 0;
   gTagDir[39] = gT[T1D].ok ? gT[T1D].dir : 0;
}
double TagWeight(int k)
{
   int n = gW[k] + gL[k], all = gAllW + gAllL;
   if(n < LEARN_MIN || all < LEARN_MIN) return 1.0;
   double e = (double)gW[k] / n - (double)gAllW / all; // better or worse than the average trade
   return MathMax(0.25, MathMin(2.0, 1.0 + 4.0 * e));
}
int ScoreFor(int dir) // 0-100: how much of the evidence agrees
{
   double a = 0.0, t = 0.0;
   for(int k = 0; k < NTAG; k++)
   {
      if(gTagDir[k] == 0) continue;
      double w = TagWeight(k);
      t += w;
      if(gTagDir[k] == dir) a += w;
   }
   return (t > 0.0) ? (int)MathRound(100.0 * a / t) : 50;
}

//+------------------------------------------------------------------+
//| positions of this EA                                              |
//+------------------------------------------------------------------+
double gPeak[2], gHc[2];

void Snap()
{
   gPn = 0;
   for(int i = 0; i < 2; i++)
   {
      gC[i].nT = 0; gC[i].nD = 0; gC[i].nH = 0; gC[i].n = 0;
      gC[i].lots = 0.0; gC[i].hlots = 0.0; gC[i].net = 0.0; gC[i].netMain = 0.0; gC[i].netH = 0.0;
      gC[i].avg = 0.0; gC[i].worst = 0.0; gC[i].first = 0.0; gC[i].oldest = -1; gC[i].lastT = 0;
   }
   int tot = PositionsTotal();
   if(ArraySize(gP) < tot) ArrayResize(gP, tot + 16);
   for(int i = 0; i < tot; i++)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long mg = PositionGetInteger(POSITION_MAGIC) - (long)InpMagic;
      if(mg < 0 || mg > 2) continue;
      int q = gPn;
      gP[q].tk   = tk;
      gP[q].id   = PositionGetInteger(POSITION_IDENTIFIER);
      gP[q].type = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      gP[q].role = (int)mg;
      gP[q].side = (mg == ROLE_H) ? -gP[q].type : gP[q].type;
      gP[q].lots = PositionGetDouble(POSITION_VOLUME);
      gP[q].open = PositionGetDouble(POSITION_PRICE_OPEN);
      gP[q].sl   = PositionGetDouble(POSITION_SL);
      gP[q].net  = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP) - gCommLot * gP[q].lots;
      gP[q].pts  = gP[q].type * (((gP[q].type > 0) ? gBid : gAsk) - gP[q].open);
      gP[q].tm   = (datetime)PositionGetInteger(POSITION_TIME);
      gPn++;
      int c = Ix(gP[q].side);
      if(gP[q].sl > 0.0) continue; // profit locked: runs alone
      gC[c].net += gP[q].net;
      if(gP[q].tm > gC[c].lastT) gC[c].lastT = gP[q].tm;
      if(gP[q].role == ROLE_H) { gC[c].nH++; gC[c].hlots += gP[q].lots; gC[c].netH += gP[q].net; continue; }
      if(gP[q].role == ROLE_T) gC[c].nT++; else gC[c].nD++;
      gC[c].n++;
      gC[c].netMain += gP[q].net;
      gC[c].avg  += gP[q].open * gP[q].lots;
      gC[c].lots += gP[q].lots;
      if(gC[c].n == 1 || gP[q].side * (gC[c].worst - gP[q].open) > 0.0) gC[c].worst = gP[q].open;
      if(gC[c].oldest < 0 || gP[q].id < gP[gC[c].oldest].id) { gC[c].oldest = q; gC[c].first = gP[q].open; }
   }
   for(int i = 0; i < 2; i++) if(gC[i].lots > 0.0) gC[i].avg /= gC[i].lots;
}

double AllLots() { double s = 0.0; for(int i = 0; i < gPn; i++) s += gP[i].lots; return s; }

bool AlgoOn() { return (TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) && MQLInfoInteger(MQL_TRADE_ALLOWED)); }
bool ClosePos(ulong tk, double vol = 0.0)
{
   if(gNow < gCloseRetry) return false;
   if(!AlgoOn()) { gStatus = "ALGO TRADING IS OFF"; return false; } // the terminal refuses it anyway: send nothing
   bool ok = (vol > 0.0) ? trade.PositionClosePartial(tk, vol) : trade.PositionClose(tk);
   uint rc = trade.ResultRetcode();
   if(ok && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_PLACED || rc == TRADE_RETCODE_DONE_PARTIAL)) return true;
   Print("M1TS: close failed #", tk, " ", trade.ResultRetcodeDescription());
   gCloseRetry = gNow + 2000;
   return false;
}

// close a whole cycle (main legs without locked profit, and its hedges); keeps trying every tick
void CloseCycle(int ix, string why)
{
   if(!gClosing[ix]) Print("M1TS: closing ", (ix == 0) ? "BUY" : "SELL", " basket: ", why, " net ", DoubleToString(gC[ix].net, 2));
   gClosing[ix] = true;
   for(int i = gPn - 1; i >= 0; i--)
      if(Ix(gP[i].side) == ix && gP[i].sl <= 0.0) ClosePos(gP[i].tk);
   Snap();
   if(gC[ix].n + gC[ix].nH == 0) { gClosing[ix] = false; gPeak[ix] = 0.0; gHc[ix] = 0.0; gLegAlert[ix] = 0; }
}
void CloseHedge(int ix, string why)
{
   if(gNow < gCloseRetry || !AlgoOn()) return; // called every tick until done: no request and no log line while waiting
   Print("M1TS: closing hedge: ", why, " net ", DoubleToString(gC[ix].netH, 2));
   for(int i = gPn - 1; i >= 0; i--)
      if(gP[i].role == ROLE_H && Ix(gP[i].side) == ix) ClosePos(gP[i].tk);
   Snap();
   if(gC[ix].nH == 0) { gHedgeCool[ix] = (double)gBar + 1800.0; gHc[ix] = (gBid + gAsk) / 2.0; }
}

//+------------------------------------------------------------------+
//| protection                                                        |
//+------------------------------------------------------------------+
// equity if price runs to the next zone against this side, with the new order included
bool ProjectOk(int side, double lot)
{
   if(!InpProject || !DdOn()) return true;
   double net = lot;
   for(int i = 0; i < gPn; i++) net += side * gP[i].type * gP[i].lots;
   if(net <= 0.0) return true;
   double px = (side > 0) ? gBid : gAsk;
   double d = NextZoneDist(-side, px, 1.5 * A15(), 0, 6);
   if(d <= 0.0 || d > 6.0 * A15()) d = 3.0 * A15();
   return (AccountInfoDouble(ACCOUNT_EQUITY) - ValLot(d + ZoneW()) * net > DdLimit());
}

bool OpenPos(int side, int role, double lot, string why)
{
   if(gNow < gRetry || gNow - gSent[Ix(side)] < 1000) return false;
   if(!AlgoOn()) { gStatus = "ALGO TRADING IS OFF"; return false; }
   if(ValLot(1.0) <= 0.0) { gStatus = "BROKER SENDS NO TICK VALUE"; return false; }
   lot = NormLot(lot);
   int type = (role == ROLE_H) ? -side : side;
   if(role != ROLE_H)
   {
      if(AllLots() + lot > InpMaxLots + 1e-9) { gStatus = "MAX TOTAL LOT REACHED"; return false; }
      bool first = (role == ROLE_T && gC[Ix(side)].n == 0); // the first trade of a side is not checked
      if(!first && !ProjectOk(side, lot)) { gStatus = "LOSS AT NEXT ZONE TOO BIG: NO ORDER"; return false; }
   }
   double px = (type > 0) ? gAsk : gBid, mg = 0.0;
   ENUM_ORDER_TYPE ot = (type > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(OrderCalcMargin(ot, _Symbol, lot, px, mg) && role != ROLE_H && mg > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
   {
      gStatus = "NOT ENOUGH MARGIN";
      return false;
   }
   string rn = (role == ROLE_T) ? "T" : ((role == ROLE_D) ? "D" : "H");
   trade.SetExpertMagicNumber(InpMagic + (ulong)role);
   bool ok = (type > 0) ? trade.Buy(lot, _Symbol, 0.0, 0.0, 0.0, "M1TS " + rn) : trade.Sell(lot, _Symbol, 0.0, 0.0, 0.0, "M1TS " + rn);
   uint rc = trade.ResultRetcode();
   gSent[Ix(side)] = gNow;
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE_PARTIAL))
   {
      gStatus = "ORDER FAILED: " + trade.ResultRetcodeDescription();
      Print("M1TS: ", gStatus);
      gRetry = gNow + 5000;
      return false;
   }
   long id = (long)trade.ResultOrder(); // hedging account: position id = opening order
   double mask = 0.0, mask2 = 0.0, info = (double)(gVotes + 100 * role);
   if(role == ROLE_T)
   {
      double bit = 1.0;
      for(int k = 0; k < 40; k++) { if(gTagDir[k] == side) mask += bit; bit *= 2.0; }
      bit = 1.0; // tags 40+ in a second number (a double keeps 53 bits exactly)
      for(int k = 40; k < NTAG; k++) { if(gTagDir[k] == side) mask2 += bit; bit *= 2.0; }
      if(InpSideBlock && gSbState == 2 && gVotes >= 4) { info += 10.0; gSbSent++; }
   }
   else if(gC[Ix(side)].oldest >= 0) // DCA and hedge orders belong to the first trade's record
   {
      double v = Gv(PK(gP[gC[Ix(side)].oldest].id, "V"), 0.0);
      info = MathMod(v, 100.0) + 100.0 * role;
   }
   if(id > 0) { GvSet(PK(id, "M"), mask); GvSet(PK(id, "M2"), mask2); GvSet(PK(id, "V"), info); }
   gLastEnt = ((type > 0) ? "BUY " : "SELL ") + DoubleToString(lot, 2) + " " + rn + " " + why;
   if(role == ROLE_T)
   {
      string t = "";
      for(int k = 0; k < NTAG; k++) if(gTagDir[k] == side) t += TAGN[k] + " ";
      Print("M1TS: ", gLastEnt, " | score ", gScore, " | sideways ", gVotes, "/7 | ", t);
   }
   else Print("M1TS: ", gLastEnt);
   if(role == ROLE_H) Note("HEDGE " + gLastEnt);
   Snap();
   int ix = Ix(side);
   if(gC[ix].n >= 5 && gLegAlert[ix] == 0) { gLegAlert[ix] = 1; Note((ix == 0) ? "BUY basket has 5 legs" : "SELL basket has 5 legs"); }
   return true;
}

void SaveState()
{
   GvSet("REF", gRef); GvSet("BANK", gBank); GvSet("COMM", gCommLot);
   GvSet("STOP", gStopped ? 1.0 : 0.0); GvSet("STOPAT", (double)gStopAt); GvSet("PAUSE", gPaused ? 1.0 : 0.0);
   GvSet("CALL", gCloseAll ? 1.0 : 0.0);
   GvSet("DAY", (double)gDay); GvSet("DAYEQ", gDayEq); GvSet("DAYPK", gDayPeak);
   GvSet("DEPMS", gDepMs);
   for(int i = 0; i < 2; i++)
   {
      string s = IntegerToString(i);
      GvSet("PK" + s, gPeak[i]); GvSet("HC" + s, gHc[i]); GvSet("CL" + s, gClosing[i] ? 1.0 : 0.0); GvSet("CD" + s, gHedgeCool[i]);
   }
   GlobalVariablesFlush();
}

// deposits and withdrawals are no profit or loss: move the references, each one exactly once
void SyncMoney()
{
   if(MQLInfoInteger(MQL_TESTER)) return;
   if(!HistorySelect((datetime)(long)(gDepMs / 1000.0), TimeTradeServer() + 86400)) return;
   double b = 0.0, last = gDepMs;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0 || HistoryDealGetInteger(d, DEAL_TYPE) != DEAL_TYPE_BALANCE) continue;
      double t = (double)HistoryDealGetInteger(d, DEAL_TIME_MSC);
      if(t <= gDepMs) continue;
      b += HistoryDealGetDouble(d, DEAL_PROFIT);
      last = MathMax(last, t);
   }
   double old = (double)(TimeTradeServer() - 7 * 86400) * 1000.0; // no need to read older deals again
   if(last <= gDepMs) { if(gReady && old > gDepMs) gDepMs = old; return; }
   gDepMs = last;
   gRef += b; gDayEq += b; gDayPeak += b;
   Print("M1TS: deposit / withdrawal ", DoubleToString(b, 2), ", balance reference ", DoubleToString(gRef, 2));
   SaveState();
}

void Guard()
{
   double eq = AccountInfoDouble(ACCOUNT_EQUITY), bal = AccountInfoDouble(ACCOUNT_BALANCE);
   if(bal != gBalOld) { gBalOld = bal; SyncMoney(); }
   if(bal != gBalNew) { gBalDrop = gBalNew - bal; gBalNew = bal; gBalAt = gNow; }
   if(bal > gRef && gNow - gBalAt >= 5000) // 5 s later its deal is surely in the history
   {
      SyncMoney();
      if(bal > gRef) gRef = bal;
   }
   int day = (int)((long)TimeCurrent() / 86400);
   if(day != gDay) { gDay = day; gDayEq = eq; gDayPeak = eq; }
   if(eq > gDayPeak && gNow - gBalAt >= 5000) gDayPeak = eq;
   if(gStopped && InpStopHours > 0 && !gCloseAll && TimeCurrent() >= gStopAt + InpStopHours * 3600) Resume(gPaused);
   double lim = DdLimit();
   // the balance just fell: give a withdrawal 2 s to show up in the history, it is not a loss
   bool wait = (gBalDrop > 0.0 && gNow - gBalAt < 2000 && eq + gBalDrop > lim);
   if(DdOn() && !gStopped && eq <= lim) { SyncMoney(); lim = DdLimit(); }
   if(DdOn() && !gStopped && !wait && gRef > 0.0 && eq <= lim)
   {
      gStopped = true; gStopAt = TimeCurrent(); gCloseAll = true;
      Note("EQUITY STOP: " + DoubleToString(gRef - eq, 2) + " (" + DoubleToString(100.0 * (gRef - eq) / gRef, 1) + "%) down, closing all EA trades");
      SaveState();
   }
   if(gCloseAll)
   {
      for(int i = gPn - 1; i >= 0; i--) ClosePos(gP[i].tk);
      Snap();
      if(gPn == 0)
      {
         gCloseAll = false; gBank = 0.0;
         for(int i = 0; i < 2; i++) { gClosing[i] = false; gPeak[i] = 0.0; gHc[i] = 0.0; gLegAlert[i] = 0; }
         SaveState();
      }
   }
}
void Resume(bool keepPause)
{
   gStopped = false; gPaused = keepPause;
   gRef = AccountInfoDouble(ACCOUNT_BALANCE);
   gDayEq = AccountInfoDouble(ACCOUNT_EQUITY); gDayPeak = gDayEq;
   Print("M1TS: trading resumed, new reference balance ", DoubleToString(gRef, 2));
   SaveState();
}

bool NewsNow()
{
   if(!InpNews || MQLInfoInteger(MQL_TESTER)) return false;
   datetime t = TimeTradeServer();
   if(t - gNewsRead > 1800)
   {
      gNewsRead = t;
      ArrayResize(gNewsT, 0);
      MqlCalendarValue v[];
      if(CalendarValueHistory(v, t - 3600, t + 86400, NULL, "USD"))
         for(int i = 0; i < ArraySize(v); i++)
         {
            MqlCalendarEvent e;
            if(!CalendarEventById(v[i].event_id, e) || e.importance != CALENDAR_IMPORTANCE_HIGH) continue;
            int n = ArraySize(gNewsT);
            ArrayResize(gNewsT, n + 1);
            gNewsT[n] = v[i].time;
         }
   }
   for(int i = 0; i < ArraySize(gNewsT); i++) if(MathAbs((long)gNewsT[i] - (long)t) <= 900) return true;
   return false;
}
bool FridayLate()
{
   if(!InpWeekend || gBtc) return false;
   MqlDateTime d;
   TimeToStruct(TimeCurrent(), d);
   if(d.day_of_week != 5) return false;
   datetime f, t, last = 0;
   for(uint i = 0; i < 10 && SymbolInfoSessionTrade(_Symbol, FRIDAY, i, f, t); i++) if(t > last) last = t;
   if(last == 0) return false;
   return (d.hour * 3600 + d.min * 60 >= (long)last - 7200);
}
bool SpreadWide() { return (gSpAvg > 0.0 && gAsk - gBid > 2.0 * gSpAvg); }

bool NewTradesOk(string &why)
{
   if(gStopped) { why = ((InpStopHours > 0) ? "STOPPED BY EQUITY STOP (RESUME or wait)" : "STOPPED BY EQUITY STOP (press RESUME)"); return false; }
   if(gPaused)  { why = "PAUSED"; return false; }
   if(gCloseAll) { why = "CLOSING ALL"; return false; }
   if(!AlgoOn()) { why = "ALGO TRADING IS OFF"; return false; }
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(InpDayLoss > 0.0 && gDayEq > 0.0 && eq <= gDayEq * (1.0 - InpDayLoss / 100.0)) { why = "DAILY LOSS LIMIT"; return false; }
   if(InpDayLock > 0.0 && gDayPeak >= gDayEq * (1.0 + InpDayLock / 100.0) && eq <= gDayEq + 0.7 * (gDayPeak - gDayEq)) { why = "DAILY PROFIT LOCKED"; return false; }
   if(InpSpreadGuard && SpreadWide()) { why = "SPREAD WIDE"; return false; }
   if(NewsNow()) { why = "NEWS WINDOW"; return false; }
   if(FridayLate()) { why = "FRIDAY CLOSE"; return false; }
   if(InpSideBlock && gVotes >= 4 && (gSbState == 1 || (gSbState == 2 && gSbSent >= 10))) { why = "SIDEWAYS BLOCK (learned)"; return false; }
   return true;
}

//+------------------------------------------------------------------+
//| learning                                                          |
//+------------------------------------------------------------------+
string LearnFile()
{
   string f = gPfx + "learn.csv";
   StringReplace(f, "/", "-");
   return f;
}
void LearnSave()
{
   if(MQLInfoInteger(MQL_TESTER)) return;
   int fh = FileOpen(LearnFile(), FILE_WRITE | FILE_CSV | FILE_ANSI, ';');
   if(fh == INVALID_HANDLE) return;
   FileWrite(fh, "ALL", gAllW, gAllL);
   FileWrite(fh, "SIDE", gSbState, gSbN, DoubleToString(gSbPL, 2), (long)gSbUntil, gSbSent);
   for(int k = 0; k < NTAG; k++) FileWrite(fh, TAGN[k], gW[k], gL[k]);
   FileClose(fh);
}
void LearnLoad()
{
   ArrayInitialize(gW, 0); ArrayInitialize(gL, 0);
   if(MQLInfoInteger(MQL_TESTER)) return;
   if(!FileIsExist(LearnFile())) return;
   int fh = FileOpen(LearnFile(), FILE_READ | FILE_CSV | FILE_ANSI, ';');
   if(fh == INVALID_HANDLE) return;
   FileReadString(fh); gAllW = (int)FileReadNumber(fh); gAllL = (int)FileReadNumber(fh);
   FileReadString(fh); gSbState = (int)FileReadNumber(fh); gSbN = (int)FileReadNumber(fh); gSbPL = FileReadNumber(fh);
   gSbUntil = (datetime)(long)FileReadNumber(fh); gSbSent = (int)FileReadNumber(fh);
   while(!FileIsEnding(fh))
   {
      string nm = FileReadString(fh);
      int w = (int)FileReadNumber(fh), l = (int)FileReadNumber(fh);
      for(int k = 0; k < NTAG; k++) if(TAGN[k] == nm) { gW[k] = w; gL[k] = l; }
   }
   FileClose(fh);
}
bool Trouble()
{
   for(int i = 0; i < 2; i++) if(gC[i].nH > 0 || gC[i].n >= RecLegs()) return true;
   return false;
}
void LearnClosed(long id) // a position of this EA is fully closed
{
   if(!GlobalVariableCheck(gPfx + PK(id, "V"))) return;
   double mask = Gv(PK(id, "M"), 0.0), mask2 = Gv(PK(id, "M2"), 0.0);
   int v = (int)Gv(PK(id, "V"), 0.0);
   if(!HistorySelectByPosition(id)) return;
   double pl = 0.0;
   int nd = HistoryDealsTotal(), out = 0;
   for(int i = 0; i < nd; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN) out++;
      pl += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_COMMISSION) + HistoryDealGetDouble(d, DEAL_FEE);
   }
   if(out == 0) return; // not closed yet, or the history is late: later again
   GvDel(PK(id, "M")); GvDel(PK(id, "M2")); GvDel(PK(id, "V"));
   int role = v / 100, test = (v % 100) / 10, votes = v % 10;
   if(role == ROLE_T)
   {
      bool win = (pl > 0.0);
      if(win) gAllW++; else gAllL++;
      for(int k = 0; k < NTAG; k++)
      {
         if(k == 40) mask = mask2;
         if(MathMod(mask, 2.0) > 0.5) { if(win) gW[k]++; else gL[k]++; }
         mask = MathFloor(mask / 2.0);
      }
   }
   if(votes >= 4 && ((gSbState == 0 && test == 0) || (gSbState == 2 && test == 1)))
   {
      gSbPL += pl;
      if(role == ROLE_T) gSbN++;
   }
   bool skim = (InpSystem == SYS_5 || InpSystem == SYS_MASTER);
   if(pl > 0.0 && Trouble())
   {
      if(InpSystem == SYS_CUSTOM && InpRecov && role != ROLE_D) gBank += pl * ((role == ROLE_H) ? 100.0 : RecPct()) / 100.0; // hedge profit prunes old losers in full
      if(skim && role == ROLE_H) gBank += pl;
   }
   LearnSave();
}
void LearnSweep() // records whose position is gone (closed while the EA was off, or the event came too early)
{
   long ids[];
   string p = gPfx + "P";
   for(int i = 0; i < GlobalVariablesTotal(); i++)
   {
      string nm = GlobalVariableName(i);
      if(StringFind(nm, p) != 0 || StringFind(nm, "_V", StringLen(p)) < 0) continue;
      string r = StringSubstr(nm, StringLen(p));
      long id = StringToInteger(StringSubstr(r, 0, StringFind(r, "_")));
      bool open = false;
      for(int k = 0; k < gPn; k++) if(gP[k].id == id) open = true;
      if(!open) { int n = ArraySize(ids); ArrayResize(ids, n + 1); ids[n] = id; }
   }
   for(int i = 0; i < ArraySize(ids); i++) LearnClosed(ids[i]);
}
void SidewaysDecide()
{
   int old = gSbState;
   if(gSbState == 0 && gSbN >= 30)
   {
      if(gSbPL < 0.0) { gSbState = 1; gSbUntil = TimeCurrent() + 86400; }
      gSbN = 0; gSbPL = 0.0;
   }
   else if(gSbState == 1 && TimeCurrent() >= gSbUntil) { gSbState = 2; gSbN = 0; gSbPL = 0.0; gSbSent = 0; }
   else if(gSbState == 2 && gSbN >= 10)
   {
      if(gSbPL > 0.0) gSbState = 0;
      else { gSbState = 1; gSbUntil = TimeCurrent() + 86400; }
      gSbN = 0; gSbPL = 0.0; gSbSent = 0;
   }
   if(old != gSbState)
   {
      Print("M1TS: sideways block is now ", (gSbState == 0) ? "OFF" : ((gSbState == 1) ? "ON" : "TESTING"));
      LearnSave();
   }
}

//+------------------------------------------------------------------+
//| CUSTOM management                                                 |
//+------------------------------------------------------------------+
double TrailMult(int side) // loose / normal / tight
{
   double g0 = side * (aE7[0] - aE21[0]), g3 = side * (aE7[3] - aE21[3]);
   if(gT[T1M].st == -side || g0 < 0.0) return InpTrailTight;
   double px = (side > 0) ? gBid : gAsk, nd = NextZoneDist(side, px, 0.0, 0, 4); // W / M / 3M / 6M / Y level just ahead
   if(nd > 0.0 && nd <= MathMax(gBtc ? 150.0 : 1.5, ZoneW())) return InpTrailTight;
   if(gT[T1M].st == side && g0 > g3 && gBias == side) return InpTrailLoose;
   return InpTrailNormal;
}
void TrailOne(int i, double mult)
{
   int d = gP[i].type;
   double px = (d > 0) ? gBid : gAsk, sp = gAsk - gBid, a = A1();
   double start = MathMax(TrailStartM() * a, InpTrailSpread * MathMax(sp, gSpAvg));
   if(gP[i].sl <= 0.0 && gP[i].pts < start) return;
   double cost = (ValLot(1.0) > 0.0) ? (gCommLot * gP[i].lots + MathMax(-PositionSwap(gP[i].tk), 0.0)) / (ValLot(1.0) * gP[i].lots) : 0.0;
   double lock = gP[i].open + d * (cost + 0.1 * a);          // never below this profit
   double want = px - d * mult * a;
   if(d * (want - lock) < 0.0) want = lock;
   double lim = px - d * (StopsDist() + gPt);                // broker distance
   if(d * (lim - want) < 0.0) want = lim;
   if(d * (want - lock) < 0.0) return;
   want = NormPx(want);
   if(gP[i].sl > 0.0 && d * (want - gP[i].sl) < MathMax(0.05 * a, gTs)) return;
   if(gNow < gCloseRetry || !AlgoOn()) return;
   if(!trade.PositionModify(gP[i].tk, want, 0.0))
   {
      Print("M1TS: trailing failed #", gP[i].tk, " ", trade.ResultRetcodeDescription());
      gCloseRetry = gNow + 2000;
   }
}
double PositionSwap(ulong tk) { return PositionSelectByTicket(tk) ? PositionGetDouble(POSITION_SWAP) : 0.0; }

double DcaBase() { return (InpDcaLot > 0.0) ? InpDcaLot : InpStartLot; }
double DcaLot(int k) // k = number of this DCA leg (1, 2, ...)
{
   double b = DcaBase(), l = b;
   if(InpDcaAdd > 0.0) l = b + InpDcaAdd * (k - 1);          // 1st leg b, 2nd b + add, 3rd b + 2 x add ...
   else if(InpMart && k >= InpMartFrom) l = MathMin(b * MathPow(InpMartMult, k - InpMartFrom + 1), 10.0 * b);
   return NormLot(l);
}

void ManageCustom(int ix, bool newBar)
{
   int side = Sd(ix);
   double mult = TrailMult(side);
   bool basket = (gC[ix].nD > 0 || gC[ix].nH > 0);
   for(int i = 0; i < gPn; i++) // single trades; the ones with locked profit always trail
      if(gP[i].side == side && gP[i].role != ROLE_H && (gP[i].sl > 0.0 || (InpTrail && !basket))) TrailOne(i, mult);
   if(gC[ix].n == 0)
   {
      if(gC[ix].nH > 0) CloseHedge(ix, "basket is gone");
      gPeak[ix] = 0.0; gLegAlert[ix] = 0; gHedgeDd[ix] = 0.0;
      return;
   }
   double px = (side > 0) ? gBid : gAsk, ent = (side > 0) ? gAsk : gBid;
   if(basket)
   {
      double tgt = ValLot(BasketTPm() * A5()) * gC[ix].lots, net = gC[ix].net;
      if(gC[ix].n >= BeLegs() && net >= 0.2 * tgt) { CloseCycle(ix, "small-profit exit"); return; }
      if(net >= tgt || gPeak[ix] > 0.0)
      {
         gPeak[ix] = MathMax(gPeak[ix], net);
         double stop = MathMax(gPeak[ix] - ValLot(mult * A1()) * gC[ix].lots, 0.3 * tgt);
         if(!InpTrail || net <= stop) { CloseCycle(ix, "basket profit"); return; }
      }
   }
   else gPeak[ix] = 0.0;
   if(!newBar) return;
   int rej = RejDir(m1, 0, A1());
   if(gC[ix].nH > 0)
   {
      if(gBias == side) CloseHedge(ix, "bias is back");
      else if(gC[ix].netH > 0.0 && gT[T1M].st == side && rej == side) CloseHedge(ix, "reversal, hedge in profit");
      else if(gC[ix].netH > 0.0 && rej == side && ZoneAt(m1[0].low, m1[0].high, 0, 6) >= 0) CloseHedge(ix, "hedge in profit at a zone");
      return; // no DCA while hedged
   }
   //--- smart hedge: bias turned, a W+ level broken against the basket, or a deep drawdown (never while the bias is with the basket)
   if(InpHedge && !gPaused && gBias != side && side * (gC[ix].avg - px) >= InpHedgeMin * A15() && (double)gBar >= gHedgeCool[ix])
   {
      bool lvl = (Fresh(gMajT[Ix(-side)], 10 * 60) && side * (gMajLvl[Ix(-side)] - px) > 0.0);
      bool deep = (DdNow() >= MathMax(0.08, gHedgeDd[ix] + 0.02)); // a new freeze only after 2% more drawdown
      string hw = (gBias == -side) ? "bias turned" : (lvl ? "level broken" : (deep ? "drawdown 8%: freeze" : ""));
      if(hw != "")
      {
         double pct = deep ? 100.0 : (lvl ? 60.0 : InpHedgePct);
         if(OpenPos(side, ROLE_H, gC[ix].lots * pct / 100.0, hw)) { gHedgeDd[ix] = MathMax(gHedgeDd[ix], DdNow()); return; }
      }
   }
   if(!InpDca || gStopped || gPaused || NewsNow() || gC[ix].n >= InpMaxLegs || rej != side) return;
   double dist = side * (gC[ix].worst - ent), step = DcaStep();
   if(dist < step) return;
   string nm = "";
   int z = ZoneAt(m1[0].low, m1[0].high, 0, 6);
   if(z >= 0) nm = gZ[z].nm;
   bool at = (z >= 0) || VwPocAt(m1[0].low, m1[0].high, nm);
   if(!at && SesAt(m1[0].low, m1[0].high)) { at = true; nm = "SESSION"; }
   if(!at && DcaUsd() <= 0.0 && dist < InpDcaNoZone * step) return; // a $ step from the inputs counts everywhere
   OpenPos(side, ROLE_D, DcaLot(gC[ix].nD + 1), at ? "zone " + nm : "far step");
}

// new profit closes the oldest losing leg (whole or in part)
void Recover()
{
   if(gBank <= 0.0) return;
   if(!Trouble()) { gBank = 0.0; return; }
   int best = -1;
   for(int i = 0; i < gPn; i++)
   {
      if(gP[i].role == ROLE_H || gP[i].sl > 0.0 || gP[i].net >= 0.0) continue;
      if(gP[i].pts > -A1()) continue; // only a real loser (1 x ATR M1 against), not a new trade that only pays the spread
      int c = Ix(gP[i].side);
      if(gC[c].nH == 0 && gC[c].n < RecLegs()) continue;
      if(best < 0 || gP[i].id < gP[best].id) best = i;
   }
   if(best < 0) return;
   double loss = -gP[best].net;
   if(gBank >= loss)
   {
      if(ClosePos(gP[best].tk)) { gBank -= loss; Print("M1TS: recovery closed an old leg, loss ", DoubleToString(loss, 2)); Snap(); }
      return;
   }
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP), mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double v = NormalizeDouble(MathFloor(gP[best].lots * gBank / loss / st) * st, 8);
   if(v < mn || gP[best].lots - v < mn - 1e-9) return;
   if(ClosePos(gP[best].tk, v)) { gBank -= loss * v / gP[best].lots; Snap(); }
}

//+------------------------------------------------------------------+
//| dollar systems 1-10 and MASTER                                    |
//+------------------------------------------------------------------+
double Usd(double gold, double btc) { return (gBtc ? btc : gold) * InpSysStep; }
double Scale() { return InpStartLot / 0.01 * InpSysTarget; } // money scale: the plans are written for 0.01 lot

void SysPlan(double &tgt, double &tr)
{
   double t[12] = {0, 8, 10, 6, 12, 7, 9, 15, 6, 5, 5, 8}, r[12] = {0, 2.5, 0, 1.5, 3, 2, 2.5, 4, 1.5, 1.5, 1, 2.5};
   tgt = t[(int)InpSystem] * Scale();
   tr  = r[(int)InpSystem] * Scale();
}

void ManageSystem(int ix, bool newBar)
{
   if(gC[ix].n == 0)
   {
      if(gC[ix].nH > 0) CloseHedge(ix, "basket is gone");
      if(gC[ix].nH == 0) { gPeak[ix] = 0.0; gHc[ix] = 0.0; gLegAlert[ix] = 0; }
      return;
   }
   int sy = (int)InpSystem, side = Sd(ix), ot = 1 - ix;
   double base = NormLot(InpStartLot);
   double px = (side > 0) ? gBid : gAsk, ent = (side > 0) ? gAsk : gBid;
   double tgt = 0.0, tr = 0.0, net = gC[ix].net;
   SysPlan(tgt, tr);

   //--- exit: trail the net profit of the whole cycle
   if(sy == 2)
   {
      net = gC[0].net + gC[1].net;
      if(ix == 1 && gC[0].n > 0) { net = -DBL_MAX; gPeak[ix] = 0.0; } // counted once (with the BUY side)
      tr = 0.25 * gPeak[ix];
   }
   if(sy == 11 && side * (px - gC[ix].avg) > 0.0)
   {
      double d = NextZoneDist(side, px, 0.0, 0, 4);
      if(d > 0.0 && d <= (gBtc ? 150.0 : 1.5)) tr = MathMin(tr, 1.0 * Scale());
   }
   if(sy == 8 && gC[0].n > 0 && gC[1].n > 0 && gC[0].net + gC[1].net >= 8.0 * Scale()) { CloseCycle(0, "both baskets"); CloseCycle(1, "both baskets"); return; }
   if(net >= tgt || gPeak[ix] > 0.0)
   {
      gPeak[ix] = MathMax(gPeak[ix], net);
      if(sy == 2) tr = 0.25 * gPeak[ix];
      if(net <= gPeak[ix] - tr)
      {
         CloseCycle(ix, "profit trail");
         if(sy == 2) CloseCycle(ot, "profit trail");
         return;
      }
   }
   if(gStopped || gPaused) return;

   int rej = newBar ? RejDir(m1, 0, A1()) : 0;
   double adv = side * (gC[ix].worst - ent);   // how far beyond the last leg
   int n = gC[ix].n, nH = gC[ix].nH;
   double lots = gC[ix].lots, eq = AccountInfoDouble(ACCOUNT_EQUITY);
   bool reh = (gHc[ix] == 0.0 || side * (gHc[ix] - px) >= Usd(3.0, 250)); // no hedge again at the same price

   switch(sy)
   {
      case 1:
         if(n >= 4 && nH == 0) OpenPos(side, ROLE_H, 0.5 * lots, "layer 4");
         else if(n < 6 && adv >= Usd(3.0, 250)) OpenPos(side, ROLE_D, base, "step");
         break;
      case 2:
         if(n < 6 && adv >= Usd(4.0, 300)) OpenPos(side, ROLE_D, base, "step");
         else if(n >= 5 && gC[ot].n == 1) OpenPos(-side, ROLE_D, base, "booster");
         break;
      case 3:
      {
         int f = gC[ix].nD + nH;
         if(f >= 4) break;
         if(f % 2 == 0) { if(side * (gC[ix].first - px) >= Usd(2.5, 200)) OpenPos(side, ROLE_H, base * (f + 2), "zone flip"); }
         else if(side * (ent - gC[ix].first) >= 0.0) OpenPos(side, ROLE_D, base * (f + 2), "zone flip");
         break;
      }
      case 4:
      {
         double st = (n == 1) ? Usd(2.5, 200) : ((n == 2) ? Usd(4.0, 350) : Usd(6.0, 500));
         if(n < 4) { if(adv >= st) OpenPos(side, ROLE_D, base, "wider step"); }
         else if(nH == 0 && adv >= Usd(6.0, 500)) OpenPos(side, ROLE_H, 0.6 * lots, "after 3 DCA");
         break;
      }
      case 5:
         if(nH > 0) { if(gC[ix].netH >= 5.0 * Scale()) CloseHedge(ix, "skim"); }
         else if(newBar && reh && net < 0.0 && m1[0].high - m1[0].low >= 1.5 * A1() && side * (m1[0].close - m1[0].open) < 0.0)
            OpenPos(side, ROLE_H, 2.0 * base, "opposite spike");
         else if(n < 5 && adv >= Usd(3.5, 280)) OpenPos(side, ROLE_D, base, "step");
         break;
      case 6:
         if(!newBar) break;
         if(nH > 0)
         {
            double av = 0.0;
            for(int i = 0; i < 10; i++) av += (m1[i].high - m1[i].low) / 10.0;
            if(av < 0.25 * Usd(6.0, 500) && gT[T1M].st == side && rej == side) CloseHedge(ix, "market is calm");
         }
         else if(reh && m1[0].high - m1[0].low >= Usd(6.0, 500) && StrongBar(m1, 0, A1()) == -side) OpenPos(side, ROLE_H, lots, "strong candle");
         else if(n < 6 && adv >= Usd(3.0, 250) && PinBar(m1, 0, A1()) == side) OpenPos(side, ROLE_D, base, "wick confirmed");
         break;
      case 7:
      {
         double hi = gSesH[0], lo = gSesL[0];
         if(hi <= 0.0) break;
         double out = Usd(3.0, 250);
         bool against = (side > 0) ? px <= lo - out : px >= hi + out, with = (side > 0) ? px >= hi + out : px <= lo - out;
         if(nH == 0 && gC[ix].nD == 0 && against) { OpenPos(side, ROLE_H, 2.0 * base, "range broke against"); break; }
         int win = (nH > 0) ? -side : ((with || gC[ix].nD > 0) ? side : 0);
         int adds = (nH > 0) ? nH - 1 : gC[ix].nD;
         if(win == 0 || adds >= 4 || rej != win) break;
         double ext = m1[0].close;
         for(int i = 0; i < n1 && m1[i].time >= gC[ix].lastT; i++) ext = (win > 0) ? MathMax(ext, m1[i].high) : MathMin(ext, m1[i].low);
         if(win * (ext - m1[0].close) >= Usd(4.0, 350)) OpenPos(side, (win == side) ? ROLE_D : ROLE_H, base, "pullback add");
         break;
      }
      case 8:
         if(n < 5 && adv >= Usd(3.5, 300)) OpenPos(side, ROLE_D, base, "step");
         break;
      case 9:
         if(nH > 0) { if(rej == side && gC[ix].netH >= 6.0 * Scale()) CloseHedge(ix, "pullback"); }
         else if(lots >= 4.0 * base - 1e-9) { if(reh) OpenPos(side, ROLE_H, lots, "full lock"); }
         else if(adv >= Usd(2.0, 180)) OpenPos(side, ROLE_D, base, "step");
         break;
      case 10:
         if(nH > 0) { if(gC[ix].netH > 0.0 && rej == side && gT[T1M].st == side && gBias != -side) CloseHedge(ix, "reversal"); }
         else if(reh && net <= -0.08 * eq) OpenPos(side, ROLE_H, lots, "8% guard");
         else if(n < 10 && adv >= Usd(1.5, 150) && !SpreadWide()) OpenPos(side, ROLE_D, base, "step");
         break;
      case 11:
      {
         if(nH > 0)
         {
            if(rej == side && gC[ix].netH >= 5.0 * Scale() && (gBias == side || ZoneAt(m1[0].low, m1[0].high, 0, 4) >= 0)) CloseHedge(ix, "level reaction");
            break;
         }
         if(reh && net <= -0.08 * eq) { OpenPos(side, ROLE_H, lots, "8% guard"); break; }
         if(newBar && reh && n15 > 2 && m15[0].time + 900 == gBar && StrongBar(m15, 0, A15()) == -side)
         {
            int best = 9;
            for(int i = 0; i < gZn; i++)
               if(gZ[i].tier <= 4 && side * (m15[0].close - gZ[i].px) < 0.0 && side * (m15[1].close - gZ[i].px) >= 0.0) best = MathMin(best, gZ[i].tier);
            if(best <= 4) { OpenPos(side, ROLE_H, lots * ((best == 4) ? 0.6 : 1.0), "level broken"); break; }
         }
         if(n < 6 && rej == side && adv >= Usd(3.5, 300) && !SpreadWide())
         {
            bool at = (ZoneAt(m1[0].low, m1[0].high, 0, 6) >= 0);
            if(Fresh(gObT[ix], 4 * 3600) && Hit(m1[0].low, m1[0].high, gObBot[ix], gObTop[ix])) at = true;
            if(Fresh(gFvgT[ix], 4 * 3600) && Hit(m1[0].low, m1[0].high, gFvgBot[ix], gFvgTop[ix])) at = true;
            if(at) OpenPos(side, ROLE_D, base, "level reaction");
         }
         break;
      }
   }
}

//+------------------------------------------------------------------+
//| entries                                                           |
//+------------------------------------------------------------------+
bool TryEntry(int side, string why)
{
   int ix = Ix(side);
   if(side == 0 || gEntBar[ix] == gBar || gClosing[ix]) return false;
   if((side > 0 && !InpBuy) || (side < 0 && !InpSell)) return false;
   string no = "";
   if(!NewTradesOk(no)) { gStatus = no; return false; }
   double lot = InpStartLot;
   if(InpSystem == SYS_CUSTOM)
   {
      // trend keeps running: a basket in DCA still takes trades on the side of the H1 trend (not while hedged)
      if(gC[ix].nH > 0 || (gC[ix].nD > 0 && side != gTrend)) { gStatus = "BASKET IN RECOVERY"; return false; }
      int lose = 0; // open trend trades in loss (locked-profit and winning ones do not hold the trend back)
      for(int i = 0; i < gPn; i++) if(gP[i].side == side && gP[i].role == ROLE_T && gP[i].sl <= 0.0 && gP[i].net < 0.0) lose++;
      if(lose >= InpMaxTrend) { gStatus = "MAX OPEN TREND TRADES"; return false; }
      double sp = InpSpacing * A1() * ((TrailMult(side) == InpTrailLoose) ? 0.5 : 1.0);
      double px = (side > 0) ? gAsk : gBid;
      for(int i = 0; i < gPn; i++)
         if(gP[i].side == side && gP[i].role != ROLE_H && MathAbs(gP[i].open - px) < sp) return false;
   }
   else if(InpSystem == SYS_8)
   {
      if(gC[ix].n > 0) return false;
      if(gC[1 - ix].n >= 4) lot *= 2.0;
   }
   else if(gC[0].n + gC[1].n > 0 || gClosing[0] || gClosing[1]) return false;
   TagsNow();
   gScore = ScoreFor(side);
   if(InpScoreLot && gScore < 40) lot *= 0.5;
   bool test = (InpSideBlock && gSbState == 2 && gVotes >= 4);
   if(test) lot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   //--- high probability: strong score and H1, H4 and M1 all the same way -> bigger lot, as far as the max total lot allows
   double base = lot;
   string hp = "";
   if(InpHpMult > 1.0 && !test && gScore >= InpHpScore && gBias == side && gT[T1M].st == side)
   {
      double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
      if(st <= 0.0) st = 0.01;
      double want = MathMin(lot * InpHpMult, MathFloor((InpMaxLots - AllLots()) / st + 1e-6) * st);
      want = MathMin(want, SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX));
      if(want > lot + 1e-9 && ProjectOk(side, want)) { lot = want; hp = " | HIGH PROBABILITY x" + DoubleToString(lot / base, 1); } // the big lot is checked even as the first trade
   }
   if(!OpenPos(side, ROLE_T, lot, why + hp))
   {
      // the big lot failed a check (loss at the next zone, margin): the normal lot may still pass
      if(hp == "" || gNow < gRetry || !OpenPos(side, ROLE_T, base, why)) return false;
   }
   lot = base;
   gEntBar[ix] = gBar;
   gStatus = "TRADING";
   if(InpSystem == SYS_2 && ((side > 0) ? InpSell : InpBuy)) OpenPos(-side, ROLE_T, lot, "straddle");
   return true;
}

//+------------------------------------------------------------------+
//| M15 trend + M1 entry (M15-1 ... M15-5), closed candles only       |
//+------------------------------------------------------------------+
void EmaNF(const MqlRates &r[], int n, int p, double &o[]) // EMA of closes, newest first like r[]
{
   double c[], e[];
   ArrayResize(c, n);
   for(int i = 0; i < n; i++) c[i] = r[n - 1 - i].close;
   EmaArr(c, n, p, e);
   ArrayResize(o, n);
   for(int i = 0; i < n; i++) o[i] = e[n - 1 - i];
}
double AdxNF(const MqlRates &r[], int nr, int &di) // ADX(14) on r[] (newest first), di = 1 when +DI > -DI
{
   int n = MathMin(nr - 1, 150);
   di = 0;
   if(n < 40) return 0.0;
   double tr = 0.0, pd = 0.0, md = 0.0, adx = 0.0;
   int c = 0;
   for(int i = n - 1; i >= 0; i--)
   {
      double up = r[i].high - r[i + 1].high, dn = r[i + 1].low - r[i].low;
      double p = (up > dn && up > 0.0) ? up : 0.0, m = (dn > up && dn > 0.0) ? dn : 0.0;
      double t = MathMax(r[i].high, r[i + 1].close) - MathMin(r[i].low, r[i + 1].close);
      tr += (t - tr) / 14.0; pd += (p - pd) / 14.0; md += (m - md) / 14.0;
      c++;
      if(c < 14 || tr <= 0.0 || pd + md <= 0.0) continue;
      adx += (100.0 * MathAbs(pd - md) / (pd + md) - adx) / 14.0;
   }
   di = Sgn(pd - md);
   return adx;
}
double SdNF(const MqlRates &r[], int q, double &mid) // 20-candle SMA and standard deviation from candle q back
{
   double sm = 0.0, s2 = 0.0;
   for(int i = q; i < q + 20; i++) sm += r[i].close;
   sm /= 20.0;
   for(int i = q; i < q + 20; i++) s2 += (r[i].close - sm) * (r[i].close - sm);
   mid = sm;
   return MathSqrt(s2 / 20.0);
}
void M15Detect() // sets gTagDir[40..44] for the M1 candle that just closed
{
   for(int k = 0; k < 5; k++) gTagDir[NSTR + NIND + k] = 0;
   if(n1 < 60 || n15 < 60 || !gT[T15M].ok) return;
   double e9[], e20[], f20[];
   EmaNF(m1, n1, 9, e9);
   EmaNF(m1, n1, 20, e20);
   EmaNF(m15, n15, 20, f20);
   double c15 = m15[0].close, c = m1[0].close, o = m1[0].open;
   int up1 = (c > o) ? 1 : ((c < o) ? -1 : 0);
   //--- 1. M15 close vs EMA 50, M1 EMA 9 crosses EMA 21
   int t1 = Sgn(c15 - gT[T15M].e50);
   int x = (e9[0] > aE21[0] && e9[1] <= aE21[1]) ? 1 : ((e9[0] < aE21[0] && e9[1] >= aE21[1]) ? -1 : 0);
   if(t1 != 0 && x == t1) gTagDir[40] = t1;
   //--- 2. M15 EMA 20 vs EMA 50, M1 touches EMA 20 and closes back with a candle of that colour
   int t2 = Sgn(f20[0] - gT[T15M].e50);
   if(t2 > 0 && m1[0].low <= e20[0] && c > e20[0] && up1 > 0) gTagDir[41] = 1;
   if(t2 < 0 && m1[0].high >= e20[0] && c < e20[0] && up1 < 0) gTagDir[41] = -1;
   //--- 3. M15 higher highs (structure up) + M1 close above the high of the 5 candles before (lower lows: below the low)
   double h5 = m1[1].high, l5 = m1[1].low;
   for(int i = 2; i <= 5; i++) { h5 = MathMax(h5, m1[i].high); l5 = MathMin(l5, m1[i].low); }
   if(gT[T15M].st > 0 && c > h5 && m1[1].close <= h5) gTagDir[42] = 1;
   if(gT[T15M].st < 0 && c < l5 && m1[1].close >= l5) gTagDir[42] = -1;
   //--- 4. M15 ADX(14) > 22 with +DI / -DI, M1 RSI(14) back above 35 (uptrend) or below 65 (downtrend)
   int di = 0;
   double adx = AdxNF(m15, n15, di);
   if(adx > 22.0 && di > 0 && aRsi[1] < 35.0 && aRsi[0] >= 35.0) gTagDir[43] = 1;
   if(adx > 22.0 && di < 0 && aRsi[1] > 65.0 && aRsi[0] <= 65.0) gTagDir[43] = -1;
   //--- 5. M15 Bollinger bands opening + price in the upper / lower half, M1 bounce on the middle band (SMA 20)
   double mid15 = 0.0, q1 = 0.0, q2 = 0.0, mid1 = 0.0;
   double w0 = SdNF(m15, 0, mid15), w1 = SdNF(m15, 1, q1), w2 = SdNF(m15, 2, q2);
   SdNF(m1, 0, mid1);
   if(w0 > w1 && w1 > w2)
   {
      if(c15 > mid15 && m1[0].low <= mid1 && c > mid1 && up1 > 0) gTagDir[44] = 1;
      if(c15 < mid15 && m1[0].high >= mid1 && c < mid1 && up1 < 0) gTagDir[44] = -1;
   }
}
//+------------------------------------------------------------------+
//| N setups: HTF trend (M5 / M15 / H1 closed candles) + M1 entry     |
//+------------------------------------------------------------------+
MqlRates h1[];
int      nh = 0;
datetime gH1Load = 0;
double   gH1Hist0 = 0.0, gH1Hist1 = 0.0;      // H1 MACD histogram of the last 2 closed candles
bool LoadH1()
{
   datetime bt = iTime(_Symbol, PERIOD_H1, 1);
   if(bt == 0) return (nh > 0);
   if(bt == gH1Load && nh > 0) return true;
   MqlRates r[];
   int n = CopyRates(_Symbol, PERIOD_H1, 1, 150, r); // oldest first, closed candles only
   if(n < 60) { nh = 0; return false; }
   ArrayResize(h1, n);
   for(int i = 0; i < n; i++) h1[i] = r[n - 1 - i];
   double c[], a[], b[], e[];
   ArrayResize(c, n);
   for(int i = 0; i < n; i++) c[i] = r[i].close;
   EmaArr(c, n, 12, a);
   EmaArr(c, n, 26, b);
   for(int i = 0; i < n; i++) a[i] -= b[i];
   EmaArr(a, n, 9, e);
   gH1Hist0 = a[n - 1] - e[n - 1]; gH1Hist1 = a[n - 2] - e[n - 2];
   nh = n; gH1Load = bt;
   return true;
}
int SuperTrend(const MqlRates &r[], int n) // Supertrend(10, 3) at r[0] (newest first): 1 green, -1 red
{
   int m = MathMin(n - 1, 300);
   if(m < 40) return 0;
   double atr = 0.0, fu = 0.0, fl = 0.0;
   int dir = 1, c = 0;
   for(int i = m - 1; i >= 0; i--)
   {
      double tr = MathMax(r[i].high, r[i + 1].close) - MathMin(r[i].low, r[i + 1].close);
      c++;
      atr += (tr - atr) / ((c <= 10) ? c : 10.0);
      double hl = (r[i].high + r[i].low) / 2.0, bu = hl + 3.0 * atr, bl = hl - 3.0 * atr;
      if(c == 1) { fu = bu; fl = bl; continue; }
      double pc = r[i + 1].close;
      fu = (bu < fu || pc > fu) ? bu : fu;
      fl = (bl > fl || pc < fl) ? bl : fl;
      if(dir > 0 && r[i].close < fl) dir = -1;
      else if(dir < 0 && r[i].close > fu) dir = 1;
   }
   return dir;
}
double StochK(int i) // M1 Stoch RSI %K (14, 3) at candle i
{
   double k = 0.0;
   for(int j = i; j < i + 3; j++)
   {
      double lo = 101.0, hi = -1.0;
      for(int z = j; z < j + 14; z++) { lo = MathMin(lo, aRsi[z]); hi = MathMax(hi, aRsi[z]); }
      k += (hi > lo) ? 100.0 * (aRsi[j] - lo) / (hi - lo) : 50.0;
   }
   return k / 3.0;
}
void NDetect() // sets gTagDir[45..56] for the M1 candle that just closed
{
   for(int k = 45; k < NTAG; k++) gTagDir[k] = 0;
   if(n1 < 60 || n5 < 60 || n15 < 60 || !gT[T15M].ok || !gT[T1H].ok || !LoadH1()) return;
   double a1 = A1(), a15 = A15(), c = m1[0].close, w = ZoneW();
   int col = Sgn(c - m1[0].open);
   //--- N1 H1 close vs EMA 50 + M1 micro swing (5 candles) swept, close back inside
   int hb = Sgn(h1[0].close - gT[T1H].e50);
   double ml = m1[1].low, mh = m1[1].high;
   for(int i = 2; i <= 5; i++) { ml = MathMin(ml, m1[i].low); mh = MathMax(mh, m1[i].high); }
   if(hb > 0 && m1[0].low < ml && c > ml) gTagDir[45] = 1;
   if(hb < 0 && m1[0].high > mh && c < mh) gTagDir[45] = -1;
   //--- N2 M15 structure + rejection at the 50% of the newest unfilled M1 gap (FVG) of that side
   int d2 = gT[T15M].st;
   for(int i = 2; i <= 30 && d2 != 0; i++)
   {
      double top = 0.0, bot = 0.0;
      if(Fvg(m1, i, top, bot) != d2) continue;
      bool filled = false;
      for(int j = i - 1; j >= 1 && !filled; j--) filled = (d2 > 0) ? (m1[j].close < bot) : (m1[j].close > top);
      double mid = (top + bot) / 2.0;
      if(!filled && col == d2 && ((d2 > 0) ? (m1[0].low <= mid && c > mid) : (m1[0].high >= mid && c < mid))) gTagDir[46] = d2;
      break; // the newest gap only
   }
   //--- N3 M15 order block (last opposite candle before a strong break), first touch + M1 engulfing
   for(int j = 2; j <= 40 && j + 1 < n15; j++)
   {
      int d = 0;
      if(m15[j].close < m15[j].open && StrongBar(m15, j - 1, a15) > 0 && m15[j - 1].close > m15[j].high) d = 1;
      else if(m15[j].close > m15[j].open && StrongBar(m15, j - 1, a15) < 0 && m15[j - 1].close < m15[j].low) d = -1;
      if(d == 0) continue;
      double top = m15[j].high, bot = m15[j].low;
      bool used = false;
      for(int q = j - 2; q >= 0 && !used; q--) used = (d > 0) ? (m15[q].low <= top) : (m15[q].high >= bot);
      bool in = (d > 0) ? (m1[0].low <= top && c >= bot) : (m1[0].high >= bot && c <= top);
      if(!used && in && Engulf(m1, 0) == d) gTagDir[47] = d;
      break; // the newest block only
   }
   //--- N8 M15 ADX(14) > 22 with DI + M1 Stoch RSI crosses 20 up (80 down)
   int di = 0;
   double adx = AdxNF(m15, n15, di);
   if(adx > 22.0 && n1 > 20)
   {
      double k0 = StochK(0), k1 = StochK(1);
      if(di > 0 && k1 < 20.0 && k0 >= 20.0) gTagDir[48] = 1;
      if(di < 0 && k1 > 80.0 && k0 <= 80.0) gTagDir[48] = -1;
   }
   //--- N9 M5 Supertrend + M1: 2 candles against, one with the trend, then a close beyond it
   int st = SuperTrend(m5, n5);
   int c1 = Sgn(m1[1].close - m1[1].open), c2 = Sgn(m1[2].close - m1[2].open), c3 = Sgn(m1[3].close - m1[3].open);
   if(st > 0 && c1 > 0 && c2 < 0 && c3 < 0 && c > m1[1].high) gTagDir[49] = 1;
   if(st < 0 && c1 < 0 && c2 > 0 && c3 > 0 && c < m1[1].low) gTagDir[49] = -1;
   //--- N10 H1 MACD histogram above 0 and rising + M1 holds above VWAP (mirror for sell)
   if(gVwap > 0.0)
   {
      if(gH1Hist0 > 0.0 && gH1Hist0 > gH1Hist1 && m1[0].low <= gVwap + 0.2 * a1 && c > gVwap && m1[1].close > gVwap) gTagDir[50] = 1;
      if(gH1Hist0 < 0.0 && gH1Hist0 < gH1Hist1 && m1[0].high >= gVwap - 0.2 * a1 && c < gVwap && m1[1].close < gVwap) gTagDir[50] = -1;
   }
   //--- N11 CRT: the last closed M15 candle's low (high) swept by M1, close back inside its range
   if(m1[0].time >= m15[0].time + 900)
   {
      double rh = m15[0].high, rl = m15[0].low;
      if(m1[0].low < rl && c > rl && c < rh) gTagDir[51] = 1;
      if(m1[0].high > rh && c < rh && c > rl) gTagDir[51] = -1;
   }
   //--- N14 3D / W HLOC level, 1st or 2nd touch in the last 4 hours, M1 rejection away from it
   for(int z = 0; z < gZn && gTagDir[52] == 0; z++)
   {
      if(gZ[z].tier != 4 && gZ[z].tier != 5) continue;
      double L = gZ[z].px;
      if(m1[0].low > L + w || m1[0].high < L - w) continue;
      int d = RejDir(m1, 0, a1);
      if(d == 0 || d * (c - L) <= 0.0) continue;
      int touch = 0;
      bool was = false;
      for(int i = 0; i < MathMin(n1, 240); i++)
      {
         bool t = (m1[i].low <= L + w && m1[i].high >= L - w);
         if(t && !was) touch++;
         was = t;
      }
      if(touch <= 2) gTagDir[52] = d;
   }
   //--- N16 last H1 and M15 candles the same colour + M1 3-candle flag broken that way
   int hcol = Sgn(h1[0].close - h1[0].open);
   if(hcol != 0 && hcol == Sgn(m15[0].close - m15[0].open))
   {
      double fh = MathMax(m1[1].high, MathMax(m1[2].high, m1[3].high)), fl = MathMin(m1[1].low, MathMin(m1[2].low, m1[3].low));
      if(fh - fl <= 1.2 * a1)
      {
         if(hcol > 0 && c > fh) gTagDir[53] = 1;
         if(hcol < 0 && c < fl) gTagDir[53] = -1;
      }
   }
   //--- N17 M15 broken swing high holds as support (low as resistance) + M1 inside bar broken that way
   bool ib = (m1[1].high <= m1[2].high && m1[1].low >= m1[2].low);
   for(int d = 1; d >= -1 && ib && gTagDir[54] == 0; d -= 2)
   {
      double sp[3];
      int sx[3];
      int cnt = Swings(m15, MathMin(n15, 80), d > 0, 3, sp, sx);
      for(int q = 0; q < cnt; q++)
      {
         double L = sp[q];
         bool brk = false;
         for(int t = sx[q] - 1; t >= 0 && !brk; t--) brk = (d * (m15[t].close - L) > 0.0);
         if(!brk) continue;
         bool at = (d > 0) ? (MathMin(m1[1].low, m1[2].low) <= L + w && m1[1].low >= L - 2.0 * w)
                           : (MathMax(m1[1].high, m1[2].high) >= L - w && m1[1].high <= L + 2.0 * w);
         if(at && d * (m15[0].close - L) > 0.0 && d * (c - ((d > 0) ? m1[2].high : m1[2].low)) > 0.0) gTagDir[54] = d;
         break; // the newest broken swing only
      }
   }
   //--- N19 M15 double bottom (top) + M1 close through the neckline
   for(int d = 1; d >= -1 && gTagDir[55] == 0; d -= 2)
   {
      double sp[2];
      int sx[2];
      if(Swings(m15, MathMin(n15, 80), d < 0, 2, sp, sx) < 2) continue;
      if(sx[0] > 30 || sx[1] - sx[0] < 5 || MathAbs(sp[0] - sp[1]) > 0.3 * a15) continue;
      double neck = (d > 0) ? m15[sx[0] + 1].high : m15[sx[0] + 1].low;
      for(int t = sx[0] + 1; t < sx[1]; t++) neck = (d > 0) ? MathMax(neck, m15[t].high) : MathMin(neck, m15[t].low);
      bool done = false;
      for(int t = sx[0] - 1; t >= 0 && !done; t--) done = (d * (m15[t].close - neck) > 0.0);
      if(!done && d * (c - neck) > 0.0 && d * (m1[1].close - neck) <= 0.0) gTagDir[55] = d;
   }
   //--- N20 H1 trend + M1 10-candle box: false break of the far side, close beyond the middle
   int hd = gT[T1H].dir;
   if(hd != 0)
   {
      double bh = m1[2].high, bl = m1[2].low;
      for(int i = 3; i <= 11; i++) { bh = MathMax(bh, m1[i].high); bl = MathMin(bl, m1[i].low); }
      double mid = (bh + bl) / 2.0;
      bool fake = (hd > 0) ? (MathMin(m1[0].low, m1[1].low) < bl) : (MathMax(m1[0].high, m1[1].high) > bh);
      if(bh > bl && bh - bl <= 2.5 * a1 && fake && col == hd && hd * (c - mid) > 0.0) gTagDir[56] = hd;
   }
}

void M15Entries()
{
   for(int k = 0; k < NM15; k++)
   {
      int tg = NSTR + NIND + k, d = gTagDir[tg];
      if(d == 0) continue;
      int s = Ix(d);
      if(Fresh(gM15Last[k][s], SIG_LIFE)) continue; // one trade per setup and side in 15 minutes
      if(TagWeight(tg) < 0.5 && (++gM15Skip[k]) % 10 != 0) continue; // learned: losing here, only every 10th signal
      if(TryEntry(d, "setup " + TAGN[tg])) gM15Last[k][s] = m1[0].time;
   }
}

// the 30 scalping setups (MASTER, S1-S10, I1-I20) that fired on the candle that just closed
void StratEntries()
{
   for(int k = 0; k < NSTR; k++)
      for(int s = 0; s < 2; s++)
      {
         if(gSig[k][s] == 0 || gSig[k][s] != m1[0].time) continue;
         int d = Sd(s);
         if(InpStrat == 1 && d != gTrend) continue;
         if(Fresh(gStLast[k][s], SIG_LIFE)) continue; // one trade per setup and side in 15 minutes (a level touch fires on every candle)
         if(TagWeight(k) < 0.5 && (++gStSkip[k]) % 10 != 0) continue; // learned: this setup loses here, only every 10th signal as a test
         if(TryEntry(d, "strategy " + TAGN[k])) gStLast[k][s] = m1[0].time;
      }
}

string BarSignal(int d) // re-entry patterns on the candle that just closed
{
   double a = A1(), c = m1[0].close;
   bool wick = (PinBar(m1, 0, a) == d);
   if(wick && InpReject)
   {
      int z = ZoneAt(m1[0].low, m1[0].high, 0, 6);
      if(z >= 0) return "rejection " + gZ[z].nm;
      double t = 0.15 * a;
      if(Hit(m1[0].low, m1[0].high, aE21[0] - t, aE21[0] + t)) return "rejection EMA21";
      if(Hit(m1[0].low, m1[0].high, gT[T1M].strong - t, gT[T1M].strong + t)) return (d > 0) ? "rejection HL" : "rejection LH";
   }
   string nm = "";
   if(wick && InpVwapPoc && VwPocAt(m1[0].low, m1[0].high, nm)) return "rejection " + nm;
   if(InpPullback && d * (m1[1].close - aE7[1]) <= 0.0 && d * (c - aE7[0]) > 0.0 && d * (m1[1].close - aE21[1]) > -0.5 * a) return "pullback EMA 7-21";
   if(InpRetrace && gT[T1M].st == d)
   {
      double leg = d * (gT[T1M].weak - gT[T1M].strong);
      double ex = (d > 0) ? MathMin(m1[0].low, MathMin(m1[1].low, m1[2].low)) : MathMax(m1[0].high, MathMax(m1[1].high, m1[2].high));
      double r = (leg > 0.0) ? d * (gT[T1M].weak - ex) / leg : 0.0;
      if(leg >= 3.0 * a && r >= 0.38 && r <= 0.62 && d * (c - m1[0].open) > 0.0 && d * (m1[1].close - m1[1].open) <= 0.0) return "retracement " + DoubleToString(100.0 * r, 0) + "%";
   }
   return "";
}

bool NewBar(datetime bt)
{
   if(!CalcTf(T1M)) return false;
   if(m1[0].time >= bt) return false;
   bool new5 = (gT[T5M].bar != iTime(_Symbol, PERIOD_M5, 1));
   bool newD = (gZn == 0 || gT[T1D].bar != iTime(_Symbol, PERIOD_D1, 1));
   for(int i = 1; i < NTF; i++) CalcTf(i);
   if(!gT[T5M].ok || !gT[T15M].ok || !gT[T1H].ok || !gT[T4H].ok) { gStatus = "WAITING FOR H1 / H4 HISTORY"; return false; }
   if(newD) BuildZones();
   if(new5 || gSesLast < 0) BuildSessions();
   VpUpdate();
   gAdx = CalcAdx();
   CalcBands();
   gVotes = CalcVotes();
   gBias = (gT[T1H].dir == gT[T4H].dir) ? gT[T1H].dir : 0;
   int e = Sgn(aE7[0] - aE21[0]);
   gSetup = (gT[T1M].st == e) ? e : 0;
   int eh = Sgn(gT[T1H].e7 - gT[T1H].e21);
   gTrend = (gT[T1H].dir != 0) ? gT[T1H].dir : eh;          // H1 trend (EMA 7/21 alone when structure disagrees)
   if(InpTrendMode == 0) gGo = (gBias != 0 && gSetup == gBias) ? gBias : 0;
   else gGo = (gTrend != 0 && e == gTrend) ? gTrend : 0;    // M1 EMA 7/21 on the side of the H1 trend
   Detect(new5);
   M15Detect();
   NDetect();
   LearnSweep();
   SidewaysDecide();
   TagsNow();
   gScore = ScoreFor((gBias != 0) ? gBias : gSetup);
   if(gVis && InpDraw && (new5 || newD || ObjectFind(0, gObj + "VWAP") < 0)) DrawLevels();
   return true;
}

//+------------------------------------------------------------------+
//| drawing and panel                                                 |
//+------------------------------------------------------------------+
void HLine(string nm, double px, color c, int st)
{
   string o = gObj + nm;
   if(px <= 0.0) { ObjectDelete(0, o); return; }
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_HLINE, 0, 0, px);
   ObjectSetDouble(0, o, OBJPROP_PRICE, px);
   ObjectSetInteger(0, o, OBJPROP_COLOR, c);
   ObjectSetInteger(0, o, OBJPROP_STYLE, st);
   ObjectSetInteger(0, o, OBJPROP_BACK, true);
   ObjectSetString(0, o, OBJPROP_TEXT, nm);
}
void Box(string nm, datetime t1, datetime t2, double top, double bot, color c, bool fill)
{
   string o = gObj + nm;
   if(ObjectFind(0, o) < 0) ObjectCreate(0, o, OBJ_RECTANGLE, 0, t1, top, t2, bot);
   ObjectSetInteger(0, o, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, o, OBJPROP_PRICE, 0, top);
   ObjectSetInteger(0, o, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, o, OBJPROP_PRICE, 1, bot);
   ObjectSetInteger(0, o, OBJPROP_COLOR, c);
   ObjectSetInteger(0, o, OBJPROP_FILL, fill);
   ObjectSetInteger(0, o, OBJPROP_BACK, true);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
}
void DrawLevels()
{
   color col[7] = {clrDarkViolet, clrPurple, clrMediumVioletRed, clrDarkOrange, clrDodgerBlue, clrTeal, clrSlateGray};
   datetime t2 = gBar + 7200, t1 = gBar - 6 * 3600;
   double w = ZoneW();
   ObjectsDeleteAll(0, gObj + "Z");
   for(int i = 0; i < gZn; i++)
   {
      string id = "Z" + IntegerToString(i);
      Box(id, t1, t2, gZ[i].px + w, gZ[i].px - w, col[gZ[i].tier], true);
      string o = gObj + id + "t";
      ObjectCreate(0, o, OBJ_TEXT, 0, t2, gZ[i].px);
      ObjectSetString(0, o, OBJPROP_TEXT, " " + gZ[i].nm);
      ObjectSetInteger(0, o, OBJPROP_COLOR, col[gZ[i].tier]);
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, o, OBJPROP_ANCHOR, ANCHOR_LEFT);
   }
   HLine("VWAP", gVwap, clrGold, STYLE_SOLID);
   HLine("VWAP+2SD", (gVwap > 0.0) ? gVwap + 2.0 * gVsd : 0.0, clrGoldenrod, STYLE_DOT);
   HLine("VWAP-2SD", (gVwap > 0.0) ? gVwap - 2.0 * gVsd : 0.0, clrGoldenrod, STYLE_DOT);
   HLine("POC", gPoc, clrDeepPink, STYLE_SOLID);
   HLine("POC yesterday", gPocY, clrDeepPink, STYLE_DOT);
   ObjectDelete(0, gObj + "RANGE");
   if(gVotes >= 4 && n1 > 20)
   {
      double h = m1[0].high, l = m1[0].low;
      for(int i = 0; i < 20; i++) { h = MathMax(h, m1[i].high); l = MathMin(l, m1[i].low); }
      Box("RANGE", m1[19].time, gBar, h, l, clrSilver, false);
   }
}
void Lbl(int row, string s, color c)
{
   string o = gObj + "L" + IntegerToString(row);
   if(ObjectFind(0, o) < 0)
   {
      ObjectCreate(0, o, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, 12);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, 54 + row * 16);
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, o, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
   }
   ObjectSetString(0, o, OBJPROP_TEXT, s);
   ObjectSetInteger(0, o, OBJPROP_COLOR, c);
}
void Btn(string id, string s, int x, color bg)
{
   string o = gObj + id;
   if(ObjectFind(0, o) < 0)
   {
      ObjectCreate(0, o, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, o, OBJPROP_XDISTANCE, x);
      ObjectSetInteger(0, o, OBJPROP_YDISTANCE, 24);
      ObjectSetInteger(0, o, OBJPROP_XSIZE, 92);
      ObjectSetInteger(0, o, OBJPROP_YSIZE, 24);
      ObjectSetInteger(0, o, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, o, OBJPROP_COLOR, clrWhite);
   }
   ObjectSetString(0, o, OBJPROP_TEXT, s);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, bg);
}
void Back() // dark plate behind the text, created first so that the text lies on top
{
   string o = gObj + "BACK";
   if(ObjectFind(0, o) >= 0) return;
   ObjectCreate(0, o, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, o, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, o, OBJPROP_XDISTANCE, 6);
   ObjectSetInteger(0, o, OBJPROP_YDISTANCE, 18);
   ObjectSetInteger(0, o, OBJPROP_XSIZE, 380);
   ObjectSetInteger(0, o, OBJPROP_YSIZE, 54 + 12 * 16 - 10);
   ObjectSetInteger(0, o, OBJPROP_BGCOLOR, C'18,22,30');
   ObjectSetInteger(0, o, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, o, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, o, OBJPROP_BACK, false);
   ObjectSetInteger(0, o, OBJPROP_SELECTABLE, false);
}
string DirTxt(int d) { return (d > 0) ? "UP" : ((d < 0) ? "DOWN" : "-"); }
string BiasTxt(const TfData &t) { return (t.ok && t.dir == 0) ? "MIXED" : DirTxt(t.dir); } // MIXED: structure and EMA 7/21 disagree
void Panel()
{
   if(!gVis || !InpDraw) return;
   if(gNow - gPanelMs < 500 && gNow >= gPanelMs) return;
   gPanelMs = gNow;
   Back();
   Btn("PAUSE", gPaused ? "START" : "PAUSE", 12, gPaused ? clrSeaGreen : clrDimGray);
   Btn("CLOSE", "CLOSE ALL", 108, clrFireBrick);
   Btn("RESUME", "RESUME", 204, gStopped ? clrSeaGreen : clrDimGray);
   color f = clrSilver;
   Lbl(0, "M1 TREND SCALPER v1.10  " + _Symbol + "  " + (gBtc ? "BTC" : "GOLD"), clrGold);
   Lbl(1, "Status: " + gStatus, gStopped ? clrTomato : f);
   Lbl(2, "Trend " + DirTxt(gTrend) + " | H1 " + BiasTxt(gT[T1H]) + " | H4 " + BiasTxt(gT[T4H]) + " | M1 " + DirTxt(gSetup), f);
   Lbl(3, "Score " + DirTxt((gBias != 0) ? gBias : gSetup) + " " + IntegerToString(gScore) + "/100 | setups " + ((InpStrat == 0) ? "OFF" : ((InpStrat == 1) ? "with trend" : "both sides")) + " | fast " + (InpFast ? "ON" : "OFF"), (gScore >= 60) ? clrLimeGreen : f);
   Lbl(4, "DCA lot " + DoubleToString(DcaLot(1), 2) + ((InpDcaAdd > 0.0) ? " +" + DoubleToString(InpDcaAdd, 2) : " x1.3") + " | step $" + DoubleToString(DcaStep(), (gBtc ? 0 : 2)) + ((DcaUsd() > 0.0) ? " input" : " auto") + " | ATR15 $" + DoubleToString(A15(), (gBtc ? 0 : 2)), f);
   for(int i = 0; i < 2; i++)
      Lbl(5 + i, ((i == 0) ? "BUY  " : "SELL ") + IntegerToString(gC[i].n) + " legs " + DoubleToString(gC[i].lots, 2) + " lot" +
          ((gC[i].nH > 0) ? " + hedge " + DoubleToString(gC[i].hlots, 2) : "") + "  " + DoubleToString(gC[i].net, 2), (gC[i].net >= 0.0) ? f : clrTomato);
   int lk = 0;
   double lp = 0.0;
   for(int i = 0; i < gPn; i++) if(gP[i].sl > 0.0) { lk++; lp += gP[i].net; }
   Lbl(7, "Locked-profit trades " + IntegerToString(lk) + "  " + DoubleToString(lp, 2), (lk > 0) ? clrLimeGreen : f);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   Lbl(8, "DD " + DoubleToString(MathMax(gRef - eq, 0.0), 2) + " (" + DoubleToString((gRef > 0.0) ? MathMax(100.0 * (gRef - eq) / gRef, 0.0) : 0.0, 1) + "%) stop at " +
       (DdOn() ? DoubleToString(MathMax(gRef - DdLimit(), 0.0), 2) : "OFF") + " | today " + DoubleToString(eq - gDayEq, 2), f);
   Lbl(9, "Recovery bank " + DoubleToString(gBank, 2) + " | wins " + IntegerToString(gAllW) + " / " + IntegerToString(gAllW + gAllL) +
       ((InpHpMult > 1.0) ? " | HP x" + DoubleToString(InpHpMult, 1) + " at " + IntegerToString(InpHpScore) + "+" : ""), f);
   int bi = -1;
   for(int k = 0; k < NTAG; k++) if(gW[k] + gL[k] >= LEARN_MIN && (bi < 0 || TagWeight(k) > TagWeight(bi))) bi = k;
   Lbl(10, "Best tag: " + ((bi < 0) ? "learning..." : TAGN[bi] + " " + DoubleToString(100.0 * gW[bi] / (gW[bi] + gL[bi]), 0) + "% of " + IntegerToString(gW[bi] + gL[bi])), f);
   Lbl(11, "Last: " + gLastEnt, f);
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| events                                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   string up = _Symbol;
   StringToUpper(up);
   gBtc = (StringFind(up, "BTC") >= 0 || StringFind(up, "XBT") >= 0);
   if(!gBtc && StringFind(up, "XAU") < 0 && StringFind(up, "GOLD") < 0)
   { Print("M1TS: only for Gold (XAUUSD / GOLD) and Bitcoin (BTCUSD)"); return INIT_PARAMETERS_INCORRECT; }
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
   { Print("M1TS: this EA needs a HEDGING account"); return INIT_FAILED; }
   if(InpStartLot <= 0.0 || InpMaxLots < InpStartLot || InpMartMult < 1.0 || InpMaxTrend < 1 || InpMaxLegs < 1 ||
      InpMartFrom < 1 || InpSpacing < 0.0 || InpTrailStart <= 0.0 || InpTrailSpread < 0.0 || InpTrailLoose <= 0.0 || InpTrailNormal <= 0.0 || InpTrailTight <= 0.0 ||
      InpDcaStep <= 0.0 || InpDcaNoZone < 1.0 || InpBasketTP <= 0.0 || InpBeLegs < 2 || InpHedgePct <= 0.0 || InpHedgePct > 100.0 || InpHedgeMin < 0.0 ||
      InpRecLegs < 1 || InpRecPct < 0.0 || InpRecPct > 100.0 || InpSysStep <= 0.0 || InpSysTarget <= 0.0 || InpEqStop < 0.0 || InpEqStop >= 100.0 || InpMaxDDMoney < 0.0 || InpDcaGold < 0.0 || InpDcaBtc < 0.0 || InpDcaLot < 0.0 || InpDcaAdd < 0.0 || InpHpMult < 1.0 || InpHpMult > 100.0 || InpHpScore < 50 || InpHpScore > 100 || InpStrat < 0 || InpStrat > 2 ||
      InpStopHours < 0 || InpDayLoss < 0.0 || InpDayLock < 0.0 || InpTrendMode < 0 || InpTrendMode > 1)
   { Print("M1TS: an input value is out of range"); return INIT_PARAMETERS_INCORRECT; }
   gPt = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   gTs = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(gTs <= 0.0) gTs = gPt;
   if(gTs <= 0.0 || gPt <= 0.0) { Print("M1TS: the broker sends no price data for this symbol yet"); return INIT_FAILED; }
   gPfx = "M1TS_" + IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + "_" + IntegerToString((long)InpMagic) + "_" + _Symbol + "_";
   gObj = "M1TS_";
   gVis = (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE));
   trade.SetDeviationInPoints(50);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.LogLevel(LOG_LEVEL_ERRORS);
   ZeroState();
   //--- state of the last run
   gRef = Gv("REF", AccountInfoDouble(ACCOUNT_BALANCE));
   gBank = Gv("BANK", 0.0); gCommLot = Gv("COMM", 0.0);
   gStopped = (Gv("STOP", 0.0) > 0.5); gStopAt = (datetime)(long)Gv("STOPAT", 0.0); gPaused = (Gv("PAUSE", 0.0) > 0.5); gCloseAll = (Gv("CALL", 0.0) > 0.5);
   gDay = (int)Gv("DAY", -1.0); gDayEq = Gv("DAYEQ", 0.0); gDayPeak = Gv("DAYPK", 0.0);
   for(int i = 0; i < 2; i++)
   {
      string s = IntegerToString(i);
      gPeak[i] = Gv("PK" + s, 0.0); gHc[i] = Gv("HC" + s, 0.0); gClosing[i] = (Gv("CL" + s, 0.0) > 0.5); gHedgeCool[i] = Gv("CD" + s, 0.0);
   }
   LearnLoad();
   MqlTick t;
   if(SymbolInfoTick(_Symbol, t)) { gBid = t.bid; gAsk = t.ask; gNow = (long)t.time_msc; gSpAvg = t.ask - t.bid; }
   Snap();
   gDepMs = Gv("DEPMS", (double)TimeTradeServer() * 1000.0);
   gBalOld = AccountInfoDouble(ACCOUNT_BALANCE); gBalNew = gBalOld; gBalDrop = gRef; gBalAt = gNow;
   SyncMoney();
   LearnSweep(); // trades closed while the EA was off
   //--- sister symbol for the SMT tag (live only)
   gSmt = "";
   if(!MQLInfoInteger(MQL_TESTER))
   {
      string s = _Symbol;
      if(gBtc) { StringReplace(s, "BTC", "ETH"); StringReplace(s, "XBT", "ETH"); }
      else { StringReplace(s, "XAU", "XAG"); StringReplace(s, "GOLD", "SILVER"); }
      bool cust = false;
      if(s != _Symbol && SymbolExist(s, cust) && SymbolSelect(s, true)) gSmt = s;
   }
   if(!DdOn()) Print("M1TS: WARNING, the equity stop (% and $) is OFF. Nothing limits the loss.");
   double px0 = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   Print("M1TS: ", gBtc ? "BTC" : "GOLD", " detected, DCA step ", (DcaUsd() > 0.0) ? "$" + DoubleToString(DcaUsd(), 2) + " (input)" : "auto = 1 x ATR M15",
         ". Suggested: Gold $5, BTC $200 (about 1 x ATR M15; the panel shows the live ATR)");
   if(DcaUsd() > 0.0 && px0 > 0.0 && (DcaUsd() < px0 * 0.0005 || DcaUsd() > px0 * 0.02))
      Print("M1TS: WARNING, DCA step $", DoubleToString(DcaUsd(), 2), " looks wrong for ", _Symbol, " at ", DoubleToString(px0, 2), " (Gold and BTC have their own step input)");
   if(InpHpMult > 1.0)
   {
      Print("M1TS: high probability ON: lot x", DoubleToString(InpHpMult, 1), " = ", DoubleToString(NormLot(InpStartLot * InpHpMult), 2), " when the score is ", InpHpScore, "+ and H1, H4 and M1 agree");
      if(InpStartLot * InpHpMult > InpMaxLots + 1e-9) Print("M1TS: NOTE, max total lot ", DoubleToString(InpMaxLots, 2), " is below the high-probability lot: it is cut to what fits");
   }
   double plan = InpStartLot;
   string legs = "";
   for(int k = 1; k <= InpMaxLegs; k++) { plan += DcaLot(k); if(k <= 5) legs += DoubleToString(DcaLot(k), 2) + " "; }
   Print("M1TS: DCA lots ", legs, (InpMaxLegs > 5) ? "..." : "", " | one side with all ", InpMaxLegs, " legs = ", DoubleToString(plan, 2), " lot");
   if(plan > InpMaxLots + 1e-9)
      Print("M1TS: NOTE, max total lot ", DoubleToString(InpMaxLots, 2), " stops DCA before leg ", InpMaxLegs, " (all legs need ", DoubleToString(plan, 2), ")");
   if(gStopped) Print("M1TS: still STOPPED by the equity stop of an earlier run: press RESUME", (InpStopHours > 0) ? " or wait " + IntegerToString(InpStopHours) + " h" : "");
   if(gPaused)  Print("M1TS: still PAUSED from an earlier run: press PAUSE to start");
   Print("M1TS: ready on ", _Symbol, ", balance reference ", DoubleToString(gRef, 2), ", SMT symbol ", (gSmt == "") ? "none" : gSmt);
   return INIT_SUCCEEDED;
}

void ZeroState() // globals survive a change of inputs or timeframe
{
   for(int i = 0; i < NTF; i++) { gT[i].ok = false; gT[i].bar = 0; }
   for(int k = 0; k < NSTR; k++) { gSig[k][0] = 0; gSig[k][1] = 0; }
   gMajT[0] = 0; gMajT[1] = 0; gHedgeDd[0] = 0.0; gHedgeDd[1] = 0.0;
   for(int k = 0; k < NSTR; k++) { gStLast[k][0] = 0; gStLast[k][1] = 0; }
   for(int k = 0; k < NM15; k++) { gM15Last[k][0] = 0; gM15Last[k][1] = 0; gM15Skip[k] = 0; }
   gMajLvl[0] = 0.0; gMajLvl[1] = 0.0; ArrayInitialize(gStSkip, 0);
   for(int k = 0; k < NSW; k++) { gSwT[k][0] = 0; gSwT[k][1] = 0; }
   for(int i = 0; i < 2; i++)
   {
      gFvgT[i] = 0; gMssT[i] = 0; gBrkT[i] = 0; gB5T[i] = 0; gIfT[i] = 0; gObT[i] = 0; gMbT[i] = 0;
      gEntBar[i] = 0; gSent[i] = 0; gLegAlert[i] = 0;
   }
   ArrayInitialize(gVwHist, 0.0);
   ArrayInitialize(gTagDir, 0);
   gAllW = 0; gAllL = 0; gSbState = 0; gSbN = 0; gSbPL = 0.0; gSbUntil = 0; gSbSent = 0;
   gZn = 0; gVday = -1; gVlast = 0; gPoc = 0.0; gPocY = 0.0; gVwap = 0.0; gSesLast = -1; gJudasDay = -1; gAccT = 0;
   gBar = 0; gReady = false; gPrevGo = 0; gBias = 0; gSetup = 0; gTrend = 0; gGo = 0; gVotes = 0; gSaid = ""; gSaidMs = 0; gRetry = 0; gCloseRetry = 0; gPanelMs = 0; gSaveMs = 0; gNewsRead = 0;
   gStatus = "STARTING";
}

void OnDeinit(const int reason)
{
   SaveState();
   LearnSave();
   if(MQLInfoInteger(MQL_TESTER)) PrintReport();
   ObjectsDeleteAll(0, gObj);
}
void PrintReport()
{
   Print("M1TS: trend trades won ", gAllW, " lost ", gAllL);
   for(int k = 0; k < NTAG; k++)
      if(gW[k] + gL[k] > 0) Print("M1TS: tag ", TAGN[k], " ", gW[k], "/", gW[k] + gL[k], " = ", DoubleToString(100.0 * gW[k] / (gW[k] + gL[k]), 0), "%");
}

void OnTick()
{
   MqlTick t;
   if(!SymbolInfoTick(_Symbol, t) || t.bid <= 0.0 || t.ask <= 0.0) return;
   gBid = t.bid; gAsk = t.ask; gNow = (long)t.time_msc;
   double sp = gAsk - gBid;
   gSpAvg = (gSpAvg <= 0.0) ? sp : gSpAvg + (sp - gSpAvg) / 2000.0;
   trade.SetDeviationInPoints((ulong)MathMax(50.0, MathRound(3.0 * sp / gPt)));
   Snap();
   Guard();
   bool nb = false;
   datetime bt = iTime(_Symbol, PERIOD_M1, 0);
   if(bt > 0 && bt != gBar)
   {
      datetime old = gBar;
      gBar = bt;
      nb = NewBar(bt);
      if(nb) gReady = true;
      else gBar = old;   // history not ready: again at the next tick
   }
   if(gReady && !gCloseAll)
   {
      for(int ix = 0; ix < 2; ix++)
      {
         if(gClosing[ix]) { CloseCycle(ix, "again"); continue; }
         if(InpSystem == SYS_CUSTOM) ManageCustom(ix, nb);
         else ManageSystem(ix, nb);
      }
      Recover();
      int go = gGo;
      if(go == 0) gStatus = gStopped ? ((InpStopHours > 0) ? "STOPPED BY EQUITY STOP (RESUME or wait)" : "STOPPED BY EQUITY STOP (press RESUME)") : (gPaused ? "PAUSED" : ((InpTrendMode != 0) ? ((gTrend == 0) ? "NO H1 TREND" : "WAITING: M1 EMA 7/21 AGAINST THE H1 TREND") : ((gBias == 0) ? "NO CLEAR BIAS: NO NEW TRADE" : "WAITING FOR M1 SETUP")));
      if(nb && go != 0)
      {
         string why = (go != gPrevGo) ? "setup" : BarSignal(go);
         if(why != "") TryEntry(go, why);
      }
      if(nb) gPrevGo = go;
      if(nb && InpStrat > 0) StratEntries();
      if(nb && InpM15) M15Entries();
      if(go != 0 && InpContin && ((go > 0) ? gBid > m1[0].high : gBid < m1[0].low)) TryEntry(go, "candle break");
   }
   if(gNow - gSaveMs > 30000) { gSaveMs = gNow; SaveState(); }
   // why no new trade: written to the Experts tab when it changes, at most once a minute
   if(gStatus != gSaid && gStatus != "TRADING" && gNow - gSaidMs >= 60000)
   {
      gSaid = gStatus; gSaidMs = gNow;
      Print("M1TS: status ", gStatus);
   }
   Panel();
}

void OnTradeTransaction(const MqlTradeTransaction &tr, const MqlTradeRequest &rq, const MqlTradeResult &rs)
{
   if(tr.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(tr.deal_type == DEAL_TYPE_BALANCE) { SyncMoney(); return; }
   if(tr.symbol != _Symbol || !HistoryDealSelect(tr.deal)) return;
   long en = HistoryDealGetInteger(tr.deal, DEAL_ENTRY), id = HistoryDealGetInteger(tr.deal, DEAL_POSITION_ID);
   if(en == DEAL_ENTRY_IN)
   {
      long mg = HistoryDealGetInteger(tr.deal, DEAL_MAGIC) - (long)InpMagic;
      double v = HistoryDealGetDouble(tr.deal, DEAL_VOLUME), c = HistoryDealGetDouble(tr.deal, DEAL_COMMISSION);
      if(mg >= 0 && mg <= 2 && v > 0.0) gCommLot = -2.0 * c / v; // entry + exit
      return;
   }
   if(PositionSelectByTicket((ulong)id)) return; // closed in part only
   Snap();
   LearnClosed(id);
}

void OnChartEvent(const int id, const long &lp, const double &dp, const string &s)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(s == gObj + "PAUSE")  { gPaused = !gPaused; Print("M1TS: ", gPaused ? "paused" : "started"); }
   else if(s == gObj + "CLOSE") { gCloseAll = true; gPaused = true; Print("M1TS: CLOSE ALL pressed, EA paused"); }
   else if(s == gObj + "RESUME") Resume(false);
   else return;
   ObjectSetInteger(0, s, OBJPROP_STATE, false);
   gPanelMs = 0;
   SaveState();
   Panel();
}
//+------------------------------------------------------------------+
