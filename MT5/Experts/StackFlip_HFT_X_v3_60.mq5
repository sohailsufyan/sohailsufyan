//+----------------------------------------------------------------------+
//| StackFlip_HFT_X_v3_60.mq5                                            |
//|  Tick-speed two-sided scalper for ANY symbol (Gold, BTC, FX ..)      |
//+----------------------------------------------------------------------+
//| WHAT IT DOES                                                         |
//|  - MINUTE ENGINE (v3.60): at least 3 REAL trades EVERY minute,       |
//|    WITH THE TREND, one per 20 s (0-19 s, 20-39 s, 40-59 s).          |
//|    Trend = 4 votes: H1 trend, M5 close vs M5 EMA21, M5 structure     |
//|    (HH+HL / LH+LL), M1 close vs rising / falling EMA20. 2+ votes     |
//|    one way = candidate; it turns only after 2 closed M1 bars.        |
//|    Flat -> the order opens a basket; open basket -> it joins it.     |
//|    Orders of the learned strategies in that minute count too.        |
//|    Basket more than 0.5u under water: the minute order goes at       |
//|    the broker minimum lot and a learned signal adds 1 order, not     |
//|    a stack (smart DCA, trading goes on).                             |
//|    When the trend turns, a basket on the old side closes if in       |
//|    profit, else it is LOCKED (see recovery model).                   |
//|  - ALL real entries go WITH THE TREND (paper: both sides).           |
//|  - 55 pure SCALPING strategies (no swing), learning decides:         |
//|     0 Tick burst (HFT)               1 Holy Grail EMA20 tag + break  |
//|     2 Liquidity sweep + MSS          3 FVG 50% (CE) retest           |
//|     4 Bollinger squeeze release      5 Engulfing at EMA20            |
//|     6 RSI-2 dip / rip                7 Inside-bar breakout           |
//|     8 London/NY ORB + retest         9 Asian range breakout          |
//|    10 Prior-day high/low sweep      11 Equal highs/lows raid         |
//|    12 Swing failure (SFP)           13 Pin bar at key level          |
//|    14 Inverse FVG retest            15 Bollinger outer-band fade     |
//|    16 VWAP 2-sigma reversion     17-19 H1 trend strength 1/2/3       |
//|    20 Trend pulse (minute engine)   21 EMA 8/21 cross                |
//|    22 Triple EMA pullback           23 Hull MA turn                  |
//|    24 Supertrend flip               25 ADX>25 continuation           |
//|    26 Donchian 20 breakout          27 NR7 expansion                 |
//|    28 Failed breakout trap          29 ATR expansion breakout        |
//|    30 Order block (fresh) touch     31 Double top / bottom           |
//|    32 RSI divergence                33 Stochastic RSI cross          |
//|    34 Connors pullback              35 Z-score revert                |
//|    36 Choppiness range fade         37 MFI snap                      |
//|    38 Williams %R hook              39 RSI + Bollinger tag           |
//|    40 Fib 78.6% deep sweep          41 Climax volume wick            |
//|    42 London/NY overlap exhaustion  43 London fix reversion          |
//|    44 Order block + FVG 50%         45 Breaker block retest          |
//|    46 CHoCH pullback                47 BOS + golden zone             |
//|    48 Sweep + IOFED 25% fill        49 Three-drive exhaustion        |
//|    50 Judas swing (Power of 3)      51 Round number break+retest     |
//|    52 Value area 80% rule           53 Kalman snapback               |
//|    54 EQH/EQL break + retest (all on closed M1 candles)              |
//|  - LEARNING (shadow): every signal of every strategy is traded       |
//|    ON PAPER first, with the real exits and the spread paid.          |
//|    Each strategy x 4 contexts (with / against the D1-3D-W1 bias,     |
//|    trend / chop on M5) = 220 arms. An arm trades REAL money only     |
//|    when proven (20+ strategy trades, 10+ own, score +0.20, proof     |
//|    test). A LIVE signal on the side of the open basket adds its      |
//|    stack to it (once per strategy and minute).                       |
//|  - LOT (v3.60): input lot x compounding x martingale step            |
//|    x volatility (ATR 120-bar avg / ATR now, 0.5..1.5)                |
//|    x half Kelly of the arm's paper trades (0.5..1.5),                |
//|    one order <= 2% of equity at its 2u stop, then the ACCOUNT        |
//|    RISK BUDGET: open basket risk at the 2u stop above 3% of          |
//|    equity (split between the symbols the EA trades) -> the new       |
//|    order gets a smaller lot (broker minimum). Never skipped.         |
//|  - 60/40 ENTRY: a stack of 3+ orders goes 60% now, 40% on a          |
//|    0.3 ATR pullback (or after 5 minutes).                            |
//|  - MONEY PROTECTION (built in, no inputs):                           |
//|     * orders per signal by proof: score 0.3/0.5/0.8 -> 3/6/10        |
//|     * 3 real losses in a row -> that arm paper only 60 min;          |
//|       real average below 0 over 10 trades -> paper only 4 h          |
//|     * day profit lock: own profit above 1% falls back to half ->     |
//|       close, then 1 order per signal for the rest of the day         |
//|     * no spread rule, no spike pause, no session block               |
//|     * at most 60 basket positions (locks not counted)                |
//|     * NEWS (MT5 calendar, high impact, USD + symbol currencies):     |
//|       no new real entry 30 min before to 30 min after; open          |
//|       trades closed 2 min before. Not in the Strategy Tester.        |
//|  - RECOVERY MODEL (built in, no inputs):                             |
//|     * PROFIT-ONLY EXITS: trailing, profit lock and time exits        |
//|       close only in profit. A losing basket is LOCKED with an        |
//|       opposite order of the same volume (hedging accounts).          |
//|     * RECOVERY POOL: new profit pays back the oldest lock.           |
//|     * at most 5 locks; on a 6th, on NETTING, or when the lock        |
//|       would use over 50% of equity as margin (or half the broker     |
//|       volume limit), the plain stop closes the loss.                 |
//|     * PARTIAL BOOKING 30% at +1u and 30% more at +2u.                |
//|     * SMART TRAIL behind the last M1 swing with the H1 trend.        |
//|     * MARTINGALE x1.5 per losing basket, at most 4 steps.            |
//|     * Max daily DD and the stop-out guard close EVERYTHING,          |
//|       locks too: keep Max DD on (20-30%).                            |
//|  - COMPOUNDING: InpLotSize x (balance now / start balance),          |
//|    lower of balance and equity; start in GV HFX_<magic>_CB.          |
//|  - CSV report every 15 min: MQL5/Files/HFX_<symbol>_<magic>.csv      |
//|  - No broker SL / TP. Exits are virtual (EA-side), tick by tick.     |
//+----------------------------------------------------------------------+
//| INPUTS (only two)                                                    |
//|  InpLotSize       = 0.01  lot at the start balance (see LOT)         |
//|  InpMaxDailyDDPct = 0     loss of THIS EA's own trades today, in     |
//|                           % of day-start equity: close + stop        |
//|                           until the next day (0 = off)               |
//+----------------------------------------------------------------------+
//| BUILT IN                                                             |
//|  Unit u: tick burst max(0.12 x ATR14(M1), 1 x spread),               |
//|          M1 setups  max(0.5 x ATR14(M1), 2 x spread).                |
//|  Exit, every tick: 2u stop from the first entry -> LOCK; after       |
//|   +1u a trail 1u behind the best price (never below average +        |
//|   0.3u), closes only in profit; learned profit lock; time exit       |
//|   in profit (M1: 6 min at +1u / 10 min any profit).                  |
//|  Pyramid: trailing active, every 1.5u beyond the last add, max 5.    |
//|  Order pacing 0.5 s; 30 s pause after 'too many requests'.           |
//|  Margin check before every order, lot split at the broker max,       |
//|   filling by symbol, restart-safe state, one chart per symbol,       |
//|   magic made from the symbol name.                                   |
//+----------------------------------------------------------------------+
//| WHAT IT NEVER DOES                                                   |
//|  - No spread filter, no session block (news block: see above).       |
//|  - Never touches other EAs, manual trades or other symbols. On a     |
//|    NETTING account it does not trade while another position is       |
//|    open on the same symbol.                                          |
//+----------------------------------------------------------------------+
//| RISK: 3 trades a minute pay the spread 3 times a minute. Some        |
//| brokers forbid trades held for seconds. Martingale + adding to a     |
//| losing basket make losses bigger too. Backtest with 'Every tick      |
//| based on real ticks'. Demo first. No profit promised.                |
//+----------------------------------------------------------------------+
#property copyright "StackFlip HFT X"
#property version   "3.60"
#property description "Scalper: 3 trades every minute with the trend + 55 scalping strategies chosen by learning, profit-only exits, hedge lock + recovery pool, capped martingale."

#include <Trade/Trade.mqh>

input double InpLotSize       = 0.01;  // Lot size at the start balance (grows with the account; x1.5 per losing basket)
input double InpMaxDailyDDPct = 0.0;   // Max daily drawdown % of day-start equity (0 = off)

//--- built-in settings (not inputs on purpose)
const string EA_TAG = "HFX";
#define TF_ENTRY        PERIOD_M1
#define TF_T1           PERIOD_M5
const int    TICK_BUF        = 4096;  // ticks kept in memory
const long   W_MS            = 5000;  // momentum window
const long   R_MS            = 20000; // range window before the momentum window
const int    MIN_TICKS_W     = 3;
const double UNIT_ATR        = 0.12;  // tick burst: u = 0.12 x ATR(M1) ...
const double UNIT_SPREAD     = 1.0;   // ... at least 1 x spread
const double UNIT_M1_ATR     = 0.5;   // M1 setups: u = 0.5 x ATR(M1) ...
const double UNIT_M1_SPREAD  = 2.0;   // ... at least 2 x spread
const int    M1_BARS         = 200;
const int    LATE_SEC        = 30;    // an M1 bar first seen later than this is not traded
#define NSTRAT     55               // strategies
#define NARMS      220              // strategy x bias (with / against D1-3D-W1) x regime (trend / chop)
#define ARM_STRAT(a) ((a) / 4)
const double L_ALPHA         = 0.06;  // learning speed (about the last 30 paper trades count)
const int    L_MIN_N         = 20;    // paper trades before an arm may trade real money
const double L_LIVE_R        = 0.20;  // score (R) an arm needs to trade real money
#define MAX_SHADOW 260              // shadow (paper) trades kept open at once
const double L_SHRINK_K      = 10.0;  // arm score leans on its strategy average until it has its own trades
const double L_SD_FLOOR      = 0.5;   // minimum spread of results (R) used in the proof test
//--- money protection (built in)
#define STACK_MAX       10           // orders per signal for a well proven strategy
#define STACK_POS_CAP   60           // most positions this EA keeps open
const double RISK_ENTRY_PCT  = 2.0;  // one entry stack may lose at most 2% of equity at its 2u stop
const double RISK_ADD_PCT    = 1.0;  // one stack add may lose at most 1% of equity at the trailing line
const int    REAL_STREAK     = 3;    // real losses in a row -> strategy arm off real money for 60 min
const int    REAL_DRIFT_N    = 10;   // real trades checked: real average below 0 -> off real money 4 h
const double DAY_LOCK_START  = 1.0;  // today's own profit above 1% of day-start equity ...
const double DAY_LOCK_KEEP   = 0.5;  // ... falls to half: close, then 1 order per signal for the day
#define H1_FIRST         17          // strategies 17..19: H1 trend, strength 1..3
//--- v3.60
#define PULSE_STRAT      20          // strategy 20: the minute engine (trend pulse)
#define PULSE_PER_MIN    3           // real orders every M1 bar, with the trend (one per 20 s)
const double RISK_BUDGET_PCT = 3.0;  // open basket risk at the 2u stop above 3% of equity -> smaller lot
const double KELLY_REF       = 0.10; // half Kelly of 0.10 = x1 lot
const double PULL_ATR        = 0.3;  // 60/40 entry: the 40% part on a 0.3 ATR pullback ...
const long   PEND_MS         = 300000; // ... or after 5 min
const double DCA_MIN_U       = 0.5;  // basket more than 0.5u under water: minute orders at the broker minimum lot,
                                     // a learned signal adds 1 order (not a stack)
//--- news (MT5 economic calendar, high impact, USD + the symbol's currencies)
const int    NEWS_BEFORE_MIN = 30;   // no new real entries 30 min before ...
const int    NEWS_AFTER_MIN  = 30;   // ... until 30 min after a high-impact news
const int    NEWS_CLOSE_MIN  = 2;    // open trades are closed 2 min before it
const int    NEWS_REFRESH_SEC = 300;
//--- recovery model (v3.40): profit-only exits, partial booking, hedge lock, recovery pool, capped martingale
const double PB1_U           = 1.0;  // partial booking: 30% of the basket at +1u ...
const double PB2_U           = 2.0;  // ... and 30% more at +2u (same share of every position)
const double PB_FRAC         = 0.30;
#define LOCK_MARGIN_PCT  50.0        // a lock only while margin (and broker volume limit) stays under 50% used
#define MAX_LOCKS        5           // locked (hedged) losses kept at most; more -> plain stop
#define MAX_PARK         200         // parked (locked) position tickets
const double MG_MULT         = 1.5;  // martingale: next entry lot x1.5 after a loss ...
#define MG_MAX_STEP      4           // ... at most 4 steps (x5.06), back to x1 when recovered
const double SWING_BUF_U     = 0.2;  // smart trail: 0.2u behind the last 3 M1 swing low/high
const double SWING_MAX_U     = 3.0;  // ... never looser than 3u behind the best price
const int    L_ARM_MIN_N     = 10;    // paper trades of the arm itself before it may go LIVE
const double L_MFE_INIT      = 2.5;   // starting guess of the usual run (u)
const double LOCK_MFE        = 0.8;   // profit lock at 80% of the usual run
const double LOCK_MIN_U      = 2.0;
const double LOCK_TRAIL_U    = 0.5;
const double ENTRY_VEL_U     = 0.6;
const double STOP_U          = 2.0;
const double TRAIL_START_U   = 1.0;
const double TRAIL_U         = 1.0;
const double BE_LOCK_U       = 0.3;
const double TIME_PROFIT_MIN_U = 1.0; // time exit in profit only from +1u
const int    TIME_PROFIT_S   = 90;    // tick burst
const int    TIME_MAX_S      = 180;
const int    M1_TIME_PROFIT_S = 360;  // M1 setups
const int    M1_TIME_MAX_S   = 600;
const double ADD_STEP_U      = 1.5;
const int    MAX_ADDS        = 5;
const long   REENTRY_MS      = 1000;
const long   LOSS_PAUSE_MS   = 15000;
const long   ORDER_GAP_MS    = 500;
const long   BUSY_PAUSE_MS   = 30000;
const double GUARD_ADD       = 50.0;
const int    BASE_DEV        = 30;
const int    CLOSE_RETRY_SEC = 2;

CTrade g_Trade;
ulong  g_Magic = 0;

int hE21H = INVALID_HANDLE;
int hATR1 = INVALID_HANDLE, hE21D = INVALID_HANDLE, hE21W = INVALID_HANDLE, hE20 = INVALID_HANDLE, hRSI2 = INVALID_HANDLE;

//--- basket state (saved in terminal global variables: restart-safe)
int      g_Dir      = 0;
double   g_Line     = 0.0;
double   g_Best     = 0.0;
int      g_Phase    = 1;      // 1 = fresh, 2 = trailing, 3 = learned profit lock
int      g_Arm      = 0;      // strategy x trend arm of the open basket
int      g_Adds     = 0;
double   g_LastAdd  = 0.0;
double   g_EntryPx  = 0.0;
double   g_EntryA   = 0.0;    // unit u at the first entry
long     g_EntryMs  = 0;
bool     g_HaveState = false;

//--- tick memory
long     g_TkMs[];
double   g_TkMid[];
int      g_TkHead  = 0;
int      g_TkCount = 0;

//--- run-time
int      g_Bias        = 0;     // D1 / 3D / W1 EMA21 vote: +1 / -1 / 0
int      g_BiasVotes   = 0;
int      g_Regime      = 0;     // 1 = trend, 0 = chop (M5 ADX + Choppiness)
double   g_Adx5        = 0.0;
double   g_Chop5       = 0.0;
long     g_GmtOff      = 0;     // server time - GMT (s)
int      g_H1Dir       = 0;     // H1 trend: +1 / -1 / 0
int      g_H1Str       = 0;     // H1 trend strength 1..3
double   g_AdxH1       = 0.0;
//--- money protection state
double   g_RN[NARMS], g_RS[NARMS];        // real trades and their sum of R, per arm
int      g_RK[NARMS];                     // real losses in a row
datetime g_RBench[NARMS];                 // arm off real money until
double   g_DayPeak     = 0.0;
bool     g_DayGuard    = false;
datetime g_DPKey       = 0;
datetime g_LastStackBar = 0;
int      g_LastStackN  = 0;
//--- news
datetime g_nwT[];                        // high-impact news times (server) and names
string   g_nwN[];
int      g_nwCnt   = 0;
datetime g_nwNext  = 0;
int      g_nwState = 0;                  // 0 loading, 1 ok, -1 calendar not available, -2 tester
string   g_nwCur[];
ulong    g_evId[];                       // event importance cache
int      g_evImp[];
string   g_evNm[];
datetime g_nwClosedFor = 0;              // news time the basket was already closed for
bool     g_SendFail    = false;   // last SendLot had a failed part
//--- recovery model state
ulong    g_PkTk[MAX_PARK];               // parked (locked) positions
int      g_PkGrp[MAX_PARK];              // lock group
int      g_PkSide[MAX_PARK];             // 0 = the losing basket, 1 = its hedge
datetime g_PkMiss[MAX_PARK];             // first time a parked ticket was not found
int      g_PkN         = 0;
int      g_PkPrevN     = 0;
double   g_Pool        = 0.0;            // recovery pool: new profit set aside to close old locked loss
int      g_MgStep      = 0;              // martingale step 0..4
double   g_BLot        = 0.0;            // lot of the open basket (martingale)
int      g_PB          = 0;              // partial bookings done on the open basket (0..2)
double   g_Booked      = 0.0;            // money booked by partial closes of the open basket
double   g_BookedLots  = 0.0;
double   g_SwLo        = 0.0, g_SwHi = 0.0;   // last 3 closed M1 bars low / high
datetime g_SwBar       = 0;
long     g_UnwindMs    = 0;
long     g_LocksDone   = 0;
string   g_LastRecov   = "-";
datetime g_EvPrint     = 0;
int      g_Sig         = 0;     // chosen signal this tick (+1 / -1)
int      g_SigArm      = -1;
int      g_M1Sig[NSTRAT];       // M1 signals of the current bar, per strategy
datetime g_M1Bar       = 0;
long     g_LossArmMs[NARMS];
double   g_LN[NARMS], g_LR[NARMS], g_LM[NARMS], g_LS[NARMS], g_LQ[NARMS];   // n, recent EMA, MFE, sum R, sum R^2
//--- strategy level stats (paper)
double   g_SN[NSTRAT], g_SR[NSTRAT], g_SW[NSTRAT], g_SSum[NSTRAT], g_SPeak[NSTRAT], g_SMaxDD[NSTRAT];
datetime g_LastReport  = 0;
//--- key levels (HTF OHLC) and session ranges
double   g_Lvl[40];
int      g_LvlN        = 0;
datetime g_LvlDay      = 0;

string   g_LastPick    = "-";
long     g_SeenTick    = 0;     // signals seen this run (diagnostics)
long     g_SeenM1      = 0;
//--- shadow (paper) trades: every signal of every arm is traded on paper with the real exit rules
bool     g_VOn[MAX_SHADOW];
int      g_VArm[MAX_SHADOW], g_VDir[MAX_SHADOW], g_VPhase[MAX_SHADOW];
double   g_VEntry[MAX_SHADOW], g_VU[MAX_SHADOW], g_VBest[MAX_SHADOW], g_VLine[MAX_SHADOW];
long     g_VMs[MAX_SHADOW];
datetime g_VBar[NARMS];          // M1 arms: one paper trade per arm and bar
long     g_ShadowDone  = 0;
long     g_Wins        = 0;     // closed baskets this run
long     g_Losses      = 0;
long     g_LastCloseMs = 0;
long     g_LastOrderMs = 0;
long     g_BusyUntil   = 0;
bool     g_Closing     = false;
string   g_Status      = "START";
string   g_LastClose   = "-";
bool     g_Netting     = false;
bool     g_HasSessions = true;
bool     g_LotWarned   = false;
uint     g_LastPanel   = 0;
double   g_Token       = 0.0;
long     g_Trades      = 0;
double   g_DayPnL      = 0.0;
int      g_DayKey      = 0;
ulong    g_CloseTk[];
datetime g_CloseAt[];
//--- v3.60: trend for the minute engine, minute order count, lot factors, 60/40 entry
int      g_TrendT      = 0;     // +1 / -1
int      g_TrendCandN  = 0;
int      g_TrendVotes  = 0;
int      g_M5Dir       = 0;
long     g_TrendFlips  = 0;
datetime g_TrendBar    = 0;
datetime g_MinBar      = 0;
int      g_MinOrders   = 0;
double   g_VolF        = 1.0;
double   g_ThrF        = 1.0;
datetime g_VolBar      = 0;
int      g_PendN       = 0;
int      g_PendDir     = 0;
double   g_PendLot     = 0.0;
double   g_PendPx      = 0.0;
long     g_PendUntil   = 0;
string   g_PendTag     = "";
datetime g_SigAddBar[NSTRAT];

//+------------------------------------------------------------------+
//| Small helpers                                                    |
//+------------------------------------------------------------------+
ulong MakeMagic()
{
   uint h = 7919;
   int n = StringLen(_Symbol);
   for(int i = 0; i < n; i++)
      h = h * 33 + (uint)StringGetCharacter(_Symbol, i);
   return (ulong)(710000 + (h % 89999));
}

string GVKey(string k) { return EA_TAG + "_" + IntegerToString((long)g_Magic) + "_" + k; }

double BufVal(int handle, int shift)
{
   if(handle == INVALID_HANDLE) return 0.0;
   double b[];
   ArraySetAsSeries(b, true);
   if(CopyBuffer(handle, 0, shift, 1, b) != 1) return 0.0;
   if(!MathIsValidNumber(b[0])) return 0.0;
   return b[0];
}

// time of the last quote in milliseconds (server clock, also right in the tester)
long NowMs()
{
   long ms = SymbolInfoInteger(_Symbol, SYMBOL_TIME_MSC);
   long tc = (long)TimeCurrent() * 1000;
   return (ms > tc) ? ms : tc;
}

int Sgn(double v) { return (v > 0.0) ? 1 : ((v < 0.0) ? -1 : 0); }

double SpreadPrice()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask > 0.0 && bid > 0.0 && ask >= bid) return ask - bid;
   return (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
}

ulong DevPoints()
{
   long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   return (ulong)MathMax((long)BASE_DEV, 2 * MathMax((long)0, spr));
}

bool IsOpenAllowed()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TESTER) && !TerminalInfoInteger(TERMINAL_CONNECTED)) return false;
   long m = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if(m == SYMBOL_TRADE_MODE_DISABLED || m == SYMBOL_TRADE_MODE_CLOSEONLY) return false;
   return true;
}

bool IsCloseAllowed()
{
   if(!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) || !MQLInfoInteger(MQL_TRADE_ALLOWED)) return false;
   if(!MQLInfoInteger(MQL_TESTER) && !TerminalInfoInteger(TERMINAL_CONNECTED)) return false;
   if(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED) return false;
   return true;
}

bool BrokerListsSessions()
{
   datetime f = 0, e = 0;
   for(int d = 0; d < 7; d++)
      if(SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)d, 0, f, e)) return true;
   return false;
}

bool InTradeSession()
{
   if(!g_HasSessions) return true;
   MqlDateTime t;
   datetime srv = TimeTradeServer();
   if(srv <= 0) srv = TimeCurrent();
   TimeToStruct(srv, t);
   long now = (long)t.hour * 3600 + (long)t.min * 60 + (long)t.sec;
   datetime from = 0, to = 0;
   for(uint i = 0; i < 10; i++)
   {
      if(!SymbolInfoSessionTrade(_Symbol, (ENUM_DAY_OF_WEEK)t.day_of_week, i, from, to)) break;
      if(from == to) continue;
      long f = (long)from % 86400;
      long e = (long)to;
      if(e > 86400) e = 86400;
      if(e <= f) e += 86400;
      if(now >= f && now < e) return true;
      if(now + 86400 >= f && now + 86400 < e) return true;
   }
   return false;
}

int g_FillOverride = -1;   // set after a "filling not allowed" reply: 0 FOK, 1 IOC, 2 RETURN
int g_FillCur      = 0;    // filling type in use: 0 FOK, 1 IOC, 2 RETURN

// after TRADE_RETCODE_INVALID_FILL: try the next filling type on the next order
void RotateFilling()
{
   g_FillOverride = (g_FillCur + 1) % 3;
   static int s_said = 0;
   if(s_said++ < 6) Print("Broker refused the filling type, trying ", g_FillOverride == 0 ? "FOK" : (g_FillOverride == 1 ? "IOC" : "RETURN"), " next");
}

void ConfigureTradeFilling()
{
   if(g_FillOverride >= 0)
   {
      g_FillCur = g_FillOverride;
      g_Trade.SetTypeFilling(g_FillCur == 0 ? ORDER_FILLING_FOK : (g_FillCur == 1 ? ORDER_FILLING_IOC : ORDER_FILLING_RETURN));
      return;
   }
   long fl = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fl & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)      { g_FillCur = 0; g_Trade.SetTypeFilling(ORDER_FILLING_FOK); }
   else if((fl & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC) { g_FillCur = 1; g_Trade.SetTypeFilling(ORDER_FILLING_IOC); }
   else                                                     { g_FillCur = 2; g_Trade.SetTypeFilling(ORDER_FILLING_RETURN); }
}

// one order volume: user lot on the broker step, at least the broker minimum
double LotStep()
{
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   return (st > 0.0) ? st : 0.01;
}

int LotDigits()
{
   double st = LotStep();
   if(st >= 1.0) return 0;
   if(st >= 0.1) return 1;
   if(st >= 0.01) return 2;
   return 3;
}

// lot rounded DOWN to the broker step, never below the broker minimum
double NormLot(double x)
{
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double st = LotStep();
   double lot = MathFloor(x / st + 1e-9) * st;
   if(lot < mn) lot = mn;
   return NormalizeDouble(lot, LotDigits());
}

// compounding: x1 lot = InpLotSize x (account now / account at the start); the lower of balance and
// equity counts, so locked losses and drawdowns shrink the lot. Start balance in GV "CB"
double g_CompBase = 0.0;

void CompInit()
{
   string k = GVKey("CB");
   double b = GlobalVariableCheck(k) ? GlobalVariableGet(k) : 0.0;
   if(!MathIsValidNumber(b) || b <= 0.0)
   {
      b = AccountInfoDouble(ACCOUNT_BALANCE);
      if(b > 0.0) GlobalVariableSet(k, b);
   }
   g_CompBase = b;
}

double CompFactor()
{
   double bal = AccountInfoDouble(ACCOUNT_BALANCE), eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double cur = MathMin(bal, eq);
   if(g_CompBase <= 0.0 || cur <= 0.0 || !MathIsValidNumber(cur)) return 1.0;
   return MathMin(100.0, cur / g_CompBase);
}

double RawLot()
{
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double st = LotStep();
   double lot = MathFloor(InpLotSize / st + 1e-9) * st;
   if(lot < mn)
   {
      if(!g_LotWarned)
      {
         Print("Lot ", DoubleToString(InpLotSize, 3), " is below the broker minimum; using ", DoubleToString(mn, 3));
         g_LotWarned = true;
      }
      lot = mn;
   }
   return NormalizeDouble(lot, LotDigits());
}

// the x1 lot right now: the input lot, compounded with the account (broker minimum at least)
double BaseLot() { return NormLot(RawLot() * CompFactor()); }


// unit u: a slice of the M1 ATR, never smaller than 1.5x the live spread
double UnitU()
{
   double a = BufVal(hATR1, 1) * UNIT_ATR;
   double floorU = UNIT_SPREAD * SpreadPrice();
   if(a < floorU) a = floorU;
   return a;
}

//+------------------------------------------------------------------+
//| One chart per symbol: a second chart of the same symbol stands by |
//+------------------------------------------------------------------+
bool IsOwner()
{
   if(MQLInfoInteger(MQL_TESTER)) return true;
   string ko = GVKey("owner"), kh = GVKey("hb");
   datetime now = TimeLocal();
   if(GlobalVariableCheck(ko) && GlobalVariableGet(ko) != g_Token &&
      GlobalVariableCheck(kh) && now - (datetime)(long)GlobalVariableGet(kh) < 30)
      return false;
   GlobalVariableSet(ko, g_Token);
   GlobalVariableSet(kh, (double)now);
   return true;
}

//+------------------------------------------------------------------+
//| Own positions                                                    |
//+------------------------------------------------------------------+
bool IsMine()
{
   return PositionGetString(POSITION_SYMBOL) == _Symbol &&
          (ulong)PositionGetInteger(POSITION_MAGIC) == g_Magic;
}

//+------------------------------------------------------------------+
//| Parked (hedge-locked) positions: outside the trading basket      |
//+------------------------------------------------------------------+
bool IsParked(ulong tk)
{
   for(int i = 0; i < g_PkN; i++) if(g_PkTk[i] == tk) return true;
   return false;
}

void SavePark()
{
   GlobalVariableSet(GVKey("PKn"), g_PkN);
   for(int i = 0; i < g_PkN; i++)
   {
      string k = IntegerToString(i);
      GlobalVariableSet(GVKey("PKt" + k), (double)g_PkTk[i]);
      GlobalVariableSet(GVKey("PKg" + k), g_PkGrp[i]);
      GlobalVariableSet(GVKey("PKs" + k), g_PkSide[i]);
   }
   GlobalVariablesFlush();
}

void SavePool()
{
   GlobalVariableSet(GVKey("RP"), g_Pool);
   GlobalVariableSet(GVKey("MG"), g_MgStep);
}

void LoadPark()
{
   g_PkN = 0;
   int n = (int)(GlobalVariableCheck(GVKey("PKn")) ? GlobalVariableGet(GVKey("PKn")) : 0.0);
   if(n < 0) n = 0;
   if(n > MAX_PARK) n = MAX_PARK;
   for(int i = 0; i < n; i++)
   {
      string k = IntegerToString(i);
      if(!GlobalVariableCheck(GVKey("PKt" + k))) continue;
      g_PkTk[g_PkN]   = (ulong)GlobalVariableGet(GVKey("PKt" + k));
      g_PkGrp[g_PkN]  = (int)GlobalVariableGet(GVKey("PKg" + k));
      g_PkSide[g_PkN] = (GlobalVariableCheck(GVKey("PKs" + k)) && GlobalVariableGet(GVKey("PKs" + k)) > 0.5) ? 1 : 0;
      g_PkMiss[g_PkN] = 0;
      if(g_PkTk[g_PkN] > 0) g_PkN++;
   }
   g_PkPrevN = g_PkN;
   g_Pool   = GlobalVariableCheck(GVKey("RP")) ? GlobalVariableGet(GVKey("RP")) : 0.0;
   g_MgStep = (int)(GlobalVariableCheck(GVKey("MG")) ? GlobalVariableGet(GVKey("MG")) : 0.0);
   if(!MathIsValidNumber(g_Pool) || g_Pool < 0.0) g_Pool = 0.0;
   if(g_MgStep < 0) g_MgStep = 0;
   if(g_MgStep > MG_MAX_STEP) g_MgStep = MG_MAX_STEP;
}

void AddPark(ulong tk, int grp, int side)
{
   if(tk == 0 || IsParked(tk) || g_PkN >= MAX_PARK) return;
   g_PkTk[g_PkN] = tk; g_PkGrp[g_PkN] = grp; g_PkSide[g_PkN] = side; g_PkMiss[g_PkN] = 0;
   g_PkN++;
}

void RemoveParkAt(int i)
{
   if(i < 0 || i >= g_PkN) return;
   for(int j = i; j < g_PkN - 1; j++)
   { g_PkTk[j] = g_PkTk[j + 1]; g_PkGrp[j] = g_PkGrp[j + 1]; g_PkSide[j] = g_PkSide[j + 1]; g_PkMiss[j] = g_PkMiss[j + 1]; }
   g_PkN--;
}

int MaxGroup()
{
   int g = 0;
   for(int i = 0; i < g_PkN; i++) if(g_PkGrp[i] > g) g = g_PkGrp[i];
   return g;
}

int GroupCount()
{
   int n = 0;
   for(int i = 0; i < g_PkN; i++)
   {
      bool seen = false;
      for(int j = 0; j < i; j++) if(g_PkGrp[j] == g_PkGrp[i]) { seen = true; break; }
      if(!seen) n++;
   }
   return n;
}

// true when the history has a closing deal for this position
bool PosClosedInHistory(ulong tk)
{
   if(!HistorySelectByPosition((long)tk)) return false;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
   {
      ulong dk = HistoryDealGetTicket(i);
      if(dk == 0) continue;
      long e = HistoryDealGetInteger(dk, DEAL_ENTRY);
      if(e == DEAL_ENTRY_OUT || e == DEAL_ENTRY_OUT_BY) return true;
   }
   return false;
}

// drops tickets that are closed (by us at once; otherwise when the history confirms it, or after 10 min
// while connected), adopts LOCK positions after a restart; every tick
void PrunePark()
{
   bool changed = false;
   datetime now = TimeCurrent();
   for(int i = g_PkN - 1; i >= 0; i--)
   {
      if(PositionSelectByTicket(g_PkTk[i]) && PositionGetString(POSITION_SYMBOL) == _Symbol &&
         (ulong)PositionGetInteger(POSITION_MAGIC) == g_Magic)
      { g_PkMiss[i] = 0; continue; }
      if(g_PkMiss[i] == 0) { g_PkMiss[i] = now; continue; }
      long gone = (long)(now - g_PkMiss[i]);
      bool drop = (g_PkMiss[i] == 1) ||                                    // closed by this EA
                  (gone >= 10 && PosClosedInHistory(g_PkTk[i])) ||
                  (gone >= 600 && TerminalInfoInteger(TERMINAL_CONNECTED) != 0);
      if(drop) { RemoveParkAt(i); changed = true; }
   }
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != g_Magic) continue;
      if(IsParked(tk)) continue;
      if(StringFind(PositionGetString(POSITION_COMMENT), EA_TAG + " LOCK") != 0) continue;
      int g = MaxGroup();
      if(g <= 0) g = 1;
      AddPark(tk, g, 1);
      changed = true;
   }
   if(changed) SavePark();
   if(g_PkN == 0 && g_PkPrevN > 0)
   {
      g_Pool = 0.0;
      g_MgStep = 0;                       // every locked loss is paid back: martingale back to x1
      SavePool();
      Print("Recovery: all locked losses closed -> pool cleared, martingale back to x1");
      g_LastRecov = "all locks cleared";
   }
   g_PkPrevN = g_PkN;
}

void GetParked(int &count, double &lots, double &pnl)
{
   count = 0; lots = 0.0; pnl = 0.0;
   for(int i = 0; i < g_PkN; i++)
   {
      if(!PositionSelectByTicket(g_PkTk[i])) continue;
      count++;
      lots += PositionGetDouble(POSITION_VOLUME);
      pnl  += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
}

void GetBasket(int &count, int &dir, double &lots, double &pnl, double &avg,
               double &firstPx, double &lastPx, bool &mixed)
{
   count = 0; dir = 0; lots = 0.0; pnl = 0.0; avg = 0.0; firstPx = 0.0; lastPx = 0.0; mixed = false;
   double pv = 0.0;
   long firstT = 0, lastT = 0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(!IsMine() || IsParked(tk)) continue;
      int d = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      if(dir != 0 && d != dir) mixed = true;
      dir = d;
      double v  = PositionGetDouble(POSITION_VOLUME);
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      long   tm = PositionGetInteger(POSITION_TIME_MSC);
      count++;
      lots += v;
      pv   += v * op;
      pnl  += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(firstT == 0 || tm < firstT) { firstT = tm; firstPx = op; }
      if(lastT == 0 || tm >= lastT)  { lastT = tm;  lastPx  = op; }
   }
   if(lots > 0.0) avg = pv / lots;
}

int CountMine()
{
   int n = 0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(IsMine()) n++;
   }
   return n;
}

// another EA / manual position on this symbol (matters on netting accounts only)
bool ForeignOnSymbol()
{
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != g_Magic) return true;
   }
   return false;
}

bool HasInFlightOrders()
{
   int total = OrdersTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || !OrderSelect(tk)) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != g_Magic) continue;
      return true;
   }
   return false;
}


//+------------------------------------------------------------------+
//| State save / load                                                |
//+------------------------------------------------------------------+
double GVGetS(string k, double def) { return GlobalVariableCheck(GVKey(k)) ? GlobalVariableGet(GVKey(k)) : def; }

void SaveState()
{
   GlobalVariableSet(GVKey("dir"),   g_Dir);
   GlobalVariableSet(GVKey("line"),  g_Line);
   GlobalVariableSet(GVKey("best"),  g_Best);
   GlobalVariableSet(GVKey("phase"), g_Phase);
   GlobalVariableSet(GVKey("adds"),  g_Adds);
   GlobalVariableSet(GVKey("last"),  g_LastAdd);
   GlobalVariableSet(GVKey("entry"), g_EntryPx);
   GlobalVariableSet(GVKey("u"),     g_EntryA);
   GlobalVariableSet(GVKey("ems"),   (double)g_EntryMs);
   GlobalVariableSet(GVKey("arm"),   g_Arm);
   GlobalVariableSet(GVKey("blot"),  g_BLot);
   GlobalVariableSet(GVKey("pb"),    g_PB);
   GlobalVariableSet(GVKey("bk"),    g_Booked);
   GlobalVariableSet(GVKey("bkl"),   g_BookedLots);
   g_HaveState = true;
}

void ClearState()
{
   string k[] = {"dir", "line", "best", "phase", "adds", "last", "entry", "u", "ems", "arm", "blot", "pb", "bk", "bkl"};
   for(int i = 0; i < ArraySize(k); i++) GlobalVariableDel(GVKey(k[i]));
   g_Dir = 0; g_Line = 0.0; g_Best = 0.0; g_Phase = 1; g_Adds = 0;
   g_LastAdd = 0.0; g_EntryPx = 0.0; g_EntryA = 0.0; g_EntryMs = 0; g_Arm = 0;
   g_BLot = 0.0; g_PB = 0; g_Booked = 0.0; g_BookedLots = 0.0;
   g_PendN = 0;
   g_HaveState = false;
}

void LoadState(int count, int dir, double firstPx, double lastPx)
{
   if(count <= 0) { ClearState(); return; }
   bool ok = GlobalVariableCheck(GVKey("dir")) && GlobalVariableCheck(GVKey("entry")) &&
             (int)GlobalVariableGet(GVKey("dir")) == dir;
   if(ok)
   {
      g_Dir     = dir;
      g_Line    = GlobalVariableGet(GVKey("line"));
      g_Best    = GlobalVariableGet(GVKey("best"));
      g_Phase   = (int)GlobalVariableGet(GVKey("phase"));
      g_Adds    = (int)GlobalVariableGet(GVKey("adds"));
      g_LastAdd = GlobalVariableGet(GVKey("last"));
      g_EntryPx = GlobalVariableGet(GVKey("entry"));
      g_EntryA  = GlobalVariableGet(GVKey("u"));
      g_EntryMs = (long)GlobalVariableGet(GVKey("ems"));
      g_Arm     = GlobalVariableCheck(GVKey("arm")) ? (int)GlobalVariableGet(GVKey("arm")) : 0;
      if(g_Arm < 0 || g_Arm >= NARMS) g_Arm = 0;
      if(g_Phase < 1 || g_Phase > 3) g_Phase = 1;
      if(g_Adds < 0) g_Adds = 0;
      if(g_EntryPx <= 0.0) g_EntryPx = firstPx;
      if(g_LastAdd <= 0.0) g_LastAdd = lastPx;
      if(g_Best <= 0.0) g_Best = g_EntryPx;
      if(g_EntryA <= 0.0) g_EntryA = UnitU();
      if(g_EntryMs <= 0) g_EntryMs = NowMs();
      g_BLot       = GVGetS("blot", 0.0);
      g_PB         = (int)GVGetS("pb", 0.0);
      g_Booked     = GVGetS("bk", 0.0);
      g_BookedLots = GVGetS("bkl", 0.0);
      if(g_BLot <= 0.0) g_BLot = BaseLot();
      if(g_PB < 0 || g_PB > 2) g_PB = 0;
      g_HaveState = true;
      return;
   }
   g_Dir     = dir;
   g_Line    = 0.0;
   g_Phase   = 1;
   g_Adds    = g_Netting ? 0 : MathMax(0, count - 1);
   g_EntryPx = firstPx;
   g_LastAdd = lastPx;
   g_Best    = firstPx;
   g_EntryA  = UnitU();
   g_EntryMs = NowMs();
   g_Arm     = 0;
   g_BLot    = BaseLot();
   g_PB = 0; g_Booked = 0.0; g_BookedLots = 0.0;
   SaveState();
   Print("Basket state rebuilt from ", count, " open position(s).");
}

//+------------------------------------------------------------------+
//| Daily drawdown: ONLY this chart's own trades (magic + symbol)    |
//|  loss today = closed P/L of own deals today + own floating P/L,  |
//|  in % of the account equity at the day start                     |
//+------------------------------------------------------------------+
int DayNumber()
{
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   return t.year * 10000 + t.mon * 100 + t.day;
}

string DDKey(string k) { return GVKey("DD" + k); }

double   g_OwnClosed   = 0.0;
datetime g_OwnClosedAt = 0;

double DayStartEquity()
{
   int day = DayNumber();
   string kd = DDKey("day"), ke = DDKey("eq");
   if(!GlobalVariableCheck(kd) || (int)GlobalVariableGet(kd) != day || !GlobalVariableCheck(ke))
   {
      GlobalVariableSet(ke, AccountInfoDouble(ACCOUNT_EQUITY));
      GlobalVariableSet(kd, day);
      g_OwnClosedAt = 0;
   }
   return GlobalVariableGet(ke);
}

// closed P/L of this EA's own deals since the server day started (re-read at most every 2 s)
double OwnClosedToday()
{
   datetime now = TimeCurrent();
   if(g_OwnClosedAt != 0 && now - g_OwnClosedAt < 2) return g_OwnClosed;
   datetime from = now - (now % 86400);
   double sum = 0.0;
   if(HistorySelect(from, now + 60))
   {
      int n = HistoryDealsTotal();
      for(int i = 0; i < n; i++)
      {
         ulong dk = HistoryDealGetTicket(i);
         if(dk == 0) continue;
         if((ulong)HistoryDealGetInteger(dk, DEAL_MAGIC) != g_Magic) continue;
         if(HistoryDealGetString(dk, DEAL_SYMBOL) != _Symbol) continue;
         sum += HistoryDealGetDouble(dk, DEAL_PROFIT) + HistoryDealGetDouble(dk, DEAL_SWAP) +
                HistoryDealGetDouble(dk, DEAL_COMMISSION);
      }
      g_OwnClosed = sum;
      g_OwnClosedAt = now;
   }
   return g_OwnClosed;
}

double OwnFloating()
{
   int count, d; double lots, pnl, avg, fp, lp; bool mx;
   GetBasket(count, d, lots, pnl, avg, fp, lp, mx);
   int pc; double pl, pp;
   GetParked(pc, pl, pp);
   return pnl + pp;
}

double DDUsedPct()
{
   double start = DayStartEquity();
   if(start <= 0.0) return 0.0;
   double own = OwnClosedToday() + OwnFloating();
   return MathMax(0.0, -own / start * 100.0);
}

//+------------------------------------------------------------------+
//| News filter (MT5 economic calendar, high impact)                 |
//+------------------------------------------------------------------+
void NewsCurrencies()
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

// importance of a calendar event (cached); -1 when unknown
int EventImp(ulong id, string &nm)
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

// reloads the high-impact news of the next 24 hours (every 5 min)
void NewsRefresh()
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
         nn[cnt] = g_nwCur[c] + " " + StringSubstr(nm, 0, 30);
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

// 1 = high-impact news due within NEWS_BEFORE_MIN, 2 = came out less than NEWS_AFTER_MIN ago, 0 = none.
// at = time of that news
int NewsPhase(string &what, datetime &at)
{
   what = "";
   at = 0;
   if(g_nwState != 1) return 0;
   datetime now = TimeTradeServer();
   for(int i = 0; i < g_nwCnt; i++)
   {
      if(now >= g_nwT[i] - NEWS_BEFORE_MIN * 60 && now < g_nwT[i])
      { what = g_nwN[i] + " " + TimeToString(g_nwT[i], TIME_MINUTES); at = g_nwT[i]; return 1; }
   }
   for(int i = 0; i < g_nwCnt; i++)
   {
      if(now >= g_nwT[i] && now < g_nwT[i] + NEWS_AFTER_MIN * 60)
      { what = g_nwN[i] + " " + TimeToString(g_nwT[i], TIME_MINUTES); at = g_nwT[i]; return 2; }
   }
   return 0;
}

bool NewsBlocked()
{
   string w; datetime at;
   return NewsPhase(w, at) > 0;
}

string NewsLine()
{
   if(g_nwState == -2) return "News  off in the Strategy Tester";
   if(g_nwState == 0)  return "News  loading calendar ...";
   if(g_nwState == -1) return "News  calendar not available";
   string w = ""; datetime at = 0;
   int ph = NewsPhase(w, at);
   if(ph == 1) return "News  PAUSE before " + w;
   if(ph == 2) return "News  PAUSE after " + w;
   datetime now = TimeTradeServer(), best = 0;
   string   bn  = "";
   for(int i = 0; i < g_nwCnt; i++)
      if(g_nwT[i] > now && (best == 0 || g_nwT[i] < best)) { best = g_nwT[i]; bn = g_nwN[i]; }
   if(best == 0) return "News  none high-impact in 24h";
   int mins = (int)((best - now) / 60);
   return StringFormat("News  next %s %s (%dh%02dm)", StringSubstr(bn, 0, 22), TimeToString(best, TIME_MINUTES), mins / 60, mins % 60);
}

bool DDLocked()
{
   if(InpMaxDailyDDPct <= 0.0) return false;
   string kl = DDKey("lock");
   int day = DayNumber();
   if(GlobalVariableCheck(kl) && (int)GlobalVariableGet(kl) == day) return true;
   double used = DDUsedPct();
   if(used >= InpMaxDailyDDPct)
   {
      GlobalVariableSet(kl, day);
      Print(StringFormat("MAX DAILY DD hit: own trades lost %.1f%% of day-start equity %.2f. No new trades until the next day.",
                         used, DayStartEquity()));
      return true;
   }
   return false;
}

// stop-out guard level in % (broker stop-out + GUARD_ADD)
double GuardLevel()
{
   double so = AccountInfoDouble(ACCOUNT_MARGIN_SO_SO);
   if(AccountInfoInteger(ACCOUNT_MARGIN_SO_MODE) == ACCOUNT_STOPOUT_MODE_MONEY)
   {
      double mg = AccountInfoDouble(ACCOUNT_MARGIN);
      so = (mg > 0.0) ? so / mg * 100.0 : 0.0;
   }
   if(so <= 0.0) so = 50.0;
   return so + GUARD_ADD;
}



//+------------------------------------------------------------------+
//| Tick memory + tick signal                                        |
//+------------------------------------------------------------------+
void PushTick(long ms, double mid)
{
   if(g_TkCount > 0)
   {
      int last = (g_TkHead - 1 + TICK_BUF) % TICK_BUF;
      if(g_TkMs[last] == ms && g_TkMid[last] == mid) return;      // same quote again
      if(ms < g_TkMs[last]) ms = g_TkMs[last];                     // never go back in time
   }
   g_TkMs[g_TkHead]  = ms;
   g_TkMid[g_TkHead] = mid;
   g_TkHead = (g_TkHead + 1) % TICK_BUF;
   if(g_TkCount < TICK_BUF) g_TkCount++;
}

// +1 / -1 on a micro breakout with momentum in the trend direction, 0 otherwise
int TickSignal(double u, long now, double mid)
{
   if(g_TkCount < 10 || u <= 0.0) return 0;
   int oldest = (g_TkHead - g_TkCount + TICK_BUF) % TICK_BUF;
   if(now - g_TkMs[oldest] < R_MS + W_MS) return 0;               // not enough history yet
   double midW = mid, rHi = -DBL_MAX, rLo = DBL_MAX;
   int ticksW = 0;
   bool haveR = false;
   for(int k = 1; k <= g_TkCount; k++)
   {
      int i = (g_TkHead - k + TICK_BUF) % TICK_BUF;
      long age = now - g_TkMs[i];
      if(age <= W_MS) { midW = g_TkMid[i]; ticksW++; continue; }
      if(age > W_MS + R_MS) break;
      haveR = true;
      if(g_TkMid[i] > rHi) rHi = g_TkMid[i];
      if(g_TkMid[i] < rLo) rLo = g_TkMid[i];
   }
   if(!haveR || ticksW < MIN_TICKS_W) return 0;
   double vel = mid - midW;
   if(vel >= ENTRY_VEL_U * u && mid > rHi)   return 1;
   if(-vel >= ENTRY_VEL_U * u && mid < rLo)  return -1;
   return 0;
}

// unit for the M1 setups
double UnitM1()
{
   double a = BufVal(hATR1, 1) * UNIT_M1_ATR;
   double floorU = UNIT_M1_SPREAD * SpreadPrice();
   if(a < floorU) a = floorU;
   return a;
}

bool BBAt(const MqlRates &r[], int j, double &mid, double &up, double &dn)
{
   if(j + 20 > ArraySize(r)) return false;
   double s = 0.0;
   for(int k = j; k < j + 20; k++) s += r[k].close;
   mid = s / 20.0;
   double v = 0.0;
   for(int k = j; k < j + 20; k++) v += (r[k].close - mid) * (r[k].close - mid);
   double sd = MathSqrt(v / 20.0);
   up = mid + 2.0 * sd;
   dn = mid - 2.0 * sd;
   return true;
}

//+------------------------------------------------------------------+
//| Playbook scalps (closed M1 bar = index 1, both sides, no filter) |
//+------------------------------------------------------------------+
datetime UtcOf(datetime serverTime) { return (datetime)((long)serverTime - g_GmtOff); }

void AddLevel(double v)
{
   if(v <= 0.0 || g_LvlN >= 40) return;
   for(int i = 0; i < g_LvlN; i++) if(MathAbs(g_Lvl[i] - v) < _Point) return;
   g_Lvl[g_LvlN++] = v;
}

// previous D / 3D / W / M / 3M / 6M / 12M high, low, open, close (once per day)
void UpdateLevels()
{
   datetime d0 = iTime(_Symbol, PERIOD_D1, 0);
   if(d0 == 0 || d0 == g_LvlDay) return;
   MqlRates d[], w[], mn[];
   ArraySetAsSeries(d, true);
   ArraySetAsSeries(w, true);
   ArraySetAsSeries(mn, true);
   if(CopyRates(_Symbol, PERIOD_D1, 0, 5, d) < 5) return;
   g_LvlN = 0;
   AddLevel(d[1].high); AddLevel(d[1].low); AddLevel(d[1].open); AddLevel(d[1].close);
   AddLevel(MathMax(d[1].high, MathMax(d[2].high, d[3].high)));
   AddLevel(MathMin(d[1].low, MathMin(d[2].low, d[3].low)));
   AddLevel(d[3].open);
   if(CopyRates(_Symbol, PERIOD_W1, 0, 2, w) == 2)
   { AddLevel(w[1].high); AddLevel(w[1].low); AddLevel(w[1].open); AddLevel(w[1].close); }
   int nm = CopyRates(_Symbol, PERIOD_MN1, 0, 13, mn);
   if(nm >= 2)
   {
      AddLevel(mn[1].high); AddLevel(mn[1].low); AddLevel(mn[1].open); AddLevel(mn[1].close);
      int spans[] = {3, 6, 12};
      for(int k = 0; k < 3; k++)
      {
         if(nm < spans[k] + 1) break;
         double hi = mn[1].high, lo = mn[1].low;
         for(int i = 2; i <= spans[k]; i++) { hi = MathMax(hi, mn[i].high); lo = MathMin(lo, mn[i].low); }
         AddLevel(hi); AddLevel(lo); AddLevel(mn[spans[k]].open);
      }
   }
   g_LvlDay = d0;
}

// round-number step from the price size (gold 2650 -> 50, ETH 1500 -> 50, BTC 45000 -> 500)
double RoundStep(double px)
{
   if(px <= 0.0) return 0.0;
   return MathPow(10.0, MathFloor(MathLog10(px)) - 2.0) * 5.0;
}

// M1 bars with open time in [from, to) server time, oldest first. false = not enough data
bool BarsBetween(datetime from, datetime to, MqlRates &r[], int minBars)
{
   ArraySetAsSeries(r, false);
   if(to <= from) return false;
   int n = CopyRates(_Symbol, TF_ENTRY, from, to - 1, r);
   return n >= minBars;
}

// 8 Opening range (London 08:00 / NY 13:30 UTC, first 15 min). After a displacement close outside the range,
//   the first pullback to the broken edge that closes back outside is the entry (once per session).
int SigORB(const MqlRates &b, double a1)
{
   datetime u = UtcOf(b.time);
   datetime dayU = (datetime)((long)u - (long)u % 86400);
   for(int s = 0; s < 2; s++)
   {
      datetime stU = dayU + ((s == 0) ? 8 * 3600 : 13 * 3600 + 1800);
      if(u < stU + 900 || u >= stU + 4 * 3600) continue;
      datetime st = (datetime)((long)stU + g_GmtOff);      // back to server time
      MqlRates rg[], af[];
      if(!BarsBetween(st, st + 900, rg, 10)) continue;
      double hi = rg[0].high, lo = rg[0].low;
      for(int i = 1; i < ArraySize(rg); i++) { hi = MathMax(hi, rg[i].high); lo = MathMin(lo, rg[i].low); }
      // bars after the range up to and including bar 1
      if(!BarsBetween(st + 900, b.time + 60, af, 1)) continue;
      int nA = ArraySize(af);
      if(af[nA - 1].time != b.time) continue;
      int brk = 0;
      bool done = false;
      for(int i = 0; i < nA && !done; i++)
      {
         double rng = af[i].high - af[i].low, body = MathAbs(af[i].close - af[i].open);
         bool last = (i == nA - 1);
         if(brk == 0)
         {
            bool disp = rng > 0.0 && body >= 0.6 * rng && rng >= 0.8 * a1;
            if(disp && af[i].close > hi) brk = 1;
            else if(disp && af[i].close < lo) brk = -1;
            if(last) done = true;                          // the break bar itself is no entry
         }
         else if(brk == 1)
         {
            if(af[i].close < lo) { done = true; break; }
            if(af[i].low <= hi + 0.2 * a1 && af[i].close > hi && af[i].close > af[i].open)
            {
               if(last) return 1;
               done = true;                                // already taken earlier
            }
         }
         else
         {
            if(af[i].close > hi) { done = true; break; }
            if(af[i].high >= lo - 0.2 * a1 && af[i].close < lo && af[i].close < af[i].open)
            {
               if(last) return -1;
               done = true;
            }
         }
      }
   }
   return 0;
}

// 9 Asian range (00:00-07:00 UTC) breakout, 07:00-12:00 UTC: the FIRST strong close outside
int SigAsia(const MqlRates &b)
{
   datetime u = UtcOf(b.time);
   datetime dayU = (datetime)((long)u - (long)u % 86400);
   long sec = (long)(u - dayU);
   if(sec < 7 * 3600 || sec >= 12 * 3600) return 0;
   datetime st = (datetime)((long)dayU + g_GmtOff);
   MqlRates rg[], af[];
   if(!BarsBetween(st, st + 7 * 3600, rg, 120)) return 0;
   double hi = rg[0].high, lo = rg[0].low;
   for(int i = 1; i < ArraySize(rg); i++) { hi = MathMax(hi, rg[i].high); lo = MathMin(lo, rg[i].low); }
   if(!BarsBetween(st + 7 * 3600, b.time + 60, af, 1)) return 0;
   int nA = ArraySize(af);
   if(af[nA - 1].time != b.time) return 0;
   for(int i = 0; i < nA; i++)
   {
      double rng = af[i].high - af[i].low;
      bool strong = rng > 0.0 && MathAbs(af[i].close - af[i].open) >= 0.5 * rng;
      int d = 0;
      if(strong && af[i].close > hi && af[i].close > af[i].open) d = 1;
      else if(strong && af[i].close < lo && af[i].close < af[i].open) d = -1;
      if(d != 0) return (i == nA - 1) ? d : 0;           // only the first break counts
   }
   return 0;
}

// 10 Prior-day high / low sweep: wick through, close back inside
int SigPDSweep(const MqlRates &b)
{
   double pdh = iHigh(_Symbol, PERIOD_D1, 1), pdl = iLow(_Symbol, PERIOD_D1, 1);
   if(pdh <= 0.0 || pdl <= 0.0) return 0;
   if(b.high > pdh && b.close < pdh) return -1;
   if(b.low < pdl && b.close > pdl) return 1;
   return 0;
}

// 11 Equal highs / lows raid: two swing points within 0.1 ATR that no bar has taken since,
//    raided by bar 1 with a wick that closes back
int SigEQRaid(const MqlRates &m[], double a1)
{
   int n = MathMin(ArraySize(m) - 3, 60);
   double fh[], fl[];
   int ih[], il[];
   int nh = 0, nl = 0;
   ArrayResize(fh, 12); ArrayResize(ih, 12);
   ArrayResize(fl, 12); ArrayResize(il, 12);
   for(int i = 4; i <= n && (nh < 12 || nl < 12); i++)
   {
      if(nh < 12 && m[i].high > m[i - 1].high && m[i].high > m[i - 2].high && m[i].high >= m[i + 1].high && m[i].high >= m[i + 2].high)
      { fh[nh] = m[i].high; ih[nh] = i; nh++; }
      if(nl < 12 && m[i].low < m[i - 1].low && m[i].low < m[i - 2].low && m[i].low <= m[i + 1].low && m[i].low <= m[i + 2].low)
      { fl[nl] = m[i].low; il[nl] = i; nl++; }
   }
   for(int i = 0; i < nh; i++)
      for(int j = i + 1; j < nh; j++)
      {
         if(MathAbs(fh[i] - fh[j]) > 0.1 * a1) continue;
         double lvl = MathMax(fh[i], fh[j]);
         int newer = MathMin(ih[i], ih[j]);
         bool taken = false;
         for(int k = 2; k < newer && !taken; k++) if(m[k].high > lvl) taken = true;
         if(!taken && m[1].high > lvl && m[1].close < lvl) return -1;
      }
   for(int i = 0; i < nl; i++)
      for(int j = i + 1; j < nl; j++)
      {
         if(MathAbs(fl[i] - fl[j]) > 0.1 * a1) continue;
         double lvl = MathMin(fl[i], fl[j]);
         int newer = MathMin(il[i], il[j]);
         bool taken = false;
         for(int k = 2; k < newer && !taken; k++) if(m[k].low < lvl) taken = true;
         if(!taken && m[1].low < lvl && m[1].close > lvl) return 1;
      }
   return 0;
}

// 12 Swing failure (SFP): bar 1 takes the 10-bar high / low and closes back with a long wick
int SigSFP(const MqlRates &m[])
{
   double hh = m[2].high, ll = m[2].low;
   for(int i = 3; i <= 11; i++) { hh = MathMax(hh, m[i].high); ll = MathMin(ll, m[i].low); }
   double rng = m[1].high - m[1].low;
   if(rng <= 0.0) return 0;
   double upW = m[1].high - MathMax(m[1].open, m[1].close), dnW = MathMin(m[1].open, m[1].close) - m[1].low;
   if(m[1].high > hh && m[1].close < hh && upW >= 0.5 * rng) return -1;
   if(m[1].low < ll && m[1].close > ll && dnW >= 0.5 * rng) return 1;
   return 0;
}

// 13 Pin bar rejection at a key level (HTF OHLC or round number)
int SigPinLevel(const MqlRates &b, double a1)
{
   double rng = b.high - b.low;
   if(rng <= 0.0 || rng < 0.5 * a1) return 0;
   double body = MathAbs(b.close - b.open);
   double upW = b.high - MathMax(b.open, b.close), dnW = MathMin(b.open, b.close) - b.low;
   if(body > 0.3 * rng) return 0;
   double tol = 0.15 * a1;
   double step = RoundStep(b.close);
   if(dnW >= 0.6 * rng)
   {
      double lvlR = (step > 0.0) ? MathRound(b.low / step) * step : 0.0;
      if(lvlR > 0.0 && b.low <= lvlR + tol && b.close > lvlR) return 1;
      for(int i = 0; i < g_LvlN; i++) if(b.low <= g_Lvl[i] + tol && b.close > g_Lvl[i] && b.low >= g_Lvl[i] - 3.0 * tol) return 1;
   }
   if(upW >= 0.6 * rng)
   {
      double lvlR = (step > 0.0) ? MathRound(b.high / step) * step : 0.0;
      if(lvlR > 0.0 && b.high >= lvlR - tol && b.close < lvlR) return -1;
      for(int i = 0; i < g_LvlN; i++) if(b.high >= g_Lvl[i] - tol && b.close < g_Lvl[i] && b.high <= g_Lvl[i] + 3.0 * tol) return -1;
   }
   return 0;
}

// 14 Inverse FVG: a gap that price closed through, retested from the other side
int SigIFVG(const MqlRates &m[], double a1)
{
   for(int i = 3; i <= 25 && i + 1 < ArraySize(m); i++)
   {
      // bearish gap (c1 = i+1 low above c3 = i-1 high) later closed above -> support
      if(m[i + 1].low > m[i - 1].high && m[i + 1].low - m[i - 1].high >= 0.1 * a1)
      {
         double top = m[i + 1].low;
         bool inv = false;
         for(int k = 2; k <= i - 2; k++) if(m[k].close > top) { inv = true; break; }
         if(inv && m[1].low <= top && m[1].close > top && m[1].close > m[1].open) return 1;
         return 0;
      }
      // bullish gap (c1 = i+1 high below c3 = i-1 low) later closed below -> resistance
      if(m[i + 1].high < m[i - 1].low && m[i - 1].low - m[i + 1].high >= 0.1 * a1)
      {
         double bot = m[i + 1].high;
         bool inv = false;
         for(int k = 2; k <= i - 2; k++) if(m[k].close < bot) { inv = true; break; }
         if(inv && m[1].high >= bot && m[1].close < bot && m[1].close < m[1].open) return -1;
         return 0;
      }
   }
   return 0;
}

// 16 Session VWAP (server day) 2-sigma band reversion
int SigVWAP(const MqlRates &b)
{
   datetime day = (datetime)((long)b.time - (long)b.time % 86400);
   int k = (int)((b.time - day) / 60) + 1;
   if(k < 30) return 0;
   if(k > 1440) k = 1440;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int got = CopyRates(_Symbol, TF_ENTRY, 1, k, r);
   if(got < 30) return 0;
   double sv = 0.0, spv = 0.0;
   for(int i = 0; i < got; i++)
   {
      if(r[i].time < day) break;
      double v = (double)MathMax((long)1, (long)r[i].tick_volume);
      sv += v;
      spv += v * (r[i].high + r[i].low + r[i].close) / 3.0;
   }
   if(sv <= 0.0) return 0;
   double vw = spv / sv, var = 0.0;
   for(int i = 0; i < got; i++)
   {
      if(r[i].time < day) break;
      double v = (double)MathMax((long)1, (long)r[i].tick_volume);
      double tp = (r[i].high + r[i].low + r[i].close) / 3.0;
      var += v * (tp - vw) * (tp - vw);
   }
   double sd = MathSqrt(var / sv);
   if(sd <= 0.0) return 0;
   if(b.low < vw - 2.0 * sd && b.close > vw - 2.0 * sd && b.close > b.open) return 1;
   if(b.high > vw + 2.0 * sd && b.close < vw + 2.0 * sd && b.close < b.open) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Context for learning: big bias (D1 / 3D / W1) and regime (M5)    |
//+------------------------------------------------------------------+
bool CalcADX(ENUM_TIMEFRAMES tf, int p, double &adxOut)
{
   MqlRates r[];
   ArraySetAsSeries(r, false);                 // oldest first
   int n = CopyRates(_Symbol, tf, 1, p * 6, r);
   if(n < p * 3) return false;
   double trS = 0.0, pS = 0.0, mS = 0.0, adx = 0.0;
   int cnt = 0;
   for(int i = 1; i < n; i++)
   {
      double up = r[i].high - r[i - 1].high;
      double dn = r[i - 1].low - r[i].low;
      double pdm = (up > dn && up > 0.0) ? up : 0.0;
      double mdm = (dn > up && dn > 0.0) ? dn : 0.0;
      double tr = MathMax(r[i].high - r[i].low,
                  MathMax(MathAbs(r[i].high - r[i - 1].close), MathAbs(r[i].low - r[i - 1].close)));
      if(i <= p)
      {
         trS += tr; pS += pdm; mS += mdm;
         if(i < p) continue;
      }
      else
      {
         trS = trS - trS / p + tr;
         pS  = pS  - pS  / p + pdm;
         mS  = mS  - mS  / p + mdm;
      }
      double pdi = (trS > 0.0) ? 100.0 * pS / trS : 0.0;
      double mdi = (trS > 0.0) ? 100.0 * mS / trS : 0.0;
      double dx  = (pdi + mdi > 0.0) ? 100.0 * MathAbs(pdi - mdi) / (pdi + mdi) : 0.0;
      cnt++;
      if(cnt <= p)
      {
         adx += dx;
         if(cnt == p) adx /= p;
      }
      else
         adx = (adx * (p - 1) + dx) / p;
   }
   if(cnt < p) return false;
   adxOut = adx;
   return true;
}

void UpdateContext()
{
   double px = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(px <= 0.0) return;
   int votes = 0;
   double eD = BufVal(hE21D, 0), eW = BufVal(hE21W, 0);
   if(eD > 0.0) votes += (px > eD) ? 1 : ((px < eD) ? -1 : 0);
   if(eW > 0.0) votes += (px > eW) ? 1 : ((px < eW) ? -1 : 0);
   MqlRates d[];
   ArraySetAsSeries(d, false);                           // oldest first
   int nd = CopyRates(_Symbol, PERIOD_D1, 0, 150, d);
   if(nd >= 66)
   {
      double e3 = 0.0, a = 2.0 / 22.0;
      int first = nd % 3, cnt = 0;
      for(int i = first + 2; i < nd; i += 3)
      {
         double c3 = d[i].close;
         e3 = (cnt == 0) ? c3 : a * c3 + (1.0 - a) * e3;
         cnt++;
      }
      if(cnt >= 21) votes += (px > e3) ? 1 : ((px < e3) ? -1 : 0);
   }
   g_BiasVotes = votes;
   g_Bias = (votes >= 2) ? 1 : ((votes <= -2) ? -1 : 0);

   double adx = 0.0;
   if(CalcADX(PERIOD_M5, 14, adx)) g_Adx5 = adx;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, PERIOD_M5, 1, 15, r) == 15)
   {
      double sumTr = 0.0, hh = r[0].high, ll = r[0].low;
      for(int i = 0; i < 14; i++)
      {
         sumTr += MathMax(r[i].high - r[i].low, MathMax(MathAbs(r[i].high - r[i + 1].close), MathAbs(r[i].low - r[i + 1].close)));
         hh = MathMax(hh, r[i].high);
         ll = MathMin(ll, r[i].low);
      }
      if(hh - ll > 0.0 && sumTr > 0.0) g_Chop5 = 100.0 * MathLog10(sumTr / (hh - ll)) / MathLog10(14.0);
   }
   g_Regime = (g_Adx5 >= 22.0 && g_Chop5 > 0.0 && g_Chop5 < 50.0) ? 1 : 0;

   //--- H1 trend: live H1 candle and price vs H1 EMA21 on the same side
   double h1o = iOpen(_Symbol, PERIOD_H1, 0), eH = BufVal(hE21H, 1);
   double p1o = iOpen(_Symbol, PERIOD_H1, 1), p1c = iClose(_Symbol, PERIOD_H1, 1);
   double adxH = 0.0;
   if(CalcADX(PERIOD_H1, 14, adxH)) g_AdxH1 = adxH;
   int hd = 0;
   if(h1o > 0.0 && eH > 0.0)
   {
      if(px > h1o && px > eH) hd = 1;
      else if(px < h1o && px < eH) hd = -1;
   }
   int hs = 0;
   if(hd != 0)
   {
      hs = 1;
      if((p1c - p1o) * hd > 0.0 && g_AdxH1 >= 20.0) hs = 2;
      if(hs == 2 && g_AdxH1 >= 30.0) hs = 3;
   }
   g_H1Dir = hd;
   g_H1Str = hs;

   long off = (long)TimeCurrent() - (long)TimeGMT();
   g_GmtOff = (long)MathRound((double)off / 1800.0) * 1800;
}


//+------------------------------------------------------------------+
//| v3.60 indicator series (series order: index 0 = live bar)        |
//+------------------------------------------------------------------+
void EmaSer(const MqlRates &m[], int p, double &o[])
{
   int n = ArraySize(m);
   ArrayResize(o, n);
   if(n <= 0) return;
   double a = 2.0 / (p + 1.0);
   o[n - 1] = m[n - 1].close;
   for(int i = n - 2; i >= 0; i--) o[i] = a * m[i].close + (1.0 - a) * o[i + 1];
}

// weighted moving average of x (series order); 0 where there is not enough data
void WmaOf(const double &x[], int p, double &o[])
{
   int n = ArraySize(x);
   ArrayResize(o, n);
   double den = p * (p + 1) / 2.0;
   for(int i = 0; i < n; i++)
   {
      if(i + p > n) { o[i] = 0.0; continue; }
      double s = 0.0;
      for(int k = 0; k < p; k++) s += x[i + k] * (p - k);
      o[i] = s / den;
   }
}

// Wilder RSI; 50 where there is not enough data
void RsiSer(const MqlRates &m[], int p, double &o[])
{
   int n = ArraySize(m);
   ArrayResize(o, n);
   for(int i = 0; i < n; i++) o[i] = 50.0;
   if(n < p + 2) return;
   double g = 0.0, l = 0.0;
   for(int i = n - 2; i >= n - 1 - p; i--)
   {
      double d = m[i].close - m[i + 1].close;
      if(d > 0.0) g += d; else l -= d;
   }
   g /= p; l /= p;
   int start = n - 1 - p;
   o[start] = (l <= 0.0) ? ((g <= 0.0) ? 50.0 : 100.0) : 100.0 - 100.0 / (1.0 + g / l);
   for(int i = start - 1; i >= 0; i--)
   {
      double d = m[i].close - m[i + 1].close;
      g = (g * (p - 1) + MathMax(d, 0.0)) / p;
      l = (l * (p - 1) + MathMax(-d, 0.0)) / p;
      o[i] = (l <= 0.0) ? ((g <= 0.0) ? 50.0 : 100.0) : 100.0 - 100.0 / (1.0 + g / l);
   }
}

double TrOf(const MqlRates &m[], int i)
{
   return MathMax(m[i].high - m[i].low, MathMax(MathAbs(m[i].high - m[i + 1].close), MathAbs(m[i].low - m[i + 1].close)));
}

// Wilder ATR; 0 where there is not enough data
void AtrSer(const MqlRates &m[], int p, double &o[])
{
   int n = ArraySize(m);
   ArrayResize(o, n);
   for(int i = 0; i < n; i++) o[i] = 0.0;
   if(n < p + 2) return;
   double s = 0.0;
   for(int i = n - 2; i >= n - 1 - p; i--) s += TrOf(m, i);
   int start = n - 1 - p;
   o[start] = s / p;
   for(int i = start - 1; i >= 0; i--) o[i] = (o[i + 1] * (p - 1) + TrOf(m, i)) / p;
}

// Supertrend direction (+1 / -1), 0 where there is not enough data
void StSer(const MqlRates &m[], const double &atr[], double mult, int &dir[])
{
   int n = ArraySize(m);
   ArrayResize(dir, n);
   for(int i = 0; i < n; i++) dir[i] = 0;
   int start = -1;
   for(int i = n - 2; i >= 0; i--) if(atr[i] > 0.0) { start = i; break; }
   if(start < 1) return;
   double fu = 0.0, fl = 0.0;
   int d = 1;
   for(int i = start; i >= 0; i--)
   {
      double hl2 = (m[i].high + m[i].low) / 2.0;
      double bu = hl2 + mult * atr[i], bl = hl2 - mult * atr[i];
      if(i == start) { fu = bu; fl = bl; dir[i] = d; continue; }
      double pc = m[i + 1].close;
      fu = (bu < fu || pc > fu) ? bu : fu;
      fl = (bl > fl || pc < fl) ? bl : fl;
      if(d == 1 && m[i].close < fl) d = -1;
      else if(d == -1 && m[i].close > fu) d = 1;
      dir[i] = d;
   }
}

// 1-D Kalman filter of the close (noise filter): the "real" price under the wicks
void KalSer(const double &cl[], double a1, double &o[])
{
   int n = ArraySize(cl);
   ArrayResize(o, n);
   if(n < 3) { for(int i = 0; i < n; i++) o[i] = (n > 0) ? cl[i] : 0.0; return; }
   double s = 0.0, q = 0.0;
   for(int i = 0; i < n - 1; i++) { double d = cl[i] - cl[i + 1]; s += d; q += d * d; }
   double mean = s / (n - 1);
   double R = MathMax(q / (n - 1) - mean * mean, 1e-6 * a1 * a1 + 1e-12);
   double Q = R * 0.05, P = R, x = cl[n - 1];
   o[n - 1] = x;
   for(int i = n - 2; i >= 0; i--)
   {
      P += Q;
      double K = P / (P + R);
      x += K * (cl[i] - x);
      P *= (1.0 - K);
      o[i] = x;
   }
}

// fractal swings (2 bars each side, confirmed): newest first, index from..to
int SwingList(const MqlRates &m[], bool high, int from, int to, int &idx[], int maxN)
{
   ArrayResize(idx, 0);
   int n = ArraySize(m), c = 0;
   for(int j = MathMax(3, from); j <= to && j + 2 < n && c < maxN; j++)
   {
      bool ok = high ? (m[j].high > m[j - 1].high && m[j].high > m[j - 2].high && m[j].high >= m[j + 1].high && m[j].high >= m[j + 2].high)
                     : (m[j].low < m[j - 1].low && m[j].low < m[j - 2].low && m[j].low <= m[j + 1].low && m[j].low <= m[j + 2].low);
      if(!ok) continue;
      if(ArrayResize(idx, c + 1) != c + 1) break;
      idx[c++] = j;
   }
   return c;
}

double HiOf(const MqlRates &m[], int from, int to)
{
   double h = -DBL_MAX;
   for(int k = from; k <= to && k < ArraySize(m); k++) h = MathMax(h, m[k].high);
   return h;
}

double LoOf(const MqlRates &m[], int from, int to)
{
   double l = DBL_MAX;
   for(int k = from; k <= to && k < ArraySize(m); k++) l = MathMin(l, m[k].low);
   return l;
}

double MfiAt(const MqlRates &m[], int i, int p)
{
   double pos = 0.0, neg = 0.0;
   for(int k = i; k < i + p && k + 1 < ArraySize(m); k++)
   {
      double tp = (m[k].high + m[k].low + m[k].close) / 3.0, tq = (m[k + 1].high + m[k + 1].low + m[k + 1].close) / 3.0;
      double mf = tp * (double)MathMax((long)1, (long)m[k].tick_volume);
      if(tp > tq) pos += mf; else if(tp < tq) neg += mf;
   }
   if(neg <= 0.0) return (pos > 0.0) ? 100.0 : 50.0;
   return 100.0 - 100.0 / (1.0 + pos / neg);
}

double WillRAt(const MqlRates &m[], int i, int p)
{
   double hh = HiOf(m, i, i + p - 1), ll = LoOf(m, i, i + p - 1);
   if(hh - ll <= 0.0) return -50.0;
   return (hh - m[i].close) / (hh - ll) * -100.0;
}

double ZAt(const double &cl[], int i, int p)
{
   if(i + p > ArraySize(cl)) return 0.0;
   double s = 0.0;
   for(int k = i; k < i + p; k++) s += cl[k];
   double mu = s / p, v = 0.0;
   for(int k = i; k < i + p; k++) v += (cl[k] - mu) * (cl[k] - mu);
   double sd = MathSqrt(v / p);
   return (sd > 0.0) ? (cl[i] - mu) / sd : 0.0;
}

//--- Judas swing (London open fake break of the Asian range) and value area, once per day
datetime g_JudDay = 0, g_JudDone = 0;
double   g_JudHi = 0.0, g_JudLo = 0.0;
datetime g_VADay = 0, g_VADone = 0;
double   g_VAH = 0.0, g_VAL = 0.0, g_VAOpen = 0.0;

// 50 Power of 3 / Judas swing: 07:00-10:00 UTC a wick through the Asian range (00:00-07:00 UTC) that closes back inside -> fade
int SigJudas(const MqlRates &b)
{
   datetime utc = UtcOf(b.time);
   long sod = (long)utc % 86400;
   if(sod < 7 * 3600 || sod >= 10 * 3600) return 0;
   datetime uDay = (datetime)((long)utc - sod);
   if(g_JudDone == uDay) return 0;
   if(g_JudDay != uDay)
   {
      MqlRates r[];
      datetime from = (datetime)((long)uDay + g_GmtOff);
      if(!BarsBetween(from, (datetime)((long)from + 7 * 3600), r, 120)) return 0;
      double hi = -DBL_MAX, lo = DBL_MAX;
      for(int i = 0; i < ArraySize(r); i++) { hi = MathMax(hi, r[i].high); lo = MathMin(lo, r[i].low); }
      g_JudHi = hi; g_JudLo = lo; g_JudDay = uDay;
   }
   if(g_JudHi <= g_JudLo) return 0;
   int s = 0;
   if(b.high > g_JudHi && b.close < g_JudHi && b.close < b.open) s = -1;
   else if(b.low < g_JudLo && b.close > g_JudLo && b.close > b.open) s = 1;
   if(s != 0) g_JudDone = uDay;
   return s;
}

// 52 Value area 80% rule: the day opened outside yesterday's value area (70% of the M1 tick volume around
//    the busiest price) and price closes back inside -> toward the other edge (once per day)
int SigVA80(const MqlRates &m[])
{
   datetime d0 = iTime(_Symbol, PERIOD_D1, 0);
   if(d0 == 0 || g_VADone == d0) return 0;
   if(g_VADay != d0)
   {
      g_VAH = 0.0; g_VAL = 0.0;
      MqlRates r[];
      datetime pd = iTime(_Symbol, PERIOD_D1, 1);
      if(pd == 0 || !BarsBetween(pd, d0, r, 120)) return 0;
      double hi = -DBL_MAX, lo = DBL_MAX, tot = 0.0;
      int n = ArraySize(r);
      for(int i = 0; i < n; i++) { hi = MathMax(hi, r[i].high); lo = MathMin(lo, r[i].low); }
      if(hi <= lo) return 0;
      double bins[60];
      ArrayInitialize(bins, 0.0);
      double w = (hi - lo) / 60.0;
      for(int i = 0; i < n; i++)
      {
         double tp = (r[i].high + r[i].low + r[i].close) / 3.0;
         int k = (int)MathFloor((tp - lo) / w);
         if(k < 0) k = 0;
         if(k > 59) k = 59;
         double v = (double)MathMax((long)1, (long)r[i].tick_volume);
         bins[k] += v;
         tot += v;
      }
      int poc = 0;
      for(int k = 1; k < 60; k++) if(bins[k] > bins[poc]) poc = k;
      int a = poc, z = poc;
      double got = bins[poc];
      while(got < 0.7 * tot && (a > 0 || z < 59))
      {
         double up = (z < 59) ? bins[z + 1] : -1.0, dn = (a > 0) ? bins[a - 1] : -1.0;
         if(up >= dn) { z++; got += bins[z]; } else { a--; got += bins[a]; }
      }
      g_VAL = lo + a * w;
      g_VAH = lo + (z + 1) * w;
      g_VAOpen = iOpen(_Symbol, PERIOD_D1, 0);
      g_VADay = d0;
   }
   if(g_VAH <= g_VAL || g_VAOpen <= 0.0) return 0;
   double c1 = m[1].close, c2 = m[2].close;
   int s = 0;
   if(g_VAOpen > g_VAH && c2 >= g_VAH && c1 < g_VAH && c1 > g_VAL) s = -1;
   else if(g_VAOpen < g_VAL && c2 <= g_VAL && c1 > g_VAL && c1 < g_VAH) s = 1;
   if(s != 0) g_VADone = d0;
   return s;
}

// v3.60: 34 more pure M1 scalping setups (21..54) on the closed bar (index 1), both sides, no filter
void EvaluateNew(const MqlRates &m[], double a1, int &sig[])
{
   int n = ArraySize(m);
   if(n < 160 || a1 <= 0.0) return;
   double cl[], e8[], e21[], e50[], rsi[], atr10[], w10[], w21[], dif[], hma[], kal[];
   int st[];
   ArrayResize(cl, n);
   for(int i = 0; i < n; i++) cl[i] = m[i].close;
   EmaSer(m, 8, e8);
   EmaSer(m, 21, e21);
   EmaSer(m, 50, e50);
   RsiSer(m, 14, rsi);
   AtrSer(m, 10, atr10);
   StSer(m, atr10, 3.0, st);
   WmaOf(cl, 10, w10);
   WmaOf(cl, 21, w21);
   ArrayResize(dif, n);
   for(int i = 0; i < n; i++) dif[i] = (i + 21 <= n) ? 2.0 * w10[i] - w21[i] : 0.0;
   WmaOf(dif, 4, hma);
   KalSer(cl, a1, kal);
   double o1 = m[1].open, c1 = m[1].close, h1 = m[1].high, l1 = m[1].low, rng1 = h1 - l1;
   bool bull1 = c1 > o1, bear1 = c1 < o1;
   double upW = h1 - MathMax(o1, c1), dnW = MathMin(o1, c1) - l1;

   //--- 21 EMA 8/21 cross
   if(e8[1] > e21[1] && e8[2] <= e21[2]) sig[21] = 1;
   else if(e8[1] < e21[1] && e8[2] >= e21[2]) sig[21] = -1;

   //--- 22 Triple EMA (8/21/50 in line) pullback to EMA21, close back beyond EMA8
   if(e8[1] > e21[1] && e21[1] > e50[1] && l1 <= e21[1] + 0.1 * a1 && c1 > e8[1] && bull1) sig[22] = 1;
   else if(e8[1] < e21[1] && e21[1] < e50[1] && h1 >= e21[1] - 0.1 * a1 && c1 < e8[1] && bear1) sig[22] = -1;

   //--- 23 Hull MA (21) turn
   if(hma[1] > hma[2] && hma[2] <= hma[3]) sig[23] = 1;
   else if(hma[1] < hma[2] && hma[2] >= hma[3]) sig[23] = -1;

   //--- 24 Supertrend (10, 3) flip
   if(st[1] == 1 && st[2] == -1) sig[24] = 1;
   else if(st[1] == -1 && st[2] == 1) sig[24] = -1;

   //--- 25 ADX > 25 continuation: M5 ADX strong, M1 candle breaks the last high / low with the M5 trend
   if(g_Adx5 >= 25.0)
   {
      if(g_M5Dir > 0 && bull1 && c1 > m[2].high) sig[25] = 1;
      else if(g_M5Dir < 0 && bear1 && c1 < m[2].low) sig[25] = -1;
   }

   //--- 26 Donchian 20 breakout (close)
   {
      double hh = HiOf(m, 2, 21), ll = LoOf(m, 2, 21);
      if(c1 > hh) sig[26] = 1;
      else if(c1 < ll) sig[26] = -1;
   }

   //--- 27 NR7: bar 2 is the narrowest of 7, bar 1 closes beyond it
   {
      double r2 = m[2].high - m[2].low;
      bool nr = r2 > 0.0;
      for(int k = 3; k <= 8 && nr; k++) if(m[k].high - m[k].low <= r2) nr = false;
      if(nr && c1 > m[2].high) sig[27] = 1;
      else if(nr && c1 < m[2].low) sig[27] = -1;
   }

   //--- 28 Failed breakout trap: bar 2 closed beyond the 20-bar range, bar 1 closes back inside -> fade
   {
      double hh = HiOf(m, 3, 22), ll = LoOf(m, 3, 22);
      if(m[2].close > hh && c1 < hh && bear1) sig[28] = -1;
      else if(m[2].close < ll && c1 > ll && bull1) sig[28] = 1;
   }

   //--- 29 ATR expansion breakout: range >= 2 ATR, body >= 70%
   if(rng1 >= 2.0 * a1 && MathAbs(c1 - o1) >= 0.7 * rng1) sig[29] = bull1 ? 1 : -1;

   //--- 30 Order block mitigation (fresh, first touch)
   for(int i = 3; i <= 20 && i + 1 < n; i++)
   {
      double r = m[i].high - m[i].low, body = MathAbs(m[i].close - m[i].open);
      if(r < 1.5 * a1 || body < 0.6 * r) continue;
      int ob = i + 1;
      double hi = m[ob].high, lo = m[ob].low;
      bool fresh = true;
      if(m[i].close > m[i].open && m[ob].close < m[ob].open)
      {
         for(int k = 2; k <= i - 1; k++) if(m[k].low <= hi) { fresh = false; break; }
         if(fresh && l1 <= hi && l1 >= lo && c1 > hi && bull1) sig[30] = 1;
      }
      else if(m[i].close < m[i].open && m[ob].close > m[ob].open)
      {
         for(int k = 2; k <= i - 1; k++) if(m[k].high >= lo) { fresh = false; break; }
         if(fresh && h1 >= lo && h1 <= hi && c1 < lo && bear1) sig[30] = -1;
      }
      break;
   }

   int sh[], sl[];
   int nsh = SwingList(m, true, 3, 60, sh, 3), nsl = SwingList(m, false, 3, 60, sl, 3);

   //--- 31 Double bottom / top: two equal swings, close through the neckline
   if(nsl >= 2 && sl[1] - sl[0] >= 5 && sl[1] <= 45 && MathAbs(m[sl[0]].low - m[sl[1]].low) <= 0.3 * a1)
   {
      double neck = HiOf(m, sl[0], sl[1]);
      if(c1 > neck && m[2].close <= neck) sig[31] = 1;
   }
   if(sig[31] == 0 && nsh >= 2 && sh[1] - sh[0] >= 5 && sh[1] <= 45 && MathAbs(m[sh[0]].high - m[sh[1]].high) <= 0.3 * a1)
   {
      double neck = LoOf(m, sh[0], sh[1]);
      if(c1 < neck && m[2].close >= neck) sig[31] = -1;
   }

   //--- 32 Regular RSI(14) divergence at the last two swings, confirmed by a break of bar 2
   if(nsl >= 2 && sl[0] <= 10 && m[sl[0]].low < m[sl[1]].low && rsi[sl[0]] > rsi[sl[1]] && bull1 && c1 > m[2].high) sig[32] = 1;
   else if(nsh >= 2 && sh[0] <= 10 && m[sh[0]].high > m[sh[1]].high && rsi[sh[0]] < rsi[sh[1]] && bear1 && c1 < m[2].low) sig[32] = -1;

   //--- 33 Stochastic RSI (14, 14, 3, 3) cross in the extreme zone
   {
      double raw[9], K[5], D[3];
      for(int i = 0; i < 9; i++)
      {
         double mx = -DBL_MAX, mn = DBL_MAX;
         for(int k = i; k < i + 14; k++) { mx = MathMax(mx, rsi[k]); mn = MathMin(mn, rsi[k]); }
         raw[i] = (mx - mn > 0.0) ? 100.0 * (rsi[i] - mn) / (mx - mn) : 50.0;
      }
      for(int i = 0; i < 5; i++) K[i] = (raw[i] + raw[i + 1] + raw[i + 2]) / 3.0;
      for(int i = 0; i < 3; i++) D[i] = (K[i] + K[i + 1] + K[i + 2]) / 3.0;
      if(K[1] > D[1] && K[2] <= D[2] && K[2] < 20.0) sig[33] = 1;
      else if(K[1] < D[1] && K[2] >= D[2] && K[2] > 80.0) sig[33] = -1;
   }

   //--- 34 Connors pullback: above SMA100, three lower closes, then a bull candle
   {
      double s = 0.0;
      for(int k = 1; k <= 100; k++) s += cl[k];
      double sma = s / 100.0;
      if(c1 > sma && cl[2] < cl[3] && cl[3] < cl[4] && cl[4] < cl[5] && bull1) sig[34] = 1;
      else if(c1 < sma && cl[2] > cl[3] && cl[3] > cl[4] && cl[4] > cl[5] && bear1) sig[34] = -1;
   }

   //--- 35 Rolling z-score (20) mean revert from 2.5 sigma
   {
      double z2 = ZAt(cl, 2, 20), z1 = ZAt(cl, 1, 20);
      if(z2 <= -2.5 && z1 > z2 && bull1) sig[35] = 1;
      else if(z2 >= 2.5 && z1 < z2 && bear1) sig[35] = -1;
   }

   //--- 36 Choppiness range fade (M5 CHOP > 61.8): rejection at the 20-bar range edge
   if(g_Chop5 > 61.8)
   {
      double hh = HiOf(m, 2, 21), ll = LoOf(m, 2, 21);
      if(l1 <= ll + 0.1 * a1 && bull1 && c1 > m[2].close) sig[36] = 1;
      else if(h1 >= hh - 0.1 * a1 && bear1 && c1 < m[2].close) sig[36] = -1;
   }

   //--- 37 MFI (14) snap back from 20 / 80
   {
      double f2 = MfiAt(m, 2, 14), f1 = MfiAt(m, 1, 14);
      if(f2 < 20.0 && f1 >= 20.0) sig[37] = 1;
      else if(f2 > 80.0 && f1 <= 80.0) sig[37] = -1;
   }

   //--- 38 Williams %R (14) hook out of the extreme
   {
      double w2 = WillRAt(m, 2, 14), wr1 = WillRAt(m, 1, 14);
      if(w2 < -90.0 && wr1 > -80.0) sig[38] = 1;
      else if(w2 > -10.0 && wr1 < -20.0) sig[38] = -1;
   }

   //--- 39 RSI + Bollinger double tag
   {
      double mid = 0.0, up = 0.0, dn = 0.0;
      if(BBAt(m, 1, mid, up, dn))
      {
         if(l1 < dn && c1 > dn && MathMin(rsi[1], rsi[2]) < 30.0 && bull1) sig[39] = 1;
         else if(h1 > up && c1 < up && MathMax(rsi[1], rsi[2]) > 70.0 && bear1) sig[39] = -1;
      }
   }

   //--- 40 Fib 78.6% deep sweep of the last 40-bar leg, rejected
   {
      int iH = 2, iL = 2;
      for(int k = 3; k <= 40; k++) { if(m[k].high > m[iH].high) iH = k; if(m[k].low < m[iL].low) iL = k; }
      double H = m[iH].high, L = m[iL].low;
      if(H - L >= 3.0 * a1)
      {
         if(iL > iH)
         {
            double lv = H - 0.786 * (H - L);
            if(l1 <= lv && l1 > L && c1 > lv && bull1) sig[40] = 1;
         }
         else if(iH > iL)
         {
            double lv = L + 0.786 * (H - L);
            if(h1 >= lv && h1 < H && c1 < lv && bear1) sig[40] = -1;
         }
      }
   }

   //--- 41 Climax volume wick: tick volume >= 2.5x average with a long rejection wick
   {
      double av = 0.0;
      for(int k = 2; k <= 21; k++) av += (double)m[k].tick_volume;
      av /= 20.0;
      if(av > 0.0 && (double)m[1].tick_volume >= 2.5 * av && rng1 > 0.0)
      {
         if(dnW >= 0.6 * rng1) sig[41] = 1;
         else if(upW >= 0.6 * rng1) sig[41] = -1;
      }
   }

   long sod = (long)UtcOf(m[1].time) % 86400;
   //--- 42 London / NY overlap exhaustion (15:00-17:00 UTC): 60-bar run >= 4 ATR, then a reversal bar
   if(sod >= 15 * 3600 && sod < 17 * 3600)
   {
      double run = m[2].close - m[61].close;
      if(run >= 4.0 * a1 && bear1 && c1 < m[2].low) sig[42] = -1;
      else if(run <= -4.0 * a1 && bull1 && c1 > m[2].high) sig[42] = 1;
   }

   //--- 43 London PM fix reversion (made for gold; 13:55-15:20 UTC covers the 15:00 London fix in winter and summer)
   if(sod >= 13 * 3600 + 55 * 60 && sod <= 15 * 3600 + 20 * 60)
   {
      double run = m[2].close - m[31].close;
      if(run >= 2.5 * a1 && bear1 && c1 < m[2].low) sig[43] = -1;
      else if(run <= -2.5 * a1 && bull1 && c1 > m[2].high) sig[43] = 1;
   }

   //--- 44 Order block + FVG 50% (CE) combo
   for(int i = 3; i <= 15 && i + 2 < n; i++)
   {
      double r = m[i].high - m[i].low;
      if(r < a1 || MathAbs(m[i].close - m[i].open) < 0.6 * r) continue;
      if(m[i].close > m[i].open && m[i - 1].low > m[i + 1].high)
      {
         int ob = (m[i + 1].close < m[i + 1].open) ? i + 1 : ((m[i + 2].close < m[i + 2].open) ? i + 2 : -1);
         double gapLo = m[i + 1].high, ce = (m[i - 1].low + gapLo) / 2.0;
         bool alive = true;
         for(int k = 2; k <= i - 2; k++) if(m[k].close < gapLo) { alive = false; break; }
         if(ob > 0 && alive && l1 <= ce && l1 >= m[ob].low && c1 > ce && bull1) sig[44] = 1;
         break;
      }
      if(m[i].close < m[i].open && m[i - 1].high < m[i + 1].low)
      {
         int ob = (m[i + 1].close > m[i + 1].open) ? i + 1 : ((m[i + 2].close > m[i + 2].open) ? i + 2 : -1);
         double gapHi = m[i + 1].low, ce = (m[i - 1].high + gapHi) / 2.0;
         bool alive = true;
         for(int k = 2; k <= i - 2; k++) if(m[k].close > gapHi) { alive = false; break; }
         if(ob > 0 && alive && h1 >= ce && h1 <= m[ob].high && c1 < ce && bear1) sig[44] = -1;
         break;
      }
   }

   //--- 45 Breaker block: an order block that price closed through, retested from the other side
   for(int i = 5; i <= 40 && i + 1 < n; i++)
   {
      double r = m[i].high - m[i].low;
      if(r < 1.5 * a1 || MathAbs(m[i].close - m[i].open) < 0.6 * r) continue;
      int ob = i + 1;
      if(m[i].close > m[i].open && m[ob].close < m[ob].open)          // bullish OB ...
      {
         bool broke = false;
         for(int k = 2; k <= i - 1; k++) if(m[k].close < m[ob].low) { broke = true; break; }
         if(!broke) continue;                                         // ... broken -> resistance
         if(h1 >= m[ob].low - 0.1 * a1 && h1 <= m[ob].high && c1 < m[ob].low && bear1) sig[45] = -1;
         break;
      }
      if(m[i].close < m[i].open && m[ob].close > m[ob].open)          // bearish OB broken -> support
      {
         bool broke = false;
         for(int k = 2; k <= i - 1; k++) if(m[k].close > m[ob].high) { broke = true; break; }
         if(!broke) continue;
         if(l1 <= m[ob].high + 0.1 * a1 && l1 >= m[ob].low && c1 > m[ob].high && bull1) sig[45] = 1;
         break;
      }
   }

   //--- 46 CHoCH: body close through the last higher low (uptrend) / lower high, pullback to it is the entry
   if(nsh >= 2 && nsl >= 2)
   {
      bool up = m[sh[0]].high > m[sh[1]].high && m[sl[0]].low > m[sl[1]].low;
      bool dn = m[sh[0]].high < m[sh[1]].high && m[sl[0]].low < m[sl[1]].low;
      if(up)
      {
         double lv = m[sl[0]].low;
         bool ch = false;
         for(int k = 2; k <= 8 && k < sl[0]; k++) if(m[k].close < lv && m[k].close < m[k].open) { ch = true; break; }
         if(ch && h1 >= lv - 0.1 * a1 && c1 < lv && bear1) sig[46] = -1;
      }
      else if(dn)
      {
         double lv = m[sh[0]].high;
         bool ch = false;
         for(int k = 2; k <= 8 && k < sh[0]; k++) if(m[k].close > lv && m[k].close > m[k].open) { ch = true; break; }
         if(ch && l1 <= lv + 0.1 * a1 && c1 > lv && bull1) sig[46] = 1;
      }
   }

   //--- 47 BOS + Fibonacci golden zone (50-61.8%) pullback
   if(nsh >= 1)
   {
      int j = sh[0];
      for(int k = 3; k <= 15 && k < j; k++)
      {
         if(m[k].close <= m[j].high) continue;
         double H = HiOf(m, 2, k), L = LoOf(m, k, MathMin(n - 1, j + 20));
         if(H - L >= 2.0 * a1)
         {
            double z50 = H - 0.5 * (H - L), z62 = H - 0.618 * (H - L);
            if(l1 <= z50 && l1 >= z62 - 0.1 * a1 && c1 > z62 && bull1) sig[47] = 1;
         }
         break;
      }
   }
   if(sig[47] == 0 && nsl >= 1)
   {
      int j = sl[0];
      for(int k = 3; k <= 15 && k < j; k++)
      {
         if(m[k].close >= m[j].low) continue;
         double L = LoOf(m, 2, k), H = HiOf(m, k, MathMin(n - 1, j + 20));
         if(H - L >= 2.0 * a1)
         {
            double z50 = L + 0.5 * (H - L), z62 = L + 0.618 * (H - L);
            if(h1 >= z50 && h1 <= z62 + 0.1 * a1 && c1 < z62 && bear1) sig[47] = -1;
         }
         break;
      }
   }

   //--- 48 Sweep + IOFED: liquidity grab, displacement with FVG, entry at a 25% fill
   {
      double swL = LoOf(m, 9, 30), swH = HiOf(m, 9, 30);
      for(int s = 4; s <= 8 && sig[48] == 0; s++)
      {
         if(m[s].low < swL && m[s].close > swL)
            for(int i = 3; i < s; i++)
            {
               if(m[i].close <= m[i].open || m[i - 1].low <= m[i + 1].high) continue;
               double top = m[i - 1].low, lo = m[i + 1].high, lv = top - 0.25 * (top - lo);
               if(l1 <= lv && l1 > lo && bull1) sig[48] = 1;
               break;
            }
         if(sig[48] == 0 && m[s].high > swH && m[s].close < swH)
            for(int i = 3; i < s; i++)
            {
               if(m[i].close >= m[i].open || m[i - 1].high >= m[i + 1].low) continue;
               double bot = m[i - 1].high, hi = m[i + 1].low, lv = bot + 0.25 * (hi - bot);
               if(h1 >= lv && h1 < hi && bear1) sig[48] = -1;
               break;
            }
      }
   }

   //--- 49 Three-drive exhaustion: 3 pushes with weaker RSI each time
   if(nsh >= 3 && sh[0] <= 8 && m[sh[0]].high > m[sh[1]].high && m[sh[1]].high > m[sh[2]].high &&
      rsi[sh[0]] < rsi[sh[1]] && rsi[sh[1]] < rsi[sh[2]] && bear1 && c1 < m[2].low) sig[49] = -1;
   else if(nsl >= 3 && sl[0] <= 8 && m[sl[0]].low < m[sl[1]].low && m[sl[1]].low < m[sl[2]].low &&
      rsi[sl[0]] > rsi[sl[1]] && rsi[sl[1]] > rsi[sl[2]] && bull1 && c1 > m[2].high) sig[49] = 1;

   //--- 50 Power of 3 / Judas swing
   sig[50] = SigJudas(m[1]);

   //--- 51 Round number breakout + retest
   {
      double step = RoundStep(c1);
      if(step > 0.0)
      {
         double lv = MathRound(c1 / step) * step;
         for(int k = 3; k <= 15 && k + 1 < n; k++)
         {
            if(m[k + 1].close < lv && m[k].close > lv)
            {
               bool held = true;
               for(int j = 2; j < k; j++) if(m[j].close < lv) { held = false; break; }
               if(held && l1 <= lv + 0.1 * a1 && c1 > lv && bull1) sig[51] = 1;
               break;
            }
            if(m[k + 1].close > lv && m[k].close < lv)
            {
               bool held = true;
               for(int j = 2; j < k; j++) if(m[j].close > lv) { held = false; break; }
               if(held && h1 >= lv - 0.1 * a1 && c1 < lv && bear1) sig[51] = -1;
               break;
            }
         }
      }
   }

   //--- 52 Value area 80% rule
   sig[52] = SigVA80(m);

   //--- 53 Kalman snapback: price 1.5 ATR away from the Kalman line turns back
   {
      double d2 = (cl[2] - kal[2]) / a1, d1 = (cl[1] - kal[1]) / a1;
      if(d2 <= -1.5 && d1 > d2 && bull1 && c1 > m[2].close) sig[53] = 1;
      else if(d2 >= 1.5 && d1 < d2 && bear1 && c1 < m[2].close) sig[53] = -1;
   }

   //--- 54 EQH / EQL breakout + retest, entry on the previous-candle break
   for(int q = 0; q + 1 < nsh; q++)
   {
      int j0 = sh[q], j1 = sh[q + 1];
      if(j0 < 5 || j1 > 45 || MathAbs(m[j0].high - m[j1].high) > 0.15 * a1) continue;
      double eq = MathMax(m[j0].high, m[j1].high);
      bool brk = false;
      for(int k = 3; k <= 10 && k < j0; k++) if(m[k].close > eq) { brk = true; break; }
      if(brk && l1 <= eq + 0.1 * a1 && l1 >= eq - 0.5 * a1 && c1 > m[2].high && bull1) sig[54] = 1;
      break;
   }
   if(sig[54] == 0)
      for(int q = 0; q + 1 < nsl; q++)
      {
         int j0 = sl[q], j1 = sl[q + 1];
         if(j0 < 5 || j1 > 45 || MathAbs(m[j0].low - m[j1].low) > 0.15 * a1) continue;
         double eq = MathMin(m[j0].low, m[j1].low);
         bool brk = false;
         for(int k = 3; k <= 10 && k < j0; k++) if(m[k].close < eq) { brk = true; break; }
         if(brk && h1 >= eq - 0.1 * a1 && h1 <= eq + 0.5 * a1 && c1 < m[2].low && bear1) sig[54] = -1;
         break;
      }
}

//+------------------------------------------------------------------+
//| v3.60 trend for the minute engine: 4 votes, 2-bar confirmation   |
//+------------------------------------------------------------------+
// market structure: HH + HL = +1, LH + LL = -1, else 0
int StructDir(ENUM_TIMEFRAMES tf)
{
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, tf, 0, 80, r) < 80) return 0;
   int sh[], sl[];
   if(SwingList(r, true, 3, 75, sh, 2) < 2 || SwingList(r, false, 3, 75, sl, 2) < 2) return 0;
   if(r[sh[0]].high > r[sh[1]].high && r[sl[0]].low > r[sl[1]].low) return 1;
   if(r[sh[0]].high < r[sh[1]].high && r[sl[0]].low < r[sl[1]].low) return -1;
   return 0;
}

// votes: H1 trend, M5 close vs M5 EMA21, M5 structure (HH/HL), M1 close vs a rising / falling EMA20.
// 2 or more votes one way = trend candidate; the trend turns only after 2 closed M1 bars in a row agree.
void UpdateTrend()
{
   int votes = g_H1Dir;
   g_M5Dir = 0;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, PERIOD_M5, 0, 120, r) == 120)
   {
      double e[];
      EmaSer(r, 21, e);
      if(r[1].close > e[1]) g_M5Dir = 1;
      else if(r[1].close < e[1]) g_M5Dir = -1;
   }
   votes += g_M5Dir;
   votes += StructDir(PERIOD_M5);
   double em[];
   ArraySetAsSeries(em, true);
   double c1 = iClose(_Symbol, TF_ENTRY, 1), o1 = iOpen(_Symbol, TF_ENTRY, 1);
   if(CopyBuffer(hE20, 0, 1, 4, em) == 4 && c1 > 0.0)
   {
      if(c1 > em[0] && em[0] > em[3]) votes += 1;
      else if(c1 < em[0] && em[0] < em[3]) votes -= 1;
   }
   g_TrendVotes = votes;
   int cand = (votes >= 2) ? 1 : ((votes <= -2) ? -1 : 0);
   if(g_TrendT == 0)
   {
      int t = cand;
      if(t == 0) t = (votes > 0) ? 1 : ((votes < 0) ? -1 : 0);
      if(t == 0 && c1 > 0.0 && o1 > 0.0) t = (c1 > o1) ? 1 : ((c1 < o1) ? -1 : 0);
      g_TrendT = t;
      g_TrendCandN = 0;
      return;
   }
   if(cand == -g_TrendT)
   {
      g_TrendCandN++;
      if(g_TrendCandN >= 2)
      {
         g_TrendT = cand;
         g_TrendCandN = 0;
         g_TrendFlips++;
         Print(StringFormat("Trend turned %s (votes %+d)", g_TrendT > 0 ? "UP" : "DOWN", votes));
      }
   }
   else g_TrendCandN = 0;
}

// the M1 setups on the closed bar (index 1), both sides, no filter. false = data not ready
bool EvaluateM1(int &sig[])
{
   for(int s = 0; s < NSTRAT; s++) sig[s] = 0;
   MqlRates m[];
   ArraySetAsSeries(m, true);
   if(CopyRates(_Symbol, TF_ENTRY, 0, M1_BARS, m) < M1_BARS) return false;
   double ema[], rsi[];
   ArraySetAsSeries(ema, true);
   ArraySetAsSeries(rsi, true);
   if(CopyBuffer(hE20, 0, 0, 6, ema) != 6) return false;
   if(CopyBuffer(hRSI2, 0, 0, 4, rsi) != 4) return false;
   for(int i = 0; i < 6; i++) if(!MathIsValidNumber(ema[i]) || ema[i] <= 0.0) return false;
   for(int i = 0; i < 4; i++) if(!MathIsValidNumber(rsi[i])) return false;
   double a1 = BufVal(hATR1, 1);
   if(a1 <= 0.0) return false;

   double o1 = m[1].open, c1 = m[1].close, h1 = m[1].high, l1 = m[1].low;
   double rng1 = h1 - l1;
   bool bull1 = c1 > o1, bear1 = c1 < o1;

   //--- 1 Holy Grail: EMA20 tag on bar 2, break of its high / low on bar 1
   if(m[3].close > ema[3] && m[2].low <= ema[2] && m[2].close >= ema[2] - 0.2 * a1 && c1 > m[2].high) sig[1] = 1;
   else if(m[3].close < ema[3] && m[2].high >= ema[2] && m[2].close <= ema[2] + 0.2 * a1 && c1 < m[2].low) sig[1] = -1;

   //--- 2 Liquidity sweep + MSS
   {
      double swL = m[6].low, swH = m[6].high;
      for(int k = 7; k <= 25; k++) { swL = MathMin(swL, m[k].low); swH = MathMax(swH, m[k].high); }
      double minorH = m[2].high, minorL = m[2].low;
      for(int k = 3; k <= 5; k++) { minorH = MathMax(minorH, m[k].high); minorL = MathMin(minorL, m[k].low); }
      bool body = rng1 > 0.0 && MathAbs(c1 - o1) >= 0.5 * rng1;
      if(body && bull1 && c1 > minorH)
         for(int k = 2; k <= 5; k++) if(m[k].low < swL && m[k].close > swL) { sig[2] = 1; break; }
      if(sig[2] == 0 && body && bear1 && c1 < minorL)
         for(int k = 2; k <= 5; k++) if(m[k].high > swH && m[k].close < swH) { sig[2] = -1; break; }
   }

   //--- 3 FVG 50% retest of the most recent displacement candle (c1=i+1, c2=i, c3=i-1)
   for(int i = 3; i <= 12; i++)
   {
      double r2 = m[i].high - m[i].low;
      if(r2 < a1 || MathAbs(m[i].close - m[i].open) < 0.6 * r2) continue;
      if(m[i].close > m[i].open && m[i - 1].low > m[i + 1].high)
      {
         double gapLo = m[i + 1].high, ce = (m[i - 1].low + gapLo) / 2.0;
         bool alive = true;
         for(int k = 2; k <= i - 2; k++) if(m[k].close < gapLo) { alive = false; break; }
         if(alive && l1 <= ce && c1 > ce && bull1) sig[3] = 1;
         break;
      }
      if(m[i].close < m[i].open && m[i - 1].high < m[i + 1].low)
      {
         double gapHi = m[i + 1].low, ce = (m[i - 1].high + gapHi) / 2.0;
         bool alive = true;
         for(int k = 2; k <= i - 2; k++) if(m[k].close > gapHi) { alive = false; break; }
         if(alive && h1 >= ce && c1 < ce && bear1) sig[3] = -1;
         break;
      }
   }

   //--- 4 Bollinger squeeze release
   {
      double mid = 0.0, up = 0.0, dn = 0.0;
      if(BBAt(m, 1, mid, up, dn))
      {
         double w[];
         ArrayResize(w, 100);
         bool ok = true;
         for(int j = 2; j <= 101 && ok; j++)
         {
            double mm = 0.0, uu = 0.0, dd = 0.0;
            if(!BBAt(m, j, mm, uu, dd)) ok = false;
            else w[j - 2] = uu - dd;
         }
         if(ok)
         {
            double recent = w[0];
            for(int j = 1; j < 5; j++) recent = MathMin(recent, w[j]);
            int below = 0;
            for(int j = 0; j < 100; j++) if(w[j] < recent) below++;
            if(below <= 20)
            {
               if(c1 > up && bull1) sig[4] = 1;
               else if(c1 < dn && bear1) sig[4] = -1;
            }
         }
      }
   }

   //--- 5 Engulfing at EMA20
   {
      double o2 = m[2].open, c2 = m[2].close;
      if(bull1 && c2 < o2 && c1 >= o2 && o1 <= c2 && MathMin(l1, m[2].low) <= ema[1] + 0.3 * a1 && c1 > ema[1]) sig[5] = 1;
      else if(bear1 && c2 > o2 && c1 <= o2 && o1 >= c2 && MathMax(h1, m[2].high) >= ema[1] - 0.3 * a1 && c1 < ema[1]) sig[5] = -1;
   }

   //--- 6 RSI-2 dip / rip
   if(rsi[2] <= 10.0 && rsi[1] > rsi[2] && bull1) sig[6] = 1;
   else if(rsi[2] >= 90.0 && rsi[1] < rsi[2] && bear1) sig[6] = -1;

   //--- 7 Inside-bar breakout (mother = bar 3, inside = bar 2)
   if(m[2].high <= m[3].high && m[2].low >= m[3].low)
   {
      if(c1 > m[3].high) sig[7] = 1;
      else if(c1 < m[3].low) sig[7] = -1;
   }

   //--- 8..16 playbook scalps
   UpdateLevels();
   sig[8]  = SigORB(m[1], a1);
   sig[9]  = SigAsia(m[1]);
   sig[10] = SigPDSweep(m[1]);
   sig[11] = SigEQRaid(m, a1);
   sig[12] = SigSFP(m);
   sig[13] = SigPinLevel(m[1], a1);
   sig[14] = SigIFVG(m, a1);
   {
      double mid = 0.0, up = 0.0, dn = 0.0;
      if(BBAt(m, 1, mid, up, dn))
      {
         if(l1 < dn && c1 > dn && bull1) sig[15] = 1;          // Bollinger outer-band fade
         else if(h1 > up && c1 < up && bear1) sig[15] = -1;
      }
   }
   sig[16] = SigVWAP(m[1]);
   //--- 17..19 H1 trend: M1 candle closing with the H1 trend, one strategy per trend strength
   if(g_H1Dir != 0 && g_H1Str >= 1 && g_H1Str <= 3 && (c1 - o1) * g_H1Dir > 0.0)
      sig[H1_FIRST + g_H1Str - 1] = g_H1Dir;
   //--- 21..54 v3.60 scalps, 20 = the minute engine on paper (trend side every bar)
   EvaluateNew(m, a1, sig);
   sig[PULSE_STRAT] = g_TrendT;
   return true;
}


//+------------------------------------------------------------------+
//| Learning                                                         |
//+------------------------------------------------------------------+
string StratName(int s)
{
   switch(s)
   {
      case 0: return "TickBurst";
      case 1: return "HolyGrail";
      case 2: return "Sweep+MSS";
      case 3: return "FVG-CE";
      case 4: return "Squeeze";
      case 5: return "Engulf";
      case 6: return "RSI2";
      case 7: return "InsideBar";
      case 8: return "ORB-Retest";
      case 9: return "AsiaBreak";
      case 10: return "PDH/L-Sweep";
      case 11: return "EQ-Raid";
      case 12: return "SFP";
      case 13: return "Pin@Level";
      case 14: return "IFVG";
      case 15: return "BB-Fade";
      case 16: return "VWAP-2SD";
      case 17: return "H1Trend-1";
      case 18: return "H1Trend-2";
      case 19: return "H1Trend-3";
      case 20: return "TrendPulse";
      case 21: return "EMA8/21-X";
      case 22: return "TripleEMA";
      case 23: return "HullTurn";
      case 24: return "Supertrend";
      case 25: return "ADX25-Cont";
      case 26: return "Donchian20";
      case 27: return "NR7";
      case 28: return "FailBreak";
      case 29: return "ATR-Expand";
      case 30: return "OB-Touch";
      case 31: return "DoubleTB";
      case 32: return "RSI-Div";
      case 33: return "StochRSI";
      case 34: return "Connors";
      case 35: return "Z-Score";
      case 36: return "ChopFade";
      case 37: return "MFI-Snap";
      case 38: return "WillR-Hook";
      case 39: return "RSI+BB";
      case 40: return "Fib78.6";
      case 41: return "ClimaxVol";
      case 42: return "Overlap-Exh";
      case 43: return "LondonFix";
      case 44: return "OB+FVG";
      case 45: return "Breaker";
      case 46: return "CHoCH";
      case 47: return "BOS-Golden";
      case 48: return "Sweep+IOFED";
      case 49: return "3-Drive";
      case 50: return "Judas";
      case 51: return "RoundBreak";
      case 52: return "VA-80";
      case 53: return "Kalman";
      case 54: return "EQ-Retest";
   }
   return "?";
}

string CtxName(int c) { return ((c / 2 == 0) ? "with bias" : "vs bias") + string((c % 2 == 0) ? ", trend" : ", chop"); }

string ArmName(int arm) { return StratName(ARM_STRAT(arm)) + " (" + CtxName(arm % 4) + ")"; }

// context: with / against the big bias (D1-3D-W1), trend / chop regime
int ArmOf(int strat, int dir) { return strat * 4 + ((g_Bias != 0 && dir == g_Bias) ? 0 : 2) + ((g_Regime == 1) ? 0 : 1); }

string LKey(int arm, string k) { return GVKey("T" + IntegerToString(arm) + k); }   // "T" = v3.10 learning
string SKey(int st, string k)  { return GVKey("U" + IntegerToString(st) + k); }

double GVGet(string k, double def)
{
   if(!GlobalVariableCheck(k)) return def;
   double v = GlobalVariableGet(k);
   return MathIsValidNumber(v) ? v : def;
}

void LoadLearning()
{
   for(int a = 0; a < NARMS; a++)
   {
      g_LN[a] = GlobalVariableCheck(LKey(a, "n")) ? GlobalVariableGet(LKey(a, "n")) : 0.0;
      g_LR[a] = GlobalVariableCheck(LKey(a, "r")) ? GlobalVariableGet(LKey(a, "r")) : 0.0;
      g_LM[a] = GlobalVariableCheck(LKey(a, "m")) ? GlobalVariableGet(LKey(a, "m")) : L_MFE_INIT;
      if(!MathIsValidNumber(g_LN[a]) || g_LN[a] < 0.0) g_LN[a] = 0.0;
      if(!MathIsValidNumber(g_LR[a])) g_LR[a] = 0.0;
      if(!MathIsValidNumber(g_LM[a]) || g_LM[a] <= 0.0) g_LM[a] = L_MFE_INIT;
      g_LS[a] = GVGet(LKey(a, "s"), 0.0);
      g_RN[a] = MathMax(0.0, GVGet(LKey(a, "Rn"), 0.0));
      g_RS[a] = GVGet(LKey(a, "Rs"), 0.0);
      g_RK[a] = (int)MathMax(0.0, GVGet(LKey(a, "Rk"), 0.0));
      g_RBench[a] = (datetime)(long)MathMax(0.0, GVGet(LKey(a, "Rb"), 0.0));
      g_LQ[a] = MathMax(0.0, GVGet(LKey(a, "q"), 0.0));
      g_LossArmMs[a] = 0;
      g_VBar[a] = 0;
   }
   for(int st = 0; st < NSTRAT; st++)
   {
      g_SN[st]    = MathMax(0.0, GVGet(SKey(st, "n"), 0.0));
      g_SR[st]    = GVGet(SKey(st, "r"), 0.0);
      g_SW[st]    = MathMax(0.0, GVGet(SKey(st, "w"), 0.0));
      g_SSum[st]  = GVGet(SKey(st, "s"), 0.0);
      g_SPeak[st] = GVGet(SKey(st, "p"), 0.0);
      g_SMaxDD[st] = MathMax(0.0, GVGet(SKey(st, "d"), 0.0));
   }
   for(int v = 0; v < MAX_SHADOW; v++) g_VOn[v] = false;
}

void SaveStrat(int st)
{
   GlobalVariableSet(SKey(st, "n"), g_SN[st]);
   GlobalVariableSet(SKey(st, "r"), g_SR[st]);
   GlobalVariableSet(SKey(st, "w"), g_SW[st]);
   GlobalVariableSet(SKey(st, "s"), g_SSum[st]);
   GlobalVariableSet(SKey(st, "p"), g_SPeak[st]);
   GlobalVariableSet(SKey(st, "d"), g_SMaxDD[st]);
}

void SaveArm(int a)
{
   GlobalVariableSet(LKey(a, "n"), g_LN[a]);
   GlobalVariableSet(LKey(a, "r"), g_LR[a]);
   GlobalVariableSet(LKey(a, "m"), g_LM[a]);
   GlobalVariableSet(LKey(a, "s"), g_LS[a]);
   GlobalVariableSet(LKey(a, "q"), g_LQ[a]);
}

// an arm trades real money only after it proved itself on paper
// strategy average over ALL its paper trades (R)
double StratAvg(int st) { return (g_SN[st] > 0.0) ? g_SSum[st] / g_SN[st] : 0.0; }

// arm score: its own all-time average, pulled toward its strategy average until it has its own trades
double ArmScore(int a)
{
   return (g_LS[a] + L_SHRINK_K * StratAvg(ARM_STRAT(a))) / (g_LN[a] + L_SHRINK_K);
}

// proof test: the score must stay above 0 even after taking off one standard error
double ArmLower(int a)
{
   double n = g_LN[a];
   if(n < 2.0) return -DBL_MAX;
   double mean = g_LS[a] / n;
   double var = MathMax(0.0, g_LQ[a] / n - mean * mean) * n / (n - 1.0);
   double sd = MathMax(L_SD_FLOOR, MathSqrt(var));
   return ArmScore(a) - sd / MathSqrt(n);
}

double WinPct(int st) { return (g_SN[st] > 0.0) ? 100.0 * g_SW[st] / g_SN[st] : 0.0; }

// LIVE = proven on paper: enough trades, all-time score >= +0.20, proof test > 0, and still positive lately
bool ArmLive(int a)
{
   return g_SN[ARM_STRAT(a)] >= L_MIN_N && g_LN[a] >= L_ARM_MIN_N &&
          ArmScore(a) >= L_LIVE_R && ArmLower(a) > 0.0 && g_LR[a] > 0.0;
}

// arm taken off REAL money for a while by its real results (paper learning goes on)
bool ArmBenched(int a) { return a >= 0 && a < NARMS && TimeCurrent() < g_RBench[a]; }

void SaveReal(int a)
{
   GlobalVariableSet(LKey(a, "Rn"), g_RN[a]);
   GlobalVariableSet(LKey(a, "Rs"), g_RS[a]);
   GlobalVariableSet(LKey(a, "Rk"), (double)g_RK[a]);
   GlobalVariableSet(LKey(a, "Rb"), (double)(long)g_RBench[a]);
}

// real basket result of arm a, in R
void RealUpdate(int a, double r)
{
   if(a < 0 || a >= NARMS || !MathIsValidNumber(r)) return;
   r = MathMax(-10.0, MathMin(20.0, r));
   g_RN[a] += 1.0;
   g_RS[a] += r;
   g_RK[a] = (r < 0.0) ? g_RK[a] + 1 : 0;
   if(ARM_STRAT(a) == PULSE_STRAT) { g_RK[a] = 0; g_RN[a] = 0.0; g_RS[a] = 0.0; SaveReal(a); return; }   // the minute engine is never benched
   if(g_RK[a] >= REAL_STREAK)
   {
      g_RBench[a] = TimeCurrent() + 3600;
      g_RK[a] = 0;
      Print(StringFormat("Protection: %s lost %d real trades in a row -> paper only for 60 min", ArmName(a), REAL_STREAK));
   }
   if(g_RN[a] >= REAL_DRIFT_N)
   {
      if(g_RS[a] < 0.0)
      {
         g_RBench[a] = TimeCurrent() + 4 * 3600;
         Print(StringFormat("Protection: %s real average %.2fR after %.0f trades (paper said better) -> paper only for 4 h",
                            ArmName(a), g_RS[a] / g_RN[a], g_RN[a]));
      }
      g_RN[a] = 0.0;
      g_RS[a] = 0.0;
   }
   SaveReal(a);
}

// money one order loses (account currency) for a price move of dist
double MoneyPerLot(double dist, double lot)
{
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tv <= 0.0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(ts <= 0.0 || tv <= 0.0 || dist <= 0.0) return 0.0;
   return dist / ts * tv * lot;
}

// own positions outside the locks (the trading basket)
int CountBasket()
{
   int n = 0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(IsMine() && !IsParked(tk)) n++;
   }
   return n;
}

// room for new basket orders: the EA cap for the basket, the broker limit for all positions
int BasketRoom()
{
   int all = CountMine(), bk = CountBasket();
   int room = STACK_POS_CAP - bk;
   long lim = AccountInfoInteger(ACCOUNT_LIMIT_ORDERS);
   if(lim > 0) room = MathMin(room, (int)(lim - 2) - all);
   return room;
}

// orders for one signal: more only where the paper proof is stronger, trimmed by the risk budget
int StackCount(int arm, double riskDist, double riskPct, double lot)
{
   if(arm < 0 || arm >= NARMS) return 1;
   double sc = ArmScore(arm);
   int n = (sc >= 0.8) ? STACK_MAX : ((sc >= 0.5) ? 6 : ((sc >= 0.3) ? 3 : 1));
   if(g_DayGuard) n = 1;
   if(g_RN[arm] >= 3.0 && g_RS[arm] < 0.0) n = 1;            // real results lagging: no stacking
   double per = MoneyPerLot(riskDist, lot);
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(per > 0.0 && eq > 0.0)
   {
      int byRisk = (int)MathFloor(eq * riskPct / 100.0 / per);
      if(byRisk < n) n = MathMax(1, byRisk);
   }
   int room = BasketRoom();
   if(g_Netting) room = n;
   if(room < n) n = room;
   return n;
}

int ArmIsH1(int a) { int st = ARM_STRAT(a); return (st >= H1_FIRST && st < H1_FIRST + 3) ? 1 : 0; }

void LearnUpdate(int a, double r, double mfe)
{
   if(a < 0 || a >= NARMS) return;
   r = MathMax(-5.0, MathMin(10.0, r));
   bool was = ArmLive(a);
   g_LN[a] += 1.0;
   g_LR[a] = (g_LN[a] <= 1.0) ? r : (1.0 - L_ALPHA) * g_LR[a] + L_ALPHA * r;
   g_LS[a] += r;
   g_LQ[a] += r * r;
   if(mfe > 0.0) g_LM[a] = (1.0 - L_ALPHA) * g_LM[a] + L_ALPHA * MathMin(20.0, mfe);
   SaveArm(a);
   int st = ARM_STRAT(a);
   g_SN[st] += 1.0;
   g_SR[st] = (g_SN[st] <= 1.0) ? r : (1.0 - L_ALPHA) * g_SR[st] + L_ALPHA * r;
   if(r > 0.0) g_SW[st] += 1.0;
   g_SSum[st] += r;
   if(g_SSum[st] > g_SPeak[st]) g_SPeak[st] = g_SSum[st];
   g_SMaxDD[st] = MathMax(g_SMaxDD[st], g_SPeak[st] - g_SSum[st]);
   SaveStrat(st);
   g_ShadowDone++;
   bool now = ArmLive(a);
   if(now != was)
      Print(StringFormat("Learning: %s is now %s (score %+.2f after %.0f paper trades)", ArmName(a),
                         now ? "LIVE" : "back on TEST", ArmScore(a), g_LN[a]));
}

// smart trail: with the H1 trend, phase 2 trails behind the last M1 swing (room to run), never looser than 3u
double SmartTrail(int d, double tr, double best, double u)
{
   if(g_H1Dir != d) return tr;
   if(d > 0 && g_SwLo > 0.0) return MathMax(best - SWING_MAX_U * u, MathMin(tr, g_SwLo - SWING_BUF_U * u));
   if(d < 0 && g_SwHi > 0.0) return MathMin(best + SWING_MAX_U * u, MathMax(tr, g_SwHi + SWING_BUF_U * u));
   return tr;
}

void UpdateSwing()
{
   datetime b = iTime(_Symbol, TF_ENTRY, 0);
   if(b == 0 || b == g_SwBar) return;
   double lo = 0.0, hi = 0.0;
   for(int k = 1; k <= 3; k++)
   {
      double l = iLow(_Symbol, TF_ENTRY, k), h = iHigh(_Symbol, TF_ENTRY, k);
      if(l <= 0.0 || h <= 0.0) return;
      if(lo <= 0.0 || l < lo) lo = l;
      if(h > hi) hi = h;
   }
   g_SwLo = lo; g_SwHi = hi; g_SwBar = b;
}

// open a paper trade for this arm (one at a time per arm)
void ShadowOpen(int a, int dir, double u, long now)
{
   if(a < 0 || a >= NARMS || dir == 0 || u <= 0.0) return;
   if(ARM_STRAT(a) > 0)
   {
      datetime bar = iTime(_Symbol, TF_ENTRY, 0);
      if(g_VBar[a] == bar) return;
      g_VBar[a] = bar;
   }
   int freeSlot = -1;
   for(int v = 0; v < MAX_SHADOW; v++)
   {
      if(g_VOn[v] && g_VArm[v] == a) return;
      if(!g_VOn[v] && freeSlot < 0) freeSlot = v;
   }
   if(freeSlot < 0) return;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0) return;
   int v = freeSlot;
   g_VOn[v] = true; g_VArm[v] = a; g_VDir[v] = dir; g_VPhase[v] = 1; g_VU[v] = u; g_VLine[v] = 0.0;
   g_VEntry[v] = (dir > 0) ? ask : bid;                 // pays the spread like a real trade
   g_VBest[v]  = (dir > 0) ? bid : ask;
   g_VMs[v] = now;
}

// manage paper trades with the same exits as the real basket (no pyramid)
void ShadowManage(long now)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0) return;
   for(int v = 0; v < MAX_SHADOW; v++)
   {
      if(!g_VOn[v]) continue;
      int d = g_VDir[v], a = g_VArm[v];
      double u = g_VU[v], e = g_VEntry[v];
      double px = (d > 0) ? bid : ask;
      if(d > 0 && bid > g_VBest[v]) g_VBest[v] = bid;
      if(d < 0 && ask < g_VBest[v]) g_VBest[v] = ask;
      double fav = (d > 0) ? g_VBest[v] - e : e - g_VBest[v];
      if(g_VPhase[v] == 1 && fav >= TRAIL_START_U * u) g_VPhase[v] = 2;
      if(g_VPhase[v] == 2 && fav >= MathMax(LOCK_MIN_U, LOCK_MFE * g_LM[a]) * u) g_VPhase[v] = 3;
      bool close = false;
      if(g_VPhase[v] >= 2)
      {
         double be = e + d * BE_LOCK_U * u;
         double tr = g_VBest[v] - d * ((g_VPhase[v] == 3) ? LOCK_TRAIL_U : TRAIL_U) * u;
         if(g_VPhase[v] == 2) tr = SmartTrail(d, tr, g_VBest[v], u);
         double cand = (d > 0) ? MathMax(be, tr) : MathMin(be, tr);
         if(g_VLine[v] <= 0.0 || (d > 0 && cand > g_VLine[v]) || (d < 0 && cand < g_VLine[v])) g_VLine[v] = cand;
         if((d > 0 && px <= g_VLine[v]) || (d < 0 && px >= g_VLine[v])) close = true;
      }
      else
      {
         double stop = e - d * STOP_U * u;
         if((d > 0 && px <= stop) || (d < 0 && px >= stop)) close = true;
         long held = (now - g_VMs[v]) / 1000;
         bool tick = (ARM_STRAT(a) == 0);
         double res = (d > 0) ? px - e : e - px;
         if(held >= (tick ? TIME_PROFIT_S : M1_TIME_PROFIT_S) && res >= TIME_PROFIT_MIN_U * u) close = true;
         if(held >= (tick ? TIME_MAX_S : M1_TIME_MAX_S) && res > 0.0) close = true;   // profit-only exit, like real
      }
      if(close)
      {
         double res = (d > 0) ? px - e : e - px;
         LearnUpdate(a, res / u, fav / u);
         g_VOn[v] = false;
      }
   }
}

// record the result of the real basket that is being closed (stats + short pause for that arm)
void LearnFromClose(double pnl)
{
   if(g_Dir == 0) return;
   int a = g_Arm;
   if(a >= 0 && a < NARMS && pnl + g_Booked < 0.0) g_LossArmMs[a] = NowMs();
   int cnt, d; double lots, p, avg, fp, lp; bool mx;
   GetBasket(cnt, d, lots, p, avg, fp, lp, mx);
   double perU = MoneyPerLot(g_EntryA, 1.0);                          // money per 1.0 lot per unit
   double all = pnl + g_Booked, allLots = lots + g_BookedLots;          // partial bookings count too
   if(allLots > 0.0 && perU > 0.0) RealUpdate(a, all / (allLots * perU));
   if(all >= 0.0) g_Wins++; else g_Losses++;
}

// every signal goes to paper; the real signal is the best LIVE arm
void PickSignal(int tickSig, long now)
{
   g_Sig = 0;
   g_SigArm = -1;
   double bestScore = -DBL_MAX;
   for(int s = 0; s < NSTRAT; s++)
   {
      int d = (s == 0) ? tickSig : g_M1Sig[s];
      if(d == 0) continue;
      int a = ArmOf(s, d);
      ShadowOpen(a, d, (s == 0) ? UnitU() : UnitM1(), now);
      if(s == PULSE_STRAT) continue;                      // the minute engine trades by itself
      if(g_TrendT != 0 && d != g_TrendT) continue;        // real money only with the trend (paper: both sides)
      if(!ArmLive(a) || ArmBenched(a)) continue;
      if(g_LossArmMs[a] > 0 && now - g_LossArmMs[a] < LOSS_PAUSE_MS) continue;
      double sc = ArmScore(a) + ((s > 0) ? 0.001 : 0.0);  // tie: prefer the M1 setup
      if(sc > bestScore) { bestScore = sc; g_Sig = d; g_SigArm = a; }
   }
}

//+------------------------------------------------------------------+
//| CSV report: MQL5/Files/HFX_<symbol>_<magic>.csv (every 15 min)   |
//+------------------------------------------------------------------+
void WriteReport()
{
   g_LastReport = TimeCurrent();
   if(MQLInfoInteger(MQL_OPTIMIZATION)) return;
   string fn = "HFX_" + _Symbol + "_" + IntegerToString((long)g_Magic) + ".csv";
   int h = FileOpen(fn, FILE_WRITE | FILE_TXT | FILE_ANSI);
   if(h == INVALID_HANDLE) return;
   FileWriteString(h, "strategy,paper_trades,win_pct,avg_R,recent_R,total_R,max_dd_R,live_contexts,real_trades_window,real_avg_R,"
                      "with_bias_trend,with_bias_chop,vs_bias_trend,vs_bias_chop\r\n");
   for(int st = 0; st < NSTRAT; st++)
   {
      int nl = 0;
      string ctx = "";
      for(int c = 0; c < 4; c++)
      {
         int a = st * 4 + c;
         if(ArmLive(a)) nl++;
         ctx += StringFormat(",%d trades %.2fR %s", (int)g_LN[a], ArmScore(a), ArmLive(a) ? "LIVE" : "test");
      }
      double rn = 0.0, rs = 0.0;
      for(int c = 0; c < 4; c++) { rn += g_RN[st * 4 + c]; rs += g_RS[st * 4 + c]; }
      FileWriteString(h, StringFormat("%s,%d,%.1f,%.3f,%.3f,%.2f,%.2f,%d,%d,%.3f%s\r\n", StratName(st), (int)g_SN[st], WinPct(st),
                                      StratAvg(st), g_SR[st], g_SSum[st], g_SMaxDD[st], nl, (int)rn, (rn > 0.0) ? rs / rn : 0.0, ctx));
   }
   FileClose(h);
}



//+------------------------------------------------------------------+
//| Orders                                                           |
//+------------------------------------------------------------------+
// martingale: a losing basket steps the next lot up (x1.5, max 4 steps); a win steps it down one,
// or straight back to x1 when no locked loss is left
void MgAfterBasket(double result)
{
   if(result < 0.0) g_MgStep = MathMin(MG_MAX_STEP, g_MgStep + 1);
   else if(g_PkN == 0) g_MgStep = 0;
   else g_MgStep = MathMax(0, g_MgStep - 1);
   SavePool();
}

double MgLot()
{
   return NormLot(BaseLot() * MathPow(MG_MULT, g_MgStep));
}

void PoolAdd(double money, string why)
{
   if(money <= 0.0 || !MathIsValidNumber(money)) return;
   g_Pool += money;
   SavePool();
   g_LastRecov = StringFormat("+%.2f to pool (%s)", money, why);
}

bool CloseRecentlySent(ulong tk)
{
   int n = ArraySize(g_CloseTk);
   for(int i = 0; i < n; i++)
      if(g_CloseTk[i] == tk) return (TimeCurrent() - g_CloseAt[i] < CLOSE_RETRY_SEC);
   return false;
}

void MarkCloseSent(ulong tk)
{
   int n = ArraySize(g_CloseTk);
   for(int i = 0; i < n; i++)
      if(g_CloseTk[i] == tk) { g_CloseAt[i] = TimeCurrent(); return; }
   if(ArrayResize(g_CloseTk, n + 1) != n + 1) return;
   if(ArrayResize(g_CloseAt, n + 1) != n + 1) { ArrayResize(g_CloseTk, n); return; }
   g_CloseTk[n] = tk;
   g_CloseAt[n] = TimeCurrent();
}

void CloseAll(string reason, double pnl)
{
   if(!g_Closing)
   {
      g_LastClose = StringFormat("%s (%.2f)", reason, pnl);
      if(g_Booked != 0.0)
         Print("Basket close: ", reason, StringFormat(" | P/L %.2f (booked before %+.2f, trade total %+.2f)", pnl, g_Booked, pnl + g_Booked));
      else
         Print("Basket close: ", reason, StringFormat(" | P/L %.2f", pnl));
      LearnFromClose(pnl);
      g_LastCloseMs = NowMs();
      if(pnl > 0.0 && g_PkN > 0) PoolAdd(pnl, reason);
      if(pnl < 0.0 && g_Pool > 0.0) { g_Pool = MathMax(0.0, g_Pool + pnl); }   // a realised loss uses pool money
      MgAfterBasket(pnl + g_Booked);
   }
   g_Closing = true;
   g_Status  = "CLOSING: " + reason;
   if(!IsCloseAllowed()) { g_Status = "WAIT: CLOSE BLOCKED (" + reason + ")"; return; }
   if(!InTradeSession()) { g_Status = "WAIT: MARKET CLOSED (" + reason + ")"; return; }
   g_Trade.SetDeviationInPoints(DevPoints());
   ConfigureTradeFilling();
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(!IsMine() || IsParked(tk)) continue;
      if(CloseRecentlySent(tk)) continue;
      MarkCloseSent(tk);
      bool closed = g_Trade.PositionClose(tk, DevPoints());
      g_LastOrderMs = NowMs();
      if(g_Trade.ResultRetcode() == TRADE_RETCODE_TOO_MANY_REQUESTS) g_BusyUntil = g_LastOrderMs + BUSY_PAUSE_MS;
      if(g_Trade.ResultRetcode() == TRADE_RETCODE_INVALID_FILL) { RotateFilling(); ConfigureTradeFilling(); }
      if(!closed)
      {
         Print("Close failed ", tk, " | ", g_Trade.ResultRetcode(), " ", g_Trade.ResultRetcodeDescription());
         if(g_Trade.ResultRetcode() == TRADE_RETCODE_MARKET_CLOSED) break;
      }
   }
}

// closes vol of position tk (all of it when vol covers it); true when sent and filled
bool ClosePosVol(ulong tk, double vol)
{
   if(!PositionSelectByTicket(tk)) return false;
   double v = PositionGetDouble(POSITION_VOLUME);
   g_Trade.SetDeviationInPoints(DevPoints());
   ConfigureTradeFilling();
   bool ok = (vol >= v - 1e-9) ? g_Trade.PositionClose(tk, DevPoints())
                               : g_Trade.PositionClosePartial(tk, NormalizeDouble(vol, LotDigits()), DevPoints());
   uint rc = g_Trade.ResultRetcode();
   g_LastOrderMs = NowMs();
   if(rc == TRADE_RETCODE_TOO_MANY_REQUESTS) g_BusyUntil = g_LastOrderMs + BUSY_PAUSE_MS;
   if(rc == TRADE_RETCODE_INVALID_FILL) RotateFilling();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL && rc != TRADE_RETCODE_PLACED))
   {
      Print("Close failed ", tk, " | ", rc, " ", g_Trade.ResultRetcodeDescription());
      return false;
   }
   if(vol >= v - 1e-9)                                     // fully closed: a parked ticket leaves the list next tick
      for(int i = 0; i < g_PkN; i++) if(g_PkTk[i] == tk) g_PkMiss[i] = 1;
   return true;
}

// emergency: close every own position, parked ones too (max daily DD, stop-out guard)
void CloseEverything(string reason)
{
   if(TimeCurrent() - g_EvPrint >= 10) { Print("Close everything (locks too): ", reason); g_EvPrint = TimeCurrent(); }
   g_Status = "CLOSING ALL: " + reason;
   if(!IsCloseAllowed() || !InTradeSession()) return;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(!IsMine()) continue;
      if(CloseRecentlySent(tk)) continue;
      MarkCloseSent(tk);
      ClosePosVol(tk, 1e9);
   }
}

bool VolumeLimitAllows(double addLot)
{
   double lim = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);
   if(lim <= 0.0) return true;
   double cur = 0.0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      cur += PositionGetDouble(POSITION_VOLUME);
   }
   return cur + addLot <= lim + 1e-9;
}

// real orders opened in the current M1 bar (the minute engine needs 3)
void NoteOrder()
{
   datetime b = iTime(_Symbol, TF_ENTRY, 0);
   if(b != g_MinBar) { g_MinBar = b; g_MinOrders = 0; }
   g_MinOrders++;
}

int MinOrders()
{
   datetime b = iTime(_Symbol, TF_ENTRY, 0);
   return (b != 0 && b == g_MinBar) ? g_MinOrders : 0;
}

// volatility lot (CTA style): calm market -> bigger, fast market -> smaller (ATR 120-bar average / ATR now, 0.5..1.5)
double VolFactor()
{
   datetime b = iTime(_Symbol, TF_ENTRY, 0);
   if(b != 0 && b == g_VolBar) return g_VolF;
   double a[];
   ArraySetAsSeries(a, true);
   int got = CopyBuffer(hATR1, 0, 1, 120, a);
   if(got < 30) return 1.0;
   double s = 0.0;
   int c = 0;
   for(int i = 0; i < got; i++) if(MathIsValidNumber(a[i]) && a[i] > 0.0) { s += a[i]; c++; }
   if(c < 30 || !MathIsValidNumber(a[0]) || a[0] <= 0.0) return 1.0;
   g_VolF = MathMax(0.5, MathMin(1.5, (s / c) / a[0]));
   g_VolBar = b;
   return g_VolF;
}

// half Kelly from the arm's paper trades (mean / variance of R), as a lot factor 0.5..1.5; 1 until 10 trades
double KellyFactor(int a)
{
   if(a < 0 || a >= NARMS || g_LN[a] < L_ARM_MIN_N) return 1.0;
   double n = g_LN[a], mu = g_LS[a] / n;
   double var = MathMax(L_SD_FLOOR * L_SD_FLOOR, g_LQ[a] / n - mu * mu);
   double k = 0.5 * mu / var;
   return MathMax(0.5, MathMin(1.5, k / KELLY_REF));
}

// symbols this EA family trades right now (for the account risk budget), at least 1
int HfxSymbols()
{
   string seen[];
   int c = 0;
   bool me = false;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      long mg = PositionGetInteger(POSITION_MAGIC);
      if(mg < 710000 || mg >= 800000 || StringFind(PositionGetString(POSITION_COMMENT), EA_TAG) != 0) continue;
      string s = PositionGetString(POSITION_SYMBOL);
      bool dup = false;
      for(int k = 0; k < c; k++) if(seen[k] == s) { dup = true; break; }
      if(dup) continue;
      if(ArrayResize(seen, c + 1) != c + 1) break;
      seen[c++] = s;
      if(s == _Symbol) me = true;
   }
   return MathMax(1, c + (me ? 0 : 1));
}

double BasketLots()
{
   double v = 0.0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(IsMine() && !IsParked(tk)) v += PositionGetDouble(POSITION_VOLUME);
   }
   return v;
}

// account risk budget: open basket + new order may lose at most 3% of equity (split between the symbols
// traded) at the 2u stop. Above it the new order gets a SMALLER lot (broker minimum at least): never skipped.
double Throttle(double lot, double u)
{
   g_ThrF = 1.0;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY), per1 = MoneyPerLot(STOP_U * u, 1.0);
   if(eq <= 0.0 || per1 <= 0.0 || lot <= 0.0) return lot;
   double budget = eq * RISK_BUDGET_PCT / 100.0 / HfxSymbols();
   double mx = (budget - per1 * BasketLots()) / per1;
   if(lot <= mx) return lot;
   double nl = NormLot(MathMax(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), mx));
   if(nl > lot) nl = lot;
   g_ThrF = nl / lot;
   return nl;
}

// send the fixed lot (split at the broker maximum); true if anything was filled
bool SendLot(int dir, string tag, double lotIn)
{
   double lot = (lotIn > 0.0) ? NormLot(lotIn) : BaseLot();
   double mx  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(mx <= 0.0) mx = lot;
   ENUM_ORDER_TYPE type = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double price = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(price <= 0.0) { g_Status = "WAIT: NO PRICE"; return false; }
   if(!VolumeLimitAllows(lot)) { g_Status = "SKIP: BROKER VOLUME LIMIT"; return false; }
   double margin = 0.0;
   if(OrderCalcMargin(type, _Symbol, lot, price, margin))
   {
      if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.98)
      {
         g_Status = "SKIP: NOT ENOUGH FREE MARGIN";
         return false;
      }
      // the stop-out guard would close it at once: skip instead of paying the spread for nothing
      double usedAfter = AccountInfoDouble(ACCOUNT_MARGIN) + margin;
      if(usedAfter > 0.0 && AccountInfoDouble(ACCOUNT_EQUITY) / usedAfter * 100.0 < GuardLevel() * 1.3)
      {
         g_Status = "SKIP: LOT TOO BIG FOR THIS ACCOUNT";
         return false;
      }
   }
   g_Trade.SetDeviationInPoints(DevPoints());
   ConfigureTradeFilling();
   g_SendFail = false;
   string cmt = EA_TAG + " " + tag;
   double left = lot, step = LotStep();
   bool any = false;
   int guard = 0;
   while(left >= SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN) - 1e-9 && guard < 50)
   {
      guard++;
      double v = MathMin(left, mx);
      v = NormalizeDouble(MathFloor(v / step + 1e-9) * step, LotDigits());
      if(v <= 0.0) break;
      bool ok = (dir > 0) ? g_Trade.Buy(v, _Symbol, 0.0, 0.0, 0.0, cmt)
                          : g_Trade.Sell(v, _Symbol, 0.0, 0.0, 0.0, cmt);
      uint rc = g_Trade.ResultRetcode();
      g_LastOrderMs = NowMs();
      if(rc == TRADE_RETCODE_TOO_MANY_REQUESTS) g_BusyUntil = g_LastOrderMs + BUSY_PAUSE_MS;
      if(rc == TRADE_RETCODE_INVALID_FILL) RotateFilling();
      if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL && rc != TRADE_RETCODE_PLACED))
      {
         g_SendFail = true;
         Print("Order failed (", tag, ") | ", rc, " ", g_Trade.ResultRetcodeDescription());
         g_Status = "ORDER FAILED: " + g_Trade.ResultRetcodeDescription();
         break;
      }
      any = true;
      left = NormalizeDouble(left - v, LotDigits());
   }
   if(any) NoteOrder();
   return any;
}

// one order of lot fits the free margin and keeps the margin level clear of the stop-out guard
bool MarginFits(int dir, double lot)
{
   ENUM_ORDER_TYPE type = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double price = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double m = 0.0;
   if(price <= 0.0 || !OrderCalcMargin(type, _Symbol, lot, price, m)) return true;   // unknown: SendLot decides
   if(m > AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.98) return false;
   double used = AccountInfoDouble(ACCOUNT_MARGIN) + m;
   return !(used > 0.0 && AccountInfoDouble(ACCOUNT_EQUITY) / used * 100.0 < GuardLevel() * 1.3);
}

// send n orders of the fixed lot, stop at the first failure. Returns the number filled
int SendStack(int dir, string tag, int n, double lot)
{
   int done = 0;
   for(int i = 0; i < n; i++)
   {
      int before = CountMine();
      bool ok = SendLot(dir, (n > 1) ? tag + " " + IntegerToString(i + 1) : tag, lot);
      if(!ok && !g_Netting && CountMine() > before) ok = true;
      if(!ok) break;
      done++;
      if(g_SendFail || g_BusyUntil > NowMs()) break;     // price moved or broker busy: stop the burst
   }
   return done;
}



bool OrderPaceOk(long now)
{
   if(now < g_BusyUntil) { g_Status = "PAUSE: broker said too many requests"; return false; }
   return (now - g_LastOrderMs >= ORDER_GAP_MS);
}

//+------------------------------------------------------------------+
//| Recovery model                                                   |
//+------------------------------------------------------------------+
// lock the losing basket with an opposite order of the same volume: the loss stops growing.
// false = cannot lock (netting account, 5 locks already, trading off, nothing filled)
bool HedgeLock(string reason, double pnl)
{
   if(g_Netting || g_Dir == 0) return false;
   if(GroupCount() >= MAX_LOCKS) return false;
   if(!IsOpenAllowed() || !InTradeSession() || NowMs() < g_BusyUntil) return false;
   ulong  tks[];
   double vol = 0.0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(!IsMine() || IsParked(tk)) continue;
      int n = ArraySize(tks);
      if(ArrayResize(tks, n + 1) != n + 1) return false;
      tks[n] = tk;
      vol += PositionGetDouble(POSITION_VOLUME);
   }
   double mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), step = LotStep(), mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(mx <= 0.0) mx = vol;
   if(vol <= 0.0 || g_PkN + ArraySize(tks) + (int)MathCeil(vol / mx) + 2 > MAX_PARK) return false;
   // margin budget: a lock must leave room for new trades, or the pool never gets new profit (frozen account)
   {
      ENUM_ORDER_TYPE ht = (g_Dir > 0) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
      double hpx = (g_Dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double hm = 0.0, eqL = AccountInfoDouble(ACCOUNT_EQUITY);
      if(hpx > 0.0 && eqL > 0.0 && OrderCalcMargin(ht, _Symbol, vol, hpx, hm) &&
         AccountInfoDouble(ACCOUNT_MARGIN) + hm > eqL * LOCK_MARGIN_PCT / 100.0)
      {
         Print(StringFormat("No lock (%s): margin after the lock %.2f would be above %.0f%% of equity %.2f",
                            reason, AccountInfoDouble(ACCOUNT_MARGIN) + hm, LOCK_MARGIN_PCT, eqL));
         g_LastRecov = "no lock: margin budget";
         return false;
      }
      double vlim = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);   // broker volume limit: keep half free
      if(vlim > 0.0 && !VolumeLimitAllows(vol + vlim * LOCK_MARGIN_PCT / 100.0))
      {
         Print(StringFormat("No lock (%s): the broker volume limit %.2f would be more than half used", reason, vlim));
         g_LastRecov = "no lock: volume limit";
         return false;
      }
   }
   int grp = MaxGroup() + 1;
   g_Trade.SetDeviationInPoints(DevPoints());
   ConfigureTradeFilling();
   double left = NormalizeDouble(vol, LotDigits()), got = 0.0;
   ulong  hk[];
   int guard = 0;
   string cmt = EA_TAG + " LOCK " + IntegerToString(grp);
   while(left >= mn - 1e-9 && guard < 50)
   {
      guard++;
      double v = NormalizeDouble(MathFloor(MathMin(left, mx) / step + 1e-9) * step, LotDigits());
      if(v <= 0.0) break;
      bool ok = (g_Dir > 0) ? g_Trade.Sell(v, _Symbol, 0.0, 0.0, 0.0, cmt) : g_Trade.Buy(v, _Symbol, 0.0, 0.0, 0.0, cmt);
      uint rc = g_Trade.ResultRetcode();
      g_LastOrderMs = NowMs();
      if(rc == TRADE_RETCODE_TOO_MANY_REQUESTS) g_BusyUntil = g_LastOrderMs + BUSY_PAUSE_MS;
      if(rc == TRADE_RETCODE_INVALID_FILL) RotateFilling();
      if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL && rc != TRADE_RETCODE_PLACED))
      {
         Print("Lock order failed | ", rc, " ", g_Trade.ResultRetcodeDescription());
         break;
      }
      double fv = g_Trade.ResultVolume();
      got += (fv > 0.0) ? fv : v;
      int n = ArraySize(hk);
      if(g_Trade.ResultOrder() > 0 && ArrayResize(hk, n + 1) == n + 1) hk[n] = g_Trade.ResultOrder();
      left = NormalizeDouble(left - v, LotDigits());
   }
   if(got <= 0.0) return false;
   // the lock is on: park the basket and its hedge
   for(int i = 0; i < ArraySize(tks); i++) AddPark(tks[i], grp, 0);
   for(int i = 0; i < ArraySize(hk); i++)
      if(PositionSelectByTicket(hk[i])) AddPark(hk[i], grp, 1);
   total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)                     // hedge positions whose ticket differs from the order
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(!IsMine() || IsParked(tk)) continue;
      int d = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      if(d == -g_Dir) AddPark(tk, grp, 1);
   }
   SavePark();
   g_LastClose = StringFormat("LOCK %s (%.2f)", reason, pnl);
   Print(StringFormat("Basket LOCKED (%s): loss %.2f frozen with an opposite %.2f lots (lock %d of max %d). Recovery pool pays it back.",
                      reason, pnl, got, GroupCount(), MAX_LOCKS));
   LearnFromClose(pnl);
   g_LastCloseMs = NowMs();
   MgAfterBasket(pnl + g_Booked);
   g_LocksDone++;
   g_LastRecov = StringFormat("locked %.2f (%s)", pnl, reason);
   g_Closing = false;
   ClearState();
   g_Status = "LOSS LOCKED: " + reason;
   return true;
}

// exit rule: in profit -> close; in loss -> lock it (no realised loss); plain close only if a lock is impossible
void BasketExit(string reason, double pnl)
{
   if(pnl + g_Booked >= 0.0 || g_Closing) { CloseAll(reason, pnl); return; }
   if(HedgeLock(reason, pnl)) return;
   CloseAll(reason + " (no lock)", pnl);
}

// close vol from the parked legs of group grp on side side; returns the volume closed
double ReduceSide(int grp, int side, double vol)
{
   double done = 0.0, mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), step = LotStep();
   for(int i = 0; i < g_PkN && vol - done >= mn - 1e-9; i++)
   {
      if(g_PkGrp[i] != grp || g_PkSide[i] != side) continue;
      if(!PositionSelectByTicket(g_PkTk[i])) continue;
      double v = PositionGetDouble(POSITION_VOLUME);
      double take = NormalizeDouble(MathFloor(MathMin(v, vol - done) / step + 1e-9) * step, LotDigits());
      if(take <= 0.0) continue;
      if(v - take > 1e-9 && v - take < mn - 1e-9)                      // remainder below the broker minimum
      {
         double t2 = NormalizeDouble(MathFloor((v - mn) / step + 1e-9) * step, LotDigits());
         take = (t2 >= mn - 1e-9) ? t2 : v;                              // leave the minimum, or close it all
      }
      if(ClosePosVol(g_PkTk[i], take)) done += take;
      else break;
   }
   return done;
}

// every second: keeps each lock balanced, closes a lock that is free, and pays locked loss from the pool
void Unwind(long now)
{
   if(g_PkN <= 0 || g_Closing) return;
   if(now - g_UnwindMs < 1000) return;
   g_UnwindMs = now;
   if(!IsCloseAllowed() || !InTradeSession() || now < g_BusyUntil) return;
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), step = LotStep();
   int oldest = -1;
   for(int pass = 0; pass < g_PkN; pass++)
   {
      int grp = g_PkGrp[pass];
      bool first = true;
      for(int j = 0; j < pass; j++) if(g_PkGrp[j] == grp) { first = false; break; }
      if(!first) continue;
      double v0 = 0.0, p0 = 0.0, v1 = 0.0, p1 = 0.0;
      int c0 = 0, c1 = 0, n0 = 0, n1 = 0;
      for(int i = 0; i < g_PkN; i++)
      {
         if(g_PkGrp[i] != grp) continue;
         if(g_PkSide[i] == 0) c0++; else c1++;
         if(!PositionSelectByTicket(g_PkTk[i])) continue;
         double v = PositionGetDouble(POSITION_VOLUME), p = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
         if(g_PkSide[i] == 0) { v0 += v; p0 += p; n0++; } else { v1 += v; p1 += p; n1++; }
      }
      if(n0 + n1 == 0) continue;
      if(c0 == 0 || c1 == 0)                               // one side is gone (closed outside the EA): close the rest
      {
         ReduceSide(grp, 0, v0); ReduceSide(grp, 1, v1);
         Print(StringFormat("Recovery: lock %d has one side left (rest of a pay-back, or closed outside the EA) -> closed it (%.2f)", grp, p0 + p1));
         g_LastRecov = StringFormat("lock %d one-sided, closed", grp);
         return;
      }
      if(n0 == 0 || n1 == 0) continue;                     // a ticket not visible right now: wait
      double tol = MathMax(step / 2.0, mn - 1e-9);                    // smaller than this cannot be closed
      if(v1 - v0 >= tol) { ReduceSide(grp, 1, v1 - v0); return; }      // keep the lock exact
      if(v0 - v1 >= tol) { ReduceSide(grp, 0, v0 - v1); return; }
      if(p0 + p1 >= 0.0)                                   // costs nothing to close
      {
         ReduceSide(grp, 0, v0); ReduceSide(grp, 1, v1);
         Print(StringFormat("Recovery: lock %d closed at %.2f (no loss left)", grp, p0 + p1));
         g_LastRecov = StringFormat("lock %d closed free", grp);
         return;
      }
      if(oldest < 0 || grp < oldest) oldest = grp;
   }
   if(oldest < 0 || g_Pool <= 0.0) return;
   // pay back the oldest lock: the cheapest losing leg first, with its share of the hedge
   double v1 = 0.0, p1 = 0.0;
   for(int i = 0; i < g_PkN; i++)
   {
      if(g_PkGrp[i] != oldest || g_PkSide[i] != 1 || !PositionSelectByTicket(g_PkTk[i])) continue;
      v1 += PositionGetDouble(POSITION_VOLUME);
      p1 += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
   }
   if(v1 <= 0.0) return;
   int best = -1; double bestCost = 0.0, bestV = 0.0;
   for(int i = 0; i < g_PkN; i++)
   {
      if(g_PkGrp[i] != oldest || g_PkSide[i] != 0 || !PositionSelectByTicket(g_PkTk[i])) continue;
      double v = PositionGetDouble(POSITION_VOLUME);
      double cost = -(PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP) + p1 * v / v1);
      if(best < 0 || cost < bestCost) { best = i; bestCost = cost; bestV = v; }
   }
   if(best < 0) return;
   double vol = bestV;
   if(bestCost > g_Pool)
   {
      vol = NormalizeDouble(MathFloor(bestV * g_Pool / bestCost / step + 1e-9) * step, LotDigits());
      if(vol < mn - 1e-9 || bestV - vol < mn - 1e-9) return;       // not enough pool yet for a clean part
   }
   if(!ClosePosVol(g_PkTk[best], vol)) return;
   double paid = MathMax(0.0, bestCost) * vol / bestV;
   ReduceSide(oldest, 1, vol);
   g_Pool = MathMax(0.0, g_Pool - paid);
   SavePool();
   Print(StringFormat("Recovery: paid %.2f of lock %d from the pool (%.2f lots closed, pool left %.2f)", paid, oldest, vol, g_Pool));
   g_LastRecov = StringFormat("paid %.2f of lock %d", paid, oldest);
}

// partial profit booking: 30% of the basket at +1u, 30% more at +2u (the basket is in profit there)
bool PartialBook(double avg, double u, double px)
{
   if(g_Netting || g_Phase < 2 || g_PB >= 2 || u <= 0.0 || avg <= 0.0) return false;
   double runU = (g_Dir > 0) ? (px - avg) / u : (avg - px) / u;
   if(runU < ((g_PB == 0) ? PB1_U : PB2_U)) return false;
   if(!IsCloseAllowed() || !InTradeSession() || NowMs() < g_BusyUntil || NowMs() - g_LastOrderMs < ORDER_GAP_MS) return false;
   g_PB++;
   SaveState();
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), step = LotStep();
   double lots = 0.0;
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(!IsMine() || IsParked(tk)) continue;
      lots += PositionGetDouble(POSITION_VOLUME);
   }
   double rem = NormalizeDouble(MathFloor(lots * PB_FRAC / step + 1e-9) * step, LotDigits());
   if(rem < mn - 1e-9) return false;                 // too small to split
   double booked = 0.0, bookedLots = 0.0;
   // 1) the same share of every position (the average price stays where it is)
   for(int i = total - 1; i >= 0 && rem >= mn - 1e-9; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(!IsMine() || IsParked(tk)) continue;
      double v = PositionGetDouble(POSITION_VOLUME), p = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double take = NormalizeDouble(MathFloor(MathMin(v * PB_FRAC, rem) / step + 1e-9) * step, LotDigits());
      if(take < mn - 1e-9 || v - take < mn - 1e-9) continue;
      if(!ClosePosVol(tk, take)) break;
      booked += p * take / v; bookedLots += take;
      rem = NormalizeDouble(rem - take, LotDigits());
   }
   // 2) positions too small to split: close whole ones in profit until the share is reached
   total = PositionsTotal();
   for(int i = total - 1; i >= 0 && rem >= mn - 1e-9 && bookedLots < lots - mn; i--)
   {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PositionSelectByTicket(tk)) continue;
      if(!IsMine() || IsParked(tk)) continue;
      double v = PositionGetDouble(POSITION_VOLUME), p = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(p <= 0.0 || v > rem + 1e-9) continue;
      if(!ClosePosVol(tk, v)) break;
      booked += p; bookedLots += v;
      rem = NormalizeDouble(rem - v, LotDigits());
   }
   if(bookedLots <= 0.0) return false;
   g_Booked += booked;
   g_BookedLots += bookedLots;
   SaveState();
   if(g_PkN > 0) PoolAdd(booked, "partial book");
   Print(StringFormat("Partial profit %d: closed %.2f lots (+%.2f)", g_PB, bookedLots, booked));
   g_Status = StringFormat("PARTIAL PROFIT %d: +%.2f", g_PB, booked);
   return true;
}

//+------------------------------------------------------------------+
//| Basket management (every tick)                                   |
//+------------------------------------------------------------------+
void ManageBasket(double pnl, double avg, long now)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0) return;
   double px = (g_Dir > 0) ? bid : ask;
   double u  = (g_EntryA > 0.0) ? g_EntryA : UnitU();
   if(u <= 0.0) return;
   bool changed = false;

   if(g_Dir > 0 && bid > g_Best) { g_Best = bid; changed = true; }
   if(g_Dir < 0 && (ask < g_Best || g_Best <= 0.0)) { g_Best = ask; changed = true; }
   double fav = (g_Dir > 0) ? g_Best - g_EntryPx : g_EntryPx - g_Best;

   if(g_Phase == 1 && fav >= TRAIL_START_U * u) { g_Phase = 2; changed = true; }
   double lockAt = MathMax(LOCK_MIN_U, LOCK_MFE * g_LM[g_Arm]) * u;   // learned profit lock
   if(g_Phase == 2 && fav >= lockAt) { g_Phase = 3; changed = true; }
   if(g_Phase >= 2)
   {
      double be = avg + g_Dir * BE_LOCK_U * u;
      double tr = g_Best - g_Dir * ((g_Phase == 3) ? LOCK_TRAIL_U : TRAIL_U) * u;
      if(g_Phase == 2) tr = SmartTrail(g_Dir, tr, g_Best, u);
      double cand = (g_Dir > 0) ? MathMax(be, tr) : MathMin(be, tr);
      if(g_Line <= 0.0 || (g_Dir > 0 && cand > g_Line) || (g_Dir < 0 && cand < g_Line))
      { g_Line = cand; changed = true; }
   }
   if(changed) SaveState();
   if(PartialBook(avg, u, px)) return;                 // positions changed: the rest runs on the next tick

   if(g_Phase == 1)
   {
      double stop = g_EntryPx - g_Dir * STOP_U * u;
      if((g_Dir > 0 && px <= stop) || (g_Dir < 0 && px >= stop)) { BasketExit("STOP 2u", pnl); return; }
      long held = (now - g_EntryMs) / 1000;
      bool tick = (ARM_STRAT(g_Arm) == 0);
      double runU = (g_Dir > 0) ? (px - avg) / u : (avg - px) / u;
      if(held >= (tick ? TIME_PROFIT_S : M1_TIME_PROFIT_S) && runU >= TIME_PROFIT_MIN_U) { CloseAll("TIME (in profit)", pnl); return; }
      if(held >= (tick ? TIME_MAX_S : M1_TIME_MAX_S) && pnl > 0.0)      { CloseAll("TIME STOP (profit)", pnl); return; }
   }
   else if(g_Line > 0.0)
   {
      bool hit = (g_Dir > 0 && px <= g_Line) || (g_Dir < 0 && px >= g_Line);
      if(hit && pnl + g_Booked >= 0.0) { CloseAll(g_Phase == 3 ? "PROFIT LOCK" : "TRAIL", pnl); return; }
      if(hit)        // below the line but the basket shows a loss: profit-only exit -> hold, lock at avg - 2u
      {
         double stop = avg - g_Dir * STOP_U * u;
         if((g_Dir > 0 && px <= stop) || (g_Dir < 0 && px >= stop)) { BasketExit("STOP 2u (after trail)", pnl); return; }
         g_Status = "HOLD: under the trail line in loss, waiting for profit";
      }
   }

   // H1 trend trades end when the H1 trend turns the other way
   if(ArmIsH1(g_Arm) && g_H1Dir == -g_Dir) { BasketExit("H1 TREND FLIP", pnl); return; }

   // flip: only a fresh (not yet trailing) trade, and only to an arm that learned better than this one
   if(g_Phase == 1 && pnl > 0.0 && g_Sig == -g_Dir && g_SigArm >= 0 && ArmScore(g_SigArm) > ArmScore(g_Arm))
   { CloseAll("FLIP (" + ArmName(g_SigArm) + ")", pnl); return; }

   // H1 trend stack: each new M1 candle that closes with the H1 trend adds a stack, only in running profit
   if(ArmIsH1(g_Arm))
   {
      datetime b0 = iTime(_Symbol, TF_ENTRY, 0);
      if(b0 != 0 && b0 != g_LastStackBar && g_Phase >= 2 && pnl > 0.0 && g_Line > 0.0 && g_H1Dir == g_Dir &&
         OrderPaceOk(now) && !NewsBlocked() && !DDLocked() && IsOpenAllowed() && InTradeSession() &&
         !HasInFlightOrders() && !(g_Netting && ForeignOnSymbol()))
      {
         g_LastStackBar = b0;
         double o1 = iOpen(_Symbol, TF_ENTRY, 1), c1 = iClose(_Symbol, TF_ENTRY, 1);
         double riskD = MathAbs(px - g_Line);
         if((c1 - o1) * g_Dir > 0.0 && riskD > 0.0)
         {
            double bl = (g_BLot > 0.0) ? g_BLot : BaseLot();
            int n = StackCount(g_Arm, riskD, RISK_ADD_PCT, bl);
            if(n > 0)
            {
               int got = SendStack(g_Dir, "stack " + IntegerToString(g_Adds + 1), n, bl);
               if(got > 0)
               {
                  g_Adds++;
                  g_LastAdd = px;
                  g_LastStackN = got;
                  SaveState();
                  g_Status = StringFormat("H1 STACK %d: +%d orders", g_Adds, got);
               }
            }
         }
      }
      return;
   }

   // pyramid in running profit
   if(g_Phase >= 2 && g_Adds < MAX_ADDS && pnl > 0.0)
   {
      double step = (g_Dir > 0) ? px - g_LastAdd : g_LastAdd - px;
      if(step >= ADD_STEP_U * u && OrderPaceOk(now) && !NewsBlocked() && !DDLocked() && IsOpenAllowed() && InTradeSession() &&
         !HasInFlightOrders() && !(g_Netting && ForeignOnSymbol()))
      {
         int before = CountMine();
         bool sent = SendLot(g_Dir, "add " + IntegerToString(g_Adds + 1), (g_BLot > 0.0) ? g_BLot : BaseLot());
         if(!sent && !g_Netting && CountMine() > before) sent = true;
         if(sent)
         {
            g_Adds++;
            g_LastAdd = px;
            SaveState();
            g_Status = StringFormat("PYRAMID ADD %d", g_Adds);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| v3.60 entries: lot, basket opening, 60/40 split, signal adds,    |
//| and the minute engine (3 trades every minute with the trend)     |
//+------------------------------------------------------------------+
// lot of a new order: compounded lot x martingale x volatility x half Kelly, at most 2% of equity at the
// 2u stop (never below the input lot for that cap), x1 if the martingale lot does not fit, then the risk budget
double EntryLot(int arm, double u, int dir)
{
   double lot = NormLot(MgLot() * VolFactor() * KellyFactor(arm));
   double per1 = MoneyPerLot(STOP_U * u, 1.0), eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(per1 > 0.0 && eq > 0.0)
   {
      double fit = eq * RISK_ENTRY_PCT / 100.0 / per1;
      if(lot > fit) lot = MathMax(NormLot(fit), MathMin(lot, BaseLot()));
   }
   if(lot > BaseLot() && !MarginFits(dir, lot)) lot = BaseLot();
   return NormLot(Throttle(lot, u));
}

// how far (in u) the open basket's average is under water; 0 when flat or in profit
double UnderWaterU(double u)
{
   if(g_Dir == 0 || u <= 0.0) return 0.0;
   int cnt, d; double lots, pnl, avg, fp, lp; bool mx;
   GetBasket(cnt, d, lots, pnl, avg, fp, lp, mx);
   double px = (g_Dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(cnt <= 0 || avg <= 0.0 || px <= 0.0) return 0.0;
   return MathMax(0.0, (avg - px) * g_Dir / u);
}

// common gates for every new order. false = not now (status says why)
bool EntryGatesOk(long now)
{
   if(now - g_LastCloseMs < REENTRY_MS) return false;
   if(!OrderPaceOk(now)) return false;
   if(!IsOpenAllowed())  { g_Status = "WAIT: TRADING DISABLED"; return false; }
   if(!InTradeSession()) { g_Status = "WAIT: MARKET CLOSED"; return false; }
   if(HasInFlightOrders()) return false;
   if(g_Netting && ForeignOnSymbol()) { g_Status = "WAIT: OTHER POSITION ON SYMBOL (netting)"; return false; }
   if(NewsBlocked()) { g_Status = "PAUSE: HIGH-IMPACT NEWS (paper goes on)"; return false; }
   return true;
}

// open a new basket. A stack of 3+ orders goes in 60 / 40: 60% now, 40% on a 0.3 ATR pullback (or after 5 min)
bool OpenBasket(int dir, int arm, double u, int n, double lot, string tag, long now)
{
   int later = (n >= 3 && ARM_STRAT(arm) != PULSE_STRAT) ? (n * 2) / 5 : 0;
   int nNow = n - later;
   if(SendStack(dir, tag, nNow, lot) <= 0)
   {
      if(CountBasket() == 0) return false;        // nothing filled
   }
   g_LastStackN = nNow;
   g_LastStackBar = iTime(_Symbol, TF_ENTRY, 0);
   int count, d; double lots, pnl, avg, firstPx, lastPx; bool mixed;
   GetBasket(count, d, lots, pnl, avg, firstPx, lastPx, mixed);
   double fill = (count > 0 && avg > 0.0) ? avg
               : ((dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
   g_Dir     = dir;
   g_EntryPx = fill;
   g_LastAdd = fill;
   g_Best    = (dir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   g_Line    = 0.0;
   g_Phase   = 1;
   g_Adds    = 0;
   g_EntryA  = u;
   g_EntryMs = now;
   g_Arm     = arm;
   g_BLot    = lot;
   g_PB = 0; g_Booked = 0.0; g_BookedLots = 0.0;
   SaveState();
   g_PendN = 0;
   if(later > 0)
   {
      g_PendN = later; g_PendDir = dir; g_PendLot = lot; g_PendPx = fill;
      g_PendUntil = now + PEND_MS; g_PendTag = tag + " 40%";
   }
   return true;
}

// the 40% part of a split entry
void PendingEntry(long now)
{
   if(g_PendN <= 0) return;
   if(g_Dir == 0 || g_Dir != g_PendDir || g_Closing) { g_PendN = 0; return; }
   double a1 = BufVal(hATR1, 1);
   double px = (g_PendDir > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   bool pull = a1 > 0.0 && px > 0.0 &&
               ((g_PendDir > 0 && px <= g_PendPx - PULL_ATR * a1) || (g_PendDir < 0 && px >= g_PendPx + PULL_ATR * a1));
   if(!pull && now < g_PendUntil) return;
   if(!EntryGatesOk(now)) return;
   int room = g_Netting ? g_PendN : BasketRoom();
   int n = MathMin(g_PendN, room);
   g_PendN = 0;                                         // one try
   if(n <= 0) return;
   int got = SendStack(g_PendDir, g_PendTag, n, g_PendLot);
   if(got > 0) g_Status = StringFormat("40%% PART IN (%s): +%d orders", pull ? "pullback" : "5 min", got);
}

// a LIVE learned signal with the open basket (same side): its stack joins the basket (once per strategy and bar);
// a basket that the minute engine opened takes the learned strategy over
void SignalAdd(long now)
{
   if(g_Sig == 0 || g_SigArm < 0 || g_Dir == 0 || g_Sig != g_Dir || g_Closing) return;
   int st = ARM_STRAT(g_SigArm);
   datetime b0 = iTime(_Symbol, TF_ENTRY, 0);
   if(b0 == 0 || g_SigAddBar[st] == b0) return;
   if(!EntryGatesOk(now)) return;
   double u = (st == 0) ? UnitU() : UnitM1();
   if(u <= 0.0) return;
   g_SigAddBar[st] = b0;
   double lot = EntryLot(g_SigArm, u, g_Dir);
   int n = StackCount(g_SigArm, STOP_U * u, RISK_ENTRY_PCT, lot);
   if(n <= 0) return;
   if(UnderWaterU(u) > DCA_MIN_U) n = 1;                // smart DCA: no stack into a losing basket
   int got = SendStack(g_Dir, StratName(st) + " add", n, lot);
   if(got <= 0) return;
   if(st > 0) g_M1Sig[st] = 0;
   if(ARM_STRAT(g_Arm) == PULSE_STRAT) g_Arm = g_SigArm;
   g_LastStackN = got;
   g_LastPick = ArmName(g_SigArm);
   SaveState();
   g_Trades++;
   g_Status = StringFormat("SIGNAL ADD %s x%d lot %.2f", StratName(st), got, lot);
}

// minute engine: every M1 bar at least 3 real orders with the trend, one per 20 s (0-19 s, 20-39 s, 40-59 s).
// Orders of the learned strategies in the same minute count too. Flat -> it opens the basket; open basket on
// the trend side -> the order joins it (the 60-position cap and the margin / broker checks still apply)
void TrendPulse(long now)
{
   if(g_TrendT == 0 || g_Closing) return;
   datetime b0 = iTime(_Symbol, TF_ENTRY, 0);
   if(b0 == 0) return;
   long sec = (long)(TimeCurrent() - b0);
   if(sec < 0) sec = 0;
   int need = (int)MathMin((long)PULSE_PER_MIN, sec / 20 + 1);
   if(MinOrders() >= need) return;
   if(g_Dir != 0 && g_Dir != g_TrendT) return;          // basket on the other side: the trend flip rule handles it
   if(!EntryGatesOk(now)) return;
   int dir = g_TrendT;
   int arm = ArmOf(PULSE_STRAT, dir);
   double u = UnitM1();
   if(u <= 0.0) return;
   double lot = EntryLot(arm, u, dir);
   if(g_Dir == 0)
   {
      if(CountBasket() > 0) return;                     // basket state not loaded yet (next tick)
      if(OpenBasket(dir, arm, u, 1, lot, StratName(PULSE_STRAT) + (dir > 0 ? " B" : " S"), now))
      {
         g_Trades++;
         g_LastPick = ArmName(arm);
         g_Status = StringFormat("TREND PULSE %s: trade %d/%d this minute, lot %.2f", dir > 0 ? "BUY" : "SELL", MinOrders(), PULSE_PER_MIN, lot);
      }
      return;
   }
   if(!g_Netting && BasketRoom() <= 0) { g_Status = "PULSE WAIT: 60 basket positions open"; return; }
   // smart DCA: while the basket is more than 0.5u under water the minute orders go at the broker minimum
   if(UnderWaterU(u) > DCA_MIN_U) lot = NormLot(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN));
   if(SendLot(dir, "pulse " + IntegerToString(MinOrders() + 1), lot))
      g_Status = StringFormat("TREND PULSE %s: trade %d/%d this minute, lot %.2f", dir > 0 ? "BUY" : "SELL", MinOrders(), PULSE_PER_MIN, lot);
}

//+------------------------------------------------------------------+
//| New entry                                                        |
//+------------------------------------------------------------------+
void TryEntry(long now)
{
   if(g_Sig == 0)
   {
      int live = 0;
      for(int a = 0; a < NARMS; a++) if(ArmLive(a)) live++;
      g_Status = (live == 0) ? StringFormat("LEARNING ON PAPER: %s paper trades done, no strategy proven yet", IntegerToString(g_ShadowDone))
                             : StringFormat("SCANNING: %d strategy arm(s) LIVE, waiting for their signal", live);
      return;
   }
   if(!EntryGatesOk(now)) return;
   int arm = g_SigArm;
   if(arm < 0) return;
   double u = (ARM_STRAT(arm) == 0) ? UnitU() : UnitM1();
   if(u <= 0.0) return;
   int dir = g_Sig;
   double lot = EntryLot(arm, u, dir);
   int n = StackCount(arm, STOP_U * u, RISK_ENTRY_PCT, lot);
   if(n <= 0) { g_Status = "WAIT: POSITION LIMIT"; return; }
   if(!OpenBasket(dir, arm, u, n, lot, StratName(ARM_STRAT(arm)) + (dir > 0 ? " B" : " S"), now)) return;
   if(ARM_STRAT(arm) > 0) g_M1Sig[ARM_STRAT(arm)] = 0;     // one entry per M1 setup and bar
   g_SigAddBar[ARM_STRAT(arm)] = iTime(_Symbol, TF_ENTRY, 0);
   g_Trades++;
   g_LastPick = ArmName(arm);
   g_Status = StringFormat("OPEN %s x%d lot %.2f | %s", dir > 0 ? "BUY" : "SELL", n, lot, g_LastPick);
}

//+------------------------------------------------------------------+
//| Dashboard (chart objects)                                        |
//+------------------------------------------------------------------+
#define DB_X    8
#define DB_Y    22
#define DB_W    392
#define DB_LH   15

string DbName(string k) { return "HFXDB_" + IntegerToString((long)g_Magic) + "_" + k; }

void DbRect(string k, int x, int y, int w, int h, color bg, color border)
{
   string n = DbName(k);
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, n, OBJPROP_ZORDER, 0);
   }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_BORDER_COLOR, border);
   ObjectSetInteger(0, n, OBJPROP_COLOR, border);
}

void DbText(string k, int x, int y, string text, color c, int size = 9, bool bold = false)
{
   string n = DbName(k);
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, n, OBJPROP_ZORDER, 1);
   }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, n, OBJPROP_FONT, bold ? "Arial Black" : "Consolas");
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, size);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetString(0, n, OBJPROP_TEXT, text);
}

color PnlColor(double v) { return (v > 0.0) ? clrLime : ((v < 0.0) ? clrTomato : clrSilver); }

// section title with a thin bar; returns the y for the first row under it
int DbSection(string k, int y, string title)
{
   DbText(k, DB_X + 10, y, title, clrGold, 8, true);
   DbRect(k + "_bar", DB_X + 6, y + 15, DB_W - 12, 1, clrDimGray, clrDimGray);
   return y + DB_LH + 5;
}

void UpdatePanel(int count, double lots, double pnl)
{
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;
   uint t = GetTickCount();
   if(t - g_LastPanel < 300) return;
   g_LastPanel = t;

   int x = DB_X + 10, x2 = DB_X + 210, y = DB_Y + 6;
   bool live = (g_Status != "" && StringFind(g_Status, "STANDBY") < 0 && StringFind(g_Status, "LOCKED") < 0);

   //--- header
   DbRect("bg", DB_X, DB_Y, DB_W, 52 * DB_LH + 10, clrMidnightBlue, clrDodgerBlue);
   DbRect("head", DB_X, DB_Y, DB_W, 24, clrDodgerBlue, clrDodgerBlue);
   DbText("title", x, y - 2, "STACKFLIP HFT X  v3.60", clrWhite, 10, true);
   DbText("sym", DB_X + DB_W - 120, y - 2, _Symbol, clrGold, 10, true);
   DbText("dot", DB_X + DB_W - 22, y - 4, "l", live ? clrLime : clrTomato, 12);
   ObjectSetString(0, DbName("dot"), OBJPROP_FONT, "Wingdings");          // "l" = filled circle
   y += 26;

   //--- account
   y = DbSection("s_acc", y, "ACCOUNT");
   int pkc; double pkl, pkp;
   GetParked(pkc, pkl, pkp);
   double today = OwnClosedToday() + pnl + pkp;
   long done = g_Wins + g_Losses;
   DbText("a1", x,  y, StringFormat("Lot  %s->%s  next %s", DoubleToString(RawLot(), 2), DoubleToString(BaseLot(), 2),
                                    DoubleToString(MgLot(), 2)), clrWhiteSmoke);
   DbText("a2", x2, y, "Magic   " + IntegerToString((long)g_Magic), clrSilver);
   y += DB_LH;
   DbText("a3", x,  y, "Today   " + DoubleToString(today, 2), PnlColor(today), 9, true);
   DbText("a4", x2, y, InpMaxDailyDDPct > 0.0 ? StringFormat("Max DD  %.1f%% (used %.1f%%)", InpMaxDailyDDPct, DDUsedPct())
                                              : "Max DD  off", InpMaxDailyDDPct > 0.0 ? clrWhiteSmoke : clrGray);
   y += DB_LH;
   DbText("a5", x,  y, StringFormat("Trades  %s  (W %s / L %s)", IntegerToString(g_Trades), IntegerToString(g_Wins),
                                    IntegerToString(g_Losses)), clrWhiteSmoke);
   DbText("a6", x2, y, done > 0 ? StringFormat("Win     %.0f%%", 100.0 * g_Wins / done) : "Win     -",
          (done > 0 && g_Wins * 2 >= done) ? clrLime : clrSilver);
   y += DB_LH + 4;

   //--- market
   y = DbSection("s_mkt", y, "MARKET");
   string tr = (g_Bias > 0) ? "BUY" : ((g_Bias < 0) ? "SELL" : "MIXED");
   DbText("m1", x,  y, StringFormat("Bias D1/3D/W1  %s (%+d)", tr, g_BiasVotes),
          (g_Bias > 0) ? clrLime : ((g_Bias < 0) ? clrTomato : clrSilver), 9, true);
   DbText("m2", x2, y, "Spread  " + DoubleToString(SpreadPrice(), _Digits), clrWhiteSmoke);
   y += DB_LH;
   DbText("m7", x,  y, StringFormat("Regime M5  %s  ADX %.0f  CHOP %.0f", g_Regime == 1 ? "TREND" : "CHOP", g_Adx5, g_Chop5),
          g_Regime == 1 ? clrAqua : clrSilver);
   y += DB_LH;
   string h1 = (g_H1Dir > 0) ? "UP" : ((g_H1Dir < 0) ? "DOWN" : "NONE");
   DbText("m8", x,  y, StringFormat("H1 trend  %s  strength %d/3  ADX %.0f", h1, g_H1Str, g_AdxH1),
          (g_H1Dir > 0) ? clrLime : ((g_H1Dir < 0) ? clrTomato : clrSilver), 9, true);
   y += DB_LH;
   int bench = 0;
   for(int a = 0; a < NARMS; a++) if(ArmBenched(a)) bench++;
   DbText("m9", x,  y, StringFormat("Protect  day lock %s | paused arms %d", g_DayGuard ? "ON" : "off",
          bench), (g_DayGuard || bench > 0) ? clrOrange : clrSilver);
   y += DB_LH;
   DbText("m10", x, y, NewsLine(), NewsBlocked() ? clrOrange : clrSilver);
   y += DB_LH;
   DbText("m11", x, y, StringFormat("Trend %s (votes %+d/4) | this minute %d/%d trades | turns %s",
          g_TrendT > 0 ? "BUY" : (g_TrendT < 0 ? "SELL" : "-"), g_TrendVotes, MathMin(MinOrders(), 99), PULSE_PER_MIN,
          IntegerToString(g_TrendFlips)), g_TrendT > 0 ? clrLime : (g_TrendT < 0 ? clrTomato : clrSilver), 9, true);
   y += DB_LH;
   DbText("m12", x, y, StringFormat("Lot factors  vol x%.2f  kelly(pulse) x%.2f  risk budget x%.2f", g_VolF,
          KellyFactor(ArmOf(PULSE_STRAT, g_TrendT >= 0 ? 1 : -1)), g_ThrF), g_ThrF < 1.0 ? clrOrange : clrSilver);
   y += DB_LH;
   DbText("r1", x, y, StringFormat("Recovery  locks %d/%d (%.2f lot)  locked %.2f  pool %.2f", GroupCount(), MAX_LOCKS, pkl, pkp, g_Pool),
          pkc > 0 ? clrOrange : clrSilver);
   y += DB_LH;
   DbText("r2", x, y, StringFormat("Martingale step %d/%d (x%.2f)  | %s", g_MgStep, MG_MAX_STEP, MathPow(MG_MULT, g_MgStep),
          StringSubstr(g_LastRecov, 0, 26)), g_MgStep > 0 ? clrOrange : clrSilver);
   y += DB_LH;
   DbText("m3", x,  y, "Unit tick " + DoubleToString(UnitU(), _Digits), clrSilver);
   DbText("m4", x2, y, "Unit M1 " + DoubleToString(UnitM1(), _Digits), clrSilver);
   y += DB_LH;
   DbText("m5", x,  y, "Signals tick " + IntegerToString(g_SeenTick), clrAqua);
   DbText("m6", x2, y, "Signals M1 " + IntegerToString(g_SeenM1), clrAqua);
   y += DB_LH + 4;

   //--- position
   y = DbSection("s_pos", y, "POSITION");
   if(count > 0)
   {
      string side = (g_Dir > 0) ? "BUY" : "SELL";
      DbText("p1", x,  y, StringFormat("%s x%d  %s lot", side, count, DoubleToString(lots, 2)),
             (g_Dir > 0) ? clrDodgerBlue : clrTomato, 9, true);
      DbText("p2", x2, y, "P/L  " + DoubleToString(pnl, 2), PnlColor(pnl), 10, true);
      y += DB_LH;
      string ph = (g_Phase == 3) ? "PROFIT LOCK" : ((g_Phase == 2) ? "TRAILING" : "FRESH");
      DbText("p3", x,  y, "Mode  " + ph + StringFormat("  adds %d", g_Adds), (g_Phase >= 2) ? clrLime : clrWhiteSmoke);
      DbText("p4", x2, y, "Line  " + ((g_Line > 0.0) ? DoubleToString(g_Line, _Digits) : "-"), clrSilver);
      y += DB_LH;
      DbText("p5", x,  y, "Strategy  " + ArmName(g_Arm), clrGold);
      DbText("p6", x2, y, StringFormat("Booked %d/2  %+.2f", g_PB, g_Booked), g_Booked > 0.0 ? clrLime : clrSilver);
      y += DB_LH;
      DbText("p7", x,  y, StringFormat("Orders last stack %d x %.2f lot (max %d, 2%% risk)", g_LastStackN, g_BLot, STACK_MAX), clrSilver);
   }
   else
   {
      DbText("p1", x,  y, "FLAT", clrSilver, 9, true);
      DbText("p2", x2, y, " ", clrSilver);
      y += DB_LH;
      DbText("p3", x,  y, " ", clrSilver);
      DbText("p4", x2, y, " ", clrSilver);
      y += DB_LH;
      DbText("p5", x,  y, "Last pick  " + g_LastPick, clrGray);
      DbText("p6", x2, y, " ", clrSilver);
      y += DB_LH;
      DbText("p7", x,  y, " ", clrSilver);
   }
   y += DB_LH;
   DbText("st", x, y, "Status: " + StringSubstr(g_Status, 0, 52), clrYellow);
   y += DB_LH;
   DbText("lc", x, y, "Last close: " + StringSubstr(g_LastClose, 0, 48), clrSilver);
   y += DB_LH + 4;

   //--- learning
   y = DbSection("s_lrn", y, "LEARNING  (paper trades, spread paid)");
   int nLive = 0;
   for(int st = 0; st < NSTRAT; st++)
   {
      bool lv = false;
      for(int c = 0; c < 4; c++) if(ArmLive(st * 4 + c)) lv = true;
      if(lv) nLive++;
   }
   DbText("lh0", x, y, StringFormat("%d strategies, %d LIVE | top 16 shown, all in the CSV", NSTRAT, nLive), clrGray, 8);
   y += DB_LH;
   DbText("lh", x, y, "Strategy        trades   win%   avg R   LIVE", clrGray, 8);
   y += DB_LH;
   bool used[NSTRAT];
   for(int st = 0; st < NSTRAT; st++) used[st] = false;
   for(int row = 0; row < 16; row++)
   {
      int best = -1;
      double bk = -DBL_MAX;
      for(int st = 0; st < NSTRAT; st++)
      {
         if(used[st]) continue;
         int nl = 0;
         for(int c = 0; c < 4; c++) if(ArmLive(st * 4 + c)) nl++;
         double key = nl * 1e9 + g_SN[st];
         if(key > bk) { bk = key; best = st; }
      }
      if(best < 0) break;
      used[best] = true;
      int nl = 0;
      for(int c = 0; c < 4; c++) if(ArmLive(best * 4 + c)) nl++;
      string k = IntegerToString(row);
      color cc = (nl > 0) ? clrLime : (g_SN[best] > 0.0 ? (StratAvg(best) < 0.0 ? clrTomato : clrSilver) : clrGray);
      DbText("ln" + k, x, y, StratName(best), clrWhiteSmoke);
      DbText("lw" + k, x + 112, y, StringFormat("%5.0f  %4.0f%%  %+5.2f   %d/4", g_SN[best], WinPct(best), StratAvg(best), nl), cc);
      y += DB_LH;
   }
   ObjectSetInteger(0, DbName("bg"), OBJPROP_YSIZE, y - DB_Y + 6);
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Init / deinit                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpLotSize <= 0.0) { Print("Lot size must be above 0."); return INIT_PARAMETERS_INCORRECT; }
   if(InpMaxDailyDDPct < 0.0 || InpMaxDailyDDPct >= 100.0) { Print("Max daily DD must be 0..99 %."); return INIT_PARAMETERS_INCORRECT; }

   g_Magic = MakeMagic();
   CompInit();
   MathSrand((uint)(GetTickCount() ^ (uint)(ChartID() & 0x7FFFFFFF)));
   g_Token = 1.0 + (double)MathRand() * 32768.0 + (double)MathRand() + (double)(GetTickCount() % 1000) / 1000.0;
   g_Trade.SetExpertMagicNumber(g_Magic);
   g_Trade.SetAsyncMode(false);
   g_Trade.SetDeviationInPoints(DevPoints());
   ConfigureTradeFilling();
   g_Netting     = (AccountInfoInteger(ACCOUNT_MARGIN_MODE) == ACCOUNT_MARGIN_MODE_RETAIL_NETTING);
   g_HasSessions = BrokerListsSessions();

   if(ArrayResize(g_TkMs, TICK_BUF) != TICK_BUF || ArrayResize(g_TkMid, TICK_BUF) != TICK_BUF)
   {
      Print("Tick memory allocation failed");
      return INIT_FAILED;
   }
   g_TkHead = 0;
   g_TkCount = 0;

   hATR1  = iATR(_Symbol, TF_ENTRY, 14);
   hE21D  = iMA(_Symbol, PERIOD_D1, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE21W  = iMA(_Symbol, PERIOD_W1, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE21H  = iMA(_Symbol, PERIOD_H1, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE20   = iMA(_Symbol, TF_ENTRY, 20, 0, MODE_EMA, PRICE_CLOSE);
   hRSI2  = iRSI(_Symbol, TF_ENTRY, 2, PRICE_CLOSE);
   if(hATR1 == INVALID_HANDLE || hE21D == INVALID_HANDLE || hE21W == INVALID_HANDLE || hE21H == INVALID_HANDLE ||
      hE20 == INVALID_HANDLE || hRSI2 == INVALID_HANDLE)
   {
      Print("Indicator handle failed: ", GetLastError());
      return INIT_FAILED;
   }

   LoadPark();
   PrunePark();
   int count, dir; double lots, pnl, avg, firstPx, lastPx; bool mixed;
   GetBasket(count, dir, lots, pnl, avg, firstPx, lastPx, mixed);
   LoadState(count, dir, firstPx, lastPx);
   LoadLearning();
   for(int s = 0; s < NSTRAT; s++) { g_M1Sig[s] = 0; g_SigAddBar[s] = 0; }
   DayStartEquity();
   UpdateContext();
   UpdateTrend();
   g_TrendBar = iTime(_Symbol, TF_ENTRY, 0);
   NewsCurrencies();
   g_nwNext = 0;
   NewsRefresh();
   Print(StringFormat("StackFlip HFT X v3.60 on %s | magic %s | lot %.2f (x%.2f compounding) | max daily DD %.1f%% | %s account",
                      _Symbol, IntegerToString((long)g_Magic), BaseLot(), CompFactor(), InpMaxDailyDDPct, g_Netting ? "NETTING" : "HEDGING"));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   WriteReport();
   if(hATR1  != INVALID_HANDLE) IndicatorRelease(hATR1);
   if(hE21D  != INVALID_HANDLE) IndicatorRelease(hE21D);
   if(hE21W  != INVALID_HANDLE) IndicatorRelease(hE21W);
   if(hE21H  != INVALID_HANDLE) IndicatorRelease(hE21H);
   if(hE20   != INVALID_HANDLE) IndicatorRelease(hE20);
   if(hRSI2  != INVALID_HANDLE) IndicatorRelease(hRSI2);
   if(!MQLInfoInteger(MQL_TESTER) && GlobalVariableCheck(GVKey("owner")) && GlobalVariableGet(GVKey("owner")) == g_Token)
   {
      GlobalVariableDel(GVKey("owner"));
      GlobalVariableDel(GVKey("hb"));
   }
   ObjectsDeleteAll(0, "HFXDB_" + IntegerToString((long)g_Magic) + "_");
   Comment("");
}

//+------------------------------------------------------------------+
//| Tick                                                             |
//+------------------------------------------------------------------+
// day profit lock: today's own profit went above 1% and fell back to half -> close once,
// then 1 order per signal for the rest of the day (scalping goes on). true = closing now
bool DayProfitGuard(int count, double pnl, double parkedPnl)
{
   datetime day = (datetime)((long)TimeCurrent() - (long)TimeCurrent() % 86400);
   if(day != g_DPKey)
   {
      g_DPKey   = day;
      g_DayGuard = GlobalVariableCheck(GVKey("DGd")) && (datetime)(long)GlobalVariableGet(GVKey("DGd")) == day;
      g_DayPeak  = (GlobalVariableCheck(GVKey("DPd")) && (datetime)(long)GlobalVariableGet(GVKey("DPd")) == day)
                   ? GVGet(GVKey("DP"), 0.0) : 0.0;
   }
   double dse = DayStartEquity();
   if(dse <= 0.0) return false;
   double today = OwnClosedToday() + pnl + parkedPnl;
   if(today > g_DayPeak)
   {
      g_DayPeak = today;
      GlobalVariableSet(GVKey("DP"), g_DayPeak);
      GlobalVariableSet(GVKey("DPd"), (double)(long)day);
   }
   if(g_DayGuard || g_DayPeak < dse * DAY_LOCK_START / 100.0 || today > g_DayPeak * DAY_LOCK_KEEP) return false;
   g_DayGuard = true;
   GlobalVariableSet(GVKey("DGd"), (double)(long)day);
   Print(StringFormat("Protection: day profit fell from %.2f to %.2f -> profit locked, 1 order per signal for today", g_DayPeak, today));
   if(count > 0) { BasketExit("DAY PROFIT LOCK", pnl); return true; }
   return false;
}

void OnTick()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   long now = NowMs();
   if(bid > 0.0 && ask > 0.0) PushTick(now, (bid + ask) / 2.0);

   bool owner = IsOwner();
   static long s_parkMs = 0;
   if(owner) PrunePark();
   else if(now - s_parkMs >= 1000) { LoadPark(); s_parkMs = now; }     // read-only copy of the owner's list
   int count, dir; double lots, pnl, avg, firstPx, lastPx; bool mixed;
   GetBasket(count, dir, lots, pnl, avg, firstPx, lastPx, mixed);
   int pkCount; double pkLots, pkPnl;
   GetParked(pkCount, pkLots, pkPnl);
   if(!owner)
   {
      g_Status = "STANDBY: another chart already runs " + _Symbol;
      g_HaveState = false;
      UpdatePanel(count, lots, pnl);
      return;
   }

   static long s_ctxMs = 0;
   if(now - s_ctxMs >= 1000 || s_ctxMs == 0) { UpdateContext(); s_ctxMs = now; }
   if(TimeCurrent() - g_LastReport >= 900) WriteReport();
   UpdateSwing();
   // M1 setups: read once per bar (again on the next tick if data was not ready; stale bars skipped)
   datetime bar0 = iTime(_Symbol, TF_ENTRY, 0);
   if(bar0 != 0 && bar0 != g_TrendBar) { g_TrendBar = bar0; UpdateTrend(); }
   if(bar0 != 0 && bar0 != g_M1Bar)
   {
      if(TimeCurrent() - bar0 > LATE_SEC)
      {
         for(int s = 0; s < NSTRAT; s++) g_M1Sig[s] = 0;
         g_M1Bar = bar0;
      }
      else if(EvaluateM1(g_M1Sig))
      {
         g_M1Bar = bar0;
         for(int s = 1; s < NSTRAT; s++) if(g_M1Sig[s] != 0 && s != PULSE_STRAT) g_SeenM1++;
      }
      else
         for(int s = 0; s < NSTRAT; s++) g_M1Sig[s] = 0;
   }
   int tickSig = (bid > 0.0 && ask > 0.0) ? TickSignal(UnitU(), now, (bid + ask) / 2.0) : 0;
   static int s_prevTick = 0;
   if(tickSig != 0 && tickSig != s_prevTick) g_SeenTick++;
   s_prevTick = tickSig;
   ShadowManage(now);
   PickSignal(tickSig, now);

   if(count == 0)
   {
      if(g_Closing || g_HaveState) { g_Closing = false; ClearState(); ArrayResize(g_CloseTk, 0); ArrayResize(g_CloseAt, 0); }
   }
   else if(!g_HaveState || g_Dir != dir)
      LoadState(count, dir, firstPx, lastPx);

   if(DDLocked())
   {
      if(count > 0) CloseAll("MAX DAILY DD", pnl);
      if(pkCount > 0) CloseEverything("MAX DAILY DD");
      if(g_MgStep != 0) { g_MgStep = 0; SavePool(); }                 // a new day starts at x1
      if(count == 0 && pkCount == 0) g_Status = "LOCKED: MAX DAILY DD (until next day)";
      UpdatePanel(count, lots, pnl);
      return;
   }
   if(DayProfitGuard(count, pnl, pkPnl)) { UpdatePanel(count, lots, pnl); return; }
   NewsRefresh();
   {
      string nw = ""; datetime nat = 0;
      if(count > 0 && NewsPhase(nw, nat) == 1 && TimeTradeServer() >= nat - NEWS_CLOSE_MIN * 60 && g_nwClosedFor != nat)
      {
         g_nwClosedFor = nat;
         BasketExit("NEWS " + StringSubstr(nw, 0, 20), pnl);
         UpdatePanel(count, lots, pnl);
         return;
      }
   }

   {
      double ml = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
      if(ml > 0.0 && ml < GuardLevel() && pnl + pkPnl < 0.0 && count + pkCount > 0)   // own trades losing
      {
         string why = StringFormat("STOP-OUT GUARD (margin %.0f%%)", ml);
         if(count > 0) CloseAll(why, pnl);
         if(pkCount > 0) CloseEverything(why);
         if(g_MgStep != 0) { g_MgStep = 0; SavePool(); }
         UpdatePanel(count, lots, pnl);
         return;
      }
   }
   Unwind(now);
   if(count > 0)
   {
      if(g_Closing || mixed)
         CloseAll(mixed ? "MIXED SIDES" : "RETRY", pnl);
      else if(g_TrendT != 0 && g_Dir == -g_TrendT)
         BasketExit("TREND FLIP", pnl);                    // real entries go with the trend: it turned
      else
         ManageBasket(pnl, avg, now);
   }
   else
      TryEntry(now);
   if(!g_Closing && (g_Dir == 0 || g_HaveState))
   {
      PendingEntry(now);
      SignalAdd(now);
      TrendPulse(now);
   }

   UpdatePanel(count, lots, pnl);
}
//+------------------------------------------------------------------+
