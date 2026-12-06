//+------------------------------------------------------------------+
//|                                             M1PureScalperEA.mq5  |
//|        1-Minute Pure Scalping EA - 4 A+ M1 triggers (OR logic)   |
//|                                                                  |
//|  EDUCATIONAL USE ONLY - for Strategy Tester learning and         |
//|  backtesting. Not financial advice. No profitability implied.    |
//+------------------------------------------------------------------+
//|  Triggers (any enabled one fires = Setup1 || Setup2 || ...):     |
//|   #1 HTF POI tap (M15/M5 OB or FVG) + M1 Inverse FVG flip        |
//|   #2 M1 liquidity sweep (15-bar swing / EQH-EQL) + CISD          |
//|   #3 M1 Impulse -> tight Range -> Sweep -> Expansion (IRS)       |
//|   #4 M1 tick-volume surge + Engulfing/Marubozu at S/R/VWAP/EMA   |
//|  Risk engine: spread + slippage guard, FOK/IOC auto filling,     |
//|  structural micro SL, 0.8R break-even + commission buffer,       |
//|  tick-by-tick M1 candle / 0.5x ATR micro trail, 1:2-1:3 TP,      |
//|  killzone sessions, cooldown, 1 trade at a time, daily cap.      |
//|  Signals are evaluated on M1 data whatever the chart timeframe;  |
//|  attach to an M1 chart for best visuals.                         |
//+------------------------------------------------------------------+
#property copyright   "M1 Pure Scalper - Educational"
#property version     "1.00"
#property description "M1 pure scalping EA with 4 OR-combined A+ triggers and micro risk engine."
#property description "Educational / Strategy Tester use only. Not financial advice."

#include <Trade\Trade.mqh>

#define PFX "M1PS_"

//+------------------------------------------------------------------+
//| Enumerations                                                     |
//+------------------------------------------------------------------+
enum ENUM_LOT_MODE
  {
   LOT_FIXED        = 0, // Fixed lot
   LOT_RISK_PERCENT = 1  // Risk % of balance (from SL distance)
  };

enum ENUM_MICRO_TRAIL
  {
   MTRAIL_CANDLE = 0, // Behind last closed M1 candle low/high
   MTRAIL_ATR    = 1, // ATR(14) multiple
   MTRAIL_HYBRID = 2  // Tighter of candle / ATR
  };

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "=== M1 Scalping Risk ==="
input ulong            InpMagic              = 1010001;          // Magic number
input ENUM_LOT_MODE    InpLotMode            = LOT_RISK_PERCENT; // Lot sizing mode
input double           InpFixedLot           = 0.01;             // Fixed lot
input double           InpRiskPercent        = 0.5;              // Risk % per trade
input double           InpTargetRR           = 2.0;              // Take-profit RR (1:2 - 1:3)
input int              InpATRPeriod          = 14;               // ATR period (M1)
input double           InpSLBufferATR        = 0.10;             // SL buffer beyond wick (x ATR)
input int              InpSLBufferPoints     = 5;                // SL buffer beyond wick (points)
input int              InpMinSLPoints        = 30;               // Minimum SL distance (points)
input int              InpMaxSLPoints        = 400;              // Maximum SL distance (points) - skip if wider
input double           InpBE_R               = 0.8;              // Break-even trigger (R multiple, 0.8-1.0)
input int              InpBECommissionPoints = 10;               // BE + commission buffer (points)
input bool             InpUseMicroTrail      = true;             // Micro trail after break-even
input ENUM_MICRO_TRAIL InpTrailMode          = MTRAIL_HYBRID;    // Micro trail method
input double           InpTrailATRMult       = 0.8;              // Trail distance (x ATR) - 0.5 = very tight
input int              InpTrailCandleBuffer  = 5;                // Buffer beyond M1 candle (points)
input int              InpTrailStepPoints    = 3;                // Min SL improvement per modify (points)
input int              InpMaxHoldMinutes     = 0;                // Close if not at BE after N min (0 = off)
input string           InpComment            = "M1_Pure_Scalper";// Order comment

input group "=== No-SL Smart Trail + Recovery Hedge ==="
input bool             InpHedgeMode          = true;  // ON: no SL/TP, smart trailing + recovery hedge basket
input double           InpBaseLot            = 0.01;  // Lot size of the first (signal) trade
input bool             InpSmartHedgeLot      = true;  // Smart lot: size each hedge so the basket hits target at the exit
input double           InpRecoveryExitWidth  = 2.0;   // Smart lot: exit distance beyond zone edge (x zone width)
input double           InpHedgeLotMultiplier = 1.5;   // Hedge lot = previous lot x this (if smart lot OFF)
input double           InpHedgeFixedLot      = 0.0;   // >0 = every hedge uses this fixed lot instead
input bool             InpStepFromSignal     = true;  // Hedge zone width = signal's structural SL distance
input double           InpHedgeStepATR       = 1.0;   // Minimum hedge zone width (x M1 ATR)
input double           InpBasketTargetMoney  = 0.0;   // Basket profit target in money (0 = auto)
input double           InpBasketTargetR      = 1.0;   // Auto target = base lot profit over N zone widths
input double           InpBasketGivebackPct  = 30.0;  // Smart basket trail: close after giving back X% of peak (0 = close at target)
input int              InpMaxHedgeLevels     = 8;     // Max hedge orders per basket (0 = unlimited)
input double           InpMaxTotalLots       = 0.0;   // Max total basket lots (0 = no cap)
input double           InpBasketMaxLossPct   = 0.0;   // Emergency: close basket at X% equity loss (0 = off)

input group "=== Smart Profit Booking ==="
input bool             InpUsePartialBook     = true;  // Single trade: book part of the lot when BE triggers
input double           InpPartialBookPct     = 50.0;  // % of lot booked at BE (needs lot >= 2x min lot)
input bool             InpUsePairClose       = true;  // Basket: close best winner + worst loser together when net > 0
input bool             InpUsePartialPair     = true;  // Basket: if winner can't cover the loser, close loser in PARTS
input double           InpPairMinNetMoney    = 0.0;   // Min net profit per pair close (0 = auto 25% of basket target)
input double           InpPairMinWinnerMult  = 2.0;   // Winner must be >= this x min net before pairing (anti-churn)

input group "=== Any-Symbol Auto Scaling ==="
input bool             InpAutoScale          = true;  // Scale all point inputs by M1 ATR (works on any symbol/digits)
input double           InpAutoMinSL_ATR      = 0.5;   // Auto: min SL (x ATR)
input double           InpAutoMaxSL_ATR      = 4.0;   // Auto: max SL (x ATR) - skip if wider
input double           InpAutoSlip_ATR       = 0.15;  // Auto: max slippage (x ATR)
input double           InpAutoBE_ATR         = 0.10;  // Auto: BE + commission buffer (x ATR)
input double           InpAutoEQTol_ATR      = 0.10;  // Auto: equal highs/lows tolerance (x ATR)

input group "=== Max Drawdown Guard ==="
input double           InpMaxDDPct           = 30.0;  // Max DD %: equity X% below peak -> close all + stop (0 = off)
input double           InpMaxDDMoney         = 0.0;   // Max DD in money (0 = off), whichever hits first
input bool             InpDDResumeNextDay    = true;  // Resume trading next day (false = stay stopped till EA reload)

input group "=== Spread & Session ==="
input bool             InpAutoSpread         = true;  // Auto max spread by symbol class (Gold/Silver/FX/Index)
input int              InpMaxSpreadPoints    = 25;    // Manual max spread (points) if auto OFF (0 = no limit)
input int              InpMaxSlippagePoints  = 10;    // Max slippage (points)
input bool             InpCloseOnExcessSlip  = true;  // Close immediately if fill slipped > max
input bool             InpUseSessionFilter   = true;  // Trade only in killzones
input int              InpLondonStartGMT     = 7;     // London killzone start (GMT hour)
input int              InpLondonEndGMT       = 10;    // London killzone end (GMT hour)
input int              InpNYStartGMT         = 12;    // New York killzone start (GMT hour)
input int              InpNYEndGMT           = 15;    // New York killzone end (GMT hour)
input bool             InpAutoGMTOffset      = true;  // Auto-detect broker GMT offset (live/demo only)
input int              InpServerGMTOffset    = 2;     // Broker server GMT offset (used in Tester / if auto OFF)
input bool             InpAutoSwitchToM1     = true;  // Switch chart to M1 automatically (not in Tester)
input bool             InpCrypto24x7         = true;  // Crypto (BTC/ETH...): ignore killzone filter (24/7 market)
input double           InpCryptoSpreadATR    = 0.35;  // Crypto auto max spread (x M1 ATR)
input double           InpOtherSpreadATR     = 0.20;  // Indices/others auto max spread (x M1 ATR)
input bool             InpOneTradeAtATime    = false; // One open trade at a time (false = no limit)
input int              InpMaxPositions       = 0;     // Max positions (0 = NO LIMIT)
input int              InpCooldownMinutes    = 0;     // Cooldown after entry / exit (minutes, 0 = instant)
input int              InpMaxTradesPerDay    = 0;     // Max trades per day (0 = unlimited)

input group "=== Setup Toggles ==="
input bool             InpUseSetup1          = true;  // #1 HTF POI tap + M1 IFVG flip
input bool             InpUseSetup2          = true;  // #2 M1 sweep + CISD / micro-MSS
input bool             InpUseSetup3          = true;  // #3 M1 Impulse-Range-Sweep breakout
input bool             InpUseSetup4          = true;  // #4 Volume surge + engulf at S/R
input bool             InpAllowBuys          = true;  // Allow buys
input bool             InpAllowSells         = true;  // Allow sells

input group "=== Setup #1: HTF POI + IFVG ==="
input ENUM_TIMEFRAMES  InpPOITF              = PERIOD_M15; // POI timeframe (M15 or M5)
input int              InpPOILookback        = 60;         // POI bars scanned
input int              InpPOITapValidMins    = 90;         // Minutes a tapped POI stays active
input int              InpIFVGLookback       = 10;         // M1 bars searched for opposing FVG

input group "=== Setup #2: Sweep + CISD ==="
input int              InpSweepLookback      = 15;    // Swing high/low lookback (M1 bars)
input int              InpEQLookback         = 30;    // Equal highs/lows lookback (M1 bars)
input int              InpEQTolerancePoints  = 15;    // Equal highs/lows tolerance (points)
input double           InpCISDMinBodyRatio   = 0.55;  // CISD candle min body/range ratio

input group "=== Setup #3: Impulse-Range-Sweep ==="
input double           InpImpulseATR         = 1.5;   // Min impulse size (x ATR) over 2-3 candles
input double           InpRangeMaxATR        = 1.0;   // Max consolidation height (x ATR)
input int              InpRangeMinBars       = 3;     // Min range candles
input int              InpRangeMaxBars       = 6;     // Max range candles

input group "=== Setup #4: Volume Surge at S/R ==="
input double           InpVolMult            = 1.5;   // Tick volume > X * average
input int              InpVolAvgBars         = 10;    // Tick volume average bars
input bool             InpUseEMALevel        = true;  // Use EMA as dynamic level
input int              InpEMAPeriod          = 20;    // EMA period (M1)
input bool             InpUseVWAPLevel       = true;  // Use daily VWAP as dynamic level
input bool             InpUseHTFSRLevels     = true;  // Use HTF swing S/R levels
input ENUM_TIMEFRAMES  InpSRTF               = PERIOD_M15; // S/R timeframe (M5 or M15)
input int              InpSRLookback         = 60;    // S/R bars scanned
input double           InpLevelTolATR        = 0.3;   // Level touch tolerance (x ATR)
input double           InpMarubozuBodyRatio  = 0.8;   // Marubozu min body/range ratio

input group "=== Setup #5: 1-Candle Fresh BOS + Engulfed Candle ==="
input bool             InpUseSetup5          = true;          // #5 HTF fresh BOS + engulfed-candle POI + LTF MSS/engulf
input ENUM_TIMEFRAMES  InpS5HTF              = PERIOD_M15;    // Zone timeframe (M15 for M1 chart, H1 for M5)
input int              InpS5Lookback         = 100;           // HTF bars scanned for a fresh BOS
input int              InpS5SwingStrength    = 2;             // HTF swing strength for the broken level
input int              InpS5StructLookback   = 30;            // Bars before the break searched for the swing
input int              InpS5MinCleanCloses   = 1;             // Min body closes beyond level in first 3 candles (1-3)
input int              InpS5MaxEngulfed      = 3;             // Max small candles engulfed (1-3)
input double           InpS5MinEngulfBodyATR = 0.6;           // Engulfing candle min body (x HTF ATR)
input int              InpS5TapValidMins     = 120;           // Minutes a tapped zone stays tradeable
input bool             InpS5UseMSS           = true;          // Trigger A: LTF market structure shift
input bool             InpS5UseEngulf        = true;          // Trigger B: nested LTF engulfing
input double           InpS5TargetRR         = 3.0;           // TP RR for #5 (normal SL/TP mode)
input double           InpS5MaxSL_ATR        = 12.0;          // Max SL for #5 (x M1 ATR) - HTF zones are wider
input string           InpS5Comment          = "Strat_25_Mulham_1Candle"; // Order comment for #5
input color            InpS5BuyColor         = C'20,90,70';   // #5 buy zone colour
input color            InpS5SellColor        = C'100,60,20';  // #5 sell zone colour

input group "=== HUD ==="
input bool             InpShowHUD            = true;  // Show Comment() HUD
input bool             InpDrawPOI            = true;  // Draw HTF POI rectangles
input color            InpDemandColor        = C'25,60,110';  // Demand POI colour
input color            InpSupplyColor        = C'110,30,35';  // Supply POI colour

//+------------------------------------------------------------------+
//| Structures & globals                                             |
//+------------------------------------------------------------------+
struct SPOI
  {
   bool              valid;
   double            top;
   double            bottom;
   datetime          time;
   bool              isFVG;
   bool              tapped;
   datetime          tapTime;
  };

CTrade    trade;
int       g_hATR = INVALID_HANDLE;
int       g_hEMA = INVALID_HANDLE;
double    g_atr  = 0.0;
double    g_ema  = 0.0;
double    g_vwap = 0.0;

MqlRates  g_r[];             // M1 rates, series (index 1 = last closed bar)
double    g_srLevels[];
SPOI      g_poiBuy;
SPOI      g_poiSell;
datetime  g_usedPOIBuy  = 0;
datetime  g_usedPOISell = 0;

datetime  g_lastM1   = 0;
datetime  g_lastPOI  = 0;
datetime  g_lastSR   = 0;
datetime  g_lastEntry = 0;
datetime  g_lastExit  = 0;
int       g_prevCount = 0;
int       g_tradesToday = 0;
int       g_dayOfYear = -1;
string    g_lastSignal = "none yet";
double    g_peakEq     = 0.0;    // equity peak for max-DD guard
bool      g_ddHalt     = false;  // max DD hit -> no new trades
string    g_gate       = "-";
ENUM_ORDER_TYPE_FILLING g_filling = ORDER_FILLING_FOK;

//--- recovery hedge basket state
struct SBasket
  {
   bool              active;
   bool              firstBuy;
   double            zoneHi;
   double            zoneLo;
   double            width;
   double            target;
   double            peak;
   int               level;      // number of hedge orders added
   bool              closing;    // basket close in progress (retry until flat)
   bool              lastBuy;
   double            lastLot;
  };
SBasket g_bk;

//--- Setup #5 engulfed-candle zones
struct SZone5
  {
   bool              valid;
   double            top;
   double            bottom;
   datetime          time;       // first engulfed candle time (id)
   double            level;      // broken structure level
   bool              tapped;
   datetime          tapTime;
  };
SZone5   g_s5Buy;
SZone5   g_s5Sell;
datetime g_s5UsedBuy  = 0;
datetime g_s5UsedSell = 0;
datetime g_lastS5     = 0;
int      g_hATR5      = INVALID_HANDLE;
bool     g_isS5       = false;   // current execution comes from setup #5
string   g_curComment = "";

//+------------------------------------------------------------------+
//| Init / Deinit                                                    |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpTargetRR <= 0.0 || InpRiskPercent <= 0.0 || InpFixedLot <= 0.0 ||
      InpRangeMinBars < 2 || InpRangeMaxBars < InpRangeMinBars || InpVolAvgBars < 2)
     {
      Print("M1PS: invalid input values.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(PeriodSeconds(InpPOITF) <= PeriodSeconds(PERIOD_M1) || PeriodSeconds(InpSRTF) <= PeriodSeconds(PERIOD_M1))
     {
      Print("M1PS: POI and S/R timeframes must be higher than M1.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(_Period != PERIOD_M1)
     {
      if(InpAutoSwitchToM1 && MQLInfoInteger(MQL_TESTER) == 0)
        {
         Print("M1PS: switching chart to M1 (EA will re-initialise).");
         ChartSetSymbolPeriod(0, _Symbol, PERIOD_M1);
        }
      else
         Print("M1PS: note - signals use M1 data; run on M1 for matching visuals.");
     }

   g_hATR = iATR(_Symbol, PERIOD_M1, InpATRPeriod);
   g_hEMA = iMA(_Symbol, PERIOD_M1, InpEMAPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(PeriodSeconds(InpS5HTF) <= PeriodSeconds(PERIOD_M1))
     {
      Print("M1PS: Setup #5 zone timeframe must be higher than M1.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   g_hATR5 = iATR(_Symbol, InpS5HTF, 14);
   if(g_hATR5 == INVALID_HANDLE)
     {
      Print("M1PS: failed to create setup #5 ATR handle, error ", GetLastError());
      return(INIT_FAILED);
     }
   ZeroMemory(g_s5Buy);
   ZeroMemory(g_s5Sell);
   g_curComment = InpComment;
   g_peakEq     = AccountInfoDouble(ACCOUNT_EQUITY);
   g_ddHalt     = false;
   if(g_hATR == INVALID_HANDLE || g_hEMA == INVALID_HANDLE)
     {
      Print("M1PS: failed to create indicator handles, error ", GetLastError());
      return(INIT_FAILED);
     }

   g_filling = DetectFilling();
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints((ulong)MathMax(0, InpMaxSlippagePoints));
   trade.SetTypeFilling(g_filling);
   trade.SetMarginMode();

   if(InpHedgeMode && (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      Print("M1PS: Hedge mode needs a HEDGING account. Use a hedging account or set InpHedgeMode=false.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   if(InpHedgeMode && (InpBaseLot <= 0.0 || InpHedgeLotMultiplier < 1.0))
     {
      Print("M1PS: invalid base lot / hedge multiplier.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   ZeroMemory(g_bk);
   if(InpHedgeMode)
      RebuildBasket();

   ArraySetAsSeries(g_r, true);
   ZeroMemory(g_poiBuy);
   ZeroMemory(g_poiSell);
   g_prevCount = CountPositions();
   PrintFormat("M1PS: initialised | filling %s", EnumToString(g_filling));
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   if(g_hATR != INVALID_HANDLE)
      IndicatorRelease(g_hATR);
   if(g_hEMA != INVALID_HANDLE)
      IndicatorRelease(g_hEMA);
   if(g_hATR5 != INVALID_HANDLE)
      IndicatorRelease(g_hATR5);
   g_hATR5 = INVALID_HANDLE;
   g_hATR = INVALID_HANDLE;
   g_hEMA = INVALID_HANDLE;
   ObjectsDeleteAll(0, PFX);
   Comment("");
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Main tick                                                        |
//+------------------------------------------------------------------+
void OnTick()
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk))
      return;

   DailyReset(tk.time);
   TrackExits();
   if(CheckMaxDD())
     {
      if(IsVisualContext() && InpShowHUD)
         HUD(tk);
      return;
     }

//--- 1) tick-by-tick risk management (recovery basket + smart trailing)
   if(InpHedgeMode)
      ManageBasket(tk);
   ManagePositions(tk);

//--- 2) HTF context refresh (once per HTF bar)
   if(InpUseSetup1 && IsNewBar(InpPOITF, g_lastPOI))
     {
      if(!ScanPOI(true, g_poiBuy) || !ScanPOI(false, g_poiSell))
         g_lastPOI = 0;
     }
   if(InpUseSetup4 && InpUseHTFSRLevels && IsNewBar(InpSRTF, g_lastSR))
      if(!ScanSR())
         g_lastSR = 0;

   if(InpUseSetup5 && IsNewBar(InpS5HTF, g_lastS5))
     {
      if(!ScanZone5(true, g_s5Buy) || !ScanZone5(false, g_s5Sell))
         g_lastS5 = 0;
     }
   if(InpUseSetup5)
     {
      UpdateZone5Tap(g_s5Buy, true, tk);
      UpdateZone5Tap(g_s5Sell, false, tk);
     }

//--- 3) tick-level POI taps
   if(InpUseSetup1)
     {
      UpdatePOITap(g_poiBuy, true, tk);
      UpdatePOITap(g_poiSell, false, tk);
     }

//--- 4) confirmed M1 close -> evaluate triggers on the first tick of the new bar
   if(IsNewBar(PERIOD_M1, g_lastM1))
     {
      if(LoadM1())
         EvaluateTriggers(tk);
      else
         g_lastM1 = 0;
     }

//--- 5) HUD
   if(IsVisualContext())
     {
      if(InpDrawPOI)
         DrawPOIs(tk.time);
      if(InpShowHUD)
         HUD(tk);
     }
  }

//+------------------------------------------------------------------+
//| Generic helpers                                                  |
//+------------------------------------------------------------------+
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

ENUM_ORDER_TYPE_FILLING DetectFilling()
  {
   long fm = SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   if((fm & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      return(ORDER_FILLING_FOK);
   if((fm & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      return(ORDER_FILLING_IOC);
   return(ORDER_FILLING_RETURN);
  }

double SpreadPoints(const MqlTick &tk) { return((tk.ask - tk.bid) / _Point); }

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
//| Max drawdown guard: equity below peak by X% / money -> close all  |
//+------------------------------------------------------------------+
double CurrentDD()
  {
   return(MathMax(0.0, g_peakEq - AccountInfoDouble(ACCOUNT_EQUITY)));
  }

double CurrentDDPct()
  {
   return(g_peakEq > 0.0 ? CurrentDD() / g_peakEq * 100.0 : 0.0);
  }

void CloseAllMine()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol ||
         (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;
      if(!trade.PositionClose(ticket))
         PrintFormat("M1PS: max-DD close #%I64u failed: %u %s", ticket, trade.ResultRetcode(),
                     trade.ResultRetcodeDescription());
     }
  }

//--- returns true while the EA is halted (skip everything else this tick)
bool CheckMaxDD()
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(!g_ddHalt)
     {
      if(eq > g_peakEq)
         g_peakEq = eq;
      if(InpMaxDDPct <= 0.0 && InpMaxDDMoney <= 0.0)
         return(false);
      double dd = CurrentDD();
      bool hit = (InpMaxDDPct > 0.0 && CurrentDDPct() >= InpMaxDDPct) ||
                 (InpMaxDDMoney > 0.0 && dd >= InpMaxDDMoney);
      if(!hit)
         return(false);
      g_ddHalt = true;
      g_lastSignal = StringFormat("MAX DD HIT %.2f (%.1f%%) - closing all, trading stopped", dd, CurrentDDPct());
      Print("M1PS: ", g_lastSignal);
     }
//--- halted: keep closing until flat (retries failed closes every tick)
   if(CountPositions() > 0)
      CloseAllMine();
   if(CountPositions() == 0)
      ResetBasket();
   return(true);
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

void TrackExits()
  {
   int c = CountPositions();
   if(c < g_prevCount)
      g_lastExit = TimeCurrent();
   g_prevCount = c;
  }

void DailyReset(const datetime now)
  {
   MqlDateTime dt;
   TimeToStruct(now, dt);
   if(dt.day_of_year != g_dayOfYear)
     {
      g_dayOfYear   = dt.day_of_year;
      g_tradesToday = 0;
      if(InpDDResumeNextDay && g_ddHalt)
        {
         g_ddHalt  = false;
         g_peakEq  = AccountInfoDouble(ACCOUNT_EQUITY);
         g_lastSignal = "Max DD halt cleared (new day)";
        }
     }
  }

//+------------------------------------------------------------------+
//| Session / gate                                                   |
//+------------------------------------------------------------------+
bool InHourWindow(const int h, const int s, const int e)
  {
   if(s == e)
      return(false);
   if(s < e)
      return(h >= s && h < e);
   return(h >= s || h < e);
  }

//--- broker GMT offset in hours: auto in live/demo, manual input in Tester
int GMTOffsetHours()
  {
   if(InpAutoGMTOffset && MQLInfoInteger(MQL_TESTER) == 0)
     {
      long diff = (long)(TimeTradeServer() - TimeGMT());
      return((int)MathRound((double)diff / 3600.0));
     }
   return(InpServerGMTOffset);
  }

string SessionName(const datetime now)
  {
   MqlDateTime dt;
   TimeToStruct(now - GMTOffsetHours() * 3600, dt);
   bool lon = InHourWindow(dt.hour, InpLondonStartGMT, InpLondonEndGMT);
   bool ny  = InHourWindow(dt.hour, InpNYStartGMT, InpNYEndGMT);
   if(lon && ny)
      return("LONDON+NY");
   if(lon)
      return("LONDON");
   if(ny)
      return("NEW YORK");
   return("");
  }

//--- crypto detection by symbol name
bool IsCrypto()
  {
   string sym = _Symbol;
   StringToUpper(sym);
   string tags[] = {"BTC", "ETH", "XRP", "SOL", "LTC", "BNB", "ADA", "DOGE", "DOT", "AVAX", "LINK", "CRYPTO", "BITCOIN"};
   for(int i = 0; i < ArraySize(tags); i++)
      if(StringFind(sym, tags[i]) >= 0)
         return(true);
   return(false);
  }

bool SessionFilterActive() { return(InpUseSessionFilter && !(InpCrypto24x7 && IsCrypto())); }

//--- max allowed spread in points (0 = no limit)
double MaxSpreadLimit()
  {
   if(!InpAutoSpread)
      return((double)MathMax(0, InpMaxSpreadPoints));
   string sym = _Symbol;
   StringToUpper(sym);
   if(StringFind(sym, "XAU") >= 0 || StringFind(sym, "GOLD") >= 0)
      return(0.35 / _Point);                      // Gold: ~35 cents
   if(StringFind(sym, "XAG") >= 0 || StringFind(sym, "SILVER") >= 0)
      return(0.035 / _Point);                     // Silver: ~3.5 cents
   if((ENUM_SYMBOL_CALC_MODE)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_CALC_MODE) == SYMBOL_CALC_MODE_FOREX)
     {
      double pip = (_Digits == 3 || _Digits == 5) ? 10.0 * _Point : _Point;
      return(1.5 * pip / _Point);                 // FX majors: 1.5 pips
     }
   if(IsCrypto())
      return(g_atr > 0.0 ? InpCryptoSpreadATR * g_atr / _Point : 0.0);  // Crypto: wide spreads
   if(g_atr > 0.0)
      return(InpOtherSpreadATR * g_atr / _Point);  // Indices / others
   return(0.0);
  }

bool SpreadOK(const MqlTick &tk)
  {
   double lim = MaxSpreadLimit();
   return(lim <= 0.0 || SpreadPoints(tk) <= lim);
  }

bool CanOpen(const MqlTick &tk, string &why)
  {
   if(g_ddHalt)
     {
      why = "MAX DD hit - stopped";
      return(false);
     }
   if(!SpreadOK(tk))
     {
      why = StringFormat("spread %.0f > %.0f", SpreadPoints(tk), MaxSpreadLimit());
      return(false);
     }
   if(SessionFilterActive() && SessionName(tk.time) == "")
     {
      why = "outside killzone";
      return(false);
     }
   if(InpHedgeMode)
     {
      //--- new signals allowed while older trades are locked in profit; never while a basket is open
      if(CountBasketPositions() > 0)
        {
         why = "basket active";
         return(false);
        }
      if(InpMaxPositions > 0 && CountPositions() >= InpMaxPositions)
        {
         why = "position limit";
         return(false);
        }
     }
   else
     {
      int maxPos = InpOneTradeAtATime ? 1 : InpMaxPositions;
      if(maxPos > 0 && CountPositions() >= maxPos)
        {
         why = "position limit";
         return(false);
        }
     }
   datetime lastAct = (g_lastEntry > g_lastExit) ? g_lastEntry : g_lastExit;
   if(InpCooldownMinutes > 0 && lastAct > 0 && (long)(TimeCurrent() - lastAct) < (long)InpCooldownMinutes * 60)
     {
      why = "cooldown";
      return(false);
     }
   if(InpMaxTradesPerDay > 0 && g_tradesToday >= InpMaxTradesPerDay)
     {
      why = "daily trade cap";
      return(false);
     }
   why = "ready";
   return(true);
  }

//+------------------------------------------------------------------+
//| Data loading                                                     |
//+------------------------------------------------------------------+
bool LoadM1()
  {
   int need = MathMax(120, InpEQLookback + InpSweepLookback + 20);
   int n = CopyRates(_Symbol, PERIOD_M1, 0, need, g_r);
   if(n < 60)
      return(false);
   ArraySetAsSeries(g_r, true);

   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(g_hATR, 0, 1, 1, buf) != 1)
      return(false);
   g_atr = buf[0];
   if(CopyBuffer(g_hEMA, 0, 1, 1, buf) != 1)
      return(false);
   g_ema = buf[0];
   ComputeVWAP();
   return(g_atr > 0.0);
  }

void ComputeVWAP()
  {
   g_vwap = 0.0;
   datetime dayStart = iTime(_Symbol, PERIOD_D1, 0);
   if(dayStart == 0)
      return;
   int k = iBarShift(_Symbol, PERIOD_M1, dayStart, false);
   if(k < 1)
      return;
   MqlRates d[];
   int got = CopyRates(_Symbol, PERIOD_M1, 1, MathMin(k, 1440), d);
   if(got <= 0)
      return;
   double pv = 0.0, vol = 0.0;
   for(int i = 0; i < got; i++)
     {
      double v = (double)d[i].tick_volume;
      pv  += (d[i].high + d[i].low + d[i].close) / 3.0 * v;
      vol += v;
     }
   if(vol > 0.0)
      g_vwap = pv / vol;
  }

bool ScanSR()
  {
   MqlRates s[];
   ArraySetAsSeries(s, true);
   int n = CopyRates(_Symbol, InpSRTF, 1, InpSRLookback, s);
   if(n < 10)
      return(false);
   ArrayResize(g_srLevels, 0);
   int k = 2;
   for(int i = k; i < n - k; i++)
     {
      if(IsSwingHigh(s, i, k, n))
         PushDouble(g_srLevels, s[i].high);
      if(IsSwingLow(s, i, k, n))
         PushDouble(g_srLevels, s[i].low);
     }
   return(true);
  }

//+------------------------------------------------------------------+
//| Setup #1 support: HTF POI (fresh OB or FVG)                      |
//+------------------------------------------------------------------+
bool ScanPOI(const bool bull, SPOI &z)
  {
   if(z.valid && z.tapped)
      return(true); // keep the active tapped POI
   MqlRates p[];
   ArraySetAsSeries(p, true);
   int n = CopyRates(_Symbol, InpPOITF, 0, InpPOILookback + 5, p);
   if(n < 10)
      return(false);

   datetime used = bull ? g_usedPOIBuy : g_usedPOISell;
   int maxI = MathMin(InpPOILookback, n - 2);
   for(int i = 2; i <= maxI; i++)
     {
      for(int kind = 0; kind < 2; kind++)
        {
         bool   ok = false;
         double top = 0.0, bot = 0.0;
         if(kind == 0) // order block: last opposite candle before displacement
           {
            if(bull && p[i].close < p[i].open && p[i - 1].close > p[i].high)
              {
               ok  = true;
               top = p[i].high;
               bot = MathMin(p[i].low, p[i - 1].low);
              }
            if(!bull && p[i].close > p[i].open && p[i - 1].close < p[i].low)
              {
               ok  = true;
               bot = p[i].low;
               top = MathMax(p[i].high, p[i - 1].high);
              }
           }
         else          // FVG: candles i+1, i, i-1
           {
            if(bull && p[i + 1].high < p[i - 1].low)
              {
               ok  = true;
               bot = p[i + 1].high;
               top = p[i - 1].low;
              }
            if(!bull && p[i + 1].low > p[i - 1].high)
              {
               ok  = true;
               top = p[i + 1].low;
               bot = p[i - 1].high;
              }
           }
         if(!ok || p[i].time == used)
            continue;
         //--- fresh: no closed POI-TF bar has returned into it
         bool fresh = true;
         for(int j = i - 2; j >= 1; j--)
           {
            if(bull ? (p[j].low <= top) : (p[j].high >= bot))
              {
               fresh = false;
               break;
              }
           }
         if(!fresh)
            continue;
         z.valid   = true;
         z.top     = top;
         z.bottom  = bot;
         z.time    = p[i].time;
         z.isFVG   = (kind == 1);
         z.tapped  = false;
         z.tapTime = 0;
         return(true);
        }
     }
   ZeroMemory(z);
   return(true);
  }

void UpdatePOITap(SPOI &z, const bool bull, const MqlTick &tk)
  {
   if(!z.valid)
      return;
   if(!z.tapped && (bull ? tk.bid <= z.top : tk.bid >= z.bottom))
     {
      z.tapped  = true;
      z.tapTime = tk.time;
     }
   if(z.tapped && (long)(tk.time - z.tapTime) > (long)InpPOITapValidMins * 60)
      ZeroMemory(z);
  }

//+------------------------------------------------------------------+
//| Trigger #1: HTF POI tap + M1 Inverse FVG                         |
//+------------------------------------------------------------------+
bool Setup1(SPOI &z, const bool bull, double &sl)
  {
   if(!z.valid || !z.tapped)
      return(false);
   int n = ArraySize(g_r);
   datetime earliest = z.tapTime - PeriodSeconds(InpPOITF);
   for(int f = 2; f <= InpIFVGLookback && f + 2 < n; f++)
     {
      bool   gap  = false;
      double gTop = 0.0, gBot = 0.0;
      if(bull) // opposing = bearish FVG
        {
         gap  = (g_r[f + 2].low > g_r[f].high);
         gTop = g_r[f + 2].low;
         gBot = g_r[f].high;
        }
      else     // opposing = bullish FVG
        {
         gap  = (g_r[f + 2].high < g_r[f].low);
         gBot = g_r[f + 2].high;
         gTop = g_r[f].low;
        }
      if(!gap || g_r[f + 2].time < earliest)
         continue;
      //--- inversion: bar 1 is the FIRST body close through the whole gap
      if(bull ? (g_r[1].close <= gTop) : (g_r[1].close >= gBot))
         continue;
      bool earlier = false;
      for(int j = 2; j < f; j++)
         if(bull ? (g_r[j].close > gTop) : (g_r[j].close < gBot))
           {
            earlier = true;
            break;
           }
      if(earlier)
         continue;
      //--- sharp rejection candle in trade direction
      if(bull ? (g_r[1].close <= g_r[1].open) : (g_r[1].close >= g_r[1].open))
         continue;
      double ext = bull ? g_r[1].low : g_r[1].high;
      for(int j = 2; j <= f + 2; j++)
         ext = bull ? MathMin(ext, g_r[j].low) : MathMax(ext, g_r[j].high);
      sl = bull ? ext - SLBuffer() : ext + SLBuffer();
      return(true);
     }
   return(false);
  }

//+------------------------------------------------------------------+
//| Trigger #2: M1 liquidity sweep + CISD / micro-MSS                |
//+------------------------------------------------------------------+
bool Setup2(const bool bull, double &sl)
  {
   int n = ArraySize(g_r);
   double tol = Dist(InpEQTolerancePoints, InpAutoEQTol_ATR);
   for(int s = 2; s <= 3; s++)
     {
      if(s + InpEQLookback + 2 >= n || s + InpSweepLookback + 1 >= n)
         return(false);
      //--- recent swing level
      double lvl = bull ? g_r[s + 1].low : g_r[s + 1].high;
      for(int j = s + 2; j <= s + InpSweepLookback; j++)
         lvl = bull ? MathMin(lvl, g_r[j].low) : MathMax(lvl, g_r[j].high);
      bool swept = bull ? (g_r[s].low < lvl) : (g_r[s].high > lvl);

      //--- equal highs / lows pool
      if(!swept)
        {
         for(int a = s + 2; a <= s + InpEQLookback && !swept; a++)
           {
            bool aPivot = bull ? (g_r[a].low <= g_r[a - 1].low && g_r[a].low <= g_r[a + 1].low)
                               : (g_r[a].high >= g_r[a - 1].high && g_r[a].high >= g_r[a + 1].high);
            if(!aPivot)
               continue;
            for(int b = a + 2; b <= s + InpEQLookback; b++)
              {
               bool bPivot = bull ? (g_r[b].low <= g_r[b - 1].low && g_r[b].low <= g_r[b + 1].low)
                                  : (g_r[b].high >= g_r[b - 1].high && g_r[b].high >= g_r[b + 1].high);
               if(!bPivot)
                  continue;
               double pa = bull ? g_r[a].low : g_r[a].high;
               double pb = bull ? g_r[b].low : g_r[b].high;
               if(MathAbs(pa - pb) > tol)
                  continue;
               double eq = bull ? MathMin(pa, pb) : MathMax(pa, pb);
               if(bull ? (g_r[s].low < eq) : (g_r[s].high > eq))
                 {
                  swept = true;
                  break;
                 }
              }
           }
        }
      if(!swept)
         continue;

      //--- sweep candle must remain the extreme
      bool newerExtreme = false;
      for(int j = 1; j < s; j++)
         if(bull ? (g_r[j].low < g_r[s].low) : (g_r[j].high > g_r[s].high))
           {
            newerExtreme = true;
            break;
           }
      if(newerExtreme)
         continue;

      //--- CISD: bar 1 closes forcefully back across the sweep candle's body
      double bodyEdge = bull ? MathMax(g_r[s].open, g_r[s].close) : MathMin(g_r[s].open, g_r[s].close);
      double rng1  = g_r[1].high - g_r[1].low;
      double body1 = MathAbs(g_r[1].close - g_r[1].open);
      if(rng1 <= 0.0 || body1 / rng1 < InpCISDMinBodyRatio)
         continue;
      bool cisd = bull ? (g_r[1].close > bodyEdge && g_r[1].close > g_r[1].open)
                       : (g_r[1].close < bodyEdge && g_r[1].close < g_r[1].open);
      if(!cisd)
         continue;
      if(s == 3 && (bull ? (g_r[2].close > bodyEdge) : (g_r[2].close < bodyEdge)))
         continue; // already confirmed on the previous bar
      sl = bull ? g_r[s].low - SLBuffer() : g_r[s].high + SLBuffer();
      return(true);
     }
   return(false);
  }

//+------------------------------------------------------------------+
//| Trigger #3: Impulse -> Range -> Sweep -> Expansion (IRS)         |
//+------------------------------------------------------------------+
bool Setup3(const bool bull, double &sl)
  {
   int n = ArraySize(g_r);
   for(int sw = 1; sw <= 2; sw++)
     {
      for(int len = InpRangeMinBars; len <= InpRangeMaxBars; len++)
        {
         int rs = sw + 1;
         int re = sw + len;
         int is = re + 1;
         if(is + 3 >= n)
            break;
         double rHi = g_r[rs].high, rLo = g_r[rs].low;
         for(int j = rs + 1; j <= re; j++)
           {
            rHi = MathMax(rHi, g_r[j].high);
            rLo = MathMin(rLo, g_r[j].low);
           }
         if(rHi - rLo > InpRangeMaxATR * g_atr)
            continue;

         //--- impulse: 2-3 same-direction candles totalling >= X ATR
         bool   imp = false;
         double impStart = 0.0;
         for(int il = 2; il <= 3 && !imp; il++)
           {
            bool allDir = true;
            for(int q = is; q < is + il; q++)
               if(bull ? (g_r[q].close <= g_r[q].open) : (g_r[q].close >= g_r[q].open))
                 {
                  allDir = false;
                  break;
                 }
            if(!allDir)
               continue;
            double move = bull ? g_r[is].close - g_r[is + il - 1].open
                               : g_r[is + il - 1].open - g_r[is].close;
            if(move >= InpImpulseATR * g_atr)
              {
               imp      = true;
               impStart = g_r[is + il - 1].open;
              }
           }
         if(!imp)
            continue;
         //--- range must hold above (below) the impulse origin
         if(bull ? (rLo <= impStart) : (rHi >= impStart))
            continue;

         //--- quick wick sweep against the impulse
         if(bull ? (g_r[sw].low >= rLo) : (g_r[sw].high <= rHi))
            continue;
         if(sw == 2 && (bull ? (g_r[2].close > rHi) : (g_r[2].close < rLo)))
            continue;

         //--- expansion candle closes out of the range
         bool expansion = bull ? (g_r[1].close > rHi && g_r[1].close > g_r[1].open)
                               : (g_r[1].close < rLo && g_r[1].close < g_r[1].open);
         if(!expansion)
            continue;
         double ext = bull ? MathMin(g_r[sw].low, g_r[1].low) : MathMax(g_r[sw].high, g_r[1].high);
         sl = bull ? ext - SLBuffer() : ext + SLBuffer();
         return(true);
        }
     }
   return(false);
  }

//+------------------------------------------------------------------+
//| Trigger #4: tick-volume surge + engulfing / marubozu at a level  |
//+------------------------------------------------------------------+
bool LevelTouched(const bool bull, const double lvl, const double tol)
  {
   if(lvl <= 0.0)
      return(false);
   double lo = MathMin(g_r[1].low, g_r[2].low);
   double hi = MathMax(g_r[1].high, g_r[2].high);
   if(bull)
      return(lo <= lvl + tol && g_r[1].close > lvl);
   return(hi >= lvl - tol && g_r[1].close < lvl);
  }

bool Setup4(const bool bull, double &sl, string &lvlName)
  {
   int n = ArraySize(g_r);
   if(n < InpVolAvgBars + 3)
      return(false);

//--- tick volume surge
   double sum = 0.0;
   for(int j = 2; j < 2 + InpVolAvgBars; j++)
      sum += (double)g_r[j].tick_volume;
   double avg = sum / InpVolAvgBars;
   if(avg <= 0.0 || (double)g_r[1].tick_volume <= InpVolMult * avg)
      return(false);

//--- dominance candle
   double rng  = g_r[1].high - g_r[1].low;
   double body = MathAbs(g_r[1].close - g_r[1].open);
   bool dirOk  = bull ? (g_r[1].close > g_r[1].open) : (g_r[1].close < g_r[1].open);
   bool maru   = (rng > 0.0 && body / rng >= InpMarubozuBodyRatio && rng >= 0.5 * g_atr);
   bool engulf = bull ? (g_r[2].close < g_r[2].open && g_r[1].close >= g_r[2].open && g_r[1].open <= g_r[2].close)
                      : (g_r[2].close > g_r[2].open && g_r[1].close <= g_r[2].open && g_r[1].open >= g_r[2].close);
   if(!dirOk || !(maru || engulf))
      return(false);

//--- key level
   double tol = InpLevelTolATR * g_atr;
   bool at = false;
   if(InpUseEMALevel && LevelTouched(bull, g_ema, tol))
     {
      at = true;
      lvlName = "EMA" + IntegerToString(InpEMAPeriod);
     }
   if(!at && InpUseVWAPLevel && LevelTouched(bull, g_vwap, tol))
     {
      at = true;
      lvlName = "VWAP";
     }
   if(!at && InpUseHTFSRLevels)
     {
      for(int i = 0; i < ArraySize(g_srLevels); i++)
         if(LevelTouched(bull, g_srLevels[i], tol))
           {
            at = true;
            lvlName = EnumToString(InpSRTF) + " S/R";
            break;
           }
     }
   if(!at)
      return(false);

   double ext = bull ? MathMin(g_r[1].low, g_r[2].low) : MathMax(g_r[1].high, g_r[2].high);
   sl = bull ? ext - SLBuffer() : ext + SLBuffer();
   return(true);
  }

double SLBuffer() { return(Dist(InpSLBufferPoints, 0.05) + InpSLBufferATR * g_atr); }

//--- price distance: ATR-scaled in auto mode (any symbol), manual points otherwise
double Dist(const int manualPoints, const double atrFrac)
  {
   if(InpAutoScale && g_atr > 0.0)
      return(atrFrac * g_atr);
   return(manualPoints * _Point);
  }
double MinSLDist()  { return(Dist(InpMinSLPoints, InpAutoMinSL_ATR)); }
double MaxSLDist()
  {
   if(g_isS5 && g_atr > 0.0)
      return(InpS5MaxSL_ATR * g_atr);
   return(Dist(InpMaxSLPoints, InpAutoMaxSL_ATR));
  }
double SlipDist()   { return(Dist(InpMaxSlippagePoints, InpAutoSlip_ATR)); }

//+------------------------------------------------------------------+
//| OR-logic trigger evaluation                                      |
//+------------------------------------------------------------------+
void EvaluateTriggers(const MqlTick &tk)
  {
//--- invalidate POIs closed through on M1
   if(g_poiBuy.valid && g_r[1].close < g_poiBuy.bottom)
      ZeroMemory(g_poiBuy);
   if(g_poiSell.valid && g_r[1].close > g_poiSell.top)
      ZeroMemory(g_poiSell);
   if(g_s5Buy.valid && g_r[1].close < g_s5Buy.bottom)
      ZeroMemory(g_s5Buy);
   if(g_s5Sell.valid && g_r[1].close > g_s5Sell.top)
      ZeroMemory(g_s5Sell);

   for(int d = 0; d < 2; d++)
     {
      bool bull = (d == 0);
      if(bull && !InpAllowBuys)
         continue;
      if(!bull && !InpAllowSells)
         continue;

      double sl = 0.0;
      string name = "", lvl = "";
      bool s1 = false;
      if(InpUseSetup1)
         s1 = bull ? Setup1(g_poiBuy, true, sl) : Setup1(g_poiSell, false, sl);
      if(s1)
         name = "#1 POI+IFVG";
      else
         if(InpUseSetup2 && Setup2(bull, sl))
            name = "#2 Sweep+CISD";
         else
            if(InpUseSetup3 && Setup3(bull, sl))
               name = "#3 IRS";
            else
               if(InpUseSetup4 && Setup4(bull, sl, lvl))
                  name = "#4 Vol+Engulf @" + lvl;
               else
                  if(InpUseSetup5)
                    {
                     bool s5 = bull ? Setup5(g_s5Buy, true, sl, lvl) : Setup5(g_s5Sell, false, sl, lvl);
                     if(s5)
                        name = "#5 1-Candle " + lvl;
                    }
      if(name == "")
         continue;

      string why = "";
      if(!CanOpen(tk, why))
        {
         g_lastSignal = StringFormat("%s %s BLOCKED (%s) %s", bull ? "BUY" : "SELL", name, why,
                                     TimeToString(tk.time, TIME_MINUTES));
         continue;
        }
      g_isS5       = (StringFind(name, "#5") == 0);
      g_curComment = g_isS5 ? InpS5Comment : InpComment;
      bool done    = Execute(bull, sl, name, tk);
      g_isS5       = false;
      g_curComment = InpComment;
      if(done)
        {
         if(StringFind(name, "#5") == 0)
           {
            if(bull)
              {
               g_s5UsedBuy = g_s5Buy.time;
               ZeroMemory(g_s5Buy);
              }
            else
              {
               g_s5UsedSell = g_s5Sell.time;
               ZeroMemory(g_s5Sell);
              }
           }
         if(name == "#1 POI+IFVG")
           {
            if(bull)
              {
               g_usedPOIBuy = g_poiBuy.time;
               ZeroMemory(g_poiBuy);
              }
            else
              {
               g_usedPOISell = g_poiSell.time;
               ZeroMemory(g_poiSell);
              }
           }
         return; // one entry per bar
        }
     }
  }

//+------------------------------------------------------------------+
//| Execution with spread / slippage guard                           |
//+------------------------------------------------------------------+
bool Execute(const bool bull, double sl, const string name, const MqlTick &sig)
  {
   MqlTick now;
   if(!SymbolInfoTick(_Symbol, now))
      return(false);
   if(!SpreadOK(now))
      return(false);

   double entry   = bull ? now.ask : now.bid;
   double sigPx   = bull ? sig.ask : sig.bid;
   double adverse = bull ? (entry - sigPx) : (sigPx - entry);
   if(adverse > SlipDist())
     {
      g_lastSignal = name + " skipped: price ran beyond slippage limit";
      return(false);
     }

   double risk = bull ? entry - sl : sl - entry;
   if(risk <= 0.0)
      return(false);
   if(risk < MinSLDist())
     {
      risk = MinSLDist();
      sl   = bull ? entry - risk : entry + risk;
     }
   if(InpHedgeMode)
      return(ExecuteHedgeEntry(bull, risk, name, now));
   if(MaxSLDist() > 0.0 && risk > MaxSLDist())
     {
      g_lastSignal = StringFormat("%s skipped: SL %.0f pts > max", name, risk / _Point);
      return(false);
     }
   int    stopsLvl = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDist  = (stopsLvl + 1) * _Point;
   if(risk < minDist)
     {
      risk = minDist;
      sl   = bull ? entry - risk : entry + risk;
     }
   double rr = g_isS5 ? InpS5TargetRR : InpTargetRR;
   double tp = bull ? entry + rr * risk : entry - rr * risk;
   sl = NormPrice(sl);
   tp = NormPrice(tp);

   double lots = CalcLots(bull, entry, risk);
   if(lots <= 0.0)
      return(false);
   trade.SetDeviationInPoints((ulong)MathMax(1.0, MathRound(SlipDist() / _Point)));

   bool ok = bull ? trade.Buy(lots, _Symbol, entry, sl, tp, g_curComment)
                  : trade.Sell(lots, _Symbol, entry, sl, tp, g_curComment);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     {
      g_lastSignal = StringFormat("%s %s send failed: %u %s", bull ? "BUY" : "SELL", name, rc,
                                  trade.ResultRetcodeDescription());
      Print("M1PS: ", g_lastSignal);
      return(false);
     }

   g_lastEntry = TimeCurrent();
   g_tradesToday++;
   double fill = trade.ResultPrice();
   double slip = (fill > 0.0) ? MathAbs(fill - entry) / _Point : 0.0;
   g_lastSignal = StringFormat("%s %s @ %s (%.2f lots, SL %.0f pts, slip %.0f) %s",
                               bull ? "BUY" : "SELL", name, DoubleToString(fill > 0.0 ? fill : entry, _Digits),
                               lots, risk / _Point, slip, TimeToString(now.time, TIME_MINUTES));
   Print("M1PS: ", g_lastSignal);

   if(slip * _Point > SlipDist())
     {
      Print("M1PS: fill slippage exceeded limit.");
      if(InpCloseOnExcessSlip)
         ClosePositionById(trade.ResultOrder());
     }
   return(true);
  }

void ClosePositionById(const ulong orderTicket)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if((ulong)PositionGetInteger(POSITION_IDENTIFIER) == orderTicket ||
         ticket == orderTicket)
        {
         if(!trade.PositionClose(ticket))
            Print("M1PS: close after slippage failed ", trade.ResultRetcode());
         return;
        }
     }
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
         g_lastSignal = "skipped: risk lot below broker minimum";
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
      g_lastSignal = "skipped: not enough free margin";
      return(0.0);
     }
   return(lots);
  }

//+------------------------------------------------------------------+
//| Micro risk engine: fast BE + tick-by-tick micro trail            |
//+------------------------------------------------------------------+
double MicroTrail(const bool isBuy, const double px)
  {
   double candle = 0.0, atrC = 0.0;
   if(ArraySize(g_r) > 1)
     {
      double cb = Dist(InpTrailCandleBuffer, 0.05);
      if(isBuy && g_r[1].low < px)
         candle = g_r[1].low - cb;
      if(!isBuy && g_r[1].high > px)
         candle = g_r[1].high + cb;
     }
   if(g_atr > 0.0)
      atrC = isBuy ? px - InpTrailATRMult * g_atr : px + InpTrailATRMult * g_atr;

   if(InpTrailMode == MTRAIL_CANDLE)
      return(candle);
   if(InpTrailMode == MTRAIL_ATR)
      return(atrC);
   if(candle == 0.0)
      return(atrC);
   if(atrC == 0.0)
      return(candle);
   return(isBuy ? MathMax(candle, atrC) : MathMin(candle, atrC));
  }

void ManagePositions(const MqlTick &tk)
  {
   int    stopsLvl = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double minDist  = (stopsLvl + 1) * _Point;
   double step     = Dist(InpTrailStepPoints, 0.03);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      bool     isBuy  = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double   open   = PositionGetDouble(POSITION_PRICE_OPEN);
      double   sl     = PositionGetDouble(POSITION_SL);
      double   tp     = PositionGetDouble(POSITION_TP);
      datetime opened = (datetime)PositionGetInteger(POSITION_TIME);
      double   px     = isBuy ? tk.bid : tk.ask;
      if(sl <= 0.0)
        {
         //--- hedge mode: no broker SL until the single trade reaches BE trigger
         if(!InpHedgeMode || g_bk.level > 0 || g_bk.width <= 0.0)
            continue;
         double profit0 = isBuy ? px - open : open - px;
         if(profit0 < InpBE_R * g_bk.width)
            continue;
         sl = isBuy ? open - g_bk.width : open + g_bk.width; // virtual SL -> BE logic below
        }

      bool   preBE  = isBuy ? (sl < open) : (sl > open);
      double newSL  = sl;

      if(preBE)
        {
         double risk   = isBuy ? open - sl : sl - open;
         double profit = isBuy ? px - open : open - px;
         if(profit >= InpBE_R * risk)
           {
            newSL = isBuy ? open + Dist(InpBECommissionPoints, InpAutoBE_ATR)
                          : open - Dist(InpBECommissionPoints, InpAutoBE_ATR);
            if(InpUsePartialBook)
               PartialBook(ticket);
           }
         else
            if(InpMaxHoldMinutes > 0 && (long)(tk.time - opened) >= (long)InpMaxHoldMinutes * 60)
              {
               if(trade.PositionClose(ticket))
                  g_lastSignal = "time-stop exit (stale scalp)";
               continue;
              }
        }
      else
         if(InpUseMicroTrail)
           {
            double cand = MicroTrail(isBuy, px);
            if(cand > 0.0 && (isBuy ? (cand > sl + step) : (cand < sl - step)))
               newSL = cand;
           }

      newSL = NormPrice(newSL);
      bool improve = isBuy ? (newSL > sl + _Point * 0.5) : (newSL < sl - _Point * 0.5);
      bool legal   = isBuy ? (px - newSL >= minDist) : (newSL - px >= minDist);
      if(improve && legal)
        {
         if(!trade.PositionModify(ticket, newSL, tp))
            PrintFormat("M1PS: modify #%I64u failed %u", ticket, trade.ResultRetcode());
        }
     }
  }

//+------------------------------------------------------------------+
//| HUD & drawing                                                    |
//+------------------------------------------------------------------+
string OnOff(const bool b) { return(b ? "ON" : "off"); }

string POIText(const SPOI &z)
  {
   if(!z.valid)
      return("none");
   return(StringFormat("%s %s-%s %s", z.isFVG ? "FVG" : "OB", DoubleToString(z.bottom, _Digits),
                       DoubleToString(z.top, _Digits), z.tapped ? "[TAPPED]" : "[waiting]"));
  }

void HUD(const MqlTick &tk)
  {
   string why = "";
   bool   ready = CanOpen(tk, why);
   string sess  = SessionName(tk.time);
   string s = "=== M1 PURE SCALPER (EDUCATIONAL) ===\n";
   s += StringFormat("Spread: %.0f / %.0f pts%s [%s]   Filling: %s\n", SpreadPoints(tk), MaxSpreadLimit(),
                     InpAutoSpread ? " (auto)" : "", SpreadOK(tk) ? "OK" : "WIDE", EnumToString(g_filling));
   s += StringFormat("Session: %s   (server GMT%+d%s)\n", !SessionFilterActive() ? "filter OFF (24/7)" :
                     (sess == "" ? "CLOSED (no killzone)" : sess + " [ACTIVE]"), GMTOffsetHours(),
                     (InpAutoGMTOffset && MQLInfoInteger(MQL_TESTER) == 0) ? " auto" : " manual");
   s += StringFormat("Setups: #1 POI+IFVG %s | #2 Sweep+CISD %s | #3 IRS %s | #4 Vol+Engulf %s | #5 1-Candle %s\n",
                     OnOff(InpUseSetup1), OnOff(InpUseSetup2), OnOff(InpUseSetup3), OnOff(InpUseSetup4),
                     OnOff(InpUseSetup5));
   if(InpUseSetup5)
      s += StringFormat("#5 %s zone  Buy: %s | Sell: %s\n", EnumToString(InpS5HTF), Zone5Text(g_s5Buy), Zone5Text(g_s5Sell));
   if(InpUseSetup1)
      s += StringFormat("%s POI  Buy: %s | Sell: %s\n", EnumToString(InpPOITF), POIText(g_poiBuy), POIText(g_poiSell));
   s += StringFormat("ATR %s (auto-scale %s) | EMA%d %s | VWAP %s\n", DoubleToString(g_atr, _Digits), OnOff(InpAutoScale), InpEMAPeriod,
                     DoubleToString(g_ema, _Digits), DoubleToString(g_vwap, _Digits));
   if(InpHedgeMode)
      s += BasketText();
   s += StringFormat("Smart exit: partial-book %s (%.0f%%) | pair-close %s | partial-pair %s\n",
                     OnOff(InpUsePartialBook), InpPartialBookPct, OnOff(InpUsePairClose), OnOff(InpUsePartialPair));
   s += StringFormat("Max DD: %.2f (%.1f%%) / limit %s%s   peak equity %.2f%s\n", CurrentDD(), CurrentDDPct(),
                     InpMaxDDPct > 0.0 ? DoubleToString(InpMaxDDPct, 1) + "%" : "off",
                     InpMaxDDMoney > 0.0 ? " or " + DoubleToString(InpMaxDDMoney, 2) : "", g_peakEq,
                     g_ddHalt ? "  <<< STOPPED >>>" : "");
   s += StringFormat("Positions: %d (no limit=%s) | Trades today: %d/%s | Gate: %s\n", CountPositions(),
                     InpMaxPositions <= 0 ? "yes" : "no", g_tradesToday,
                     InpMaxTradesPerDay <= 0 ? "unlimited" : IntegerToString(InpMaxTradesPerDay), ready ? "READY" : why);
   s += "Last signal: " + g_lastSignal;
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

void DrawPOIs(const datetime now)
  {
   if(InpHedgeMode && g_bk.active && g_bk.width > 0.0)
     {
      DrawHLine(PFX + "ZONE_HI", g_bk.zoneHi, clrDodgerBlue);
      DrawHLine(PFX + "ZONE_LO", g_bk.zoneLo, clrOrangeRed);
     }
   else
     {
      ObjectDelete(0, PFX + "ZONE_HI");
      ObjectDelete(0, PFX + "ZONE_LO");
     }
   datetime tEnd5 = now + PeriodSeconds(InpS5HTF) * 2;
   if(g_s5Buy.valid)
      DrawRect(PFX + "S5_BUY", g_s5Buy.time, g_s5Buy.top, tEnd5, g_s5Buy.bottom, InpS5BuyColor);
   else
      ObjectDelete(0, PFX + "S5_BUY");
   if(g_s5Sell.valid)
      DrawRect(PFX + "S5_SELL", g_s5Sell.time, g_s5Sell.top, tEnd5, g_s5Sell.bottom, InpS5SellColor);
   else
      ObjectDelete(0, PFX + "S5_SELL");
   datetime tEnd = now + PeriodSeconds(InpPOITF) * 2;
   if(g_poiBuy.valid)
      DrawRect(PFX + "POI_BUY", g_poiBuy.time, g_poiBuy.top, tEnd, g_poiBuy.bottom, InpDemandColor);
   else
      ObjectDelete(0, PFX + "POI_BUY");
   if(g_poiSell.valid)
      DrawRect(PFX + "POI_SELL", g_poiSell.time, g_poiSell.top, tEnd, g_poiSell.bottom, InpSupplyColor);
   else
      ObjectDelete(0, PFX + "POI_SELL");
  }
//+------------------------------------------------------------------+

void DrawHLine(const string name, const double price, const color c)
  {
   if(ObjectFind(0, name) < 0)
     {
      if(!ObjectCreate(0, name, OBJ_HLINE, 0, 0, price))
         return;
      ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, name, OBJPROP_COLOR, c);
   ObjectMove(0, name, 0, 0, price);
  }

//+------------------------------------------------------------------+
//| No-SL smart trailing + recovery hedge (zone recovery basket)     |
//|  Signal trade opens with NO SL/TP. If it reaches InpBE_R x zone  |
//|  width in profit -> BE + smart micro trail (no hedge needed).    |
//|  If price goes against it by one zone width -> opposite hedge    |
//|  with bigger lot; price back to entry -> same-side order, etc.   |
//|  Whole basket closes at net profit target (with smart giveback   |
//|  trailing) or at the optional emergency equity loss.             |
//+------------------------------------------------------------------+
string GVKey(const string k) { return(StringFormat("M1PS_%s_%I64u_%s", _Symbol, InpMagic, k)); }

double LotStep()
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   return(st > 0.0 ? st : 0.01);
  }

double NormLot(const double lots, const bool roundUp)
  {
   double st   = LotStep();
   double vMin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vMax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double l    = roundUp ? MathCeil(lots / st - 1e-9) * st : MathFloor(lots / st + 1e-9) * st;
   if(l < vMin)
      l = vMin;
   if(vMax > 0.0 && l > vMax)
      l = vMax;
   int    vd = 0;
   double x  = st;
   while(vd < 8 && MathAbs(x - MathRound(x)) > 1e-9)
     {
      x *= 10.0;
      vd++;
     }
   return(NormalizeDouble(l, vd));
  }

//--- money value of a price move for a given lot
double MoneyForMove(const double lots, const double dist)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_PROFIT);
   if(tv <= 0.0)
      tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0.0 || ts <= 0.0)
      return(0.0);
   return(dist / ts * tv * lots);
  }

void SetBasketGeometry(const double openPrice)
  {
   if(g_bk.firstBuy)
     {
      g_bk.zoneHi = openPrice;
      g_bk.zoneLo = openPrice - g_bk.width;
     }
   else
     {
      g_bk.zoneLo = openPrice;
      g_bk.zoneHi = openPrice + g_bk.width;
     }
   if(InpBasketTargetMoney > 0.0)
      g_bk.target = InpBasketTargetMoney;
   else
      g_bk.target = MoneyForMove(InpBaseLot, g_bk.width * InpBasketTargetR);
   GlobalVariableSet(GVKey("W"), g_bk.width);
   GlobalVariableSet(GVKey("P"), openPrice);
  }

//--- rebuild basket from open positions (EA restart)
void RebuildBasket()
  {
   ZeroMemory(g_bk);
   datetime tFirst = 0, tLast = 0;
   double   firstPx = 0.0;
   int      cnt = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsBasketPos())
         continue;
      datetime t   = (datetime)PositionGetInteger(POSITION_TIME);
      bool     buy = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(cnt == 0 || t < tFirst)
        {
         tFirst        = t;
         firstPx       = PositionGetDouble(POSITION_PRICE_OPEN);
         g_bk.firstBuy = buy;
        }
      if(cnt == 0 || t >= tLast)
        {
         tLast        = t;
         g_bk.lastBuy = buy;
         g_bk.lastLot = PositionGetDouble(POSITION_VOLUME);
        }
      cnt++;
     }
   if(cnt == 0)
      return;
   g_bk.active = true;
   g_bk.level  = cnt - 1;
   if(GlobalVariableCheck(GVKey("W")))
     {
      g_bk.width = GlobalVariableGet(GVKey("W"));
      if(GlobalVariableCheck(GVKey("P")))
         firstPx = GlobalVariableGet(GVKey("P"));
      SetBasketGeometry(firstPx);
     }
   else
      GlobalVariableSet(GVKey("P"), firstPx); // width computed once ATR is ready
   PrintFormat("M1PS: basket restored | %d positions | hedge level %d", cnt, g_bk.level);
  }

//--- selected position belongs to this EA and is NOT yet locked in profit (SL beyond entry)
bool IsLockedPos()
  {
   double sl = PositionGetDouble(POSITION_SL);
   if(sl <= 0.0)
      return(false);
   double op = PositionGetDouble(POSITION_PRICE_OPEN);
   bool buy  = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
   return(buy ? sl >= op : sl <= op);
  }

bool IsBasketPos()
  {
   if(PositionGetString(POSITION_SYMBOL) != _Symbol || (ulong)PositionGetInteger(POSITION_MAGIC) != InpMagic)
      return(false);
   return(!IsLockedPos());
  }

int CountBasketPositions()
  {
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsBasketPos())
         continue;
      c++;
     }
   return(c);
  }

void ResetBasket()
  {
   ZeroMemory(g_bk);
   GlobalVariableDel(GVKey("W"));
   GlobalVariableDel(GVKey("P"));
  }

void BasketStats(int &cnt, double &profit, double &lots, bool &anySL)
  {
   cnt = 0;
   profit = 0.0;
   lots = 0.0;
   anySL = false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsBasketPos())
         continue;
      cnt++;
      profit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      lots   += PositionGetDouble(POSITION_VOLUME);
      if(PositionGetDouble(POSITION_SL) > 0.0)
         anySL = true;
     }
  }

void CloseBasket(const string reason)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsBasketPos())
         continue;
      if(!trade.PositionClose(ticket))
         PrintFormat("M1PS: basket close #%I64u failed %u", ticket, trade.ResultRetcode());
     }
   g_bk.closing = true;
   g_lastSignal = "Basket closed: " + reason;
   Print("M1PS: ", g_lastSignal);
   if(CountBasketPositions() == 0)
      ResetBasket();
  }

bool ExecuteHedgeEntry(const bool bull, const double risk, const string name, const MqlTick &now)
  {
   double width = InpHedgeStepATR * g_atr;
   if(InpStepFromSignal)
      width = MathMax(width, risk);
   width = MathMax(width, 3.0 * (now.ask - now.bid)); // zone must be well wider than the spread
   if(width <= 0.0)
      return(false);
   double lots = NormLot(InpBaseLot, false);
   double margin = 0.0;
   if(OrderCalcMargin(bull ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, lots, bull ? now.ask : now.bid, margin) &&
      margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     {
      g_lastSignal = "skipped: not enough free margin";
      return(false);
     }
   trade.SetDeviationInPoints((ulong)MathMax(1.0, MathRound(SlipDist() / _Point)));
   bool ok = bull ? trade.Buy(lots, _Symbol, 0.0, 0.0, 0.0, g_curComment)
                  : trade.Sell(lots, _Symbol, 0.0, 0.0, 0.0, g_curComment);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     {
      g_lastSignal = StringFormat("%s %s send failed: %u %s", bull ? "BUY" : "SELL", name, rc,
                                  trade.ResultRetcodeDescription());
      Print("M1PS: ", g_lastSignal);
      return(false);
     }
   double fill = trade.ResultPrice();
   if(fill <= 0.0)
      fill = bull ? now.ask : now.bid;

   ZeroMemory(g_bk);
   g_bk.active   = true;
   g_bk.firstBuy = bull;
   g_bk.lastBuy  = bull;
   g_bk.lastLot  = lots;
   g_bk.width    = width;
   SetBasketGeometry(fill);

   g_lastEntry = TimeCurrent();
   g_tradesToday++;
   g_lastSignal = StringFormat("%s %s @ %s (%.2f lots, NO SL/TP, zone %.0f pts, target %.2f) %s",
                               bull ? "BUY" : "SELL", name, DoubleToString(fill, _Digits), lots,
                               width / _Point, g_bk.target, TimeToString(now.time, TIME_MINUTES));
   Print("M1PS: ", g_lastSignal);
   return(true);
  }

void ManageBasket(const MqlTick &tk)
  {
   int    cnt = 0;
   double profit = 0.0, lots = 0.0;
   bool   anySL = false;
   BasketStats(cnt, profit, lots, anySL);

   if(cnt == 0)
     {
      if(g_bk.active)
         ResetBasket();
      return;
     }
   if(g_bk.closing)
     {
      CloseBasket("retry close");
      return;
     }
   if(!g_bk.active || cnt != g_bk.level + 1)
      RebuildBasket(); // first run, or a position was closed manually -> resync
//--- width not yet known after a restart -> derive once ATR is ready
   if(g_bk.width <= 0.0)
     {
      if(g_atr <= 0.0)
         return;
      g_bk.width = InpHedgeStepATR * g_atr;
      SetBasketGeometry(GlobalVariableCheck(GVKey("P")) ? GlobalVariableGet(GVKey("P"))
                                                        : (g_bk.firstBuy ? tk.ask : tk.bid));
     }

//--- emergency equity stop (optional)
   if(InpBasketMaxLossPct > 0.0 && profit < 0.0 &&
      -profit >= AccountInfoDouble(ACCOUNT_BALANCE) * InpBasketMaxLossPct / 100.0)
     {
      CloseBasket(StringFormat("emergency loss %.2f", profit));
      return;
     }

//--- hedged basket: close at net profit target with smart giveback trailing
   if(g_bk.level > 0 && g_bk.target > 0.0)
     {
      if(profit >= g_bk.target)
        {
         if(profit > g_bk.peak)
            g_bk.peak = profit;
         if(InpBasketGivebackPct <= 0.0)
           {
            CloseBasket(StringFormat("target hit %.2f", profit));
            return;
           }
        }
      if(g_bk.peak >= g_bk.target && profit <= g_bk.peak * (1.0 - InpBasketGivebackPct / 100.0))
        {
         CloseBasket(StringFormat("profit locked %.2f (peak %.2f)", profit, g_bk.peak));
         return;
        }
     }

//--- smart pair / partial exits inside a hedged basket
   if(g_bk.level > 0 && InpUsePairClose && SmartPairExit())
      return;

//--- single trade already trailing in profit -> no hedging needed
   if(g_bk.level == 0 && anySL)
      return;

//--- next recovery order: alternate sides at the zone edges
   bool   nextBuy = !g_bk.lastBuy;
   bool   hit     = nextBuy ? (tk.ask >= g_bk.zoneHi) : (tk.bid <= g_bk.zoneLo);
   if(!hit)
      return;
   if(InpMaxHedgeLevels > 0 && g_bk.level >= InpMaxHedgeLevels)
      return;
   double lim = MaxSpreadLimit();
   if(lim > 0.0 && SpreadPoints(tk) > 2.0 * lim)
      return; // wait for a sane spread before hedging

   double nextLot = 0.0;
   if(InpHedgeFixedLot > 0.0)
      nextLot = NormLot(InpHedgeFixedLot, false);
   else
      if(InpSmartHedgeLot)
         nextLot = SmartHedgeLot(nextBuy, nextBuy ? tk.ask : tk.bid);
      else
         nextLot = NormLot(g_bk.lastLot * InpHedgeLotMultiplier, true);
   if(nextLot <= 0.0)
      return;
   if(InpMaxTotalLots > 0.0 && lots + nextLot > InpMaxTotalLots + 1e-9)
      return;
   double margin = 0.0;
   if(OrderCalcMargin(nextBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, nextLot,
                      nextBuy ? tk.ask : tk.bid, margin) && margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     {
      g_lastSignal = "hedge skipped: not enough free margin";
      return;
     }

   string cmt = StringFormat("%s_H%d", InpComment, g_bk.level + 1);
   bool ok = nextBuy ? trade.Buy(nextLot, _Symbol, 0.0, 0.0, 0.0, cmt)
                     : trade.Sell(nextLot, _Symbol, 0.0, 0.0, 0.0, cmt);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     {
      PrintFormat("M1PS: hedge send failed %u %s", rc, trade.ResultRetcodeDescription());
      return;
     }
   g_bk.level++;
   g_bk.lastBuy = nextBuy;
   g_bk.lastLot = nextLot;
   g_bk.peak    = 0.0;
   g_lastSignal = StringFormat("RECOVERY HEDGE %d: %s %.2f lots @ %s", g_bk.level, nextBuy ? "BUY" : "SELL",
                               nextLot, DoubleToString(nextBuy ? tk.ask : tk.bid, _Digits));
   Print("M1PS: ", g_lastSignal);
  }

//+------------------------------------------------------------------+
//| Smart profit booking                                             |
//+------------------------------------------------------------------+
//--- book InpPartialBookPct of a position (once, at BE trigger)
void PartialBook(const ulong ticket)
  {
   if(!PositionSelectByTicket(ticket))
      return;
   double vol  = PositionGetDouble(POSITION_VOLUME);
   double vMin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double part = NormLot(vol * InpPartialBookPct / 100.0, false);
   if(part < vMin || vol - part < vMin - 1e-9)
      return; // lot too small to split
   double pnl = PositionGetDouble(POSITION_PROFIT) * part / vol;
   if(trade.PositionClosePartial(ticket, part))
     {
      g_lastSignal = StringFormat("PARTIAL BOOK %.2f lots (+%.2f) - rest on BE + trail", part, pnl);
      Print("M1PS: ", g_lastSignal);
     }
  }

//--- close best winner with worst loser (fully, or loser in parts) when net is positive
bool SmartPairExit()
  {
   ulong  wT = 0, lT = 0;
   double wP = 0.0, lP = 0.0, lV = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsBasketPos())
         continue;
      double pr = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(pr > wP)
        {
         wP = pr;
         wT = ticket;
        }
      if(pr < lP)
        {
         lP = pr;
         lT = ticket;
         lV = PositionGetDouble(POSITION_VOLUME);
        }
     }
   if(wT == 0 || lT == 0 || lV <= 0.0)
      return(false);

   double minNet = (InpPairMinNetMoney > 0.0) ? InpPairMinNetMoney : 0.25 * g_bk.target;
   if(minNet <= 0.0)
      return(false);
   if(wP < InpPairMinWinnerMult * minNet)
      return(false);

//--- full pair: winner covers the whole loser
   if(wP + lP >= minNet)
     {
      bool okW = trade.PositionClose(wT);
      bool okL = trade.PositionClose(lT);
      g_lastSignal = StringFormat("PAIR EXIT: winner +%.2f & loser %.2f closed (net +%.2f)%s",
                                  wP, lP, wP + lP, (okW && okL) ? "" : " [partly failed]");
      Print("M1PS: ", g_lastSignal);
      return(true);
     }

//--- partial pair: winner pays for a PART of the loser
   if(!InpUsePartialPair)
      return(false);
   double lossPerLot = -lP / lV;
   double vClose     = NormLot((wP - minNet) / lossPerLot, false);
   double vMin       = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(vClose < vMin || vClose >= lV - 1e-9)
      return(false);
   double lossPart = -lossPerLot * vClose;
   bool okW = trade.PositionClose(wT);
   bool okL = trade.PositionClosePartial(lT, vClose);
   g_lastSignal = StringFormat("PARTIAL PAIR: winner +%.2f closed, loser cut %.2f lots (%.2f) net +%.2f%s",
                               wP, vClose, lossPart, wP + lossPart, (okW && okL) ? "" : " [partly failed]");
   Print("M1PS: ", g_lastSignal);
   return(true);
  }

//--- net basket P/L (money) if price were at x
double NetAtPrice(const double x)
  {
   double priceLots = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0 || !IsBasketPos())
         continue;
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double vol = PositionGetDouble(POSITION_VOLUME);
      bool   buy = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      priceLots += buy ? (x - op) * vol : (op - x) * vol;
     }
   return(MoneyForMove(1.0, priceLots));
  }

//--- zone-recovery lot: new order + basket = target (+10% cushion) at the exit price
double SmartHedgeLot(const bool buy, const double entry)
  {
   double T = InpRecoveryExitWidth * g_bk.width;
   if(T <= 0.0)
      return(0.0);
   double exitPx   = buy ? entry + T : entry - T;
   double need     = g_bk.target * 1.10 - NetAtPrice(exitPx);
   double perLot   = MoneyForMove(1.0, T);
   if(perLot <= 0.0)
      return(0.0);
   double lots = need / perLot;
   if(lots < g_bk.lastLot)
      lots = g_bk.lastLot; // never shrink the recovery size
   return(NormLot(lots, true));
  }

string BasketText()
  {
   if(!g_bk.active)
      return("Mode: NO SL/TP + smart trail + recovery hedge | Basket: none\n");
   int    cnt = 0;
   double profit = 0.0, lots = 0.0;
   bool   anySL = false;
   BasketStats(cnt, profit, lots, anySL);
   string maxLv = (InpMaxHedgeLevels > 0) ? IntegerToString(InpMaxHedgeLevels) : "unlimited";
   string peakTxt = (g_bk.peak > 0.0) ? StringFormat(" (peak %.2f)", g_bk.peak) : "";
   string state   = (g_bk.level == 0 && anySL) ? "TRAILING in profit" : (g_bk.level == 0 ? "watching" : "RECOVERY");
   string line1 = StringFormat("Basket: %s first | hedges %d/%s | lots %.2f | P/L %.2f | target %.2f%s\n",
                               g_bk.firstBuy ? "BUY" : "SELL", g_bk.level, maxLv, lots, profit, g_bk.target, peakTxt);
   string line2 = StringFormat("Zone: %s - %s | %s\n", DoubleToString(g_bk.zoneLo, _Digits),
                               DoubleToString(g_bk.zoneHi, _Digits), state);
   return(line1 + line2);
  }
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Setup #5: "1-Candle" fresh BOS + engulfed candle POI             |
//|  Step 1  HTF candle body closes through a recent swing (BOS),    |
//|          1-3 clean body closes beyond, never closed back.        |
//|  Step 2  Inside the impulse leg, 1-3 small opposite candles      |
//|          engulfed by a strong candle -> their High/Low = zone.   |
//|  Step 3  First tap of the untouched zone (single use).           |
//|  Step 4  LTF trigger: MSS body close OR pro-trend engulfing.     |
//+------------------------------------------------------------------+
string Zone5Text(const SZone5 &z)
  {
   if(!z.valid)
      return("none");
   return(StringFormat("%s-%s %s", DoubleToString(z.bottom, _Digits), DoubleToString(z.top, _Digits),
                       z.tapped ? "[TAPPED]" : "[waiting]"));
  }

bool ScanZone5(const bool bull, SZone5 &z)
  {
   if(z.valid && z.tapped)
      return(true); // keep the active tapped zone
   MqlRates p[];
   ArraySetAsSeries(p, true);
   int n = CopyRates(_Symbol, InpS5HTF, 0, InpS5Lookback + InpS5StructLookback + 10, p);
   if(n < 30)
      return(false);
   double ab[];
   ArraySetAsSeries(ab, true);
   if(CopyBuffer(g_hATR5, 0, 1, 1, ab) != 1 || ab[0] <= 0.0)
      return(false);
   double atr5 = ab[0];
   datetime used = bull ? g_s5UsedBuy : g_s5UsedSell;
   int k = MathMax(1, InpS5SwingStrength);
   int maxB = MathMin(InpS5Lookback, n - InpS5StructLookback - k - 2);

   for(int b = 1; b <= maxB; b++)
     {
      //--- Step 1: b = first candle whose BODY closes beyond the latest swing
      int sw = -1;
      for(int s = b + 1; s <= b + InpS5StructLookback && s + k < n; s++)
        {
         if(bull ? IsSwingHigh(p, s, k, n) : IsSwingLow(p, s, k, n))
           {
            sw = s;
            break;
           }
        }
      if(sw < 0)
         continue;
      double lvl = bull ? p[sw].high : p[sw].low;
      if(bull ? (p[b].close <= lvl || p[b + 1].close > lvl) : (p[b].close >= lvl || p[b + 1].close < lvl))
         continue;
      //--- the swing must not have been broken by a body close earlier (old structure)
      bool old = false;
      for(int j = b + 1; j < sw; j++)
         if(bull ? (p[j].close > lvl) : (p[j].close < lvl))
           {
            old = true;
            break;
           }
      if(old)
         continue;
      //--- momentum: clean body closes beyond the level in the first 1-3 candles
      int clean = 0;
      for(int j = b; j >= MathMax(1, b - 2); j--)
         if(bull ? (p[j].close > lvl) : (p[j].close < lvl))
            clean++;
      if(clean < MathMax(1, MathMin(3, InpS5MinCleanCloses)))
         continue;
      //--- fresh: no body close back through the level since the break
      bool failed = false;
      for(int j = b - 1; j >= 1; j--)
         if(bull ? (p[j].close < lvl) : (p[j].close > lvl))
           {
            failed = true;
            break;
           }
      if(failed)
         continue;

      //--- impulse leg origin = extreme between the swing and the break
      int L = b;
      for(int j = b + 1; j < sw; j++)
         if(bull ? (p[j].low < p[L].low) : (p[j].high > p[L].high))
            L = j;

      //--- Step 2: engulfing inside the leg (strong candle e engulfs 1-3 small opposite candles)
      for(int e = MathMax(1, b - 2); e < L; e++)
        {
         double body = MathAbs(p[e].close - p[e].open);
         bool   pro  = bull ? (p[e].close > p[e].open) : (p[e].close < p[e].open);
         if(!pro || body < InpS5MinEngulfBodyATR * atr5)
            continue;
         for(int m = 1; m <= MathMax(1, MathMin(3, InpS5MaxEngulfed)); m++)
           {
            if(e + m >= n)
               break;
            bool   allOpp = true;
            double gHi = p[e + 1].high, gLo = p[e + 1].low;
            double bLo = MathMin(p[e + 1].open, p[e + 1].close), bHi = MathMax(p[e + 1].open, p[e + 1].close);
            for(int q = e + 1; q <= e + m; q++)
              {
               bool opp = bull ? (p[q].close < p[q].open) : (p[q].close > p[q].open);
               if(!opp || MathAbs(p[q].close - p[q].open) >= body)
                 {
                  allOpp = false;
                  break;
                 }
               gHi = MathMax(gHi, p[q].high);
               gLo = MathMin(gLo, p[q].low);
               bLo = MathMin(bLo, MathMin(p[q].open, p[q].close));
               bHi = MathMax(bHi, MathMax(p[q].open, p[q].close));
              }
            if(!allOpp)
               break;
            bool engulfed = bull ? (p[e].close > gHi && p[e].open <= bLo)
                                 : (p[e].close < gLo && p[e].open >= bHi);
            if(!engulfed)
               continue;
            if(p[e + m].time == used)
               continue;
            //--- Step 3 precondition: zone untouched since the engulfing candle
            bool touched = false;
            for(int j = e - 1; j >= 1; j--)
               if(bull ? (p[j].low <= gHi) : (p[j].high >= gLo))
                 {
                  touched = true;
                  break;
                 }
            if(touched)
               continue;
            z.valid   = true;
            z.top     = gHi;
            z.bottom  = gLo;
            z.time    = p[e + m].time;
            z.level   = lvl;
            z.tapped  = false;
            z.tapTime = 0;
            return(true);
           }
        }
     }
   ZeroMemory(z);
   return(true);
  }

void UpdateZone5Tap(SZone5 &z, const bool bull, const MqlTick &tk)
  {
   if(!z.valid)
      return;
   if(!z.tapped && (bull ? tk.bid <= z.top : tk.bid >= z.bottom))
     {
      z.tapped  = true;
      z.tapTime = tk.time;
      g_lastSignal = StringFormat("#5 %s zone FIRST TAP %s", bull ? "buy" : "sell", TimeToString(tk.time, TIME_MINUTES));
     }
   if(z.tapped && (long)(tk.time - z.tapTime) > (long)InpS5TapValidMins * 60)
      ZeroMemory(z);
  }

bool Setup5(SZone5 &z, const bool bull, double &sl, string &how)
  {
   if(!z.valid || !z.tapped)
      return(false);
   int n = ArraySize(g_r);
   if(n < 40)
      return(false);
//--- price must be reacting inside / at the zone recently
   bool inZone = false;
   for(int j = 1; j <= 5; j++)
      if(bull ? (g_r[j].low <= z.top) : (g_r[j].high >= z.bottom))
        {
         inZone = true;
         break;
        }
   if(!inZone)
      return(false);
   bool dir = bull ? (g_r[1].close > g_r[1].open) : (g_r[1].close < g_r[1].open);
   if(!dir)
      return(false);

   bool fire = false;
//--- Option A: LTF MSS - first body close through the latest counter-trend swing
   if(InpS5UseMSS)
     {
      int k = 2;
      for(int s = 2; s <= 30 && s + k < n; s++)
        {
         if(!(bull ? IsSwingHigh(g_r, s, k, n) : IsSwingLow(g_r, s, k, n)))
            continue;
         double lv = bull ? g_r[s].high : g_r[s].low;
         bool brk  = bull ? (g_r[1].close > lv && g_r[2].close <= lv) : (g_r[1].close < lv && g_r[2].close >= lv);
         if(brk)
           {
            fire = true;
            how  = "MSS";
           }
         break; // only the most recent swing counts
        }
     }
//--- Option B: nested LTF engulfing rejecting the zone
   if(!fire && InpS5UseEngulf)
     {
      double rng  = g_r[1].high - g_r[1].low;
      double body = MathAbs(g_r[1].close - g_r[1].open);
      bool engulf = bull ? (g_r[2].close < g_r[2].open && g_r[1].close >= g_r[2].open && g_r[1].open <= g_r[2].close)
                         : (g_r[2].close > g_r[2].open && g_r[1].close <= g_r[2].open && g_r[1].open >= g_r[2].close);
      if(engulf && rng > 0.0 && body / rng >= 0.6)
        {
         fire = true;
         how  = "Engulf";
        }
     }
   if(!fire)
      return(false);
//--- SL just beyond the HTF engulfed-candle zone extreme
   sl = bull ? z.bottom - SLBuffer() : z.top + SLBuffer();
   return(true);
  }
//+------------------------------------------------------------------+
