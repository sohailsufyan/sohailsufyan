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
//   5X lot: STRONG trend + W-or-bigger zone + LVL / SWP / BRT.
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
#property version   "1.01"
#property description "Trend scalper on its own chart: profit-only smart trailing, profits pay down the oldest losing trades."

#include <Trade/Trade.mqh>

//--- inputs (only these)
input double InpLot          = 1.00;    // Lot (every scalp)
input double InpHighProbMult = 5.0;     // High-probability lot multiplier (strong trend + big zone)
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
#define PANEL_LINES      12

//+------------------------------------------------------------------+
//| Globals                                                          |
//+------------------------------------------------------------------+
struct KLevel
  {
   double p;
   int    w;        // weight: 1 small ... 5 yearly
   string nm;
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
double   g_vwap = 0;
datetime g_lastM1 = 0, g_lastH1 = 0;
bool     g_pend = false;
datetime g_pauseUntil = 0;
bool     g_halted = false;
bool     g_algoOff = false;              // Algo Trading switched off: nothing is sent
string   g_last = "-", g_state = "starting";
string   g_symTag = "";
double   g_round = 0;

KLevel   g_lv[LV_MAX];
int      g_nlv = 0;
double   g_ap[ALL_MAX];
int      g_aw[ALL_MAX];
string   g_an[ALL_MAX];
int      g_na = 0;

DP       g_p[];
int      g_n = 0;
int      g_foreign = 0;                  // trades of another DDRecovery chart on this symbol
ulong    g_cTk[];                        // commission cache: position id -> commission per lot
double   g_cVal[];
datetime g_sendCool = 0;                 // after a rejected order
ulong    g_coolTk = 0;                   // after a rejected close of this ticket
datetime g_coolUntil = 0;

const string OBJ = "DDRS_";

//+------------------------------------------------------------------+
//| Small helpers                                                    |
//+------------------------------------------------------------------+
double Bid(void) { return SymbolInfoDouble(_Symbol, SYMBOL_BID); }
double Ask(void) { return SymbolInfoDouble(_Symbol, SYMBOL_ASK); }

double Buf(const int h, const int sh)
  {
   double b[];
   if(h == INVALID_HANDLE || CopyBuffer(h, 0, sh, 1, b) != 1) return 0.0;
   return b[0];
  }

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
      if(SendOne(magic, dir, v, cmt, chkMargin) == 0) break;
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
void CalcTrend(void)
  {
   double a1 = Buf(hATR_1, 1), a5 = Buf(hATR_5, 1), a15 = Buf(hATR_15, 1);
   if(a1 > 0.0)  g_atr1  = a1;                                // keep the last good value if a copy fails
   if(a5 > 0.0)  g_atr5  = a5;
   if(a15 > 0.0) g_atr15 = a15;
   double e9 = Buf(hE9_5, 1), e21 = Buf(hE21_5, 1), e50 = Buf(hE50_5, 1);
   double h1e = Buf(hE50_60, 1), h1c = iClose(_Symbol, PERIOD_H1, 1);
   double m15e = Buf(hE50_15, 1), m15c = iClose(_Symbol, PERIOD_M15, 1);
   int m5  = (e9 > e21 && e21 > e50) ? 1 : ((e9 < e21 && e21 < e50) ? -1 : 0);
   int h1  = (h1e <= 0.0 || h1c <= 0.0) ? 0 : ((h1c > h1e) ? 1 : ((h1c < h1e) ? -1 : 0));
   int m15 = (m15e <= 0.0 || m15c <= 0.0) ? 0 : ((m15c > m15e) ? 1 : ((m15c < m15e) ? -1 : 0));
   if(e50 <= 0.0) m5 = 0;
   g_tDir = (m5 != 0 && m5 == h1) ? m5 : 0;
   g_tLvl = 0;
   if(g_tDir != 0)
     {
      g_tLvl = 1;
      if(g_atr5 > 0.0 && MathAbs(e21 - e50) >= STRONG_GAP * g_atr5 && m15 == g_tDir) g_tLvl = 2;
     }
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
//| Reaction zones                                                   |
//+------------------------------------------------------------------+
void AddLv(const double p, const int w, const string nm)
  {
   if(p <= 0.0 || g_nlv >= LV_MAX) return;
   g_lv[g_nlv].p = p; g_lv[g_nlv].w = w; g_lv[g_nlv].nm = nm;
   g_nlv++;
  }

void AddHLOC(const string tag, const double o, const double h, const double l, const double c, const int w)
  {
   AddLv(h, w, tag + " H");
   AddLv(l, w, tag + " L");
   AddLv(o, w, tag + " O");
   AddLv(c, w, tag + " C");
  }

// Aggregate cnt closed bars of tf starting at shift 'from' into one candle.
bool Agg(const ENUM_TIMEFRAMES tf, const int from, const int cnt, double &o, double &h, double &l, double &c)
  {
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, tf, from, cnt, r) < cnt) return false;
   o = r[cnt - 1].open; c = r[0].close; h = r[0].high; l = r[0].low;
   for(int i = 1; i < cnt; i++) { h = MathMax(h, r[i].high); l = MathMin(l, r[i].low); }
   return true;
  }

void AddSessions(void)
  {
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int n = CopyRates(_Symbol, PERIOD_M15, 1, 220, m);
   if(n < 50) return;
   datetime now = TimeCurrent();
   datetime day = (datetime)((long)now - (long)now % 86400);
   int    ss[3] = {1, 9, 15};
   int    se[3] = {9, 15, 23};
   string sn[3] = {"ASIA", "LONDON", "NY"};
   for(int off = 0; off < 2; off++)
      for(int k = 0; k < 3; k++)
        {
         datetime st = day - off * 86400 + ss[k] * 3600, en = day - off * 86400 + se[k] * 3600;
         if(st > now) continue;
         double hi = -DBL_MAX, lo = DBL_MAX;
         for(int i = 0; i < n; i++)
            if(m[i].time >= st && m[i].time < en) { hi = MathMax(hi, m[i].high); lo = MathMin(lo, m[i].low); }
         if(lo == DBL_MAX) continue;
         string tg = (off == 0 ? "" : "y") + sn[k];
         AddLv(hi, 1, tg + " H");
         AddLv(lo, 1, tg + " L");
        }
  }

void AddSR(void)
  {
   if(g_atr15 <= 0.0) return;
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int n = CopyRates(_Symbol, PERIOD_M15, 1, 300, m);
   if(n < 50) return;
   double sw[];
   int ns = 0;
   ArrayResize(sw, 2 * n);
   for(int i = 2; i < n - 2; i++)
     {
      if(m[i].high > m[i-1].high && m[i].high > m[i-2].high && m[i].high >= m[i+1].high && m[i].high >= m[i+2].high) sw[ns++] = m[i].high;
      if(m[i].low < m[i-1].low && m[i].low < m[i-2].low && m[i].low <= m[i+1].low && m[i].low <= m[i+2].low)         sw[ns++] = m[i].low;
     }
   double tol = 0.3 * g_atr15;
   int added = 0;
   for(int i = 0; i < ns && added < 20; i++)
     {
      int touch = 0;
      for(int j = 0; j < ns; j++) if(j != i && MathAbs(sw[j] - sw[i]) <= tol) touch++;
      if(touch < 1) continue;                                  // 2+ touches = support / resistance
      bool dup = false;
      for(int k = 0; k < g_nlv; k++) if(g_lv[k].nm == "SR" && MathAbs(g_lv[k].p - sw[i]) <= tol) { dup = true; break; }
      if(dup) continue;
      AddLv(sw[i], 2, "SR");
      added++;
     }
  }

bool BuildLevels(void)
  {
   g_nlv = 0;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, PERIOD_H4, 1, 5, r);
   for(int i = 0; i < n; i++) AddHLOC("H4-" + IntegerToString(i + 1), r[i].open, r[i].high, r[i].low, r[i].close, 1);
   double o, h, l, c;
   if(Agg(PERIOD_D1, 1, 1, o, h, l, c))   AddHLOC("D", o, h, l, c, 2);
   if(Agg(PERIOD_D1, 1, 3, o, h, l, c))   AddHLOC("3D", o, h, l, c, 2);
   if(Agg(PERIOD_W1, 1, 1, o, h, l, c))   AddHLOC("W", o, h, l, c, 3);
   if(Agg(PERIOD_MN1, 1, 1, o, h, l, c))  AddHLOC("1M", o, h, l, c, 3);
   if(Agg(PERIOD_MN1, 1, 3, o, h, l, c))  AddHLOC("3M", o, h, l, c, 4);
   if(Agg(PERIOD_MN1, 1, 6, o, h, l, c))  AddHLOC("6M", o, h, l, c, 4);
   if(Agg(PERIOD_MN1, 1, 12, o, h, l, c)) AddHLOC("Y", o, h, l, c, 5);
   AddSessions();
   AddSR();
   return (g_nlv > 0);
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

void AddAll(const double p, const int w, const string nm)
  {
   if(p <= 0.0 || g_na >= ALL_MAX) return;
   g_ap[g_na] = p; g_aw[g_na] = w; g_an[g_na] = nm;
   g_na++;
  }

// All zones for this bar: stored levels + VWAP + round numbers around price.
void BuildAll(void)
  {
   g_na = 0;
   for(int i = 0; i < g_nlv; i++) AddAll(g_lv[i].p, g_lv[i].w, g_lv[i].nm);
   if(g_vwap > 0.0) AddAll(g_vwap, 2, "VWAP");
   if(g_round > 0.0)
     {
      double base = MathFloor(Bid() / g_round) * g_round;
      for(int k = -2; k <= 3; k++)
        {
         double rp = base + k * g_round;
         long   ix = (long)MathRound(rp / g_round);
         AddAll(rp, (ix % 5 == 0) ? 2 : 1, "RN");
        }
     }
  }

//+------------------------------------------------------------------+
//| Setups                                                           |
//+------------------------------------------------------------------+
bool InFVG(const int d, const MqlRates &c)
  {
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int n = CopyRates(_Symbol, PERIOD_M5, 1, 40, m);
   if(n < 10) return false;
   for(int i = 1; i < n - 1; i++)                         // m[i-1] newer, m[i+1] older
     {
      if(d > 0)
        {
         double gLo = m[i+1].high, gHi = m[i-1].low;
         if(gHi <= gLo) continue;
         for(int j = 0; j < i - 1; j++) if(m[j].low <= gLo) return false;     // newest gap already filled
         return (c.low <= gHi && c.close > gLo);
        }
      double sHi = m[i+1].low, sLo = m[i-1].high;
      if(sHi <= sLo) continue;
      for(int j = 0; j < i - 1; j++) if(m[j].high >= sHi) return false;
      return (c.high >= sLo && c.close < sHi);
     }
   return false;
  }

bool InOB(const int d, const MqlRates &c)
  {
   if(g_atr15 <= 0.0) return false;
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int n = CopyRates(_Symbol, PERIOD_M15, 1, 100, m);
   if(n < 20) return false;
   for(int i = 2; i < n; i++)
     {
      MqlRates b = m[i];                                  // last opposite candle
      MqlRates x = m[i - 1];                              // displacement candle
      if(d > 0)
        {
         if(!(b.close < b.open) || x.close - x.open < 1.2 * g_atr15 || x.close <= b.high) continue;
         for(int j = 0; j < i - 1; j++) if(m[j].close < b.low) return false;  // newest OB broken
         return (c.low <= b.high && c.close >= b.low);
        }
      if(!(b.close > b.open) || x.open - x.close < 1.2 * g_atr15 || x.close >= b.low) continue;
      for(int j = 0; j < i - 1; j++) if(m[j].close > b.high) return false;
      return (c.high >= b.low && c.close <= b.high);
     }
   return false;
  }

bool Divergence(const int d, const MqlRates &b[])
  {
   double rsi[];
   ArraySetAsSeries(rsi, true);
   if(CopyBuffer(hRSI_1, 0, 1, 30, rsi) < 30) return false;
   int ri = 0, pi = 5;
   if(d > 0)
     {
      for(int i = 0; i < 5; i++)  if(b[i].low < b[ri].low) ri = i;
      for(int i = 5; i < 30; i++) if(b[i].low < b[pi].low) pi = i;
      return ((b[ri].low < b[pi].low && rsi[ri] > rsi[pi]) || (b[ri].low > b[pi].low && rsi[ri] < rsi[pi]));
     }
   for(int i = 0; i < 5; i++)  if(b[i].high > b[ri].high) ri = i;
   for(int i = 5; i < 30; i++) if(b[i].high > b[pi].high) pi = i;
   return ((b[ri].high > b[pi].high && rsi[ri] < rsi[pi]) || (b[ri].high < b[pi].high && rsi[ri] > rsi[pi]));
  }

// Evaluates the last closed M1 candle in direction d. tags = setups found ("" = none).
void Evaluate(const int d, string &tags, bool &hp)
  {
   tags = ""; hp = false;
   MqlRates b[];
   ArraySetAsSeries(b, true);
   if(CopyRates(_Symbol, PERIOD_M1, 1, 40, b) < 40) return;
   if(g_atr1 <= 0.0 || g_atr5 <= 0.0) return;
   MqlRates c = b[0];
   double body = MathAbs(c.close - c.open), rng = c.high - c.low;
   bool   pro  = (d > 0) ? (c.close > c.open) : (c.close < c.open);
   if(!pro || rng <= 0.0) return;
   double tol = 0.25 * g_atr5;
   int    bigW = 0;

   //--- PB: pullback to M1 EMA9, close back with the trend
   double e9 = Buf(hE9_1, 1);
   if(e9 > 0.0 && ((d > 0) ? (c.low <= e9 && c.close > e9) : (c.high >= e9 && c.close < e9))) Tag(tags, "PB");
   //--- BO: close beyond the previous 5 candles
   double hh = -DBL_MAX, ll = DBL_MAX;
   for(int i = 1; i <= 5; i++) { hh = MathMax(hh, b[i].high); ll = MathMin(ll, b[i].low); }
   if(body >= 0.3 * g_atr1 && ((d > 0) ? (c.close > hh) : (c.close < ll))) Tag(tags, "BO");

   //--- zones: rejection, sweep, break & retest
   double wick = (d > 0) ? MathMin(c.open, c.close) - c.low : c.high - MathMax(c.open, c.close);
   bool   rej  = (wick >= 1.5 * body && wick >= 0.3 * g_atr1);
   bool   eng  = (d > 0) ? (b[1].close < b[1].open && c.close > b[1].open && c.open <= b[1].close)
                         : (b[1].close > b[1].open && c.close < b[1].open && c.open >= b[1].close);
   for(int i = 0; i < g_na; i++)
     {
      double L = g_ap[i];
      bool touch = (d > 0) ? (c.low <= L + tol && c.close > L) : (c.high >= L - tol && c.close < L);
      if(touch && (rej || eng))
        {
         Tag(tags, (g_an[i] == "VWAP") ? "VWAP" : "LVL");
         if(g_aw[i] > bigW) bigW = g_aw[i];
        }
      double pk = 0.05 * g_atr1;
      bool swp = (d > 0) ? (c.low < L - pk && c.close > L && b[1].low >= L - pk)
                         : (c.high > L + pk && c.close < L && b[1].high <= L + pk);
      if(swp) { Tag(tags, "SWP"); if(g_aw[i] > bigW) bigW = g_aw[i]; }
      if(touch)
        {
         for(int k = 2; k <= 15; k++)
           {
            bool brk = (d > 0) ? (b[k].close > L && b[k+1].close <= L) : (b[k].close < L && b[k+1].close >= L);
            if(!brk) continue;
            bool held = true;
            for(int j = 1; j < k; j++) if((d > 0) ? (b[j].close < L - tol) : (b[j].close > L + tol)) { held = false; break; }
            if(held) { Tag(tags, "BRT"); if(g_aw[i] > bigW) bigW = g_aw[i]; }
            break;
           }
        }
     }
   //--- FVG (M5) and order block (M15)
   if(InFVG(d, c)) Tag(tags, "FVG");
   if(InOB(d, c))  Tag(tags, "OB");
   if(tags == "") return;

   //--- room: no entry straight into a W-or-bigger zone (breakouts excepted)
   if(!HasTag(tags, "BO") && !HasTag(tags, "BRT"))
      for(int i = 0; i < g_na; i++)
        {
         if(g_aw[i] < 3) continue;
         double L = g_ap[i];
         bool ahead = (d > 0) ? (L > c.close && L - c.close < 0.5 * g_atr5) : (L < c.close && c.close - L < 0.5 * g_atr5);
         if(ahead) { tags = ""; return; }
        }

   //--- confirmation (shown in the comment)
   if(Divergence(d, b)) tags += "+DIV";
   double avg = 0.0;
   for(int i = 1; i <= 20; i++) avg += (double)b[i].tick_volume;
   if(avg > 0.0 && (double)c.tick_volume >= 1.5 * avg / 20.0) tags += "+VOL";

   hp = (g_tLvl == 2 && bigW >= 3 && (HasTag(tags, "LVL") || HasTag(tags, "SWP") || HasTag(tags, "BRT")));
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
   if(DayEndWindow())                { g_state = "day close - no new scalps"; return; }
   string tags = ""; bool hp = false;
   Evaluate(g_tDir, tags, hp);
   if(tags == "") { g_state = "waiting for setup"; return; }
   double lot = InpLot * (hp ? InpHighProbMult : 1.0);
   string cmt = StringSubstr("DDR|" + (hp ? "HP|" : "") + tags, 0, 30);
   if(SendSplit(InpMagic, g_tDir, lot, cmt, true))
     {
      g_last  = StringFormat("%s %.2f %s%s", (g_tDir > 0 ? "BUY" : "SELL"), lot, (hp ? "5X " : ""), tags);
      g_state = "scalp sent";
      PrintFormat("Scalp: %s", g_last);
     }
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
      ulong htk = SendOne(InpMagic, -g_p[i].dir, g_p[i].vol, "DDRH" + IntegerToString((long)g_p[i].tk), false);
      if(htk == 0) continue;
      GSet(GK("H", htk), (double)g_p[i].tk);
      GlobalVariableDel(GK("P", htk));
      GlobalVariableDel(GK("P", g_p[i].tk));          // the scalp's trail restarts after the hedge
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
      if(g_p[i].kind == 1 && g_p[i].hIdx < 0 && TrailHit(g_p[i], g_atr5)) return Book(i, "scalp booked");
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
      if(g_p[i].kind == 1 && g_p[i].hIdx < 0 && g_p[i].money > 0.0 && g_p[i].dist > 0.0) return Book(i, "day close");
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
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 540);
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
   for(int i = 0; i < g_na; i++)
     {
      if(g_ap[i] > px && g_ap[i] < up) { up = g_ap[i]; upN = g_an[i]; }
      if(g_ap[i] < px && g_ap[i] > dn) { dn = g_ap[i]; dnN = g_an[i]; }
     }
   string tr = (g_tDir == 0) ? "NO TREND" : ((g_tDir > 0 ? "BUY " : "SELL ") + (g_tLvl == 2 ? "STRONG (5X ready)" : "NORMAL"));
   int    pauseMin = (TimeCurrent() < g_pauseUntil) ? (int)((g_pauseUntil - TimeCurrent()) / 60) + 1 : 0;
   string cur = AccountInfoString(ACCOUNT_CURRENCY);

   PL(0,  StringFormat("DD RECOVERY SCALPER  [%s]  %s", g_symTag, _Symbol), clrGold);
   PL(1,  "Trend    : " + tr + " | trail " + TrailMode(), (g_tDir > 0) ? clrDodgerBlue : (g_tDir < 0) ? clrOrange : clrSilver);
   PL(2,  StringFormat("Scalps   : %d open %.2f lots | hedges %d | net %.2f", ns, sl, nh, sNet), sNet >= 0 ? clrLimeGreen : clrTomato);
   PL(3,  (nd > 0) ? StringFormat("DD hedge : %d x %.2f lots | net %.2f", nd, dl, dNet) : StringFormat("DD hedge : - (arms at DD %.0f%%)", DPH_DD), clrWhiteSmoke);
   PL(4,  StringFormat("Main     : buy %.2f / sell %.2f lots | net %.2f %s", mb, ms, mNet, cur), mNet >= 0 ? clrLimeGreen : clrTomato);
   PL(5,  StringFormat("Pool     : %.2f | Today booked +%.2f | recovered %.2f", Pool(), GGet(GS("DB"), 0.0), GGet(GS("DR"), 0.0)), clrLimeGreen);
   PL(6,  StringFormat("DD       : %.2f%% | Max DD %s", DDPct(), (InpMaxDD > 0.0 ? StringFormat("%.1f%%", InpMaxDD) : "OFF")),
          g_halted ? clrTomato : clrWhiteSmoke);
   string stt = g_state;
   if(pauseMin > 0)   stt = StringFormat("spike pause %d min", pauseMin);
   if(g_foreign > 0)  stt = StringFormat("WARNING: %d trades of another DDRecovery chart here", g_foreign);
   if(g_algoOff)      stt = "Algo Trading OFF - nothing sent";
   if(g_halted)       stt = "HALTED (Max DD)";
   PL(7,  "Status   : " + stt, (g_algoOff || g_halted || g_foreign > 0) ? clrTomato : clrSilver);
   PL(8,  (up < DBL_MAX)  ? StringFormat("Above    : %s %s (+%s)", upN, DoubleToString(up, _Digits), DoubleToString(up - px, _Digits)) : "Above    : -", clrSilver);
   PL(9,  (dn > -DBL_MAX) ? StringFormat("Below    : %s %s (-%s)", dnN, DoubleToString(dn, _Digits), DoubleToString(px - dn, _Digits)) : "Below    : -", clrSilver);
   PL(10, "Last     : " + g_last, clrSilver);
   PL(11, StringFormat("Lot %.2f | 5X x%.1f | Magic %I64d (+1 DD hedge) | zones %d", InpLot, InpHighProbMult, InpMagic, g_na), clrDimGray);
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
   PrintFormat("DDRecoveryScalperEA on %s [%s]: lot %.2f, 5X x%.1f, Max DD %s, magic %I64d. Recovers every other trade on this symbol.",
               _Symbol, g_symTag, InpLot, InpHighProbMult, (InpMaxDD > 0.0 ? DoubleToString(InpMaxDD, 1) + "%" : "OFF"), InpMagic);
   return INIT_SUCCEEDED;
  }

void Rel(int &h) { if(h != INVALID_HANDLE) IndicatorRelease(h); h = INVALID_HANDLE; }

void OnDeinit(const int reason)
  {
   Rel(hE9_1); Rel(hRSI_1); Rel(hATR_1); Rel(hE9_5); Rel(hE21_5);
   Rel(hE50_5); Rel(hATR_5); Rel(hE50_15); Rel(hATR_15); Rel(hE50_60);
   ObjectsDeleteAll(0, OBJ);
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
      if(h1 != 0 && h1 != g_lastH1 && BuildLevels()) { g_lastH1 = h1; CleanupGV(); }
      BuildAll();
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
