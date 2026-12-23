//+------------------------------------------------------------------+
//|                                     StackFlip_HFT_X_v3_00.mq5    |
//|  Tick-speed two-sided scalper for ANY symbol (Gold, BTC, FX ..)  |
//+------------------------------------------------------------------+
//| WHAT IT DOES                                                     |
//|  - 8 strategies, BUY and SELL, no fixed filter (no trend rule,   |
//|    no ADX gate, no anti-chase): LEARNING decides what it takes.  |
//|     0 Tick burst (HFT): 5 s tick momentum + 20 s micro breakout  |
//|     1 Holy Grail EMA20 tag + break   2 Liquidity sweep + MSS     |
//|     3 FVG 50% (CE) retest            4 Bollinger squeeze release |
//|     5 Engulfing at EMA20             6 RSI-2 dip / rip           |
//|     7 Inside-bar breakout   (1-7 on closed M1 candles)           |
//|  - LEARNING (shadow): every signal of every strategy is traded   |
//|    ON PAPER first, with the real exits and the spread paid.      |
//|    Each strategy is scored twice, with the M5 trend and against  |
//|    it (16 arms). Score = running average of the paper result in  |
//|    units (R). An arm trades REAL money only when it has 20+     |
//|    paper trades and a score of +0.20 or better (LIVE); it drops |
//|    to TEST as soon as its score falls. When two LIVE signals come|
//|    together the better score is taken. Scores survive restarts.  |
//|  - PROFIT EXIT learned: each arm remembers how far its trades    |
//|    usually run (MFE). At 80% of that run the trailing tightens   |
//|    to 0.5u to bank the profit.                                   |
//|  - Fixed lot for every entry and every pyramid add.              |
//|  - Pyramids only while the trade is in running profit.           |
//|  - No broker SL / TP. Exits are virtual (EA-side), tick by tick. |
//|                                                                  |
//| INPUTS (only two)                                                |
//|  InpLotSize       = 0.01  fixed lot per order                    |
//|  InpMaxDailyDDPct = 0     loss of THIS EA's own trades today, in |
//|                           % of day-start equity: close + stop    |
//|                           until the next day (0 = off)           |
//|                                                                  |
//| BUILT IN                                                         |
//|  Unit u: tick burst max(0.12 x ATR14(M1), 1 x spread),           |
//|          M1 setups  max(0.5 x ATR14(M1), 2 x spread).            |
//|  Exit, every tick:                                               |
//|   - virtual stop 2u from the first entry                         |
//|   - after +1u: trailing line 1u behind the best price, never     |
//|     below average price + 0.3u                                   |
//|   - learned profit lock: trailing 0.5u after 80% of the arm's    |
//|     usual run (at least 2u)                                      |
//|   - time stop without trailing: tick burst 90 s if +1u / 180 s,  |
//|     M1 setups 6 min if +1u / 10 min                              |
//|   - flip: opposite signal, trade not trailing yet, and the other |
//|     arm has a better learned score                               |
//|  Pyramid: trailing active, every 1.5u beyond the last add, max 5.|
//|  Re-entry: 1 s after a close (15 s for the same arm after a loss)|
//|  Order pacing: at least 0.5 s between orders; 30 s pause after a |
//|   "too many requests" reply (brokers block spammers).            |
//|  Stop-out guard (only when this EA's own trades are losing),     |
//|  margin check before sending, lot split at the                   |
//|   broker maximum, filling by symbol, slippage = max(30, 2x       |
//|   spread), no orders while the market is closed, restart-safe    |
//|   state, one chart per symbol, magic made from the symbol name.  |
//|                                                                  |
//| WHAT IT NEVER DOES                                               |
//|  - No spread filter, no news / session block.                    |
//|  - Never touches trades of other EAs, manual trades or other     |
//|    symbols. On a NETTING account it does not trade while another |
//|    position is open on the same symbol.                          |
//|                                                                  |
//| RISK: this is not exchange HFT (MT5 retail latency is ~10-200 ms)|
//| Spread and commission are paid on every trade, so cost decides  |
//| the result. Some brokers forbid trades held for seconds and can  |
//| cancel the profit: check your broker's rules. Backtest with      |
//| "Every tick based on real ticks". Demo first. No profit promised.|
//+------------------------------------------------------------------+
#property copyright "StackFlip HFT X"
#property version   "3.00"
#property description "Tick-speed scalper with 8 strategies chosen by learning. Fixed lot, pyramids in profit, learned profit exit."

#include <Trade/Trade.mqh>

input double InpLotSize       = 0.01;  // Lot size (fixed: every entry and every pyramid add)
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
const int    M1_BARS         = 130;
const int    LATE_SEC        = 30;    // an M1 bar first seen later than this is not traded
const int    NSTRAT          = 8;
const int    NARMS           = 16;    // strategy x (with / against the M5 trend)
const double L_ALPHA         = 0.06;  // learning speed (about the last 30 paper trades count)
const int    L_MIN_N         = 20;    // paper trades before an arm may trade real money
const double L_LIVE_R        = 0.20;  // score (R) an arm needs to trade real money
const int    MAX_SHADOW      = 64;    // shadow (paper) trades kept open at once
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

int hATR1 = INVALID_HANDLE, hE21_5 = INVALID_HANDLE, hE34_5 = INVALID_HANDLE, hE20 = INVALID_HANDLE, hRSI2 = INVALID_HANDLE;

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
int      g_Trend       = 0;
int      g_Sig         = 0;     // chosen signal this tick (+1 / -1)
int      g_SigArm      = -1;
int      g_M1Sig[8];            // M1 signals of the current bar, per strategy
datetime g_M1Bar       = 0;
long     g_LossArmMs[16];
double   g_LN[16], g_LR[16], g_LM[16];
string   g_LastPick    = "-";
long     g_SeenTick    = 0;     // signals seen this run (diagnostics)
long     g_SeenM1      = 0;
//--- shadow (paper) trades: every signal of every arm is traded on paper with the real exit rules
bool     g_VOn[64];
int      g_VArm[64], g_VDir[64], g_VPhase[64];
double   g_VEntry[64], g_VU[64], g_VBest[64], g_VLine[64];
long     g_VMs[64];
datetime g_VBar[16];             // M1 arms: one paper trade per arm and bar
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

void ConfigureTradeFilling()
{
   long fl = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fl & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)      g_Trade.SetTypeFilling(ORDER_FILLING_FOK);
   else if((fl & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC) g_Trade.SetTypeFilling(ORDER_FILLING_IOC);
   else                                                     g_Trade.SetTypeFilling(ORDER_FILLING_RETURN);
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

double BaseLot()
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
      if(!IsMine()) continue;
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
   g_HaveState = true;
}

void ClearState()
{
   string k[] = {"dir", "line", "best", "phase", "adds", "last", "entry", "u", "ems", "arm"};
   for(int i = 0; i < ArraySize(k); i++) GlobalVariableDel(GVKey(k[i]));
   g_Dir = 0; g_Line = 0.0; g_Best = 0.0; g_Phase = 1; g_Adds = 0;
   g_LastAdd = 0.0; g_EntryPx = 0.0; g_EntryA = 0.0; g_EntryMs = 0; g_Arm = 0;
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
   return pnl;
}

double DDUsedPct()
{
   double start = DayStartEquity();
   if(start <= 0.0) return 0.0;
   double own = OwnClosedToday() + OwnFloating();
   return MathMax(0.0, -own / start * 100.0);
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

// the 7 M1 setups on the closed bar (index 1), both sides, no filter. false = data not ready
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
   }
   return "?";
}

string ArmName(int arm) { return StratName(arm / 2) + ((arm % 2 == 0) ? " (with trend)" : " (vs trend)"); }

int ArmOf(int strat, int dir) { return strat * 2 + ((g_Trend != 0 && dir == g_Trend) ? 0 : 1); }

string LKey(int arm, string k) { return GVKey("S" + IntegerToString(arm) + k); }   // "S" = shadow learning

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
      g_LossArmMs[a] = 0;
      g_VBar[a] = 0;
   }
   for(int v = 0; v < MAX_SHADOW; v++) g_VOn[v] = false;
}

void SaveArm(int a)
{
   GlobalVariableSet(LKey(a, "n"), g_LN[a]);
   GlobalVariableSet(LKey(a, "r"), g_LR[a]);
   GlobalVariableSet(LKey(a, "m"), g_LM[a]);
}

// an arm trades real money only after it proved itself on paper
bool ArmLive(int a) { return g_LN[a] >= L_MIN_N && g_LR[a] >= L_LIVE_R; }

void LearnUpdate(int a, double r, double mfe)
{
   if(a < 0 || a >= NARMS) return;
   r = MathMax(-5.0, MathMin(10.0, r));
   bool was = ArmLive(a);
   g_LN[a] += 1.0;
   g_LR[a] = (g_LN[a] <= 1.0) ? r : (1.0 - L_ALPHA) * g_LR[a] + L_ALPHA * r;
   if(mfe > 0.0) g_LM[a] = (1.0 - L_ALPHA) * g_LM[a] + L_ALPHA * MathMin(20.0, mfe);
   SaveArm(a);
   g_ShadowDone++;
   bool now = ArmLive(a);
   if(now != was)
      Print(StringFormat("Learning: %s is now %s (score %+.2f after %.0f paper trades)", ArmName(a),
                         now ? "LIVE" : "back on TEST", g_LR[a], g_LN[a]));
}

// open a paper trade for this arm (one at a time per arm)
void ShadowOpen(int a, int dir, double u, long now)
{
   if(a < 0 || a >= NARMS || dir == 0 || u <= 0.0) return;
   if(a / 2 > 0)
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
         double cand = (d > 0) ? MathMax(be, tr) : MathMin(be, tr);
         if(g_VLine[v] <= 0.0 || (d > 0 && cand > g_VLine[v]) || (d < 0 && cand < g_VLine[v])) g_VLine[v] = cand;
         if((d > 0 && px <= g_VLine[v]) || (d < 0 && px >= g_VLine[v])) close = true;
      }
      else
      {
         double stop = e - d * STOP_U * u;
         if((d > 0 && px <= stop) || (d < 0 && px >= stop)) close = true;
         long held = (now - g_VMs[v]) / 1000;
         bool tick = (a / 2 == 0);
         double res = (d > 0) ? px - e : e - px;
         if(held >= (tick ? TIME_PROFIT_S : M1_TIME_PROFIT_S) && res >= TIME_PROFIT_MIN_U * u) close = true;
         if(held >= (tick ? TIME_MAX_S : M1_TIME_MAX_S)) close = true;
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
   if(a >= 0 && a < NARMS && pnl < 0.0) g_LossArmMs[a] = NowMs();
   if(pnl >= 0.0) g_Wins++; else g_Losses++;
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
      if(!ArmLive(a)) continue;
      if(g_LossArmMs[a] > 0 && now - g_LossArmMs[a] < LOSS_PAUSE_MS) continue;
      double sc = g_LR[a] + ((s > 0) ? 0.001 : 0.0);      // tie: prefer the M1 setup
      if(sc > bestScore) { bestScore = sc; g_Sig = d; g_SigArm = a; }
   }
}

int TrendDirM5()
{
   double a = BufVal(hE21_5, 1), b = BufVal(hE34_5, 1);
   if(a <= 0.0 || b <= 0.0) return 0;
   return (a > b) ? 1 : ((a < b) ? -1 : 0);
}

//+------------------------------------------------------------------+
//| Orders                                                           |
//+------------------------------------------------------------------+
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
      Print("Basket close: ", reason, StringFormat(" | P/L %.2f", pnl));
      LearnFromClose(pnl);
      g_LastCloseMs = NowMs();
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
      if(!IsMine()) continue;
      if(CloseRecentlySent(tk)) continue;
      MarkCloseSent(tk);
      bool closed = g_Trade.PositionClose(tk, DevPoints());
      g_LastOrderMs = NowMs();
      if(g_Trade.ResultRetcode() == TRADE_RETCODE_TOO_MANY_REQUESTS) g_BusyUntil = g_LastOrderMs + BUSY_PAUSE_MS;
      if(!closed)
      {
         Print("Close failed ", tk, " | ", g_Trade.ResultRetcode(), " ", g_Trade.ResultRetcodeDescription());
         if(g_Trade.ResultRetcode() == TRADE_RETCODE_MARKET_CLOSED) break;
      }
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

// send the fixed lot (split at the broker maximum); true if anything was filled
bool SendLot(int dir, string tag)
{
   double lot = BaseLot();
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
      if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL && rc != TRADE_RETCODE_PLACED))
      {
         Print("Order failed (", tag, ") | ", rc, " ", g_Trade.ResultRetcodeDescription());
         g_Status = "ORDER FAILED: " + g_Trade.ResultRetcodeDescription();
         break;
      }
      any = true;
      left = NormalizeDouble(left - v, LotDigits());
   }
   return any;
}


bool OrderPaceOk(long now)
{
   if(now < g_BusyUntil) { g_Status = "PAUSE: broker said too many requests"; return false; }
   return (now - g_LastOrderMs >= ORDER_GAP_MS);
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
      double cand = (g_Dir > 0) ? MathMax(be, tr) : MathMin(be, tr);
      if(g_Line <= 0.0 || (g_Dir > 0 && cand > g_Line) || (g_Dir < 0 && cand < g_Line))
      { g_Line = cand; changed = true; }
   }
   if(changed) SaveState();

   if(g_Phase == 1)
   {
      double stop = g_EntryPx - g_Dir * STOP_U * u;
      if((g_Dir > 0 && px <= stop) || (g_Dir < 0 && px >= stop)) { CloseAll("STOP 2u", pnl); return; }
      long held = (now - g_EntryMs) / 1000;
      bool tick = (g_Arm / 2 == 0);
      double runU = (g_Dir > 0) ? (px - avg) / u : (avg - px) / u;
      if(held >= (tick ? TIME_PROFIT_S : M1_TIME_PROFIT_S) && runU >= TIME_PROFIT_MIN_U) { CloseAll("TIME (in profit)", pnl); return; }
      if(held >= (tick ? TIME_MAX_S : M1_TIME_MAX_S))                    { CloseAll("TIME STOP", pnl); return; }
   }
   else if(g_Line > 0.0)
   {
      if((g_Dir > 0 && px <= g_Line) || (g_Dir < 0 && px >= g_Line)) { CloseAll(g_Phase == 3 ? "PROFIT LOCK" : "TRAIL", pnl); return; }
   }

   // flip: only a fresh (not yet trailing) trade, and only to an arm that learned better than this one
   if(g_Phase == 1 && g_Sig == -g_Dir && g_SigArm >= 0 && g_LR[g_SigArm] > g_LR[g_Arm])
   { CloseAll("FLIP (" + ArmName(g_SigArm) + ")", pnl); return; }

   // pyramid in running profit
   if(g_Phase >= 2 && g_Adds < MAX_ADDS && pnl > 0.0)
   {
      double step = (g_Dir > 0) ? px - g_LastAdd : g_LastAdd - px;
      if(step >= ADD_STEP_U * u && OrderPaceOk(now) && !DDLocked() && IsOpenAllowed() && InTradeSession() &&
         !HasInFlightOrders() && !(g_Netting && ForeignOnSymbol()))
      {
         int before = CountMine();
         bool sent = SendLot(g_Dir, "add " + IntegerToString(g_Adds + 1));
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
   if(now - g_LastCloseMs < REENTRY_MS) return;
   if(!OrderPaceOk(now)) return;
   if(!IsOpenAllowed())  { g_Status = "WAIT: TRADING DISABLED"; return; }
   if(!InTradeSession()) { g_Status = "WAIT: MARKET CLOSED"; return; }
   if(HasInFlightOrders()) return;
   if(g_Netting && ForeignOnSymbol()) { g_Status = "WAIT: OTHER POSITION ON SYMBOL (netting)"; return; }
   int arm = g_SigArm;
   if(arm < 0) return;
   double u = (arm / 2 == 0) ? UnitU() : UnitM1();
   if(u <= 0.0) return;
   int dir = g_Sig;
   if(!SendLot(dir, StratName(arm / 2) + (dir > 0 ? " B" : " S")))
   {
      if(CountMine() == 0) return;          // nothing filled
   }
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
   SaveState();
   if(arm / 2 > 0) g_M1Sig[arm / 2] = 0;     // one entry per M1 setup and bar
   g_Trades++;
   g_LastPick = ArmName(arm);
   g_Status = StringFormat("OPEN %s | %s", dir > 0 ? "BUY" : "SELL", g_LastPick);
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
   DbRect("bg", DB_X, DB_Y, DB_W, 30 * DB_LH + 10, clrMidnightBlue, clrDodgerBlue);
   DbRect("head", DB_X, DB_Y, DB_W, 24, clrDodgerBlue, clrDodgerBlue);
   DbText("title", x, y - 2, "STACKFLIP HFT X  v3.00", clrWhite, 10, true);
   DbText("sym", DB_X + DB_W - 120, y - 2, _Symbol, clrGold, 10, true);
   DbText("dot", DB_X + DB_W - 22, y - 4, "l", live ? clrLime : clrTomato, 12);
   ObjectSetString(0, DbName("dot"), OBJPROP_FONT, "Wingdings");          // "l" = filled circle
   y += 26;

   //--- account
   y = DbSection("s_acc", y, "ACCOUNT");
   double today = OwnClosedToday() + pnl;
   long done = g_Wins + g_Losses;
   DbText("a1", x,  y, StringFormat("Lot     %s", DoubleToString(BaseLot(), 2)), clrWhiteSmoke);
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
   string tr = (g_Trend > 0) ? "UP" : ((g_Trend < 0) ? "DOWN" : "-");
   DbText("m1", x,  y, "Trend M5  " + tr, (g_Trend > 0) ? clrLime : ((g_Trend < 0) ? clrTomato : clrSilver), 9, true);
   DbText("m2", x2, y, "Spread  " + DoubleToString(SpreadPrice(), _Digits), clrWhiteSmoke);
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
      DbText("p6", x2, y, " ", clrSilver);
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
   }
   y += DB_LH;
   DbText("st", x, y, "Status: " + StringSubstr(g_Status, 0, 52), clrYellow);
   y += DB_LH;
   DbText("lc", x, y, "Last close: " + StringSubstr(g_LastClose, 0, 48), clrSilver);
   y += DB_LH + 4;

   //--- learning
   y = DbSection("s_lrn", y, "LEARNING  (paper trades / score / LIVE)");
   DbText("lh", x, y, "Strategy      with trend      vs trend", clrGray, 8);
   y += DB_LH;
   for(int st = 0; st < NSTRAT; st++)
   {
      int aw = st * 2, av = st * 2 + 1;
      bool mw = ArmLive(aw), mv = ArmLive(av);
      string k = IntegerToString(st);
      DbText("ln" + k, x, y, StratName(st), clrWhiteSmoke);
      DbText("lw" + k, x + 112, y, StringFormat("%3.0f %+5.2f %s", g_LN[aw], g_LR[aw], mw ? "LIVE" : "test"),
             mw ? clrLime : (g_LN[aw] > 0.0 ? (g_LR[aw] < 0.0 ? clrTomato : clrSilver) : clrGray));
      DbText("lv" + k, x + 240, y, StringFormat("%3.0f %+5.2f %s", g_LN[av], g_LR[av], mv ? "LIVE" : "test"),
             mv ? clrLime : (g_LN[av] > 0.0 ? (g_LR[av] < 0.0 ? clrTomato : clrSilver) : clrGray));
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
   hE21_5 = iMA(_Symbol, TF_T1, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE34_5 = iMA(_Symbol, TF_T1, 34, 0, MODE_EMA, PRICE_CLOSE);
   hE20   = iMA(_Symbol, TF_ENTRY, 20, 0, MODE_EMA, PRICE_CLOSE);
   hRSI2  = iRSI(_Symbol, TF_ENTRY, 2, PRICE_CLOSE);
   if(hATR1 == INVALID_HANDLE || hE21_5 == INVALID_HANDLE || hE34_5 == INVALID_HANDLE ||
      hE20 == INVALID_HANDLE || hRSI2 == INVALID_HANDLE)
   {
      Print("Indicator handle failed: ", GetLastError());
      return INIT_FAILED;
   }

   int count, dir; double lots, pnl, avg, firstPx, lastPx; bool mixed;
   GetBasket(count, dir, lots, pnl, avg, firstPx, lastPx, mixed);
   LoadState(count, dir, firstPx, lastPx);
   LoadLearning();
   for(int s = 0; s < NSTRAT; s++) g_M1Sig[s] = 0;
   DayStartEquity();
   Print(StringFormat("StackFlip HFT X v3.00 on %s | magic %s | lot %.2f | max daily DD %.1f%% | %s account",
                      _Symbol, IntegerToString((long)g_Magic), BaseLot(), InpMaxDailyDDPct, g_Netting ? "NETTING" : "HEDGING"));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(hATR1  != INVALID_HANDLE) IndicatorRelease(hATR1);
   if(hE21_5 != INVALID_HANDLE) IndicatorRelease(hE21_5);
   if(hE34_5 != INVALID_HANDLE) IndicatorRelease(hE34_5);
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
void OnTick()
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   long now = NowMs();
   if(bid > 0.0 && ask > 0.0) PushTick(now, (bid + ask) / 2.0);

   int count, dir; double lots, pnl, avg, firstPx, lastPx; bool mixed;
   GetBasket(count, dir, lots, pnl, avg, firstPx, lastPx, mixed);
   if(!IsOwner())
   {
      g_Status = "STANDBY: another chart already runs " + _Symbol;
      g_HaveState = false;
      UpdatePanel(count, lots, pnl);
      return;
   }

   g_Trend = TrendDirM5();
   // M1 setups: read once per bar (again on the next tick if data was not ready; stale bars skipped)
   datetime bar0 = iTime(_Symbol, TF_ENTRY, 0);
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
         for(int s = 1; s < NSTRAT; s++) if(g_M1Sig[s] != 0) g_SeenM1++;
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
      else g_Status = "LOCKED: MAX DAILY DD (until next day)";
      UpdatePanel(count, lots, pnl);
      return;
   }

   if(count > 0)
   {
      if(g_Closing || mixed)
         CloseAll(mixed ? "MIXED SIDES" : "RETRY", pnl);
      else
      {
         double ml = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
         if(ml > 0.0 && ml < GuardLevel() && pnl < 0.0)     // only when this EA's own trades are losing
            CloseAll(StringFormat("STOP-OUT GUARD (margin %.0f%%)", ml), pnl);
         else
            ManageBasket(pnl, avg, now);
      }
   }
   else
      TryEntry(now);

   UpdatePanel(count, lots, pnl);
}
//+------------------------------------------------------------------+
