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
//  TREND
//   M5 EMA 9/21/50 stack + H1 close vs EMA50 must agree, else NO TREND.
//   STRONG = EMA21-EMA50 gap >= 1 x ATR(M5) and M15 on the same side.
//
//  REACTION ZONES (rebuilt every H1 bar)
//   H4 previous 5 candles HLOC, D / 3D / W / 1M / 3M / 6M / Y HLOC,
//   M15 support / resistance (2+ swing touches), Asia / London / NY session
//   high-low (today + yesterday, server hours 1-9 / 9-15 / 15-23), daily
//   VWAP, round numbers (Gold 10, BTC 1000, ETH 50, Oil 1).
//
//  ENTRIES (each closed M1 candle, only in the trend direction, unlimited)
//   PB   pullback to M1 EMA9 and close back with the trend
//   BO   close beyond the previous 5 M1 candles' high / low (real body)
//   LVL  rejection wick / engulfing at a reaction zone
//   SWP  liquidity sweep: wick through a zone, close back
//   BRT  break of a zone, then retest and close beyond it
//   VWAP pullback to VWAP;  FVG  M5 fair value gap;  OB  M15 order block
//   +DIV RSI divergence, +VOL volume spike (confirmation, shown in comment)
//   Skipped when a W-or-bigger zone sits right ahead (unless BO / BRT).
//   Lot: 5X only when the 5X rule (STRONG trend + W-or-bigger zone + LVL /
//   SWP / BRT) is met AND the setup is proven by LEARNING; weak setups
//   trade half lot; everything else 1X. Trades are never blocked by the score.
//
//  NEWS FILTER (MT5 economic calendar, live only - off in the Strategy Tester)
//   High-impact news of USD (and the symbol's currencies): no new scalps /
//   DD hedge from 15 min before to 30 min after; winning scalps are booked
//   before the news. Hedges for protection and recovery keep running.
//
//  LEARNING (in the background: starts ~1 min after loading, again every day)
//   * Replay: the last ~30 days of M1 history are replayed with the same
//     setup rules and zones the EA had at that time. Every signal is judged
//     the EA's way: WIN = the trail would start (0.6 ATR M5 in profit) before
//     a hedge (2 ATR against), within 4 hours (spread included).
//   * Setup score: win rate of every setup tag and of the 5X rule.
//   * AI: a logistic-regression model learns from 25 features (trend gaps,
//     candle shape, RSI, VWAP distance, zone weight, room, volume, hour,
//     tags). It is first trained on the older 80% and tested on the newest
//     20%: used only if it beats the plain win rate there. Live trades teach
//     it too (booked clean = win, needed a hedge = loss).
//   * Optional ONNX model: the samples are saved to
//     Common\Files\DDR\<symbol>_samples.csv; MT5\Python\DDR_TrainONNX.py
//     trains a gradient-boosting model -> DDR\<symbol>_model.onnx, which the
//     EA loads after the next learning run (averaged with the built-in AI).
//   * Probability >= base win rate + 8% (and >= 60%) + 5X rule -> 5X;
//     probability <= base win rate - 15% -> half lot; else 1X. Until the first
//     learning run is done: 1X (5X waits for proof).
//   Past results do not guarantee future ones - the score only sizes the lot.
//
//  EXITS (profit only, no fixed $ amount anywhere)
//   Trail starts at 0.6 ATR profit (0.25 ATR once the trend turned against
//   the trade). Strong trend: wide trail (0.6 ATR or 20% of the peak, so a
//   big run keeps running); normal trend: 0.35 ATR or 10% of the peak; trend
//   turned or gone: tight 0.15 ATR. At least 0.15 ATR (max half the peak) is
//   kept. Profit is counted after commission.
//
//  RECOVERY
//   * Pool: 100% of every booked profit (real deal result, after commission);
//     on the same tick it closes as much of the OLDEST losing trade as the
//     pool pays for (min lot steps, 2% kept for slippage): other trades on
//     the symbol, the DD hedge, or a scalp whose hedge was already booked.
//     A fresh scalp is never cut. The pool is daily: a cut never spends
//     yesterday's profit, so every day's booked P/L stays >= 0.
//   * First-Last: when the newest trade of the main EA is in profit and its
//     trail is hit (trend turns), it is booked into the pool -> the pool cuts
//     the oldest loser.
//   * Scalp hedge: a scalp 2 x ATR(M5) against gets one same-lot hedge. The
//     hedge trails the same smart way and books in profit; a new hedge needs
//     a fresh 2 ATR move. Scalp + hedge net in profit -> both closed; a
//     pair locked in loss is paid down by the pool (same lots from both
//     legs) once no older loser waits.
//   * DD partial hedge: account DD >= 15% and this symbol in floating loss
//     -> 60% of the net lot imbalance on the opposite side (magic+1), only in
//     the trend direction; trails on ATR(M15) and books in profit into the
//     pool.
//   * Spike pause: M1 candle > 3 x ATR(M1) -> no new scalps / DD hedge for
//     15 min (hedges for protection and recovery keep running).
//   * Day close: from 23:00 server no new scalps, winning scalps are booked.
//     All closes are in profit, so the booked day P/L never goes negative
//     (only Max DD can book a loss).
//
//  SAFETY: a rejected order / close waits 10 s (no log spam); hedges skip
//  the margin pre-check; Algo Trading OFF is shown on the panel.
//
//  RISK: no stop-loss. Floating loss is capped only by Max DD (0 = off).
//  Hedging account required. Nothing here guarantees profit - demo first.
//+------------------------------------------------------------------+
#property copyright "DDRecoveryScalperEA"
#property version   "1.02"
#property description "Trend scalper on its own chart: profit-only smart trailing, profits pay down the oldest losing trades. News filter, self-learning setup score and AI lot sizing."

#include <Trade/Trade.mqh>

//--- inputs (only these)
input double InpLot          = 1.00;    // Lot (every scalp)
input double InpHighProbMult = 5.0;     // High-probability lot multiplier (5X rule + proven by learning)
input double InpMaxDD        = 0.0;     // Max DD % -> close this EA's trades + stop (0 = off)
input long   InpMagic        = 990200;  // Magic (DD hedge = Magic+1) - different on every chart

//--- managed inside
#define TRAIL_START      0.6    // trail starts at this x ATR profit
#define TRAIL_STRONG     0.6    // strong trend: x ATR ...
#define TRAIL_STRONG_PK  0.20   // ... or this part of the peak (wider wins)
#define TRAIL_NORMAL     0.35
#define TRAIL_NORMAL_PK  0.10
#define TRAIL_TIGHT      0.15   // trend turned / gone
#define TRAIL_START_FLIP 0.25   // trend turned against the trade: trail starts this early (x ATR)
#define TRAIL_LOCK       0.15   // once trailing, at least this x ATR profit is kept (max half the peak)
#define FAIL_COOL_SEC    10     // a failed order / close waits this long before a retry
#define HEDGE_ATR        2.0    // scalp hedge after this x ATR(M5) against
#define DPH_DD           15.0   // account DD % that arms the partial hedge
#define DPH_PCT          0.60   // partial hedge = this part of the net lot imbalance
#define SPIKE_ATR        3.0    // M1 candle range > this x ATR(M1) = spike
#define PAUSE_SEC        900    // pause after a spike (15 min)
#define DAY_END_HOUR     23     // server hour: no new scalps, winners booked
#define STRONG_GAP       1.0    // EMA21-EMA50 gap (x ATR M5) for a strong trend
#define SLIPPAGE_PTS     500
#define LV_MAX           120
#define ALL_MAX          140
#define PANEL_LINES      16
//--- news
#define NEWS_BEFORE_MIN  15     // no new scalps from this many minutes before a high-impact news ...
#define NEWS_AFTER_MIN   30     // ... until this many minutes after it
#define NEWS_REFRESH_SEC 300
//--- learning
#define NF               25     // features per signal
#define LEARN_BARS       43200  // M1 candles replayed (~30 days 24/7, ~6 weeks Gold)
#define LEARN_HORIZON    240    // a replayed signal is judged over the next 4 hours
#define LEARN_MIN_N      300    // signals needed before the AI model is trained
#define TAG_MIN_N        30     // signals needed before a setup's own win rate counts
#define SAMPLES_MAX      80000
#define LEARN_SLICE_MS   40     // learning work per timer call (the EA stays responsive)
#define TIMER_MS         200
#define LR_EPOCHS        300
#define LR_RATE          0.30
#define LR_L2            0.001
#define LR_ONLINE        0.02   // one live result moves the model this much
#define HP_EDGE          0.08   // 5X: probability >= base win rate + this ...
#define HP_MIN_P         0.60   // ... and at least this
#define WEAK_EDGE        0.15   // probability <= base win rate - this -> half lot
#define WEAK_MULT        0.5

//+------------------------------------------------------------------+
//| Globals                                                          |
//+------------------------------------------------------------------+
struct KLevel
  {
   double p;
   int    w;        // weight: 1 small ... 5 yearly
   string nm;
  };

struct LevelSet     // stored levels (rebuilt every H1 bar)
  {
   KLevel lv[LV_MAX];
   int    n;
  };

struct ZoneSet      // levels + VWAP + round numbers for one candle
  {
   double p[ALL_MAX];
   int    w[ALL_MAX];
   string nm[ALL_MAX];
   int    n;
  };

// Everything one setup check needs - filled live from the chart, or from history in the replay.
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
   MqlRates b[40];          // M1 candles, newest first; b[0] = the signal candle
   double   rsi[30];        // M1 RSI, newest first
   int      nrsi;
   MqlRates m5[40];         // closed M5 candles, newest first
   int      n5;
   MqlRates m15[100];       // closed M15 candles, newest first
   int      n15;
  };

struct DP
  {
   ulong  tk;
   long   mg;
   int    kind;     // 0 = other trade on this symbol (main EA / manual), 1 = scalp, 2 = scalp hedge, 3 = DD hedge,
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
int      hE9_1 = INVALID_HANDLE, hRSI_1 = INVALID_HANDLE, hATR_1 = INVALID_HANDLE;
int      hE9_5 = INVALID_HANDLE, hE21_5 = INVALID_HANDLE, hE50_5 = INVALID_HANDLE, hATR_5 = INVALID_HANDLE;
int      hE50_15 = INVALID_HANDLE, hATR_15 = INVALID_HANDLE, hE50_60 = INVALID_HANDLE;

double   g_atr1 = 0, g_atr5 = 0, g_atr15 = 0;
int      g_tDir = 0, g_tLvl = 0;        // trend direction; level 2 strong, 1 normal, 0 none
double   g_gs = 0, g_gf = 0, g_h1d = 0; // trend gaps (features)
double   g_vwap = 0;
datetime g_lastM1 = 0, g_lastH1 = 0;
bool     g_pend = false;
datetime g_pauseUntil = 0;
bool     g_halted = false;
bool     g_algoOff = false;              // Algo Trading switched off: nothing is sent
string   g_last = "-", g_state = "starting";
string   g_symTag = "";
double   g_round = 0;

LevelSet g_L;                            // live zones
ZoneSet  g_Z;
SigCtx   g_sc;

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
string   TGN[10] = {"PB", "BO", "LVL", "SWP", "BRT", "VWAP", "FVG", "OB", "DIV", "VOL"};
int      L_state = 0;                    // 0 idle, 1 load history, 2 replay, 3 train, 4 save samples
datetime L_next = 0;
long     L_dayDone = -1;                 // day of the last learning start
MqlRates rM1[];                          // replayed M1 candles (oldest first) + M1 indicators
double   rE9[], rRsi[], rA1[];
int      rN = 0, L_i = 0;
datetime L_m5 = 0, L_m15 = 0, L_h1 = 0;
bool     L_ok = false;
int      L_dir = 0, L_lvl = 0;
double   L_a5 = 0, L_a15 = 0, L_gs = 0, L_gf = 0, L_h1d = 0;
long     L_day = -1;
double   L_pv = 0, L_v = 0;
datetime L_pause = 0;
bool     L_warned = false;
LevelSet r_L;
ZoneSet  r_Z;
SigCtx   r_sc;
double   S_x[][NF];                      // replayed signals: features, result, 5X rule
int      S_y[];
int      S_hp[];
int      S_n = 0;
//--- learning: training
int      T_ph = 0, T_ep = 0, T_ntr = 0;
double   T_z[][NF];
double   t_w[NF + 1], t_mu[NF], t_sd[NF];
double   t_base = 0, t_tagR[10], t_hpR = 0;
int      t_tagN[10], t_hpN = 0;
bool     t_ok = false;
double   t_lift = 0, t_vAll = 0, t_vTop = 0;
int      t_vTopN = 0;
//--- the model in use
bool     g_mOk = false;                  // AI beat the plain win rate on unseen data
double   g_w[NF + 1], g_mu[NF], g_sd[NF];
double   g_base = 0.0;                   // plain win rate of all replayed signals (0 = not learned yet)
int      g_samples = 0;
double   g_tagR[10];
int      g_tagN[10];
double   g_hpR = 0;
int      g_hpN = 0;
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

// Index of the last bar of tf that was already closed at time t (-1 if none).
int ClosedShift(const ENUM_TIMEFRAMES tf, const datetime t)
  {
   int s = iBarShift(_Symbol, tf, t);
   if(s < 0) return -1;
   datetime o = iTime(_Symbol, tf, s);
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

// Trail distance for a position in direction dir (no fixed money anywhere).
double TrailDist(const int dir, const double atr, const double peak)
  {
   if(g_tDir == dir && g_tLvl == 2) return MathMax(TRAIL_STRONG * atr, TRAIL_STRONG_PK * peak);
   if(g_tDir == dir)                return MathMax(TRAIL_NORMAL * atr, TRAIL_NORMAL_PK * peak);
   return TRAIL_TIGHT * atr;                                  // trend turned or gone: tight
  }

// Updates the peak; true when the trail is hit with the trade still in profit.
bool TrailHit(const DP &p, const double atr)
  {
   if(atr <= 0.0) return false;
   string k = GK("P", p.tk);
   double pk = GGet(k, 0.0);
   if(p.dist > pk) { pk = p.dist; GSet(k, pk); }
   bool against = (g_tDir == -p.dir);                         // trend turned against it: book small profit too
   if(pk < (against ? TRAIL_START_FLIP : TRAIL_START) * atr) return false;
   if(p.dist <= 0.0 || p.money <= 0.0) return false;
   double lvl = MathMax(pk - TrailDist(p.dir, atr, pk), MathMin(TRAIL_LOCK * atr, 0.5 * pk));
   return (p.dist <= lvl);
  }

string TrailMode(void)
  {
   if(g_tDir == 0)  return "TIGHT (no trend)";
   if(g_tLvl == 2)  return "WIDE";
   return "NORMAL";
  }

//+------------------------------------------------------------------+
//| Reaction zones (as they were at time t: only closed bars)        |
//+------------------------------------------------------------------+
void AddLv(LevelSet &ls, const double p, const int w, const string nm)
  {
   if(p <= 0.0 || ls.n >= LV_MAX) return;
   ls.lv[ls.n].p  = p;
   ls.lv[ls.n].w  = w;
   ls.lv[ls.n].nm = nm;
   ls.n++;
  }

void AddHLOC(LevelSet &ls, const string tag, const double o, const double h, const double l, const double c, const int w)
  {
   AddLv(ls, h, w, tag + " H");
   AddLv(ls, l, w, tag + " L");
   AddLv(ls, o, w, tag + " O");
   AddLv(ls, c, w, tag + " C");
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

bool BuildLevels(LevelSet &ls, const datetime t, const double atr15)
  {
   ls.n = 0;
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
   if(Agg(PERIOD_MN1, sm, 3, o, h, l, c))  AddHLOC(ls, "3M", o, h, l, c, 4);
   if(Agg(PERIOD_MN1, sm, 6, o, h, l, c))  AddHLOC(ls, "6M", o, h, l, c, 4);
   if(Agg(PERIOD_MN1, sm, 12, o, h, l, c)) AddHLOC(ls, "Y", o, h, l, c, 5);
   AddSessions(ls, t);
   AddSR(ls, t, atr15);
   return (ls.n > 0);
  }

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

void AddZ(ZoneSet &z, const double p, const int w, const string nm)
  {
   if(p <= 0.0 || z.n >= ALL_MAX) return;
   z.p[z.n]  = p;
   z.w[z.n]  = w;
   z.nm[z.n] = nm;
   z.n++;
  }

// All zones for one candle: stored levels + VWAP + round numbers around price.
void BuildAll(ZoneSet &z, const LevelSet &ls, const double vwap, const double price)
  {
   z.n = 0;
   for(int i = 0; i < ls.n; i++) AddZ(z, ls.lv[i].p, ls.lv[i].w, ls.lv[i].nm);
   if(vwap > 0.0) AddZ(z, vwap, 2, "VWAP");
   if(g_round > 0.0 && price > 0.0)
     {
      double base = MathFloor(price / g_round) * g_round;
      for(int k = -2; k <= 3; k++)
        {
         double rp = base + k * g_round;
         long   ix = (long)MathRound(rp / g_round);
         AddZ(z, rp, (ix % 5 == 0) ? 2 : 1, "RN");
        }
     }
  }

//+------------------------------------------------------------------+
//| Setups (one code for live and replay)                            |
//+------------------------------------------------------------------+
bool InFVG(const int d, const SigCtx &c, const MqlRates &k)
  {
   int n = c.n5;
   if(n < 10) return false;
   for(int i = 1; i < n - 1; i++)                         // m5[i-1] newer, m5[i+1] older
     {
      if(d > 0)
        {
         double gLo = c.m5[i+1].high, gHi = c.m5[i-1].low;
         if(gHi <= gLo) continue;
         for(int j = 0; j < i - 1; j++) if(c.m5[j].low <= gLo) return false;     // newest gap already filled
         return (k.low <= gHi && k.close > gLo);
        }
      double sHi = c.m5[i+1].low, sLo = c.m5[i-1].high;
      if(sHi <= sLo) continue;
      for(int j = 0; j < i - 1; j++) if(c.m5[j].high >= sHi) return false;
      return (k.high >= sLo && k.close < sHi);
     }
   return false;
  }

bool InOB(const int d, const SigCtx &c, const MqlRates &k)
  {
   if(c.a15 <= 0.0) return false;
   int n = c.n15;
   if(n < 20) return false;
   for(int i = 2; i < n; i++)
     {
      MqlRates ob = c.m15[i];                             // last opposite candle
      MqlRates x  = c.m15[i - 1];                         // displacement candle
      if(d > 0)
        {
         if(!(ob.close < ob.open) || x.close - x.open < 1.2 * c.a15 || x.close <= ob.high) continue;
         for(int j = 0; j < i - 1; j++) if(c.m15[j].close < ob.low) return false;  // newest OB broken
         return (k.low <= ob.high && k.close >= ob.low);
        }
      if(!(ob.close > ob.open) || x.open - x.close < 1.2 * c.a15 || x.close >= ob.low) continue;
      for(int j = 0; j < i - 1; j++) if(c.m15[j].close > ob.high) return false;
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

// Setup check of the closed M1 candle c.b[0] in direction c.d.
// tags = setups found ("" = none), hp = 5X rule met, x = features for the score / AI.
void EvalCore(const SigCtx &c, const ZoneSet &z, string &tags, bool &hp, double &x[])
  {
   tags = ""; hp = false;
   int d = c.d;
   if(d == 0 || c.a1 <= 0.0 || c.a5 <= 0.0) return;
   MqlRates k = c.b[0];
   double body = MathAbs(k.close - k.open), rng = k.high - k.low;
   bool   pro  = (d > 0) ? (k.close > k.open) : (k.close < k.open);
   if(!pro || rng <= 0.0) return;
   double tol = 0.25 * c.a5;
   int    bigW = 0;

   //--- PB: pullback to M1 EMA9, close back with the trend
   if(c.e9m1 > 0.0 && ((d > 0) ? (k.low <= c.e9m1 && k.close > c.e9m1) : (k.high >= c.e9m1 && k.close < c.e9m1))) Tag(tags, "PB");
   //--- BO: close beyond the previous 5 candles
   double hh = -DBL_MAX, ll = DBL_MAX;
   for(int i = 1; i <= 5; i++) { hh = MathMax(hh, c.b[i].high); ll = MathMin(ll, c.b[i].low); }
   if(body >= 0.3 * c.a1 && ((d > 0) ? (k.close > hh) : (k.close < ll))) Tag(tags, "BO");

   //--- zones: rejection, sweep, break & retest
   double wick = (d > 0) ? MathMin(k.open, k.close) - k.low : k.high - MathMax(k.open, k.close);
   bool   rej  = (wick >= 1.5 * body && wick >= 0.3 * c.a1);
   bool   eng  = (d > 0) ? (c.b[1].close < c.b[1].open && k.close > c.b[1].open && k.open <= c.b[1].close)
                         : (c.b[1].close > c.b[1].open && k.close < c.b[1].open && k.open >= c.b[1].close);
   double pk   = 0.05 * c.a1;
   for(int i = 0; i < z.n; i++)
     {
      double L = z.p[i];
      bool touch = (d > 0) ? (k.low <= L + tol && k.close > L) : (k.high >= L - tol && k.close < L);
      if(touch && (rej || eng))
        {
         Tag(tags, (z.nm[i] == "VWAP") ? "VWAP" : "LVL");
         if(z.w[i] > bigW) bigW = z.w[i];
        }
      bool swp = (d > 0) ? (k.low < L - pk && k.close > L && c.b[1].low >= L - pk)
                         : (k.high > L + pk && k.close < L && c.b[1].high <= L + pk);
      if(swp) { Tag(tags, "SWP"); if(z.w[i] > bigW) bigW = z.w[i]; }
      if(touch)
        {
         for(int kk = 2; kk <= 15; kk++)
           {
            bool brk = (d > 0) ? (c.b[kk].close > L && c.b[kk+1].close <= L) : (c.b[kk].close < L && c.b[kk+1].close >= L);
            if(!brk) continue;
            bool held = true;
            for(int j = 1; j < kk; j++) if((d > 0) ? (c.b[j].close < L - tol) : (c.b[j].close > L + tol)) { held = false; break; }
            if(held) { Tag(tags, "BRT"); if(z.w[i] > bigW) bigW = z.w[i]; }
            break;
           }
        }
     }
   //--- FVG (M5) and order block (M15)
   if(InFVG(d, c, k)) Tag(tags, "FVG");
   if(InOB(d, c, k))  Tag(tags, "OB");
   if(tags == "") return;

   //--- room to the nearest W-or-bigger zone ahead (x ATR M5): no entry straight into it (breakouts excepted)
   double room = 3.0;
   for(int i = 0; i < z.n; i++)
     {
      if(z.w[i] < 3) continue;
      double dist = (d > 0) ? z.p[i] - k.close : k.close - z.p[i];
      if(dist > 0.0) room = MathMin(room, dist / c.a5);
     }
   if(room < 0.5 && !HasTag(tags, "BO") && !HasTag(tags, "BRT")) { tags = ""; return; }

   //--- confirmation (shown in the comment)
   if(Divergence(d, c)) tags += "+DIV";
   double avg = 0.0;
   for(int i = 1; i <= 20; i++) avg += (double)c.b[i].tick_volume;
   double vr = (avg > 0.0) ? (double)k.tick_volume / (avg / 20.0) : 1.0;
   if(avg > 0.0 && vr >= 1.5) tags += "+VOL";

   hp = (c.lvl == 2 && bigW >= 3 && (HasTag(tags, "LVL") || HasTag(tags, "SWP") || HasTag(tags, "BRT")));

   //--- features (all scale-free) for the setup score / AI
   double hr = (double)((long)k.time % 86400) / 3600.0;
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
   for(int t = 0; t < 10; t++) x[15 + t] = HasTag(tags, TGN[t]) ? 1.0 : 0.0;
  }

// Live context: the M1 candle that just closed.
bool FillLive(const int d)
  {
   MqlRates t1[];
   ArraySetAsSeries(t1, true);
   if(CopyRates(_Symbol, PERIOD_M1, 1, 40, t1) < 40) return false;
   for(int k = 0; k < 40; k++) g_sc.b[k] = t1[k];
   double r[];
   ArraySetAsSeries(r, true);
   g_sc.nrsi = (CopyBuffer(hRSI_1, 0, 1, 30, r) == 30) ? 30 : 0;
   for(int k = 0; k < g_sc.nrsi; k++) g_sc.rsi[k] = r[k];
   MqlRates t5[];
   ArraySetAsSeries(t5, true);
   g_sc.n5 = MathMax(0, CopyRates(_Symbol, PERIOD_M5, 1, 40, t5));
   for(int k = 0; k < g_sc.n5; k++) g_sc.m5[k] = t5[k];
   MqlRates t15[];
   ArraySetAsSeries(t15, true);
   g_sc.n15 = MathMax(0, CopyRates(_Symbol, PERIOD_M15, 1, 100, t15));
   for(int k = 0; k < g_sc.n15; k++) g_sc.m15[k] = t15[k];
   g_sc.d    = d;
   g_sc.lvl  = g_tLvl;
   g_sc.a1   = g_atr1;
   g_sc.a5   = g_atr5;
   g_sc.a15  = g_atr15;
   g_sc.e9m1 = Buf(hE9_1, 1);
   g_sc.gs   = g_gs;
   g_sc.gf   = g_gf;
   g_sc.h1d  = g_h1d;
   g_sc.vwap = g_vwap;
   return true;
  }

void Evaluate(const int d, string &tags, bool &hp, double &x[])
  {
   tags = ""; hp = false;
   if(!FillLive(d)) return;
   EvalCore(g_sc, g_Z, tags, hp, x);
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
   for(int t = 0; t < 10; t++)
      if(x[15 + t] > 0.5 && g_tagN[t] >= TAG_MIN_N) { s += g_tagR[t]; n++; }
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

double LotMult(const bool hp, const double p, string &why)
  {
   if(g_base <= 0.0 || p < 0.0)
     {
      why = hp ? "5X waits (not proven yet) -> 1X" : "1X (still learning)";
      return 1.0;
     }
   double hiP = MathMax(HP_MIN_P, MathMin(0.95, g_base + HP_EDGE));
   if(hp && g_hpN >= TAG_MIN_N && g_hpR >= g_base && p >= hiP) { why = "5X proven"; return InpHighProbMult; }
   if(p <= g_base - WEAK_EDGE) { why = "weak setup -> half lot"; return WEAK_MULT; }
   why = hp ? "5X not proven -> 1X" : "1X";
   return 1.0;
  }

bool DayEndWindow(void)
  {
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   return (t.hour >= DAY_END_HOUR);
  }

void TryEntry(void)
  {
   if(g_halted)                      { g_state = "HALTED (Max DD)"; return; }
   if(g_tDir == 0)                   { g_state = "no trend - waiting"; return; }
   if(TimeCurrent() < g_pauseUntil)  { g_state = "spike pause"; return; }
   string nw = "";
   if(NewsPhase(nw) > 0)             { g_state = "news pause"; return; }
   if(DayEndWindow())                { g_state = "day close - no new scalps"; return; }
   string tags = "";
   bool   hp   = false;
   double x[NF];
   ArrayInitialize(x, 0.0);
   Evaluate(g_tDir, tags, hp, x);
   if(tags == "") { g_state = "waiting for setup"; return; }
   string src = "", why = "";
   double p    = SignalProb(x, src);
   double mult = LotMult(hp, p, why);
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
      g_last  = StringFormat("%s %.2f %s%s", (g_tDir > 0 ? "BUY" : "SELL"), lot,
                             (mult > 1.0 ? "5X " : (mult < 1.0 ? "half " : "")), tags);
      g_state = "scalp sent";
      PrintFormat("Scalp: %s | %s", g_last, g_sig);
     }
  }

//+------------------------------------------------------------------+
//| Learning: replay history -> setup score -> AI model              |
//+------------------------------------------------------------------+
bool LearnLoad(void)
  {
   int want = MathMin(LEARN_BARS, Bars(_Symbol, PERIOD_M1) - 2);
   int calc = MathMin(BarsCalculated(hE9_1), MathMin(BarsCalculated(hRSI_1), BarsCalculated(hATR_1))) - 2;
   want = MathMin(want, calc);
   if(want < 3000)
     {
      if(!L_warned) { Print("Learning: waiting for M1 history (at least 3000 candles) ..."); L_warned = true; }
      return false;
     }
   ArrayFree(rM1); ArrayFree(rE9); ArrayFree(rRsi); ArrayFree(rA1);
   rN = CopyRates(_Symbol, PERIOD_M1, 1, want, rM1);          // oldest first
   if(rN < 3000) return false;
   datetime t0 = rM1[0].time, t1 = rM1[rN - 1].time;
   if(CopyBuffer(hE9_1, 0, t0, t1, rE9) != rN || CopyBuffer(hRSI_1, 0, t0, t1, rRsi) != rN ||
      CopyBuffer(hATR_1, 0, t0, t1, rA1) != rN) return false;
   S_n = 0; L_i = 0; L_m5 = 0; L_m15 = 0; L_h1 = 0; L_ok = false;
   L_day = -1; L_pv = 0.0; L_v = 0.0; L_pause = 0; T_ph = 0;
   PrintFormat("Learning: replaying %d M1 candles (%s .. %s) ...", rN, TimeToString(t0), TimeToString(t1));
   return true;
  }

// Trend + higher-timeframe candles as the live EA saw them at time te (cached per M5 bar).
bool ReplayHTF(const datetime te)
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
   MqlRates t5[];
   ArraySetAsSeries(t5, true);
   r_sc.n5 = MathMax(0, CopyRates(_Symbol, PERIOD_M5, s5, 40, t5));
   for(int j = 0; j < r_sc.n5; j++) r_sc.m5[j] = t5[j];
   datetime o15 = (datetime)((long)te - (long)te % 900);
   if(o15 != L_m15)
     {
      L_m15 = o15;
      MqlRates t15[];
      ArraySetAsSeries(t15, true);
      r_sc.n15 = MathMax(0, CopyRates(_Symbol, PERIOD_M15, s15, 100, t15));
      for(int j = 0; j < r_sc.n15; j++) r_sc.m15[j] = t15[j];
     }
   L_ok = (L_a5 > 0.0 && L_a15 > 0.0);
   return L_ok;
  }

// Result of a replayed signal, judged the EA's way (spread included):
// 1 = 0.6 ATR in profit (trail starts) before 2 ATR against (hedge); 0 = hedge first / nothing in 4 h; -1 = too recent.
int Outcome(const int i, const int d, const double a5, const double pt)
  {
   double win = TRAIL_START * a5, loss = HEDGE_ATR * a5;
   if(win <= 0.0) return -1;
   double entry = (d > 0) ? rM1[i].close + rM1[i].spread * pt : rM1[i].close;   // buy at ask, sell at bid
   int last = MathMin(rN - 1, i + LEARN_HORIZON);
   for(int j = i + 1; j <= last; j++)
     {
      double sp  = rM1[j].spread * pt;
      double fav = (d > 0) ? rM1[j].high - entry : entry - (rM1[j].low + sp);
      double adv = (d > 0) ? entry - rM1[j].low : (rM1[j].high + sp) - entry;
      if(adv >= loss) return 0;                              // hedge first (both in one candle = worst case)
      if(fav >= win)  return 1;
     }
   return (i + LEARN_HORIZON <= rN - 1) ? 0 : -1;
  }

void AddSample(const double &x[], const int y, const bool hp)
  {
   if(S_n >= SAMPLES_MAX) return;
   if(S_n >= ArraySize(S_y))
     {
      int nz = S_n + 2000;
      ArrayResize(S_y, nz);
      ArrayResize(S_hp, nz);
      ArrayResize(S_x, nz);
     }
   for(int k = 0; k < NF; k++) S_x[S_n][k] = x[k];
   S_y[S_n]  = y;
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
      //--- daily VWAP up to this candle
      long dn = DayNum(k.time);
      if(dn != L_day) { L_day = dn; L_pv = 0.0; L_v = 0.0; }
      L_pv += (k.high + k.low + k.close) / 3.0 * (double)k.tick_volume;
      L_v  += (double)k.tick_volume;
      if(i < 45 || i >= rN - 1) continue;
      datetime te = k.time + 60;                              // live checks this candle when the next one opens
      MqlDateTime tm;
      TimeToStruct(te, tm);
      if(tm.hour >= DAY_END_HOUR) continue;                   // day close window: no new scalps
      double ref = (rA1[i - 1] > 0.0) ? rA1[i - 1] : rA1[i];
      if(ref > 0.0 && k.high - k.low > SPIKE_ATR * ref) L_pause = te + PAUSE_SEC;
      if(te < L_pause) continue;                              // spike pause
      if(!ReplayHTF(te) || L_dir == 0) continue;
      if(!((L_dir > 0) ? (k.close > k.open) : (k.close < k.open))) continue;
      //--- zones as the live EA had them this hour
      datetime h1 = (datetime)((long)te - (long)te % 3600);
      if(h1 != L_h1)
        {
         L_h1 = h1;
         int s15 = ClosedShift(PERIOD_M15, h1);
         BuildLevels(r_L, h1, (s15 >= 1) ? Buf(hATR_15, s15) : 0.0);
        }
      double vw = (L_v > 0.0) ? L_pv / L_v : 0.0;
      BuildAll(r_Z, r_L, vw, k.close);
      //--- the same context the live EA builds
      for(int j = 0; j < 40; j++) r_sc.b[j]   = rM1[i - j];
      for(int j = 0; j < 30; j++) r_sc.rsi[j] = rRsi[i - j];
      r_sc.nrsi = 30;
      r_sc.d    = L_dir;
      r_sc.lvl  = L_lvl;
      r_sc.a1   = rA1[i];
      r_sc.a5   = L_a5;
      r_sc.a15  = L_a15;
      r_sc.e9m1 = rE9[i];
      r_sc.gs   = L_gs;
      r_sc.gf   = L_gf;
      r_sc.h1d  = L_h1d;
      r_sc.vwap = vw;
      string tags = "";
      bool   hp   = false;
      double x[NF];
      ArrayInitialize(x, 0.0);
      EvalCore(r_sc, r_Z, tags, hp, x);
      if(tags == "") continue;
      int y = Outcome(i, L_dir, L_a5, pt);
      if(y < 0) continue;
      AddSample(x, y, hp);
     }
   if(L_i < rN) return;
   ArrayFree(rM1); ArrayFree(rE9); ArrayFree(rRsi); ArrayFree(rA1);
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
      PrintFormat("ONNX model %s does not fit the %d features (%d) - built-in AI only.", f, NF, GetLastError());
      OnnxRelease(h);
      return;
     }
   g_onnx = h;
   PrintFormat("ONNX model loaded: Common\\Files\\%s", f);
  }

void LearnDone(void)
  {
   ArrayFree(S_x); ArrayFree(S_y); ArrayFree(S_hp);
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
   g_lift = t_lift; g_vAll = t_vAll; g_vTop = t_vTop; g_vTopN = t_vTopN;
   ArrayFree(T_z);
   T_ph = 0;
   PrintFormat("Learning done: %d signals, plain win rate %.1f%%, 5X rule %.1f%% (n %d). AI %s (test: %+.1f%% vs plain rate, top picks %.0f%% of %d vs %.0f%%).",
               S_n, g_base * 100.0, g_hpR * 100.0, g_hpN, (g_mOk ? "ON" : "no edge - setup stats used"),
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
      int w = 0, hn = 0, hw = 0;
      int tn[10], tw[10];
      ArrayInitialize(tn, 0);
      ArrayInitialize(tw, 0);
      for(int s = 0; s < S_n; s++)
        {
         w += S_y[s];
         if(S_hp[s] == 1) { hn++; hw += S_y[s]; }
         for(int t = 0; t < 10; t++) if(S_x[s][15 + t] > 0.5) { tn[t]++; tw[t] += S_y[s]; }
        }
      t_base = (S_n > 0) ? (double)w / S_n : 0.0;
      for(int t = 0; t < 10; t++) { t_tagN[t] = tn[t]; t_tagR[t] = (tw[t] + 10.0 * t_base) / (tn[t] + 10.0); }
      t_hpN = hn;
      t_hpR = (hw + 10.0 * t_base) / (hn + 10.0);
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

// Scalp hedges and DD hedges trail and book in profit.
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
      if(g_p[i].kind == 3 && TrailHit(g_p[i], g_atr15)) return Book(i, "DD hedge booked");
     }
   return false;
  }

// Account DD >= 15% and this symbol in floating loss -> 60% of the net lot imbalance on the
// other side, trend direction only.
bool OpenDDHedge(void)
  {
   if(g_halted || TimeCurrent() < g_pauseUntil) return false;
   string nw = "";
   if(NewsPhase(nw) > 0) return false;
   for(int i = 0; i < g_n; i++) if(g_p[i].kind == 3) return false;   // one DD hedge set at a time
   if(DDPct() < DPH_DD) return false;
   double net = 0.0, sym = 0.0;
   for(int i = 0; i < g_n; i++) { net += g_p[i].dir * g_p[i].vol; sym += g_p[i].money; }
   if(sym >= 0.0) return false;                                       // DD comes from other symbols
   int hdir = (net > 0.0) ? -1 : 1;
   double v = FloorLot(MathAbs(net) * DPH_PCT);
   if(v < SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN) || g_tDir != hdir) return false;
   if(!SendSplit(InpMagic + 1, hdir, v, "DDR|DDHEDGE", false)) return false;
   g_last = StringFormat("DD hedge %s %.2f (DD %.1f%%, net %.2f lots)", (hdir > 0 ? "BUY" : "SELL"), v, DDPct(), net);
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

// From 23:00 server: winning scalps are booked (day closes in profit).
bool DayEndBook(void)
  {
   if(!DayEndWindow()) return false;
   for(int i = 0; i < g_n; i++)
      if(g_p[i].kind == 1 && g_p[i].hIdx < 0 && g_p[i].money > 0.0 && g_p[i].dist > 0.0) return BookScalp(i, "day close");
   return false;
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

bool Manage(void)
  {
   if(ScalpHedges()) return true;      // protection first
   if(PayDown())     return true;      // fast recovery
   if(GroupExit())   return true;
   if(HedgeTrails()) return true;
   if(OpenDDHedge()) return true;
   if(ScalpTrails()) return true;
   if(FirstLast())   return true;
   if(DayEndBook())  return true;
   if(NewsBook())    return true;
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
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 680);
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
   if(L_state == 2) return StringFormat("AI       : learning - replay %d%%", (rN > 0) ? L_i * 100 / rN : 0) + old;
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
   string tr = (g_tDir == 0) ? "NO TREND" : ((g_tDir > 0 ? "BUY " : "SELL ") + (g_tLvl == 2 ? "STRONG (5X rule ready)" : "NORMAL"));
   int    pauseMin = (TimeCurrent() < g_pauseUntil) ? (int)((g_pauseUntil - TimeCurrent()) / 60) + 1 : 0;
   string cur = AccountInfoString(ACCOUNT_CURRENCY);
   //--- live results and the best setup
   double lw = GGet(GS("LW"), 0.0), lh = GGet(GS("LH"), 0.0);
   string best = "-";
   double br   = -1.0;
   for(int t = 0; t < 10; t++)
      if(g_tagN[t] >= TAG_MIN_N && g_tagR[t] > br) { br = g_tagR[t]; best = StringFormat("%s %.0f%% (n %d)", TGN[t], br * 100.0, g_tagN[t]); }
   string hpS = (g_hpN >= TAG_MIN_N) ? StringFormat("%.0f%% (n %d)", g_hpR * 100.0, g_hpN) : "n/a";
   string nwTxt = "";
   int    nwPh  = NewsPhase(nwTxt);

   PL(0,  StringFormat("DD RECOVERY SCALPER  [%s]  %s", g_symTag, _Symbol), clrGold);
   PL(1,  "Trend    : " + tr + " | trail " + TrailMode(), (g_tDir > 0) ? clrDodgerBlue : (g_tDir < 0) ? clrOrange : clrSilver);
   PL(2,  StringFormat("Scalps   : %d open %.2f lots | hedges %d | net %.2f", ns, sl, nh, sNet), sNet >= 0 ? clrLimeGreen : clrTomato);
   PL(3,  (nd > 0) ? StringFormat("DD hedge : %d x %.2f lots | net %.2f", nd, dl, dNet) : StringFormat("DD hedge : - (arms at DD %.0f%%)", DPH_DD), clrWhiteSmoke);
   PL(4,  StringFormat("Main     : buy %.2f / sell %.2f lots | net %.2f %s", mb, ms, mNet, cur), mNet >= 0 ? clrLimeGreen : clrTomato);
   PL(5,  StringFormat("Pool     : %.2f | Today booked +%.2f | recovered %.2f", Pool(), GGet(GS("DB"), 0.0), GGet(GS("DR"), 0.0)), clrLimeGreen);
   PL(6,  StringFormat("DD       : %.2f%% | Max DD %s", DDPct(), (InpMaxDD > 0.0 ? StringFormat("%.1f%%", InpMaxDD) : "OFF")),
          g_halted ? clrTomato : clrWhiteSmoke);
   string stt = g_state;
   if(nwPh > 0)       stt = "NEWS PAUSE: " + nwTxt;
   if(pauseMin > 0)   stt = StringFormat("spike pause %d min", pauseMin);
   if(g_foreign > 0)  stt = StringFormat("WARNING: %d trades of another DDRecovery chart here", g_foreign);
   if(g_algoOff)      stt = "Algo Trading OFF - nothing sent";
   if(g_halted)       stt = "HALTED (Max DD)";
   PL(7,  "Status   : " + stt, (g_algoOff || g_halted || g_foreign > 0) ? clrTomato : (nwPh > 0 ? clrOrange : clrSilver));
   PL(8,  AiLine(), g_mOk ? clrAqua : clrSilver);
   PL(9,  "Signal   : " + g_sig, clrSilver);
   PL(10, StringFormat("Live     : %.0f clean / %.0f hedged%s | best setup %s | 5X rule %s", lw, lh,
                       (lw + lh > 0.0 ? StringFormat(" (%.0f%%)", lw * 100.0 / (lw + lh)) : ""), best, hpS), clrSilver);
   PL(11, NewsLine(), (nwPh > 0) ? clrOrange : clrSilver);
   PL(12, (up < DBL_MAX)  ? StringFormat("Above    : %s %s (+%s)", upN, DoubleToString(up, _Digits), DoubleToString(up - px, _Digits)) : "Above    : -", clrSilver);
   PL(13, (dn > -DBL_MAX) ? StringFormat("Below    : %s %s (-%s)", dnN, DoubleToString(dn, _Digits), DoubleToString(px - dn, _Digits)) : "Below    : -", clrSilver);
   PL(14, "Last     : " + g_last, clrSilver);
   PL(15, StringFormat("Lot %.2f | 5X x%.1f (proven setups only) | Magic %I64d (+1 DD hedge) | zones %d", InpLot, InpHighProbMult, InpMagic, g_Z.n), clrDimGray);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Init / Deinit                                                    |
//+------------------------------------------------------------------+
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
   hE9_5   = iMA(_Symbol, PERIOD_M5, 9, 0, MODE_EMA, PRICE_CLOSE);
   hE21_5  = iMA(_Symbol, PERIOD_M5, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE50_5  = iMA(_Symbol, PERIOD_M5, 50, 0, MODE_EMA, PRICE_CLOSE);
   hATR_5  = iATR(_Symbol, PERIOD_M5, 14);
   hE50_15 = iMA(_Symbol, PERIOD_M15, 50, 0, MODE_EMA, PRICE_CLOSE);
   hATR_15 = iATR(_Symbol, PERIOD_M15, 14);
   hE50_60 = iMA(_Symbol, PERIOD_H1, 50, 0, MODE_EMA, PRICE_CLOSE);
   if(hE9_1 == INVALID_HANDLE || hRSI_1 == INVALID_HANDLE || hATR_1 == INVALID_HANDLE || hE9_5 == INVALID_HANDLE ||
      hE21_5 == INVALID_HANDLE || hE50_5 == INVALID_HANDLE || hATR_5 == INVALID_HANDLE || hE50_15 == INVALID_HANDLE ||
      hATR_15 == INVALID_HANDLE || hE50_60 == INVALID_HANDLE)
     {
      Print("Indicator handles failed, error ", GetLastError());
      return INIT_FAILED;
     }
   trade.SetDeviationInPoints((ulong)SLIPPAGE_PTS);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.LogLevel(LOG_LEVEL_ERRORS);
   g_halted = false;
   g_lastM1 = 0; g_lastH1 = 0; g_pend = false; g_pauseUntil = 0;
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
   OnnxTryLoad();
   EventSetMillisecondTimer(TIMER_MS);
   PrintFormat("DDRecoveryScalperEA on %s [%s]: lot %.2f, 5X x%.1f (proven only), Max DD %s, magic %I64d. Learning starts in the background.",
               _Symbol, g_symTag, InpLot, InpHighProbMult, (InpMaxDD > 0.0 ? DoubleToString(InpMaxDD, 1) + "%" : "OFF"), InpMagic);
   return INIT_SUCCEEDED;
  }

void Rel(int &h) { if(h != INVALID_HANDLE) IndicatorRelease(h); h = INVALID_HANDLE; }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(E_h != INVALID_HANDLE) { FileClose(E_h); E_h = INVALID_HANDLE; }
   if(g_onnx != INVALID_HANDLE) { OnnxRelease(g_onnx); g_onnx = INVALID_HANDLE; }
   Rel(hE9_1); Rel(hRSI_1); Rel(hATR_1); Rel(hE9_5); Rel(hE21_5);
   Rel(hE50_5); Rel(hATR_5); Rel(hE50_15); Rel(hATR_15); Rel(hE50_60);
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

   //--- new M1 bar: trend, VWAP, zones, spike check, entry check queued
   datetime m1 = iTime(_Symbol, PERIOD_M1, 0);
   if(m1 != 0 && m1 != g_lastM1)
     {
      g_lastM1 = m1;
      CalcTrend();
      CalcVWAP();
      datetime h1 = iTime(_Symbol, PERIOD_H1, 0);
      if(h1 != 0 && h1 != g_lastH1 && BuildLevels(g_L, TimeCurrent(), g_atr15)) { g_lastH1 = h1; CleanupGV(); }
      BuildAll(g_Z, g_L, g_vwap, Bid());
      double rng = iHigh(_Symbol, PERIOD_M1, 1) - iLow(_Symbol, PERIOD_M1, 1);
      double ref = Buf(hATR_1, 2);                        // ATR before the spike candle
      if(ref <= 0.0) ref = g_atr1;
      if(ref > 0.0 && rng > SPIKE_ATR * ref)
        {
         g_pauseUntil = TimeCurrent() + PAUSE_SEC;
         g_last = StringFormat("spike %.2f (> %.1f x ATR) - new trades paused 15 min", rng, SPIKE_ATR);
        }
      g_pend = true;
     }

   g_algoOff = (!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED));
   if(g_algoOff) { UpdatePanel(); return; }                 // analysis and panel keep running
   MaxDDCheck();
   if(!g_halted && Manage()) { ReadAll(); UpdatePanel(); return; }
   if(g_pend) { g_pend = false; TryEntry(); ReadAll(); }
   UpdatePanel();
  }
//+------------------------------------------------------------------+
