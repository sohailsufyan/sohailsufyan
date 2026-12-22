//+------------------------------------------------------------------+
//|                                  StackFlip_Scalper_X_v2_00.mq5   |
//|  Pure two-sided M1 scalper for ANY symbol (Gold, BTC, FX, oil..) |
//+------------------------------------------------------------------+
//| WHAT IT DOES                                                     |
//|  - Scalps on closed M1 candles, BUY and SELL (never one side     |
//|    only), always in the scalping trend direction.                |
//|  - Fixed lot for every entry and every pyramid add.              |
//|  - Pyramids: adds the same lot only while the basket is in       |
//|    running profit (break-even already locked).                   |
//|  - No broker SL / TP. Exits are virtual (EA-side):               |
//|    3-phase smart trailing, opposite-signal flip, stagnation exit.|
//|  - Max daily drawdown: closes this EA's trades and stops new     |
//|    entries until the next server day.                            |
//|                                                                  |
//| INPUTS (only two)                                                |
//|  InpLotSize       = 0.01  fixed lot per order                    |
//|  InpMaxDailyDDPct = 10.0  account equity drop from the day start |
//|                           (0 = off)                              |
//|                                                                  |
//| BUILT IN (from the playbook, scalping + two-sided only)          |
//|  Trend (2 of 3): M5 EMA21/34, M15 EMA21/34, M1 close vs EMA50.   |
//|  Entry triggers (any one, closed M1 bar, trend direction):       |
//|   1 Holy Grail: ADX(M5)>=25, pullback tags EMA20, break of the   |
//|     tag candle high/low                                          |
//|   2 Liquidity sweep + MSS (body close beyond the minor swing)    |
//|   3 FVG 50% (CE) retest after a displacement candle              |
//|   4 Bollinger squeeze release (bottom 20% width, close outside)  |
//|   5 Engulfing at EMA20                                           |
//|   6 RSI-2 dip / rip in trend                                     |
//|   7 Inside-bar breakout                                          |
//|  Anti-chase: no entry more than 1.5 ATR(M5) away from EMA20.     |
//|  Trailing (unit A = ATR14 M5, at least 3x spread):               |
//|   Phase 1  survival cushion 2.5A, checked on M1 close (wicks are |
//|            ignored), emergency tick stop at 4A                   |
//|   Phase 2  after 1.5A in favour: line = average price + 0.3A     |
//|   Phase 3  after 2.5A: chandelier from the best price, 2A,       |
//|            tighter by 0.15A per pyramid add (never below 1A)     |
//|  Pyramid: up to 8 adds, phase 2+, every 1A beyond the last add,  |
//|           only on an M1 close in the trade direction.            |
//|  Flip: opposite signal closes the basket, the new side opens.    |
//|  Stagnation: 8 M1 bars in phase 1 and basket > 0 -> close.       |
//|  Stop-out guard: margin level < broker stop-out + 50 -> close.   |
//|  Broker safety: lot normalised and split at the broker max,      |
//|   margin checked before sending (no "no money" rejects), filling |
//|   mode by symbol, slippage = max(30, 2x spread), no orders while |
//|   the market is closed, closes throttled (no spam on disconnect).|
//|  Magic number: made from the symbol name, so every symbol is     |
//|   separate. It only ever touches its own trades. A second chart  |
//|   of the same symbol stands by (one chart per symbol).           |
//|  Lot too big for the account (stop-out guard would close it at   |
//|   once): the entry is skipped, not sent.                         |
//|                                                                  |
//| WHAT IT NEVER DOES                                               |
//|  - No spread filter, no news / session block, no swing trades.   |
//|  - Never closes or changes trades of other EAs, manual trades or |
//|    other symbols. On a NETTING account it does not trade while   |
//|    another position is open on the same symbol.                  |
//|                                                                  |
//| RISK: high-risk scalper with pyramiding. The daily DD is the     |
//| only loss limit you set. Losses can be larger than expected on   |
//| gaps and spikes. Test on demo first. No profit is promised.      |
//+------------------------------------------------------------------+
#property copyright "StackFlip Scalper X"
#property version   "2.00"
#property description "Pure two-sided M1 scalper, any symbol. Fixed lot, pyramids in profit, smart trailing, daily DD lock."

#include <Trade/Trade.mqh>

input double InpLotSize       = 0.01;  // Lot size (fixed: every entry and every pyramid add)
input double InpMaxDailyDDPct = 10.0;  // Max daily drawdown % of day-start equity (0 = off)

//--- built-in settings (not inputs on purpose)
const string EA_TAG = "SFX";
#define TF_ENTRY        PERIOD_M1
#define TF_T1           PERIOD_M5
#define TF_T2           PERIOD_M15
const int    MAX_ADDS        = 8;     // pyramid adds on top of the first entry
const double CUSHION_A       = 2.5;   // phase 1 survival cushion (M1 close beyond it)
const double EMERG_A         = 4.0;   // phase 1 emergency tick stop
const double BE_TRIGGER_A    = 1.5;   // phase 2 starts
const double BE_LOCK_A       = 0.3;   // phase 2 line above / below the average price
const double CHAND_START_A   = 2.5;   // phase 3 starts
const double CHAND_A         = 2.0;   // chandelier distance
const double CHAND_STEP_A    = 0.15;  // tighter per pyramid add
const double CHAND_MIN_A     = 1.0;
const double ADD_STEP_A      = 1.0;   // pyramid spacing
const double CHASE_A         = 1.5;   // anti-chase distance from EMA20
const double HG_ADX          = 25.0;  // Holy Grail ADX
const int    STAG_BARS       = 8;     // stagnation exit (M1 bars)
const double GUARD_ADD       = 50.0;  // stop-out guard: broker stop-out + this
const int    BASE_DEV        = 30;    // base slippage (points)
const int    CLOSE_RETRY_SEC = 2;
const int    ENTRY_TRIES     = 3;     // send attempts per M1 bar
const int    M1_BARS         = 130;
const int    LATE_SEC        = 30;    // a bar first seen later than this is not traded (stale signal)

CTrade g_Trade;
ulong  g_Magic = 0;

//--- indicator handles
int hATR5 = INVALID_HANDLE, hATR1 = INVALID_HANDLE;
int hE20 = INVALID_HANDLE, hE50 = INVALID_HANDLE;
int hE21_5 = INVALID_HANDLE, hE34_5 = INVALID_HANDLE, hE21_15 = INVALID_HANDLE, hE34_15 = INVALID_HANDLE;
int hRSI2 = INVALID_HANDLE;

//--- basket state (saved in terminal global variables: restart-safe)
int      g_Dir      = 0;     // +1 buy basket, -1 sell basket, 0 none
double   g_Line     = 0.0;   // trailing line (phase 2/3)
double   g_Best     = 0.0;   // best price since the first entry
int      g_Phase    = 1;
int      g_Adds     = 0;
double   g_LastAdd  = 0.0;   // price of the last entry / add
double   g_EntryPx  = 0.0;   // price of the first entry
double   g_EntryA   = 0.0;   // unit A at the first entry
datetime g_EntryBar = 0;     // M1 bar time of the first entry
bool     g_HaveState = false;

//--- run-time
datetime g_LastBar     = 0;
int      g_Sig         = 0;
string   g_SigName     = "-";
datetime g_SigBar      = 0;
int      g_Trend       = 0;
double   g_Adx         = 0.0;
datetime g_EntryTryBar = 0;
int      g_EntryTries  = 0;
datetime g_LastTry     = 0;
datetime g_BlockBar    = 0;   // no same-side re-entry in the bar of a losing close
int      g_BlockDir    = 0;
bool     g_Closing     = false;
string   g_Status      = "START";
string   g_LastClose   = "-";
bool     g_Netting     = false;
bool     g_HasSessions = true;
bool     g_LotWarned   = false;
uint     g_LastPanel   = 0;
double   g_Token       = 0.0;   // this chart's id for the one-chart-per-symbol lock
ulong    g_CloseTk[];
datetime g_CloseAt[];

//+------------------------------------------------------------------+
//| Small helpers                                                    |
//+------------------------------------------------------------------+
ulong MakeMagic()
{
   uint h = 5381;
   int n = StringLen(_Symbol);
   for(int i = 0; i < n; i++)
      h = h * 33 + (uint)StringGetCharacter(_Symbol, i);
   return (ulong)(610000 + (h % 89999));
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

int Sgn(double v) { return (v > 0.0) ? 1 : ((v < 0.0) ? -1 : 0); }

double SpreadPrice()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask > 0.0 && bid > 0.0 && ask >= bid) return ask - bid;
   return (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
}

// unit A: ATR(14) on M5, never smaller than 3x the live spread
double UnitA()
{
   double a = BufVal(hATR5, 1);
   double floorA = 3.0 * SpreadPrice();
   if(a < floorA) a = floorA;
   return a;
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
   GlobalVariableSet(GVKey("ea"),    g_EntryA);
   GlobalVariableSet(GVKey("ebar"),  (double)g_EntryBar);
   g_HaveState = true;
}

void ClearState()
{
   string k[] = {"dir", "line", "best", "phase", "adds", "last", "entry", "ea", "ebar"};
   for(int i = 0; i < ArraySize(k); i++) GlobalVariableDel(GVKey(k[i]));
   g_Dir = 0; g_Line = 0.0; g_Best = 0.0; g_Phase = 1; g_Adds = 0;
   g_LastAdd = 0.0; g_EntryPx = 0.0; g_EntryA = 0.0; g_EntryBar = 0;
   g_HaveState = false;
}

// load saved state; rebuild it from the open positions when missing or not matching
void LoadState(int count, int dir, double firstPx, double lastPx)
{
   if(count <= 0) { ClearState(); return; }
   bool ok = GlobalVariableCheck(GVKey("dir")) && GlobalVariableCheck(GVKey("entry")) &&
             (int)GlobalVariableGet(GVKey("dir")) == dir;
   if(ok)
   {
      g_Dir      = dir;
      g_Line     = GlobalVariableGet(GVKey("line"));
      g_Best     = GlobalVariableGet(GVKey("best"));
      g_Phase    = (int)GlobalVariableGet(GVKey("phase"));
      g_Adds     = (int)GlobalVariableGet(GVKey("adds"));
      g_LastAdd  = GlobalVariableGet(GVKey("last"));
      g_EntryPx  = GlobalVariableGet(GVKey("entry"));
      g_EntryA   = GlobalVariableGet(GVKey("ea"));
      g_EntryBar = (datetime)(long)GlobalVariableGet(GVKey("ebar"));
      if(g_Phase < 1 || g_Phase > 3) g_Phase = 1;
      if(g_Adds < 0) g_Adds = 0;
      if(g_EntryPx <= 0.0) g_EntryPx = firstPx;
      if(g_LastAdd <= 0.0) g_LastAdd = lastPx;
      if(g_Best <= 0.0) g_Best = g_EntryPx;
      if(g_EntryA <= 0.0) g_EntryA = UnitA();
      g_HaveState = true;
      return;
   }
   g_Dir      = dir;
   g_Line     = 0.0;
   g_Phase    = 1;
   g_Adds     = g_Netting ? 0 : MathMax(0, count - 1);
   g_EntryPx  = firstPx;
   g_LastAdd  = lastPx;
   g_Best     = firstPx;
   g_EntryA   = UnitA();
   g_EntryBar = iTime(_Symbol, TF_ENTRY, 0);
   SaveState();
   Print("Basket state rebuilt from ", count, " open position(s).");
}

//+------------------------------------------------------------------+
//| Daily drawdown (account equity from the day start)               |
//+------------------------------------------------------------------+
int DayNumber()
{
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   return t.year * 10000 + t.mon * 100 + t.day;
}

string DDKey(string k)
{
   return EA_TAG + "_DD_" + IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN)) + "_" + k;
}

double DayStartEquity()
{
   int day = DayNumber();
   string kd = DDKey("day"), ke = DDKey("eq");
   if(!GlobalVariableCheck(kd) || (int)GlobalVariableGet(kd) != day || !GlobalVariableCheck(ke))
   {
      GlobalVariableSet(ke, AccountInfoDouble(ACCOUNT_EQUITY));
      GlobalVariableSet(kd, day);
   }
   return GlobalVariableGet(ke);
}

bool DDLocked()
{
   if(InpMaxDailyDDPct <= 0.0) return false;
   string kl = DDKey("lock");
   int day = DayNumber();
   if(GlobalVariableCheck(kl) && (int)GlobalVariableGet(kl) == day) return true;
   double start = DayStartEquity();
   if(start <= 0.0) return false;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq <= start * (1.0 - InpMaxDailyDDPct / 100.0))
   {
      GlobalVariableSet(kl, day);
      Print(StringFormat("MAX DAILY DD hit: equity %.2f, day start %.2f (%.1f%%). No new trades until the next day.",
                         eq, start, InpMaxDailyDDPct));
      return true;
   }
   return false;
}

double DDUsedPct()
{
   double start = DayStartEquity();
   if(start <= 0.0) return 0.0;
   return MathMax(0.0, (start - AccountInfoDouble(ACCOUNT_EQUITY)) / start * 100.0);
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
//| ADX (Wilder) from closed bars                                    |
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

//+------------------------------------------------------------------+
//| Trend: 2 of 3 must agree                                         |
//+------------------------------------------------------------------+
int TrendDir(double close1, double e50)
{
   double a = BufVal(hE21_5, 1), b = BufVal(hE34_5, 1);
   double c = BufVal(hE21_15, 1), d = BufVal(hE34_15, 1);
   if(a <= 0.0 || b <= 0.0 || c <= 0.0 || d <= 0.0 || e50 <= 0.0) return 0;
   int s = Sgn(a - b) + Sgn(c - d) + Sgn(close1 - e50);
   if(s >= 2)  return 1;
   if(s <= -2) return -1;
   return 0;
}

//+------------------------------------------------------------------+
//| Bollinger(20,2) width / bands at bar j of a series close array   |
//+------------------------------------------------------------------+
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
//| Signal engine (closed M1 bar = index 1)                          |
//+------------------------------------------------------------------+
int EvaluateSignal(string &name, bool &ready)
{
   name = "-";
   ready = false;
   MqlRates m[];
   ArraySetAsSeries(m, true);
   if(CopyRates(_Symbol, TF_ENTRY, 0, M1_BARS, m) < M1_BARS) return 0;
   double ema[], rsi[];
   ArraySetAsSeries(ema, true);
   ArraySetAsSeries(rsi, true);
   if(CopyBuffer(hE20, 0, 0, 6, ema) != 6) return 0;
   if(CopyBuffer(hRSI2, 0, 0, 4, rsi) != 4) return 0;
   for(int i = 0; i < 6; i++) if(!MathIsValidNumber(ema[i]) || ema[i] <= 0.0) return 0;
   for(int i = 0; i < 4; i++) if(!MathIsValidNumber(rsi[i])) return 0;

   double a1 = BufVal(hATR1, 1);
   double A  = UnitA();
   if(a1 <= 0.0 || A <= 0.0 || BufVal(hATR5, 1) <= 0.0) return 0;   // ATRs ready

   double e50 = BufVal(hE50, 1);
   if(e50 <= 0.0 || BufVal(hE21_5, 1) <= 0.0 || BufVal(hE34_5, 1) <= 0.0 ||
      BufVal(hE21_15, 1) <= 0.0 || BufVal(hE34_15, 1) <= 0.0) return 0;   // HTF data still loading
   ready = true;                                                        // from here a 0 means "no setup"
   g_Trend = TrendDir(m[1].close, e50);
   double adx = 0.0;
   if(CalcADX(TF_T1, 14, adx)) g_Adx = adx;
   if(g_Trend == 0) return 0;
   int t = g_Trend;

   // anti-chase: skip entries stretched far from EMA20
   if(MathAbs(m[1].close - ema[1]) > CHASE_A * A) { name = "chase skip"; return 0; }

   double o1 = m[1].open, c1 = m[1].close, h1 = m[1].high, l1 = m[1].low;
   double rng1 = h1 - l1;
   bool bull1 = c1 > o1, bear1 = c1 < o1;

   //--- 1 Holy Grail: tag of EMA20 on bar 2, break of its high / low on bar 1
   if(g_Adx >= HG_ADX)
   {
      if(t > 0 && m[3].close > ema[3] && m[2].low <= ema[2] && m[2].close >= ema[2] - 0.2 * a1 && c1 > m[2].high)
      { name = "HolyGrail"; return 1; }
      if(t < 0 && m[3].close < ema[3] && m[2].high >= ema[2] && m[2].close <= ema[2] + 0.2 * a1 && c1 < m[2].low)
      { name = "HolyGrail"; return -1; }
   }

   //--- 2 Liquidity sweep + MSS (body close beyond the minor swing)
   {
      double swL = m[6].low, swH = m[6].high;
      for(int k = 7; k <= 25; k++) { swL = MathMin(swL, m[k].low); swH = MathMax(swH, m[k].high); }
      double minorH = m[2].high, minorL = m[2].low;
      for(int k = 3; k <= 5; k++) { minorH = MathMax(minorH, m[k].high); minorL = MathMin(minorL, m[k].low); }
      bool body = rng1 > 0.0 && MathAbs(c1 - o1) >= 0.5 * rng1;
      if(t > 0 && body && bull1 && c1 > minorH)
      {
         for(int k = 2; k <= 5; k++)
            if(m[k].low < swL && m[k].close > swL) { name = "Sweep+MSS"; return 1; }
      }
      if(t < 0 && body && bear1 && c1 < minorL)
      {
         for(int k = 2; k <= 5; k++)
            if(m[k].high > swH && m[k].close < swH) { name = "Sweep+MSS"; return -1; }
      }
   }

   //--- 3 FVG 50% (CE) retest after a displacement candle (c1=i+1, c2=i, c3=i-1)
   for(int i = 3; i <= 12; i++)
   {
      double r2 = m[i].high - m[i].low;
      if(r2 < a1 || MathAbs(m[i].close - m[i].open) < 0.6 * r2) continue;
      if(t > 0 && m[i].close > m[i].open && m[i - 1].low > m[i + 1].high)
      {
         double gapLo = m[i + 1].high, ce = (m[i - 1].low + gapLo) / 2.0;
         bool alive = true;
         for(int k = 2; k <= i - 2; k++) if(m[k].close < gapLo) { alive = false; break; }
         if(alive && l1 <= ce && c1 > ce && bull1) { name = "FVG-CE"; return 1; }
         break;                          // only the most recent displacement counts
      }
      if(t < 0 && m[i].close < m[i].open && m[i - 1].high < m[i + 1].low)
      {
         double gapHi = m[i + 1].low, ce = (m[i - 1].high + gapHi) / 2.0;
         bool alive = true;
         for(int k = 2; k <= i - 2; k++) if(m[k].close > gapHi) { alive = false; break; }
         if(alive && h1 >= ce && c1 < ce && bear1) { name = "FVG-CE"; return -1; }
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
            bool squeeze = (below <= 20);                       // bottom 20%
            if(squeeze && t > 0 && c1 > up && bull1) { name = "Squeeze"; return 1; }
            if(squeeze && t < 0 && c1 < dn && bear1) { name = "Squeeze"; return -1; }
         }
      }
   }

   //--- 5 Engulfing at EMA20
   {
      double o2 = m[2].open, c2 = m[2].close;
      if(t > 0 && bull1 && c2 < o2 && c1 >= o2 && o1 <= c2 &&
         MathMin(l1, m[2].low) <= ema[1] + 0.3 * a1 && c1 > ema[1])
      { name = "Engulf@EMA"; return 1; }
      if(t < 0 && bear1 && c2 > o2 && c1 <= o2 && o1 >= c2 &&
         MathMax(h1, m[2].high) >= ema[1] - 0.3 * a1 && c1 < ema[1])
      { name = "Engulf@EMA"; return -1; }
   }

   //--- 6 RSI-2 dip / rip in trend
   if(t > 0 && rsi[2] <= 10.0 && rsi[1] > rsi[2] && bull1) { name = "RSI2 dip"; return 1; }
   if(t < 0 && rsi[2] >= 90.0 && rsi[1] < rsi[2] && bear1) { name = "RSI2 rip"; return -1; }

   //--- 7 Inside-bar breakout (mother = bar 3, inside = bar 2)
   if(m[2].high <= m[3].high && m[2].low >= m[3].low)
   {
      if(t > 0 && c1 > m[3].high) { name = "InsideBar"; return 1; }
      if(t < 0 && c1 < m[3].low)  { name = "InsideBar"; return -1; }
   }
   return 0;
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
      if(pnl < 0.0) { g_BlockDir = g_Dir; g_BlockBar = iTime(_Symbol, TF_ENTRY, 0); }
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
      if(!g_Trade.PositionClose(tk, DevPoints()))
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

//+------------------------------------------------------------------+
//| Basket management                                                |
//+------------------------------------------------------------------+
void ManageBasket(double pnl, double avg, bool newBar, double close1)
{
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(bid <= 0.0 || ask <= 0.0) return;
   double px = (g_Dir > 0) ? bid : ask;            // exit price of the basket
   double A  = UnitA();
   double eA = (g_EntryA > 0.0) ? g_EntryA : A;
   if(A <= 0.0) A = eA;
   if(eA <= 0.0) return;
   bool changed = false;

   // best price
   if(g_Dir > 0 && bid > g_Best) { g_Best = bid; changed = true; }
   if(g_Dir < 0 && (ask < g_Best || g_Best <= 0.0)) { g_Best = ask; changed = true; }
   double fav = (g_Dir > 0) ? g_Best - g_EntryPx : g_EntryPx - g_Best;

   // phases
   if(g_Phase == 1 && fav >= BE_TRIGGER_A * eA) { g_Phase = 2; changed = true; }
   if(g_Phase == 2 && fav >= CHAND_START_A * eA) { g_Phase = 3; changed = true; }
   if(g_Phase >= 2)
   {
      double be = avg + g_Dir * BE_LOCK_A * eA;
      double cand = be;
      if(g_Phase == 3)
      {
         double tr = MathMax(CHAND_MIN_A, CHAND_A - CHAND_STEP_A * g_Adds) * A;
         double ch = g_Best - g_Dir * tr;
         cand = (g_Dir > 0) ? MathMax(be, ch) : MathMin(be, ch);
      }
      if(g_Line <= 0.0 || (g_Dir > 0 && cand > g_Line) || (g_Dir < 0 && cand < g_Line))
      { g_Line = cand; changed = true; }
   }
   if(changed) SaveState();

   // exits
   if(g_Phase == 1)
   {
      double emerg = g_EntryPx - g_Dir * EMERG_A * eA;
      if((g_Dir > 0 && px <= emerg) || (g_Dir < 0 && px >= emerg)) { CloseAll("EMERGENCY STOP", pnl); return; }
      if(newBar)
      {
         double cush = g_EntryPx - g_Dir * CUSHION_A * eA;
         if((g_Dir > 0 && close1 < cush) || (g_Dir < 0 && close1 > cush)) { CloseAll("CUSHION BREAK (M1 close)", pnl); return; }
         int bars = (g_EntryBar > 0) ? iBarShift(_Symbol, TF_ENTRY, g_EntryBar, false) : 0;
         if(bars >= STAG_BARS && pnl > 0.0) { CloseAll("STAGNATION", pnl); return; }
      }
   }
   else if(g_Line > 0.0)
   {
      if((g_Dir > 0 && px <= g_Line) || (g_Dir < 0 && px >= g_Line)) { CloseAll(g_Phase == 3 ? "CHANDELIER TRAIL" : "BREAK-EVEN LOCK", pnl); return; }
   }

   // flip on an opposite signal of this bar
   if(g_SigBar == iTime(_Symbol, TF_ENTRY, 0) && g_Sig == -g_Dir) { CloseAll("FLIP (" + g_SigName + ")", pnl); return; }

   // pyramid in running profit
   if(newBar && g_Phase >= 2 && g_Adds < MAX_ADDS && pnl > 0.0)
   {
      double step = (g_Dir > 0) ? px - g_LastAdd : g_LastAdd - px;
      bool candleOk = (g_Dir > 0) ? close1 > iOpen(_Symbol, TF_ENTRY, 1) : close1 < iOpen(_Symbol, TF_ENTRY, 1);
      if(step >= ADD_STEP_A * MathMax(A, eA) && candleOk && !DDLocked() && IsOpenAllowed() && InTradeSession() &&
         !HasInFlightOrders() && !(g_Netting && ForeignOnSymbol()))
      {
         int before = CountMine();
         bool sent = SendLot(g_Dir, "add " + IntegerToString(g_Adds + 1));
         if(!sent && !g_Netting && CountMine() > before) sent = true;   // reply lost but the order was filled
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
void TryEntry()
{
   datetime bar = iTime(_Symbol, TF_ENTRY, 0);
   if(g_SigBar != bar || g_Sig == 0)
   {
      if(g_Trend > 0)      g_Status = "SCANNING: trend UP, waiting for a BUY setup";
      else if(g_Trend < 0) g_Status = "SCANNING: trend DOWN, waiting for a SELL setup";
      else                 g_Status = "SCANNING: no clear trend (M5/M15/M1 mixed)";
      return;
   }
   if(g_Sig == g_BlockDir && g_BlockBar == bar) { g_Status = "WAIT: NEXT BAR (after loss)"; return; }
   if(g_EntryTryBar != bar) { g_EntryTryBar = bar; g_EntryTries = 0; }
   if(g_EntryTries >= ENTRY_TRIES) return;
   if(TimeCurrent() - g_LastTry < 1 && g_EntryTries > 0) return;
   if(!IsOpenAllowed())  { g_Status = "WAIT: TRADING DISABLED"; return; }
   if(!InTradeSession()) { g_Status = "WAIT: MARKET CLOSED"; return; }
   if(HasInFlightOrders()) return;
   if(g_Netting && ForeignOnSymbol()) { g_Status = "WAIT: OTHER POSITION ON SYMBOL (netting)"; return; }
   double A = UnitA();
   if(A <= 0.0) return;
   g_EntryTries++;
   g_LastTry = TimeCurrent();
   if(!SendLot(g_Sig, g_SigName)) return;

   int count, dir; double lots, pnl, avg, firstPx, lastPx; bool mixed;
   GetBasket(count, dir, lots, pnl, avg, firstPx, lastPx, mixed);
   double fill = (count > 0 && avg > 0.0) ? avg
               : ((g_Sig > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID));
   g_Dir      = g_Sig;
   g_EntryPx  = fill;
   g_LastAdd  = fill;
   g_Best     = (g_Sig > 0) ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   g_Line     = 0.0;
   g_Phase    = 1;
   g_Adds     = 0;
   g_EntryA   = A;
   g_EntryBar = bar;
   SaveState();
   g_EntryTries = ENTRY_TRIES;          // one entry per bar
   g_Status = StringFormat("OPEN %s (%s)", g_Sig > 0 ? "BUY" : "SELL", g_SigName);
   Print(StringFormat("Entry %s %.2f lot | %s | A=%.5f", g_Sig > 0 ? "BUY" : "SELL", BaseLot(), g_SigName, A));
}

//+------------------------------------------------------------------+
//| Panel (chart comment)                                            |
//+------------------------------------------------------------------+
void UpdatePanel(int count, double lots, double pnl)
{
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;
   uint now = GetTickCount();
   if(now - g_LastPanel < 500) return;
   g_LastPanel = now;
   string tr = (g_Trend > 0) ? "UP" : ((g_Trend < 0) ? "DOWN" : "FLAT");
   string side = (count > 0) ? ((g_Dir > 0) ? "BUY" : "SELL") : "-";
   string s = "StackFlip Scalper X v2.00  " + _Symbol + "\n";
   s += StringFormat("Lot %.2f | Magic %s | Max DD %.1f%% (used %.1f%%)\n", BaseLot(), IntegerToString((long)g_Magic), InpMaxDailyDDPct, DDUsedPct());
   s += StringFormat("Trend %s | ADX(M5) %.1f | Signal %s\n", tr, g_Adx, g_SigName);
   s += StringFormat("Basket %s x%d (%.2f lot) | adds %d | phase %d | P/L %.2f\n", side, count, lots, g_Adds, g_Phase, pnl);
   s += StringFormat("Line %s | A %s\n", (g_Line > 0.0) ? DoubleToString(g_Line, _Digits) : "-", DoubleToString(UnitA(), _Digits));
   s += "Status: " + g_Status + "\n";
   s += "Last close: " + g_LastClose;
   Comment(s);
}

//+------------------------------------------------------------------+
//| Init / deinit                                                    |
//+------------------------------------------------------------------+
int OnInit()
{
   if(InpLotSize <= 0.0)                              { Print("Lot size must be above 0."); return INIT_PARAMETERS_INCORRECT; }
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

   hATR5   = iATR(_Symbol, TF_T1, 14);
   hATR1   = iATR(_Symbol, TF_ENTRY, 14);
   hE20    = iMA(_Symbol, TF_ENTRY, 20, 0, MODE_EMA, PRICE_CLOSE);
   hE50    = iMA(_Symbol, TF_ENTRY, 50, 0, MODE_EMA, PRICE_CLOSE);
   hE21_5  = iMA(_Symbol, TF_T1, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE34_5  = iMA(_Symbol, TF_T1, 34, 0, MODE_EMA, PRICE_CLOSE);
   hE21_15 = iMA(_Symbol, TF_T2, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE34_15 = iMA(_Symbol, TF_T2, 34, 0, MODE_EMA, PRICE_CLOSE);
   hRSI2   = iRSI(_Symbol, TF_ENTRY, 2, PRICE_CLOSE);
   if(hATR5 == INVALID_HANDLE || hATR1 == INVALID_HANDLE || hE20 == INVALID_HANDLE || hE50 == INVALID_HANDLE ||
      hE21_5 == INVALID_HANDLE || hE34_5 == INVALID_HANDLE || hE21_15 == INVALID_HANDLE || hE34_15 == INVALID_HANDLE ||
      hRSI2 == INVALID_HANDLE)
   {
      Print("Indicator handle failed: ", GetLastError());
      return INIT_FAILED;
   }

   int count, dir; double lots, pnl, avg, firstPx, lastPx; bool mixed;
   GetBasket(count, dir, lots, pnl, avg, firstPx, lastPx, mixed);
   LoadState(count, dir, firstPx, lastPx);
   DayStartEquity();
   Print(StringFormat("StackFlip Scalper X v2.00 on %s | magic %s | lot %.2f | max daily DD %.1f%% | %s account",
                      _Symbol, IntegerToString((long)g_Magic), BaseLot(), InpMaxDailyDDPct, g_Netting ? "NETTING" : "HEDGING"));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(hATR5   != INVALID_HANDLE) IndicatorRelease(hATR5);
   if(hATR1   != INVALID_HANDLE) IndicatorRelease(hATR1);
   if(hE20    != INVALID_HANDLE) IndicatorRelease(hE20);
   if(hE50    != INVALID_HANDLE) IndicatorRelease(hE50);
   if(hE21_5  != INVALID_HANDLE) IndicatorRelease(hE21_5);
   if(hE34_5  != INVALID_HANDLE) IndicatorRelease(hE34_5);
   if(hE21_15 != INVALID_HANDLE) IndicatorRelease(hE21_15);
   if(hE34_15 != INVALID_HANDLE) IndicatorRelease(hE34_15);
   if(hRSI2   != INVALID_HANDLE) IndicatorRelease(hRSI2);
   if(!MQLInfoInteger(MQL_TESTER) && GlobalVariableCheck(GVKey("owner")) && GlobalVariableGet(GVKey("owner")) == g_Token)
   {
      GlobalVariableDel(GVKey("owner"));
      GlobalVariableDel(GVKey("hb"));
   }
   Comment("");
}

//+------------------------------------------------------------------+
//| Tick                                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   int count, dir; double lots, pnl, avg, firstPx, lastPx; bool mixed;
   GetBasket(count, dir, lots, pnl, avg, firstPx, lastPx, mixed);
   if(!IsOwner())
   {
      g_Status = "STANDBY: another chart already runs " + _Symbol;
      g_HaveState = false;                 // reload the basket state if this chart takes over
      UpdatePanel(count, lots, pnl);
      return;
   }

   datetime bar0 = iTime(_Symbol, TF_ENTRY, 0);
   bool newBar = (bar0 != 0 && bar0 != g_LastBar);      // basket management: once per bar
   if(newBar) g_LastBar = bar0;
   if(bar0 != 0 && g_SigBar != bar0)                    // signal of this bar not read yet
   {
      if(TimeCurrent() - bar0 > LATE_SEC)
      {
         g_Sig = 0; g_SigName = "late bar (skipped)"; g_SigBar = bar0;
      }
      else
      {
         string nm = "-";
         bool ready = false;
         int sg = EvaluateSignal(nm, ready);
         g_Sig = 0;
         if(ready) { g_Sig = sg; g_SigName = nm; g_SigBar = bar0; }   // not ready: try again next tick
      }
   }
   double close1 = iClose(_Symbol, TF_ENTRY, 1);

   //--- basket gone (closed by us, by the broker or by hand)
   if(count == 0)
   {
      if(g_Closing || g_HaveState) { g_Closing = false; ClearState(); ArrayResize(g_CloseTk, 0); ArrayResize(g_CloseAt, 0); }
   }
   else if(!g_HaveState || g_Dir != dir)
      LoadState(count, dir, firstPx, lastPx);

   //--- daily drawdown lock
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
      {
         CloseAll(mixed ? "MIXED SIDES" : "RETRY", pnl);
      }
      else
      {
         double ml = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
         if(ml > 0.0 && ml < GuardLevel())
            CloseAll(StringFormat("STOP-OUT GUARD (margin %.0f%%)", ml), pnl);
         else
            ManageBasket(pnl, avg, newBar, close1);
      }
   }
   else
      TryEntry();

   UpdatePanel(count, lots, pnl);
}
//+------------------------------------------------------------------+
