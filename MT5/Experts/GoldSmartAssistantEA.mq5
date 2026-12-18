//+------------------------------------------------------------------+
//|                                        GoldSmartAssistantEA.mq5  |
//|        XAUUSD assistant: smart hedging + trade management         |
//+------------------------------------------------------------------+
//| WHAT IT DOES (attach on its own XAUUSD chart, any timeframe)
//|  1. One-click BUY / SELL buttons: lot from risk %, SL = ATR(M15) or $, TP = R multiple.
//|  2. Manual trades (magic 0) and its own one-click trades: adds a missing SL / TP,
//|     partial close + breakeven at 1R, then ATR trailing. EA trades are never modified.
//|  3. Analysis panel: H1 trend (EMA21/34 + structure), nearest support / resistance zones
//|     (Y / 6M / Q / M / W / 3D / D levels, EMA21/34 on H1 / H4 / D1, H1 Fib 50-61.8%).
//|  4. Close buttons: all, profit, loss, BUY, SELL (all watched trades on this symbol).
//|  5. Basket: when hedges are open and all hedge-group trades together reach +$X, close all.
//|  6. Alerts (popup + push): price enters a strong zone, H1 trend flips, high-impact news.
//|  7. Lot calculator on the panel.
//|  8. Info: spread, ATR, session, news, today's P/L.
//|  9. SMART HEDGE for manual trades, ICT trades and its own one-click trades:
//|     - trigger: price went against the trade by InpHedgeSLFrac of its SL distance
//|       (or InpHedgeUSD when the trade has no SL)
//|     - confirm: an M15 candle closed beyond the last M15 swing or beyond the trade's zone
//|     - adaptive size: 50% hedge before the M15 confirmation, topped up to 100% after it
//|     - hedge SL at the original entry, TP before the next zone; SL to breakeven once the
//|       hedge is InpHedgeBEATR x ATR(M15) in profit
//|     - smart unlock: an M5 break back in the original direction closes the hedge
//|     - re-hedge only after a new M15 failure, max InpMaxHedges hedges per trade
//| 10. Smart recovery: realised hedge profit is used to partially close the losing trade.
//| 11. Smart DCA (off by default): add only inside a strong zone, max 3, manual / own trades.
//| 12. Risk panel: BUY / SELL lots, net lots, margin level, approx. margin-call price.
//| 13. Friday close at a set time + daily report by push.
//|  +  Pair close: a BUY and a SELL that together make >= +$X are closed together.
//|  +  Basket max loss, spread / news guard for hedge actions, basket breakeven and target
//|     lines on the chart, CSV journal.
//|
//| ASSUMPTIONS
//|  - Trades are matched by magic number: InpManageMagics are watched (buttons, risk, Friday
//|    close, report), InpHedgeMagics can be hedged / paired / recovered, InpEAMagics are never
//|    modified (their own EA manages SL / TP). Hedges and DCA trades use InpMagic and are
//|    linked to their parent trade with terminal global variables (survive a restart).
//|  - When this assistant closes another EA's trade, the close is sent with that trade's magic
//|    number, so that EA's own history (daily loss, cooldown) still sees the result.
//|  - All signals use closed bars. Zones are built like ICTZoneScalperEA (without FVGs).
//|  - Distances in $ are gold price distances (1.0 = $1 on the XAUUSD quote). P/L targets in
//|    $ are account money including swap.
//|  - Same-symbol hedging does not create profit by itself: it freezes the loss and gives price
//|    time to come back. Use a hedging account.
//+------------------------------------------------------------------+
#property copyright   "GoldSmartAssistantEA"
#property version     "1.10"
#property description "XAUUSD assistant: smart hedging, pair / basket close, recovery, trade management, zones"

#include <Trade/Trade.mqh>

#define PFX        "GSA_"
#define NKEY       11
#define K_Y        0
#define K_6M       1
#define K_Q        2
#define K_M        3
#define K_W        4
#define K_3D       5
#define K_D        6
#define K_EMAH1    7
#define K_EMAH4    8
#define K_EMAD1    9
#define K_FIB      10
#define KD_WATCH   0
#define KD_PARENT  1
#define KD_HEDGE   2
#define KD_DCA     3
#define PLINES     14

enum ENUM_SL_MODE { SLM_ATR = 0, SLM_USD = 1 };

//==================== INPUTS ====================
input group "=== General ==="
input long          InpMagic            = 2612020;              // Assistant magic (its own trades and hedges)
input string        InpManageMagics     = "0,2612010,2612011";  // Trades to watch (0 = manual)
input string        InpHedgeMagics      = "0,2612010";          // Trades that can be hedged / paired / recovered
input string        InpEAMagics         = "2612010,2612011";    // EA trades: never change their SL / TP
input int           InpDeviation        = 30;                   // Max slippage (points)
input bool          InpDebug            = false;                // Debug prints

input group "=== One-click trades & manual management ==="
input double        InpRiskPct          = 0.5;                  // One-click: risk per trade (% of balance)
input ENUM_SL_MODE  InpSLMode           = SLM_ATR;              // SL mode: ATR(M15) / fixed $
input double        InpSLATR            = 1.0;                  // SL = this x ATR(M15)
input double        InpSLUSD            = 5.0;                  // SL in $ (price distance)
input double        InpTPRR             = 2.0;                  // TP = this x SL
input bool          InpManualAddSL      = true;                 // Manual trades: add SL if missing
input bool          InpManualAddTP      = true;                 // Manual trades: add TP if missing
input double        InpBEAtR            = 1.0;                  // Breakeven + partial at this R
input double        InpBEUSD            = 5.0;                  // No SL: breakeven after this $ move
input double        InpBEBufUSD         = 0.30;                 // Breakeven buffer ($)
input double        InpPartialPct       = 50.0;                 // Partial close at 1R (%)
input bool          InpTrail            = true;                 // Trail after breakeven
input double        InpTrailATR         = 1.0;                  // Trail distance x ATR(M15)

input group "=== Smart hedge ==="
input bool          InpHedgeOn          = true;                 // Smart hedging ON
input double        InpHedgeSLFrac      = 0.5;                  // Trigger: part of the SL distance against the trade
input double        InpHedgeUSD         = 5.0;                  // Trigger when the trade has no SL ($ against)
input bool          InpHedgeNeedM15     = true;                 // Full hedge only after an M15 failure (close beyond swing / zone)
input bool          InpAdaptiveHedge    = true;                 // 50% hedge before the M15 failure, 100% after
input double        InpHedgeLotPct      = 100.0;                // Full hedge size (% of the trade lot)
input int           InpMaxHedges        = 3;                    // Max hedges opened per trade
input double        InpHedgeBEATR       = 0.5;                  // Hedge SL to breakeven after this x ATR(M15) profit
input bool          InpSmartUnlock      = true;                 // Close the hedge on an M5 break back to the trade direction
input int           InpHedgeTPScore     = 2;                    // Hedge TP before the next zone with this score
input bool          InpOrphanCloseLoss  = true;                 // Parent closed: close a hedge that is in loss

input group "=== Pair / basket / recovery ==="
input bool          InpPairClose        = true;                 // Close a BUY + SELL pair together in profit
input double        InpPairUSD          = 5.0;                  // Pair close at this combined profit ($)
input double        InpBasketTPUSD      = 10.0;                 // Hedges open: close all hedge-group trades at this profit ($)
input double        InpBasketMaxLossPct = 2.0;                  // Close all hedge-group trades at this loss (% of balance, 0 = off)
input bool          InpRecovery         = true;                 // Use hedge profit to partially close the losing trade

input group "=== Smart DCA (manual / own trades) ==="
input bool          InpDCAOn            = false;                // Smart DCA ON
input int           InpDCAMinScore      = 3;                    // Only inside a zone with this score
input int           InpDCAMax           = 3;                    // Max DCA trades per trade
input double        InpDCALotPct        = 100.0;                // DCA lot (% of the trade lot)
input double        InpDCAGapUSD        = 3.0;                  // Min $ against the entry per DCA step

input group "=== Zones ==="
input bool          InpUseYear          = true;                 // Yearly levels
input bool          InpUse6M            = true;                 // 6-month levels
input bool          InpUseQuarter       = true;                 // Quarterly levels
input bool          InpUseMonth         = true;                 // Monthly levels
input bool          InpUseWeek          = true;                 // Weekly levels
input bool          InpUse3D            = true;                 // 3-day levels
input bool          InpUseDay           = true;                 // Daily levels
input datetime      Inp3DAnchor         = D'2024.01.01 00:00';  // 3-day blocks start from this date
input double        InpLevelPadATR      = 0.05;                 // Level = price +/- this x ATR(H1)
input double        InpMergeATR         = 0.25;                 // Merge items closer than this x ATR(H1)
input double        InpMaxZoneATR       = 0.50;                 // Max zone width x ATR(H1)
input int           InpWYear6M          = 3;                    // Weight: Y / 6M
input int           InpWQMW             = 2;                    // Weight: Q / M / W
input int           InpWD3D             = 1;                    // Weight: 3D / D
input int           InpWEMA             = 2;                    // Weight: EMA21/34 per timeframe
input int           InpWFib             = 2;                    // Weight: Fib zone
input int           InpEMAFast          = 21;                   // EMA fast
input int           InpEMASlow          = 34;                   // EMA slow
input int           InpSwingH1          = 3;                    // H1 fractal bars each side
input int           InpSwingM15         = 2;                    // M15 fractal bars each side
input int           InpSwingM5          = 2;                    // M5 fractal bars each side
input int           InpH1Lookback       = 300;                  // H1 bars for structure
input double        InpFibA             = 0.500;                // Fib zone start
input double        InpFibB             = 0.618;                // Fib zone end
input double        InpFibMinLegATR     = 1.0;                  // Min Fib leg x ATR(H1)
input bool          InpDrawZones        = true;                 // Draw zones

input group "=== Guards ==="
input double        InpMaxSpreadATR     = 0.30;                 // No hedge open / unlock when spread > this x ATR(M15)
input double        InpMaxTotalLots     = 50.0;                 // Max total lots on this symbol (watched + own)
input bool          InpUseNews          = true;                 // No new hedge / DCA around high-impact news
input string        InpNewsCurrencies   = "USD";                // News currencies
input int           InpNewsBefore       = 15;                   // Minutes before news
input int           InpNewsAfter        = 15;                   // Minutes after news

input group "=== Alerts ==="
input bool          InpAlertZone        = true;                 // Price enters a strong zone
input int           InpAlertScore       = 3;                    // Zone score for the alert
input bool          InpAlertTrend       = true;                 // H1 trend flips
input bool          InpAlertNews        = true;                 // 15 min before high-impact news
input bool          InpPopup            = true;                 // Popup alert
input bool          InpPush             = true;                 // Push notification

input group "=== Friday close, report, display ==="
input bool          InpFridayClose      = true;                 // Close watched trades on Friday
input string        InpFridayTime       = "23:00";              // Friday close time (server)
input bool          InpDailyReport      = true;                 // Daily report by push
input bool          InpBasketLines      = true;                 // Basket breakeven / target lines
input bool          InpJournal          = true;                 // CSV journal (MQL5/Files)
input string        InpJournalFile      = "GoldAssistant_Journal.csv";
input int           InpPanelX           = 10;                   // Panel X
input int           InpPanelY           = 25;                   // Panel Y

//==================== TYPES ====================
struct LevelT  { double price; int key; };
struct ItemT   { double lo; double hi; int key; };
struct ZoneT   { double lo; double hi; int mask; int score; };
struct SwingT  { bool ok; double price; datetime t; };
struct PosT    { ulong tk; int dir; double vol; double open; double sl; double tp; double pl; long magic; datetime t; int kind; ulong parent; bool ea; };

//==================== GLOBALS ====================
CTrade          trade;
ENUM_TIMEFRAMES gEmaTF[3] = {PERIOD_H1, PERIOD_H4, PERIOD_D1};
int             gHEmaF[3];
int             gHEmaS[3];
int             gHAtrH1 = INVALID_HANDLE, gHAtrM15 = INVALID_HANDLE;
MqlRates        gM5[], gM15[], gH1[];
datetime        gT_D1 = 0, gT_H1 = 0, gT_M15 = 0, gT_M5 = 0;
bool            gLevelsOK = false, gH1OK = false, gM15OK = false, gM5OK = false, gZonesDirty = true, gM5New = false;
LevelT          gLv[];
int             gNLv = 0;
ItemT           gItem[];
int             gNItem = 0;
ZoneT           gZone[];
int             gNZone = 0;
double          gEmaF[3], gEmaS[3];
double          gAtrH1 = 0, gAtrM15 = 0;
int             gTrend = 0, gStruct = 0;
bool            gFibOK = false;
double          gFibLo = 0, gFibHi = 0;
long            gManage[], gHedgeM[], gEAM[];
PosT            gP[];
int             gNP = 0;
datetime        gNewsT[];
string          gNewsName[];
bool            gNewsAlerted[];
int             gNNews = 0;
datetime        gNewsRefresh = 0;
bool            gNewsNow = false;
string          gNewsWhy = "";
bool            gPaused = false, gHedgeEnabled = true, gActed = false;
int             gDayKey = -1;
int             gStHedge = 0, gStUnlock = 0, gStPair = 0, gStBasket = 0, gStRecov = 0, gStDCA = 0;
double          gTodayPL = 0;
bool            gHistDirty = true;
string          gLastAction = "-", gLastBlock = "-";
uint            gLastPanel = 0;
long            gLastZoneKey = 0;
int             gFridayMin = -1;

//==================== HELPERS ====================
double Pt() { return SymbolInfoDouble(_Symbol, SYMBOL_POINT); }

double NormP(double p)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts > 0) p = MathRound(p / ts) * ts;
   return NormalizeDouble(p, _Digits);
  }

double StopsDist()  { return (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * Pt(); }
double FreezeDist() { return (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * Pt(); }
string Px(double p) { return DoubleToString(p, _Digits); }
string Dir(int d)   { return d > 0 ? "BUY" : (d < 0 ? "SELL" : "-"); }

double NormVolDown(double v)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0) st = 0.01;
   double r = MathFloor(v / st + 1e-9) * st;
   int dg = (int)MathMax(0.0, MathCeil(-MathLog10(st) - 1e-9));
   return NormalizeDouble(r, dg);
  }

double VPP()
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   return ts > 0 ? tv / ts : 0;
  }

string GVN(string k) { return PFX + IntegerToString(InpMagic) + "_" + _Symbol + "_" + k; }

double GVGet(string k, double def)
  {
   string n = GVN(k);
   return GlobalVariableCheck(n) ? GlobalVariableGet(n) : def;
  }

void GVSet(string k, double v) { GlobalVariableSet(GVN(k), v); }
void GVDel(string k)           { GlobalVariableDel(GVN(k)); }
string TkS(ulong tk)           { return IntegerToString((long)tk); }

bool GetBuf(int h, int idx, double &v)
  {
   double b[];
   if(h == INVALID_HANDLE || CopyBuffer(h, 0, idx, 1, b) != 1) return false;
   v = b[0];
   return true;
  }

int ParseHHMM(string s)
  {
   string p[];
   if(StringSplit(s, ':', p) != 2) return -1;
   int h = (int)StringToInteger(p[0]), m = (int)StringToInteger(p[1]);
   if(h < 0 || h > 24 || m < 0 || m > 59) return -1;
   return h * 60 + m;
  }

int ParseList(string s, long &out[])
  {
   string p[];
   int n = StringSplit(s, ',', p), k = 0;
   ArrayResize(out, 0);
   for(int i = 0; i < n; i++)
     {
      string x = p[i];
      StringTrimLeft(x);
      StringTrimRight(x);
      if(x == "") continue;
      ArrayResize(out, k + 1);
      out[k] = StringToInteger(x);
      k++;
     }
   return k;
  }

bool InList(long m, const long &a[])
  {
   for(int i = 0; i < ArraySize(a); i++)
      if(a[i] == m) return true;
   return false;
  }

void Journal(string ev, string detail)
  {
   if(!InpJournal) return;
   int h = FileOpen(InpJournalFile, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_SHARE_READ, ',');
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) == 0) FileWrite(h, "time", "event", "detail");
   FileSeek(h, 0, SEEK_END);
   FileWrite(h, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), ev, detail);
   FileClose(h);
  }

void Act(string ev, string detail)
  {
   gLastAction = TimeToString(TimeCurrent(), TIME_MINUTES) + " " + ev + ": " + detail;
   Print(ev, ": ", detail);
   Journal(ev, detail);
   gActed = true;
  }

void Notify(string msg)
  {
   Print("ALERT: ", msg);
   if(MQLInfoInteger(MQL_TESTER)) return;
   if(InpPopup) Alert(msg);
   if(InpPush && !SendNotification(StringSubstr(msg, 0, 255))) Print("Push failed (set the MetaQuotes ID in Tools > Options > Notifications)");
  }

//==================== SWINGS ====================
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

//==================== ZONES ====================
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
     }
   return 0;
  }

string KName(int k)
  {
   static string nm[NKEY] = {"Y", "6M", "Q", "M", "W", "3D", "D", "EMA-H1", "EMA-H4", "EMA-D1", "FIB"};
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
      if((mask & (1 << k)) != 0) s += (s == "" ? "" : " ") + KName(k);
   return s == "" ? "-" : s;
  }

int MNKey(datetime t, int mode)
  {
   MqlDateTime d;
   TimeToStruct(t, d);
   if(mode == 0) return d.year;
   if(mode == 1) return d.year * 2 + (d.mon <= 6 ? 0 : 1);
   return d.year * 4 + (d.mon - 1) / 3;
  }

bool AggMN(const MqlRates &mn[], int mode, double &H, double &L, double &O, double &C, double &curO)
  {
   int n = ArraySize(mn);
   if(n < 2) return false;
   int cur = MNKey(mn[0].time, mode), prev = -1;
   for(int i = 0; i < n; i++)
     {
      int k = MNKey(mn[i].time, mode);
      if(k < cur && k > prev) prev = k;
     }
   if(prev < 0) return false;
   int need = mode == 0 ? 12 : (mode == 1 ? 6 : 3), cnt = 0;
   H = -DBL_MAX;
   L = DBL_MAX;
   O = 0;
   C = 0;
   curO = 0;
   datetime tFirst = 0, tLast = 0, tCur = 0;
   for(int i = 0; i < n; i++)
     {
      int k = MNKey(mn[i].time, mode);
      if(k == prev)
        {
         cnt++;
         H = MathMax(H, mn[i].high);
         L = MathMin(L, mn[i].low);
         if(tFirst == 0 || mn[i].time < tFirst)
           {
            tFirst = mn[i].time;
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

bool Agg3D(const MqlRates &d1[], double &H, double &L, double &O, double &C, double &curO)
  {
   int n = ArraySize(d1);
   if(n < 2) return false;
   long cur = Blk3D(d1[0].time), prev = LONG_MIN;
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
   datetime tFirst = 0, tLast = 0, tCur = 0;
   for(int i = 0; i < n; i++)
     {
      long b = Blk3D(d1[i].time);
      if(b == prev)
        {
         H = MathMax(H, d1[i].high);
         L = MathMin(L, d1[i].low);
         if(tFirst == 0 || d1[i].time < tFirst)
           {
            tFirst = d1[i].time;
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
   return tFirst > 0 && tCur > 0;
  }

void AddLevel(double price, int key)
  {
   if(price <= 0) return;
   ArrayResize(gLv, gNLv + 1, 64);
   gLv[gNLv].price = price;
   gLv[gNLv].key = key;
   gNLv++;
  }

void AddPeriod(int p, double H, double L, double O, double C, double curO)
  {
   AddLevel(H, p);
   AddLevel(L, p);
   AddLevel(O, p);
   AddLevel(C, p);
   AddLevel(curO, p);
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
   if(nmn < 2 || nw < 2 || nd < 7) return false;
   gNLv = 0;
   ArrayResize(gLv, 0);
   double H = 0, L = 0, O = 0, C = 0, cO = 0;
   if(InpUseYear && AggMN(mn, 0, H, L, O, C, cO)) AddPeriod(K_Y, H, L, O, C, cO);
   if(InpUse6M && AggMN(mn, 1, H, L, O, C, cO)) AddPeriod(K_6M, H, L, O, C, cO);
   if(InpUseQuarter && AggMN(mn, 2, H, L, O, C, cO)) AddPeriod(K_Q, H, L, O, C, cO);
   if(InpUseMonth) AddPeriod(K_M, mn[1].high, mn[1].low, mn[1].open, mn[1].close, mn[0].open);
   if(InpUseWeek) AddPeriod(K_W, w1[1].high, w1[1].low, w1[1].open, w1[1].close, w1[0].open);
   if(InpUse3D && Agg3D(d1, H, L, O, C, cO)) AddPeriod(K_3D, H, L, O, C, cO);
   if(InpUseDay) AddPeriod(K_D, d1[1].high, d1[1].low, d1[1].open, d1[1].close, d1[0].open);
   return true;
  }

void AnalyzeH1()
  {
   int n = ArraySize(gH1), N = InpSwingH1, st = 0, nsh = 0, nsl = 0;
   double lastSH = 0, lastSL = 0;
   bool shUsed = true, slUsed = true;
   double shP[], slP[];
   datetime shT[], slT[];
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
        }
      if(!slUsed && c < lastSL)
        {
         st = -1;
         slUsed = true;
        }
     }
   gStruct = st;
   bool up = gEmaF[0] > gEmaS[0], dn = gEmaF[0] < gEmaS[0];
   gTrend = (up && st == 1) ? 1 : ((dn && st == -1) ? -1 : 0);
   gFibOK = false;
   if(gTrend > 0 && nsh > 0)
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
         gFibHi = H - InpFibA * (H - L);
         gFibLo = H - InpFibB * (H - L);
         gFibOK = true;
        }
     }
   if(gTrend < 0 && nsl > 0)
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
         gFibLo = L + InpFibA * (H - L);
         gFibHi = L + InpFibB * (H - L);
         gFibOK = true;
        }
     }
  }

void AddItem(double lo, double hi, int key)
  {
   ArrayResize(gItem, gNItem + 1, 64);
   gItem[gNItem].lo = MathMin(lo, hi);
   gItem[gNItem].hi = MathMax(lo, hi);
   gItem[gNItem].key = key;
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
      if(gZone[z].score < 2) continue;
      string nm = PFX + "ZN_" + IntegerToString(z);
      color c = gZone[z].hi < bid ? C'25,75,40' : (gZone[z].lo > bid ? C'90,35,35' : C'75,75,40');
      if(ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t0, gZone[z].lo, t1, gZone[z].hi))
        {
         ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
         ObjectSetInteger(0, nm, OBJPROP_FILL, true);
         ObjectSetInteger(0, nm, OBJPROP_BACK, true);
         ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
         ObjectSetString(0, nm, OBJPROP_TOOLTIP, "score " + IntegerToString(gZone[z].score) + ": " + MaskText(gZone[z].mask));
        }
     }
  }

void BuildZones()
  {
   if(!gLevelsOK || !gH1OK || gAtrH1 <= 0) return;
   gNItem = 0;
   ArrayResize(gItem, 0);
   double pad = InpLevelPadATR * gAtrH1;
   for(int i = 0; i < gNLv; i++) AddItem(gLv[i].price - pad, gLv[i].price + pad, gLv[i].key);
   for(int t = 0; t < 3; t++)
     {
      AddItem(gEmaF[t] - pad, gEmaF[t] + pad, K_EMAH1 + t);
      AddItem(gEmaS[t] - pad, gEmaS[t] + pad, K_EMAH1 + t);
     }
   if(gFibOK) AddItem(gFibLo, gFibHi, K_FIB);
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
      bool merge = last >= 0 && gItem[i].lo <= gZone[last].hi + md && MathMax(gZone[last].hi, gItem[i].hi) - gZone[last].lo <= mw;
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
     }
   for(int z = 0; z < gNZone; z++) gZone[z].score = MaskScore(gZone[z].mask);
   gZonesDirty = false;
   DrawZones();
  }

int ZoneAt(double price)
  {
   int best = -1;
   for(int z = 0; z < gNZone; z++)
      if(price >= gZone[z].lo && price <= gZone[z].hi && (best < 0 || gZone[z].score > gZone[best].score)) best = z;
   return best;
  }

// side +1 = nearest support (at / below price), -1 = nearest resistance (at / above price)
int NearestZone(int side, double price, int minScore)
  {
   int best = -1;
   for(int z = 0; z < gNZone; z++)
     {
      if(gZone[z].score < minScore) continue;
      if(side > 0 && gZone[z].lo <= price && (best < 0 || gZone[z].hi > gZone[best].hi)) best = z;
      if(side < 0 && gZone[z].hi >= price && (best < 0 || gZone[z].lo < gZone[best].lo)) best = z;
     }
   return best;
  }

// next zone strictly beyond price in direction dir (for TP)
int NextZoneBeyond(int dir, double price, int minScore)
  {
   int best = -1;
   for(int z = 0; z < gNZone; z++)
     {
      if(gZone[z].score < minScore) continue;
      if(dir > 0 && gZone[z].lo > price && (best < 0 || gZone[z].lo < gZone[best].lo)) best = z;
      if(dir < 0 && gZone[z].hi < price && (best < 0 || gZone[z].hi > gZone[best].hi)) best = z;
     }
   return best;
  }

string ZoneText(int z)
  {
   if(z < 0) return "none";
   return StringFormat("%s - %s score %d [%s]", Px(gZone[z].lo), Px(gZone[z].hi), gZone[z].score, MaskText(gZone[z].mask));
  }

//==================== DATA UPDATES ====================
void UpdateData()
  {
   datetime d0 = iTime(_Symbol, PERIOD_D1, 0);
   if(d0 != 0 && (!gLevelsOK || d0 != gT_D1) && BuildLevels())
     {
      gT_D1 = d0;
      gLevelsOK = true;
      gZonesDirty = true;
     }
   datetime h0 = iTime(_Symbol, PERIOD_H1, 0);
   if(h0 != 0 && (!gH1OK || h0 != gT_H1))
     {
      double ef[3], es[3], a = 0;
      bool ok = CopyRates(_Symbol, PERIOD_H1, 0, InpH1Lookback + 2 * InpSwingH1 + 5, gH1) >= 2 * InpSwingH1 + 30;
      for(int t = 0; t < 3 && ok; t++)
         if(!GetBuf(gHEmaF[t], 1, ef[t]) || !GetBuf(gHEmaS[t], 1, es[t])) ok = false;
      if(ok && GetBuf(gHAtrH1, 1, a) && a > 0)
        {
         for(int t = 0; t < 3; t++)
           {
            gEmaF[t] = ef[t];
            gEmaS[t] = es[t];
           }
         gAtrH1 = a;
         int old = gTrend;
         AnalyzeH1();
         if(gH1OK && old != gTrend && InpAlertTrend)
            Notify(StringFormat("%s H1 trend changed: %s -> %s", _Symbol, Dir(old), gTrend == 0 ? "UNCLEAR" : Dir(gTrend)));
         gT_H1 = h0;
         gH1OK = true;
         gZonesDirty = true;
        }
     }
   datetime m15 = iTime(_Symbol, PERIOD_M15, 0);
   if(m15 != 0 && m15 != gT_M15)
     {
      double a = 0;
      if(CopyRates(_Symbol, PERIOD_M15, 0, 200, gM15) >= 50 && GetBuf(gHAtrM15, 1, a) && a > 0)
        {
         gAtrM15 = a;
         gT_M15 = m15;
         gM15OK = true;
        }
     }
   datetime m5 = iTime(_Symbol, PERIOD_M5, 0);
   if(m5 != 0 && m5 != gT_M5 && CopyRates(_Symbol, PERIOD_M5, 0, 200, gM5) >= 50)
     {
      gT_M5 = m5;
      gM5OK = true;
      gM5New = true;
     }
   if(gZonesDirty) BuildZones();
  }

bool Ready() { return gLevelsOK && gH1OK && gM15OK && gM5OK && gAtrM15 > 0; }

//==================== NEWS / GUARDS ====================
void RefreshNews()
  {
   if(!InpUseNews || MQLInfoInteger(MQL_TESTER)) return;
   datetime now = TimeTradeServer();
   if(now < gNewsRefresh) return;
   gNewsRefresh = now + 600;
   gNNews = 0;
   ArrayResize(gNewsT, 0);
   ArrayResize(gNewsName, 0);
   ArrayResize(gNewsAlerted, 0);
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
         if(!CalendarEventById(v[i].event_id, ev) || ev.importance != CALENDAR_IMPORTANCE_HIGH) continue;
         ArrayResize(gNewsT, gNNews + 1, 16);
         ArrayResize(gNewsName, gNNews + 1, 16);
         ArrayResize(gNewsAlerted, gNNews + 1, 16);
         gNewsT[gNNews] = v[i].time;
         gNewsName[gNNews] = cc + " " + ev.name;
         gNewsAlerted[gNNews] = false;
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
         why = "news: " + StringSubstr(gNewsName[i], 0, 40) + " " + TimeToString(gNewsT[i], TIME_MINUTES);
         return true;
        }
   return false;
  }

string NextNewsText()
  {
   if(!InpUseNews) return "off";
   if(MQLInfoInteger(MQL_TESTER)) return "off in tester";
   datetime now = TimeTradeServer();
   for(int i = 0; i < gNNews; i++)
      if(gNewsT[i] >= now - (long)InpNewsAfter * 60)
         return StringSubstr(gNewsName[i], 0, 36) + " " + TimeToString(gNewsT[i], TIME_MINUTES);
   return "none in 24 h";
  }

bool SpreadWide()
  {
   double sp = SymbolInfoDouble(_Symbol, SYMBOL_ASK) - SymbolInfoDouble(_Symbol, SYMBOL_BID);
   return gAtrM15 > 0 && sp > InpMaxSpreadATR * gAtrM15;
  }

bool FridayTime()
  {
   if(!InpFridayClose || gFridayMin < 0) return false;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   return t.day_of_week == 5 && t.hour * 60 + t.min >= gFridayMin;
  }

// guard for opening hedges / DCA and for unlocks
bool GuardBlock(string &why)
  {
   if(gPaused)
     {
      why = "paused";
      return true;
     }
   if(gNewsNow)
     {
      why = gNewsWhy;
      return true;
     }
   if(SpreadWide())
     {
      why = "spread too wide";
      return true;
     }
   if(FridayTime())
     {
      why = "Friday close time";
      return true;
     }
   return false;
  }

//==================== POSITIONS ====================
void ScanPositions()
  {
   gNP = 0;
   ArrayResize(gP, 0);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long mg = PositionGetInteger(POSITION_MAGIC);
      bool own = mg == InpMagic;
      if(!own && !InList(mg, gManage) && !InList(mg, gHedgeM)) continue;
      ArrayResize(gP, gNP + 1, 32);
      gP[gNP].tk = tk;
      gP[gNP].dir = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
      gP[gNP].vol = PositionGetDouble(POSITION_VOLUME);
      gP[gNP].open = PositionGetDouble(POSITION_PRICE_OPEN);
      gP[gNP].sl = PositionGetDouble(POSITION_SL);
      gP[gNP].tp = PositionGetDouble(POSITION_TP);
      gP[gNP].pl = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      gP[gNP].magic = mg;
      gP[gNP].t = (datetime)PositionGetInteger(POSITION_TIME);
      gP[gNP].ea = InList(mg, gEAM);
      gP[gNP].parent = 0;
      if(own)
        {
         double hp = GVGet("HP_" + TkS(tk), 0), dp = GVGet("DP_" + TkS(tk), 0);
         if(hp > 0)
           {
            gP[gNP].kind = KD_HEDGE;
            gP[gNP].parent = (ulong)hp;
           }
         else
            if(dp > 0)
              {
               gP[gNP].kind = KD_DCA;
               gP[gNP].parent = (ulong)dp;
              }
            else gP[gNP].kind = KD_PARENT;
        }
      else gP[gNP].kind = InList(mg, gHedgeM) ? KD_PARENT : KD_WATCH;
      gNP++;
     }
  }

int FindPos(ulong tk)
  {
   for(int i = 0; i < gNP; i++)
      if(gP[i].tk == tk) return i;
   return -1;
  }

// v1.10: net lots of all hedge-group trades in direction d (watch-only trades excluded).
// A trade already covered by opposite trades (manual lock) has no net exposure to hedge.
double NetGroupLots(int d)
  {
   double s = 0;
   for(int i = 0; i < gNP; i++)
      if(gP[i].kind != KD_WATCH) s += gP[i].dir * gP[i].vol;
   return s * d;
  }

double HedgeLots(ulong parent)
  {
   double s = 0;
   for(int i = 0; i < gNP; i++)
      if(gP[i].kind == KD_HEDGE && gP[i].parent == parent) s += gP[i].vol;
   return s;
  }

double TotalLots()
  {
   double s = 0;
   for(int i = 0; i < gNP; i++) s += gP[i].vol;
   return s;
  }

bool ModifyPos(ulong tk, int dir, double nsl, double ntp, double cursl, double curtp)
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double stopsD = StopsDist(), frz = FreezeDist();
   if(nsl > 0 && (dir > 0 ? bid - nsl <= stopsD : nsl - ask <= stopsD)) return false;
   if(ntp > 0 && (dir > 0 ? ntp - bid <= stopsD : ask - ntp <= stopsD)) return false;
   if(frz > 0)
     {
      if(cursl > 0 && (dir > 0 ? bid - cursl : cursl - ask) <= frz) return false;
      if(curtp > 0 && (dir > 0 ? curtp - bid : ask - curtp) <= frz) return false;
     }
   if(!trade.PositionModify(tk, nsl, ntp) || trade.ResultRetcode() != TRADE_RETCODE_DONE)
     {
      PrintFormat("Modify #%s failed: %u %s (retry next tick)", TkS(tk), trade.ResultRetcode(), trade.ResultRetcodeDescription());
      return false;
     }
   return true;
  }

// the close is sent with the position's own magic so that its EA still sees the result
bool ClosePos(ulong tk, string why)
  {
   if(!PositionSelectByTicket(tk)) return false;
   long mg = PositionGetInteger(POSITION_MAGIC);
   trade.SetExpertMagicNumber((ulong)mg);
   bool ok = trade.PositionClose(tk);
   uint rc = trade.ResultRetcode();
   trade.SetExpertMagicNumber((ulong)InpMagic);
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL))
     {
      PrintFormat("Close #%s failed: %u %s (retry next tick)", TkS(tk), rc, trade.ResultRetcodeDescription());
      return false;
     }
   Act("CLOSE", "#" + TkS(tk) + " " + why);
   gHistDirty = true;
   return true;
  }

bool PartialPos(ulong tk, double vol, string why)
  {
   if(!PositionSelectByTicket(tk)) return false;
   long mg = PositionGetInteger(POSITION_MAGIC);
   trade.SetExpertMagicNumber((ulong)mg);
   bool ok = trade.PositionClosePartial(tk, vol);
   uint rc = trade.ResultRetcode();
   trade.SetExpertMagicNumber((ulong)InpMagic);
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL))
     {
      PrintFormat("Partial close #%s failed: %u %s (retry next tick)", TkS(tk), rc, trade.ResultRetcodeDescription());
      return false;
     }
   Act("PARTIAL", StringFormat("#%s %.2f lot: %s", TkS(tk), vol, why));
   gHistDirty = true;
   return true;
  }

// market order with this assistant's magic; returns the new position ticket
bool OpenPos(int dir, double vol, double sl, double tp, string cm, ulong &posTk)
  {
   posTk = 0;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double price = dir > 0 ? ask : bid;
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(vmax > 0 && vol > vmax) vol = vmax;
   double m1 = 0;
   if(OrderCalcMargin(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, 1.0, price, m1) && m1 > 0)
     {
      double byMargin = AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.95 / m1;
      if(vol > byMargin) vol = byMargin;
     }
   vol = NormVolDown(vol);
   if(vol < vmin)
     {
      Print("Open skipped: lot below broker minimum or no free margin");
      return false;
     }
   double stopsD = StopsDist() + Pt();
   if(sl > 0 && (dir > 0 ? bid - sl < stopsD : sl - ask < stopsD)) sl = 0;
   if(tp > 0 && (dir > 0 ? tp - ask < stopsD : bid - tp < stopsD)) tp = 0;
   trade.SetTypeFillingBySymbol(_Symbol);
   bool ok = dir > 0 ? trade.Buy(vol, _Symbol, 0.0, sl > 0 ? NormP(sl) : 0.0, tp > 0 ? NormP(tp) : 0.0, cm)
             : trade.Sell(vol, _Symbol, 0.0, sl > 0 ? NormP(sl) : 0.0, tp > 0 ? NormP(tp) : 0.0, cm);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL && rc != TRADE_RETCODE_PLACED))
     {
      PrintFormat("Open %s %.2f failed: %u %s", Dir(dir), vol, rc, trade.ResultRetcodeDescription());
      return false;
     }
   ulong deal = trade.ResultDeal();
   if(deal > 0 && HistoryDealSelect(deal)) posTk = (ulong)HistoryDealGetInteger(deal, DEAL_POSITION_ID);
   if(posTk == 0) posTk = trade.ResultOrder();
   gHistDirty = true;
   return true;
  }

//==================== 1 + 7: ONE-CLICK / LOT CALC ====================
double SLDist() { return InpSLMode == SLM_ATR ? InpSLATR * gAtrM15 : InpSLUSD; }

double LotForRisk(double slDist)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tv <= 0) tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(ts <= 0 || tv <= 0 || slDist <= 0) return 0;
   return AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPct / 100.0 / (slDist / ts * tv);
  }

void OneClick(int dir)
  {
   double slD = SLDist();
   if(slD <= 0)
     {
      Print("One-click: ATR not ready yet");
      return;
     }
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double entry = dir > 0 ? ask : bid;
   double sl = dir > 0 ? entry - slD : entry + slD;
   double tp = InpTPRR > 0 ? (dir > 0 ? entry + InpTPRR * slD : entry - InpTPRR * slD) : 0;
   double lot = LotForRisk(slD);
   if(TotalLots() + lot > InpMaxTotalLots) lot = InpMaxTotalLots - TotalLots();
   ulong pos = 0;
   if(OpenPos(dir, lot, sl, tp, "GSA M", pos))
      Act("ONE-CLICK", StringFormat("%s %.2f lot SL %s TP %s", Dir(dir), lot, Px(sl), Px(tp)));
  }

//==================== 2: MANUAL / OWN TRADE MANAGEMENT ====================
void ManageManual()
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   for(int i = 0; i < gNP && !gActed; i++)
     {
      if(gP[i].kind != KD_PARENT || gP[i].ea) continue;
      if(HedgeLots(gP[i].tk) > 0) continue;
      int d = gP[i].dir;
      double op = gP[i].open, sl = gP[i].sl, tp = gP[i].tp;
      string tks = TkS(gP[i].tk);
      // add a missing SL / TP
      if(gAtrM15 > 0 && ((InpManualAddSL && sl <= 0) || (InpManualAddTP && tp <= 0)))
        {
         double slD = SLDist();
         double cur = d > 0 ? bid : ask;
         double nsl = sl, ntp = tp;
         if(InpManualAddSL && sl <= 0)
           {
            nsl = d > 0 ? op - slD : op + slD;
            if(d > 0 ? nsl >= cur - StopsDist() : nsl <= cur + StopsDist()) nsl = d > 0 ? cur - slD : cur + slD;
           }
         if(InpManualAddTP && tp <= 0 && InpTPRR > 0)
           {
            ntp = d > 0 ? op + InpTPRR * slD : op - InpTPRR * slD;
            if(d > 0 ? ntp <= cur + StopsDist() : ntp >= cur - StopsDist()) ntp = d > 0 ? cur + InpTPRR * slD : cur - InpTPRR * slD;
           }
         nsl = nsl > 0 ? NormP(nsl) : 0;
         ntp = ntp > 0 ? NormP(ntp) : 0;
         if(ModifyPos(gP[i].tk, d, nsl, ntp, sl, tp)) Act("ADD SL/TP", StringFormat("#%s SL %s TP %s", tks, Px(nsl), Px(ntp)));
         continue;
        }
      double prof = d > 0 ? bid - op : op - ask;
      double R = GVGet("R_" + tks, 0);
      if(R <= 0 && sl > 0)
        {
         R = MathAbs(op - sl);
         GVSet("R_" + tks, R);
        }
      double trigger = R > 0 ? InpBEAtR * R : InpBEUSD;
      if(prof < trigger) continue;
      bool part = GVGet("P_" + tks, 0) > 0.5;
      if(!part && InpPartialPct > 0)
        {
         double pv = NormVolDown(gP[i].vol * InpPartialPct / 100.0);
         GVSet("P_" + tks, 1);
         if(pv >= vmin && NormVolDown(gP[i].vol - pv) >= vmin)
           {
            PartialPos(gP[i].tk, pv, "1R partial");
            continue;
           }
        }
      double target = d > 0 ? op + InpBEBufUSD : op - InpBEBufUSD;
      if(InpTrail && gAtrM15 > 0)
        {
         double tr = d > 0 ? bid - InpTrailATR * gAtrM15 : ask + InpTrailATR * gAtrM15;
         target = d > 0 ? MathMax(target, tr) : MathMin(target, tr);
        }
      target = NormP(target);
      bool better = d > 0 ? (sl <= 0 || target > sl + Pt() * 0.5) : (sl <= 0 || target < sl - Pt() * 0.5);
      if(better && ModifyPos(gP[i].tk, d, target, tp, sl, tp)) Act("BE/TRAIL", StringFormat("#%s SL %s", tks, Px(target)));
     }
  }

//==================== 9: SMART HEDGE ====================
// support zone of a trade: the zone holding the entry or the nearest one behind it
int TradeZone(int dir, double entry)
  {
   int z = ZoneAt(entry);
   if(z >= 0 && gZone[z].score >= 2) return z;
   return NearestZone(dir > 0 ? 1 : -1, entry, 2);
  }

// an M15 candle (closed after 'since') closed beyond the last M15 swing or beyond the trade's zone
bool M15Failed(int dir, double entry, datetime since)
  {
   int n = ArraySize(gM15);
   int z = TradeZone(dir, entry);
   for(int k = 1; k < n - 2 * InpSwingM15 - 2 && gM15[k].time >= since; k++)
     {
      double c = gM15[k].close;
      if(z >= 0 && (dir > 0 ? c < gZone[z].lo : c > gZone[z].hi)) return true;
      SwingT s = dir > 0 ? LastSwingLow(gM15, InpSwingM15, k + 1) : LastSwingHigh(gM15, InpSwingM15, k + 1);
      if(s.ok && (dir > 0 ? c < s.price : c > s.price)) return true;
     }
   return false;
  }

// last closed M5 candle broke the last M5 swing in direction dir
bool M5Break(int dir)
  {
   if(ArraySize(gM5) < 2 * InpSwingM5 + 10) return false;
   SwingT s = dir > 0 ? LastSwingHigh(gM5, InpSwingM5, 2) : LastSwingLow(gM5, InpSwingM5, 2);
   return s.ok && (dir > 0 ? gM5[1].close > s.price : gM5[1].close < s.price);
  }

void OpenHedge(int pi, double vol, bool full)
  {
   int hd = -gP[pi].dir;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sp = ask - bid;
   double entry = hd > 0 ? ask : bid;
   double sl = hd > 0 ? gP[pi].open - sp : gP[pi].open + sp;
   double tp = 0;
   int z = NextZoneBeyond(hd, entry, InpHedgeTPScore);
   if(z >= 0)
     {
      tp = hd > 0 ? gZone[z].lo - sp : gZone[z].hi + sp;
      if(MathAbs(tp - entry) < 0.5 * gAtrM15) tp = 0;
     }
   if(TotalLots() + vol > InpMaxTotalLots)
     {
      gLastBlock = StringFormat("hedge skipped: max total lots %.2f", InpMaxTotalLots);
      return;
     }
   ulong pos = 0;
   string ptk = TkS(gP[pi].tk);
   if(!OpenPos(hd, vol, sl, tp, "GSA H", pos)) return;
   if(pos > 0) GVSet("HP_" + TkS(pos), (double)gP[pi].tk);
   int cnt = (int)GVGet("HC_" + ptk, 0) + 1;
   GVSet("HC_" + ptk, (double)cnt);
   gStHedge++;
   Act("HEDGE", StringFormat("%s %.2f lot (%s) for #%s %s %.2f | hedge %d/%d | SL %s TP %s", Dir(hd), vol, full ? "full" : "50%",
                             ptk, Dir(gP[pi].dir), gP[pi].vol, cnt, InpMaxHedges, Px(sl), tp > 0 ? Px(tp) : "-"));
   Notify(StringFormat("%s hedge %s %.2f lot opened for #%s", _Symbol, Dir(hd), vol, ptk));
  }

void ManageHedges()
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   string why = "";
   bool blocked = GuardBlock(why);
   // A) open or top up hedges
   if(gHedgeEnabled && InpHedgeOn && Ready())
     {
      for(int i = 0; i < gNP && !gActed; i++)
        {
         if(gP[i].kind != KD_PARENT) continue;
         int d = gP[i].dir;
         double adverse = d > 0 ? gP[i].open - bid : ask - gP[i].open;
         double trigger = gP[i].sl > 0 ? InpHedgeSLFrac * MathAbs(gP[i].open - gP[i].sl) : InpHedgeUSD;
         if(adverse < trigger) continue;
         string ptk = TkS(gP[i].tk);
         int cnt = (int)GVGet("HC_" + ptk, 0);
         if(cnt >= InpMaxHedges) continue;
         datetime lastClose = (datetime)GVGet("HT_" + ptk, 0);
         datetime since = lastClose > gP[i].t ? lastClose : gP[i].t;
         bool conf = M15Failed(d, gP[i].open, since);
         double frac = 1.0;
         if(InpHedgeNeedM15 && !conf) frac = (InpAdaptiveHedge && lastClose == 0) ? 0.5 : 0.0;
         if(frac <= 0) continue;
         double hl = HedgeLots(gP[i].tk);
         double need = NormVolDown(gP[i].vol * InpHedgeLotPct / 100.0 * frac - hl);
         // v1.10: never hedge more than the group's open net lots in this direction
         double netOpen = NetGroupLots(d);
         if(netOpen <= 0)
           {
            gLastBlock = "hedge skipped: #" + ptk + " already covered by opposite trades";
            continue;
           }
         if(need > netOpen) need = NormVolDown(netOpen);
         if(need < SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN)) continue;
         if(blocked)
           {
            gLastBlock = "hedge waiting: " + why;
            continue;
           }
         OpenHedge(i, need, frac >= 1.0);
        }
     }
   // B) manage open hedges
   for(int i = 0; i < gNP && !gActed; i++)
     {
      if(gP[i].kind != KD_HEDGE) continue;
      int hd = gP[i].dir;
      int pi = FindPos(gP[i].parent);
      double prof = hd > 0 ? bid - gP[i].open : gP[i].open - ask;
      if(pi < 0)
        {
         // parent closed: close a losing hedge, protect a winning one
         if(gP[i].pl < 0 && InpOrphanCloseLoss)
           {
            ClosePos(gP[i].tk, "parent closed, hedge in loss");
            continue;
           }
         if(gAtrM15 > 0 && prof > 0)
           {
            double be = hd > 0 ? gP[i].open + InpBEBufUSD : gP[i].open - InpBEBufUSD;
            double tr = hd > 0 ? bid - InpTrailATR * gAtrM15 : ask + InpTrailATR * gAtrM15;
            double target = NormP(hd > 0 ? MathMax(be, tr) : MathMin(be, tr));
            bool better = hd > 0 ? (gP[i].sl <= 0 || target > gP[i].sl + Pt() * 0.5) : (gP[i].sl <= 0 || target < gP[i].sl - Pt() * 0.5);
            if(better && (hd > 0 ? target < bid : target > ask)) ModifyPos(gP[i].tk, hd, target, gP[i].tp, gP[i].sl, gP[i].tp);
           }
         continue;
        }
      // hedge SL to breakeven once in profit
      if(gAtrM15 > 0 && prof >= InpHedgeBEATR * gAtrM15)
        {
         double be = NormP(hd > 0 ? gP[i].open + InpBEBufUSD : gP[i].open - InpBEBufUSD);
         bool better = hd > 0 ? (gP[i].sl <= 0 || be > gP[i].sl + Pt() * 0.5) : (gP[i].sl <= 0 || be < gP[i].sl - Pt() * 0.5);
         if(better && ModifyPos(gP[i].tk, hd, be, gP[i].tp, gP[i].sl, gP[i].tp))
            Act("HEDGE BE", StringFormat("#%s SL %s", TkS(gP[i].tk), Px(be)));
         if(gActed) continue;
        }
      // smart unlock: M5 break back in the parent's direction
      if(InpSmartUnlock && gM5New && M5Break(gP[pi].dir))
        {
         if(blocked)
           {
            gLastBlock = "unlock waiting: " + why;
            continue;
           }
         if(ClosePos(gP[i].tk, StringFormat("smart unlock (M5 break %s)", Dir(gP[pi].dir)))) gStUnlock++;
        }
     }
  }

//==================== 10: SMART RECOVERY ====================
void Recovery()
  {
   if(!InpRecovery) return;
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   for(int i = 0; i < gNP && !gActed; i++)
     {
      if(gP[i].kind != KD_PARENT) continue;
      string ptk = TkS(gP[i].tk);
      double bank = GVGet("HB_" + ptk, 0);
      if(bank <= 0 || gP[i].pl >= 0 || HedgeLots(gP[i].tk) > 0) continue;
      double lossPerLot = -gP[i].pl / gP[i].vol;
      if(lossPerLot <= 0) continue;
      double cv = NormVolDown(bank / lossPerLot);
      if(cv < vmin) continue;
      if(cv >= gP[i].vol - vmin + 1e-9)
        {
         if(bank >= -gP[i].pl && ClosePos(gP[i].tk, StringFormat("recovery: hedge profit %.2f covers the loss", bank)))
           {
            GVSet("HB_" + ptk, bank + gP[i].pl);
            gStRecov++;
           }
         continue;
        }
      if(PartialPos(gP[i].tk, cv, StringFormat("recovery with hedge profit %.2f", bank)))
        {
         GVSet("HB_" + ptk, MathMax(0.0, bank - cv * lossPerLot));
         gStRecov++;
        }
     }
  }

//==================== 11: SMART DCA ====================
void SmartDCA()
  {
   if(!InpDCAOn || !Ready()) return;
   string why = "";
   if(GuardBlock(why)) return;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   for(int i = 0; i < gNP && !gActed; i++)
     {
      if(gP[i].kind != KD_PARENT || gP[i].ea || HedgeLots(gP[i].tk) > 0) continue;
      string ptk = TkS(gP[i].tk);
      int cnt = (int)GVGet("DC_" + ptk, 0);
      if(cnt >= InpDCAMax) continue;
      int d = gP[i].dir;
      double cur = d > 0 ? bid : ask;
      double adverse = d > 0 ? gP[i].open - bid : ask - gP[i].open;
      if(adverse < InpDCAGapUSD * (cnt + 1)) continue;
      int z = ZoneAt(cur);
      if(z < 0 || gZone[z].score < InpDCAMinScore) continue;
      double vol = NormVolDown(gP[i].vol * InpDCALotPct / 100.0);
      if(TotalLots() + vol > InpMaxTotalLots) continue;
      ulong pos = 0;
      if(OpenPos(d, vol, gP[i].sl, gP[i].tp, "GSA D", pos))
        {
         if(pos > 0) GVSet("DP_" + TkS(pos), (double)gP[i].tk);
         GVSet("DC_" + ptk, (double)(cnt + 1));
         gStDCA++;
         Act("DCA", StringFormat("%s %.2f lot for #%s in zone score %d (%d/%d)", Dir(d), vol, ptk, gZone[z].score, cnt + 1, InpDCAMax));
        }
     }
  }

//==================== 5 + PAIR / BASKET ====================
void PairAndBasket()
  {
   double sum = 0;
   int nh = 0, ns = 0;
   for(int i = 0; i < gNP; i++)
     {
      if(gP[i].kind == KD_WATCH) continue;
      sum += gP[i].pl;
      ns++;
      if(gP[i].kind == KD_HEDGE) nh++;
     }
   if(ns == 0) return;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   bool maxLoss = InpBasketMaxLossPct > 0 && sum <= -bal * InpBasketMaxLossPct / 100.0;
   bool target = nh > 0 && InpBasketTPUSD > 0 && sum >= InpBasketTPUSD;
   if(maxLoss || target)
     {
      string why = maxLoss ? StringFormat("basket max loss %.2f", sum) : StringFormat("basket target %.2f", sum);
      for(int i = 0; i < gNP; i++)
         if(gP[i].kind != KD_WATCH) ClosePos(gP[i].tk, why);
      if(target) gStBasket++;
      if(!MQLInfoInteger(MQL_TESTER)) Notify(_Symbol + " " + why + ": hedge-group trades closed");
      gActed = true;
      return;
     }
   if(!InpPairClose) return;
   // worst losers first, each with the best opposite trade
   bool used[];
   ArrayResize(used, gNP);
   for(int i = 0; i < gNP; i++) used[i] = false;
   for(int pass = 0; pass < gNP; pass++)
     {
      int w = -1;
      for(int i = 0; i < gNP; i++)
         if(gP[i].kind != KD_WATCH && !used[i] && (w < 0 || gP[i].pl < gP[w].pl)) w = i;
      if(w < 0 || gP[w].pl >= 0) return;   // pair close is only for rescuing a losing trade
      used[w] = true;
      int o = -1;
      for(int i = 0; i < gNP; i++)
         if(i != w && gP[i].kind != KD_WATCH && gP[i].dir != gP[w].dir && (o < 0 || gP[i].pl > gP[o].pl)) o = i;
      if(o < 0) continue;
      if(gP[w].pl + gP[o].pl >= InpPairUSD)
        {
         string why = StringFormat("pair close %+.2f (%s #%s + %s #%s)", gP[w].pl + gP[o].pl, Dir(gP[w].dir), TkS(gP[w].tk), Dir(gP[o].dir), TkS(gP[o].tk));
         bool a = ClosePos(gP[w].tk, why);
         bool b = ClosePos(gP[o].tk, why);
         if(a || b) gStPair++;
         gActed = true;
         return;
        }
     }
  }

//==================== 13: FRIDAY CLOSE / DAY / REPORT ====================
void FridayClose()
  {
   if(!FridayTime()) return;
   bool any = false;
   for(int i = 0; i < gNP; i++)
      if(ClosePos(gP[i].tk, "Friday close")) any = true;
   if(any) gActed = true;
  }

void UpdateHistory()
  {
   datetime ds = StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
   if(!HistorySelect(ds, TimeCurrent() + 86400)) return;
   gTodayPL = 0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0 || HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      long mg = HistoryDealGetInteger(d, DEAL_MAGIC);
      if(mg != InpMagic && !InList(mg, gManage) && !InList(mg, gHedgeM)) continue;
      gTodayPL += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_COMMISSION);
     }
   gHistDirty = false;
  }

string ReportText(string title)
  {
   return StringSubstr(StringFormat("GoldAssistant %s: P/L %+.2f | hedges %d | unlocks %d | pair %d | basket %d | recovery %d | DCA %d",
                                    title, gTodayPL, gStHedge, gStUnlock, gStPair, gStBasket, gStRecov, gStDCA), 0, 255);
  }

void CleanGV()
  {
   string keys[6] = {"HP_", "DP_", "HC_", "HT_", "HB_", "DC_"};
   string keys2[2] = {"R_", "P_"};
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
     {
      string nm = GlobalVariableName(i);
      string tks = "";
      for(int k = 0; k < 6 && tks == ""; k++)
         if(StringFind(nm, GVN(keys[k])) == 0) tks = StringSubstr(nm, StringLen(GVN(keys[k])));
      for(int k = 0; k < 2 && tks == ""; k++)
         if(StringFind(nm, GVN(keys2[k])) == 0) tks = StringSubstr(nm, StringLen(GVN(keys2[k])));
      if(tks == "") continue;
      ulong tk = (ulong)StringToInteger(tks);
      if(tk == 0 || !PositionSelectByTicket(tk)) GlobalVariableDel(nm);
     }
  }

void CheckDay()
  {
   if(TimeCurrent() < D'2020.01.01 00:00') return;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   int key = t.year * 1000 + t.day_of_year;
   if(key == gDayKey) return;
   if(gDayKey != -1)
     {
      UpdateHistory();
      string rep = ReportText("day report");
      Print(rep);
      if(InpDailyReport && !MQLInfoInteger(MQL_TESTER) && !SendNotification(rep)) Print("Report push failed (set the MetaQuotes ID)");
      Journal("REPORT", rep);
      CleanGV();
     }
   gDayKey = key;
   gStHedge = 0;
   gStUnlock = 0;
   gStPair = 0;
   gStBasket = 0;
   gStRecov = 0;
   gStDCA = 0;
   gHistDirty = true;
  }

//==================== 6: ALERTS ====================
void Alerts()
  {
   if(!Ready()) return;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(InpAlertZone)
     {
      int z = ZoneAt(bid);
      long key = 0;
      if(z >= 0 && gZone[z].score >= InpAlertScore) key = (long)MathRound((gZone[z].lo + gZone[z].hi) * 50.0);
      if(key != 0 && key != gLastZoneKey)
         Notify(StringFormat("%s price %s entered zone %s - %s score %d [%s]", _Symbol, Px(bid), Px(gZone[z].lo), Px(gZone[z].hi),
                             gZone[z].score, MaskText(gZone[z].mask)));
      gLastZoneKey = key;
     }
   if(InpAlertNews && InpUseNews && !MQLInfoInteger(MQL_TESTER))
     {
      datetime now = TimeTradeServer();
      for(int i = 0; i < gNNews; i++)
         if(!gNewsAlerted[i] && now >= gNewsT[i] - 900 && now < gNewsT[i])
           {
            gNewsAlerted[i] = true;
            Notify("High-impact news in 15 min: " + gNewsName[i] + " " + TimeToString(gNewsT[i], TIME_MINUTES));
           }
     }
  }

//==================== 12 + BASKET LINES ====================
void BasketLines(double &bePrice, double &tgPrice, double &netLots)
  {
   bePrice = 0;
   tgPrice = 0;
   netLots = 0;
   double sum = 0;
   int n = 0;
   for(int i = 0; i < gNP; i++)
     {
      if(gP[i].kind == KD_WATCH) continue;
      netLots += gP[i].dir * gP[i].vol;
      sum += gP[i].pl;
      n++;
     }
   double vpp = VPP();
   double mid = (SymbolInfoDouble(_Symbol, SYMBOL_BID) + SymbolInfoDouble(_Symbol, SYMBOL_ASK)) / 2.0;
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   bool show = InpBasketLines && n > 0 && MathAbs(netLots) >= vmin * 0.5 && vpp > 0;
   if(show)
     {
      bePrice = mid + (0.0 - sum) / (netLots * vpp);
      tgPrice = mid + (InpBasketTPUSD - sum) / (netLots * vpp);
     }
   string nb = PFX + "BL_BE", nt = PFX + "BL_TG";
   if(!show)
     {
      ObjectDelete(0, nb);
      ObjectDelete(0, nt);
      return;
     }
   if(ObjectFind(0, nb) < 0)
     {
      ObjectCreate(0, nb, OBJ_HLINE, 0, 0, bePrice);
      ObjectSetInteger(0, nb, OBJPROP_COLOR, clrGold);
      ObjectSetInteger(0, nb, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetInteger(0, nb, OBJPROP_SELECTABLE, false);
     }
   if(ObjectFind(0, nt) < 0)
     {
      ObjectCreate(0, nt, OBJ_HLINE, 0, 0, tgPrice);
      ObjectSetInteger(0, nt, OBJPROP_COLOR, clrLime);
      ObjectSetInteger(0, nt, OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, nt, OBJPROP_SELECTABLE, false);
     }
   ObjectSetDouble(0, nb, OBJPROP_PRICE, bePrice);
   ObjectSetDouble(0, nt, OBJPROP_PRICE, tgPrice);
   ObjectSetString(0, nb, OBJPROP_TEXT, "basket breakeven");
   ObjectSetString(0, nt, OBJPROP_TEXT, StringFormat("basket +%.0f", InpBasketTPUSD));
  }

string RiskText()
  {
   double bl = 0, sl = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) bl += PositionGetDouble(POSITION_VOLUME);
      else sl += PositionGetDouble(POSITION_VOLUME);
     }
   double net = bl - sl;
   double ml = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   string mc = "-";
   double margin = AccountInfoDouble(ACCOUNT_MARGIN), eq = AccountInfoDouble(ACCOUNT_EQUITY), vpp = VPP();
   if(MathAbs(net) > 0 && margin > 0 && vpp > 0 &&
      AccountInfoInteger(ACCOUNT_MARGIN_SO_MODE) == ACCOUNT_STOPOUT_MODE_PERCENT)
     {
      double eqCall = margin * AccountInfoDouble(ACCOUNT_MARGIN_SO_CALL) / 100.0;
      double move = (eq - eqCall) / (MathAbs(net) * vpp);
      double px = net > 0 ? SymbolInfoDouble(_Symbol, SYMBOL_BID) - move : SymbolInfoDouble(_Symbol, SYMBOL_ASK) + move;
      mc = px > 0 ? "~" + Px(px) : "far";
     }
   // v1.10: no margin used (or fully locked with zero margin) -> show "-" instead of 0%
   string mls = (margin > 0 && ml > 0) ? StringFormat("%.0f%%", ml) : "-";
   return StringFormat("Risk: BUY %.2f / SELL %.2f lots | net %+.2f | margin level %s | margin call %s",
                       bl, sl, net, mls, MathAbs(net) > 0 ? mc : "- (locked)");
  }

//==================== PANEL ====================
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

void PButton(string id, int col, int row, string text, color bg)
  {
   string nm = PFX + id;
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, nm, OBJPROP_XSIZE, 92);
      ObjectSetInteger(0, nm, OBJPROP_YSIZE, 20);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, clrWhite);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, InpPanelX + 8 + col * 96);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, InpPanelY + 12 + PLINES * 16 + row * 24);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetString(0, nm, OBJPROP_TEXT, text);
  }

string SessionName()
  {
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(t.hour >= 9 && t.hour < 15) return "London";
   if(t.hour >= 15 && t.hour < 23) return "New York";
   return "Asia";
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
      ObjectSetInteger(0, bg, OBJPROP_XSIZE, 780);
      ObjectSetInteger(0, bg, OBJPROP_YSIZE, PLINES * 16 + 66);
      ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'16,24,22');
      ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, bg, OBJPROP_COLOR, C'50,90,70');
      ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
     }
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   PLabel(0, StringFormat("GOLD SMART ASSISTANT v1.10 | %s | magic %s | hedge %s%s", _Symbol, IntegerToString(InpMagic),
                          (gHedgeEnabled && InpHedgeOn) ? "ON" : "OFF", gPaused ? " | PAUSED" : ""), clrOrange);
   string tr = gTrend > 0 ? "UP" : (gTrend < 0 ? "DOWN" : "UNCLEAR");
   PLabel(1, StringFormat("H1 trend: %s | EMA21 %s / EMA34 %s | Fib %s", tr, Px(gEmaF[0]), Px(gEmaS[0]),
                          gFibOK ? Px(gFibLo) + " - " + Px(gFibHi) : "none"), gTrend > 0 ? clrLime : (gTrend < 0 ? clrTomato : clrGold));
   PLabel(2, "Support   : " + ZoneText(NearestZone(1, bid, 2)), clrMediumSeaGreen);
   PLabel(3, "Resistance: " + ZoneText(NearestZone(-1, ask, 2)), clrIndianRed);
   PLabel(4, StringFormat("Spread %s | ATR M15 %s | ATR H1 %s | %s session | news: %s", Px(ask - bid), Px(gAtrM15), Px(gAtrH1),
                          SessionName(), gNewsNow ? gNewsWhy : NextNewsText()), gNewsNow ? clrGold : clrSilver);
   double slD = SLDist();
   PLabel(5, StringFormat("Lot calc: risk %.2f%% | SL %s (%s) -> %.2f lot | TP %.1fR", InpRiskPct, Px(slD),
                          InpSLMode == SLM_ATR ? StringFormat("%.1f x ATR M15", InpSLATR) : "fixed $", NormVolDown(LotForRisk(slD)), InpTPRR), clrSilver);
   int np = 0, nh = 0, nd = 0, nw = 0;
   double sumS = 0;
   for(int i = 0; i < gNP; i++)
     {
      if(gP[i].kind == KD_PARENT) np++;
      if(gP[i].kind == KD_HEDGE) nh++;
      if(gP[i].kind == KD_DCA) nd++;
      if(gP[i].kind == KD_WATCH) nw++;
      if(gP[i].kind != KD_WATCH) sumS += gP[i].pl;
     }
   PLabel(6, StringFormat("Trades: hedge-group %d (parents %d, hedges %d, DCA %d) | watch-only %d | group P/L %+.2f",
                          np + nh + nd, np, nh, nd, nw, sumS), sumS >= 0 ? clrLime : clrTomato);
   double be = 0, tg = 0, net = 0;
   BasketLines(be, tg, net);
   string bt = "Basket: no group trades";
   if(np + nh + nd > 0)
      bt = be > 0 ? StringFormat("Basket: breakeven %s | +%.0f target %s | net %+.2f lots", Px(be), InpBasketTPUSD, Px(tg), net)
           : StringFormat("Basket: fully locked (net %+.2f lots), waiting for pair / basket close", net);
   PLabel(7, bt, clrGold);
   PLabel(8, StringFormat("Today: hedges %d | unlocks %d | pair closes %d | basket %d | recovery %d | DCA %d", gStHedge, gStUnlock,
                          gStPair, gStBasket, gStRecov, gStDCA), clrSilver);
   PLabel(9, RiskText(), clrSilver);
   PLabel(10, StringFormat("Today P/L (watched) %+.2f | Friday close %s | report %s | DCA %s", gTodayPL,
                           InpFridayClose ? InpFridayTime : "off", InpDailyReport ? "on" : "off", InpDCAOn ? "on" : "off"),
          gTodayPL >= 0 ? clrLime : clrTomato);
   PLabel(11, "Last action: " + gLastAction, clrWhite);
   PLabel(12, "Waiting / blocked: " + gLastBlock, clrGold);
   PLabel(13, Ready() ? "Data ready" : "Loading H1 / M15 / M5 history ...", Ready() ? clrDimGray : clrGold);
   PButton("B_BUY", 0, 0, "BUY", C'20,110,60');
   PButton("B_SELL", 1, 0, "SELL", C'140,40,40');
   PButton("B_CALL", 2, 0, "CLOSE ALL", C'120,30,30');
   PButton("B_CPROF", 3, 0, "CLOSE +", C'40,90,60');
   PButton("B_CLOSS", 4, 0, "CLOSE -", C'110,50,40');
   PButton("B_CBUY", 5, 0, "CLOSE BUY", C'50,60,80');
   PButton("B_CSELL", 6, 0, "CLOSE SELL", C'50,60,80');
   PButton("B_HEDGE", 7, 0, (gHedgeEnabled && InpHedgeOn) ? "HEDGE: ON" : "HEDGE: OFF", (gHedgeEnabled && InpHedgeOn) ? C'30,90,90' : C'70,60,50');
   PButton("B_PAUSE", 0, 1, gPaused ? "RESUME" : "PAUSE", gPaused ? C'120,90,0' : C'50,60,80');
   PButton("B_REPORT", 1, 1, "REPORT", C'50,60,80');
   ChartRedraw();
  }

// mode: 0 all, 1 profit, 2 loss, 3 BUY, 4 SELL
void CloseGroup(int mode)
  {
   ScanPositions();
   string nm[5] = {"CLOSE ALL", "CLOSE PROFIT", "CLOSE LOSS", "CLOSE BUY", "CLOSE SELL"};
   for(int i = 0; i < gNP; i++)
     {
      bool ok = mode == 0 || (mode == 1 && gP[i].pl > 0) || (mode == 2 && gP[i].pl < 0) || (mode == 3 && gP[i].dir > 0) || (mode == 4 && gP[i].dir < 0);
      if(ok) ClosePos(gP[i].tk, nm[mode] + " button");
     }
  }

//==================== EVENTS ====================
int OnInit()
  {
   for(int t = 0; t < 3; t++)
     {
      gHEmaF[t] = INVALID_HANDLE;
      gHEmaS[t] = INVALID_HANDLE;
     }
   if(InpRiskPct <= 0 || InpSLATR <= 0 || InpSLUSD <= 0 || InpHedgeSLFrac <= 0 || InpHedgeUSD <= 0 || InpHedgeLotPct <= 0 ||
      InpMaxHedges < 1 || InpSwingH1 < 1 || InpSwingM15 < 1 || InpSwingM5 < 1 || InpEMASlow <= InpEMAFast || InpFibB <= InpFibA ||
      InpMaxTotalLots <= 0 || InpH1Lookback < 50)
     {
      Print("Inputs invalid: check risk, SL, hedge values, swings >= 1, EMA fast < slow, Fib A < B, max lots > 0");
      return(INIT_PARAMETERS_INCORRECT);
     }
   gFridayMin = ParseHHMM(InpFridayTime);
   if(InpFridayClose && gFridayMin < 0)
     {
      Print("Friday time must look like 23:00");
      return(INIT_PARAMETERS_INCORRECT);
     }
   ParseList(InpManageMagics, gManage);
   ParseList(InpHedgeMagics, gHedgeM);
   ParseList(InpEAMagics, gEAM);
   if(InList(InpMagic, gManage) || InList(InpMagic, gHedgeM))
     {
      Print("The assistant magic must not be in the watched / hedge lists");
      return(INIT_PARAMETERS_INCORRECT);
     }
   string s = _Symbol;
   StringToUpper(s);
   if(StringFind(s, "XAU") < 0 && StringFind(s, "GOLD") < 0) Print("Warning: this assistant is made for gold, chart symbol is ", _Symbol);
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
   gHAtrM15 = iATR(_Symbol, PERIOD_M15, 14);
   if(gHAtrH1 == INVALID_HANDLE || gHAtrM15 == INVALID_HANDLE)
     {
      Print("ATR handle failed");
      return(INIT_FAILED);
     }
   ArraySetAsSeries(gM5, true);
   ArraySetAsSeries(gM15, true);
   ArraySetAsSeries(gH1, true);
   gHedgeEnabled = InpHedgeOn;
   gDayKey = -1;
   CheckDay();
   PrintFormat("GoldSmartAssistantEA started on %s | magic %s | watch [%s] | hedge [%s] | EA (no SL/TP changes) [%s]",
               _Symbol, IntegerToString(InpMagic), InpManageMagics, InpHedgeMagics, InpEAMagics);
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
   if(gHAtrM15 != INVALID_HANDLE) IndicatorRelease(gHAtrM15);
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

void OnTick()
  {
   gActed = false;
   CheckDay();
   if(gHistDirty) UpdateHistory();
   UpdateData();
   RefreshNews();
   gNewsNow = NewsBlock(gNewsWhy);
   ScanPositions();
   FridayClose();
   if(!gActed && !gPaused)
     {
      PairAndBasket();
      if(!gActed) ManageHedges();
      if(!gActed) Recovery();
      if(!gActed) SmartDCA();
      if(!gActed) ManageManual();
     }
   gM5New = false;
   Alerts();
   if(gActed) ScanPositions();
   Panel(false);
  }

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
  {
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   gHistDirty = true;
   ulong dl = trans.deal;
   if(dl == 0 || !HistoryDealSelect(dl)) return;
   if(HistoryDealGetString(dl, DEAL_SYMBOL) != _Symbol) return;
   long en = HistoryDealGetInteger(dl, DEAL_ENTRY);
   if(en != DEAL_ENTRY_OUT && en != DEAL_ENTRY_OUT_BY) return;
   ulong pos = (ulong)HistoryDealGetInteger(dl, DEAL_POSITION_ID);
   double parent = GVGet("HP_" + TkS(pos), 0);
   if(parent <= 0) return;
   // a hedge was closed: remember when, and bank its profit for the recovery
   string ptk = TkS((ulong)parent);
   GVSet("HT_" + ptk, (double)HistoryDealGetInteger(dl, DEAL_TIME));
   double pr = HistoryDealGetDouble(dl, DEAL_PROFIT) + HistoryDealGetDouble(dl, DEAL_SWAP) + HistoryDealGetDouble(dl, DEAL_COMMISSION);
   if(pr > 0) GVSet("HB_" + ptk, GVGet("HB_" + ptk, 0) + pr);
   Journal("HEDGE CLOSED", StringFormat("#%s for #%s P/L %+.2f", TkS(pos), ptk, pr));
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(sparam == PFX + "B_BUY") OneClick(1);
   else
      if(sparam == PFX + "B_SELL") OneClick(-1);
      else
         if(sparam == PFX + "B_CALL") CloseGroup(0);
         else
            if(sparam == PFX + "B_CPROF") CloseGroup(1);
            else
               if(sparam == PFX + "B_CLOSS") CloseGroup(2);
               else
                  if(sparam == PFX + "B_CBUY") CloseGroup(3);
                  else
                     if(sparam == PFX + "B_CSELL") CloseGroup(4);
                     else
                        if(sparam == PFX + "B_HEDGE") gHedgeEnabled = !gHedgeEnabled;
                        else
                           if(sparam == PFX + "B_PAUSE") gPaused = !gPaused;
                           else
                              if(sparam == PFX + "B_REPORT")
                                {
                                 UpdateHistory();
                                 string rep = ReportText("today so far");
                                 Print(rep);
                                 if(!MQLInfoInteger(MQL_TESTER) && !SendNotification(rep)) Print("Push failed (set the MetaQuotes ID)");
                                }
                              else return;
   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   Panel(true);
  }
//+------------------------------------------------------------------+
