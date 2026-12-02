//+------------------------------------------------------------------+
//|                                    Gold_M1_HedgeFund_Scalper.mq5 |
//|           M1 Gold (XAUUSD) Continuous Trend + DCA + Hedge EA     |
//|         Standard USD Hedging Account | No Hard SL/TP | Profit-Only|
//+------------------------------------------------------------------+
#property copyright "Gold M1 Hedge-Fund Style Scalper"
#property version   "1.03"
#property description "M1 Primary Gold Scalper: Independent Trend Pyramiding, $5 Fixed-Lot DCA, Dynamic Hedge, Capital-Adaptive Virtual Trailing, Strict Slippage-Safe Profit-Only Exits."

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\SymbolInfo.mqh>

//+------------------------------------------------------------------+
//| Enums                                                            |
//+------------------------------------------------------------------+
enum ENUM_TRAIL_MODE
  {
   TRAIL_CAPITAL_PCT = 0,  // % of Account Balance (Capital-Adaptive)
   TRAIL_FIXED_USD   = 1,  // Fixed USD Amount
   TRAIL_PRICE_ATR   = 2   // Price Move / M1 ATR Adaptive
  };

enum ENUM_GLOBAL_TARGET_MODE
  {
   GLOBAL_FIXED_USD   = 0, // Fixed USD Target (e.g. $5,000)
   GLOBAL_BALANCE_PCT = 1  // % of Account Balance
  };

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//+------------------------------------------------------------------+
input group "=== 1. General & M1 Gold Constraints ==="
input string                  InpGoldKeyword          = "XAU";             // Gold Symbol Keyword (e.g. XAU or GOLD)
input bool                    InpStrictGoldCheck      = true;              // Block Non-Gold Symbols
input bool                    InpUseM5Filter          = false;             // Optional M5 Trend Filter (OFF = Pure M1 Speed)
input int                     InpMaxSpreadPoints      = 60;                // Max Allowed Spread (Points)
input ulong                   InpSlippagePoints       = 25;                // Max Slippage (Points)
input bool                    InpUseSessionFilter     = false;             // Enable Trading Hours Filter
input int                     InpSessionStartHour     = 7;                 // Session Start Hour (Server Time)
input int                     InpSessionEndHour       = 21;                // Session End Hour (Server Time)

input group "=== 2. Independent Engine Magic Numbers ==="
input long                    InpMagicTrend           = 1001;              // Engine A: M1 Trend Scalper Magic
input long                    InpMagicDCA             = 2002;              // Engine B: Fixed-Lot DCA Magic
input long                    InpMagicHedge           = 3003;              // Engine C: Dynamic Hedge Magic

input group "=== 3. Engine A: Primary M1 Trend-Riding Scalper ==="
input double                  InpTrendLot             = 0.02;              // Trend Fixed Lot Size (USD Account)
input double                  InpTrendStepUSD         = 1.50;              // Trend Pyramid Step (Gold $ Price Move)
input int                     InpMaxTrendOrders       = 25;                // Max Simultaneous Trend Orders Per Side
input int                     InpFastEMA              = 9;                 // M1 Fast EMA Period
input int                     InpSlowEMA              = 21;                // M1 Slow EMA Period
input int                     InpRSIPeriod            = 14;                // M1 RSI Period
input double                  InpRSIBuyMin            = 52.0;              // M1 RSI Min for Buy Momentum
input double                  InpRSISellMax           = 48.0;              // M1 RSI Max for Sell Momentum
input int                     InpATRPeriod            = 14;                // M1 ATR Period
input double                  InpMinATRPrice          = 0.25;              // Min M1 ATR ($ Price) to Avoid Dead Market

input group "=== 4. Engine B: Independent Fixed-Lot DCA ==="
input double                  InpDCALot               = 0.02;              // DCA Fixed Lot Size (No Martingale)
input double                  InpDCAStepUSD           = 5.00;              // DCA Adverse Grid Step ($5.00 Price Move)
input int                     InpMaxDCAOrders         = 20;                // Max DCA Orders Per Side
input double                  InpDCABasketProfitUSD   = 10.00;             // Min Retracement Profit ($) to Trail/Close DCA Basket

input group "=== 5. Engine C: Dynamic Hedge & Profit-Offset ==="
input bool                    InpUseAutoHedge         = true;              // Enable Dynamic Auto-Hedge
input int                     InpHedgeTriggerDCALevel = 3;                 // Trigger Hedge After X DCA Levels
input double                  InpHedgeTriggerUSD      = 15.00;             // OR Trigger Hedge After $ Price Adverse Move
input double                  InpHedgeLotRatio        = 0.50;              // Hedge Lot Ratio of Net Imbalance (0.50 = 50%)
input int                     InpMaxHedgeOrders       = 5;                 // Max Active Hedge Orders
input bool                    InpUseProfitOffset      = false;             // Profit-Offset Pruning (OFF by default: never close single losing leg early)
input double                  InpOffsetMinNetUSD      = 1000.00;           // Min Net Profit Buffer ($) if Offset Pruning is ON

input group "=== 6. Global Combined Portfolio Close (Buy + Sell) ==="
input ENUM_GLOBAL_TARGET_MODE InpGlobalTargetMode     = GLOBAL_FIXED_USD;  // Global Target Mode
input double                  InpGlobalMinProfitUSD   = 5000.0;            // Global Min Net Profit ($) [Fixed Mode]
input double                  InpGlobalTargetPct      = 5.0;               // Global Min Net Profit (% Balance) [Pct Mode]
input double                  InpMinWinningPct        = 55.0;              // Min % of Open Positions in Profit Required
input bool                    InpUseGlobalTrailing    = true;              // Enable Global Portfolio Virtual Trailing
input double                  InpGlobalTrailStepUSD   = 250.0;             // Global Virtual Trail Pullback ($)

input group "=== 7. Customizable Capital-Adaptive Virtual Trailing ==="
input ENUM_TRAIL_MODE         InpTrailMode            = TRAIL_CAPITAL_PCT; // Virtual Trailing Calculation Mode
input double                  InpTrailStartPct        = 0.50;              // [Capital %] Activate Trail at % of Balance
input double                  InpTrailDistPct         = 0.20;              // [Capital %] Trail Pullback Distance (% of Balance)
input double                  InpTrailStartUSD        = 15.0;              // [Fixed USD] Activate Trail at $ Profit
input double                  InpTrailDistUSD         = 5.0;               // [Fixed USD] Trail Pullback Distance ($)
input double                  InpTrailStartPrice      = 1.50;              // [Price/ATR] Activate Trail at $ Price Move
input double                  InpTrailATRMult         = 1.20;              // [Price/ATR] Trail Distance = M1 ATR * Multiplier
input bool                    InpUseStepLock          = true;              // Tighten Trail Automatically as Profit Grows
input double                  InpStepLockFactor       = 0.65;              // Tightened Trail Factor (0.65 = 35% Tighter)
input double                  InpMinCloseProfitUSD    = 100.0;             // Slippage Cushion: Min Profit ($) Required to Close Individual Trade

input group "=== 8. Risk Guardrails & Manual Supervision ==="
input double                  InpMinMarginLevelPct    = 150.0;             // Min Margin Level % (Pauses New Entries Only)
input bool                    InpAllowForceCloseBtn   = false;             // Allow Close-All Button Even if Net P/L <= 0
input bool                    InpShowDashboard        = true;              // Show Interactive On-Chart HUD

input group "=== 9. Optional Extras (defaults = original v1.01 behaviour) ==="
input bool                    InpSignalOnClosedBar    = false;             // Engine A: read signals on closed M1 bar (true) or live bar (false)
input bool                    InpHedgeIncludeTrend    = false;             // Engine C: count Trend lots too when sizing/triggering hedge
input double                  InpEquityStopPct        = 0.0;               // Equity stop: close all EA trades at this % below balance (0 = OFF)

input group "=== 10. Smart DCA (v1.03 - always ON, DCA never pauses) ==="
input double                  InpDCAStepGrowth        = 1.25;              // Each next DCA step = previous step x this ($5, $6.25, $7.8 ...)
input double                  InpDCAATRMult           = 1.5;               // DCA step is at least M15 ATR x this (wider in fast markets)
input double                  InpCounterRSI           = 75.0;              // DCA against M15 trend only when M15 RSI >= this (sell) / <= 100-this (buy)
input double                  InpExpoFullLots         = 20.0;              // Full DCA lot while net exposure on that side <= this
input double                  InpExpoMinLots          = 60.0;              // Smallest DCA lot from this net exposure
input double                  InpExpoMinFactor        = 0.2;               // Smallest DCA lot = DCA lot x this (never 0)

//+------------------------------------------------------------------+
//| Structures & Global State                                        |
//+------------------------------------------------------------------+
struct STrailItem
  {
   ulong  ticket;
   double peakProfitUSD;
   double peakPrice;
   bool   active;
  };

struct SBasketStats
  {
   int    count;
   double totalLots;
   double netProfitUSD;
   double highestPrice;
   double lowestPrice;
   double lastOpenPrice;
   datetime lastOpenTime;
  };

CTrade        g_trade;
CPositionInfo g_pos;
CSymbolInfo   g_sym;

int           g_hFastEMA_M1 = INVALID_HANDLE;
int           g_hSlowEMA_M1 = INVALID_HANDLE;
int           g_hRSI_M1     = INVALID_HANDLE;
int           g_hATR_M1     = INVALID_HANDLE;
int           g_hFastEMA_M5 = INVALID_HANDLE;
int           g_hSlowEMA_M5 = INVALID_HANDLE;
int           g_hATR_M15    = INVALID_HANDLE;   // v1.03 smart DCA
int           g_hRSI_M15    = INVALID_HANDLE;
int           g_hFast_M15   = INVALID_HANDLE;
int           g_hSlow_M15   = INVALID_HANDLE;
datetime      g_lastDCABuyBar  = 0;
datetime      g_lastDCASellBar = 0;

STrailItem    g_trails[];
bool          g_pausedEntries       = false;
bool          g_globalTrailActive   = false;
double        g_globalPeakProfitUSD = 0.0;
double        g_globalLockProfitUSD = 0.0;

bool          g_dcaBuyTrailActive   = false;
double        g_dcaBuyPeakUSD       = 0.0;
bool          g_dcaSellTrailActive  = false;
double        g_dcaSellPeakUSD      = 0.0;

const string  HUD_PREFIX            = "GHF_";
const string  BTN_PAUSE             = "GHF_BTN_PAUSE";
const string  BTN_HEDGE             = "GHF_BTN_HEDGE";
const string  BTN_CLOSE_ALL         = "GHF_BTN_CLOSE_ALL";
const string  BTN_CLOSE_BUY         = "GHF_BTN_CLOSE_BUY";
const string  BTN_CLOSE_SELL        = "GHF_BTN_CLOSE_SELL";

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
   if(!g_sym.Name(_Symbol))
     {
      Print("ERROR: Failed to initialize symbol info.");
      return(INIT_FAILED);
     }
   g_sym.RefreshRates();

   // Verify Hedging Account (required for simultaneous Buy + Sell)
   ENUM_ACCOUNT_MARGIN_MODE marginMode = (ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE);
   if(marginMode != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      Alert("Gold M1 HedgeFund Scalper requires a HEDGING MT5 account! Current account is Netting.");
      Print("ERROR: Account is not Hedging mode.");
      return(INIT_FAILED);
     }

   // Verify Gold Symbol
   if(InpStrictGoldCheck)
     {
      string symUpper = _Symbol;
      StringToUpper(symUpper);
      string keyUpper = InpGoldKeyword;
      StringToUpper(keyUpper);
      if(StringFind(symUpper, keyUpper) < 0 && StringFind(symUpper, "GOLD") < 0)
        {
         Alert("This EA is locked to Gold (XAUUSD). Current symbol: ", _Symbol);
         return(INIT_FAILED);
        }
     }

   // Configure Trade Object
   g_trade.SetDeviationInPoints(InpSlippagePoints);
   g_trade.SetAsyncMode(false);
   g_trade.SetTypeFillingBySymbol(_Symbol);   // v1.02: use the filling mode the broker allows for this symbol

   // Create M1 Primary Indicator Handles
   g_hFastEMA_M1 = iMA(_Symbol, PERIOD_M1, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
   g_hSlowEMA_M1 = iMA(_Symbol, PERIOD_M1, InpSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
   g_hRSI_M1     = iRSI(_Symbol, PERIOD_M1, InpRSIPeriod, PRICE_CLOSE);
   g_hATR_M1     = iATR(_Symbol, PERIOD_M1, InpATRPeriod);

   if(g_hFastEMA_M1 == INVALID_HANDLE || g_hSlowEMA_M1 == INVALID_HANDLE ||
      g_hRSI_M1 == INVALID_HANDLE || g_hATR_M1 == INVALID_HANDLE)
     {
      Print("ERROR: Failed to create M1 indicator handles.");
      return(INIT_FAILED);
     }

   g_hATR_M15  = iATR(_Symbol, PERIOD_M15, InpATRPeriod);
   g_hRSI_M15  = iRSI(_Symbol, PERIOD_M15, InpRSIPeriod, PRICE_CLOSE);
   g_hFast_M15 = iMA(_Symbol, PERIOD_M15, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
   g_hSlow_M15 = iMA(_Symbol, PERIOD_M15, InpSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
   if(g_hATR_M15 == INVALID_HANDLE || g_hRSI_M15 == INVALID_HANDLE || g_hFast_M15 == INVALID_HANDLE || g_hSlow_M15 == INVALID_HANDLE)
     {
      Print("ERROR: Failed to create M15 smart-DCA handles.");
      return(INIT_FAILED);
     }

   if(InpUseM5Filter)
     {
      g_hFastEMA_M5 = iMA(_Symbol, PERIOD_M5, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
      g_hSlowEMA_M5 = iMA(_Symbol, PERIOD_M5, InpSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
      if(g_hFastEMA_M5 == INVALID_HANDLE || g_hSlowEMA_M5 == INVALID_HANDLE)
        {
         Print("ERROR: Failed to create M5 indicator handles.");
         return(INIT_FAILED);
        }
     }

   if(InpShowDashboard)
      CreateDashboard();

   Print("Gold M1 HedgeFund Scalper v1.03 initialized on ", _Symbol, " (No Hard SL/TP | Strict Profit-Only Exit).");
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_hFastEMA_M1 != INVALID_HANDLE) IndicatorRelease(g_hFastEMA_M1);
   if(g_hSlowEMA_M1 != INVALID_HANDLE) IndicatorRelease(g_hSlowEMA_M1);
   if(g_hRSI_M1     != INVALID_HANDLE) IndicatorRelease(g_hRSI_M1);
   if(g_hATR_M1     != INVALID_HANDLE) IndicatorRelease(g_hATR_M1);
   if(g_hFastEMA_M5 != INVALID_HANDLE) IndicatorRelease(g_hFastEMA_M5);
   if(g_hSlowEMA_M5 != INVALID_HANDLE) IndicatorRelease(g_hSlowEMA_M5);
   if(g_hATR_M15    != INVALID_HANDLE) IndicatorRelease(g_hATR_M15);
   if(g_hRSI_M15    != INVALID_HANDLE) IndicatorRelease(g_hRSI_M15);
   if(g_hFast_M15   != INVALID_HANDLE) IndicatorRelease(g_hFast_M15);
   if(g_hSlow_M15   != INVALID_HANDLE) IndicatorRelease(g_hSlow_M15);

   ObjectsDeleteAll(0, HUD_PREFIX);
  }

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
  {
   if(!g_sym.RefreshRates())
      return;

   // 0. Optional equity stop (OFF when InpEquityStopPct = 0)
   if(InpEquityStopPct > 0.0)
     {
      double bal = AccountInfoDouble(ACCOUNT_BALANCE);
      double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
      if(bal > 0.0 && (bal - eq) / bal * 100.0 >= InpEquityStopPct && CountOurPositions() > 0)
        {
         CloseAllOurPositionsWinnersFirst();
         g_pausedEntries = true;
         Alert("Gold M1 HF Scalper: EQUITY STOP ", DoubleToString(InpEquityStopPct, 1),
               "% hit - all EA trades closed, new entries PAUSED (press RESUME to restart).");
         if(InpShowDashboard) UpdateDashboard();
         return;
        }
     }

   // 1. Always run Profit-Only Exits & Virtual Trailing first (even when paused)
   CleanupTrailArray();
   if(ManageGlobalPortfolioExit())
     {
      if(InpShowDashboard) UpdateDashboard();
      return;
     }

   ManageTrendAndHedgeVirtualTrailing();
   ManageDCABasketExits();

   if(InpUseProfitOffset)
      ManageProfitOffsetPruning();

   // 2. Entry Guardrails (Manual Pause, Spread, Session, Margin Shield)
   if(!g_pausedEntries && IsEntryAllowed())
     {
      // Engine A: Primary M1 Continuous Trend-Riding Scalper (never blocked by DCA/Hedge)
      ManageEngineA_M1TrendScalper();

      // Engine B: Independent $5 Fixed-Lot DCA Engine
      ManageEngineB_FixedLotDCA();

      // Engine C: Dynamic Delta-Hedge Engine
      if(InpUseAutoHedge)
         ManageEngineC_DynamicHedge();
     }

   if(InpShowDashboard)
      UpdateDashboard();
  }

//+------------------------------------------------------------------+
//| Helper: Normalize Lot Size to Broker Limits                      |
//+------------------------------------------------------------------+
double NormalizeLot(double lots)
  {
   double minLot  = g_sym.LotsMin();
   double maxLot  = g_sym.LotsMax();
   double stepLot = g_sym.LotsStep();

   if(stepLot <= 0.0) stepLot = 0.01;
   double norm = MathFloor(lots / stepLot) * stepLot;
   if(norm < minLot) norm = minLot;
   if(norm > maxLot) norm = maxLot;
   return NormalizeDouble(norm, 2);
  }

//+------------------------------------------------------------------+
//| Helper: Position Net Profit (Profit + Swap)                      |
//+------------------------------------------------------------------+
double GetCurrentPosNetProfit()
  {
   return (g_pos.Profit() + g_pos.Swap());
  }

//+------------------------------------------------------------------+
//| Helper: Count this EA's open positions on the symbol             |
//+------------------------------------------------------------------+
int CountOurPositions()
  {
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
      if(g_pos.SelectByIndex(i) && g_pos.Symbol() == _Symbol && IsOurMagic(g_pos.Magic()))
         n++;
   return n;
  }

//+------------------------------------------------------------------+
//| Helper: Check if Magic belongs to this EA                        |
//+------------------------------------------------------------------+
bool IsOurMagic(long magic)
  {
   return (magic == InpMagicTrend || magic == InpMagicDCA || magic == InpMagicHedge);
  }

//+------------------------------------------------------------------+
//| Helper: Entry Guardrails (Spread, Session, Margin Shield)        |
//+------------------------------------------------------------------+
bool IsEntryAllowed()
  {
   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(spread > InpMaxSpreadPoints)
      return false;

   if(InpUseSessionFilter)
     {
      MqlDateTime dt;
      TimeCurrent(dt);
      if(InpSessionStartHour <= InpSessionEndHour)
        {
         if(dt.hour < InpSessionStartHour || dt.hour >= InpSessionEndHour)
            return false;
        }
      else
        {
         if(dt.hour < InpSessionStartHour && dt.hour >= InpSessionEndHour)
            return false;
        }
     }

   double marginUsed  = AccountInfoDouble(ACCOUNT_MARGIN);
   double marginLevel = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   if(marginUsed > 0.0 && marginLevel < InpMinMarginLevelPct)
      return false;

   return true;
  }

//+------------------------------------------------------------------+
//| Helper: Read Indicator Buffer Value                              |
//+------------------------------------------------------------------+
bool GetIndValue(int handle, int shift, double &val)
  {
   double buf[];
   ArraySetAsSeries(buf, true);
   if(CopyBuffer(handle, 0, shift, 1, buf) < 1)
      return false;
   val = buf[0];
   return true;
  }

//+------------------------------------------------------------------+
//| Helper: Collect Basket Stats by Magic & Type                     |
//+------------------------------------------------------------------+
void GetBasketStats(long magicFilter, ENUM_POSITION_TYPE posType, SBasketStats &st)
  {
   st.count         = 0;
   st.totalLots     = 0.0;
   st.netProfitUSD  = 0.0;
   st.highestPrice  = 0.0;
   st.lowestPrice   = DBL_MAX;
   st.lastOpenPrice = 0.0;
   st.lastOpenTime  = 0;

   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
     {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol) continue;
      if(magicFilter >= 0 && g_pos.Magic() != magicFilter) continue;
      if(magicFilter < 0 && !IsOurMagic(g_pos.Magic())) continue;
      if(g_pos.PositionType() != posType) continue;

      double op = g_pos.PriceOpen();
      datetime ot = g_pos.Time();

      st.count++;
      st.totalLots    += g_pos.Volume();
      st.netProfitUSD += GetCurrentPosNetProfit();

      if(op > st.highestPrice) st.highestPrice = op;
      if(op < st.lowestPrice)  st.lowestPrice  = op;
      if(ot >= st.lastOpenTime)
        {
         st.lastOpenTime  = ot;
         st.lastOpenPrice = op;
        }
     }
  }

//+------------------------------------------------------------------+
//| Helper: Open Order Strictly with SL = 0 and TP = 0               |
//+------------------------------------------------------------------+
bool OpenOrderNoSLTP(ENUM_ORDER_TYPE orderType, double lot, long magic, string comment)
  {
   g_trade.SetExpertMagicNumber(magic);
   double normLot = NormalizeLot(lot);

   if(orderType == ORDER_TYPE_BUY)
      return g_trade.Buy(normLot, _Symbol, 0.0, 0.0, 0.0, comment);
   else if(orderType == ORDER_TYPE_SELL)
      return g_trade.Sell(normLot, _Symbol, 0.0, 0.0, 0.0, comment);

   return false;
  }

//+------------------------------------------------------------------+
//| ENGINE A: Primary M1 Continuous Trend-Riding Scalper             |
//+------------------------------------------------------------------+
void ManageEngineA_M1TrendScalper()
  {
   double fast0, fast1, slow0, slow1, rsi0, atr0;
   int sh = InpSignalOnClosedBar ? 1 : 0;   // 0 = live bar (original), 1 = last closed bar
   if(!GetIndValue(g_hFastEMA_M1, sh, fast0) || !GetIndValue(g_hFastEMA_M1, sh + 1, fast1)) return;
   if(!GetIndValue(g_hSlowEMA_M1, sh, slow0) || !GetIndValue(g_hSlowEMA_M1, sh + 1, slow1)) return;
   if(!GetIndValue(g_hRSI_M1, sh, rsi0)      || !GetIndValue(g_hATR_M1, sh, atr0))      return;

   if(atr0 < InpMinATRPrice)
      return;

   bool m5Bull = true, m5Bear = true;
   if(InpUseM5Filter)
     {
      double f5, s5;
      if(GetIndValue(g_hFastEMA_M5, sh, f5) && GetIndValue(g_hSlowEMA_M5, sh, s5))
        {
         m5Bull = (f5 > s5);
         m5Bear = (f5 < s5);
        }
     }

   bool buySignal  = (fast0 > slow0 && fast0 > fast1 && rsi0 >= InpRSIBuyMin && m5Bull);
   bool sellSignal = (fast0 < slow0 && fast0 < fast1 && rsi0 <= InpRSISellMax && m5Bear);

   double ask = g_sym.Ask();
   double bid = g_sym.Bid();

   if(buySignal)
     {
      SBasketStats buyTrend;
      GetBasketStats(InpMagicTrend, POSITION_TYPE_BUY, buyTrend);

      if(buyTrend.count == 0)
         OpenOrderNoSLTP(ORDER_TYPE_BUY, InpTrendLot, InpMagicTrend, "M1_Trend_Buy_Init");
      else if(buyTrend.count < InpMaxTrendOrders)
        {
         if(ask >= buyTrend.highestPrice + InpTrendStepUSD)
            OpenOrderNoSLTP(ORDER_TYPE_BUY, InpTrendLot, InpMagicTrend, "M1_Trend_Buy_Pyr");
        }
     }

   if(sellSignal)
     {
      SBasketStats sellTrend;
      GetBasketStats(InpMagicTrend, POSITION_TYPE_SELL, sellTrend);

      if(sellTrend.count == 0)
         OpenOrderNoSLTP(ORDER_TYPE_SELL, InpTrendLot, InpMagicTrend, "M1_Trend_Sell_Init");
      else if(sellTrend.count < InpMaxTrendOrders)
        {
         if(bid <= sellTrend.lowestPrice - InpTrendStepUSD)
            OpenOrderNoSLTP(ORDER_TYPE_SELL, InpTrendLot, InpMagicTrend, "M1_Trend_Sell_Pyr");
        }
     }
  }

//+------------------------------------------------------------------+
//| ENGINE B: Smart DCA (v1.03) - never pauses, adds wisely          |
//|  1) Step grows each level: step x InpDCAStepGrowth^levels        |
//|  2) Step is at least M15 ATR x InpDCAATRMult                     |
//|  3) Needs a closed M1 candle back in favour (reversal confirm)   |
//|  4) Lot shrinks as net exposure on that side grows (never 0)     |
//|  5) Against the M15 trend only at RSI extremes                   |
//+------------------------------------------------------------------+
double ExposureFactor(const double net, const int dir)
  {
   double same = net * dir;                         // exposure already on the side we are adding to
   if(same <= InpExpoFullLots) return 1.0;
   if(same >= InpExpoMinLots || InpExpoMinLots <= InpExpoFullLots) return InpExpoMinFactor;
   return 1.0 - (1.0 - InpExpoMinFactor) * (same - InpExpoFullLots) / (InpExpoMinLots - InpExpoFullLots);
  }

void ManageEngineB_FixedLotDCA()
  {
   double ask = g_sym.Ask();
   double bid = g_sym.Bid();

   double atr15 = 0.0, rsi15 = 50.0, f15 = 0.0, s15 = 0.0;
   GetIndValue(g_hATR_M15, 1, atr15);
   GetIndValue(g_hRSI_M15, 1, rsi15);
   int tr15 = 0;
   if(GetIndValue(g_hFast_M15, 1, f15) && GetIndValue(g_hSlow_M15, 1, s15))
      tr15 = (f15 > s15) ? 1 : (f15 < s15 ? -1 : 0);
   double baseStep = MathMax(InpDCAStepUSD, atr15 * InpDCAATRMult);

   double   o1 = iOpen(_Symbol, PERIOD_M1, 1), c1 = iClose(_Symbol, PERIOD_M1, 1);
   datetime m1Bar = iTime(_Symbol, PERIOD_M1, 0);

   SBasketStats allBuy, allSell;
   GetBasketStats(-1, POSITION_TYPE_BUY,  allBuy);
   GetBasketStats(-1, POSITION_TYPE_SELL, allSell);
   double net = allBuy.totalLots - allSell.totalLots;

   //--- BUY DCA (price falling)
   SBasketStats buyTrend, buyDCA;
   GetBasketStats(InpMagicTrend, POSITION_TYPE_BUY, buyTrend);
   GetBasketStats(InpMagicDCA,   POSITION_TYPE_BUY, buyDCA);
   if(buyDCA.count < InpMaxDCAOrders && m1Bar != g_lastDCABuyBar)
     {
      double refBuyPrice = 0.0;
      if(buyDCA.count > 0)        refBuyPrice = buyDCA.lowestPrice;
      else if(buyTrend.count > 0) refBuyPrice = buyTrend.lowestPrice;
      double step     = baseStep * MathPow(InpDCAStepGrowth, buyDCA.count);
      bool   far      = refBuyPrice > 0.0 && ask <= refBuyPrice - step;
      bool   reversal = c1 > o1;                                     // last M1 candle closed up
      bool   allowed  = (tr15 >= 0) || (rsi15 <= 100.0 - InpCounterRSI);
      if(far && reversal && allowed)
        {
         double lot = InpDCALot * ExposureFactor(net, 1);
         if(OpenOrderNoSLTP(ORDER_TYPE_BUY, lot, InpMagicDCA, StringFormat("DCA_Buy_L%d", buyDCA.count + 1)))
            g_lastDCABuyBar = m1Bar;
        }
     }

   //--- SELL DCA (price rising)
   SBasketStats sellTrend, sellDCA;
   GetBasketStats(InpMagicTrend, POSITION_TYPE_SELL, sellTrend);
   GetBasketStats(InpMagicDCA,   POSITION_TYPE_SELL, sellDCA);
   if(sellDCA.count < InpMaxDCAOrders && m1Bar != g_lastDCASellBar)
     {
      double refSellPrice = 0.0;
      if(sellDCA.count > 0)        refSellPrice = sellDCA.highestPrice;
      else if(sellTrend.count > 0) refSellPrice = sellTrend.highestPrice;
      double step     = baseStep * MathPow(InpDCAStepGrowth, sellDCA.count);
      bool   far      = refSellPrice > 0.0 && bid >= refSellPrice + step;
      bool   reversal = c1 < o1;                                     // last M1 candle closed down
      bool   allowed  = (tr15 <= 0) || (rsi15 >= InpCounterRSI);
      if(far && reversal && allowed)
        {
         double lot = InpDCALot * ExposureFactor(net, -1);
         if(OpenOrderNoSLTP(ORDER_TYPE_SELL, lot, InpMagicDCA, StringFormat("DCA_Sell_L%d", sellDCA.count + 1)))
            g_lastDCASellBar = m1Bar;
        }
     }
  }

//+------------------------------------------------------------------+
//| ENGINE C: Dynamic Delta-Hedge Manager                            |
//+------------------------------------------------------------------+
void ManageEngineC_DynamicHedge()
  {
   SBasketStats buyDCA, sellDCA, buyHedge, sellHedge, buyTr, sellTr;
   GetBasketStats(InpMagicDCA,   POSITION_TYPE_BUY,  buyDCA);
   GetBasketStats(InpMagicDCA,   POSITION_TYPE_SELL, sellDCA);
   GetBasketStats(InpMagicHedge, POSITION_TYPE_BUY,  buyHedge);
   GetBasketStats(InpMagicHedge, POSITION_TYPE_SELL, sellHedge);
   GetBasketStats(InpMagicTrend, POSITION_TYPE_BUY,  buyTr);
   GetBasketStats(InpMagicTrend, POSITION_TYPE_SELL, sellTr);

   // v1.02 option: treat Trend + DCA as one exposure per side when sizing / triggering the hedge
   if(InpHedgeIncludeTrend)
     {
      if(buyTr.count > 0)
        {
         buyDCA.totalLots += buyTr.totalLots;
         buyDCA.highestPrice = MathMax(buyDCA.highestPrice, buyTr.highestPrice);
         buyDCA.count += buyTr.count;
        }
      if(sellTr.count > 0)
        {
         sellDCA.totalLots += sellTr.totalLots;
         sellDCA.lowestPrice = MathMin(sellDCA.lowestPrice, sellTr.lowestPrice);
         sellDCA.count += sellTr.count;
        }
     }

   int totalHedges = buyHedge.count + sellHedge.count;
   if(totalHedges >= InpMaxHedgeOrders)
      return;

   double bid = g_sym.Bid();
   double ask = g_sym.Ask();

   if(buyDCA.count > 0)
     {
      double adverseBuyMove = buyDCA.highestPrice - bid;
      if((buyDCA.count >= InpHedgeTriggerDCALevel || adverseBuyMove >= InpHedgeTriggerUSD) &&
         sellHedge.totalLots < buyDCA.totalLots * InpHedgeLotRatio)
        {
         double neededLot = (buyDCA.totalLots * InpHedgeLotRatio) - sellHedge.totalLots;
         if(neededLot >= g_sym.LotsMin())
            OpenOrderNoSLTP(ORDER_TYPE_SELL, neededLot, InpMagicHedge, "Hedge_Sell_Auto");
        }
     }

   if(sellDCA.count > 0)
     {
      double adverseSellMove = ask - sellDCA.lowestPrice;
      if((sellDCA.count >= InpHedgeTriggerDCALevel || adverseSellMove >= InpHedgeTriggerUSD) &&
         buyHedge.totalLots < sellDCA.totalLots * InpHedgeLotRatio)
        {
         double neededLot = (sellDCA.totalLots * InpHedgeLotRatio) - buyHedge.totalLots;
         if(neededLot >= g_sym.LotsMin())
            OpenOrderNoSLTP(ORDER_TYPE_BUY, neededLot, InpMagicHedge, "Hedge_Buy_Auto");
        }
     }
  }

//+------------------------------------------------------------------+
//| Virtual Trailing Calculator (Capital-Adaptive / USD / Price-ATR) |
//+------------------------------------------------------------------+
void GetVirtualTrailParamsUSD(double posLots, double &startUSD, double &distUSD)
  {
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double tickVal = g_sym.TickValue();
   double tickSz  = g_sym.TickSize();
   double usdPerPriceUnit = (tickSz > 0.0) ? (tickVal / tickSz) * posLots : 100.0 * posLots;

   if(InpTrailMode == TRAIL_CAPITAL_PCT)
     {
      startUSD = balance * (InpTrailStartPct / 100.0);
      distUSD  = balance * (InpTrailDistPct  / 100.0);
     }
   else if(InpTrailMode == TRAIL_FIXED_USD)
     {
      startUSD = InpTrailStartUSD;
      distUSD  = InpTrailDistUSD;
     }
   else // TRAIL_PRICE_ATR
     {
      double atr = InpMinATRPrice;
      GetIndValue(g_hATR_M1, 0, atr);
      if(atr < InpMinATRPrice) atr = InpMinATRPrice;

      startUSD = InpTrailStartPrice * usdPerPriceUnit;
      distUSD  = (atr * InpTrailATRMult) * usdPerPriceUnit;
     }

   if(startUSD < InpMinCloseProfitUSD * 2.0) startUSD = InpMinCloseProfitUSD * 2.0;
   if(distUSD  < InpMinCloseProfitUSD)       distUSD  = InpMinCloseProfitUSD;
   if(distUSD >= startUSD) distUSD = startUSD * 0.50;
  }

//+------------------------------------------------------------------+
//| Trail Array Helpers                                              |
//+------------------------------------------------------------------+
int FindOrAddTrail(ulong ticket)
  {
   int sz = ArraySize(g_trails);
   for(int i = 0; i < sz; i++)
      if(g_trails[i].ticket == ticket)
         return i;

   ArrayResize(g_trails, sz + 1);
   g_trails[sz].ticket        = ticket;
   g_trails[sz].peakProfitUSD = 0.0;
   g_trails[sz].peakPrice     = 0.0;
   g_trails[sz].active        = false;
   return sz;
  }

void CleanupTrailArray()
  {
   int sz = ArraySize(g_trails);
   for(int i = sz - 1; i >= 0; i--)
     {
      if(!PositionSelectByTicket(g_trails[i].ticket))
        {
         for(int j = i; j < sz - 1; j++)
            g_trails[j] = g_trails[j + 1];
         sz--;
         ArrayResize(g_trails, sz);
        }
     }
  }

//+------------------------------------------------------------------+
//| Manage Virtual Smart Trailing for Trend (1001) & Hedge (3003)    |
//+------------------------------------------------------------------+
void ManageTrendAndHedgeVirtualTrailing()
  {
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol) continue;

      long magic = g_pos.Magic();
      if(magic != InpMagicTrend && magic != InpMagicHedge) continue;

      ulong  ticket    = g_pos.Ticket();
      double netProfit = GetCurrentPosNetProfit();
      double lots      = g_pos.Volume();

      double startUSD, distUSD;
      GetVirtualTrailParamsUSD(lots, startUSD, distUSD);

      int idx = FindOrAddTrail(ticket);

      if(netProfit >= startUSD)
        {
         g_trails[idx].active = true;
         if(netProfit > g_trails[idx].peakProfitUSD)
            g_trails[idx].peakProfitUSD = netProfit;
        }

      if(g_trails[idx].active)
        {
         double effDist = distUSD;
         if(InpUseStepLock && g_trails[idx].peakProfitUSD >= startUSD * 2.0)
            effDist = distUSD * InpStepLockFactor;

         double lockLevelUSD = MathMax(InpMinCloseProfitUSD, g_trails[idx].peakProfitUSD - effDist);

         // Strict Slippage-Safe Profit-Only Exit: never close if profit dipped below cushion
         if(netProfit <= lockLevelUSD && netProfit >= InpMinCloseProfitUSD)
            g_trade.PositionClose(ticket);
        }
     }
  }

//+------------------------------------------------------------------+
//| Manage DCA Retracement Basket Exits (Profit-Only Virtual Trail)  |
//+------------------------------------------------------------------+
void ManageDCABasketExits()
  {
   // Buy DCA Basket
   SBasketStats buyDCA;
   GetBasketStats(InpMagicDCA, POSITION_TYPE_BUY, buyDCA);
   if(buyDCA.count == 0)
     {
      g_dcaBuyTrailActive = false;
      g_dcaBuyPeakUSD     = 0.0;
     }
   else
     {
      double startUSD, distUSD;
      GetVirtualTrailParamsUSD(buyDCA.totalLots, startUSD, distUSD);
      double targetStart = MathMax(InpDCABasketProfitUSD, startUSD);

      if(buyDCA.netProfitUSD >= targetStart)
        {
         g_dcaBuyTrailActive = true;
         if(buyDCA.netProfitUSD > g_dcaBuyPeakUSD)
            g_dcaBuyPeakUSD = buyDCA.netProfitUSD;
        }

      if(g_dcaBuyTrailActive)
        {
         double lockUSD = MathMax(InpDCABasketProfitUSD * 0.50, g_dcaBuyPeakUSD - distUSD);
         if(buyDCA.netProfitUSD <= lockUSD && buyDCA.netProfitUSD >= InpMinCloseProfitUSD)
           {
            ClosePositionsByFilter(InpMagicDCA, POSITION_TYPE_BUY);
            g_dcaBuyTrailActive = false;
            g_dcaBuyPeakUSD     = 0.0;
           }
        }
     }

   // Sell DCA Basket
   SBasketStats sellDCA;
   GetBasketStats(InpMagicDCA, POSITION_TYPE_SELL, sellDCA);
   if(sellDCA.count == 0)
     {
      g_dcaSellTrailActive = false;
      g_dcaSellPeakUSD     = 0.0;
     }
   else
     {
      double startUSD, distUSD;
      GetVirtualTrailParamsUSD(sellDCA.totalLots, startUSD, distUSD);
      double targetStart = MathMax(InpDCABasketProfitUSD, startUSD);

      if(sellDCA.netProfitUSD >= targetStart)
        {
         g_dcaSellTrailActive = true;
         if(sellDCA.netProfitUSD > g_dcaSellPeakUSD)
            g_dcaSellPeakUSD = sellDCA.netProfitUSD;
        }

      if(g_dcaSellTrailActive)
        {
         double lockUSD = MathMax(InpDCABasketProfitUSD * 0.50, g_dcaSellPeakUSD - distUSD);
         if(sellDCA.netProfitUSD <= lockUSD && sellDCA.netProfitUSD >= InpMinCloseProfitUSD)
           {
            ClosePositionsByFilter(InpMagicDCA, POSITION_TYPE_SELL);
            g_dcaSellTrailActive = false;
            g_dcaSellPeakUSD     = 0.0;
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Slippage-Safe Profit-Offset Pruning (Closes Winners FIRST)       |
//+------------------------------------------------------------------+
void ManageProfitOffsetPruning()
  {
   ulong  worstDCATicket = 0;
   double worstDCALoss   = 0.0;

   ulong  winTickets[];
   double winProfits[];
   double totalWinProfit = 0.0;

   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
     {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol) continue;

      long   magic = g_pos.Magic();
      double netP  = GetCurrentPosNetProfit();

      if(magic == InpMagicDCA && netP < worstDCALoss)
        {
         worstDCALoss   = netP;
         worstDCATicket = g_pos.Ticket();
        }
      else if((magic == InpMagicTrend || magic == InpMagicHedge) && netP > InpMinCloseProfitUSD)
        {
         int sz = ArraySize(winTickets);
         ArrayResize(winTickets, sz + 1);
         ArrayResize(winProfits, sz + 1);
         winTickets[sz]  = g_pos.Ticket();
         winProfits[sz]  = netP;
         totalWinProfit += netP;
        }
     }

   // Close WINNING legs FIRST and verify actual realized balance gain before closing losing leg!
   if(worstDCATicket > 0 && totalWinProfit >= MathAbs(worstDCALoss) + InpOffsetMinNetUSD)
     {
      double balBefore = AccountInfoDouble(ACCOUNT_BALANCE);
      double needed    = MathAbs(worstDCALoss) + InpOffsetMinNetUSD;
      double accumWin  = 0.0;

      for(int k = 0; k < ArraySize(winTickets); k++)
        {
         if(g_trade.PositionClose(winTickets[k]))
            accumWin += winProfits[k];
         if(accumWin >= needed)
            break;
        }

      double realizedGain = AccountInfoDouble(ACCOUNT_BALANCE) - balBefore;

      // Re-check losing leg live P/L; ONLY close it if realized profit still covers it cleanly!
      if(PositionSelectByTicket(worstDCATicket))
        {
         double liveLoss = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
         if(realizedGain > MathAbs(liveLoss) + InpMinCloseProfitUSD)
           {
            g_trade.PositionClose(worstDCATicket);
            Print("Slippage-Safe Offset Pruning done. Realized Gain: $", DoubleToString(realizedGain, 2),
                  " vs Closed Leg: $", DoubleToString(liveLoss, 2));
           }
         else
           {
            Print("Offset Pruning protected: Winners booked ($", DoubleToString(realizedGain, 2),
                  "), losing leg kept open due to slippage.");
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Global Combined Portfolio Exit (Buy + Sell Together)             |
//+------------------------------------------------------------------+
double GetGlobalTargetUSD()
  {
   if(InpGlobalTargetMode == GLOBAL_FIXED_USD)
      return InpGlobalMinProfitUSD;
   return AccountInfoDouble(ACCOUNT_BALANCE) * (InpGlobalTargetPct / 100.0);
  }

bool ManageGlobalPortfolioExit()
  {
   int    totalCount = 0;
   int    winCount   = 0;
   double netProfit  = 0.0;

   int total = PositionsTotal();
   for(int i = 0; i < total; i++)
     {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol) continue;
      if(!IsOurMagic(g_pos.Magic())) continue;

      double p = GetCurrentPosNetProfit();
      totalCount++;
      netProfit += p;
      if(p > 0.0) winCount++;
     }

   if(totalCount == 0)
     {
      g_globalTrailActive   = false;
      g_globalPeakProfitUSD = 0.0;
      g_globalLockProfitUSD = 0.0;
      return false;
     }

   double winPct    = (double)winCount / (double)totalCount * 100.0;
   double targetUSD = GetGlobalTargetUSD();

   if(netProfit >= targetUSD && winPct >= InpMinWinningPct)
     {
      if(!InpUseGlobalTrailing)
        {
         CloseAllOurPositionsWinnersFirst();
         return true;
        }
      else
        {
         g_globalTrailActive = true;
         if(netProfit > g_globalPeakProfitUSD)
            g_globalPeakProfitUSD = netProfit;
         g_globalLockProfitUSD = MathMax(targetUSD, g_globalPeakProfitUSD - InpGlobalTrailStepUSD);
        }
     }

   if(g_globalTrailActive)
     {
      if(netProfit <= g_globalLockProfitUSD && netProfit >= targetUSD)
        {
         CloseAllOurPositionsWinnersFirst();
         g_globalTrailActive   = false;
         g_globalPeakProfitUSD = 0.0;
         g_globalLockProfitUSD = 0.0;
         return true;
        }
     }

   return false;
  }

//+------------------------------------------------------------------+
//| Position Closing Helpers (Winners First to Protect Slippage)     |
//+------------------------------------------------------------------+
void ClosePositionsByFilter(long magicFilter, ENUM_POSITION_TYPE posType)
  {
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol) continue;
      if(magicFilter >= 0 && g_pos.Magic() != magicFilter) continue;
      if(magicFilter < 0 && !IsOurMagic(g_pos.Magic())) continue;
      if(g_pos.PositionType() != posType) continue;

      g_trade.PositionClose(g_pos.Ticket());
     }
  }

void CloseAllOurPositionsWinnersFirst()
  {
   // Pass 1: Close all profitable positions first to lock gains immediately
   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol) continue;
      if(!IsOurMagic(g_pos.Magic())) continue;
      if(GetCurrentPosNetProfit() > 0.0)
         g_trade.PositionClose(g_pos.Ticket());
     }

   // Pass 2: Close remaining positions
   total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      if(!g_pos.SelectByIndex(i)) continue;
      if(g_pos.Symbol() != _Symbol) continue;
      if(!IsOurMagic(g_pos.Magic())) continue;
      g_trade.PositionClose(g_pos.Ticket());
     }
  }

//+------------------------------------------------------------------+
//| Interactive On-Chart Dashboard & Manual Control Buttons          |
//+------------------------------------------------------------------+
void CreateLabel(string name, int x, int y, string text, color clr, int fontSize = 9)
  {
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Consolas");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
  }

void CreateButton(string name, int x, int y, int w, int h, string text, color bgClr, color txtClr)
  {
   ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bgClr);
   ObjectSetInteger(0, name, OBJPROP_COLOR, txtClr);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, clrDimGray);
  }

void CreateDashboard()
  {
   ObjectsDeleteAll(0, HUD_PREFIX);

   ObjectCreate(0, HUD_PREFIX + "BG", OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XDISTANCE, 12);
   ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YDISTANCE, 24);
   ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_XSIZE, 330);
   ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_YSIZE, 305);
   ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BGCOLOR, C'18,22,30');
   ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, HUD_PREFIX + "BG", OBJPROP_COLOR, C'65,75,95');

   CreateLabel(HUD_PREFIX + "TITLE", 22, 32,  "GOLD M1 HEDGE-FUND SCALPER v1.03", clrGold, 10);
   CreateLabel(HUD_PREFIX + "L1",    22, 54,  "", clrWhite);
   CreateLabel(HUD_PREFIX + "L2",    22, 72,  "", clrSilver);
   CreateLabel(HUD_PREFIX + "L3",    22, 92,  "", clrDodgerBlue);
   CreateLabel(HUD_PREFIX + "L4",    22, 110, "", clrTomato);
   CreateLabel(HUD_PREFIX + "L5",    22, 130, "", clrAqua);
   CreateLabel(HUD_PREFIX + "L6",    22, 148, "", clrLime);
   CreateLabel(HUD_PREFIX + "L7",    22, 168, "", clrGold);
   CreateLabel(HUD_PREFIX + "L8",    22, 186, "", clrOrange);

   CreateButton(BTN_PAUSE,      22,  212, 150, 26, "PAUSE NEW ENTRIES",   C'55,65,85',  clrWhite);
   CreateButton(BTN_HEDGE,      180, 212, 150, 26, "MANUAL HEDGE NOW",    C'120,80,20', clrWhite);
   CreateButton(BTN_CLOSE_BUY,  22,  246, 150, 26, "CLOSE BUYS (PROFIT)", C'20,95,140', clrWhite);
   CreateButton(BTN_CLOSE_SELL, 180, 246, 150, 26, "CLOSE SELLS (PROFIT)",C'140,45,45', clrWhite);
   CreateButton(BTN_CLOSE_ALL,  22,  280, 308, 28, "CLOSE ALL IN PROFIT", C'25,120,65', clrWhite);
  }

void UpdateDashboard()
  {
   SBasketStats allBuy, allSell, dcaBuy, dcaSell, hdgBuy, hdgSell;
   GetBasketStats(-1,            POSITION_TYPE_BUY,  allBuy);
   GetBasketStats(-1,            POSITION_TYPE_SELL, allSell);
   GetBasketStats(InpMagicDCA,   POSITION_TYPE_BUY,  dcaBuy);
   GetBasketStats(InpMagicDCA,   POSITION_TYPE_SELL, dcaSell);
   GetBasketStats(InpMagicHedge, POSITION_TYPE_BUY,  hdgBuy);
   GetBasketStats(InpMagicHedge, POSITION_TYPE_SELL, hdgSell);

   int totalCnt = allBuy.count + allSell.count;
   int winCnt   = 0;
   for(int i = 0; i < PositionsTotal(); i++)
     {
      if(g_pos.SelectByIndex(i) && g_pos.Symbol() == _Symbol && IsOurMagic(g_pos.Magic()))
         if(GetCurrentPosNetProfit() > 0.0) winCnt++;
     }

   double winPct      = (totalCnt > 0) ? ((double)winCnt / (double)totalCnt * 100.0) : 0.0;
   double netFloat    = allBuy.netProfitUSD + allSell.netProfitUSD;
   double netDeltaLot = allBuy.totalLots - allSell.totalLots;
   double marginLvl   = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   int    spread      = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   double targetUSD   = GetGlobalTargetUSD();

   ObjectSetString(0, HUD_PREFIX + "L1", OBJPROP_TEXT,
                   StringFormat("Bal: $%.2f | Eq: $%.2f", AccountInfoDouble(ACCOUNT_BALANCE), AccountInfoDouble(ACCOUNT_EQUITY)));
   ObjectSetString(0, HUD_PREFIX + "L2", OBJPROP_TEXT,
                   StringFormat("Margin: %.1f%% | Spread: %d | %s", marginLvl, spread, g_pausedEntries ? "PAUSED" : "LIVE M1"));
   ObjectSetString(0, HUD_PREFIX + "L3", OBJPROP_TEXT,
                   StringFormat("BUYS : %d | %.2f lot | $%.2f", allBuy.count, allBuy.totalLots, allBuy.netProfitUSD));
   ObjectSetString(0, HUD_PREFIX + "L4", OBJPROP_TEXT,
                   StringFormat("SELLS: %d | %.2f lot | $%.2f", allSell.count, allSell.totalLots, allSell.netProfitUSD));
   ObjectSetString(0, HUD_PREFIX + "L5", OBJPROP_TEXT,
                   StringFormat("DCA Lvls B/S: %d/%d | Hedge B/S: %d/%d", dcaBuy.count, dcaSell.count, hdgBuy.count, hdgSell.count));
   ObjectSetString(0, HUD_PREFIX + "L6", OBJPROP_TEXT,
                   StringFormat("Delta: %.2f lot | Win Ratio: %.1f%%", netDeltaLot, winPct));
   ObjectSetString(0, HUD_PREFIX + "L7", OBJPROP_TEXT,
                   StringFormat("NET P/L: $%.2f / Target: $%.2f", netFloat, targetUSD));
   ObjectSetString(0, HUD_PREFIX + "L8", OBJPROP_TEXT,
                   g_globalTrailActive ? StringFormat("GLOBAL TRAIL LOCK: $%.2f", g_globalLockProfitUSD)
                                       : "Mode: No Hard SL/TP | Strict Profit-Only");

   ObjectSetString(0, BTN_PAUSE, OBJPROP_TEXT, g_pausedEntries ? "RESUME ENTRIES" : "PAUSE NEW ENTRIES");
   ObjectSetInteger(0, BTN_PAUSE, OBJPROP_BGCOLOR, g_pausedEntries ? C'180,95,20' : C'55,65,85');
  }

//+------------------------------------------------------------------+
//| Chart Event Handler (Manual Control Buttons)                     |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK)
      return;

   if(sparam == BTN_PAUSE)
     {
      g_pausedEntries = !g_pausedEntries;
      ObjectSetInteger(0, BTN_PAUSE, OBJPROP_STATE, false);
      UpdateDashboard();
     }
   else if(sparam == BTN_HEDGE)
     {
      SBasketStats allBuy, allSell;
      GetBasketStats(-1, POSITION_TYPE_BUY,  allBuy);
      GetBasketStats(-1, POSITION_TYPE_SELL, allSell);

      double diff = allBuy.totalLots - allSell.totalLots;
      if(diff > 0.0)
         OpenOrderNoSLTP(ORDER_TYPE_SELL, diff * InpHedgeLotRatio, InpMagicHedge, "Hedge_Sell_Manual");
      else if(diff < 0.0)
         OpenOrderNoSLTP(ORDER_TYPE_BUY, MathAbs(diff) * InpHedgeLotRatio, InpMagicHedge, "Hedge_Buy_Manual");

      ObjectSetInteger(0, BTN_HEDGE, OBJPROP_STATE, false);
      UpdateDashboard();
     }
   else if(sparam == BTN_CLOSE_BUY)
     {
      SBasketStats allBuy;
      GetBasketStats(-1, POSITION_TYPE_BUY, allBuy);
      if(allBuy.count > 0 && allBuy.netProfitUSD >= InpMinCloseProfitUSD)
         ClosePositionsByFilter(-1, POSITION_TYPE_BUY);
      else
         Print("Close Buys skipped: Buy basket profit below cushion.");

      ObjectSetInteger(0, BTN_CLOSE_BUY, OBJPROP_STATE, false);
      UpdateDashboard();
     }
   else if(sparam == BTN_CLOSE_SELL)
     {
      SBasketStats allSell;
      GetBasketStats(-1, POSITION_TYPE_SELL, allSell);
      if(allSell.count > 0 && allSell.netProfitUSD >= InpMinCloseProfitUSD)
         ClosePositionsByFilter(-1, POSITION_TYPE_SELL);
      else
         Print("Close Sells skipped: Sell basket profit below cushion.");

      ObjectSetInteger(0, BTN_CLOSE_SELL, OBJPROP_STATE, false);
      UpdateDashboard();
     }
   else if(sparam == BTN_CLOSE_ALL)
     {
      SBasketStats allBuy, allSell;
      GetBasketStats(-1, POSITION_TYPE_BUY,  allBuy);
      GetBasketStats(-1, POSITION_TYPE_SELL, allSell);
      double netP = allBuy.netProfitUSD + allSell.netProfitUSD;

      if(netP >= InpMinCloseProfitUSD || InpAllowForceCloseBtn)
         CloseAllOurPositionsWinnersFirst();
      else
         Print("Close All skipped: Net P/L ($", DoubleToString(netP, 2), ") is below profit cushion.");

      ObjectSetInteger(0, BTN_CLOSE_ALL, OBJPROP_STATE, false);
      UpdateDashboard();
     }
  }
//+------------------------------------------------------------------+
