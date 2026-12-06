//+------------------------------------------------------------------+
//|                                            Strat24_APlus_EA.mq5  |
//|     Strategy #24 - Smart Risk 5-Filter A+ Setup + 3 Entry Models |
//|                                                                  |
//|  EDUCATIONAL USE ONLY - built for Strategy Tester learning and   |
//|  backtesting. Not financial advice. No profitability is implied. |
//+------------------------------------------------------------------+
//|  5 mandatory A+ filters (all must pass before any order):        |
//|   F1  HTF Control   : fresh, unmitigated HTF Demand/Supply OB    |
//|   F2  Sweep + BOS   : OB swept prior swing liquidity, then a     |
//|                       candle BODY closed beyond structure        |
//|   F3  Imbalance     : unmitigated 3-candle FVG adjacent to OB    |
//|   F4  Premium/Disc. : Longs < 50% EQ, Shorts > 50% EQ            |
//|   F5  HTF Target    : opposing HTF liquidity pool >= Min RR      |
//|                                                                  |
//|  Entry models:                                                   |
//|   MODE_AGGRESSIVE         : market order on live tap of POI      |
//|   MODE_CONSERVATIVE       : POI tap -> chart-TF CHoCH + new OB   |
//|   MODE_ULTRA_CONSERVATIVE : POI tap -> M15 CHoCH -> M15 OB tap   |
//|                             -> execution-TF (M1) CHoCH           |
//+------------------------------------------------------------------+
#property copyright   "Strategy #24 - Educational"
#property version     "1.00"
#property description "Strategy #24: Smart Risk 5-Filter A+ SMC setup with 3 entry models."
#property description "Educational / Strategy Tester use only. Not financial advice."

#include <Trade\Trade.mqh>

#define PFX "S24_"

//+------------------------------------------------------------------+
//| Enumerations                                                     |
//+------------------------------------------------------------------+
enum ENUM_ENTRY_MODE
  {
   MODE_AGGRESSIVE         = 0, // Aggressive: market order on HTF POI tap
   MODE_CONSERVATIVE       = 1, // Conservative: POI tap + chart-TF CHoCH + LTF OB
   MODE_ULTRA_CONSERVATIVE = 2  // Ultra: POI tap + M15 CHoCH tap + LTF CHoCH
  };

enum ENUM_LOT_MODE
  {
   LOT_FIXED        = 0, // Fixed lot size
   LOT_RISK_PERCENT = 1  // Risk % of balance (from SL distance)
  };

enum ENUM_TRAIL_MODE
  {
   TRAIL_SWING  = 0, // Behind last chart-TF swing
   TRAIL_ATR    = 1, // ATR distance
   TRAIL_HYBRID = 2  // Tighter of swing / ATR
  };

enum ENUM_TP_MODE
  {
   TP_LIQUIDITY = 0, // At opposing HTF liquidity pool
   TP_FIXED_RR  = 1  // Fixed Min RR multiple
  };

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "=== Entry Model ==="
input ENUM_ENTRY_MODE InpEntryMode       = MODE_CONSERVATIVE; // Entry mode
input bool            InpUseMidpoint     = false;             // Aggressive: trigger at 50% of POI (not edge)
input bool            InpAllowBuys       = true;              // Allow long trades
input bool            InpAllowSells      = true;              // Allow short trades

input group "=== Timeframes ==="
input ENUM_TIMEFRAMES InpHTF             = PERIOD_H4;         // HTF control timeframe (Filter 1)
input ENUM_TIMEFRAMES InpMTF             = PERIOD_M15;        // Ultra: intermediate CHoCH timeframe
input ENUM_TIMEFRAMES InpLTF             = PERIOD_M1;         // Ultra: execution CHoCH timeframe

input group "=== HTF Structure / A+ Filters ==="
input int             InpHTFBars          = 300;  // HTF bars loaded for analysis
input int             InpMaxOBAge         = 120;  // Max HTF bars back to search for an OB
input int             InpSwingStrength    = 3;    // Fractal strength for HTF structure swings
input int             InpStructLookback   = 40;   // Bars before OB scanned for sweep / BOS swings
input int             InpBOSMaxBars       = 12;   // Bars after OB allowed for the BOS body close
input int             InpRangeBars        = 100;  // Dealing range length in HTF bars (Filter 4)
input int             InpMajorSwingStrength = 5;  // Swing strength for HTF liquidity targets (Filter 5)
input double          InpMinRR            = 3.0;  // Minimum Risk:Reward to opposing liquidity
input bool            InpStrictNearestTarget = true; // F5: NEAREST opposing pool must give Min RR
input int             InpZoneExpiryBars   = 12;   // HTF bars a tapped POI stays active

input group "=== Lower-TF Confirmation (CHoCH) ==="
input int             InpLTFBars          = 300;  // Bars loaded on confirmation TFs
input int             InpLTFSwingStrength = 2;    // Fractal strength for CHoCH swings
input int             InpLTFStructLookback = 60;  // Bars searched for the CHoCH swing
input bool            InpUseLTFOBForSL    = false;// Conservative/Ultra: SL beyond LTF extreme (tighter)

input group "=== Position & Risk ==="
input ulong           InpMagic            = 2424001;           // Magic number
input ENUM_LOT_MODE   InpLotMode          = LOT_RISK_PERCENT;  // Lot sizing mode
input double          InpFixedLot         = 0.10;              // Fixed lot size
input double          InpRiskPercent      = 1.0;               // Risk % per trade
input int             InpMaxSpreadPoints  = 50;                // Max spread in points (0 = off)
input int             InpMaxPositions     = 1;                 // Max simultaneous positions (this EA)
input int             InpSlippagePoints   = 20;                // Max slippage (points)
input string          InpComment          = "Strat_24_A_Plus"; // Order comment

input group "=== Stop-Loss / Take-Profit ==="
input int             InpATRPeriod        = 14;    // ATR period
input double          InpSLBufferATR      = 0.10;  // SL buffer beyond POI (x ATR)
input int             InpSLBufferPoints   = 20;    // SL buffer beyond POI (points)
input ENUM_TP_MODE    InpTPMode           = TP_LIQUIDITY; // Take-profit mode
input int             InpTPBufferPoints   = 10;    // TP placed this many points before liquidity

input group "=== Smart Trailing Stop ==="
input double          InpBE_RR            = 1.0;   // Move SL to break-even at this RR
input int             InpBEBufferPoints   = 10;    // Break-even buffer (points beyond entry)
input bool            InpUseTrailing      = true;  // Trail after break-even
input ENUM_TRAIL_MODE InpTrailMode        = TRAIL_HYBRID; // Trailing method
input double          InpTrailATRMult     = 2.0;   // ATR multiple for ATR trail
input int             InpTrailSwingStrength = 3;   // Swing strength for structure trail
input int             InpTrailBufferPoints = 30;   // Buffer beyond trailing swing (points)
input int             InpTrailStepPoints  = 10;    // Minimum SL improvement per modify (points)

input group "=== Visuals ==="
input bool            InpDrawObjects      = true;            // Draw zones / FVG / EQ
input bool            InpShowDashboard    = true;            // Show Comment() dashboard
input color           InpDemandColor      = C'30,60,120';    // HTF demand zone colour
input color           InpSupplyColor      = C'120,30,40';    // HTF supply zone colour
input color           InpFVGColor         = C'90,90,40';     // FVG colour
input color           InpMTFZoneColor     = C'40,100,60';    // Ultra M15 CHoCH zone colour
input color           InpEQColor          = clrGold;         // 50% equilibrium line colour

//+------------------------------------------------------------------+
//| Structures                                                       |
//+------------------------------------------------------------------+
struct SZone
  {
   bool              valid;     // zone exists and is unmitigated (F1)
   bool              bullish;   // true = demand, false = supply
   double            top;
   double            bottom;
   datetime          obTime;    // OB candle open time
   bool              sweep;     // F2a liquidity sweep
   bool              bos;       // F2b break of structure (body close)
   bool              fvg;       // F3 adjacent unmitigated FVG
   double            fvgTop;
   double            fvgBot;
   datetime          fvgTime;
   bool              tapped;    // price has returned into the POI
   datetime          tapTime;
   bool              traded;    // one trade per POI
  };

struct SStage
  {
   int               stage;     // Ultra: 0 wait MTF CHoCH, 1 wait MTF OB tap, 2 wait LTF CHoCH
   double            zTop;
   double            zBot;
   double            ext;       // MTF swing extreme (invalidation)
   datetime          t0;        // time stage-1 zone was created
   datetime          tapTime;   // time MTF OB was tapped
  };

//+------------------------------------------------------------------+
//| Globals                                                          |
//+------------------------------------------------------------------+
CTrade   trade;
int      g_hAtrHTF = INVALID_HANDLE;
int      g_hAtrLTF = INVALID_HANDLE;
double   g_atrHTF  = 0.0;
double   g_atrLTF  = 0.0;

SZone    g_dem;
SZone    g_sup;
SStage   g_stBuy;
SStage   g_stSell;

datetime g_lastHTF   = 0;
datetime g_lastChart = 0;
datetime g_lastMTF   = 0;
datetime g_lastLTF   = 0;
datetime g_tradedDemOB = 0;
datetime g_tradedSupOB = 0;

double   g_rangeHigh = 0.0;
double   g_rangeLow  = 0.0;
double   g_eq        = 0.0;
double   g_liqHighs[];
double   g_liqLows[];

double   g_trailSwingLow  = 0.0;
double   g_trailSwingHigh = 0.0;

bool     g_fBuy[5];
bool     g_fSell[5];
string   g_lastEvent = "waiting for data";

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(PeriodSeconds(InpHTF) <= PeriodSeconds(_Period))
     {
      PrintFormat("Strat24: HTF (%s) must be higher than chart timeframe (%s).",
                  EnumToString(InpHTF), EnumToString(_Period));
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpEntryMode == MODE_ULTRA_CONSERVATIVE &&
      (PeriodSeconds(InpHTF) <= PeriodSeconds(InpMTF) || PeriodSeconds(InpMTF) <= PeriodSeconds(InpLTF)))
     {
      Print("Strat24: Ultra mode needs HTF > MTF > LTF timeframes.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpMinRR <= 0.0 || InpRiskPercent <= 0.0 || InpFixedLot <= 0.0 || InpSwingStrength < 1 ||
      InpLTFSwingStrength < 1 || InpMajorSwingStrength < 1 || InpTrailSwingStrength < 1)
     {
      Print("Strat24: invalid numeric input (RR, risk, lot or swing strength).");
      return(INIT_PARAMETERS_INCORRECT);
     }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints((ulong)MathMax(0, InpSlippagePoints));
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();

   g_hAtrHTF = iATR(_Symbol, InpHTF, InpATRPeriod);
   g_hAtrLTF = iATR(_Symbol, _Period, InpATRPeriod);
   if(g_hAtrHTF == INVALID_HANDLE || g_hAtrLTF == INVALID_HANDLE)
     {
      Print("Strat24: failed to create ATR handles, error ", GetLastError());
      return(INIT_FAILED);
     }

   ResetZone(g_dem);
   ResetZone(g_sup);
   ResetStage(g_stBuy);
   ResetStage(g_stSell);
   for(int i = 0; i < 5; i++)
     {
      g_fBuy[i]  = false;
      g_fSell[i] = false;
     }
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_hAtrHTF != INVALID_HANDLE)
      IndicatorRelease(g_hAtrHTF);
   if(g_hAtrLTF != INVALID_HANDLE)
      IndicatorRelease(g_hAtrLTF);
   g_hAtrHTF = INVALID_HANDLE;
   g_hAtrLTF = INVALID_HANDLE;
   ObjectsDeleteAll(0, PFX);
   Comment("");
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Expert tick                                                      |
//+------------------------------------------------------------------+
void OnTick()
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk))
      return;

//--- HTF structure (zones, dealing range, liquidity) once per HTF bar
   if(IsNewBar(InpHTF, g_lastHTF))
      if(!UpdateHTF())
         g_lastHTF = 0; // data not ready - retry next tick

//--- chart-TF cache (ATR / swings for trailing)
   bool newChart = IsNewBar(_Period, g_lastChart);
   if(newChart)
      UpdateChartCache();

   bool newMTF = false, newLTF = false;
   if(InpEntryMode == MODE_ULTRA_CONSERVATIVE)
     {
      newMTF = IsNewBar(InpMTF, g_lastMTF);
      newLTF = IsNewBar(InpLTF, g_lastLTF);
     }

//--- 1) smart trade management
   ManagePositions(tk);

//--- 2) tick-level POI tap detection
   CheckTaps(tk);

//--- 3) live filter status
   bool visual = IsVisualContext();
   if(visual)
      ComputeDashboardFilters(tk);

//--- 4) entries
   bool canTrade = SpreadOK(tk) && CountPositions() < InpMaxPositions;
   if(InpAllowBuys)
      TryEntry(g_dem, g_stBuy, true, tk, newChart, newMTF, newLTF, canTrade);
   if(InpAllowSells)
      TryEntry(g_sup, g_stSell, false, tk, newChart, newMTF, newLTF, canTrade);

//--- 5) visuals
   if(visual)
     {
      DrawObjects();
      if(InpShowDashboard)
         Dashboard(tk);
     }
  }

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
void ResetZone(SZone &z)    { ZeroMemory(z); }
void ResetStage(SStage &st) { ZeroMemory(st); }

bool IsVisualContext()
  {
   if(MQLInfoInteger(MQL_TESTER) != 0 && MQLInfoInteger(MQL_VISUAL_MODE) == 0)
      return(false);
   return(true);
  }

bool IsNewBar(const ENUM_TIMEFRAMES tf, datetime &last)
  {
   datetime t = iTime(_Symbol, tf, 0);
   if(t == 0)
      return(false);
   if(t != last)
     {
      last = t;
      return(true);
     }
   return(false);
  }

void PushDouble(double &arr[], const double v)
  {
   int sz = ArraySize(arr);
   ArrayResize(arr, sz + 1);
   arr[sz] = v;
  }

double NormPrice(const double p)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts <= 0.0)
      return(NormalizeDouble(p, _Digits));
   return(NormalizeDouble(MathRound(p / ts) * ts, _Digits));
  }

bool SpreadOK(const MqlTick &tk)
  {
   if(InpMaxSpreadPoints <= 0)
      return(true);
   return((tk.ask - tk.bid) / _Point <= (double)InpMaxSpreadPoints);
  }

int CountPositions()
  {
   int cnt = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      cnt++;
     }
   return(cnt);
  }

//--- fractal swing high: strictly above k newer bars, not exceeded by k older bars
bool IsSwingHigh(const MqlRates &r[], const int i, const int k, const int n)
  {
   if(i - k < 0 || i + k >= n)
      return(false);
   for(int j = 1; j <= k; j++)
     {
      if(r[i - j].high >= r[i].high)
         return(false);
      if(r[i + j].high > r[i].high)
         return(false);
     }
   return(true);
  }

bool IsSwingLow(const MqlRates &r[], const int i, const int k, const int n)
  {
   if(i - k < 0 || i + k >= n)
      return(false);
   for(int j = 1; j <= k; j++)
     {
      if(r[i - j].low <= r[i].low)
         return(false);
      if(r[i + j].low < r[i].low)
         return(false);
     }
   return(true);
  }

//+------------------------------------------------------------------+
//| HTF update: dealing range, liquidity pools, POI zones            |
//+------------------------------------------------------------------+
bool UpdateHTF()
  {
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, InpHTF, 0, InpHTFBars, r);
   if(n < 60)
      return(false);

   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(g_hAtrHTF, 0, 1, 1, buf) != 1)
      return(false);
   g_atrHTF = buf[0];

   ComputeDealingRange(r, n);
   CacheLiquidity(r, n);

   UpdateZoneState(g_dem, g_stBuy, r);
   UpdateZoneState(g_sup, g_stSell, r);

   if(!g_dem.valid || !g_dem.tapped)
      ScanZone(true, r, n, g_dem, g_stBuy);
   if(!g_sup.valid || !g_sup.tapped)
      ScanZone(false, r, n, g_sup, g_stSell);
   return(true);
  }

//--- Filter 4: dealing range from HTF range extremes
void ComputeDealingRange(const MqlRates &r[], const int n)
  {
   int bars = MathMin(InpRangeBars, n);
   double hi = r[0].high, lo = r[0].low;
   for(int i = 1; i < bars; i++)
     {
      if(r[i].high > hi)
         hi = r[i].high;
      if(r[i].low < lo)
         lo = r[i].low;
     }
   g_rangeHigh = hi;
   g_rangeLow  = lo;
   g_eq        = (hi + lo) / 2.0;
  }

//--- Filter 5: unswept major HTF swing highs / lows = liquidity pools
void CacheLiquidity(const MqlRates &r[], const int n)
  {
   ArrayResize(g_liqHighs, 0);
   ArrayResize(g_liqLows, 0);
   int k = InpMajorSwingStrength;
   for(int s = k; s < n - k; s++)
     {
      if(IsSwingHigh(r, s, k, n))
        {
         bool swept = false;
         for(int j = 0; j < s; j++)
            if(r[j].high > r[s].high)
              {
               swept = true;
               break;
              }
         if(!swept)
            PushDouble(g_liqHighs, r[s].high);
        }
      if(IsSwingLow(r, s, k, n))
        {
         bool swept = false;
         for(int j = 0; j < s; j++)
            if(r[j].low < r[s].low)
              {
               swept = true;
               break;
              }
         if(!swept)
            PushDouble(g_liqLows, r[s].low);
        }
     }
//--- dealing-range extremes are always resting liquidity
   PushDouble(g_liqHighs, g_rangeHigh);
   PushDouble(g_liqLows, g_rangeLow);
  }

//--- keep tapped zones alive, invalidate broken / expired / traded ones
void UpdateZoneState(SZone &z, SStage &st, const MqlRates &r[])
  {
   if(!z.valid)
      return;
   if(z.traded)
     {
      ResetZone(z);
      ResetStage(st);
      return;
     }
   bool broken = z.bullish ? (r[1].close < z.bottom) : (r[1].close > z.top);
   if(broken)
     {
      g_lastEvent = StringFormat("%s POI invalidated (HTF close through) %s",
                                 z.bullish ? "Demand" : "Supply", TimeToString(r[1].time));
      ResetZone(z);
      ResetStage(st);
      return;
     }
   if(!z.tapped)
     {
      bool touched = z.bullish ? (r[1].low <= z.top) : (r[1].high >= z.bottom);
      if(touched)
        {
         z.tapped  = true;
         z.tapTime = r[1].time;
        }
     }
   if(z.tapped)
     {
      int sh = iBarShift(_Symbol, InpHTF, z.tapTime, false);
      if(sh > InpZoneExpiryBars)
        {
         g_lastEvent = StringFormat("%s POI expired", z.bullish ? "Demand" : "Supply");
         ResetZone(z);
         ResetStage(st);
        }
     }
  }

//+------------------------------------------------------------------+
//| Scan HTF for the newest fresh OB (F1) and grade F2 / F3          |
//+------------------------------------------------------------------+
void ScanZone(const bool bull, const MqlRates &r[], const int n, SZone &out, SStage &st)
  {
   int k = InpSwingStrength;
   SZone disp;
   SZone best;
   ResetZone(disp);
   ResetZone(best);
   bool haveDisp = false, haveBest = false;
   datetime tradedOB = bull ? g_tradedDemOB : g_tradedSupOB;
   int maxI = MathMin(InpMaxOBAge, n - k - 3);

   for(int i = 3; i <= maxI; i++)
     {
      //--- OB candidate: last opposite candle before a displacement candle
      bool opp = bull ? (r[i].close < r[i].open) : (r[i].close > r[i].open);
      if(!opp)
         continue;
      bool displacement = bull ? (r[i - 1].close > r[i].high) : (r[i - 1].close < r[i].low);
      if(!displacement)
         continue;
      if(r[i].time == tradedOB)
         continue;

      double top = bull ? r[i].high : MathMax(r[i].high, r[i - 1].high);
      double bot = bull ? MathMin(r[i].low, r[i - 1].low) : r[i].low;

      //--- F1 freshness: no closed HTF bar has returned into the zone
      bool fresh = true;
      for(int j = i - 2; j >= 1; j--)
        {
         if(bull ? (r[j].low <= top) : (r[j].high >= bot))
           {
            fresh = false;
            break;
           }
        }
      if(!fresh)
         continue;

      int sMax = MathMin(n - k - 1, i + InpStructLookback);

      //--- F2a liquidity sweep: OB wick ran a prior swing that was still intact
      bool sweep = false;
      for(int s = i + 1; s <= sMax && !sweep; s++)
        {
         if(bull)
           {
            if(!IsSwingLow(r, s, k, n) || bot >= r[s].low)
               continue;
            bool takenEarlier = false;
            for(int j = s - 1; j > i; j--)
               if(r[j].low < r[s].low)
                 {
                  takenEarlier = true;
                  break;
                 }
            if(!takenEarlier)
               sweep = true;
           }
         else
           {
            if(!IsSwingHigh(r, s, k, n) || top <= r[s].high)
               continue;
            bool takenEarlier = false;
            for(int j = s - 1; j > i; j--)
               if(r[j].high > r[s].high)
                 {
                  takenEarlier = true;
                  break;
                 }
            if(!takenEarlier)
               sweep = true;
           }
        }

      //--- F2b BOS: body close beyond the most recent opposing structure swing
      bool bos = false;
      for(int h = i + 1; h <= sMax; h++)
        {
         bool isSwing = bull ? IsSwingHigh(r, h, k, n) : IsSwingLow(r, h, k, n);
         if(!isSwing)
            continue;
         double lvl  = bull ? r[h].high : r[h].low;
         int    bMin = MathMax(1, i - InpBOSMaxBars);
         for(int b = i - 1; b >= bMin; b--)
           {
            if(bull ? (r[b].close > lvl) : (r[b].close < lvl))
              {
               bos = true;
               break;
              }
           }
         break; // only the most recent structural swing counts
        }

      //--- F3 FVG adjacent to OB: bull High[f+2] < Low[f], bear Low[f+2] > High[f]
      bool     fvg = false;
      double   fT = 0.0, fB = 0.0;
      datetime fTime = 0;
      for(int f = i - 1; f >= MathMax(1, i - 3) && !fvg; f--)
        {
         bool   gap  = false;
         double gTop = 0.0, gBot = 0.0;
         if(bull)
           {
            gap  = (r[f + 2].high < r[f].low);
            gBot = r[f + 2].high;
            gTop = r[f].low;
           }
         else
           {
            gap  = (r[f + 2].low > r[f].high);
            gTop = r[f + 2].low;
            gBot = r[f].high;
           }
         if(!gap)
            continue;
         //--- unmitigated = no candle BODY has closed through the whole gap
         bool mitigated = false;
         for(int j = f - 1; j >= 1; j--)
           {
            if(bull ? (r[j].close < gBot) : (r[j].close > gTop))
              {
               mitigated = true;
               break;
              }
           }
         if(mitigated)
            continue;
         fvg   = true;
         fT    = gTop;
         fB    = gBot;
         fTime = r[f + 1].time;
        }

      SZone z;
      ResetZone(z);
      z.valid   = true;
      z.bullish = bull;
      z.top     = top;
      z.bottom  = bot;
      z.obTime  = r[i].time;
      z.sweep   = sweep;
      z.bos     = bos;
      z.fvg     = fvg;
      z.fvgTop  = fT;
      z.fvgBot  = fB;
      z.fvgTime = fTime;

      if(!haveDisp)
        {
         disp     = z;
         haveDisp = true;
        }
      if(sweep && bos && fvg)
        {
         best     = z;
         haveBest = true;
         break; // newest full A+ structure wins
        }
     }

   SZone chosen;
   ResetZone(chosen);
   if(haveBest)
      chosen = best;
   else
      if(haveDisp)
         chosen = disp;

   if(chosen.valid != out.valid || chosen.obTime != out.obTime)
     {
      ResetStage(st);
      if(chosen.valid)
         g_lastEvent = StringFormat("New %s POI (OB %s)%s", bull ? "Demand" : "Supply",
                                    TimeToString(chosen.obTime), haveBest ? " A+ structure" : "");
     }
   out = chosen;
  }

//+------------------------------------------------------------------+
//| Tick-level tap of HTF POI                                        |
//+------------------------------------------------------------------+
void CheckTaps(const MqlTick &tk)
  {
   if(g_dem.valid && !g_dem.tapped && tk.bid <= g_dem.top)
     {
      g_dem.tapped  = true;
      g_dem.tapTime = tk.time;
      g_lastEvent   = "Demand POI tapped " + TimeToString(tk.time);
     }
   if(g_sup.valid && !g_sup.tapped && tk.bid >= g_sup.bottom)
     {
      g_sup.tapped  = true;
      g_sup.tapTime = tk.time;
      g_lastEvent   = "Supply POI tapped " + TimeToString(tk.time);
     }
  }

//+------------------------------------------------------------------+
//| Change of Character on any timeframe since a given time          |
//|  bull: after the lowest low since 'since', the bar just closed   |
//|  is the FIRST body close above the last swing high before it.    |
//|  The newest opposing candle before the break = new LTF OB.       |
//+------------------------------------------------------------------+
bool DetectCHoCH(const ENUM_TIMEFRAMES tf, const bool bull, const datetime since,
                 double &obLo, double &obHi, double &extreme)
  {
   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, tf, 0, InpLTFBars, r);
   int k = InpLTFSwingStrength;
   if(n < 2 * k + 10)
      return(false);

   int idxSince = iBarShift(_Symbol, tf, since, false);
   if(idxSince < 2)
      return(false);
   if(idxSince > n - k - 3)
      idxSince = n - k - 3;

//--- extreme of the move into the POI (closed bars only)
   int L = 1;
   for(int j = 2; j <= idxSince; j++)
     {
      if(bull ? (r[j].low < r[L].low) : (r[j].high > r[L].high))
         L = j;
     }
   if(L < 2)
      return(false);

//--- last opposing swing before that extreme
   int sMax = MathMin(n - k - 1, L + InpLTFStructLookback);
   int h = -1;
   for(int s = L + 1; s <= sMax; s++)
     {
      if(bull ? IsSwingHigh(r, s, k, n) : IsSwingLow(r, s, k, n))
        {
         h = s;
         break;
        }
     }
   if(h < 0)
      return(false);
   double lvl = bull ? r[h].high : r[h].low;

//--- bar 1 must be the first body close through that level
   if(bull ? (r[1].close <= lvl) : (r[1].close >= lvl))
      return(false);
   for(int j = 2; j < L; j++)
      if(bull ? (r[j].close > lvl) : (r[j].close < lvl))
         return(false);

//--- new LTF order block: newest opposing candle before the break
   int ob = -1;
   int jMax = MathMin(n - 1, L + 5);
   for(int j = 2; j <= jMax; j++)
     {
      if(bull ? (r[j].close < r[j].open) : (r[j].close > r[j].open))
        {
         ob = j;
         break;
        }
     }
   if(ob < 0)
      return(false);

   obLo    = r[ob].low;
   obHi    = r[ob].high;
   extreme = bull ? r[L].low : r[L].high;
   return(true);
  }

//+------------------------------------------------------------------+
//| Ultra-conservative state machine                                 |
//+------------------------------------------------------------------+
bool UltraStep(SZone &z, SStage &st, const bool bull, const MqlTick &tk,
               const bool newMTF, const bool newLTF, double &ext)
  {
   if(!z.tapped)
     {
      st.stage = 0;
      return(false);
     }
   double lo = 0.0, hi = 0.0, ex = 0.0;

//--- stage 0: wait for M15 CHoCH after HTF POI tap
   if(st.stage == 0)
     {
      if(newMTF && DetectCHoCH(InpMTF, bull, z.tapTime, lo, hi, ex))
        {
         st.stage   = 1;
         st.zTop    = hi;
         st.zBot    = lo;
         st.ext     = ex;
         st.t0      = tk.time;
         st.tapTime = 0;
         g_lastEvent = StringFormat("%s: %s CHoCH confirmed, waiting for MTF OB tap",
                                    bull ? "BUY" : "SELL", EnumToString(InpMTF));
        }
      return(false);
     }

//--- MTF structure failed -> start over
   bool failed = bull ? (tk.bid < st.ext) : (tk.bid > st.ext);
   if(failed)
     {
      ResetStage(st);
      g_lastEvent = StringFormat("%s: MTF CHoCH failed, reset", bull ? "BUY" : "SELL");
      return(false);
     }

//--- stage 1: wait for tap of the M15 CHoCH order block
   if(st.stage == 1)
     {
      bool tap = bull ? (tk.bid <= st.zTop) : (tk.bid >= st.zBot);
      if(tap)
        {
         st.stage   = 2;
         st.tapTime = tk.time;
         g_lastEvent = StringFormat("%s: MTF OB tapped, waiting for %s CHoCH",
                                    bull ? "BUY" : "SELL", EnumToString(InpLTF));
        }
      return(false);
     }

//--- stage 2: execution-TF CHoCH fires the order
   if(st.stage == 2 && newLTF && DetectCHoCH(InpLTF, bull, st.tapTime, lo, hi, ex))
     {
      ext = ex;
      return(true);
     }
   return(false);
  }

//+------------------------------------------------------------------+
//| Entry evaluation per direction                                   |
//+------------------------------------------------------------------+
void TryEntry(SZone &z, SStage &st, const bool bull, const MqlTick &tk,
              const bool newChart, const bool newMTF, const bool newLTF, const bool canTrade)
  {
   if(!z.valid || z.traded)
     {
      if(st.stage != 0)
         ResetStage(st);
      return;
     }

   bool   trigger = false;
   bool   ltfSL   = false;
   double slBase  = bull ? z.bottom : z.top;
   double lo = 0.0, hi = 0.0, ext = 0.0;

   switch(InpEntryMode)
     {
      case MODE_AGGRESSIVE:
        {
         double lvl = InpUseMidpoint ? (z.top + z.bottom) / 2.0 : (bull ? z.top : z.bottom);
         trigger = bull ? (tk.bid <= lvl && tk.bid > z.bottom)
                        : (tk.bid >= lvl && tk.bid < z.top);
         break;
        }
      case MODE_CONSERVATIVE:
        {
         if(newChart && z.tapped && DetectCHoCH(_Period, bull, z.tapTime, lo, hi, ext))
           {
            trigger = true;
            g_lastEvent = StringFormat("%s: chart-TF CHoCH + LTF OB confirmed", bull ? "BUY" : "SELL");
            if(InpUseLTFOBForSL)
              {
               slBase = ext;
               ltfSL  = true;
              }
           }
         break;
        }
      case MODE_ULTRA_CONSERVATIVE:
        {
         trigger = UltraStep(z, st, bull, tk, newMTF, newLTF, ext);
         if(trigger && InpUseLTFOBForSL)
           {
            slBase = ext;
            ltfSL  = true;
           }
         break;
        }
     }

   if(!trigger || !canTrade)
      return;

//--- POI must still be intact at the trigger moment
   if(bull ? (tk.bid <= z.bottom) : (tk.bid >= z.top))
      return;

   double entry  = bull ? tk.ask : tk.bid;
   double atrRef = ltfSL ? g_atrLTF : g_atrHTF;
   double buffer = InpSLBufferPoints * _Point + InpSLBufferATR * atrRef;
   double sl     = bull ? slBase - buffer : slBase + buffer;
   double tp     = 0.0;
   bool   f[5];

   if(!EvaluateFilters(z, bull, entry, sl, tp, f))
     {
      if(InpEntryMode != MODE_AGGRESSIVE)
         PrintFormat("Strat24 %s trigger rejected | F1:%s F2:%s F3:%s F4:%s F5:%s",
                     bull ? "BUY" : "SELL", PF(f[0]), PF(f[1]), PF(f[2]), PF(f[3]), PF(f[4]));
      return;
     }

   if(OpenTrade(bull, entry, sl, tp))
     {
      z.traded = true;
      if(bull)
         g_tradedDemOB = z.obTime;
      else
         g_tradedSupOB = z.obTime;
      ResetStage(st);
      g_lastEvent = StringFormat("%s executed @ %s", bull ? "BUY" : "SELL", DoubleToString(entry, _Digits));
     }
  }

//+------------------------------------------------------------------+
//| The 5 A+ filters                                                 |
//+------------------------------------------------------------------+
bool EvaluateFilters(const SZone &z, const bool bull, const double entry, const double sl,
                     double &tp, bool &f[])
  {
   f[0] = z.valid;                              // F1 fresh HTF POI
   f[1] = z.valid && z.sweep && z.bos;          // F2 sweep + BOS
   f[2] = z.valid && z.fvg;                     // F3 FVG
   f[3] = (g_eq > 0.0) && (bull ? entry < g_eq : entry > g_eq); // F4 discount / premium
   double target = 0.0;
   f[4] = FindLiquidityTarget(bull, entry, sl, target);         // F5 clear HTF target

   tp = 0.0;
   if(f[4])
     {
      double risk = MathAbs(entry - sl);
      if(InpTPMode == TP_FIXED_RR)
         tp = bull ? entry + InpMinRR * risk : entry - InpMinRR * risk;
      else
         tp = bull ? target - InpTPBufferPoints * _Point : target + InpTPBufferPoints * _Point;
     }
   return(f[0] && f[1] && f[2] && f[3] && f[4]);
  }

bool FindLiquidityTarget(const bool bull, const double entry, const double sl, double &target)
  {
   double risk = bull ? entry - sl : sl - entry;
   if(risk <= 0.0)
      return(false);
   double need = InpMinRR * risk + InpTPBufferPoints * _Point;
   int    cnt  = bull ? ArraySize(g_liqHighs) : ArraySize(g_liqLows);

   bool   found    = false;
   double bestDist = 0.0;
   for(int i = 0; i < cnt; i++)
     {
      double lv   = bull ? g_liqHighs[i] : g_liqLows[i];
      double dist = bull ? lv - entry : entry - lv;
      if(dist <= 0.0)
         continue;
      if(!InpStrictNearestTarget && dist < need)
         continue; // relaxed: skip pools that are too close
      if(!found || dist < bestDist)
        {
         bestDist = dist;
         target   = lv;
         found    = true;
        }
     }
   if(!found)
      return(false);
   return(bestDist >= need);
  }

//+------------------------------------------------------------------+
//| Order execution                                                  |
//+------------------------------------------------------------------+
bool OpenTrade(const bool bull, const double entry, double sl, double tp)
  {
   int    stopsLvl = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDist  = (stopsLvl + 1) * _Point;
   if(bull)
     {
      if(entry - sl < minDist)
         sl = entry - minDist;
      if(tp - entry < minDist)
         return(false);
     }
   else
     {
      if(sl - entry < minDist)
         sl = entry + minDist;
      if(entry - tp < minDist)
         return(false);
     }
   sl = NormPrice(sl);
   tp = NormPrice(tp);

   double lots = CalcLots(bull, entry, MathAbs(entry - sl));
   if(lots <= 0.0)
      return(false);

   bool ok = bull ? trade.Buy(lots, _Symbol, 0.0, sl, tp, InpComment)
                  : trade.Sell(lots, _Symbol, 0.0, sl, tp, InpComment);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     {
      PrintFormat("Strat24 %s failed: retcode %u (%s)", bull ? "BUY" : "SELL", rc,
                  trade.ResultRetcodeDescription());
      return(false);
     }
   PrintFormat("Strat24 %s %.2f lots | entry %s SL %s TP %s | mode %s", bull ? "BUY" : "SELL", lots,
               DoubleToString(trade.ResultPrice(), _Digits), DoubleToString(sl, _Digits),
               DoubleToString(tp, _Digits), ModeName());
   return(true);
  }

double CalcLots(const bool bull, const double entry, const double slDist)
  {
   double vMin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vMax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(vStep <= 0.0)
      vStep = 0.01;

   double lots = InpFixedLot;
   if(InpLotMode == LOT_RISK_PERCENT)
     {
      double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
      if(tv <= 0.0)
         tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      if(tv <= 0.0 || ts <= 0.0 || slDist <= 0.0)
         return(0.0);
      double riskMoney  = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0;
      double lossPerLot = slDist / ts * tv;
      if(lossPerLot <= 0.0)
         return(0.0);
      lots = riskMoney / lossPerLot;
     }

   lots = MathFloor(lots / vStep) * vStep;
   if(lots < vMin)
     {
      if(InpLotMode == LOT_RISK_PERCENT)
        {
         Print("Strat24: risk-based lot below broker minimum - trade skipped.");
         return(0.0);
        }
      lots = vMin;
     }
   if(lots > vMax)
      lots = vMax;

   int    vd = 0;
   double s  = vStep;
   while(vd < 8 && MathAbs(s - MathRound(s)) > 1e-9)
     {
      s *= 10.0;
      vd++;
     }
   lots = NormalizeDouble(lots, vd);

   double margin = 0.0;
   ENUM_ORDER_TYPE ot = bull ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(OrderCalcMargin(ot, _Symbol, lots, entry, margin) &&
      margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     {
      Print("Strat24: not enough free margin - trade skipped.");
      return(0.0);
     }
   return(lots);
  }

//+------------------------------------------------------------------+
//| Smart trade management: 1R break-even + structure/ATR trailing   |
//+------------------------------------------------------------------+
void UpdateChartCache()
  {
   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(g_hAtrLTF, 0, 1, 1, buf) == 1)
      g_atrLTF = buf[0];

   MqlRates r[];
   ArraySetAsSeries(r, true);
   int n = CopyRates(_Symbol, _Period, 0, 150, r);
   int k = InpTrailSwingStrength;
   g_trailSwingLow  = 0.0;
   g_trailSwingHigh = 0.0;
   for(int s = k + 1; s < n - k; s++)
     {
      if(g_trailSwingLow == 0.0 && IsSwingLow(r, s, k, n))
         g_trailSwingLow = r[s].low;
      if(g_trailSwingHigh == 0.0 && IsSwingHigh(r, s, k, n))
         g_trailSwingHigh = r[s].high;
      if(g_trailSwingLow > 0.0 && g_trailSwingHigh > 0.0)
         break;
     }
  }

double TrailCandidate(const bool isBuy, const double px)
  {
   double buf  = InpTrailBufferPoints * _Point;
   double atrC = 0.0, swC = 0.0;
   if(g_atrLTF > 0.0)
      atrC = isBuy ? px - InpTrailATRMult * g_atrLTF : px + InpTrailATRMult * g_atrLTF;
   if(isBuy && g_trailSwingLow > 0.0 && g_trailSwingLow < px)
      swC = g_trailSwingLow - buf;
   if(!isBuy && g_trailSwingHigh > 0.0 && g_trailSwingHigh > px)
      swC = g_trailSwingHigh + buf;

   if(InpTrailMode == TRAIL_ATR)
      return(atrC);
   if(InpTrailMode == TRAIL_SWING)
      return(swC);
//--- hybrid: tighter of the two
   if(atrC == 0.0)
      return(swC);
   if(swC == 0.0)
      return(atrC);
   return(isBuy ? MathMax(atrC, swC) : MathMin(atrC, swC));
  }

void ManagePositions(const MqlTick &tk)
  {
   int    stopsLvl = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDist  = (stopsLvl + 1) * _Point;
   double step     = InpTrailStepPoints * _Point;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      bool   isBuy = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double open  = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl    = PositionGetDouble(POSITION_SL);
      double tp    = PositionGetDouble(POSITION_TP);
      if(sl <= 0.0)
         continue;

      double newSL = sl;
      if(isBuy)
        {
         double px = tk.bid;
         if(sl < open)
           {
            //--- phase 1: initial SL still in place -> break-even at 1R
            double risk = open - sl;
            if(px - open >= InpBE_RR * risk)
               newSL = open + InpBEBufferPoints * _Point;
           }
         else
            if(InpUseTrailing)
              {
               //--- phase 2: trail behind structure / ATR
               double cand = TrailCandidate(true, px);
               if(cand > sl + step)
                  newSL = cand;
              }
         newSL = NormPrice(newSL);
         if(newSL > sl + _Point * 0.5 && px - newSL >= minDist)
           {
            if(!trade.PositionModify(ticket, newSL, tp))
               PrintFormat("Strat24 modify #%I64u failed: %u", ticket, trade.ResultRetcode());
           }
        }
      else
        {
         double px = tk.ask;
         if(sl > open)
           {
            double risk = sl - open;
            if(open - px >= InpBE_RR * risk)
               newSL = open - InpBEBufferPoints * _Point;
           }
         else
            if(InpUseTrailing)
              {
               double cand = TrailCandidate(false, px);
               if(cand > 0.0 && cand < sl - step)
                  newSL = cand;
              }
         newSL = NormPrice(newSL);
         if(newSL < sl - _Point * 0.5 && newSL - px >= minDist)
           {
            if(!trade.PositionModify(ticket, newSL, tp))
               PrintFormat("Strat24 modify #%I64u failed: %u", ticket, trade.ResultRetcode());
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Dashboard & drawing                                              |
//+------------------------------------------------------------------+
string PF(const bool b) { return(b ? "PASS" : "----"); }

string ModeName()
  {
   if(InpEntryMode == MODE_AGGRESSIVE)
      return("AGGRESSIVE");
   if(InpEntryMode == MODE_CONSERVATIVE)
      return("CONSERVATIVE");
   return("ULTRA-CONSERVATIVE");
  }

void ComputeDashboardFilters(const MqlTick &tk)
  {
   double tp  = 0.0;
   double buf = InpSLBufferPoints * _Point + InpSLBufferATR * g_atrHTF;
   if(g_dem.valid)
      EvaluateFilters(g_dem, true, tk.ask, g_dem.bottom - buf, tp, g_fBuy);
   else
      for(int i = 0; i < 5; i++)
         g_fBuy[i] = false;

   if(g_sup.valid)
      EvaluateFilters(g_sup, false, tk.bid, g_sup.top + buf, tp, g_fSell);
   else
      for(int i = 0; i < 5; i++)
         g_fSell[i] = false;
  }

string ZoneLine(const string name, const SZone &z, const bool &f[], const SStage &st)
  {
   string s = name + ": ";
   if(!z.valid)
      return(s + "no fresh POI\n");
   s += StringFormat("%s - %s %s%s\n", DoubleToString(z.bottom, _Digits), DoubleToString(z.top, _Digits),
                     z.tapped ? "[TAPPED]" : "[waiting tap]",
                     InpEntryMode == MODE_ULTRA_CONSERVATIVE ? StringFormat(" stage %d/2", st.stage) : "");
   s += StringFormat("   F1 HTF POI:%s  F2 Sweep+BOS:%s  F3 FVG:%s  F4 Prem/Disc:%s  F5 Target>=%.1fR:%s\n",
                     PF(f[0]), PF(f[1]), PF(f[2]), PF(f[3]), InpMinRR, PF(f[4]));
   return(s);
  }

void Dashboard(const MqlTick &tk)
  {
   string s = "=== Strategy #24 | Smart Risk 5-Filter A+ (EDUCATIONAL) ===\n";
   s += StringFormat("Mode: %s | HTF: %s | Spread: %.0f pts %s | Positions: %d\n",
                     ModeName(), EnumToString(InpHTF), (tk.ask - tk.bid) / _Point,
                     SpreadOK(tk) ? "OK" : "HIGH", CountPositions());
   s += StringFormat("Dealing range: %s - %s | EQ 50%%: %s | Price is in %s\n",
                     DoubleToString(g_rangeLow, _Digits), DoubleToString(g_rangeHigh, _Digits),
                     DoubleToString(g_eq, _Digits),
                     g_eq <= 0.0 ? "-" : (tk.bid < g_eq ? "DISCOUNT" : "PREMIUM"));
   s += ZoneLine("BUY  / Demand", g_dem, g_fBuy, g_stBuy);
   s += ZoneLine("SELL / Supply", g_sup, g_fSell, g_stSell);
   s += "Last event: " + g_lastEvent;
   Comment(s);
  }

void DrawRect(const string name, const datetime t1, const double p1,
              const datetime t2, const double p2, const color c)
  {
   if(ObjectFind(0, name) < 0)
     {
      if(!ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2))
         return;
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, name, OBJPROP_COLOR, c);
   ObjectMove(0, name, 0, t1, p1);
   ObjectMove(0, name, 1, t2, p2);
  }

void DrawHLine(const string name, const double price, const color c, const ENUM_LINE_STYLE style)
  {
   if(ObjectFind(0, name) < 0)
     {
      if(!ObjectCreate(0, name, OBJ_HLINE, 0, 0, price))
         return;
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetString(0, name, OBJPROP_TEXT, "50% Equilibrium");
     }
   ObjectSetInteger(0, name, OBJPROP_COLOR, c);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectMove(0, name, 0, 0, price);
  }

void DrawZone(const string tag, const SZone &z, const color c, const datetime tEnd)
  {
   string nz = PFX + tag + "_POI";
   string nf = PFX + tag + "_FVG";
   if(!z.valid)
     {
      ObjectDelete(0, nz);
      ObjectDelete(0, nf);
      return;
     }
   DrawRect(nz, z.obTime, z.top, tEnd, z.bottom, c);
   if(z.fvg)
      DrawRect(nf, z.fvgTime, z.fvgTop, tEnd, z.fvgBot, InpFVGColor);
   else
      ObjectDelete(0, nf);
  }

void DrawStage(const string tag, const SStage &st, const datetime tEnd)
  {
   string name = PFX + tag + "_MTF";
   if(st.stage < 1)
     {
      ObjectDelete(0, name);
      return;
     }
   DrawRect(name, st.t0 - PeriodSeconds(InpMTF) * 5, st.zTop, tEnd, st.zBot, InpMTFZoneColor);
  }

void DrawObjects()
  {
   if(!InpDrawObjects)
      return;
   datetime tEnd = TimeCurrent() + PeriodSeconds(InpHTF) * 3;
   DrawZone("DEM", g_dem, InpDemandColor, tEnd);
   DrawZone("SUP", g_sup, InpSupplyColor, tEnd);
   if(g_eq > 0.0)
      DrawHLine(PFX + "EQ", g_eq, InpEQColor, STYLE_DASH);
   DrawStage("BUY", g_stBuy, tEnd);
   DrawStage("SELL", g_stSell, tEnd);
  }
//+------------------------------------------------------------------+
