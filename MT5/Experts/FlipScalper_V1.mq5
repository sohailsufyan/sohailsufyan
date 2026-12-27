//+------------------------------------------------------------------+
//|                                               FlipScalper_V1.mq5  |
//|   Aggressive any-symbol scalper, watched by hand from the panel.  |
//+------------------------------------------------------------------+
//| WHAT IT DOES                                                      |
//|   Four setups, all in the direction of the structure trend:       |
//|   TM  - tick momentum: a burst inside 10 s that holds 1.5 s       |
//|         (2.5 s in Normal mode), keeping 60% of the move.          |
//|   SWB - swing breakout: stop order at the latest unbroken M5      |
//|         swing high (buy) / low (sell); one trade per level.       |
//|   ZN  - 15M one-candle zone: last closed trend candle of M15      |
//|         (bull: close..low, bear: high..close), price in the zone, |
//|         M1 closes below its 20-MA and the next closes back above  |
//|         (buy; sell mirrored). Many scalps from one zone.          |
//|   SWP - liquidity sweep: M5 candle wicks through the last M5      |
//|         swing against the trend and closes back (aggressive       |
//|         entry), while a 30M/15M liquidity pool waits ahead.       |
//|   TR  - start: right after it is attached (no trade open) the     |
//|         first trade goes in the trend direction at once.          |
//|   STK - trend stack: trend TF + M5 the same way and the tick tape |
//|         with them -> a trade at each new high (buy) / low (sell)  |
//|         of the M1 candle, every 0.3 x ATR(M1) of progress. No cap |
//|         per candle: the open-risk cap decides how many.           |
//|   Trend: BOS-anchored structure engine on the trend timeframe     |
//|   (body close only, wick breaks are sweeps), H1 if it is flat.    |
//|   Buy and sell signals at the same time: the tick tape decides.   |
//|                                                                   |
//| RISK                                                              |
//|   SL on every trade beyond the swing + ATR buffer. Panel HEDGE    |
//|   MODE (hedging accounts): no loss-side SL; at -1R an opposite    |
//|   hedge of the same lot locks the loss; when M5 + trend TF agree  |
//|   up to 2 recovery trades (half lot) go that way, each gets its   |
//|   SL at entry once 0.5R in profit; the whole group closes once it |
//|   nets +10% of the risk. No fixed TP:                             |
//|   half closes at 1R. Trail lock: when price moves the Trail start |
//|   ($ of price) in profit, or 1R, whichever comes first, the SL    |
//|   goes to entry and trailing starts. Trend strong in the trade    |
//|   direction -> loose trail (1.5 x), trend turned against -> tight |
//|   (0.4 x). The SL never goes back behind the entry.               |
//|   Lot from the risk % of the EA capital; it grows with the        |
//|   capital (compounding). Risk is booked at the lot really sent    |
//|   (max lot, min lot, margin), not the planned amount.             |
//|   Confidence score 0-5 (H1 trend,                                 |
//|   discount/premium, sweep before, tick tape, London/NY): 3+ full  |
//|   risk, 2 = 75%, 0-1 = half. Self-learning per setup and session  |
//|   lowers the lot of a weak setup (never to zero). Room to move:   |
//|   an opposite M15 swing closer than 1R halves the lot.            |
//|   Flip: equity at the target x the cycle start -> alert, phone    |
//|   push, and the floor (start + ratchet % of the profit) locks.    |
//|   Lots are then sized on the money above the floor only; at the   |
//|   floor no new entries until RESET FLIP.                          |
//|                                                                   |
//| NEVER                                                             |
//|   No spread filter, no cool-down, no wait, no daily stop. Open    |
//|   risk is capped by the capital: 5 x the risk % (trades at        |
//|   breakeven do not count) and free margin stays >= 30% of the     |
//|   equity. Touches only positions and orders with its own magic    |
//|   number on this chart's symbol.                                  |
//|                                                                   |
//| WHAT CAN GO WRONG                                                 |
//|   Fast markets slip past the SL. In HEDGE MODE a locked loss      |
//|   stays open and holds margin until price allows the recovery,    |
//|   and a reversal hurts the recovery trades. Stacked trades        |
//|   multiply the risk. Aggressive risk can lose a large part of the |
//|   capital in a losing streak (10 losses at 3% = about -26%).      |
//|   Wide spreads eat scalp profits. No profit is guaranteed: test   |
//|   on demo first, "Every tick based on real ticks" in the tester.  |
//+------------------------------------------------------------------+
#property copyright "FlipScalper"
#property version   "1.10"
#property description "Aggressive any-symbol scalper: tick momentum, swing breakout, 15M zone reclaim, liquidity sweep."
#property description "SL beyond the swing, half at 1R, trend-aware trailing, compounding, flip alert + ratchet lock."

#include <Trade/Trade.mqh>

enum ENUM_FS_MODE
{
   FS_AGGRESSIVE = 0, // Aggressive
   FS_NORMAL     = 1  // Normal (half risk, stricter tick momentum)
};

input group "Risk"
input double          InpRiskPct    = 3.0;           // Risk % per trade (of the EA capital)
input double          InpCapital    = 0.0;           // EA capital ($) for risk and flip (0 = account equity)
input double          InpMaxLot     = 0.0;           // Max lot per trade (0 = broker limit)
input double          InpSlBufAtr   = 0.3;           // SL buffer beyond the swing (x ATR M5)
input group "Exit"
input double          InpPartialPct = 50.0;          // Close this % at 1R, then SL to entry
input double          InpTrailAtr   = 1.0;           // Trailing distance (x ATR M5; loose 1.5x, tight 0.4x)
input double          InpTrailStartUsd = 0.0;        // Trail start: price move ($) that locks SL at entry (0 = at 1R)
input group "Flip"
input double          InpFlipTarget = 2.0;           // Flip target (x the cycle start)
input double          InpRatchetPct = 50.0;          // Ratchet: % of the profit locked at each flip
input group "General"
input ENUM_TIMEFRAMES InpTrendTF    = PERIOD_M15;    // Trend timeframe (structure engine)
input ulong           InpMagic      = 183001;        // Magic number
input ENUM_FS_MODE    InpMode       = FS_AGGRESSIVE; // Mode

//--- fixed (built in)
#define TICK_BUF   1024
#define SC_MAX     8
#define SETUP_N    8
#define ST_TM      0
#define ST_SWB     1
#define ST_ZN      2
#define ST_SWP     3
#define ST_TR      4
#define ST_STK     5
#define ST_HDG     6
#define ST_REC     7
const int    FRAC_N     = 2;      // swing point = 2 bars on each side
const int    MAX_OPEN   = 50;     // sanity cap on open trades (the risk cap normally binds first)
const double RISK_CAP_X = 5.0;    // open risk up to 5 x the risk % of the capital
const double MARGIN_KEEP = 0.30;  // free margin kept >= 30% of the equity
const double LOOSE_MULT = 1.5;    // trail when the trend is strong in the trade direction
const double TIGHT_MULT = 0.4;    // trail when the trend turned against the trade
const int    TM_WIN_MS  = 10000;  // tick momentum window
const double TM_KEEP    = 0.6;    // the burst must keep 60% of its move
const double TAPE_MIN   = 0.10;   // tick tape pressure that counts as agreement
const int    TAPE_MS    = 30000;  // tick tape window

CTrade   trade;
string   gSetupCode[SETUP_N] = {"TM", "SWB", "ZN", "SWP", "TR", "STK", "HDG", "REC"};
string   gObj = "";

//--- ticks
long     gTkMs[TICK_BUF];
double   gTkBid[TICK_BUF], gTkAsk[TICK_BUF];
int      gTkHead = -1, gTkCnt = 0;

//--- structure cache
struct StructInfo
{
   int    dir;     // 1 up, -1 down, 0 none / choppy
   double strong;  // up: strong low, down: strong high
   double weak;    // up: weak high, down: weak low
};
ENUM_TIMEFRAMES gScTf[SC_MAX];
datetime        gScBar[SC_MAX];
StructInfo      gScInfo[SC_MAX];
int             gScN = 0;

//--- ATR cache [0] M1, [1] M5, [2] M15
double   gAtrVal[3];
datetime gAtrBar[3];

//--- tick momentum
int      gTmCand = 0;
long     gTmCandMs = 0, gTmSigMs = 0;
double   gTmPx0 = 0.0, gTmPeak = 0.0;

//--- candidates of this tick
int      gCandSetup[8], gCandDir[8];
double   gCandSl[8];
int      gCandN = 0;

//--- state (saved in terminal global variables)
double   gStart = 0.0, gFloor = 0.0, gCycleBase = 0.0, gCapIn = -1.0;
datetime gStartTime = 0;
int      gFlips = 0;
double   gLotAdj = 1.0;
int      gSide = 0;              // 0 both, 1 buy only, -1 sell only
bool     gPaused = false, gSlOn = true;
datetime gUsedH = 0, gUsedL = 0; // swing levels already traded
int      gLW[SETUP_N * 3], gLL[SETUP_N * 3];
double   gClosedPL = 0.0;

//--- run time
datetime gLastM1 = 0, gLastM5 = 0;
long     gMgmtMs = 0, gPendMs = 0, gPanelMs = 0;
string   gStatus = "READY", gLastSig = "-", gLastRes = "-";
double   gZoneTop = 0.0, gZoneBot = 0.0;
int      gZoneDir = 0;
bool     gKick = false;          // first trade right after attach
int      gStkDir = 0;            // trend stack
double   gStkPx = 0.0;
datetime gHedgeRetry = 0;

//--- prototypes (used before their definition)
bool   HedgeAllowed();
ulong  OpenRaw(int dir, double lots, int setup, ulong gid, int role, double gm, bool checkMargin);

//+------------------------------------------------------------------+
//| helpers                                                           |
//+------------------------------------------------------------------+
string Pfx() { return "FS" + IntegerToString((long)InpMagic) + "_" + _Symbol + "_"; }
string TkKey(ulong id, string k) { return Pfx() + "T" + IntegerToString((long)id) + "_" + k; }
void   TkSet(ulong id, string k, double v) { GlobalVariableSet(TkKey(id, k), v); }
double TkGet(ulong id, string k) { string n = TkKey(id, k); return GlobalVariableCheck(n) ? GlobalVariableGet(n) : -1.0; }
bool   TkHas(ulong id) { return GlobalVariableCheck(TkKey(id, "I")); }
void   TkDelete(ulong id) { GlobalVariablesDeleteAll(Pfx() + "T" + IntegerToString((long)id) + "_"); }

double CurBid() { return SymbolInfoDouble(_Symbol, SYMBOL_BID); }
double CurAsk() { return SymbolInfoDouble(_Symbol, SYMBOL_ASK); }

double NormPx(double p)
{
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts <= 0.0) ts = _Point;
   return NormalizeDouble(MathRound(p / ts) * ts, _Digits);
}

double StopsDist()
{
   long sl = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   long fz = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL);
   return (double)MathMax(sl, fz) * _Point;
}

double VolMin() { return SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN); }

double NormLotDown(double v)
{
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0.0) st = 0.01;
   double r = MathFloor(v / st + 1e-9) * st;
   int dg = (int)MathMax(0.0, MathCeil(-MathLog10(st) - 1e-6));
   return NormalizeDouble(r, dg);
}

bool IsOurs(ulong magic, string sym) { return (magic == InpMagic && sym == _Symbol); }

string DirTxt(int d) { return (d > 0) ? "UP" : ((d < 0) ? "DN" : "--"); }
string TfName(ENUM_TIMEFRAMES tf) { return StringSubstr(EnumToString(tf), 7); }
string SesName(int s) { return (s == 2) ? "NY" : ((s == 1) ? "LDN" : "ASIA"); }

void Notify(string m)
{
   Print(m);
   if(MQLInfoInteger(MQL_TESTER)) return;
   Alert(m);
   SendNotification(m);
}

//+------------------------------------------------------------------+
//| state                                                             |
//+------------------------------------------------------------------+
void SaveState()
{
   string p = Pfx();
   GlobalVariableSet(p + "START", gStart);
   GlobalVariableSet(p + "STIME", (double)gStartTime);
   GlobalVariableSet(p + "CAPIN", gCapIn);
   GlobalVariableSet(p + "FLOOR", gFloor);
   GlobalVariableSet(p + "CBASE", gCycleBase);
   GlobalVariableSet(p + "FLIPS", (double)gFlips);
   GlobalVariableSet(p + "LOTADJ", gLotAdj);
   GlobalVariableSet(p + "SIDE", (double)gSide);
   GlobalVariableSet(p + "PAUSE", gPaused ? 1.0 : 0.0);
   GlobalVariableSet(p + "SLON", gSlOn ? 1.0 : 0.0);
   GlobalVariableSet(p + "USEDH", (double)gUsedH);
   GlobalVariableSet(p + "USEDL", (double)gUsedL);
}

double GvOr(string k, double def) { string n = Pfx() + k; return GlobalVariableCheck(n) ? GlobalVariableGet(n) : def; }

void LoadState()
{
   gStart     = GvOr("START", 0.0);
   gStartTime = (datetime)(long)GvOr("STIME", 0.0);
   gCapIn     = GvOr("CAPIN", -1.0);
   gFloor     = GvOr("FLOOR", 0.0);
   gCycleBase = GvOr("CBASE", 0.0);
   gFlips     = (int)GvOr("FLIPS", 0.0);
   gLotAdj    = GvOr("LOTADJ", 1.0);
   gSide      = (int)GvOr("SIDE", 0.0);
   gPaused    = (GvOr("PAUSE", 0.0) > 0.5);
   gSlOn      = (GvOr("SLON", 1.0) > 0.5);
   gUsedH     = (datetime)(long)GvOr("USEDH", 0.0);
   gUsedL     = (datetime)(long)GvOr("USEDL", 0.0);
   if(gLotAdj < 0.25 || gLotAdj > 3.0) gLotAdj = 1.0;
   if(gSide < -1 || gSide > 1) gSide = 0;
   for(int i = 0; i < SETUP_N * 3; i++)
   {
      gLW[i] = (int)GvOr("LW" + IntegerToString(i), 0.0);
      gLL[i] = (int)GvOr("LL" + IntegerToString(i), 0.0);
   }
}

//+------------------------------------------------------------------+
//| market data                                                       |
//+------------------------------------------------------------------+
double CalcAtr(ENUM_TIMEFRAMES tf, int n)
{
   MqlRates r[];
   int got = CopyRates(_Symbol, tf, 1, n + 1, r); // oldest first, closed bars
   if(got < n + 1) return 0.0;
   double s = 0.0;
   for(int i = 1; i < got; i++)
      s += MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - r[i - 1].close), MathAbs(r[i].low - r[i - 1].close)));
   return s / (got - 1);
}

double AtrTf(ENUM_TIMEFRAMES tf, int slot)
{
   datetime bt = iTime(_Symbol, tf, 1);
   if(bt != gAtrBar[slot] || gAtrVal[slot] <= 0.0)
   {
      double v = CalcAtr(tf, 14);
      if(v > 0.0) { gAtrVal[slot] = v; gAtrBar[slot] = bt; }
   }
   return gAtrVal[slot];
}
double Atr1()  { return AtrTf(PERIOD_M1, 0); }
double Atr5()  { return AtrTf(PERIOD_M5, 1); }
double Atr15() { return AtrTf(PERIOD_M15, 2); }

// session by GMT hour: 0 Asia, 1 London, 2 New York (overlap counts as NY)
int SessionIx()
{
   MqlDateTime t;
   TimeToStruct(TimeGMT(), t);
   if(t.hour >= 12 && t.hour < 21) return 2;
   if(t.hour >= 7 && t.hour < 12)  return 1;
   return 0;
}

void TickPush(const MqlTick &t)
{
   if(t.bid <= 0.0 || t.ask <= 0.0) return;
   long ms = (long)t.time_msc;
   if(ms <= 0) ms = (long)t.time * 1000;
   if(gTkCnt > 0 && ms == gTkMs[gTkHead] && t.bid == gTkBid[gTkHead] && t.ask == gTkAsk[gTkHead]) return;
   gTkHead = (gTkHead + 1) % TICK_BUF;
   gTkMs[gTkHead]  = ms;
   gTkBid[gTkHead] = t.bid;
   gTkAsk[gTkHead] = t.ask;
   if(gTkCnt < TICK_BUF) gTkCnt++;
}

// buy minus sell ticks over the window, -1..1
double TapePressure(int winMs)
{
   if(gTkCnt < 3) return 0.0;
   long now = gTkMs[gTkHead];
   int up = 0, dn = 0;
   for(int j = 0; j + 1 < gTkCnt; j++)
   {
      int ix = (gTkHead - j + TICK_BUF) % TICK_BUF;
      int ip = (ix - 1 + TICK_BUF) % TICK_BUF;
      if(now - gTkMs[ix] > winMs) break;
      if(gTkBid[ix] > gTkBid[ip]) up++;
      else if(gTkBid[ix] < gTkBid[ip]) dn++;
   }
   return (up + dn > 0) ? (double)(up - dn) / (double)(up + dn) : 0.0;
}

//+------------------------------------------------------------------+
//| swing points (series index: 0 = forming bar)                      |
//| the most recent confirmed swing high (hi) / low that no bar from  |
//| minShift up to it has taken out yet                               |
//+------------------------------------------------------------------+
bool LastFractal(ENUM_TIMEFRAMES tf, bool hi, int minShift, int lookback, double &lvl, int &sh)
{
   lvl = 0.0;
   sh  = -1;
   double h[], l[];
   ArraySetAsSeries(h, true);
   ArraySetAsSeries(l, true);
   int need = lookback + FRAC_N + 1;
   if(CopyHigh(_Symbol, tf, 0, need, h) < need || CopyLow(_Symbol, tf, 0, need, l) < need) return false;
   double after = hi ? -DBL_MAX : DBL_MAX; // extreme of the bars after the candidate
   for(int s = minShift; s < minShift + FRAC_N; s++) after = hi ? MathMax(after, h[s]) : MathMin(after, l[s]);
   for(int j = minShift + FRAC_N; j + FRAC_N < need; j++)
   {
      bool f = true;
      for(int k = 1; k <= FRAC_N; k++)
      {
         if(hi) { if(h[j] <= h[j - k] || h[j] <= h[j + k]) { f = false; break; } }
         else   { if(l[j] >= l[j - k] || l[j] >= l[j + k]) { f = false; break; } }
      }
      if(f && (hi ? (after <= h[j]) : (after >= l[j])))
      {
         lvl = hi ? h[j] : l[j];
         sh  = j;
         return true;
      }
      after = hi ? MathMax(after, h[j]) : MathMin(after, l[j]);
   }
   return false;
}

//+------------------------------------------------------------------+
//| STRUCTURE ENGINE: BOS-anchored swings, body close only.           |
//| Up: strong low = the lowest point that led to the last bullish    |
//| BOS, weak high = the highest point after it. A continuation BOS   |
//| needs a close above a new swing high; a true shift needs a close  |
//| beyond the strong level. No BOS in the last 60 bars = choppy (0). |
//+------------------------------------------------------------------+
bool StructCalc(ENUM_TIMEFRAMES tf, StructInfo &s)
{
   s.dir = 0; s.strong = 0.0; s.weak = 0.0;
   MqlRates r[];
   int n = CopyRates(_Symbol, tf, 1, 200, r); // oldest first, closed bars
   if(n < 40) return false;
   int t = 0, lastBos = 0, swHi = 0, swLi = 0;
   double swH = 0.0, swL = 0.0, strong = 0.0, weak = 0.0;
   for(int i = FRAC_N; i < n; i++)
   {
      int j = i - FRAC_N; // a swing at j is confirmed at i
      if(j >= FRAC_N)
      {
         bool fh = true, fl = true;
         for(int k = 1; k <= FRAC_N; k++)
         {
            if(r[j].high <= r[j - k].high || r[j].high <= r[j + k].high) fh = false;
            if(r[j].low  >= r[j - k].low  || r[j].low  >= r[j + k].low)  fl = false;
         }
         if(fh) { swH = r[j].high; swHi = j; }
         if(fl) { swL = r[j].low;  swLi = j; }
      }
      double c = r[i].close;
      bool bull = (t >= 0 && swH > 0.0 && c > swH) || (t < 0 && strong > 0.0 && c > strong);
      bool bear = (t <= 0 && swL > 0.0 && c < swL) || (t > 0 && strong > 0.0 && c < strong);
      if(bull)
      {
         int from = (t != 0) ? lastBos : swHi;
         double lo = r[from].low;
         for(int q = from; q <= i; q++) if(r[q].low < lo) lo = r[q].low;
         t = 1; strong = lo; weak = r[i].high; lastBos = i; swH = 0.0;
      }
      else if(bear)
      {
         int from = (t != 0) ? lastBos : swLi;
         double hi = r[from].high;
         for(int q = from; q <= i; q++) if(r[q].high > hi) hi = r[q].high;
         t = -1; strong = hi; weak = r[i].low; lastBos = i; swL = 0.0;
      }
      else
      {
         if(t > 0 && r[i].high > weak) weak = r[i].high;
         if(t < 0 && r[i].low < weak)  weak = r[i].low;
      }
   }
   if(n - 1 - lastBos > 60) t = 0; // no structure break for a long time: choppy
   s.dir = t; s.strong = strong; s.weak = weak;
   return true;
}

int StructIx(ENUM_TIMEFRAMES tf)
{
   int ix = -1;
   for(int i = 0; i < gScN; i++) if(gScTf[i] == tf) { ix = i; break; }
   if(ix < 0)
   {
      if(gScN >= SC_MAX) return 0;
      ix = gScN;
      gScN++;
      gScTf[ix]  = tf;
      gScBar[ix] = 0;
      gScInfo[ix].dir = 0; gScInfo[ix].strong = 0.0; gScInfo[ix].weak = 0.0;
   }
   datetime bt = iTime(_Symbol, tf, 1);
   if(bt != 0 && gScBar[ix] != bt && StructCalc(tf, gScInfo[ix])) gScBar[ix] = bt;
   return ix;
}

int StructDir(ENUM_TIMEFRAMES tf) { return gScInfo[StructIx(tf)].dir; }

int TrendDir()
{
   int d = StructDir(InpTrendTF);
   if(d == 0 && InpTrendTF != PERIOD_H1) d = StructDir(PERIOD_H1);
   return d;
}

//+------------------------------------------------------------------+
//| money                                                             |
//+------------------------------------------------------------------+
double EaFloating()
{
   double s = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsOurs((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL))) continue;
      s += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   return s;
}

int OpenCount()
{
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk != 0 && IsOurs((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL))) c++;
   }
   return c;
}

double EaEquity()
{
   if(InpCapital <= 0.0) return AccountInfoDouble(ACCOUNT_EQUITY);
   return InpCapital + gClosedPL + EaFloating();
}

// money the lot is sized on: above the ratchet floor only
double RiskCapital()
{
   double eq  = EaEquity();
   double cap = (gFloor > 0.0) ? eq - gFloor : eq;
   return MathMin(cap, AccountInfoDouble(ACCOUNT_EQUITY));
}

// closed P/L of this EA's positions since the start (all deals of positions it opened)
double CalcClosedPL(datetime from)
{
   if(!HistorySelect(from, TimeCurrent() + 86400)) return 0.0;
   int n = HistoryDealsTotal();
   long ids[];
   int nid = 0;
   for(int i = 0; i < n; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0 || HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN) continue;
      if(!IsOurs((ulong)HistoryDealGetInteger(d, DEAL_MAGIC), HistoryDealGetString(d, DEAL_SYMBOL))) continue;
      ArrayResize(ids, nid + 1);
      ids[nid] = HistoryDealGetInteger(d, DEAL_POSITION_ID);
      nid++;
   }
   double s = 0.0;
   for(int i = 0; i < n; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      long pid = HistoryDealGetInteger(d, DEAL_POSITION_ID);
      bool mine = false;
      for(int k = 0; k < nid; k++) if(ids[k] == pid) { mine = true; break; }
      if(!mine) continue;
      s += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_COMMISSION) +
           HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_FEE);
   }
   return s;
}

double LotForRisk(double money, double dist)
{
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tv <= 0.0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(ts <= 0.0 || tv <= 0.0 || dist <= 0.0 || money <= 0.0) return 0.0;
   return money / (dist / ts * tv);
}

double RiskOfLots(double lots, double dist)
{
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tv <= 0.0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(ts <= 0.0 || tv <= 0.0) return 0.0;
   return lots * dist / ts * tv;
}

// broker limits, max lot input, free margin
double FitLots(double lots, int dir, double px, double money, double dist)
{
   double vmin = VolMin();
   if(InpMaxLot > 0.0 && lots > InpMaxLot) lots = InpMaxLot;
   lots = NormLotDown(lots);
   if(lots < vmin - 1e-9)
   {
      if(RiskOfLots(vmin, dist) > 3.0 * money) { gStatus = "MIN LOT RISKS MORE THAN 3x THE PLAN: SKIPPED"; return 0.0; }
      lots = vmin;
   }
   double mg = 0.0;
   ENUM_ORDER_TYPE ot = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(OrderCalcMargin(ot, _Symbol, lots, px, mg) && mg > 0.0)
   {
      double fm = AccountInfoDouble(ACCOUNT_MARGIN_FREE) - MARGIN_KEEP * AccountInfoDouble(ACCOUNT_EQUITY);
      if(fm <= 0.0) { gStatus = "FREE MARGIN BELOW 30% OF EQUITY: NO NEW TRADE"; return 0.0; }
      if(mg > fm)
      {
         lots = NormLotDown(lots * fm / mg);
         if(lots < vmin - 1e-9) { gStatus = "NOT ENOUGH FREE MARGIN"; return 0.0; }
      }
   }
   return lots;
}

//+------------------------------------------------------------------+
//| confidence, learning, room                                        |
//+------------------------------------------------------------------+
// a swing swept and closed back inside within the last 12 M5 candles
bool RecentSweep(int dir)
{
   MqlRates b[];
   ArraySetAsSeries(b, true);
   if(CopyRates(_Symbol, PERIOD_M5, 0, 14, b) < 14) return false;
   for(int s = 1; s <= 12; s++)
   {
      double lv;
      int sh;
      if(!LastFractal(PERIOD_M5, dir < 0, s + 1, 40, lv, sh)) continue;
      if(dir > 0 && b[s].low < lv && b[s].close > lv) return true;
      if(dir < 0 && b[s].high > lv && b[s].close < lv) return true;
   }
   return false;
}

int ConfScore(int dir, double tape)
{
   int sc = 0;
   if(StructDir(PERIOD_H1) == dir) sc++;
   int ix = StructIx(PERIOD_M15);
   double st = gScInfo[ix].strong, wk = gScInfo[ix].weak;
   if(gScInfo[ix].dir != 0 && st > 0.0 && wk > 0.0)
   {
      double mid = (st + wk) / 2.0, px = (CurBid() + CurAsk()) / 2.0;
      if((dir > 0 && px < mid) || (dir < 0 && px > mid)) sc++; // discount for buys, premium for sells
   }
   if(RecentSweep(dir)) sc++;
   if(dir * tape >= TAPE_MIN) sc++;
   if(SessionIx() > 0) sc++;
   return sc;
}

double ScoreMult(int sc) { return (sc >= 3) ? 1.0 : ((sc == 2) ? 0.75 : 0.5); }

double LearnMult(int setup, int ses)
{
   int ix = setup * 3 + ses;
   if(ix < 0 || ix >= SETUP_N * 3) return 1.0;
   int n = gLW[ix] + gLL[ix];
   if(n < 10) return 1.0;
   double wr = (double)gLW[ix] / n;
   if(wr >= 0.55) return 1.0;
   if(wr >= 0.45) return 0.8;
   return 0.6;
}

void LearnAdd(int setup, int ses, bool win)
{
   int ix = setup * 3 + ses;
   if(ix < 0 || ix >= SETUP_N * 3) return;
   if(win) gLW[ix]++; else gLL[ix]++;
   if(gLW[ix] + gLL[ix] > 200) { gLW[ix] = (gLW[ix] + 1) / 2; gLL[ix] = (gLL[ix] + 1) / 2; }
   GlobalVariableSet(Pfx() + "LW" + IntegerToString(ix), (double)gLW[ix]);
   GlobalVariableSet(Pfx() + "LL" + IntegerToString(ix), (double)gLL[ix]);
}

// an unbroken M15 swing against the trade closer than 1R halves the lot
double RoomMult(int dir, double px, double dist)
{
   double lv;
   int sh;
   if(!LastFractal(PERIOD_M15, dir > 0, 1, 100, lv, sh)) return 1.0;
   double room = (dir > 0) ? lv - px : px - lv;
   if(room > 0.0 && room < dist) return 0.5;
   return 1.0;
}

string WinTxt(int setup)
{
   int w = 0, l = 0;
   for(int s = 0; s < 3; s++) { w += gLW[setup * 3 + s]; l += gLL[setup * 3 + s]; }
   if(w + l < 5) return "-";
   return DoubleToString(100.0 * w / (w + l), 0) + "%(" + IntegerToString(w + l) + ")";
}

//+------------------------------------------------------------------+
//| entries                                                           |
//+------------------------------------------------------------------+
bool EntryAllowed(int dir)
{
   if(gPaused) return false;
   if(gSide != 0 && gSide != dir) return false;
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;
   if(RiskCapital() <= 0.0) { gStatus = "RATCHET FLOOR REACHED: NO NEW ENTRIES (RESET FLIP to restart)"; return false; }
   if(OpenCount() >= MAX_OPEN) return false;
   return true;
}

bool InGroup(ulong id) { return (TkGet(id, "G") > 0.0); }

// money at risk now: trades not yet at breakeven, one risk per hedge group, stop orders
double OpenRiskMoney()
{
   double s = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsOurs((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL))) continue;
      ulong id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(InGroup(id)) { if(MathRound(TkGet(id, "ROLE")) == 0.0) s += MathMax(TkGet(id, "GM"), 0.0); continue; }
      if(TkGet(id, "P") > 0.5 || TkGet(id, "L") > 0.5) continue; // SL at entry: no risk left
      s += MathMax(TkGet(id, "M"), 0.0);
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t != 0 && IsOurs((ulong)OrderGetInteger(ORDER_MAGIC), OrderGetString(ORDER_SYMBOL))) s += MathMax(TkGet(t, "M"), 0.0);
   }
   return s;
}

double RiskCapMoney() { return MathMax(RiskCapital(), 0.0) * InpRiskPct / 100.0 * RISK_CAP_X * gLotAdj; }

// trend check, SL distance, score and lot; false = no trade
bool PlanTrade(int setup, int dir, double px, double &sl, double &lots, double &money, int &score, int &ses)
{
   int td = TrendDir();
   double tape = TapePressure(TAPE_MS);
   if(td != 0 && dir != td) return false;
   if(td == 0 && (InpMode != FS_AGGRESSIVE || dir * tape < TAPE_MIN)) return false;
   double a5 = Atr5();
   if(a5 <= 0.0 || px <= 0.0) return false;
   double minD = MathMax(0.25 * a5, StopsDist() + (CurAsk() - CurBid()) + _Point);
   double dist = (dir > 0) ? px - sl : sl - px;
   if(dist < minD) sl = (dir > 0) ? px - minD : px + minD;
   sl   = NormPx(sl);
   dist = MathAbs(px - sl);
   score = ConfScore(dir, tape);
   ses   = SessionIx();
   double cap = RiskCapital();
   if(cap <= 0.0) return false;
   double mult = ScoreMult(score) * LearnMult(setup, ses) * RoomMult(dir, px, dist) *
                 ((InpMode == FS_AGGRESSIVE) ? 1.0 : 0.5) * gLotAdj;
   money = cap * InpRiskPct / 100.0 * mult;
   double used = OpenRiskMoney(), capM = RiskCapMoney();
   double room = capM - used; // how many trades: the capital decides
   if(room <= 0.0)
   {
      gStatus = "RISK CAP: open risk $" + DoubleToString(used, 2) + " of $" + DoubleToString(capM, 2);
      return false;
   }
   if(money > room) money = room;
   lots = FitLots(LotForRisk(money, dist), dir, px, money, dist);
   if(lots <= 0.0) return false;
   double act = RiskOfLots(lots, dist); // the risk of the lot really sent (max lot, min lot, margin)
   if(act > 0.0)
   {
      if(act > room + 1e-9)
      {
         gStatus = "RISK CAP: this trade $" + DoubleToString(act, 2) + ", room $" + DoubleToString(room, 2);
         return false;
      }
      money = act;
   }
   return true;
}

void SaveTicketInfo(ulong id, double dist, double money, int setup, int ses, int score, datetime lt)
{
   if(id == 0) return;
   TkSet(id, "R", dist);
   TkSet(id, "M", money);
   TkSet(id, "I", (double)(setup * 100 + ses * 10 + score));
   TkSet(id, "SP", (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD));
   if(lt > 0) TkSet(id, "LT", (double)lt);
}

string Cmt(int setup, int dir, int score) { return "FS_" + gSetupCode[setup] + "_" + ((dir > 0) ? "B" : "S") + IntegerToString(score); }

bool OpenTrade(int setup, int dir, double sl, datetime lt)
{
   if(!EntryAllowed(dir)) return false;
   double px = (dir > 0) ? CurAsk() : CurBid();
   double lots, money;
   int score, ses;
   if(!PlanTrade(setup, dir, px, sl, lots, money, score, ses)) return false;
   double dist   = MathAbs(px - sl);
   double slSend = gSlOn ? sl : 0.0;
   string cmt    = Cmt(setup, dir, score);
   double vmax   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(vmax <= 0.0) vmax = lots;
   double left = lots;
   bool any = false;
   int guard = 0;
   long dev = 3 * SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(dev < 30) dev = 30;
   trade.SetDeviationInPoints((ulong)dev);
   while(left >= VolMin() - 1e-9 && guard < 20)
   {
      double ch = NormLotDown(MathMin(left, vmax));
      if(ch < VolMin() - 1e-9) break;
      bool ok = (dir > 0) ? trade.Buy(ch, _Symbol, 0.0, slSend, 0.0, cmt) : trade.Sell(ch, _Symbol, 0.0, slSend, 0.0, cmt);
      uint rc = trade.ResultRetcode();
      if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL && rc != TRADE_RETCODE_PLACED))
      {
         gStatus = "ORDER FAILED: " + trade.ResultRetcodeDescription();
         Print(gStatus);
         break;
      }
      SaveTicketInfo(trade.ResultOrder(), dist, money * ch / lots, setup, ses, score, lt);
      any = true;
      left -= ch;
      guard++;
   }
   if(any)
   {
      gLastSig = gSetupCode[setup] + " " + ((dir > 0) ? "BUY" : "SELL") + " score " + IntegerToString(score) + " lot " +
                 DoubleToString(lots, 2) + " risk $" + DoubleToString(money, 2) + " " + TimeToString(TimeCurrent(), TIME_MINUTES);
      gStatus = "TRADE OPEN";
      gKick = false;
   }
   return any;
}

ENUM_ORDER_TYPE_TIME PendTimeType()
{
   long m = SymbolInfoInteger(_Symbol, SYMBOL_EXPIRATION_MODE);
   return ((m & SYMBOL_EXPIRATION_GTC) != 0) ? ORDER_TIME_GTC : ORDER_TIME_DAY;
}

bool PlacePending(int dir, double price, double sl, datetime lt)
{
   if(!EntryAllowed(dir)) return false;
   double lots, money;
   int score, ses;
   if(!PlanTrade(ST_SWB, dir, price, sl, lots, money, score, ses)) return false;
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(vmax > 0.0 && lots > vmax)
   {
      lots = NormLotDown(vmax);
      double act = RiskOfLots(lots, MathAbs(price - sl));
      if(act > 0.0) money = act;
   }
   double slSend = gSlOn ? sl : 0.0;
   string cmt = Cmt(ST_SWB, dir, score);
   ENUM_ORDER_TYPE_TIME tt = PendTimeType();
   bool ok = (dir > 0) ? trade.BuyStop(lots, price, _Symbol, slSend, 0.0, tt, 0, cmt)
                       : trade.SellStop(lots, price, _Symbol, slSend, 0.0, tt, 0, cmt);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
   {
      gStatus = "STOP ORDER FAILED: " + trade.ResultRetcodeDescription();
      Print(gStatus);
      return false;
   }
   SaveTicketInfo(trade.ResultOrder(), MathAbs(price - sl), money, ST_SWB, ses, score, lt);
   gLastSig = "SWB " + ((dir > 0) ? "BUY STOP " : "SELL STOP ") + DoubleToString(price, _Digits) + " score " + IntegerToString(score) +
              " lot " + DoubleToString(lots, 2);
   return true;
}

void AddCand(int setup, int dir, double sl)
{
   if(gCandN >= 8) return;
   gCandSetup[gCandN] = setup;
   gCandDir[gCandN]   = dir;
   gCandSl[gCandN]    = sl;
   gCandN++;
}

// one trade per tick; buy and sell signals together: the tick tape decides
void ResolveCandidates()
{
   if(gCandN == 0) return;
   bool hb = false, hs = false;
   for(int c = 0; c < gCandN; c++) { if(gCandDir[c] > 0) hb = true; else hs = true; }
   int want = hb ? 1 : -1;
   if(hb && hs)
   {
      double tp = TapePressure(TAPE_MS);
      if(tp >= TAPE_MIN) want = 1;
      else if(tp <= -TAPE_MIN) want = -1;
      else { gCandN = 0; gStatus = "BUY + SELL SIGNALS, TAPE FLAT: SKIPPED"; return; }
   }
   int pri[3] = {ST_SWP, ST_ZN, ST_TM};
   for(int p = 0; p < 3; p++)
      for(int c = 0; c < gCandN; c++)
         if(gCandSetup[c] == pri[p] && gCandDir[c] == want)
         {
            OpenTrade(gCandSetup[c], want, gCandSl[c], 0);
            gCandN = 0;
            return;
         }
   gCandN = 0;
}

//+------------------------------------------------------------------+
//| SETUP TM: tick momentum                                           |
//+------------------------------------------------------------------+
void TmOnTick()
{
   if(gTkCnt < 3) return;
   long   ms  = gTkMs[gTkHead];
   double bid = gTkBid[gTkHead], ask = gTkAsk[gTkHead];
   bool   ag  = (InpMode == FS_AGGRESSIVE);
   if(gTmCand != 0) // a burst waits for its hold
   {
      double p = (gTmCand > 0) ? bid : ask;
      if((gTmCand > 0 && p > gTmPeak) || (gTmCand < 0 && p < gTmPeak)) gTmPeak = p;
      double full = MathAbs(gTmPeak - gTmPx0);
      double kept = (gTmCand > 0) ? p - gTmPx0 : gTmPx0 - p;
      if(full <= 0.0 || kept < TM_KEEP * full) { gTmCand = 0; gTmSigMs = ms; return; } // faded
      if(ms - gTmCandMs < (ag ? 1500 : 2500)) return;
      int d = gTmCand;
      gTmCand  = 0;
      gTmSigMs = ms;
      double a5 = Atr5();
      if(a5 <= 0.0) return;
      double sl = gTmPx0, lv;
      int sh;
      if(LastFractal(PERIOD_M1, d < 0, 1, 30, lv, sh) && ((d > 0 && lv < gTmPx0) || (d < 0 && lv > gTmPx0)) &&
         MathAbs(p - lv) <= 3.0 * a5) sl = lv; // the M1 swing beyond the burst start
      sl = (d > 0) ? sl - InpSlBufAtr * a5 : sl + InpSlBufAtr * a5;
      AddCand(ST_TM, d, sl);
      return;
   }
   double a1 = Atr1(), a15 = Atr15();
   if(a1 <= 0.0 || a15 <= 0.0) return;
   double thr = MathMax((ag ? 0.5 : 0.8) * a1, (ag ? 0.10 : 0.15) * a15);
   double lo = bid, hi = ask;
   int nn = 0;
   for(int j = 0; j < gTkCnt; j++)
   {
      int ix = (gTkHead - j + TICK_BUF) % TICK_BUF;
      if(ms - gTkMs[ix] > TM_WIN_MS || gTkMs[ix] <= gTmSigMs) break; // a new burst starts after the last one
      if(gTkBid[ix] < lo) lo = gTkBid[ix];
      if(gTkAsk[ix] > hi) hi = gTkAsk[ix];
      nn++;
   }
   if(nn < 3) return;
   double upMv = bid - lo, dnMv = hi - ask;
   if(upMv >= thr && upMv >= dnMv)  { gTmCand = 1;  gTmPx0 = lo; gTmPeak = bid; gTmCandMs = ms; }
   else if(dnMv >= thr)            { gTmCand = -1; gTmPx0 = hi; gTmPeak = ask; gTmCandMs = ms; }
}

//+------------------------------------------------------------------+
//| SETUP ZN: 15M closed one-candle zone + M1 20-MA dip and reclaim   |
//+------------------------------------------------------------------+
void ZoneCheck()
{
   int d = StructDir(PERIOD_M15);
   if(d == 0) return;
   MqlRates z[];
   ArraySetAsSeries(z, true);
   if(CopyRates(_Symbol, PERIOD_M15, 1, 21, z) < 21) return; // z[0] = last closed M15
   double ma15 = 0.0;
   for(int i = 0; i < 20; i++) ma15 += z[i].close;
   ma15 /= 20.0;
   if((d > 0 && z[0].close <= ma15) || (d < 0 && z[0].close >= ma15)) return;
   bool found = false;
   double zt = 0.0, zb = 0.0;
   for(int i = 0; i < 20 && !found; i++)
   {
      if(d > 0 && z[i].close > z[i].open) { zt = z[i].close; zb = z[i].low;   found = true; }
      if(d < 0 && z[i].close < z[i].open) { zt = z[i].high;  zb = z[i].close; found = true; }
   }
   if(!found) return;
   gZoneTop = zt; gZoneBot = zb; gZoneDir = d;
   MqlRates m[];
   ArraySetAsSeries(m, true);
   if(CopyRates(_Symbol, PERIOD_M1, 1, 25, m) < 25) return; // m[0] = last closed M1
   double ma1 = 0.0, ma2 = 0.0;
   for(int i = 0; i < 20; i++) { ma1 += m[i].close; ma2 += m[i + 1].close; }
   ma1 /= 20.0;
   ma2 /= 20.0;
   double a1 = Atr1(), a5 = Atr5();
   if(a1 <= 0.0 || a5 <= 0.0) return;
   double buf = InpSlBufAtr * a5;
   if(d > 0)
   {
      double touch = MathMin(m[0].low, MathMin(m[1].low, m[2].low));
      bool near    = (touch <= zt + 0.2 * a1);
      bool reclaim = (m[1].close < ma2 && m[0].close > ma1);
      bool intact  = (m[0].close > zb);
      bool noChase = (m[0].close <= zt + a5);
      if(near && reclaim && intact && noChase)
      {
         double lo = zb;
         for(int i = 0; i < 5; i++) lo = MathMin(lo, m[i].low);
         AddCand(ST_ZN, 1, lo - buf);
      }
   }
   else
   {
      double touch = MathMax(m[0].high, MathMax(m[1].high, m[2].high));
      bool near    = (touch >= zb - 0.2 * a1);
      bool reclaim = (m[1].close > ma2 && m[0].close < ma1);
      bool intact  = (m[0].close < zt);
      bool noChase = (m[0].close >= zb - a5);
      if(near && reclaim && intact && noChase)
      {
         double hi = zt;
         for(int i = 0; i < 5; i++) hi = MathMax(hi, m[i].high);
         AddCand(ST_ZN, -1, hi + buf);
      }
   }
}

//+------------------------------------------------------------------+
//| SETUP SWP: liquidity pool ahead (30M, else 15M) + opposite M5     |
//| sweep and close back inside (aggressive entry)                    |
//+------------------------------------------------------------------+
void SweepCheck()
{
   int d = TrendDir();
   if(d == 0 && InpMode != FS_AGGRESSIVE) return;
   MqlRates b[];
   ArraySetAsSeries(b, true);
   if(CopyRates(_Symbol, PERIOD_M5, 1, 2, b) < 2) return; // b[0] = last closed M5
   double a5 = Atr5();
   if(a5 <= 0.0) return;
   double buf = (InpSlBufAtr + 0.2) * a5; // breathing room beyond the sweep wick
   double px = (CurBid() + CurAsk()) / 2.0;
   for(int s = -1; s <= 1; s += 2)
   {
      if(d != 0 && s != d) continue;
      double dol;
      int dsh;
      bool pool = (LastFractal(PERIOD_M30, s > 0, 1, 100, dol, dsh) && ((s > 0 && dol > px) || (s < 0 && dol < px)));
      if(!pool) pool = (LastFractal(PERIOD_M15, s > 0, 1, 100, dol, dsh) && ((s > 0 && dol > px) || (s < 0 && dol < px)));
      if(!pool) continue;
      double lv;
      int sh;
      if(!LastFractal(PERIOD_M5, s < 0, 2, 40, lv, sh)) continue; // the opposite M5 swing, untouched before this candle
      if(s > 0 && b[0].low < lv && b[0].close > lv)   AddCand(ST_SWP, 1, b[0].low - buf);
      if(s < 0 && b[0].high > lv && b[0].close < lv)  AddCand(ST_SWP, -1, b[0].high + buf);
   }
}

//+------------------------------------------------------------------+
//| SETUP SWB: stop order at the latest unbroken M5 swing, trend side |
//+------------------------------------------------------------------+
double SwbSl(int dir, double lv, double a5)
{
   double op;
   int sh;
   double buf = InpSlBufAtr * a5;
   if(LastFractal(PERIOD_M5, dir < 0, 1, 60, op, sh) && ((dir > 0 && op < lv) || (dir < 0 && op > lv)))
      return (dir > 0) ? op - buf : op + buf;
   return (dir > 0) ? lv - 1.5 * a5 : lv + 1.5 * a5;
}

void PendingManage()
{
   double a5 = Atr5();
   if(a5 <= 0.0) return;
   double bid = CurBid(), ask = CurAsk();
   ulong tkB = 0, tkS = 0;
   double pxB = 0.0, pxS = 0.0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0 || !IsOurs((ulong)OrderGetInteger(ORDER_MAGIC), OrderGetString(ORDER_SYMBOL))) continue;
      long ty = OrderGetInteger(ORDER_TYPE);
      if(ty == ORDER_TYPE_BUY_STOP)
      {
         if(tkB == 0) { tkB = t; pxB = OrderGetDouble(ORDER_PRICE_OPEN); }
         else if(trade.OrderDelete(t)) TkDelete(t);
      }
      else if(ty == ORDER_TYPE_SELL_STOP)
      {
         if(tkS == 0) { tkS = t; pxS = OrderGetDouble(ORDER_PRICE_OPEN); }
         else if(trade.OrderDelete(t)) TkDelete(t);
      }
   }
   int td = TrendDir();
   for(int s = -1; s <= 1; s += 2)
   {
      ulong  cur = (s > 0) ? tkB : tkS;
      double cpx = (s > 0) ? pxB : pxS;
      bool can = (td == s) && EntryAllowed(s);
      double lv = 0.0;
      int sh = -1;
      bool have = can && LastFractal(PERIOD_M5, s > 0, 1, 60, lv, sh);
      datetime lt = have ? iTime(_Symbol, PERIOD_M5, sh) : 0;
      if(have && lt <= ((s > 0) ? gUsedH : gUsedL)) have = false; // one trade per level
      double want = have ? NormPx((s > 0) ? lv + 0.05 * a5 : lv - 0.05 * a5) : 0.0;
      if(cur > 0 && (!have || MathAbs(cpx - want) > 0.1 * a5))
      {
         if(trade.OrderDelete(cur)) TkDelete(cur);
         cur = 0;
      }
      if(cur > 0 || !have) continue;
      double sl = SwbSl(s, lv, a5);
      bool room = (s > 0) ? (want > ask + StopsDist() + _Point) : (want < bid - StopsDist() - _Point);
      if(room) { PlacePending(s, want, sl, lt); continue; }
      // the breakout is happening right now: market entry if price is still close to the level
      bool nearLvl = (s > 0) ? (bid > lv && ask - lv <= 0.3 * a5) : (ask < lv && lv - bid <= 0.3 * a5);
      if(nearLvl && OpenTrade(ST_SWB, s, sl, lt))
      {
         if(s > 0) gUsedH = lt; else gUsedL = lt;
         SaveState();
      }
   }
}

void DeleteAllPending()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0 || !IsOurs((ulong)OrderGetInteger(ORDER_MAGIC), OrderGetString(ORDER_SYMBOL))) continue;
      if(trade.OrderDelete(t)) TkDelete(t);
   }
}

//+------------------------------------------------------------------+
//| management: trail lock (SL to entry) at Trail start $ or 1R,      |
//| half closes at 1R, then trend-aware trailing                      |
//+------------------------------------------------------------------+
double TrailMult(int dir)
{
   int dt = StructDir(InpTrendTF), d5 = StructDir(PERIOD_M5);
   if(d5 == -dir || dt == -dir) return TIGHT_MULT; // trend turned against the trade
   if(dt == dir && d5 == dir)   return LOOSE_MULT; // trend strong with the trade
   return 1.0;
}

string TrailTxt(int dir)
{
   double m = TrailMult(dir);
   return (m >= LOOSE_MULT) ? "LOOSE" : ((m <= TIGHT_MULT) ? "TIGHT" : "NORMAL");
}

bool ValidSl(int dir, double s)
{
   double gap = StopsDist() + _Point;
   return (dir > 0) ? (s < CurBid() - gap) : (s > CurAsk() + gap);
}

void ManagePositions()
{
   double a5 = Atr5();
   if(a5 <= 0.0) return;
   double vmin = VolMin();
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsOurs((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL))) continue;
      ulong  id  = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      int    dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl  = PositionGetDouble(POSITION_SL);
      double tp  = PositionGetDouble(POSITION_TP);
      double vol = PositionGetDouble(POSITION_VOLUME);
      if(InGroup(id)) continue; // hedge groups: GroupManage
      double R   = TkGet(id, "R");
      if(R <= 0.0) { R = (sl > 0.0) ? MathAbs(op - sl) : a5; if(R <= 0.0) R = a5; TkSet(id, "R", R); }
      double prof = (dir > 0) ? CurBid() - op : op - CurAsk();
      double be  = NormPx(op);
      bool beSet = (sl > 0.0 && (dir > 0 ? sl >= be : sl <= be)); // SL already at or past the entry
      bool part  = (TkGet(id, "P") > 0.5);               // partial at 1R done
      bool lock  = (TkGet(id, "L") > 0.5);               // SL at entry, trailing running
      if(!lock && part && beSet) { TkSet(id, "L", 1.0); lock = true; }
      if(!lock)
      {
         if(!gSlOn && -prof >= R && HedgeAllowed()) // HEDGE MODE: lock at -1R instead of a stop loss
         {
            if(TimeCurrent() < gHedgeRetry) continue; // a hedge order just failed: retry in 2 s
            gHedgeRetry = 0;
            double gm = MathMax(TkGet(id, "M"), 0.0);
            if(OpenRaw(-dir, vol, ST_HDG, id, 1, gm, false) > 0)
            {
               TkSet(id, "G", (double)id);
               TkSet(id, "ROLE", 0.0);
               TkSet(id, "GM", gm);
               gStatus = "HEDGE LOCK #" + IntegerToString((long)id) + " at -1R, recovery running";
               Notify("FlipScalper " + _Symbol + ": " + gStatus);
            }
            else gHedgeRetry = TimeCurrent() + 2;
            continue;
         }
         // trail lock: the Trail start ($ of price) or 1R, whichever comes first
         double startD = (InpTrailStartUsd > 0.0) ? MathMin(InpTrailStartUsd, R) : R;
         if(prof < startD) continue;
      }
      if(!part && prof >= R)
      {
         double cv = NormLotDown(vol * InpPartialPct / 100.0);
         bool split = (cv >= vmin - 1e-9 && vol - cv >= vmin - 1e-9); // too small to split: nothing closes
         if(split && !trade.PositionClosePartial(tk, cv))
         {
            Print("Partial close failed #", IntegerToString((long)tk), ": ", trade.ResultRetcodeDescription(), " (retry)");
            if(!lock) continue;
         }
         else TkSet(id, "P", 1.0);
      }
      if(!lock)
      {
         // locked only once the SL really sits at the entry
         if(beSet || (ValidSl(dir, be) && trade.PositionModify(tk, be, tp))) TkSet(id, "L", 1.0);
         continue; // trail from the next pass
      }
      double tdist = InpTrailAtr * a5 * TrailMult(dir); // loose in a strong trend, tight once it turns
      double nsl = (dir > 0) ? CurBid() - tdist : CurAsk() + tdist;
      nsl = (dir > 0) ? MathMax(nsl, op) : MathMin(nsl, op); // never back into a loss
      nsl = NormPx(nsl);
      double step = MathMax(0.05 * a5, 2.0 * _Point);
      bool better = (sl <= 0.0) || (dir > 0 ? nsl > sl + step : nsl < sl - step);
      if(better && ValidSl(dir, nsl)) trade.PositionModify(tk, nsl, tp);
   }
}

// panel SL ON / HEDGE MODE: HEDGE removes the loss-side SL (a profit-side SL stays), ON puts the planned SL back
void ApplySlMode()
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsOurs((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL))) continue;
      ulong  id  = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      int    dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl  = PositionGetDouble(POSITION_SL);
      double tp  = PositionGetDouble(POSITION_TP);
      if(InGroup(id)) continue; // hedge group members never get a stop loss
      bool lossSide = (sl > 0.0) && (dir > 0 ? sl < op : sl > op);
      if(!gSlOn && lossSide) trade.PositionModify(tk, 0.0, tp);
      if(gSlOn && sl <= 0.0)
      {
         double R = TkGet(id, "R");
         if(R <= 0.0) continue;
         double s = NormPx((dir > 0) ? op - R : op + R);
         if(ValidSl(dir, s)) trade.PositionModify(tk, s, tp);
         else Print("SL ON: price is already beyond the planned SL of #", IntegerToString((long)tk), ", no SL set");
      }
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0 || !IsOurs((ulong)OrderGetInteger(ORDER_MAGIC), OrderGetString(ORDER_SYMBOL))) continue;
      double price = OrderGetDouble(ORDER_PRICE_OPEN);
      double R = TkGet(t, "R");
      long ty = OrderGetInteger(ORDER_TYPE);
      double s = 0.0;
      if(gSlOn && R > 0.0) s = NormPx((ty == ORDER_TYPE_BUY_STOP) ? price - R : price + R);
      trade.OrderModify(t, price, s, 0.0, (ENUM_ORDER_TYPE_TIME)OrderGetInteger(ORDER_TYPE_TIME),
                        (datetime)OrderGetInteger(ORDER_TIME_EXPIRATION));
   }
}

// mode 0 all (+ stop orders), 1 profit only, 2 buys, 3 sells
void CloseWhere(int mode)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsOurs((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL))) continue;
      bool buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double pr = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(mode == 1 && (pr <= 0.0 || InGroup((ulong)PositionGetInteger(POSITION_IDENTIFIER)))) continue; // never break a hedge lock
      if(mode == 2 && !buy) continue;
      if(mode == 3 && buy) continue;
      if(!trade.PositionClose(tk)) Print("Close failed #", IntegerToString((long)tk), ": ", trade.ResultRetcodeDescription());
   }
   if(mode == 0) DeleteAllPending();
}

//+------------------------------------------------------------------+
//| HEDGE MODE: lock + recovery                                       |
//+------------------------------------------------------------------+
bool HedgeAllowed() { return (AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_HEDGING); }

// market order without the entry checks (hedge, recovery); returns the last position id
ulong OpenRaw(int dir, double lots, int setup, ulong gid, int role, double gm, bool checkMargin)
{
   lots = NormLotDown(lots);
   double vmin = VolMin();
   if(lots < vmin - 1e-9) lots = vmin;
   double px = (dir > 0) ? CurAsk() : CurBid();
   if(checkMargin)
   {
      double mg = 0.0;
      double fm = AccountInfoDouble(ACCOUNT_MARGIN_FREE) - MARGIN_KEEP * AccountInfoDouble(ACCOUNT_EQUITY);
      if(OrderCalcMargin((dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lots, px, mg) && mg > 0.0 && mg > fm)
      {
         if(fm <= 0.0) return 0;
         lots = NormLotDown(lots * fm / mg);
         if(lots < vmin - 1e-9) return 0;
      }
   }
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(vmax <= 0.0) vmax = lots;
   string cmt = "FS_" + gSetupCode[setup] + "_" + ((dir > 0) ? "B" : "S");
   long dev = 3 * SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(dev < 30) dev = 30;
   trade.SetDeviationInPoints((ulong)dev);
   double left = lots;
   ulong last = 0;
   int guard = 0, ses = SessionIx();
   while(left >= vmin - 1e-9 && guard < 20)
   {
      double ch = NormLotDown(MathMin(left, vmax));
      if(ch < vmin - 1e-9) break;
      bool ok = (dir > 0) ? trade.Buy(ch, _Symbol, 0.0, 0.0, 0.0, cmt) : trade.Sell(ch, _Symbol, 0.0, 0.0, 0.0, cmt);
      uint rc = trade.ResultRetcode();
      if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL && rc != TRADE_RETCODE_PLACED))
      {
         gStatus = gSetupCode[setup] + " ORDER FAILED: " + trade.ResultRetcodeDescription();
         Print(gStatus);
         break;
      }
      ulong id = trade.ResultOrder();
      if(id > 0)
      {
         TkSet(id, "I", (double)(setup * 100 + ses * 10));
         TkSet(id, "M", gm * ch / lots);
         double gr = TkGet(gid, "R");
         TkSet(id, "R", (gr > 0.0) ? gr : Atr5());
         TkSet(id, "SP", (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD));
         TkSet(id, "G", (double)gid);
         TkSet(id, "ROLE", (double)role);
         TkSet(id, "GM", gm);
         last = id;
      }
      left -= ch;
      guard++;
   }
   return last;
}

void CloseGroup(ulong gid)
{
   for(int pass = 0; pass < 2; pass++) // losing legs first, then the winners
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong tk = PositionGetTicket(i);
         if(tk == 0 || !IsOurs((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL))) continue;
         ulong id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
         if((ulong)MathRound(TkGet(id, "G")) != gid) continue;
         double pr = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
         if((pass == 0) != (pr < 0.0)) continue;
         if(!trade.PositionClose(tk)) Print("Group close failed #", IntegerToString((long)tk), ": ", trade.ResultRetcodeDescription());
      }
}

// each group: close all at +10% of the risk. Recovery trades (half lot, max 2) go the way M5 and the
// trend TF now agree on, measured from the hedge price; a recovery trade 0.5R in profit gets its SL at entry.
void GroupManage()
{
   ulong  gids[];
   double net[], gmv[], volL[], hedgePx[], recPx[];
   int    dirL[], nrec[], recDir[];
   int    ng = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsOurs((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL))) continue;
      ulong id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(!InGroup(id)) continue;
      ulong gid = (ulong)MathRound(TkGet(id, "G"));
      int k = -1;
      for(int q = 0; q < ng; q++) if(gids[q] == gid) { k = q; break; }
      if(k < 0)
      {
         k = ng;
         ng++;
         ArrayResize(gids, ng); ArrayResize(net, ng); ArrayResize(gmv, ng); ArrayResize(volL, ng);
         ArrayResize(hedgePx, ng); ArrayResize(recPx, ng); ArrayResize(dirL, ng); ArrayResize(nrec, ng); ArrayResize(recDir, ng);
         gids[k] = gid; net[k] = 0.0; gmv[k] = 0.0; volL[k] = 0.0; hedgePx[k] = 0.0; recPx[k] = 0.0;
         dirL[k] = 0; nrec[k] = 0; recDir[k] = 0;
      }
      int    dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl  = PositionGetDouble(POSITION_SL);
      double tp  = PositionGetDouble(POSITION_TP);
      double vol = PositionGetDouble(POSITION_VOLUME);
      net[k] += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      gmv[k] = MathMax(gmv[k], TkGet(id, "GM"));
      int role = (int)MathRound(TkGet(id, "ROLE"));
      if(role == 0) { dirL[k] = dir; volL[k] = vol; }
      if(role == 1) { hedgePx[k] = op; if(dirL[k] == 0) dirL[k] = -dir; if(volL[k] <= 0.0) volL[k] = vol; }
      if(role == 2)
      {
         nrec[k]++;
         recDir[k] = dir;
         if(recPx[k] <= 0.0 || (dir > 0 ? op > recPx[k] : op < recPx[k])) recPx[k] = op;
         double R = TkGet(id, "R");
         double prof = (dir > 0) ? CurBid() - op : op - CurAsk();
         double be = NormPx(op);
         if(R > 0.0 && prof >= 0.5 * R && (sl <= 0.0 || (dir > 0 ? sl < be : sl > be)) && ValidSl(dir, be))
            trade.PositionModify(tk, be, tp);
      }
   }
   int td = TrendDir(), d5 = StructDir(PERIOD_M5);
   int rd = (td != 0 && d5 == td) ? td : 0; // the way the market goes now
   for(int k = 0; k < ng; k++)
   {
      if(net[k] > 0.0 && net[k] >= 0.1 * gmv[k])
      {
         CloseGroup(gids[k]);
         gStatus = "RECOVERED: group #" + IntegerToString((long)gids[k]) + " closed +$" + DoubleToString(net[k], 2);
         continue;
      }
      if(gPaused || rd == 0 || nrec[k] >= 2 || hedgePx[k] <= 0.0 || volL[k] <= 0.0) continue;
      if(gSide != 0 && gSide != rd) continue;
      if(nrec[k] > 0 && recDir[k] != rd) continue; // recovery keeps one direction per group
      double R = TkGet(gids[k], "R");
      if(R <= 0.0) R = Atr5();
      if(R <= 0.0) continue;
      double ref  = (nrec[k] == 0) ? hedgePx[k] : recPx[k];
      double need = (nrec[k] == 0) ? 0.5 * R : R;
      double px   = (rd > 0) ? CurAsk() : CurBid();
      if((rd > 0 && px >= ref + need) || (rd < 0 && px <= ref - need))
         OpenRaw(rd, 0.5 * volL[k], ST_REC, gids[k], 2, gmv[k], true);
   }
}

int GroupCount()
{
   ulong seen[];
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsOurs((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL))) continue;
      ulong id = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(!InGroup(id)) continue;
      ulong gid = (ulong)MathRound(TkGet(id, "G"));
      bool dup = false;
      for(int q = 0; q < n; q++) if(seen[q] == gid) { dup = true; break; }
      if(dup) continue;
      ArrayResize(seen, n + 1);
      seen[n] = gid;
      n++;
   }
   return n;
}

//+------------------------------------------------------------------+
//| SETUP TR (start right after attach) + STK (trend stack)           |
//+------------------------------------------------------------------+
double SwingSl(ENUM_TIMEFRAMES tf, int dir, double px, double maxAtr, double fallAtr)
{
   double a5 = Atr5(), lv;
   int sh;
   if(LastFractal(tf, dir < 0, 1, 60, lv, sh) && ((dir > 0 && lv < px) || (dir < 0 && lv > px)) && MathAbs(px - lv) <= maxAtr * a5)
      return (dir > 0) ? lv - InpSlBufAtr * a5 : lv + InpSlBufAtr * a5;
   return (dir > 0) ? px - fallAtr * a5 : px + fallAtr * a5;
}

void KickAndStack()
{
   if(Atr5() <= 0.0 || Atr1() <= 0.0) return;
   int td = TrendDir();
   double tape = TapePressure(TAPE_MS);
   if(gKick)
   {
      if(OpenCount() > 0) { gKick = false; return; }
      int d = td;
      if(d == 0 && InpMode == FS_AGGRESSIVE) d = (tape >= TAPE_MIN) ? 1 : ((tape <= -TAPE_MIN) ? -1 : 0);
      if(d == 0) { gStatus = "START: waiting for a trend or tick tape direction"; return; }
      double px = (d > 0) ? CurAsk() : CurBid();
      OpenTrade(ST_TR, d, SwingSl(PERIOD_M5, d, px, 4.0, 1.5), 0);
      return;
   }
   bool strong = (td != 0 && StructDir(PERIOD_M5) == td && td * tape >= TAPE_MIN);
   if(!strong) { gStkDir = 0; gStkPx = 0.0; return; }
   if(gStkDir != td) { gStkDir = td; gStkPx = 0.0; }
   double bid = CurBid(), px = (td > 0) ? CurAsk() : bid;
   double h0 = iHigh(_Symbol, PERIOD_M1, 0), l0 = iLow(_Symbol, PERIOD_M1, 0);
   if(h0 <= 0.0 || l0 <= 0.0) return;
   bool atExtreme = (td > 0) ? (bid >= h0) : (bid <= l0); // price at a new high / low of this M1 candle
   bool spaced = (gStkPx <= 0.0) || (td > 0 ? px >= gStkPx + 0.3 * Atr1() : px <= gStkPx - 0.3 * Atr1());
   if(atExtreme && spaced && OpenTrade(ST_STK, td, SwingSl(PERIOD_M1, td, px, 3.0, 1.0), 0)) gStkPx = px;
}

//+------------------------------------------------------------------+
//| flip + ratchet                                                    |
//+------------------------------------------------------------------+
void FlipCheck()
{
   if(gStart <= 0.0) return;
   if(gCycleBase <= 0.0) gCycleBase = gStart;
   double eq = EaEquity();
   if(eq < gCycleBase * InpFlipTarget) return;
   gFlips++;
   double fl = gStart + (eq - gStart) * InpRatchetPct / 100.0;
   if(fl > gFloor) gFloor = fl;
   gCycleBase = eq;
   SaveState();
   Notify("FlipScalper " + _Symbol + ": FLIP " + IntegerToString(gFlips) + " reached, equity $" + DoubleToString(eq, 2) +
          ", locked floor $" + DoubleToString(gFloor, 2) + ", next flip at $" + DoubleToString(gCycleBase * InpFlipTarget, 2));
}

void ResetFlip()
{
   gStart = EaEquity();
   gFloor = 0.0;
   gFlips = 0;
   gCycleBase = gStart;
   SaveState();
   gStatus = "FLIP RESET: new start $" + DoubleToString(gStart, 2);
}

//+------------------------------------------------------------------+
//| closed positions: learning + journal                              |
//+------------------------------------------------------------------+
bool PositionExistsId(ulong id)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk != 0 && (ulong)PositionGetInteger(POSITION_IDENTIFIER) == id) return true;
   }
   return false;
}

void JournalWrite(datetime ot, datetime ct, int setup, int dir, int score, int ses, double sp, double money, double pl)
{
   string fn = "FlipScalper_" + _Symbol + "_" + IntegerToString((long)InpMagic) + ".csv";
   int h = FileOpen(fn, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_SHARE_READ, ',');
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) == 0)
      FileWrite(h, "open_time", "close_time", "setup", "dir", "score", "session", "spread_pts", "risk_usd", "result_usd", "result_R");
   FileSeek(h, 0, SEEK_END);
   string rr = (money > 0.0) ? DoubleToString(pl / money, 2) : "";
   FileWrite(h, TimeToString(ot, TIME_DATE | TIME_SECONDS), TimeToString(ct, TIME_DATE | TIME_SECONDS), gSetupCode[setup],
             (dir > 0) ? "BUY" : "SELL", IntegerToString(score), SesName(ses), DoubleToString(sp, 0),
             DoubleToString(money, 2), DoubleToString(pl, 2), rr);
   FileClose(h);
}

void OnPositionClosed(ulong id)
{
   double info = TkGet(id, "I");
   if(info < 0.0 || !HistorySelectByPosition(id)) { TkDelete(id); return; }
   double pl = 0.0;
   datetime ot = 0, ct = 0;
   int dir = 0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
   {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      pl += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_COMMISSION) +
            HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_FEE);
      datetime t = (datetime)HistoryDealGetInteger(d, DEAL_TIME);
      if(HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN)
      {
         ot  = t;
         dir = (HistoryDealGetInteger(d, DEAL_TYPE) == DEAL_TYPE_BUY) ? 1 : -1;
      }
      if(t > ct) ct = t;
   }
   int code  = (int)MathRound(info);
   int setup = code / 100, ses = (code / 10) % 10, score = code % 10;
   double money = TkGet(id, "M"), sp = TkGet(id, "SP");
   if(setup >= 0 && setup < SETUP_N)
   {
      // breakeven closes (within 10% of the risk) teach nothing
      double band = (money > 0.0) ? 0.1 * money : 0.0;
      if(pl > band) LearnAdd(setup, ses, true);
      else if(pl < -band) LearnAdd(setup, ses, false);
      JournalWrite(ot, ct, setup, dir, score, ses, MathMax(sp, 0.0), MathMax(money, 0.0), pl);
      gLastRes = gSetupCode[setup] + " " + ((dir > 0) ? "BUY" : "SELL") + " closed $" + DoubleToString(pl, 2) +
                 ((money > 0.0) ? (" (" + DoubleToString(pl / money, 2) + "R)") : "");
   }
   TkDelete(id);
}

// forget tickets that are gone; book the ones that closed while the EA was off
void TkCleanup()
{
   string pre = Pfx() + "T";
   ulong ids[];
   int nid = 0;
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
   {
      string nm = GlobalVariableName(i);
      if(StringFind(nm, pre) != 0) continue;
      string rest = StringSubstr(nm, StringLen(pre));
      int us = StringFind(rest, "_");
      if(us <= 0) continue;
      ulong id = (ulong)StringToInteger(StringSubstr(rest, 0, us));
      bool dup = false;
      for(int k = 0; k < nid; k++) if(ids[k] == id) { dup = true; break; }
      if(dup) continue;
      ArrayResize(ids, nid + 1);
      ids[nid] = id;
      nid++;
   }
   for(int k = 0; k < nid; k++)
   {
      ulong id = ids[k];
      if(PositionExistsId(id) || OrderSelect(id)) continue;
      if(TkHas(id) && HistorySelectByPosition(id) && HistoryDealsTotal() > 1) OnPositionClosed(id);
      else TkDelete(id);
   }
}

//+------------------------------------------------------------------+
//| panel                                                             |
//+------------------------------------------------------------------+
void PanelLabel(string id, int x, int y, string txt, color c, int fs)
{
   string n = gObj + id;
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
      ObjectSetString(0, n, OBJPROP_FONT, "Consolas");
   }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, fs);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
}

void PanelButton(string id, int x, int y, int w, int h, string txt, color bg)
{
   string n = gObj + id;
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
      ObjectSetString(0, n, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, n, OBJPROP_COLOR, clrWhite);
   }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_STATE, false);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
}

void DrawPanel()
{
   int x = 12, y = 22, lh = 16;
   string bg = gObj + "BG";
   if(ObjectFind(0, bg) < 0)
   {
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, 5);
      ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, 15);
      ObjectSetInteger(0, bg, OBJPROP_XSIZE, 720);
      ObjectSetInteger(0, bg, OBJPROP_YSIZE, 222);
      ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'12,16,28');
      ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, bg, OBJPROP_COLOR, C'60,70,100');
      ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
   }
   int dt = StructDir(InpTrendTF), h1 = StructDir(PERIOD_H1), d5 = StructDir(PERIOD_M5);
   double tape = TapePressure(TAPE_MS);
   double eq = EaEquity();
   double mult = (gStart > 0.0) ? eq / gStart : 0.0;
   int nOpen = 0, nBuy = 0;
   double lots = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !IsOurs((ulong)PositionGetInteger(POSITION_MAGIC), PositionGetString(POSITION_SYMBOL))) continue;
      nOpen++;
      lots += PositionGetDouble(POSITION_VOLUME);
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) nBuy++;
   }
   string side = (gSide > 0) ? "BUY ONLY" : ((gSide < 0) ? "SELL ONLY" : "BOTH");
   string trail = (nOpen > 0) ? TrailTxt((nBuy * 2 >= nOpen) ? 1 : -1) : TrailTxt((dt != 0) ? dt : 1);
   PanelLabel("L1", x, y, "FLIP SCALPER V1 | " + _Symbol + " | " + ((InpMode == FS_AGGRESSIVE) ? "AGGRESSIVE" : "NORMAL") +
              " | " + side + " | " + (gSlOn ? "SL ON" : "HEDGE MODE") + " | LOT x" + DoubleToString(gLotAdj, 2) +
              (gPaused ? " | PAUSED" : ""), gPaused ? clrOrange : clrGold, 9);
   PanelLabel("L2", x, y + lh, "TREND " + TfName(InpTrendTF) + ":" + DirTxt(dt) + " H1:" + DirTxt(h1) + " M5:" + DirTxt(d5) +
              " | TRAIL:" + trail + ((InpTrailStartUsd > 0.0) ? (" @$" + DoubleToString(InpTrailStartUsd, 2)) : " @1R") + " | TAPE:" + DoubleToString(tape, 2) + " | SPREAD:" +
              IntegerToString(SymbolInfoInteger(_Symbol, SYMBOL_SPREAD)), C'150,210,255', 8);
   PanelLabel("L3", x, y + 2 * lh, "EQUITY $" + DoubleToString(eq, 2) + " / START $" + DoubleToString(gStart, 2) + " = " +
              DoubleToString(mult, 2) + "x | NEXT FLIP $" + DoubleToString(gCycleBase * InpFlipTarget, 2) + " | FLIPS " +
              IntegerToString(gFlips) + " | FLOOR $" + DoubleToString(gFloor, 2), clrWhite, 8);
   PanelLabel("L4", x, y + 3 * lh, "OPEN " + IntegerToString(nOpen) + "/" + IntegerToString(MAX_OPEN) + " (" + DoubleToString(lots, 2) +
              " L) | FLOATING $" + DoubleToString(EaFloating(), 2) + " | RISK USED $" + DoubleToString(OpenRiskMoney(), 0) +
              " / $" + DoubleToString(RiskCapMoney(), 0), clrSilver, 8);
   PanelLabel("L4B", x, y + 4 * lh, "HEDGE GROUPS " + IntegerToString(GroupCount()) + " | ZONE15 " +
              ((gZoneDir != 0) ? (DoubleToString(gZoneBot, _Digits) + "-" + DoubleToString(gZoneTop, _Digits)) : "-") +
              " | " + SesName(SessionIx()), clrSilver, 8);
   PanelLabel("L5", x, y + 5 * lh, "WIN% TM:" + WinTxt(ST_TM) + " SWB:" + WinTxt(ST_SWB) + " ZN:" + WinTxt(ST_ZN) +
              " SWP:" + WinTxt(ST_SWP) + " TR:" + WinTxt(ST_TR) + " STK:" + WinTxt(ST_STK), clrSilver, 8);
   PanelLabel("L6", x, y + 6 * lh, "LAST: " + gLastSig, C'120,230,150', 8);
   PanelLabel("L7", x, y + 7 * lh, "RESULT: " + gLastRes + " | " + gStatus, clrSilver, 8);
   int by = y + 8 * lh + 6, bw = 104, bh = 20, gap = 4;
   PanelButton("B_PAUSE", x, by, bw, bh, gPaused ? "RESUME" : "PAUSE", gPaused ? C'40,140,60' : C'200,130,20');
   PanelButton("B_CALL", x + (bw + gap), by, bw, bh, "CLOSE ALL", C'190,40,40');
   PanelButton("B_CPROF", x + 2 * (bw + gap), by, bw, bh, "CLOSE PROFIT", C'40,120,70');
   PanelButton("B_SL", x + 3 * (bw + gap), by, bw, bh, gSlOn ? "SL: ON" : "HEDGE MODE", gSlOn ? C'40,90,170' : C'150,40,40');
   PanelButton("B_RESET", x + 4 * (bw + gap), by, bw, bh, "RESET FLIP", C'70,70,90');
   by += bh + gap;
   PanelButton("B_CBUY", x, by, bw, bh, "CLOSE BUY", C'60,60,80');
   PanelButton("B_CSELL", x + (bw + gap), by, bw, bh, "CLOSE SELL", C'60,60,80');
   PanelButton("B_BUY", x + 2 * (bw + gap), by, bw, bh, "BUY ONLY", (gSide > 0) ? C'30,110,200' : C'50,55,70');
   PanelButton("B_SELL", x + 3 * (bw + gap), by, bw, bh, "SELL ONLY", (gSide < 0) ? C'30,110,200' : C'50,55,70');
   PanelButton("B_BOTH", x + 4 * (bw + gap), by, bw, bh, "BOTH", (gSide == 0) ? C'30,110,200' : C'50,55,70');
   by += bh + gap;
   PanelButton("B_LOTM", x, by, bw, bh, "LOT -", C'60,60,80');
   PanelButton("B_LOTP", x + (bw + gap), by, bw, bh, "LOT +", C'60,60,80');
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| events                                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpRiskPct <= 0.0 || InpRiskPct > 20.0 || InpCapital < 0.0 || InpMaxLot < 0.0 || InpSlBufAtr < 0.0 || InpSlBufAtr > 5.0 ||
      InpPartialPct < 0.0 || InpPartialPct > 100.0 || InpTrailAtr <= 0.0 || InpTrailAtr > 10.0 || InpTrailStartUsd < 0.0 || InpFlipTarget <= 1.0 ||
      InpFlipTarget > 100.0 || InpRatchetPct < 0.0 || InpRatchetPct > 100.0 || InpMagic == 0 || PeriodSeconds(InpTrendTF) < 300)
   {
      Print("FlipScalper: invalid inputs (risk 0-20%, capital >= 0, SL buffer 0-5, partial 0-100%, trail 0-10, trail start >= 0, flip target 1-100, ratchet 0-100%, magic > 0, trend timeframe M5 or higher)");
      return INIT_PARAMETERS_INCORRECT;
   }
   if(InpMagic >= 182001 && InpMagic <= 182061)
   {
      Print("FlipScalper: magic ", IntegerToString((long)InpMagic), " is used by DualQuant (182001-182061), choose another");
      return INIT_PARAMETERS_INCORRECT;
   }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.LogLevel(LOG_LEVEL_ERRORS);
   gObj = "FSP" + IntegerToString((long)InpMagic) + "_";
   for(int i = 0; i < 3; i++) { gAtrVal[i] = 0.0; gAtrBar[i] = 0; }
   gScN = 0;
   LoadState();
   if(gStartTime == 0 || gStart <= 0.0 || MathAbs(gCapIn - InpCapital) > 0.005)
   {
      gStartTime = TimeCurrent();
      gCapIn     = InpCapital;
      gStart     = (InpCapital > 0.0) ? InpCapital : AccountInfoDouble(ACCOUNT_EQUITY);
      gFloor     = 0.0;
      gFlips     = 0;
      gCycleBase = gStart;
   }
   gClosedPL = (InpCapital > 0.0) ? CalcClosedPL(gStartTime) : 0.0;
   TkCleanup();
   SaveState();
   gLastM1 = iTime(_Symbol, PERIOD_M1, 0); // act only on candles that close from now on
   gLastM5 = iTime(_Symbol, PERIOD_M5, 0);
   gKick = (OpenCount() == 0); // no trade open: the first one goes right away
   if(!gSlOn && !HedgeAllowed()) { gSlOn = true; SaveState(); }
   EventSetTimer(1);
   DrawPanel();
   Print("FlipScalper V1 started on ", _Symbol, " magic ", IntegerToString((long)InpMagic), " start $", DoubleToString(gStart, 2));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   SaveState();
   ObjectsDeleteAll(0, gObj);
   ChartRedraw();
}

void OnTick()
{
   MqlTick t;
   if(!SymbolInfoTick(_Symbol, t)) return;
   TickPush(t);
   long ms = (gTkCnt > 0) ? gTkMs[gTkHead] : (long)t.time * 1000;
   if(ms - gMgmtMs >= 250 || ms < gMgmtMs) { gMgmtMs = ms; ManagePositions(); GroupManage(); }
   gCandN = 0;
   TmOnTick();
   datetime m1 = iTime(_Symbol, PERIOD_M1, 0);
   if(m1 != 0 && m1 != gLastM1) { gLastM1 = m1; ZoneCheck(); }
   datetime m5 = iTime(_Symbol, PERIOD_M5, 0);
   if(m5 != 0 && m5 != gLastM5) { gLastM5 = m5; SweepCheck(); }
   ResolveCandidates();
   KickAndStack();
   if(ms - gPendMs >= 1000 || ms < gPendMs) { gPendMs = ms; PendingManage(); }
   if(ms - gPanelMs >= 1000 || ms < gPanelMs) { gPanelMs = ms; FlipCheck(); DrawPanel(); }
}

void OnTimer()
{
   FlipCheck();
   DrawPanel();
}

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
{
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD || trans.deal == 0) return;
   if(!HistoryDealSelect(trans.deal)) return;
   ulong d   = trans.deal;
   ulong pid = (ulong)HistoryDealGetInteger(d, DEAL_POSITION_ID);
   bool mine = IsOurs((ulong)HistoryDealGetInteger(d, DEAL_MAGIC), HistoryDealGetString(d, DEAL_SYMBOL)) || TkHas(pid);
   if(!mine || HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) return;
   gClosedPL += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_COMMISSION) +
                HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_FEE);
   long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
   if(entry == DEAL_ENTRY_IN)
   {
      double lt = TkGet(pid, "LT"); // a swing-breakout stop order filled: that level is used
      if(lt > 0.0)
      {
         if(HistoryDealGetInteger(d, DEAL_TYPE) == DEAL_TYPE_BUY) gUsedH = (datetime)MathMax((double)gUsedH, lt);
         else gUsedL = (datetime)MathMax((double)gUsedL, lt);
         SaveState();
      }
      return;
   }
   if((entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_OUT_BY || entry == DEAL_ENTRY_INOUT) && !PositionExistsId(pid))
      OnPositionClosed(pid);
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK || StringFind(sparam, gObj) != 0) return;
   string b = StringSubstr(sparam, StringLen(gObj));
   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   if(b == "B_PAUSE")      { gPaused = !gPaused; if(gPaused) DeleteAllPending(); }
   else if(b == "B_CALL")  CloseWhere(0);
   else if(b == "B_CPROF") CloseWhere(1);
   else if(b == "B_CBUY")  CloseWhere(2);
   else if(b == "B_CSELL") CloseWhere(3);
   else if(b == "B_SL")
   {
      if(gSlOn && !HedgeAllowed()) gStatus = "HEDGE MODE needs a hedging account: SL stays ON";
      else { gSlOn = !gSlOn; ApplySlMode(); }
   }
   else if(b == "B_BUY")   gSide = 1;
   else if(b == "B_SELL")  gSide = -1;
   else if(b == "B_BOTH")  gSide = 0;
   else if(b == "B_LOTM")  gLotAdj = MathMax(0.25, gLotAdj - 0.25);
   else if(b == "B_LOTP")  gLotAdj = MathMin(3.0, gLotAdj + 0.25);
   else if(b == "B_RESET") ResetFlip();
   else return;
   SaveState();
   DrawPanel();
}

// tester score: profit factor x win rate x (1 - max equity drawdown); fewer than 30 trades = 0
double OnTester()
{
   double trades = TesterStatistics(STAT_TRADES);
   double wins   = TesterStatistics(STAT_PROFIT_TRADES);
   double pf     = TesterStatistics(STAT_PROFIT_FACTOR);
   double dd     = TesterStatistics(STAT_EQUITY_DDREL_PERCENT);
   if(trades < 30.0) return 0.0;
   double wr = wins / trades;
   double score = pf * wr * 100.0 * (1.0 - MathMin(dd, 99.0) / 100.0);
   PrintFormat("FlipScalper tester: trades %.0f, win rate %.1f%%, profit factor %.2f, max equity DD %.1f%%, score %.2f",
               trades, wr * 100.0, pf, dd, score);
   return score;
}
//+------------------------------------------------------------------+
