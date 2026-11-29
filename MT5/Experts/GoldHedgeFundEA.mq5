//+------------------------------------------------------------------+
//|                                          GoldHedgeFundEA.mq5     |
//|  XAUUSD hedge fund style EA  v1.00  (29 Nov 2026)                |
//+------------------------------------------------------------------+
//  KYA KARTA HAI
//  TREND (H4 + H1): H4 EMA 50/200 (saaf na ho to structure), H1 structure close + sustain
//     (2 H1 close swing ke paar = BOS), RSI 14 (H1): 60 ke upar = up, 40 ke neeche = down (50 tak zinda).
//  SIDE-WAYS = koi trade nahi (veto): ADX(H1) < 20, CHOP(H1) > 61.8, range box (12 H1 < 2 ATR),
//     M15 EMA 9/21 whipsaw (20 candle me 3+ cross).
//  FIBONACCI (main): H1 leg (BUY: swing low -> high). Reaction ilaake 0.5 / 0.618 / 0.786 (+0.886).
//     Confluence: M15 / H4 / D ke 0.5 / 0.618 / 0.786 levels paas hon.
//  ENTRY (M15 close + sustain), 4 group voting (10 agent):
//     1 Trend:    H4, H1, RSI 14              -> 3 me se 2
//     2 Jagah:    Fib zone (zaroori) + Fib confluence ya EMA 9/21
//     3 Momentum: RSI 7 divergence, Stoch RSI  -> 1
//     4 Flow:     Volume, Smart money (sweep / FVG) -> 1
//     Trade = Trend + Jagah + (Momentum ya Flow). Veto: side-ways, risk. Checklist mode bhi.
//     Grade: 3 group = A, 4 group = A+, 4 group + saare agent = A++.
//  SIZE: AUTO = balance ka 10% margin (50% entry, baaki DCA) ya FIXED lot (aapka).
//     Grade / volatility / haar ka daur se size (FIXED me option).
//  DCA: Fib 0.618 / 0.786 / 0.886 par (entry se gehre), turant.
//  EXIT: TP1 = Fib 0 par 50% band + breakeven. TP2 = 1.272 par 25% (SL Fib 0 par). Baaki trailing
//     (M15 swing - 0.5 ATR, M15 close + sustain EMA 21 ke paar = band), TP3 = 1.618.
//     SL: H1 close + sustain Fib 1.0 ke paar = sab band. Emergency SL broker par (1.0 se 1 ATR paar).
//     Trend group palta = aadhi band + breakeven.
//  SURAKSHA: Max DD % (din ki equity se) = sab band, us din trade nahi (panel se badlo). PAUSE button.
//  REPORT: mobile alert, journal CSV, agent scorecard.
//+------------------------------------------------------------------+
#property copyright "GoldHedgeFundEA"
#property version   "1.00"

#include <Trade/Trade.mqh>

#define  TITLE   "GOLD HEDGE FUND EA  29 NOV"
#define  CMT     "HFG"
#define  PFX     "HFG_"
#define  FBP     "HFG_FB_"
#define  NAG     10

enum ENUM_LOTSIZE { SIZE_AUTO_MARGIN = 0, SIZE_FIXED_LOT = 1 };
enum ENUM_DECIDE  { DECIDE_GROUPS = 0, DECIDE_CHECKLIST = 1 };

input group "=== Lot / size ==="
input ENUM_LOTSIZE    InpLotMode        = SIZE_AUTO_MARGIN; // AUTO = balance ka % margin, FIXED = aapka lot
input double          InpMarginPct      = 10.0;  // AUTO: ek trade ka kul margin = balance ka itna %
input double          InpEntryShare     = 50.0;  // AUTO: kul size ka itna % entry me, baaki DCA me
input double          InpEntryLot       = 0.10;  // FIXED: entry lot
input double          InpDCALot         = 0.05;  // FIXED: har DCA ka lot
input bool            InpAdjustFixed    = false; // FIXED me bhi grade / volatility / haar ke daur se size badle
input bool            InpGradeSize      = true;  // Grade se size: A 50%, A+ 75%, A++ 100%
input bool            InpVolSize        = true;  // ATR(H1) bahut zyada = size kam
input double          InpVolHigh        = 1.5;   // ATR(H1) apne 20 din ke average ka itna guna = size kam
input bool            InpStreakSize     = true;  // Pichhle trades ka kul result loss me = size aadha
input int             InpStreakTrades   = 10;    // Kitne pichhle trade dekhe (max 20)

input group "=== Faisla ==="
input ENUM_DECIDE     InpDecide         = DECIDE_GROUPS; // 4 group voting ya checklist

input group "=== Trend (H4 + H1) ==="
input int             InpH4EMAFast      = 50;    // H4 EMA fast
input int             InpH4EMASlow      = 200;   // H4 EMA slow
input int             InpSwingBars      = 3;     // H1 swing = dono taraf itni candles
input int             InpSwingLookback  = 200;   // Swing dhoondhne ke liye candles
input int             InpRSIPeriod      = 14;    // RSI period (H1)
input double          InpRSIUp          = 60.0;  // Isse upar = uptrend
input double          InpRSIDown        = 40.0;  // Isse neeche = downtrend
input double          InpRSIMid         = 50.0;  // Trend zinda rehne ki seema

input group "=== Side-ways filter (veto) ==="
input bool            InpUseADX         = true;  // ADX filter
input double          InpADXMin         = 20.0;  // ADX(H1) isse kam = side-ways
input bool            InpUseCHOP        = true;  // Choppiness filter
input double          InpCHOPMax        = 61.8;  // CHOP(H1, 14) isse upar = side-ways
input bool            InpUseRange       = true;  // Range box filter
input int             InpRangeBars      = 12;    // Pichhli itni H1 candles
input double          InpRangeATR       = 2.0;   // High-low isse kam x ATR(H1) = side-ways
input bool            InpUseWhipsaw     = true;  // M15 EMA whipsaw filter
input int             InpWhipBars       = 20;    // Pichhli itni M15 candles
input int             InpWhipCross      = 3;     // Itne EMA 9/21 cross = side-ways

input group "=== Fibonacci ==="
input double          InpZoneTop        = 0.5;   // Reaction ilaaka yahan se shuru (0.5 / 0.618 / 0.786 / 0.886)
input bool            InpDCA886         = true;  // Teesra DCA 0.886 par
input double          InpMinLegATR      = 1.0;   // H1 leg kam se kam itne ATR(H1)
input double          InpMaxLegATR      = 12.0;  // H1 leg zyada se zyada itne ATR(H1)
input double          InpConfTolUSD     = 2.0;   // Doosre TF ka Fib level itne $ paas = confluence
input double          InpTP2Ext         = 1.272; // TP2 extension
input double          InpTP3Ext         = 1.618; // TP3 extension
input double          InpTPBufUSD       = 0.50;  // TP2: raaste ke H4 / D Fib ilaake se itna $ pehle
input double          InpEmergATR       = 1.0;   // Emergency SL = Fib 1.0 se itne ATR(H1) paar
input bool            InpShowFib        = true;  // H1 Fib chart par
input bool            InpShowMTF        = true;  // M15 / H4 / D ke Fib ilaake chart par

input group "=== M15 entry ==="
input int             InpEMAFast        = 9;     // M15 EMA fast
input int             InpEMASlow        = 21;    // M15 EMA slow
input int             InpRSIDivPeriod   = 7;     // Divergence RSI (M15)
input int             InpStochRSIPeriod = 14;    // Stoch RSI: RSI period (M15)
input int             InpStochK         = 3;     // Stoch RSI %K
input int             InpStochD         = 3;     // Stoch RSI %D
input double          InpStochOS        = 20.0;  // Oversold
input double          InpStochOB        = 80.0;  // Overbought
input double          InpVolMult        = 1.5;   // Volume: average ka itna guna
input int             InpVolAvg         = 20;    // Volume average candles

input group "=== DCA / exit ==="
input double          InpDCAMinGapUSD   = 1.0;   // DCA level entry se kam se kam itna $ gehra
input double          InpBELockUSD      = 0.50;  // Breakeven SL = average + itna $
input double          InpMinRoomR       = 0.8;   // TP1 (Fib 0) tak jagah kam se kam SL doori ka itna guna
input bool            InpTrendExit      = true;  // Trend group ulta = aadhi band + breakeven

input group "=== Suraksha ==="
input double          InpMaxDDPct       = 60.0;  // Din ki equity se itna % gire = sab band, us din trade nahi
input double          InpMaxSpreadUSD   = 0.50;  // Max spread ($)
input bool            InpPush           = true;  // Mobile notification (MT5 app)
input long            InpMagic          = 2611290; // Magic

input group "=== Journal / panel ==="
input bool            InpJournal        = true;  // Har deal CSV me (MQL5/Files)
input string          InpJournalFile    = "GoldHedgeFund_Journal.csv";
input int             InpPanelX         = 10;
input int             InpPanelY         = 25;

//==================== GLOBALS ====================
CTrade   trade;
int      hH4F = INVALID_HANDLE, hH4S = INVALID_HANDLE, hRSI = INVALID_HANDLE, hADX = INVALID_HANDLE;
int      hATRH1 = INVALID_HANDLE, hATRM15 = INVALID_HANDLE, hEMAF = INVALID_HANDLE, hEMAS = INVALID_HANDLE;
int      hRSI7 = INVALID_HANDLE, hRSIS = INVALID_HANDLE;
string   gv;
datetime lastM15 = 0, lastH1 = 0;
bool     needInit = true;

struct LegT { bool act; int dir; double L, H; datetime tL, tH; };
LegT     LG;          // H1 main leg (H1 trend ki taraf)
LegT     MTF[4];      // 0 = M15, 1 = H1, 2 = H4, 3 = D (confluence)
bool     legTouched = false;
double   legExt = 0;
datetime legExtT = 0;
string   legWhy = "abhi nahi";

int      h1Trend = 0, rsiState = 0;
string   h1Why = "-";

struct TradeT
  {
   bool     act;
   int      dir, stage, grade, mask;
   double   L, H, entry, emSL, tp1, tp2, tp3, trail, dcaLot;
   bool     dca0, dca1, dca2, trendExit;
   datetime tL, tH, t0;
  };
TradeT   TR;

struct PosT { int n; double lots, pv, profit; };
PosT     P;

int      V[NAG];
string   AGN[NAG] = {"H4", "H1", "RSI", "Fib", "Conf", "EMA", "Div", "Stoch", "Vol", "SMC"};
bool     G[4];
int      lastGroups = 0, confCnt = 0;
double   reactLv = 0;
bool     sideNow = false;
string   sideWhy = "", riskWhy = "", sigTxt = "agle M15 candle ka intezaar";

bool     paused = false, rtAuto = true, rtShowScore = false;
int      rtDecide = 0;
double   rtMaxDD = 60, rtMarginPct = 10, rtLot = 0.1, rtDCALot = 0.05;

datetime dayStart = 0;
double   dayStartEq = 0;
bool     dayStopped = false;

int      scY[NAG], scW[NAG];
double   stRes[20];
int      stN = 0;

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpMarginPct <= 0 || InpEntryShare <= 0 || InpEntryShare > 100 || InpEntryLot <= 0 || InpDCALot <= 0 ||
      InpSwingBars < 1 || InpTP2Ext <= 1.0 || InpTP3Ext <= InpTP2Ext)
     {
      Print("Inputs galat: margin / lot > 0, entry share 1-100, TP3 > TP2 > 1");
      return(INIT_PARAMETERS_INCORRECT);
     }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(50);
   trade.SetTypeFillingBySymbol(_Symbol);
   hH4F    = iMA(_Symbol, PERIOD_H4, InpH4EMAFast, 0, MODE_EMA, PRICE_CLOSE);
   hH4S    = iMA(_Symbol, PERIOD_H4, InpH4EMASlow, 0, MODE_EMA, PRICE_CLOSE);
   hRSI    = iRSI(_Symbol, PERIOD_H1, InpRSIPeriod, PRICE_CLOSE);
   hADX    = iADX(_Symbol, PERIOD_H1, 14);
   hATRH1  = iATR(_Symbol, PERIOD_H1, 14);
   hATRM15 = iATR(_Symbol, PERIOD_M15, 14);
   hEMAF   = iMA(_Symbol, PERIOD_M15, InpEMAFast, 0, MODE_EMA, PRICE_CLOSE);
   hEMAS   = iMA(_Symbol, PERIOD_M15, InpEMASlow, 0, MODE_EMA, PRICE_CLOSE);
   hRSI7   = iRSI(_Symbol, PERIOD_M15, InpRSIDivPeriod, PRICE_CLOSE);
   hRSIS   = iRSI(_Symbol, PERIOD_M15, InpStochRSIPeriod, PRICE_CLOSE);
   if(hH4F == INVALID_HANDLE || hH4S == INVALID_HANDLE || hRSI == INVALID_HANDLE || hADX == INVALID_HANDLE ||
      hATRH1 == INVALID_HANDLE || hATRM15 == INVALID_HANDLE || hEMAF == INVALID_HANDLE || hEMAS == INVALID_HANDLE ||
      hRSI7 == INVALID_HANDLE || hRSIS == INVALID_HANDLE)
     {
      Print("Indicator handle nahi bana");
      return(INIT_FAILED);
     }
   gv = CMT + "_" + _Symbol + "_" + IntegerToString(InpMagic) + "_";
   rtAuto = InpLotMode == SIZE_AUTO_MARGIN; rtDecide = (int)InpDecide;
   rtMaxDD = InpMaxDDPct; rtMarginPct = InpMarginPct; rtLot = InpEntryLot; rtDCALot = InpDCALot;
   ZeroMemory(TR); ZeroMemory(LG); ZeroMemory(P);
   for(int k = 0; k < 4; k++) { ZeroMemory(MTF[k]); G[k] = false; }
   ArrayInitialize(V, 0); ArrayInitialize(scY, 0); ArrayInitialize(scW, 0); ArrayInitialize(stRes, 0);
   LoadState();
   needInit = true;
   lastH1 = iTime(_Symbol, PERIOD_H1, 0);
   lastM15 = iTime(_Symbol, PERIOD_M15, 0);
   CheckNewDay();
   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      Print("WARNING: Hedging account chahiye (har DCA alag position).");
   EventSetTimer(1);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int r)
  {
   EventKillTimer();
   IndicatorRelease(hH4F); IndicatorRelease(hH4S); IndicatorRelease(hRSI); IndicatorRelease(hADX);
   IndicatorRelease(hATRH1); IndicatorRelease(hATRM15); IndicatorRelease(hEMAF); IndicatorRelease(hEMAS);
   IndicatorRelease(hRSI7); IndicatorRelease(hRSIS);
   ObjectsDeleteAll(0, PFX);
   SaveState();
  }

void OnTimer() { CheckNewDay(); Panel(); }

//==================== HELPERS ====================
double Bid()     { return SymbolInfoDouble(_Symbol, SYMBOL_BID); }
double Ask()     { return SymbolInfoDouble(_Symbol, SYMBOL_ASK); }
double Spread()  { return Ask() - Bid(); }
double NP(double p) { return NormalizeDouble(p, _Digits); }
string DS(double p) { return DoubleToString(p, _Digits); }
double VolMin()  { return SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN); }
double VolStep() { double s = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP); return s > 0 ? s : 0.01; }
double StopsMin()
  {
   long lv = MathMax(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL), SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL));
   return (double)lv * _Point + 2 * _Point;
  }
double Buf(int h, int b, int sh)
  {
   double a[];
   if(CopyBuffer(h, b, sh, 1, a) != 1) return EMPTY_VALUE;
   return a[0];
  }
double NormLot(double lot)
  {
   double mn = VolMin(), mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), st = VolStep();
   lot = MathFloor(lot / st + 1e-9) * st;
   return NormalizeDouble(MathMax(mn, MathMin(lot, mx)), 2);
  }
string TName(int t)  { return t == 1 ? "UP" : (t == -1 ? "DOWN" : "SIDE"); }
string Arr(int v)    { return v == 1 ? "UP" : (v == -1 ? "DN" : "--"); }
string GradeName(int g) { return g == 2 ? "A++" : (g == 1 ? "A+" : "A"); }
string SideName(int d) { return d == 1 ? "BUY" : "SELL"; }
bool   Mine() { return PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic; }

void Push(string s)
  {
   Print(s);
   if(InpPush && !MQLInfoInteger(MQL_TESTER) && TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED))
      SendNotification(StringSubstr(CMT + " " + _Symbol + ": " + s, 0, 255));
  }

void ReadPos()
  {
   P.n = 0; P.lots = 0; P.pv = 0; P.profit = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(PositionGetTicket(i) == 0 || !Mine()) continue;
      double v = PositionGetDouble(POSITION_VOLUME);
      P.n++; P.lots += v; P.pv += v * PositionGetDouble(POSITION_PRICE_OPEN);
      P.profit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
  }
double Avg() { return P.lots > 0 ? P.pv / P.lots : 0; }

bool SendOrder(int d, double lot, double sl, double tp, string cmt)
  {
   double px = d == 1 ? Ask() : Bid(), m = 0;
   if(OrderCalcMargin(d == 1 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lot, px, m) && m > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     {
      PrintFormat("Skip %s: margin kam (chahiye %.2f)", cmt, m);
      return false;
     }
   double sm = StopsMin();
   if(sl > 0 && (d == 1 ? Bid() - sl < sm : sl - Ask() < sm)) sl = 0;
   if(tp > 0 && (d == 1 ? tp - Ask() < sm : Bid() - tp < sm)) tp = 0;
   bool ok = d == 1 ? trade.Buy(lot, _Symbol, 0, NP(sl), NP(tp), cmt) : trade.Sell(lot, _Symbol, 0, NP(sl), NP(tp), cmt);
   if(!ok || (trade.ResultRetcode() != TRADE_RETCODE_DONE && trade.ResultRetcode() != TRADE_RETCODE_PLACED))
     {
      PrintFormat("Order fail %s: %d %s", cmt, trade.ResultRetcode(), trade.ResultRetcodeDescription());
      return false;
     }
   return true;
  }

void CloseAllMine(string why)
  {
   Push("CLOSE ALL: " + why);
   for(int pass = 0; pass < 3; pass++)
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t > 0 && Mine()) trade.PositionClose(t);
        }
  }

// Kul lot ka hissa band: purani positions pehle, aakhri wali partial
void CloseFraction(double f, string why)
  {
   double st = VolStep(), mn = VolMin();
   double want = MathFloor(P.lots * f / st + 1e-9) * st;
   if(want < mn) want = mn;
   if(P.lots - want < mn - 1e-9) want = P.lots;
   ulong tk[]; datetime tt[]; double vv[]; int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !Mine()) continue;
      ArrayResize(tk, n + 1); ArrayResize(tt, n + 1); ArrayResize(vv, n + 1);
      tk[n] = t; tt[n] = (datetime)PositionGetInteger(POSITION_TIME); vv[n] = PositionGetDouble(POSITION_VOLUME); n++;
     }
   for(int i = 0; i < n - 1; i++)
      for(int j = i + 1; j < n; j++)
         if(tt[j] < tt[i])
           {
            ulong a = tk[i]; tk[i] = tk[j]; tk[j] = a;
            datetime b = tt[i]; tt[i] = tt[j]; tt[j] = b;
            double c = vv[i]; vv[i] = vv[j]; vv[j] = c;
           }
   double left = want;
   for(int i = 0; i < n && left > 1e-9; i++)
     {
      if(vv[i] <= left + 1e-9) { trade.PositionClose(tk[i]); left -= vv[i]; continue; }
      double part = MathFloor(left / st + 1e-9) * st;
      if(part >= mn && vv[i] - part >= mn - 1e-9) trade.PositionClosePartial(tk[i], NormalizeDouble(part, 2));
      else trade.PositionClose(tk[i]);
      left = 0;
     }
   Push(StringFormat("%s: %.2f lot band (kul %.2f me se)", why, want, P.lots));
  }

//==================== STATE ====================
void SaveState()
  {
   if(MQLInfoInteger(MQL_TESTER)) return;
   GlobalVariableSet(gv + "act", TR.act ? 1 : 0);  GlobalVariableSet(gv + "dir", TR.dir);
   GlobalVariableSet(gv + "stg", TR.stage);        GlobalVariableSet(gv + "grd", TR.grade);
   GlobalVariableSet(gv + "msk", TR.mask);         GlobalVariableSet(gv + "L", TR.L);
   GlobalVariableSet(gv + "H", TR.H);              GlobalVariableSet(gv + "ent", TR.entry);
   GlobalVariableSet(gv + "em", TR.emSL);          GlobalVariableSet(gv + "tp1", TR.tp1);
   GlobalVariableSet(gv + "tp2", TR.tp2);          GlobalVariableSet(gv + "tp3", TR.tp3);
   GlobalVariableSet(gv + "trl", TR.trail);        GlobalVariableSet(gv + "dl", TR.dcaLot);
   GlobalVariableSet(gv + "d0", TR.dca0 ? 1 : 0);  GlobalVariableSet(gv + "d1", TR.dca1 ? 1 : 0);
   GlobalVariableSet(gv + "d2", TR.dca2 ? 1 : 0);  GlobalVariableSet(gv + "tx", TR.trendExit ? 1 : 0);
   GlobalVariableSet(gv + "tL", (double)(long)TR.tL); GlobalVariableSet(gv + "tH", (double)(long)TR.tH);
   GlobalVariableSet(gv + "t0", (double)(long)TR.t0);
   GlobalVariableSet(gv + "dS", (double)(long)dayStart); GlobalVariableSet(gv + "dEq", dayStartEq);
   GlobalVariableSet(gv + "dSt", dayStopped ? 1 : 0);    GlobalVariableSet(gv + "pz", paused ? 1 : 0);
   for(int i = 0; i < NAG; i++) { GlobalVariableSet(gv + "y" + IntegerToString(i), scY[i]); GlobalVariableSet(gv + "w" + IntegerToString(i), scW[i]); }
   GlobalVariableSet(gv + "stN", stN);
   for(int i = 0; i < stN; i++) GlobalVariableSet(gv + "s" + IntegerToString(i), stRes[i]);
  }

double GV(string k, double def) { return GlobalVariableCheck(gv + k) ? GlobalVariableGet(gv + k) : def; }

void LoadState()
  {
   if(MQLInfoInteger(MQL_TESTER)) return;
   for(int i = 0; i < NAG; i++) { scY[i] = (int)GV("y" + IntegerToString(i), 0); scW[i] = (int)GV("w" + IntegerToString(i), 0); }
   stN = (int)MathMin(20, GV("stN", 0));
   for(int i = 0; i < stN; i++) stRes[i] = GV("s" + IntegerToString(i), 0);
   dayStart = (datetime)(long)GV("dS", 0); dayStartEq = GV("dEq", 0);
   dayStopped = GV("dSt", 0) > 0.5;       paused = GV("pz", 0) > 0.5;
   if(GV("act", 0) < 0.5) return;
   TR.act = true;             TR.dir = (int)GV("dir", 0);      TR.stage = (int)GV("stg", 0);
   TR.grade = (int)GV("grd", 0); TR.mask = (int)GV("msk", 0);
   TR.L = GV("L", 0);         TR.H = GV("H", 0);               TR.entry = GV("ent", 0);
   TR.emSL = GV("em", 0);     TR.tp1 = GV("tp1", 0);           TR.tp2 = GV("tp2", 0);
   TR.tp3 = GV("tp3", 0);     TR.trail = GV("trl", 0);         TR.dcaLot = GV("dl", 0);
   TR.dca0 = GV("d0", 0) > 0.5; TR.dca1 = GV("d1", 0) > 0.5;   TR.dca2 = GV("d2", 0) > 0.5;
   TR.trendExit = GV("tx", 0) > 0.5;
   TR.tL = (datetime)(long)GV("tL", 0); TR.tH = (datetime)(long)GV("tH", 0); TR.t0 = (datetime)(long)GV("t0", 0);
   if(TR.dir == 0 || TR.H <= TR.L) ZeroMemory(TR);
  }

//==================== DIN / MAX DD ====================
datetime DayStartOf(datetime t) { return t - (t % 86400); }

void CheckNewDay()
  {
   datetime d0 = DayStartOf(TimeCurrent());
   if(d0 == dayStart) return;
   dayStart = d0;
   dayStartEq = AccountInfoDouble(ACCOUNT_EQUITY);
   dayStopped = false;
   SaveState();
  }

bool CheckMaxDD()
  {
   if(dayStopped || dayStartEq <= 0 || rtMaxDD <= 0) return false;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq > dayStartEq * (1.0 - rtMaxDD / 100.0)) return false;
   dayStopped = true;
   CloseAllMine(StringFormat("MAX DD %.0f%%: equity %.2f (din shuru %.2f). Aaj naya trade nahi.", rtMaxDD, eq, dayStartEq));
   SaveState();
   return true;
  }

//==================== STRUCTURE ====================
bool IsSwingHigh(ENUM_TIMEFRAMES tf, int s, int n)
  {
   double h = iHigh(_Symbol, tf, s);
   if(h <= 0) return false;
   for(int k = 1; k <= n; k++)
      if(iHigh(_Symbol, tf, s + k) >= h || iHigh(_Symbol, tf, s - k) > h) return false;
   return true;
  }
bool IsSwingLow(ENUM_TIMEFRAMES tf, int s, int n)
  {
   double l = iLow(_Symbol, tf, s);
   if(l <= 0) return false;
   for(int k = 1; k <= n; k++)
      if(iLow(_Symbol, tf, s + k) <= l || iLow(_Symbol, tf, s - k) < l) return false;
   return true;
  }
int MaxShift(ENUM_TIMEFRAMES tf, int n) { return (int)MathMin(InpSwingLookback, iBars(_Symbol, tf) - n - 2); }

bool Swings(ENUM_TIMEFRAMES tf, int n, double &sh1, double &sh2, double &sl1, double &sl2)
  {
   int nH = 0, nL = 0, mx = MaxShift(tf, n);
   sh1 = 0; sh2 = 0; sl1 = 0; sl2 = 0;
   for(int s = n + 1; s < mx && (nH < 2 || nL < 2); s++)
     {
      if(nH < 2 && IsSwingHigh(tf, s, n)) { if(nH == 0) sh1 = iHigh(_Symbol, tf, s); else sh2 = iHigh(_Symbol, tf, s); nH++; }
      if(nL < 2 && IsSwingLow(tf, s, n))  { if(nL == 0) sl1 = iLow(_Symbol, tf, s);  else sl2 = iLow(_Symbol, tf, s);  nL++; }
     }
   return nH == 2 && nL == 2;
  }

int StructDir(ENUM_TIMEFRAMES tf, int n)
  {
   double sh1, sh2, sl1, sl2;
   if(!Swings(tf, n, sh1, sh2, sl1, sl2)) return 0;
   if(sh1 > sh2 && sl1 > sl2) return 1;
   if(sh1 < sh2 && sl1 < sl2) return -1;
   return 0;
  }

// Leg: sabse naya swing (BUY me high) ya uske baad ka extreme = end, usse pehle ka ulta swing = shuruaat
bool LegFor(ENUM_TIMEFRAMES tf, int d, int n, LegT &lg)
  {
   lg.act = false;
   int mx = MaxShift(tf, n), bs = -1;
   for(int s = n + 1; s < mx; s++)
      if(d == 1 ? IsSwingHigh(tf, s, n) : IsSwingLow(tf, s, n)) { bs = s; break; }
   if(bs < 0) return false;
   int ie = d == 1 ? iHighest(_Symbol, tf, MODE_HIGH, bs, 1) : iLowest(_Symbol, tf, MODE_LOW, bs, 1);
   if(ie < 1) return false;
   int bo = -1;
   for(int s = ie + 1; s < mx; s++)
      if(d == 1 ? IsSwingLow(tf, s, n) : IsSwingHigh(tf, s, n)) { bo = s; break; }
   if(bo < 0) return false;
   int io = d == 1 ? iLowest(_Symbol, tf, MODE_LOW, bo - ie + 1, ie) : iHighest(_Symbol, tf, MODE_HIGH, bo - ie + 1, ie);
   if(io < 0) return false;
   lg.dir = d;
   if(d == 1)
     {
      lg.L = iLow(_Symbol, tf, io);  lg.H = iHigh(_Symbol, tf, ie);
      lg.tL = iTime(_Symbol, tf, io); lg.tH = iTime(_Symbol, tf, ie);
     }
   else
     {
      lg.L = iLow(_Symbol, tf, ie);  lg.H = iHigh(_Symbol, tf, io);
      lg.tL = iTime(_Symbol, tf, ie); lg.tH = iTime(_Symbol, tf, io);
     }
   lg.act = lg.H > lg.L;
   return lg.act;
  }

double FibOf(int d, double L, double H, double f) { double R = H - L; return d == 1 ? H - f * R : L + f * R; }
double Fib(double f)  { return FibOf(LG.dir, LG.L, LG.H, f); }
double FibT(double f) { return FibOf(TR.dir, TR.L, TR.H, f); }

//==================== TREND (H4 + H1) ====================
int AgH4()
  {
   double f = Buf(hH4F, 0, 1), s = Buf(hH4S, 0, 1), c = iClose(_Symbol, PERIOD_H4, 1);
   if(f == EMPTY_VALUE || s == EMPTY_VALUE || c <= 0) return 0;
   if(f > s && c > f) return 1;
   if(f < s && c < f) return -1;
   return StructDir(PERIOD_H4, 2);
  }

void StepRSI(double r)
  {
   if(r >= InpRSIUp) rsiState = 1;
   else if(r <= InpRSIDown) rsiState = -1;
   else if(rsiState == 1 && r < InpRSIMid) rsiState = 0;
   else if(rsiState == -1 && r > InpRSIMid) rsiState = 0;
  }

// H1 trend sirf candle close par: 2 H1 close swing ke paar = BOS (close + sustain)
void UpdateH1Trend(bool &bos)
  {
   bos = false;
   double sh1, sh2, sl1, sl2;
   if(!Swings(PERIOD_H1, InpSwingBars, sh1, sh2, sl1, sl2)) return;
   double c1 = iClose(_Symbol, PERIOD_H1, 1), c2 = iClose(_Symbol, PERIOD_H1, 2), c3 = iClose(_Symbol, PERIOD_H1, 3);
   if(c1 > sh1 && c2 > sh1)      { h1Trend = 1;  h1Why = "BOS upar"; bos = c3 <= sh1; }
   else if(c1 < sl1 && c2 < sl1) { h1Trend = -1; h1Why = "BOS neeche"; bos = c3 >= sl1; }
   else if(h1Trend == 0)
     {
      if(sh1 > sh2 && sl1 > sl2)      { h1Trend = 1;  h1Why = "HH + HL"; }
      else if(sh1 < sh2 && sl1 < sl2) { h1Trend = -1; h1Why = "LH + LL"; }
     }
  }

bool SetMainLeg(int d, double L, double H, datetime tL, datetime tH, string why)
  {
   double atr = Buf(hATRH1, 0, 1), R = H - L;
   if(R <= 0 || atr == EMPTY_VALUE || atr <= 0) return false;
   if(R < InpMinLegATR * atr || R > InpMaxLegATR * atr)
     {
      legWhy = StringFormat("leg $%.2f (ATR $%.2f) range ke bahar", R, atr);
      return false;
     }
   LG.act = true; LG.dir = d; LG.L = L; LG.H = H; LG.tL = tL; LG.tH = tH;
   legTouched = false; legExt = 0; legExtT = 0; legWhy = why;
   PrintFormat("FIB LEG %s (%s): L %s  H %s | 0.5 %s  0.618 %s  0.786 %s", SideName(d), why, DS(L), DS(H), DS(Fib(0.5)), DS(Fib(0.618)), DS(Fib(0.786)));
   return true;
  }

void BuildMainLeg(int d, string why)
  {
   LegT lg;
   ZeroMemory(lg);
   if(LegFor(PERIOD_H1, d, InpSwingBars, lg)) SetMainLeg(d, lg.L, lg.H, lg.tL, lg.tH, why);
   else { LG.act = false; LG.dir = d; legWhy = "H1 leg nahi mila"; }
  }

// H1 close par leg aage: touch se pehle naya high = leg lamba, touch ke baad naya high = naya leg
void UpdateLeg()
  {
   if(!LG.act) return;
   int d = LG.dir;
   double h1 = iHigh(_Symbol, PERIOD_H1, 1), l1 = iLow(_Symbol, PERIOD_H1, 1);
   double c1 = iClose(_Symbol, PERIOD_H1, 1), c2 = iClose(_Symbol, PERIOD_H1, 2);
   datetime t1 = iTime(_Symbol, PERIOD_H1, 1);
   if(d == 1 ? (c1 < LG.L && c2 < LG.L) : (c1 > LG.H && c2 > LG.H))
     {
      LG.act = false; legWhy = "H1 close + sustain 1.0 ke paar";
      Print("FIB LEG khatam: H1 close + sustain 1.0 ke paar");
      return;
     }
   if(legTouched)
     {
      if(legExt == 0 || (d == 1 ? l1 < legExt : h1 > legExt)) { legExt = d == 1 ? l1 : h1; legExtT = t1; }
      if(d == 1 && h1 > LG.H)  { SetMainLeg(1, legExt, h1, legExtT, t1, "naya high"); return; }
      if(d == -1 && l1 < LG.L) { SetMainLeg(-1, l1, legExt, t1, legExtT, "naya low"); return; }
     }
   else
     {
      if(d == 1 && h1 > LG.H)  { LG.H = h1; LG.tH = t1; }
      if(d == -1 && l1 < LG.L) { LG.L = l1; LG.tL = t1; }
     }
  }

void UpdateMTF(bool all)
  {
   int d = TR.act ? TR.dir : h1Trend;
   if(d == 0) { for(int k = 0; k < 4; k++) MTF[k].act = false; return; }
   LegFor(PERIOD_M15, d, 3, MTF[0]);
   MTF[1].act = TR.act ? true : LG.act; MTF[1].dir = d;
   MTF[1].L = TR.act ? TR.L : LG.L;     MTF[1].H = TR.act ? TR.H : LG.H;
   if(all)
     {
      LegFor(PERIOD_H4, d, 2, MTF[2]);
      LegFor(PERIOD_D1, d, 2, MTF[3]);
     }
  }

//==================== AGENTS ====================
// 4: Fib zone - trigger candle (M15 bar 2) ka extreme 0.5 se gehra (1.0 ke andar), close level ke upar,
//    agli candle (bar 1) bhi level ke upar = close + sustain
int AgFibZone(int d, double &react)
  {
   react = 0;
   if(!LG.act || LG.dir != d) return 0;
   double lv[4] = {0.5, 0.618, 0.786, 0.886};
   double l2 = iLow(_Symbol, PERIOD_M15, 2), h2 = iHigh(_Symbol, PERIOD_M15, 2);
   double o2 = iOpen(_Symbol, PERIOD_M15, 2), c2 = iClose(_Symbol, PERIOD_M15, 2), c1 = iClose(_Symbol, PERIOD_M15, 1);
   double ext = d == 1 ? l2 : h2, f1 = Fib(1.0), top = Fib(InpZoneTop);
   if(d == 1 ? (ext > top || ext <= f1) : (ext < top || ext >= f1)) return 0;
   for(int i = 0; i < 4; i++)
     {
      if(lv[i] < InpZoneTop - 1e-6) continue;
      double p = Fib(lv[i]);
      if(d == 1 ? ext <= p : ext >= p) react = p;
     }
   if(react == 0) return 0;
   bool trig = d == 1 ? (c2 > o2 && c2 > react) : (c2 < o2 && c2 < react);
   bool sus  = d == 1 ? c1 > react : c1 < react;
   return trig && sus ? d : 0;
  }

// 5: Fib confluence - M15 / H4 / D ke 0.5 / 0.618 / 0.786 reaction level ke paas
int AgConf(int d)
  {
   confCnt = 0;
   double ref = reactLv > 0 ? reactLv : iClose(_Symbol, PERIOD_M15, 1);
   double lv[3] = {0.5, 0.618, 0.786};
   int tfs[3] = {0, 2, 3};
   for(int t = 0; t < 3; t++)
     {
      int k = tfs[t];
      if(!MTF[k].act) continue;
      for(int i = 0; i < 3; i++)
         if(MathAbs(FibOf(MTF[k].dir, MTF[k].L, MTF[k].H, lv[i]) - ref) <= InpConfTolUSD) { confCnt++; break; }
     }
   return confCnt >= 1 ? d : 0;
  }

// 6: M15 EMA 9/21 - momentum + value zone (pichhli 3 candles me EMA 9 chhua)
int AgEMA()
  {
   double f1 = Buf(hEMAF, 0, 1), s1 = Buf(hEMAS, 0, 1), c1 = iClose(_Symbol, PERIOD_M15, 1);
   if(f1 == EMPTY_VALUE || s1 == EMPTY_VALUE) return 0;
   bool tB = false, tS = false;
   for(int k = 1; k <= 3; k++)
     {
      double fk = Buf(hEMAF, 0, k);
      if(fk == EMPTY_VALUE) continue;
      if(iLow(_Symbol, PERIOD_M15, k) <= fk)  tB = true;
      if(iHigh(_Symbol, PERIOD_M15, k) >= fk) tS = true;
     }
   if(f1 > s1 && c1 > s1 && tB) return 1;
   if(f1 < s1 && c1 < s1 && tS) return -1;
   return 0;
  }

// 7: RSI 7 divergence (M15): hidden ya regular, naya swing pichhli 12 candles me
int AgDiv(int d)
  {
   int b1 = -1, b2 = -1;
   for(int s = 3; s < 60 && b2 < 0; s++)
      if(d == 1 ? IsSwingLow(PERIOD_M15, s, 2) : IsSwingHigh(PERIOD_M15, s, 2)) { if(b1 < 0) b1 = s; else b2 = s; }
   if(b1 < 0 || b2 < 0 || b1 > 12) return 0;
   double p1 = d == 1 ? iLow(_Symbol, PERIOD_M15, b1) : iHigh(_Symbol, PERIOD_M15, b1);
   double p2 = d == 1 ? iLow(_Symbol, PERIOD_M15, b2) : iHigh(_Symbol, PERIOD_M15, b2);
   double r1 = Buf(hRSI7, 0, b1), r2 = Buf(hRSI7, 0, b2);
   if(r1 == EMPTY_VALUE || r2 == EMPTY_VALUE) return 0;
   if(d == 1) return ((p1 > p2 && r1 < r2) || (p1 < p2 && r1 > r2)) ? 1 : 0;
   return ((p1 < p2 && r1 > r2) || (p1 > p2 && r1 < r2)) ? -1 : 0;
  }

// 8: Stoch RSI (M15): BUY = 20 ke neeche se %K, %D ke upar cross (pichhli 3 candles me)
int AgStoch(int d)
  {
   int Pp = InpStochRSIPeriod, K = InpStochK, D = InpStochD, need = Pp + K + D + 6;
   double r[]; ArraySetAsSeries(r, true);
   if(CopyBuffer(hRSIS, 0, 1, need, r) < need) return 0;
   int nRaw = need - Pp + 1;
   double raw[]; ArrayResize(raw, nRaw);
   for(int i = 0; i < nRaw; i++)
     {
      double mx = r[i], mn = r[i];
      for(int j = i; j < i + Pp; j++) { mx = MathMax(mx, r[j]); mn = MathMin(mn, r[j]); }
      raw[i] = mx > mn ? (r[i] - mn) / (mx - mn) * 100.0 : 50.0;
     }
   int nK = nRaw - K + 1;
   double kk[]; ArrayResize(kk, nK);
   for(int i = 0; i < nK; i++) { double s = 0; for(int j = i; j < i + K; j++) s += raw[j]; kk[i] = s / K; }
   int nD = nK - D + 1;
   if(nD < 5) return 0;
   double dd[]; ArrayResize(dd, nD);
   for(int i = 0; i < nD; i++) { double s = 0; for(int j = i; j < i + D; j++) s += kk[j]; dd[i] = s / D; }
   for(int i = 0; i < 3; i++)
     {
      if(d == 1 && kk[i] > dd[i] && kk[i + 1] <= dd[i + 1] && (kk[i + 1] < InpStochOS || dd[i + 1] < InpStochOS)) return 1;
      if(d == -1 && kk[i] < dd[i] && kk[i + 1] >= dd[i + 1] && (kk[i + 1] > InpStochOB || dd[i + 1] > InpStochOB)) return -1;
     }
   return 0;
  }

// 9: Volume - trigger candle (bar 2) ka volume average ka 1.5 guna, candle trade ki taraf
int AgVol(int d)
  {
   double s = 0; int n = 0;
   for(int k = 3; k < 3 + InpVolAvg; k++) { s += (double)iVolume(_Symbol, PERIOD_M15, k); n++; }
   if(n == 0 || s <= 0) return 0;
   double avg = s / n, v2 = (double)iVolume(_Symbol, PERIOD_M15, 2);
   bool dirOK = d == 1 ? iClose(_Symbol, PERIOD_M15, 2) > iOpen(_Symbol, PERIOD_M15, 2) : iClose(_Symbol, PERIOD_M15, 2) < iOpen(_Symbol, PERIOD_M15, 2);
   return (v2 >= InpVolMult * avg && dirOK) ? d : 0;
  }

// 10: Smart money - trigger candle ne M15 swing / pichhle din ka low-high sweep kiya, ya FVG me tap karke palta
int AgSMC(int d)
  {
   double l2 = iLow(_Symbol, PERIOD_M15, 2), h2 = iHigh(_Symbol, PERIOD_M15, 2), c2 = iClose(_Symbol, PERIOD_M15, 2);
   for(int s = 3; s < 60; s++)
     {
      if(d == 1 && IsSwingLow(PERIOD_M15, s, 2))
        {
         double p = iLow(_Symbol, PERIOD_M15, s);
         int il = s > 3 ? iLowest(_Symbol, PERIOD_M15, MODE_LOW, s - 3, 3) : -1;
         bool fresh = il < 0 || iLow(_Symbol, PERIOD_M15, il) > p;
         if(fresh && l2 < p && c2 > p) return 1;
        }
      if(d == -1 && IsSwingHigh(PERIOD_M15, s, 2))
        {
         double p = iHigh(_Symbol, PERIOD_M15, s);
         int ih = s > 3 ? iHighest(_Symbol, PERIOD_M15, MODE_HIGH, s - 3, 3) : -1;
         bool fresh = ih < 0 || iHigh(_Symbol, PERIOD_M15, ih) < p;
         if(fresh && h2 > p && c2 < p) return -1;
        }
     }
   if(d == 1)  { double p = iLow(_Symbol, PERIOD_D1, 1);  if(p > 0 && l2 < p && c2 > p) return 1; }
   if(d == -1) { double p = iHigh(_Symbol, PERIOD_D1, 1); if(p > 0 && h2 > p && c2 < p) return -1; }
   for(int i = 3; i < 30; i++)
     {
      double hiA = iHigh(_Symbol, PERIOD_M15, i + 2), loA = iLow(_Symbol, PERIOD_M15, i + 2);
      double loC = iLow(_Symbol, PERIOD_M15, i), hiC = iHigh(_Symbol, PERIOD_M15, i);
      if(d == 1 && loC > hiA && l2 <= loC && l2 >= hiA && c2 > hiA) return 1;     // bullish FVG me tap
      if(d == -1 && hiC < loA && h2 >= hiC && h2 <= loA && c2 < loA) return -1;   // bearish FVG me tap
     }
   return 0;
  }

//==================== SIDE-WAYS (veto) ====================
double Chop(int n)
  {
   double sumTR = 0, hh = 0, ll = 0;
   for(int i = 1; i <= n; i++)
     {
      double h = iHigh(_Symbol, PERIOD_H1, i), l = iLow(_Symbol, PERIOD_H1, i), pc = iClose(_Symbol, PERIOD_H1, i + 1);
      sumTR += MathMax(h, pc) - MathMin(l, pc);
      hh = i == 1 ? h : MathMax(hh, h);
      ll = i == 1 ? l : MathMin(ll, l);
     }
   if(hh <= ll || sumTR <= 0) return 50;
   return 100.0 * MathLog10(sumTR / (hh - ll)) / MathLog10((double)n);
  }

int EMACrosses(int bars)
  {
   double f[], s[]; ArraySetAsSeries(f, true); ArraySetAsSeries(s, true);
   if(CopyBuffer(hEMAF, 0, 1, bars + 1, f) < bars + 1 || CopyBuffer(hEMAS, 0, 1, bars + 1, s) < bars + 1) return 0;
   int x = 0;
   for(int i = 0; i < bars; i++) if((f[i] - s[i]) * (f[i + 1] - s[i + 1]) < 0) x++;
   return x;
  }

bool Sideways(string &why)
  {
   why = "";
   if(InpUseADX)
     {
      double a = Buf(hADX, 0, 1);
      if(a != EMPTY_VALUE && a < InpADXMin) { why = StringFormat("ADX %.0f", a); return true; }
     }
   if(InpUseCHOP)
     {
      double ch = Chop(14);
      if(ch > InpCHOPMax) { why = StringFormat("CHOP %.0f", ch); return true; }
     }
   if(InpUseRange && InpRangeBars > 1)
     {
      int ih = iHighest(_Symbol, PERIOD_H1, MODE_HIGH, InpRangeBars, 1), il = iLowest(_Symbol, PERIOD_H1, MODE_LOW, InpRangeBars, 1);
      double atr = Buf(hATRH1, 0, 1);
      if(ih >= 0 && il >= 0 && atr != EMPTY_VALUE && atr > 0)
        {
         double rg = iHigh(_Symbol, PERIOD_H1, ih) - iLow(_Symbol, PERIOD_H1, il);
         if(rg < InpRangeATR * atr) { why = StringFormat("range box $%.2f", rg); return true; }
        }
     }
   if(InpUseWhipsaw)
     {
      int x = EMACrosses(InpWhipBars);
      if(x >= InpWhipCross) { why = StringFormat("EMA whipsaw %d cross", x); return true; }
     }
   return false;
  }

//==================== FAISLA ====================
void ComputeVotes()
  {
   int d = h1Trend;
   V[0] = AgH4(); V[1] = h1Trend; V[2] = rsiState;
   reactLv = 0; confCnt = 0;
   V[3] = d != 0 ? AgFibZone(d, reactLv) : 0;
   V[4] = d != 0 ? AgConf(d) : 0;
   V[5] = AgEMA();
   V[6] = d != 0 ? AgDiv(d) : 0;
   V[7] = d != 0 ? AgStoch(d) : 0;
   V[8] = d != 0 ? AgVol(d) : 0;
   V[9] = d != 0 ? AgSMC(d) : 0;
   sideNow = Sideways(sideWhy);
  }

bool Decide(int d, int &grade, int &mask)
  {
   int y[NAG]; mask = 0; int all = 0;
   for(int i = 0; i < NAG; i++) { y[i] = V[i] == d ? 1 : 0; if(y[i] == 1) { mask |= (1 << i); all++; } }
   G[0] = y[0] + y[1] + y[2] >= 2;
   G[1] = y[3] == 1 && y[4] + y[5] >= 1;
   G[2] = y[6] + y[7] >= 1;
   G[3] = y[8] + y[9] >= 1;
   lastGroups = (G[0] ? 1 : 0) + (G[1] ? 1 : 0) + (G[2] ? 1 : 0) + (G[3] ? 1 : 0);
   bool ok;
   if(rtDecide == DECIDE_CHECKLIST)
      ok = y[0] == 1 && y[1] == 1 && y[2] == 1 && y[3] == 1 && y[5] == 1 && y[4] + y[6] + y[7] + y[8] + y[9] >= 2;
   else
      ok = G[0] && G[1] && (G[2] || G[3]);
   grade = lastGroups == 4 ? (all == NAG ? 2 : 1) : 0;
   return ok;
  }

string MaskText(int mask)
  {
   string s = "";
   for(int i = 0; i < NAG; i++) if(((mask >> i) & 1) == 1) s += AGN[i] + " ";
   return s;
  }

//==================== SIZE ====================
double VolRatio()
  {
   double a[]; ArraySetAsSeries(a, true);
   int n = CopyBuffer(hATRH1, 0, 1, 480, a);
   if(n < 50) return 1.0;
   double s = 0;
   for(int i = 0; i < n; i++) s += a[i];
   double avg = s / n;
   return avg > 0 ? a[0] / avg : 1.0;
  }

double StreakSum()
  {
   double s = 0;
   int n = (int)MathMin(stN, MathMin(20, InpStreakTrades));
   for(int i = 0; i < n; i++) s += stRes[i];
   return s;
  }

void AddStreak(double pl)
  {
   for(int i = 19; i > 0; i--) stRes[i] = stRes[i - 1];
   stRes[0] = pl;
   if(stN < 20) stN++;
  }

double SizeMult(int grade, string &why)
  {
   why = "";
   if(!rtAuto && !InpAdjustFixed) return 1.0;
   double k = 1.0;
   if(InpGradeSize) { double g = grade == 2 ? 1.0 : (grade == 1 ? 0.75 : 0.5); k *= g; why += StringFormat("grade x%.2f ", g); }
   if(InpVolSize)
     {
      double r = VolRatio();
      if(r > InpVolHigh) { double v = MathMax(0.33, 1.0 / r); k *= v; why += StringFormat("ATR tez x%.2f ", v); }
     }
   if(InpStreakSize && stN >= 3 && StreakSum() < 0) { k *= 0.5; why += "haar ka daur x0.5 "; }
   return k;
  }

void PlanLots(int d, int grade, double &entryLot, double &dcaLot, string &why)
  {
   double k = SizeMult(grade, why);
   if(!rtAuto)
     {
      entryLot = NormLot(rtLot * k);
      dcaLot = NormLot(rtDCALot * k);
      return;
     }
   double px = d == 1 ? Ask() : Bid(), m = 0;
   if(!OrderCalcMargin(d == 1 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, 1.0, px, m) || m <= 0)
     {
      entryLot = NormLot(VolMin()); dcaLot = NormLot(VolMin());
      return;
     }
   double total = AccountInfoDouble(ACCOUNT_BALANCE) * rtMarginPct / 100.0 / m * k;
   int nd = InpDCA886 ? 3 : 2;
   entryLot = NormLot(total * InpEntryShare / 100.0);
   dcaLot = NormLot(total * (100.0 - InpEntryShare) / 100.0 / nd);
  }

//==================== ENTRY ====================
// TP2 ke raaste me H4 / D ka Fib ilaaka ho to usse thoda pehle (TP1 ke baad hi)
double AdjustTP2(int d, double tp1, double tp2)
  {
   double best = tp2;
   double lv[3] = {0.5, 0.618, 0.786};
   for(int k = 2; k <= 3; k++)
     {
      if(!MTF[k].act) continue;
      for(int i = 0; i < 3; i++)
        {
         double p = FibOf(MTF[k].dir, MTF[k].L, MTF[k].H, lv[i]);
         double t = p - d * InpTPBufUSD;
         if(d == 1 && p > tp1 && p < best && t > tp1 + InpTPBufUSD) best = t;
         if(d == -1 && p < tp1 && p > best && t < tp1 - InpTPBufUSD) best = t;
        }
     }
   return best;
  }

bool OpenTrade(int d, int grade, int mask)
  {
   double px = d == 1 ? Ask() : Bid();
   double atr = Buf(hATRH1, 0, 1);
   if(atr == EMPTY_VALUE) atr = 0;
   double f1 = Fib(1.0), em = f1 - d * InpEmergATR * atr;
   double tp1 = Fib(0.0), tp2 = Fib(1.0 - InpTP2Ext), tp3 = Fib(1.0 - InpTP3Ext);
   tp2 = AdjustTP2(d, tp1, tp2);
   double el = 0, dl = 0; string swhy = "";
   PlanLots(d, grade, el, dl, swhy);
   if(!SendOrder(d, el, em, tp3, StringFormat("%s E %s", CMT, GradeName(grade)))) return false;
   ZeroMemory(TR);
   TR.act = true; TR.dir = d; TR.stage = 0; TR.grade = grade; TR.mask = mask;
   TR.L = LG.L; TR.H = LG.H; TR.tL = LG.tL; TR.tH = LG.tH;
   TR.entry = px; TR.emSL = em; TR.tp1 = tp1; TR.tp2 = tp2; TR.tp3 = tp3; TR.dcaLot = dl; TR.t0 = TimeCurrent();
   double lv[3] = {0.618, 0.786, 0.886};
   for(int i = 0; i < 3; i++)
     {
      double p = FibT(lv[i]);
      bool deep = d == 1 ? p < px - InpDCAMinGapUSD : p > px + InpDCAMinGapUSD;
      bool used = !deep || (i == 2 && !InpDCA886);
      if(i == 0) TR.dca0 = used; else if(i == 1) TR.dca1 = used; else TR.dca2 = used;
     }
   SaveState();
   sigTxt = StringFormat("%s ENTRY %s %.2f lot", SideName(d), GradeName(grade), el);
   Push(StringFormat("ENTRY %s %s %.2f lot @ %s | SL 1.0 %s (emergency %s) | TP1 %s TP2 %s TP3 %s | %d/4 group | %s%s",
                     SideName(d), GradeName(grade), el, DS(px), DS(f1), DS(em), DS(tp1), DS(tp2), DS(tp3), lastGroups,
                     MaskText(mask), swhy != "" ? "| size: " + swhy : ""));
   return true;
  }

bool RiskOK(int d, string &why)
  {
   why = "";
   if(paused)     { why = "PAUSE"; return false; }
   if(dayStopped) { why = "Max DD: aaj band"; return false; }
   if(Spread() > InpMaxSpreadUSD) { why = StringFormat("spread %s", DS(Spread())); return false; }
   if(!LG.act || LG.dir != d) { why = "Fib leg nahi"; return false; }
   double px = d == 1 ? Ask() : Bid(), f1 = Fib(1.0), tp1 = Fib(0.0);
   double slD = d * (px - f1), tpD = d * (tp1 - px);
   if(slD <= 0 || tpD <= 0) { why = "price leg ke bahar"; return false; }
   if(tpD < InpMinRoomR * slD) { why = StringFormat("TP1 tak jagah kam (%.2fR)", tpD / slD); return false; }
   return true;
  }

// Har naye M15 candle par: votes, faisla, entry
void Evaluate()
  {
   ComputeVotes();
   int d = h1Trend, grade = 0, mask = 0;
   if(d == 0)
     {
      for(int k = 0; k < 4; k++) G[k] = false;
      lastGroups = 0; riskWhy = "";
      if(!TR.act) sigTxt = "H1 trend nahi (side-ways): trade nahi";
      return;
     }
   bool ok = Decide(d, grade, mask);
   RiskOK(d, riskWhy);
   if(TR.act) return;
   if(sideNow) { sigTxt = "SIDE-WAYS (" + sideWhy + "): trade nahi"; return; }
   if(!ok)     { sigTxt = StringFormat("%s: %d/4 group, entry nahi", SideName(d), lastGroups); return; }
   if(riskWhy != "") { sigTxt = StringFormat("%s signal %s, ruka: %s", SideName(d), GradeName(grade), riskWhy); return; }
   OpenTrade(d, grade, mask);
  }

//==================== TRADE MANAGEMENT ====================
void ApplyStops()
  {
   int d = TR.dir;
   double want = TR.emSL;
   if(TR.stage >= 1 || TR.trendExit)
     {
      double be = NP(Avg() + d * InpBELockUSD);
      want = want == 0 ? be : (d == 1 ? MathMax(want, be) : MathMin(want, be));
     }
   if(TR.stage >= 2 && TR.trail > 0) want = d == 1 ? MathMax(want, TR.trail) : MathMin(want, TR.trail);
   if(want <= 0) return;
   double sm = StopsMin();
   if(d == 1 ? Bid() - want < sm : want - Ask() < sm) return;
   want = NP(want);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !Mine()) continue;
      double cur = PositionGetDouble(POSITION_SL), tp = PositionGetDouble(POSITION_TP);
      bool better = cur == 0 || (d == 1 ? want > cur + _Point : want < cur - _Point);
      if(better) trade.PositionModify(t, want, tp);
     }
  }

void FinishTrade()
  {
   double pl = 0;
   if(HistorySelect(TR.t0 - 60, TimeCurrent() + 3600))
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
        {
         ulong dl = HistoryDealGetTicket(i);
         if(dl == 0 || HistoryDealGetString(dl, DEAL_SYMBOL) != _Symbol || HistoryDealGetInteger(dl, DEAL_MAGIC) != InpMagic) continue;
         if((datetime)HistoryDealGetInteger(dl, DEAL_TIME) < TR.t0) continue;
         pl += HistoryDealGetDouble(dl, DEAL_PROFIT) + HistoryDealGetDouble(dl, DEAL_SWAP) + HistoryDealGetDouble(dl, DEAL_COMMISSION);
        }
   bool win = pl > 0;
   for(int i = 0; i < NAG; i++)
      if(((TR.mask >> i) & 1) == 1) { scY[i]++; if(win) scW[i]++; }
   AddStreak(pl);
   Journal(StringFormat("%s,%s,TRADE END,%s,%.2f,%s,%s,%s",
                        TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES), _Symbol, SideName(TR.dir), pl,
                        GradeName(TR.grade), MaskText(TR.mask), rtDecide == DECIDE_GROUPS ? "GROUPS" : "CHECKLIST"));
   Push(StringFormat("TRADE BAND %s: %+.2f (%s)", SideName(TR.dir), pl, win ? "profit" : "loss"));
   ZeroMemory(TR);
   SaveState();
  }

// Har tick: DCA, TP1, TP2, stops
void ManageTrade()
  {
   if(!TR.act) return;
   if(P.n == 0) { FinishTrade(); return; }
   int d = TR.dir;
   double bid = Bid(), ask = Ask();
   if(TR.stage == 0 && !TR.trendExit && !dayStopped && Spread() <= InpMaxSpreadUSD)
     {
      double lv[3] = {0.618, 0.786, 0.886};
      for(int i = 0; i < 3; i++)
        {
         bool used = i == 0 ? TR.dca0 : (i == 1 ? TR.dca1 : TR.dca2);
         if(used) continue;
         double p = FibT(lv[i]);
         if(!(d == 1 ? ask <= p : bid >= p)) continue;
         if(i == 0) TR.dca0 = true; else if(i == 1) TR.dca1 = true; else TR.dca2 = true;
         SaveState();
         if(SendOrder(d, TR.dcaLot, TR.emSL, TR.tp3, StringFormat("%s D%d", CMT, i + 1)))
            Push(StringFormat("DCA %d: %s %.2f lot @ Fib %.3f (%s)", i + 1, SideName(d), TR.dcaLot, lv[i], DS(d == 1 ? ask : bid)));
         break;
        }
     }
   if(TR.stage == 0 && (d == 1 ? bid >= TR.tp1 : ask <= TR.tp1))
     {
      CloseFraction(0.5, "TP1 (Fib 0)");
      TR.stage = 1; SaveState();
      return;
     }
   if(TR.stage == 1 && (d == 1 ? bid >= TR.tp2 : ask <= TR.tp2))
     {
      CloseFraction(0.5, "TP2 (Fib 1.272)");
      TR.stage = 2; TR.trail = TR.tp1; SaveState();
      return;
     }
   ApplyStops();
  }

// Har naye M15 candle par: runner ki trailing, EMA 21 close + sustain exit
void ManageM15()
  {
   if(!TR.act || TR.stage < 2) return;
   int d = TR.dir;
   double atr = Buf(hATRM15, 0, 1);
   if(atr == EMPTY_VALUE) atr = 0;
   for(int s = 3; s < 30; s++)
      if(d == 1 ? IsSwingLow(PERIOD_M15, s, 2) : IsSwingHigh(PERIOD_M15, s, 2))
        {
         double p = d == 1 ? iLow(_Symbol, PERIOD_M15, s) - 0.5 * atr : iHigh(_Symbol, PERIOD_M15, s) + 0.5 * atr;
         if(d == 1 ? p > TR.trail : (TR.trail == 0 || p < TR.trail)) { TR.trail = p; SaveState(); }
         break;
        }
   double e1 = Buf(hEMAS, 0, 1), e2 = Buf(hEMAS, 0, 2);
   double c1 = iClose(_Symbol, PERIOD_M15, 1), c2 = iClose(_Symbol, PERIOD_M15, 2);
   if(e1 != EMPTY_VALUE && e2 != EMPTY_VALUE && (d == 1 ? (c2 < e2 && c1 < e1) : (c2 > e2 && c1 > e1)))
      CloseAllMine("Runner: M15 close + sustain EMA 21 ke paar");
  }

// Har naye H1 candle par: SL (close + sustain 1.0 ke paar), trend group ulta
void ManageH1()
  {
   if(!TR.act) return;
   int d = TR.dir;
   double c1 = iClose(_Symbol, PERIOD_H1, 1), c2 = iClose(_Symbol, PERIOD_H1, 2), f1 = FibT(1.0);
   if(d == 1 ? (c1 < f1 && c2 < f1) : (c1 > f1 && c2 > f1))
     {
      CloseAllMine(StringFormat("SL: H1 close + sustain Fib 1.0 (%s) ke paar", DS(f1)));
      return;
     }
   if(InpTrendExit && !TR.trendExit)
     {
      int opp = (AgH4() == -d ? 1 : 0) + (h1Trend == -d ? 1 : 0) + (rsiState == -d ? 1 : 0);
      if(opp >= 2)
        {
         TR.trendExit = true;
         SaveState();
         CloseFraction(0.5, "Trend group ulta: aadhi band");
        }
     }
  }

// Naya H1 candle: trend, leg, bade TF ke leg, trade ka SL
void OnNewH1()
  {
   int old = h1Trend;
   bool bos = false;
   UpdateH1Trend(bos);
   double rNow = Buf(hRSI, 0, 1);
   StepRSI(rNow == EMPTY_VALUE ? 50.0 : rNow);
   if(h1Trend != old) Push(StringFormat("H1 trend %s -> %s (%s)", TName(old), TName(h1Trend), h1Why));
   if(h1Trend == 0) { if(LG.act) { LG.act = false; legWhy = "H1 trend nahi"; } }
   else if(h1Trend != old || bos || (!LG.act && LG.dir != h1Trend)) BuildMainLeg(h1Trend, bos ? "BOS" : "naya trend");
   else UpdateLeg();
   UpdateMTF(true);
   ManageH1();
   DrawFib();
  }

// Pehli baar (indicator ready hone par): RSI ka itihaas, trend, leg
bool InitAnalysis()
  {
   if(Buf(hRSI, 0, 1) == EMPTY_VALUE || Buf(hATRH1, 0, 1) == EMPTY_VALUE || Buf(hH4S, 0, 1) == EMPTY_VALUE ||
      Buf(hEMAS, 0, 1) == EMPTY_VALUE || Buf(hADX, 0, 1) == EMPTY_VALUE) return false;
   double r[]; ArraySetAsSeries(r, true);
   int n = CopyBuffer(hRSI, 0, 1, 60, r);
   rsiState = 0;
   for(int i = n - 1; i >= 0; i--) StepRSI(r[i]);
   bool bos = false;
   UpdateH1Trend(bos);
   if(h1Trend != 0) BuildMainLeg(h1Trend, "shuruaat");
   UpdateMTF(true);
   ComputeVotes();
   if(TR.act && P.n == 0) { Print("Purana trade band mila"); FinishTrade(); }
   if(P.n > 0 && !TR.act) AdoptOpen();
   needInit = false;
   DrawFib();
   PrintFormat("%s: H1 %s (%s) | RSI %s | %s", TITLE, TName(h1Trend), h1Why, Arr(rsiState), LG.act ? "Fib leg mila" : legWhy);
   return true;
  }

// EA ki khuli positions mili lekin state nahi (jaise GV mit gaye): jitna ho sake sambhalo
void AdoptOpen()
  {
   int d = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(PositionGetTicket(i) > 0 && Mine()) { d = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1; break; }
   if(d == 0) return;
   ZeroMemory(TR);
   TR.act = true; TR.dir = d; TR.entry = Avg(); TR.t0 = TimeCurrent() - 86400;
   if(LG.act && LG.dir == d) { TR.L = LG.L; TR.H = LG.H; TR.tL = LG.tL; TR.tH = LG.tH; }
   else
     {
      double atr = Buf(hATRH1, 0, 1); if(atr == EMPTY_VALUE || atr <= 0) atr = 10;
      TR.L = d == 1 ? TR.entry - 3 * atr : TR.entry - 1 * atr; TR.H = d == 1 ? TR.entry + 1 * atr : TR.entry + 3 * atr;
      TR.tL = TimeCurrent() - 86400; TR.tH = TimeCurrent() - 86400;
     }
   double atr2 = Buf(hATRH1, 0, 1); if(atr2 == EMPTY_VALUE) atr2 = 0;
   TR.emSL = FibT(1.0) - d * InpEmergATR * atr2;
   TR.tp1 = FibT(0.0); TR.tp2 = FibT(1.0 - InpTP2Ext); TR.tp3 = FibT(1.0 - InpTP3Ext);
   TR.dcaLot = rtAuto ? NormLot(VolMin()) : NormLot(rtDCALot);
   TR.dca0 = true; TR.dca1 = true; TR.dca2 = true;   // anjaan trade par DCA nahi
   SaveState();
   Push(StringFormat("Khuli %s positions mili, EA ne sambhal li (bina DCA)", SideName(d)));
  }

//==================== MAIN ====================
void OnTick()
  {
   CheckNewDay();
   ReadPos();
   if(needInit && !InitAnalysis()) return;
   if(CheckMaxDD()) ReadPos();
   if(LG.act && !legTouched && (LG.dir == 1 ? Bid() <= Fib(InpZoneTop) : Ask() >= Fib(InpZoneTop))) legTouched = true;
   datetime h1 = iTime(_Symbol, PERIOD_H1, 0);
   if(h1 > 0 && h1 != lastH1) { lastH1 = h1; OnNewH1(); ReadPos(); }
   ManageTrade();
   datetime m15 = iTime(_Symbol, PERIOD_M15, 0);
   if(m15 > 0 && m15 != lastM15)
     {
      lastM15 = m15;
      UpdateMTF(false);
      ManageM15();
      Evaluate();
      DrawFib();
     }
  }

//==================== JOURNAL ====================
void Journal(string line)
  {
   if(!InpJournal || MQLInfoInteger(MQL_TESTER)) return;
   int h = FileOpen(InpJournalFile, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_SHARE_READ);
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) == 0) FileWriteString(h, "time,symbol,event,side,lot/pl,price/grade,result/agents,reason/mode\r\n");
   FileSeek(h, 0, SEEK_END);
   FileWriteString(h, line + "\r\n");
   FileClose(h);
  }

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
  {
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD || trans.deal == 0) return;
   ulong dl = trans.deal;
   if(!HistoryDealSelect(dl)) return;
   if(HistoryDealGetString(dl, DEAL_SYMBOL) != _Symbol || HistoryDealGetInteger(dl, DEAL_MAGIC) != InpMagic) return;
   long en = HistoryDealGetInteger(dl, DEAL_ENTRY);
   long rs = HistoryDealGetInteger(dl, DEAL_REASON);
   double pl = HistoryDealGetDouble(dl, DEAL_PROFIT) + HistoryDealGetDouble(dl, DEAL_SWAP) + HistoryDealGetDouble(dl, DEAL_COMMISSION);
   string why = rs == DEAL_REASON_SL ? "SL" : (rs == DEAL_REASON_TP ? "TP" : "EA");
   Journal(StringFormat("%s,%s,%s,%s,%.2f,%s,%+.2f,%s",
                        TimeToString((datetime)HistoryDealGetInteger(dl, DEAL_TIME), TIME_DATE | TIME_SECONDS), _Symbol,
                        en == DEAL_ENTRY_IN ? "OPEN" : "CLOSE",
                        HistoryDealGetInteger(dl, DEAL_TYPE) == DEAL_TYPE_BUY ? "BUY" : "SELL",
                        HistoryDealGetDouble(dl, DEAL_VOLUME), DS(HistoryDealGetDouble(dl, DEAL_PRICE)), pl,
                        why + " " + HistoryDealGetString(dl, DEAL_COMMENT)));
  }

//==================== FIB DRAW ====================
void FbLine(string id, datetime t1, datetime t2, double p, color c, int style, string label)
  {
   string n = FBP + id;
   if(!ObjectCreate(0, n, OBJ_TREND, 0, t1, p, t2, p)) return;
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_STYLE, style);
   ObjectSetInteger(0, n, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, n, OBJPROP_BACK, true);
   string tn = n + "_t";
   if(ObjectCreate(0, tn, OBJ_TEXT, 0, t2, p))
     {
      ObjectSetString(0, tn, OBJPROP_TEXT, label);
      ObjectSetInteger(0, tn, OBJPROP_COLOR, c);
      ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 7);
      ObjectSetInteger(0, tn, OBJPROP_ANCHOR, ANCHOR_LEFT);
      ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, tn, OBJPROP_HIDDEN, true);
     }
  }

void DrawFib()
  {
   ObjectsDeleteAll(0, FBP);
   datetime now = TimeCurrent();
   if(InpShowFib)
     {
      bool use = TR.act || LG.act;
      int d = TR.act ? TR.dir : LG.dir;
      double L = TR.act ? TR.L : LG.L, H = TR.act ? TR.H : LG.H;
      datetime tL = TR.act ? TR.tL : LG.tL, tH = TR.act ? TR.tH : LG.tH;
      if(use && H > L)
        {
         double fl[8] = {0.0, 0.5, 0.618, 0.786, 0.886, 1.0, 1.272, 1.618};
         fl[6] = InpTP2Ext; fl[7] = InpTP3Ext;
         string fn[8] = {"0 (TP1)", "0.5", "0.618", "0.786", "0.886", "1 (SL)", "1.272 (TP2)", "1.618 (TP3)"};
         color  fc[8] = {C'120,200,120', C'190,60,60', C'235,60,60', C'40,180,90', C'110,140,200', C'150,150,150', C'170,90,210', C'200,120,220'};
         datetime t1 = tL < tH ? tL : tH, t2 = now + PeriodSeconds(PERIOD_H1) * 6;
         for(int i = 0; i < 8; i++)
           {
            double p = FibOf(d, L, H, i >= 6 ? 1.0 - fl[i] : fl[i]);
            FbLine("f" + IntegerToString(i), t1, t2, p, fc[i], STYLE_SOLID, StringFormat("H1 %s  %s", fn[i], DS(p)));
           }
         if(TR.act && MathAbs(TR.tp2 - FibT(1.0 - InpTP2Ext)) > _Point)
            FbLine("tp2a", t1, t2, TR.tp2, C'255,183,77', STYLE_DASH, "TP2 (H4/D ilaake se pehle) " + DS(TR.tp2));
        }
     }
   if(InpShowMTF)
     {
      string tn[4] = {"M15", "H1", "H4", "D"};
      color  tc[4] = {C'140,146,175', C'0,0,0', C'240,150,40', C'230,60,160'};
      double lv[3] = {0.5, 0.618, 0.786};
      for(int k = 0; k < 4; k++)
        {
         if(k == 1 || !MTF[k].act) continue;
         for(int i = 0; i < 3; i++)
           {
            double p = FibOf(MTF[k].dir, MTF[k].L, MTF[k].H, lv[i]);
            FbLine("m" + IntegerToString(k) + IntegerToString(i), now - PeriodSeconds(PERIOD_H1) * 3, now + PeriodSeconds(PERIOD_H1) * 3, p,
                   tc[k], STYLE_DOT, StringFormat("%s %.3f", tn[k], lv[i]));
           }
        }
     }
   ChartRedraw();
  }

//==================== PANEL ====================
color cBg = C'18,20,32', cCard = C'28,31,48', cLn = C'48,52,78', cTx = C'225,228,240', cDm = C'140,146,175';
color cB = C'38,196,133', cS = C'239,83,80', cW = C'255,183,77';
datetime lastDraw = 0;

void Rc(string id, int x, int y, int w, int h, color bg)
  {
   string n = PFX + id;
   if(ObjectFind(0, n) < 0) { ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0); ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
                              ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false); ObjectSetInteger(0, n, OBJPROP_HIDDEN, true); }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, InpPanelX + x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, InpPanelY + y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w); ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg); ObjectSetInteger(0, n, OBJPROP_COLOR, cLn);
  }
void Tx(string id, int x, int y, string t, color c, int sz = 8, bool b = false)
  {
   string n = PFX + id;
   if(ObjectFind(0, n) < 0) { ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0); ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false); ObjectSetInteger(0, n, OBJPROP_HIDDEN, true); }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, InpPanelX + x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, InpPanelY + y);
   ObjectSetString(0, n, OBJPROP_TEXT, t); ObjectSetString(0, n, OBJPROP_FONT, b ? "Segoe UI Semibold" : "Segoe UI");
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, sz); ObjectSetInteger(0, n, OBJPROP_COLOR, c);
  }
void Bt(string id, int x, int y, int w, int h, string t, color bg, color fg)
  {
   string n = PFX + "btn_" + id;
   if(ObjectFind(0, n) < 0) { ObjectCreate(0, n, OBJ_BUTTON, 0, 0, 0); ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false); ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
                              ObjectSetString(0, n, OBJPROP_FONT, "Segoe UI Semibold"); ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8); }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, InpPanelX + x); ObjectSetInteger(0, n, OBJPROP_YDISTANCE, InpPanelY + y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, w); ObjectSetInteger(0, n, OBJPROP_YSIZE, h);
   ObjectSetString(0, n, OBJPROP_TEXT, t); ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg); ObjectSetInteger(0, n, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, n, OBJPROP_STATE, false);
  }
void Row(string id, int y, int W, string label)
  {
   Rc("r" + id, 6, y, W - 12, 24, cCard);
   Bt(id + "m", 10, y + 2, 32, 20, "-", cLn, cTx);
   Tx("l" + id, 50, y + 5, label, cTx, 9, true);
   Bt(id + "p", W - 46, y + 2, 32, 20, "+", cLn, cTx);
  }

void Panel()
  {
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;
   if(TimeLocal() == lastDraw) return;
   lastDraw = TimeLocal();
   int W = 370, y;
   Rc("bg", 0, 0, W, 100, cBg);
   Tx("ti", 10, 6, TITLE, cTx, 10, true);
   double rv = Buf(hRSI, 0, 1), av = Buf(hADX, 0, 1);
   Tx("t1", 10, 24, StringFormat("H4 %s | H1 %s (%s) | RSI %s %.0f | ADX %.0f", Arr(V[0]), TName(h1Trend), h1Why,
                                Arr(rsiState), rv == EMPTY_VALUE ? 0.0 : rv, av == EMPTY_VALUE ? 0.0 : av), cTx, 8);
   Tx("t2", 10, 40, sideNow ? "SIDE-WAYS: " + sideWhy + " (naya trade nahi)" : "Market: TREND", sideNow ? cS : cB, 8, true);
   y = 58;
   string gn[4] = {"TREND", "JAGAH", "MOMENTUM", "FLOW"};
   int gs[4] = {0, 3, 6, 8};
   int gc[4] = {3, 3, 2, 2};
   for(int g = 0; g < 4; g++)
     {
      string s = gn[g] + ":  ";
      for(int i = gs[g]; i < gs[g] + gc[g]; i++) s += AGN[i] + " " + Arr(V[i]) + "   ";
      Rc("g" + IntegerToString(g), 6, y, W - 12, 20, cCard);
      Tx("gt" + IntegerToString(g), 12, y + 3, s, cTx, 8);
      Tx("gs" + IntegerToString(g), W - 60, y + 3, G[g] ? "HAAN" : "NA", G[g] ? cB : cDm, 8, true);
      y += 22;
     }
   Tx("vt", 10, y + 2, StringFormat("VETO: Regime %s | Risk %s | Confluence %d TF", sideNow ? "NA" : "OK", riskWhy == "" ? "OK" : riskWhy, confCnt),
      sideNow || riskWhy != "" ? cW : cDm, 8);
   y += 18;
   Tx("sg", 10, y, "Signal: " + sigTxt, cW, 8, true);
   y += 16;
   string lg = LG.act ? StringFormat("Fib H1 %s: L %s H %s | 0.5 %s  0.618 %s  0.786 %s", SideName(LG.dir), DS(LG.L), DS(LG.H),
                                     DS(Fib(0.5)), DS(Fib(0.618)), DS(Fib(0.786))) : "Fib leg: " + legWhy;
   Tx("lg", 10, y, lg, LG.act ? cTx : cDm, 8);
   y += 18;
   string st = "-";
   if(TR.act)
     {
      string stg = TR.stage == 0 ? "TP1 ka intezaar" : (TR.stage == 1 ? "TP1 ho gaya, TP2 ka intezaar" : "runner trailing");
      int dn = (TR.dca0 ? 1 : 0) + (TR.dca1 ? 1 : 0) + (TR.dca2 ? 1 : 0);
      st = StringFormat("%s %s %d pos %.2f lot avg %s | %+.2f | %s%s", SideName(TR.dir), GradeName(TR.grade), P.n, P.lots, DS(Avg()), P.profit, stg,
                        TR.trendExit ? " | trend exit" : "");
      Rc("tr", 6, y, W - 12, 22, cCard);
      Tx("trt", 12, y + 4, st, P.profit >= 0 ? cB : cS, 8, true);
      Tx("trd", 10, y + 24, StringFormat("TP1 %s  TP2 %s  TP3 %s | SL 1.0 %s (close) / %s | DCA level %d/3 use", DS(TR.tp1), DS(TR.tp2), DS(TR.tp3),
                                         DS(FibT(1.0)), DS(TR.emSL), dn), cDm, 7);
      y += 40;
     }
   else
     {
      ObjectDelete(0, PFX + "tr"); ObjectDelete(0, PFX + "trt");
      Tx("trd", 10, y, "Trade: koi nahi", cDm, 8);
      y += 18;
     }
   double eq = AccountInfoDouble(ACCOUNT_EQUITY), ddNow = dayStartEq > 0 ? (dayStartEq - eq) / dayStartEq * 100.0 : 0;
   Tx("dd", 10, y, StringFormat("Aaj DD %.1f%% / max %.0f%%%s%s", MathMax(0.0, ddNow), rtMaxDD, dayStopped ? " | AAJ BAND (Max DD)" : "", paused ? " | PAUSE" : ""),
      dayStopped || paused ? cS : cDm, 8, true);
   y += 20;
   int bw = (W - 12 - 8) / 3;
   Bt("pause", 6, y, bw, 22, paused ? "RESUME" : "PAUSE", paused ? cW : cLn, paused ? cBg : cTx);
   Bt("mode", 6 + bw + 4, y, bw, 22, rtDecide == DECIDE_GROUPS ? "MODE: GROUPS" : "MODE: CHECKLIST", cLn, cTx);
   Bt("ca", 6 + 2 * (bw + 4), y, bw, 22, "CLOSE ALL", cS, clrWhite);
   y += 26;
   Bt("lotmode", 6, y, (W - 16) / 2, 22, rtAuto ? "LOT: AUTO (margin %)" : "LOT: FIXED", rtAuto ? cB : cLn, rtAuto ? cBg : cTx);
   Bt("score", 6 + (W - 16) / 2 + 4, y, (W - 16) / 2, 22, rtShowScore ? "SCORE: ON" : "SCORE", rtShowScore ? cW : cLn, rtShowScore ? cBg : cTx);
   y += 28;
   Row("dd", y, W, StringFormat("Max DD  %.0f%%", rtMaxDD));
   y += 27;
   if(rtAuto)
     {
      ObjectDelete(0, PFX + "rdl"); ObjectDelete(0, PFX + "btn_dlm"); ObjectDelete(0, PFX + "ldl"); ObjectDelete(0, PFX + "btn_dlp");
      Row("mp", y, W, StringFormat("Margin  %.0f%% / trade", rtMarginPct));
      y += 27;
     }
   else
     {
      Row("mp", y, W, StringFormat("Entry lot  %.2f", rtLot));
      y += 27;
      Row("dl", y, W, StringFormat("DCA lot  %.2f", rtDCALot));
      y += 27;
     }
   if(rtShowScore)
     {
      for(int i = 0; i < NAG; i += 2)
        {
         string s = "";
         for(int j = i; j < i + 2 && j < NAG; j++)
            s += StringFormat("%-5s %d/%d (%s)     ", AGN[j], scW[j], scY[j], scY[j] > 0 ? StringFormat("%.0f%%", 100.0 * scW[j] / scY[j]) : "-");
         Tx("sc" + IntegerToString(i), 10, y, s, cDm, 8);
         y += 15;
        }
      Tx("sch", 10, y, StringFormat("Pichhle trades: %d | kul %+.2f", stN, StreakSum()), cDm, 8);
      y += 16;
     }
   else
     {
      for(int i = 0; i < NAG; i += 2) ObjectDelete(0, PFX + "sc" + IntegerToString(i));
      ObjectDelete(0, PFX + "sch");
     }
   ObjectSetInteger(0, PFX + "bg", OBJPROP_YSIZE, y + 6);
   ChartRedraw();
  }

void OnChartEvent(const int id, const long &l, const double &dp, const string &sp)
  {
   if(id != CHARTEVENT_OBJECT_CLICK || StringFind(sp, PFX + "btn_") != 0) return;
   ObjectSetInteger(0, sp, OBJPROP_STATE, false);
   string b = StringSubstr(sp, StringLen(PFX + "btn_"));
   ReadPos();
   if(b == "pause") { paused = !paused; Push(paused ? "PAUSE: naye trade band" : "RESUME: naye trade chalu"); SaveState(); }
   else if(b == "mode") rtDecide = rtDecide == DECIDE_GROUPS ? DECIDE_CHECKLIST : DECIDE_GROUPS;
   else if(b == "lotmode") rtAuto = !rtAuto;
   else if(b == "score") rtShowScore = !rtShowScore;
   else if(b == "ddm" || b == "ddp") rtMaxDD = MathMax(1.0, MathMin(100.0, rtMaxDD + (b == "ddp" ? 5.0 : -5.0)));
   else if(b == "mpm" || b == "mpp")
     {
      if(rtAuto) rtMarginPct = MathMax(1.0, MathMin(100.0, rtMarginPct + (b == "mpp" ? 1.0 : -1.0)));
      else rtLot = MathMax(VolMin(), NormalizeDouble(rtLot + (b == "mpp" ? 0.01 : -0.01), 2));
     }
   else if(b == "dlm" || b == "dlp") rtDCALot = MathMax(VolMin(), NormalizeDouble(rtDCALot + (b == "dlp" ? 0.01 : -0.01), 2));
   else if(b == "ca")
     {
      if(MessageBox("Is EA ki saari positions band karein?", TITLE, MB_YESNO | MB_ICONWARNING) == IDYES) CloseAllMine("CLOSE ALL button");
     }
   if(StringFind(b, "lotmode") == 0 || b == "score") ObjectsDeleteAll(0, PFX + "r");
   lastDraw = 0;
   Panel();
  }
//+------------------------------------------------------------------+
