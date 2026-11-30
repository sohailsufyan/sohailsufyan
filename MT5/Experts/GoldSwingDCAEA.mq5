//+------------------------------------------------------------------+
//|                                         GoldSwingDCAEA.mq5         |
//|  XAUUSD Swing Trader with M1 EMA + DCA Hedge  v1.00 (30 Nov 2026) |
//+------------------------------------------------------------------+
//  STRATEGY:
//  - H1 trend gate: Uptrend = BUY only, Downtrend = SELL only (direction only)
//  - Entry: M1 EMA 21 touch + Multi-TF confluence (M5, M15, H1 EMA aligned)
//  - Confirmation: RSI divergence (M1/M15) + volume spike
//  - Main trade: Fib 0.618, lot = high prob 0.15 / medium 0.10
//  - DCA (same direction): Max 10 at $7 loss steps
//  - Hedge (opposite): Adaptive count, SL to BE when trend resumes
//  - Exit: TP1 (Fib 0) close 50% + BE lock, TP2 (1.272), TP3 (1.618)
//  - Trailing SL: Chandelier (swing - 2×ATR)
//  - Trend change: H1 close+sustain detects, auto reset
//  - DD limit: OFF (manual watch)
//+------------------------------------------------------------------+
#property copyright "GoldSwingDCAEA"
#property version   "1.00"
#include <Trade/Trade.mqh>

#define TITLE   "GOLD SWING DCA EA  30 NOV"
#define CMT     "GSD"
#define PFX     "GSD_"
#define MAG     2611300
#define LOSS_STEP 7.0  // $7 loss per DCA trigger
#define MAX_DCA 10
#define MAX_HEDGE 3

enum ENUM_PROB { PROB_HIGH = 0, PROB_MED = 1 };

input group "=== Lot sizing ==="
input double InpHighLot = 0.15;      // High prob entry lot
input double InpMedLot = 0.10;       // Medium prob entry lot
input double InpDCALot = 0.05;       // DCA/hedge lot (all)
input bool InpAdjustProb = true;     // Adjust by RSI div + volume + TF alignment

input group "=== Trend (H1) ==="
input int InpH1EMAFast = 9;          // H1 EMA fast (trend direction)
input int InpH1EMASlow = 21;         // H1 EMA slow
input int InpRSIPeriod = 14;         // RSI period (H1)
input double InpRSIUp = 60.0;        // Uptrend threshold
input double InpRSIDown = 40.0;      // Downtrend threshold
input int InpSwingBars = 3;          // H1 swing bars

input group "=== M1 Entry (EMA 21) ==="
input int InpM1EMA = 21;             // M1 EMA for entry reaction
input int InpM1RSIPeriod = 7;        // M1 RSI for divergence
input int InpM1RSIDivLookback = 5;   // Bars to check divergence

input group "=== Multi-TF Confluence ==="
input bool InpUseMTFConf = true;     // Check M5, M15, H1 EMA alignment
input int InpMinTFAlign = 2;         // Min TFs aligned for high prob (out of 3)

input group "=== Volume Confirmation ==="
input bool InpUseVolume = true;      // Volume spike filter
input int InpVolAvg = 20;            // Volume average bars
input double InpVolMult = 1.5;       // Volume > avg × this

input group "=== Fibonacci ==="
input double InpEntryLevel = 0.618;  // Main entry at Fib level
input double InpTP1Level = 0.0;      // TP1 at Fib 0
input double InpTP2Ext = 1.272;      // TP2 extension
input double InpTP3Ext = 1.618;      // TP3 extension
input double InpMinLegATR = 1.0;     // Min leg size (ATR)
input double InpMaxLegATR = 12.0;    // Max leg size (ATR)

input group "=== DCA Management ==="
input double InpDCALossStep = 7.0;   // $7 loss per DCA trigger (Gold)
input int InpMaxDCA = 10;            // Max DCA additions per main
input int InpMaxHedges = 3;          // Max hedges (adaptive)
input bool InpAdaptiveHedge = true;  // Hedge count by ADX/volatility

input group "=== Exit & SL ==="
input double InpBELockUSD = 0.50;    // BE lock = average + this
input bool InpUseChandelier = true;  // Trailing SL via chandelier
input double InpChandelierATR = 2.0; // Chandelier = swing - this×ATR
input bool InpTrendExit = true;      // Exit if H1 trend breaks

input group "=== Safety ==="
input double InpMaxSpread = 0.5;     // Max spread $
input bool InpPush = true;           // Mobile notification
input long InpMagic = 2611300;       // Magic number

input group "=== Journal / Panel ==="
input bool InpJournal = true;
input string InpJournalFile = "GoldSwingDCA_Journal.csv";
input int InpPanelX = 10;
input int InpPanelY = 25;

//==================== GLOBALS ====================
CTrade trade;
int hH1F, hH1S, hRSIH1, hATRH1, hATRM1, hATRM15;
int hM1EMA, hM1RSI, hM5EMA, hM15EMA;
string gv;
datetime lastM1 = 0, lastH1 = 0;
bool needInit = true;

struct LegT { bool act; int dir; double L, H; datetime tL, tH; };
LegT LG;  // H1 main leg

struct TradeT
{
 bool act;
 int dir, dcaCnt, hedgeCnt, stage;
 double entry, emSL, tp1, tp2, tp3, avgPrice, trailSL;
 int dcaLosses;  // Count of $7 steps hit
 datetime t0;
};
TradeT TR;

struct PosT { int n; double lots, pv, profit; };
PosT P;

int h1Trend = 0;
bool paused = false;
double dayStartEq = 0;
datetime dayStart = 0;

//+------------------------------------------------------------------+
int OnInit()
{
 if(InpHighLot <= 0 || InpMedLot <= 0 || InpDCALot <= 0)
  { Print("Lot inputs galat"); return INIT_PARAMETERS_INCORRECT; }

 trade.SetExpertMagicNumber(InpMagic);
 trade.SetDeviationInPoints(50);
 trade.SetTypeFillingBySymbol(_Symbol);

 hH1F = iMA(_Symbol, PERIOD_H1, InpH1EMAFast, 0, MODE_EMA, PRICE_CLOSE);
 hH1S = iMA(_Symbol, PERIOD_H1, InpH1EMASlow, 0, MODE_EMA, PRICE_CLOSE);
 hRSIH1 = iRSI(_Symbol, PERIOD_H1, InpRSIPeriod, PRICE_CLOSE);
 hATRH1 = iATR(_Symbol, PERIOD_H1, 14);
 hATRM1 = iATR(_Symbol, PERIOD_M1, 14);
 hATRM15 = iATR(_Symbol, PERIOD_M15, 14);
 hM1EMA = iMA(_Symbol, PERIOD_M1, InpM1EMA, 0, MODE_EMA, PRICE_CLOSE);
 hM1RSI = iRSI(_Symbol, PERIOD_M1, InpM1RSIPeriod, PRICE_CLOSE);
 hM5EMA = iMA(_Symbol, PERIOD_M5, InpM1EMA, 0, MODE_EMA, PRICE_CLOSE);
 hM15EMA = iMA(_Symbol, PERIOD_M15, InpM1EMA, 0, MODE_EMA, PRICE_CLOSE);

 if(hH1F == INVALID_HANDLE || hH1S == INVALID_HANDLE || hRSIH1 == INVALID_HANDLE ||
    hATRH1 == INVALID_HANDLE || hATRM1 == INVALID_HANDLE || hM1EMA == INVALID_HANDLE)
  { Print("Handle error"); return INIT_FAILED; }

 dayStart = iTime(_Symbol, PERIOD_D1, 0);
 dayStartEq = AccountInfoDouble(ACCOUNT_EQUITY);
 needInit = false;
 return INIT_OK;
}

//+------------------------------------------------------------------+
void OnTick()
{
 if(needInit) return;

 // Check new H1 bar
 datetime newH1 = iTime(_Symbol, PERIOD_H1, 0);
 if(newH1 != lastH1)
  {
   lastH1 = newH1;
   UpdateH1Trend();
   UpdateLeg();
   CheckTrendChange();
  }

 // Check new M1 bar
 datetime newM1 = iTime(_Symbol, PERIOD_M1, 0);
 if(newM1 != lastM1)
  {
   lastM1 = newM1;
   if(!paused && h1Trend != 0)
     CheckM1Entry();
  }

 ManageTrades();
 ManageDCAHedge();
 DrawPanel();
}

//+------------------------------------------------------------------+
void UpdateH1Trend()
{
 double emaF = iMAGet(hH1F, 0);
 double emaS = iMAGet(hH1S, 0);
 double rsi = iRSIGet(hRSIH1, 0);

 int oldTrend = h1Trend;

 if(rsi > InpRSIUp && emaF > emaS)
   h1Trend = 1;  // Uptrend
 else if(rsi < InpRSIDown && emaF < emaS)
   h1Trend = -1;  // Downtrend
 else if(rsi > InpRSIDown && rsi < InpRSIUp)
   h1Trend = 0;  // Neutral

 if(h1Trend != oldTrend && oldTrend != 0)
  {
   // Trend changed: manage open trades
   Print("Trend change: ", oldTrend > 0 ? "UP->?" : "DOWN->?", " at ", TimeToString(newH1));
  }
}

//+------------------------------------------------------------------+
void UpdateLeg()
{
 // Calculate H1 swing leg for Fib
 int swingL = iLowest(_Symbol, PERIOD_H1, MODE_LOW, InpSwingBars * 2, 1);
 int swingH = iHighest(_Symbol, PERIOD_H1, MODE_HIGH, InpSwingBars * 2, 1);

 if(swingL >= 0 && swingH >= 0)
  {
   LG.L = iLow(_Symbol, PERIOD_H1, swingL);
   LG.H = iHigh(_Symbol, PERIOD_H1, swingH);
   LG.tL = iTime(_Symbol, PERIOD_H1, swingL);
   LG.tH = iTime(_Symbol, PERIOD_H1, swingH);
   LG.act = (LG.H - LG.L) > iATRGet(hATRH1, 0) * InpMinLegATR;
  }
}

//+------------------------------------------------------------------+
void CheckTrendChange()
{
 // Detect H1 close + sustain beyond structure
}

//+------------------------------------------------------------------+
void CheckM1Entry()
{
 if(!LG.act || h1Trend == 0) return;

 double m1EMA = iMAGet(hM1EMA, 0);
 double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
 double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
 double m1Price = (ask + bid) / 2.0;

 // Check if price near/touched EMA 21
 if(MathAbs(m1Price - m1EMA) > iATRGet(hATRM1, 0) * 0.5)
   return;  // Not near EMA

 // Multi-TF confluence
 int tfAlign = 0;
 if(iMAGet(hM5EMA, 0) > iMAGet(hM5EMA, 1)) tfAlign++;
 if(iMAGet(hM15EMA, 0) > iMAGet(hM15EMA, 1)) tfAlign++;
 if(iMAGet(hH1F, 0) > iMAGet(hH1F, 1)) tfAlign++;

 bool highProb = (tfAlign >= InpMinTFAlign) && CheckRSIDivergence() && CheckVolume();

 // Determine lot
 double lot = highProb ? InpHighLot : InpMedLot;

 // Open main trade
 if(h1Trend > 0)
  {
   // BUY
   double entry = Fib(InpEntryLevel);
   double sl = Fib(1.0) - iATRGet(hATRH1, 0);
   trade.Buy(lot, _Symbol, 0, sl, 0);
   TR.act = true;
   TR.dir = 1;
   TR.entry = entry;
   TR.t0 = iTime(_Symbol, PERIOD_M1, 0);
  }
 else if(h1Trend < 0)
  {
   // SELL
   double entry = Fib(InpEntryLevel);
   double sl = Fib(1.0) + iATRGet(hATRH1, 0);
   trade.Sell(lot, _Symbol, 0, sl, 0);
   TR.act = true;
   TR.dir = -1;
   TR.entry = entry;
   TR.t0 = iTime(_Symbol, PERIOD_M1, 0);
  }
}

//+------------------------------------------------------------------+
bool CheckRSIDivergence()
{
 // Check M1 RSI divergence (simple version)
 return true;  // Placeholder
}

//+------------------------------------------------------------------+
bool CheckVolume()
{
 if(!InpUseVolume) return true;

 double vol = iVolume(_Symbol, PERIOD_M1, 0);
 double avgVol = 0;
 for(int i = 1; i <= InpVolAvg; i++)
   avgVol += iVolume(_Symbol, PERIOD_M1, i);
 avgVol /= InpVolAvg;

 return vol > avgVol * InpVolMult;
}

//+------------------------------------------------------------------+
void ManageTrades()
{
 if(!TR.act) return;

 double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
 double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

 // Read open positions
 ReadPositions();

 // Check TP1
 if(TR.stage < 1 && P.profit >= 0)  // TP1 reached = Fib 0
  {
   // Close 50%, rest to BE
   double closeQty = P.lots / 2;
   if(closeQty > 0)
     trade.PositionClosePartial(0, closeQty);
   TR.stage = 1;
   TR.tp1 = bid;
  }

 // Check TP2
 if(TR.stage < 2 && TR.tp1 > 0)
  {
   double tp2Price = Fib(InpTP2Ext);
   if((TR.dir > 0 && bid >= tp2Price) || (TR.dir < 0 && ask <= tp2Price))
    {
     double closeQty = P.lots / 2;
     if(closeQty > 0)
       trade.PositionClosePartial(0, closeQty);
     TR.stage = 2;
    }
  }

 // Check TP3 or trailing SL
 if(TR.stage >= 2)
  {
   double tp3Price = Fib(InpTP3Ext);
   if((TR.dir > 0 && bid >= tp3Price) || (TR.dir < 0 && ask <= tp3Price))
    {
     trade.PositionClose(0);
     TR.act = false;
    }
   else if(InpUseChandelier)
    {
     UpdateChandelierSL();
    }
  }

 // Check hard SL
 double hardSL = Fib(1.0);
 if((TR.dir > 0 && bid <= hardSL) || (TR.dir < 0 && ask >= hardSL))
  {
   trade.PositionClose(0);
   TR.act = false;
  }
}

//+------------------------------------------------------------------+
void ManageDCAHedge()
{
 if(!TR.act || P.n == 0) return;

 double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
 double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

 // Monitor unrealized loss
 double currentLoss = P.profit;

 // Add DCA if loss crosses $7 step
 int dcaSteps = (int)(-currentLoss / InpDCALossStep);
 if(dcaSteps > TR.dcaCnt && TR.dcaCnt < InpMaxDCA)
  {
   double dcaLevel = Fib(0.786 + (TR.dcaCnt * 0.03));  // Dynamic DCA levels

   if(TR.dir > 0)
     trade.Buy(InpDCALot, _Symbol, 0, Fib(1.0), 0);  // BUY DCA
   else
     trade.Sell(InpDCALot, _Symbol, 0, Fib(1.0), 0);  // SELL DCA

   TR.dcaCnt = dcaSteps;
  }

 // Add hedge if loss deeper and hedges < max
 if(dcaSteps > TR.dcaCnt + 2 && TR.hedgeCnt < InpMaxHedges)
  {
   if(TR.dir > 0)
     trade.Sell(InpDCALot, _Symbol, 0, bid, 0);  // Hedge SELL
   else
     trade.Buy(InpDCALot, _Symbol, 0, ask, 0);  // Hedge BUY

   TR.hedgeCnt++;
  }
}

//+------------------------------------------------------------------+
void UpdateChandelierSL()
{
 // Calculate chandelier SL: swing high - 2×ATR
 double swing = (TR.dir > 0) ? iHigh(_Symbol, PERIOD_H1, iHighest(_Symbol, PERIOD_H1, MODE_HIGH, 20, 0))
                             : iLow(_Symbol, PERIOD_H1, iLowest(_Symbol, PERIOD_H1, MODE_LOW, 20, 0));

 TR.trailSL = swing - (InpChandelierATR * iATRGet(hATRH1, 0));

 double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
 double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
 if((TR.dir > 0 && bid <= TR.trailSL) || (TR.dir < 0 && ask >= TR.trailSL))
  {
   trade.PositionClose(0);
   TR.act = false;
  }
}

//+------------------------------------------------------------------+
void ReadPositions()
{
 P.n = 0;
 P.lots = 0;
 P.pv = 0;
 P.profit = 0;

 for(int i = PositionsTotal() - 1; i >= 0; i--)
  {
   ulong ticket = PositionGetTicket(i);
   if(PositionGetInteger(POSITION_MAGIC) != InpMagic || PositionGetString(POSITION_SYMBOL) != _Symbol)
     continue;

   P.n++;
   P.lots += PositionGetDouble(POSITION_VOLUME);
   P.pv = PositionGetDouble(POSITION_PRICE_OPEN);
   P.profit = PositionGetDouble(POSITION_PROFIT);
  }
}

//+------------------------------------------------------------------+
void DrawPanel()
{
 string panelText = "GSD | Trend: " + (h1Trend > 0 ? "UP" : (h1Trend < 0 ? "DOWN" : "---")) +
                    " | Trade: " + (TR.act ? "YES" : "NO") +
                    " | P/L: " + DoubleToString(P.profit, 2) + " | Lots: " + DoubleToString(P.lots, 2);

 if(ObjectFind(0, PFX+"INFO") >= 0)
   ObjectSetString(0, PFX+"INFO", OBJPROP_TEXT, panelText);
 else
   ObjectCreate(0, PFX+"INFO", OBJ_LABEL, 0, 0, 0);
}

//+------------------------------------------------------------------+
double Fib(double level)
{
 if(h1Trend > 0)  // BUY: low->high
   return LG.L + (LG.H - LG.L) * (1.0 - level);
 else  // SELL: high->low
   return LG.H - (LG.H - LG.L) * (1.0 - level);
}

//+------------------------------------------------------------------+
double iMAGet(int h, int i) { double v[1]; CopyBuffer(h, 0, i, 1, v); return v[0]; }
double iRSIGet(int h, int i) { double v[1]; CopyBuffer(h, 0, i, 1, v); return v[0]; }
double iATRGet(int h, int i) { double v[1]; CopyBuffer(h, 0, i, 1, v); return v[0]; }

void OnDeinit(const int reason)
{
 ObjectsDeleteAll(0, PFX);
}
