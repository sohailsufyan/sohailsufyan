//+------------------------------------------------------------------+
//|                                          GoldInstitutionalEA.mq5 |
//|      XAUUSD / BTCUSD - Scalp + Swing, DCA basket, smart hedge     |
//+------------------------------------------------------------------+
#property copyright "sohailsufyan"
#property version   "1.00"
#property description "Scalp (M1) + Swing (H1 golden zone) entries with multi-TF / SMC / CRT confluence."
#property description "Fixed-lot DCA basket WITHOUT stop loss, basket $ target, intelligent hedge, level map."

/*
 =====================================================================
  OVERVIEW
 =====================================================================
  Symbol     : XAUUSD or BTCUSD (input), optional broker suffix / override.
  Entries    : two independent engines, both feed the same per-side basket.
    SCALP (InpEntryTF, default M1) - evaluated on every closed entry-TF bar
      BASE (all must pass):
        - EMA9 crosses EMA21 on the last closed bar
        - Close on the right side of EMA200
        - RSI(14) inside the buy / sell band (default 50-70 / 30-50)
        - MACD histogram on the right side of zero and growing
        - ATR / ATR(50-bar average) inside [InpATRMinRatio, InpATRMaxRatio]
        - Momentum candle: body >= InpMomBodyPct % of its range, in direction
      + CONFLUENCE score >= InpScalpMinScore (see list below)
    SWING (InpSwingTF, default H1) - evaluated on every closed swing-TF bar
      BASE: EMA50 vs EMA200 trend on the swing TF, last impulse leg between two
        confirmed fractal swings, price retraces into the golden zone
        (InpFibZoneLow..InpFibZoneHigh, default 0.5-0.618) and the closed bar
        REJECTS it (wick into the zone, closes back beyond the 0.5 level, candle
        in trend direction), RSI on the right side of 50, MACD histogram growing.
      + CONFLUENCE score >= InpSwingMinScore

  CONFLUENCE filters (each ON/OFF, each passed filter = +1 score):
    1 EMA ribbon      9 > 21 > 34 > 50 (buy) / reverse (sell) on entry TF
    2 Stochastic RSI  K above D and not overbought (buy) / reverse (sell)
    3 Volume          tick volume of last bar > avg(20) x InpVolMult
    4 Multi-TF trend  at least InpMTFMinAgree of 10 TFs agree
                      (M1 M5 M15 M30 H1 H4 D1 3D W1 MN1). TF trend = close vs
                      EMA(InpMTFEMA); 3D = D1 close vs open 3 days ago.
    5 Pivot           price above (buy) / below (sell) standard daily pivot P
    6 SMC / ICT       on InpSMCTF, within the last InpSMCLookback closed bars:
                      liquidity sweep (wick beyond swing, close back inside),
                      BOS (close beyond swing), unfilled FVG (candle1/candle3 gap),
                      or order block retest (last opposite candle before a
                      displacement candle with body >= InpDispATR x ATR)
    7 CRT             Candle Range Theory on InpCRTTF (H4): last closed candle
                      swept the previous candle's low (buy) / high (sell) and
                      closed back inside its range
    8 Order book      bid volume > ask volume x InpOBRatio (buy) / reverse.
                      Most CFD brokers do NOT provide depth for gold/BTC - if no
                      data, this filter simply adds nothing.
  All signals use CLOSED bars only (no repainting).

 =====================================================================
  POSITION MANAGEMENT  (NO STOP LOSS - by user request)
 =====================================================================
  - First trade: InpFixedLot. Only one main basket per side.
  - DCA: price moves InpDCAStep ($ price move) against the LAST leg -> new leg,
    same InpFixedLot. InpMaxDCALegs = 0 -> unlimited.
  - Average entry = sum(lots x price) / sum(lots) - shown on chart.
  - Basket exit: all BUY legs (or all SELL legs) closed together when that
    basket's floating profit >= InpBasketTargetUSD.
  - HEDGE: when the main basket's floating loss reaches the trigger ($ or % of
    balance) an opposite hedge is opened.
      hedge lots = main lots x ratio
      ratio = InpHedgeBaseRatio + InpHedgeRatioStep x floor((loss - trigger) / trigger)
      clamped to [InpHedgeMinRatio, InpHedgeMaxRatio]  -> deeper loss = bigger hedge.
    Top-up: every further "trigger" of loss adds hedge lots up to the max ratio.
    While a hedge is active:
      * main basket's own target is OFF; main + hedge are closed together when
        their combined profit >= InpCombinedTargetUSD
      * recovery: when the hedge has made >= InpHedgeTrailStartUSD and price
        reverses so the hedge gives back InpHedgeTrailGiveUSD, the hedge alone is
        closed (profit banked) and the main basket is left to recover.
        A new hedge needs InpHedgeCooldownMin minutes.
      * DCA is paused unless InpDCAWhileHedged = true.
    Hedges use their own magic numbers: InpMagic+1 (hedge of BUY basket, sell
    positions) and InpMagic+2 (hedge of SELL basket, buy positions).
  - ManualManagement (default ON): your manual trades (magic 0) on the same
    symbol are adopted into the BUY / SELL basket - DCA, basket target and hedge
    apply to them too. OFF = EA manages only its own trades.

 =====================================================================
  CHART
 =====================================================================
  Panel: fixed lot, DCA levels, average entry, buy/sell lots, main + hedge P/L,
  mode (NORMAL / DCA / HEDGE ACTIVE).
  Levels (High / Low / Open / Close) of previous D, 3D, W, M, 3M, 6M, Year and
  of each of the previous 3 H4 candles; standard daily pivots; Fibonacci of the
  last swing-TF impulse; last swing support / resistance levels.
  Levels are drawn only when the chart symbol is the traded symbol.

 =====================================================================
  RISK - READ THIS
 =====================================================================
  There is NO stop loss and DCA can be unlimited: a long one-way move can take
  the whole account (margin call / stop-out). Equity stop, max DCA legs and max
  total lots exist below but are OFF by default as requested - set them if you
  will not be watching. No profit is guaranteed. Test on demo first.
  Needs a HEDGING account (buy and sell open at the same time).
*/

#include <Trade/Trade.mqh>
CTrade trade;

//--- enums
enum ENUM_TRADE_SYMBOL { TS_XAUUSD = 0, // XAUUSD
                         TS_BTCUSD = 1  // BTCUSD
                       };
enum ENUM_HEDGE_TRIGGER { HT_USD = 0,     // Fixed $ loss
                          HT_PERCENT = 1 // % of balance
                        };

//=== INPUTS =========================================================
input group "Symbol & Timeframes"
input ENUM_TRADE_SYMBOL InpTradeSymbol   = TS_XAUUSD;  // Trade symbol
input string            InpSymbolSuffix  = "";         // Broker suffix (e.g. ".s", "m", "-VIP")
input string            InpSymbolOverride= "";         // Exact symbol name (overrides above, e.g. GOLD)
input ENUM_TIMEFRAMES   InpEntryTF       = PERIOD_M1;  // Scalp / entry timeframe
input ENUM_TIMEFRAMES   InpSwingTF       = PERIOD_H1;  // Swing timeframe
input ulong             InpMagic         = 7701;       // Magic number (hedges use +1 / +2)
input int               InpDeviationPts  = 50;         // Max slippage (points)

input group "Lot"
input double InpFixedLot = 0.01;                        // Fixed lot for every entry / DCA leg

input group "Entry - Scalp"
input bool   InpUseScalp      = true;   // Enable scalp entries
input int    InpRSIPeriod     = 14;     // RSI period
input double InpRSIBuyMin     = 50.0;   // RSI buy band min
input double InpRSIBuyMax     = 70.0;   // RSI buy band max
input double InpRSISellMin    = 30.0;   // RSI sell band min
input double InpRSISellMax    = 50.0;   // RSI sell band max
input double InpMomBodyPct    = 50.0;   // Momentum candle: body % of range (min)
input int    InpATRPeriod     = 14;     // ATR period
input double InpATRMinRatio   = 0.7;    // ATR / avg ATR minimum (dead market filter)
input double InpATRMaxRatio   = 2.5;    // ATR / avg ATR maximum (spike filter)
input int    InpScalpMinScore = 3;      // Min confluence score for scalp (0-8)

input group "Entry - Swing (Golden zone)"
input bool   InpUseSwing      = true;   // Enable swing entries
input int    InpSwingBars     = 3;      // Fractal swing: bars each side
input int    InpSwingLookback = 150;    // Bars searched for swings
input double InpFibZoneLow    = 0.5;    // Golden zone start (retracement)
input double InpFibZoneHigh   = 0.618;  // Golden zone end (retracement)
input int    InpSwingMinScore = 2;      // Min confluence score for swing (0-8)

input group "Confluence filters"
input bool   InpUseRibbon     = true;   // EMA ribbon 9/21/34/50
input bool   InpUseStochRSI   = true;   // Stochastic RSI
input int    InpStochRSIPeriod= 14;     // Stoch RSI lookback
input int    InpStochK        = 3;      // Stoch RSI %K smoothing
input int    InpStochD        = 3;      // Stoch RSI %D smoothing
input bool   InpUseVolume     = true;   // Tick-volume spike
input double InpVolMult       = 1.3;    // Volume > avg(20) x this
input bool   InpUseMTF        = true;   // Multi-timeframe trend agreement
input int    InpMTFEMA        = 50;     // EMA period for TF trend
input int    InpMTFMinAgree   = 6;      // Min TFs agreeing (of 10)
input bool   InpUsePivot      = true;   // Daily pivot side
input bool   InpUseSMC        = true;   // SMC / ICT (sweep, BOS, FVG, OB)
input ENUM_TIMEFRAMES InpSMCTF = PERIOD_M15; // SMC timeframe
input int    InpSMCLookback   = 10;     // SMC: bars checked for events
input double InpDispATR       = 1.5;    // SMC: displacement body >= ATR x this
input bool   InpUseCRT        = true;   // Candle Range Theory
input ENUM_TIMEFRAMES InpCRTTF = PERIOD_H4; // CRT timeframe
input bool   InpUseOrderBook  = false;  // Order book imbalance (if broker gives DOM)
input double InpOBRatio       = 1.2;    // Book: one side volume > other x this

input group "DCA"
input bool   InpAutoEntries   = true;   // EA opens first entries from signals
input bool   InpAllowBothSides= false;  // Allow BUY and SELL baskets at the same time
input double InpDCAStepGold   = 5.0;    // DCA step XAUUSD ($ price move vs last leg)
input double InpDCAStepBTC    = 400.0;  // DCA step BTCUSD ($ price move vs last leg)
input int    InpDCAMinSeconds = 60;     // Min seconds between DCA legs
input int    InpMaxDCALegs    = 0;      // Max legs per basket (0 = unlimited)
input bool   InpDCAWhileHedged= false;  // Keep adding DCA while hedge is active

input group "Basket exit"
input double InpBasketTargetUSD   = 50.0; // Close side basket at this floating profit ($)
input double InpCombinedTargetUSD = 20.0; // Hedge active: close main + hedge at this combined profit ($)

input group "Hedge"
input bool   InpUseHedge          = true;     // Enable hedge
input ENUM_HEDGE_TRIGGER InpHedgeTriggerMode = HT_USD; // Hedge trigger type
input double InpHedgeTriggerUSD   = 100.0;    // Trigger: basket loss ($)
input double InpHedgeTriggerPct   = 3.0;      // Trigger: basket loss (% of balance)
input double InpHedgeBaseRatio    = 0.5;      // Hedge ratio at trigger (0.5 = half of main lots)
input double InpHedgeRatioStep    = 0.1;      // Extra ratio per further trigger of loss
input double InpHedgeMinRatio     = 0.3;      // Min hedge ratio
input double InpHedgeMaxRatio     = 1.0;      // Max hedge ratio
input bool   InpHedgeTopUp        = true;     // Add hedge lots as loss deepens
input double InpHedgeTrailStartUSD= 40.0;     // Recovery: hedge profit to arm trailing ($)
input double InpHedgeTrailGiveUSD = 15.0;     // Recovery: close hedge after giving back ($)
input int    InpHedgeCooldownMin  = 15;       // Minutes before a new hedge after one closed

input group "Manual / Alerts"
input bool   InpManualManagement = true;   // Adopt manual trades (magic 0) into baskets
input bool   InpAlerts           = true;   // Pop-up alerts
input bool   InpPush             = true;   // Push notifications (set MetaQuotes ID in MT5)

input group "Chart levels"
input bool   InpDrawLevels  = true;   // Draw levels (master switch)
input bool   InpDrawD       = true;   // Previous Day H/L/O/C
input bool   InpDraw3D      = true;   // Previous 3 Days H/L/O/C
input bool   InpDrawW       = true;   // Previous Week H/L/O/C
input bool   InpDrawM       = true;   // Previous Month H/L/O/C
input bool   InpDraw3M      = true;   // Previous 3 Months H/L/O/C
input bool   InpDraw6M      = true;   // Previous 6 Months H/L/O/C
input bool   InpDrawY       = true;   // Previous Year H/L/O/C
input bool   InpDrawH4x3    = true;   // Previous 3 H4 candles H/L/O/C
input bool   InpDrawPivots  = true;   // Daily standard pivots
input bool   InpDrawFibo    = true;   // Fibonacci of last swing-TF impulse
input bool   InpDrawSR      = true;   // Swing support / resistance
input int    InpSRCount     = 3;      // S/R levels per side

input group "Protection (OFF by default - you watch manually)"
input double InpMaxSpreadGold = 0.60;  // Max spread XAUUSD ($) for new trades
input double InpMaxSpreadBTC  = 40.0;  // Max spread BTCUSD ($) for new trades
input double InpEquityStopPct = 0.0;   // Equity stop: close all at this % below balance (0 = off)
input double InpMaxTotalLots  = 0.0;   // Max total EA lots (0 = off)
input bool   InpCloseAllNow   = false; // Close all managed trades now + stop

//=== GLOBALS ========================================================
#define PFX "GIE_"
#define G_BUY      0   // main buy basket
#define G_SELL     1   // main sell basket
#define G_HEDGE_B  2   // hedge of buy basket (sell positions, magic+1)
#define G_HEDGE_S  3   // hedge of sell basket (buy positions, magic+2)

struct SBasket
  {
   int      legs;
   double   lots;
   double   wsum;      // sum(lots x open price)
   double   profit;    // profit + swap
   long     lastMsc;   // newest leg open time (ms)
   double   lastPrice; // newest leg open price
  };

string   g_sym = "";
bool     g_isGold = true;
SBasket  g_b[4];

// entry TF handles
int g_hE9 = INVALID_HANDLE, g_hE21 = INVALID_HANDLE, g_hE34 = INVALID_HANDLE,
    g_hE50 = INVALID_HANDLE, g_hE200 = INVALID_HANDLE, g_hRsi = INVALID_HANDLE,
    g_hMacd = INVALID_HANDLE, g_hAtr = INVALID_HANDLE;
// swing TF handles
int g_hS50 = INVALID_HANDLE, g_hS200 = INVALID_HANDLE, g_hSRsi = INVALID_HANDLE,
    g_hSMacd = INVALID_HANDLE;
// multi-TF trend handles
ENUM_TIMEFRAMES g_mtf[9] = {PERIOD_M1, PERIOD_M5, PERIOD_M15, PERIOD_M30, PERIOD_H1,
                            PERIOD_H4, PERIOD_D1, PERIOD_W1, PERIOD_MN1};
int g_hMTF[9];

bool     g_bookAdded = false;
bool     g_halted = false;
double   g_hedgeMark[2];        // basket loss when hedge was last opened / topped up
double   g_hedgePeak[2];        // best hedge profit seen (recovery trailing)
datetime g_lastHedgeClose[2];
datetime g_lastEntryBar = 0, g_lastSwingBar = 0, g_lastDrawBar = 0;
string   g_lastSignal = "none";

//+------------------------------------------------------------------+
//| Init                                                              |
//+------------------------------------------------------------------+
int OnInit()
  {
   for(int i = 0; i < 9; i++) g_hMTF[i] = INVALID_HANDLE;

   //--- inputs
   if(InpFixedLot <= 0.0)                         return Fail("InpFixedLot must be > 0");
   if(InpDCAStepGold <= 0.0 || InpDCAStepBTC <= 0.0) return Fail("DCA steps must be > 0");
   if(InpBasketTargetUSD <= 0.0 || InpCombinedTargetUSD < 0.0) return Fail("Invalid basket targets");
   if(InpHedgeMinRatio <= 0.0 || InpHedgeMaxRatio < InpHedgeMinRatio || InpHedgeBaseRatio <= 0.0)
      return Fail("Invalid hedge ratios");
   if(InpHedgeTriggerUSD <= 0.0 || InpHedgeTriggerPct <= 0.0) return Fail("Hedge triggers must be > 0");
   if(InpFibZoneLow <= 0.0 || InpFibZoneHigh <= InpFibZoneLow || InpFibZoneHigh >= 1.0)
      return Fail("Need 0 < InpFibZoneLow < InpFibZoneHigh < 1");
   if(InpSwingBars < 1 || InpSwingLookback < 30)  return Fail("Invalid swing settings");
   if(InpScalpMinScore < 0 || InpScalpMinScore > 8 || InpSwingMinScore < 0 || InpSwingMinScore > 8)
      return Fail("Min scores must be 0-8");
   if(InpMTFMinAgree < 1 || InpMTFMinAgree > 10)  return Fail("InpMTFMinAgree must be 1-10");
   if(InpStochRSIPeriod < 2 || InpStochK < 1 || InpStochD < 1) return Fail("Invalid Stoch RSI settings");
   if(InpSMCLookback < 3 || InpSRCount < 1)       return Fail("Invalid SMC / S-R settings");

   //--- symbol
   g_isGold = (InpTradeSymbol == TS_XAUUSD);
   g_sym = (InpSymbolOverride != "") ? InpSymbolOverride
                                     : (g_isGold ? "XAUUSD" : "BTCUSD") + InpSymbolSuffix;
   if(!SymbolSelect(g_sym, true) || SymbolInfoDouble(g_sym, SYMBOL_POINT) <= 0.0)
      return Fail("Symbol '" + g_sym + "' not found. Set InpSymbolSuffix or InpSymbolOverride.");
   if(g_sym != _Symbol)
      Print("Note: EA trades ", g_sym, " but is attached to ", _Symbol, " (levels are drawn only on ", g_sym, " chart)");

   trade.SetDeviationInPoints(InpDeviationPts);
   trade.SetTypeFillingBySymbol(g_sym);

   //--- indicators
   g_hE9   = iMA(g_sym, InpEntryTF, 9,   0, MODE_EMA, PRICE_CLOSE);
   g_hE21  = iMA(g_sym, InpEntryTF, 21,  0, MODE_EMA, PRICE_CLOSE);
   g_hE34  = iMA(g_sym, InpEntryTF, 34,  0, MODE_EMA, PRICE_CLOSE);
   g_hE50  = iMA(g_sym, InpEntryTF, 50,  0, MODE_EMA, PRICE_CLOSE);
   g_hE200 = iMA(g_sym, InpEntryTF, 200, 0, MODE_EMA, PRICE_CLOSE);
   g_hRsi  = iRSI(g_sym, InpEntryTF, InpRSIPeriod, PRICE_CLOSE);
   g_hMacd = iMACD(g_sym, InpEntryTF, 12, 26, 9, PRICE_CLOSE);
   g_hAtr  = iATR(g_sym, InpEntryTF, InpATRPeriod);
   g_hS50  = iMA(g_sym, InpSwingTF, 50,  0, MODE_EMA, PRICE_CLOSE);
   g_hS200 = iMA(g_sym, InpSwingTF, 200, 0, MODE_EMA, PRICE_CLOSE);
   g_hSRsi = iRSI(g_sym, InpSwingTF, InpRSIPeriod, PRICE_CLOSE);
   g_hSMacd= iMACD(g_sym, InpSwingTF, 12, 26, 9, PRICE_CLOSE);
   if(g_hE9 == INVALID_HANDLE || g_hE21 == INVALID_HANDLE || g_hE34 == INVALID_HANDLE ||
      g_hE50 == INVALID_HANDLE || g_hE200 == INVALID_HANDLE || g_hRsi == INVALID_HANDLE ||
      g_hMacd == INVALID_HANDLE || g_hAtr == INVALID_HANDLE || g_hS50 == INVALID_HANDLE ||
      g_hS200 == INVALID_HANDLE || g_hSRsi == INVALID_HANDLE || g_hSMacd == INVALID_HANDLE)
     { Print("Indicator handle failed, error ", GetLastError()); return INIT_FAILED; }

   for(int i = 0; i < 9; i++)
     {
      g_hMTF[i] = iMA(g_sym, g_mtf[i], InpMTFEMA, 0, MODE_EMA, PRICE_CLOSE);
      if(g_hMTF[i] == INVALID_HANDLE)
        { Print("MTF handle failed for ", EnumToString(g_mtf[i])); return INIT_FAILED; }
     }

   if(InpUseOrderBook)
     {
      g_bookAdded = MarketBookAdd(g_sym);
      if(!g_bookAdded) Print("Order book not available for ", g_sym, " - filter will add nothing");
     }

   for(int s = 0; s < 2; s++) { g_hedgeMark[s] = 0.0; g_hedgePeak[s] = 0.0; g_lastHedgeClose[s] = 0; }
   g_halted = false;

   if(InpEquityStopPct <= 0.0 && InpMaxDCALegs == 0)
      Print("WARNING: no stop loss, unlimited DCA and no equity stop - downside is unlimited.");

   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
int Fail(const string why) { Print("Init failed: ", why); return INIT_PARAMETERS_INCORRECT; }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   Release(g_hE9);  Release(g_hE21); Release(g_hE34);  Release(g_hE50);
   Release(g_hE200); Release(g_hRsi); Release(g_hMacd); Release(g_hAtr);
   Release(g_hS50); Release(g_hS200); Release(g_hSRsi); Release(g_hSMacd);
   for(int i = 0; i < 9; i++)  Release(g_hMTF[i]);
   if(g_bookAdded) MarketBookRelease(g_sym);
   ObjectsDeleteAll(0, PFX);
   Comment("");
  }

//+------------------------------------------------------------------+
void Release(int &h) { if(h != INVALID_HANDLE) { IndicatorRelease(h); h = INVALID_HANDLE; } }

//+------------------------------------------------------------------+
//| Main loop                                                         |
//+------------------------------------------------------------------+
void OnTick()
  {
   //--- close-all switch
   if(InpCloseAllNow)
     {
      CollectBaskets();
      for(int g = 0; g < 4; g++) if(g_b[g].legs > 0) CloseGroup(g);
      Comment("CLOSE-ALL switch is ON - EA not trading");
      return;
     }

   CollectBaskets();

   //--- optional equity stop
   if(InpEquityStopPct > 0.0 && !g_halted)
     {
      double bal = AccountInfoDouble(ACCOUNT_BALANCE);
      double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
      if(bal > 0.0 && (bal - eq) / bal * 100.0 >= InpEquityStopPct)
        {
         for(int g = 0; g < 4; g++) if(g_b[g].legs > 0) CloseGroup(g);
         g_halted = true;
         Notify(StringFormat("EQUITY STOP %.1f%% hit - all trades closed, EA halted (re-attach to resume)", InpEquityStopPct));
         return;
        }
     }

   //--- basket / DCA / hedge management, every tick
   if(ManageSide(0)) { UpdatePanel(); return; }
   if(ManageSide(1)) { UpdatePanel(); return; }

   //--- entries
   if(!g_halted)
     {
      datetime tE = iTime(g_sym, InpEntryTF, 0);
      if(tE != 0 && tE != g_lastEntryBar)
        {
         g_lastEntryBar = tE;
         if(InpUseScalp) CheckScalp();
        }
      datetime tS = iTime(g_sym, InpSwingTF, 0);
      if(tS != 0 && tS != g_lastSwingBar)
        {
         g_lastSwingBar = tS;
         if(InpUseSwing) CheckSwing();
        }
     }

   //--- levels (on every new H1 bar)
   datetime tD = iTime(g_sym, PERIOD_H1, 0);
   if(InpDrawLevels && tD != 0 && tD != g_lastDrawBar && g_sym == _Symbol)
     {
      g_lastDrawBar = tD;
      DrawAllLevels();
     }

   UpdatePanel();
  }

//+------------------------------------------------------------------+
//| Baskets                                                           |
//+------------------------------------------------------------------+
int GroupOfSelected()
  {
   if(PositionGetString(POSITION_SYMBOL) != g_sym) return -1;
   ulong magic = (ulong)PositionGetInteger(POSITION_MAGIC);
   long  type  = PositionGetInteger(POSITION_TYPE);
   bool  main  = (magic == InpMagic) || (InpManualManagement && magic == 0);
   if(main) return (type == POSITION_TYPE_BUY) ? G_BUY : G_SELL;
   if(magic == InpMagic + 1 && type == POSITION_TYPE_SELL) return G_HEDGE_B;
   if(magic == InpMagic + 2 && type == POSITION_TYPE_BUY)  return G_HEDGE_S;
   return -1;
  }

//+------------------------------------------------------------------+
void CollectBaskets()
  {
   for(int g = 0; g < 4; g++) ZeroMemory(g_b[g]);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      int g = GroupOfSelected();
      if(g < 0) continue;
      double lots  = PositionGetDouble(POSITION_VOLUME);
      double price = PositionGetDouble(POSITION_PRICE_OPEN);
      long   msc   = PositionGetInteger(POSITION_TIME_MSC);
      g_b[g].legs++;
      g_b[g].lots   += lots;
      g_b[g].wsum   += lots * price;
      g_b[g].profit += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      if(msc > g_b[g].lastMsc) { g_b[g].lastMsc = msc; g_b[g].lastPrice = price; }
     }
  }

//+------------------------------------------------------------------+
double AvgPrice(const int g) { return (g_b[g].lots > 0.0) ? g_b[g].wsum / g_b[g].lots : 0.0; }

//+------------------------------------------------------------------+
void CloseGroup(const int grp)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong ticket = PositionGetTicket(i);
      if(ticket == 0) continue;
      if(GroupOfSelected() != grp) continue;
      if(!trade.PositionClose(ticket, InpDeviationPts))
         Print("Close failed #", ticket, ": ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
     }
  }

//+------------------------------------------------------------------+
//| Manage one side. side 0 = BUY basket (+ its sell hedge),          |
//| side 1 = SELL basket (+ its buy hedge). Returns true if it closed |
//| positions this tick (data is stale until next tick).              |
//+------------------------------------------------------------------+
bool ManageSide(const int side)
  {
   int    gMain  = (side == 0) ? G_BUY : G_SELL;
   int    gHedge = (side == 0) ? G_HEDGE_B : G_HEDGE_S;
   string name   = (side == 0) ? "BUY" : "SELL";
   bool   hedged = g_b[gHedge].legs > 0;
   double mainPL = g_b[gMain].profit;
   double hedgePL= g_b[gHedge].profit;
   double trig   = HedgeTrigger();

   //--- 1. exits
   if(g_b[gMain].legs > 0 && !hedged && mainPL >= InpBasketTargetUSD)
     {
      CloseGroup(gMain);
      Notify(StringFormat("%s basket closed in PROFIT: +$%.2f (%d legs, %.2f lots)", name, mainPL, g_b[gMain].legs, g_b[gMain].lots));
      return true;
     }
   if(g_b[gMain].legs > 0 && hedged && mainPL + hedgePL >= InpCombinedTargetUSD)
     {
      CloseGroup(gMain);
      CloseGroup(gHedge);
      ResetHedgeState(side);
      Notify(StringFormat("%s basket + hedge closed in PROFIT: +$%.2f", name, mainPL + hedgePL));
      return true;
     }
   if(g_b[gMain].legs == 0 && hedged && hedgePL >= InpBasketTargetUSD)
     {
      CloseGroup(gHedge);           // orphan hedge (main closed manually)
      ResetHedgeState(side);
      Notify(StringFormat("Orphan %s-hedge closed in PROFIT: +$%.2f", name, hedgePL));
      return true;
     }

   //--- 2. hedge recovery (price reversing -> bank hedge, let main recover)
   if(hedged)
     {
      if(g_hedgeMark[side] <= 0.0) g_hedgeMark[side] = MathMax(-mainPL, trig); // after restart
      if(hedgePL > g_hedgePeak[side]) g_hedgePeak[side] = hedgePL;
      if(g_hedgePeak[side] >= InpHedgeTrailStartUSD && hedgePL <= g_hedgePeak[side] - InpHedgeTrailGiveUSD && hedgePL > 0.0)
        {
         CloseGroup(gHedge);
         g_lastHedgeClose[side] = TimeCurrent();
         Notify(StringFormat("%s-hedge closed +$%.2f - price reversing, main basket recovering", name, hedgePL));
         ResetHedgeState(side);
         return true;
        }
     }
   else
      g_hedgePeak[side] = 0.0;

   if(g_b[gMain].legs == 0 || g_halted) return false;

   MqlTick tk;
   if(!SymbolInfoTick(g_sym, tk)) return false;

   //--- 3. hedge trigger / top-up
   double loss = -mainPL;
   if(InpUseHedge && loss >= trig)
     {
      double wantLots = HedgeLots(g_b[gMain].lots, loss, trig);
      ENUM_ORDER_TYPE ht = (side == 0) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
      ulong  hm = InpMagic + (ulong)(side == 0 ? 1 : 2);
      if(!hedged)
        {
         bool cool = (TimeCurrent() - g_lastHedgeClose[side]) >= InpHedgeCooldownMin * 60;
         if(cool && SpreadOK(tk) && OpenOrder(ht, wantLots, hm, "GIE HEDGE " + name, false))
           {
            g_hedgeMark[side] = loss;
            g_hedgePeak[side] = 0.0;
            Notify(StringFormat("HEDGE ACTIVATED on %s basket: %.2f lots (main %.2f lots, loss -$%.2f)",
                                name, wantLots, g_b[gMain].lots, loss));
            return false;
           }
        }
      else if(InpHedgeTopUp && loss >= g_hedgeMark[side] + trig)
        {
         double add = NormalizeVol(MathMin(wantLots, g_b[gMain].lots * InpHedgeMaxRatio) - g_b[gHedge].lots);
         if(add < SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MIN))
            g_hedgeMark[side] = loss;   // already at max ratio - move the mark, nothing to add
         else if(SpreadOK(tk) && OpenOrder(ht, add, hm, "GIE HEDGE+ " + name, false))
           {
            g_hedgeMark[side] = loss;
            Notify(StringFormat("HEDGE TOP-UP on %s basket: +%.2f lots (loss -$%.2f)", name, add, loss));
           }
        }
     }

   //--- 4. DCA
   if(hedged && !InpDCAWhileHedged) return false;
   if(InpMaxDCALegs > 0 && g_b[gMain].legs >= InpMaxDCALegs) return false;
   if((long)TimeCurrent() * 1000 - g_b[gMain].lastMsc < (long)InpDCAMinSeconds * 1000) return false;

   double step = g_isGold ? InpDCAStepGold : InpDCAStepBTC;
   bool   need = (side == 0) ? (tk.ask <= g_b[gMain].lastPrice - step)
                             : (tk.bid >= g_b[gMain].lastPrice + step);
   if(need && SpreadOK(tk))
     {
      ENUM_ORDER_TYPE t = (side == 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(OpenOrder(t, InpFixedLot, InpMagic, StringFormat("GIE DCA %d", g_b[gMain].legs)))
         Notify(StringFormat("New DCA on %s: level %d, %.2f lots @ %s (avg %s)", name, g_b[gMain].legs,
                             InpFixedLot, DoubleToString(side == 0 ? tk.ask : tk.bid, Digs()),
                             DoubleToString(AvgPrice(gMain), Digs())));
     }
   return false;
  }

//+------------------------------------------------------------------+
void ResetHedgeState(const int side) { g_hedgeMark[side] = 0.0; g_hedgePeak[side] = 0.0; }

//+------------------------------------------------------------------+
double HedgeTrigger()
  {
   if(InpHedgeTriggerMode == HT_PERCENT)
      return AccountInfoDouble(ACCOUNT_BALANCE) * InpHedgeTriggerPct / 100.0;
   return InpHedgeTriggerUSD;
  }

//+------------------------------------------------------------------+
//| Intelligent hedge size: grows with how far the loss is past the   |
//| trigger, clamped between min and max ratio of the main lots.      |
//+------------------------------------------------------------------+
double HedgeLots(const double mainLots, const double loss, const double trig)
  {
   double excess = (trig > 0.0) ? MathMax(0.0, (loss - trig) / trig) : 0.0;
   double ratio  = InpHedgeBaseRatio + InpHedgeRatioStep * MathFloor(excess);
   ratio = MathMax(InpHedgeMinRatio, MathMin(InpHedgeMaxRatio, ratio));
   double lots = NormalizeVol(mainLots * ratio);
   double vmin = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MIN);
   return (lots < vmin) ? vmin : lots;
  }

//+------------------------------------------------------------------+
//| Orders                                                            |
//+------------------------------------------------------------------+
bool OpenOrder(const ENUM_ORDER_TYPE type, double lots, const ulong magic, const string cmt, const bool checkMargin = true)
  {
   lots = NormalizeVol(lots);
   double vmin = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_MAX);
   if(lots < vmin) lots = vmin;
   if(lots > vmax) lots = NormalizeVol(vmax);

   if(InpMaxTotalLots > 0.0)
     {
      double tot = 0.0;
      for(int g = 0; g < 4; g++) tot += g_b[g].lots;
      if(tot + lots > InpMaxTotalLots + 1e-9) { PrintThrottled("Max total lots reached - order skipped"); return false; }
     }

   MqlTick tk;
   if(!SymbolInfoTick(g_sym, tk)) return false;
   double price = (type == ORDER_TYPE_BUY) ? tk.ask : tk.bid;
   double margin = 0.0;
   if(checkMargin && (!OrderCalcMargin(type, g_sym, lots, price, margin) || margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE)))
     { PrintThrottled(StringFormat("Not enough free margin for %.2f lots - order skipped", lots)); return false; }

   trade.SetExpertMagicNumber(magic);
   bool ok = (type == ORDER_TYPE_BUY) ? trade.Buy(lots, g_sym, 0.0, 0.0, 0.0, cmt)     // NO SL / NO TP
                                      : trade.Sell(lots, g_sym, 0.0, 0.0, 0.0, cmt);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE_PARTIAL))
     {
      Print(cmt, " failed: ", rc, " ", trade.ResultRetcodeDescription());
      return false;
     }
   return true;
  }

//+------------------------------------------------------------------+
bool SpreadOK(const MqlTick &tk)
  {
   double maxSp = g_isGold ? InpMaxSpreadGold : InpMaxSpreadBTC;
   if(maxSp <= 0.0) return true;
   if(tk.ask - tk.bid > maxSp)
     { PrintThrottled(StringFormat("Spread %.2f > %.2f - waiting", tk.ask - tk.bid, maxSp)); return false; }
   return true;
  }

//+------------------------------------------------------------------+
double NormalizeVol(const double v)
  {
   double step = SymbolInfoDouble(g_sym, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) step = 0.01;
   double r = MathFloor(v / step + 1e-9) * step;
   int d = (int)MathMax(0.0, MathCeil(-MathLog10(step)));
   return NormalizeDouble(r, d);
  }

//+------------------------------------------------------------------+
int Digs() { return (int)SymbolInfoInteger(g_sym, SYMBOL_DIGITS); }

//+------------------------------------------------------------------+
void PrintThrottled(const string msg)
  {
   static datetime last = 0;
   if(TimeCurrent() - last >= 60) { Print(msg); last = TimeCurrent(); }
  }

//+------------------------------------------------------------------+
void Notify(const string msg)
  {
   string full = "[" + g_sym + "] " + msg;
   Print(full);
   if(MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_OPTIMIZATION)) return;
   if(InpAlerts) Alert(full);
   if(InpPush && !SendNotification(full)) Print("Push failed (set MetaQuotes ID in Tools > Options > Notifications)");
  }

//+------------------------------------------------------------------+
//| First entry (DCA takes over after that)                           |
//+------------------------------------------------------------------+
void TryOpenFirst(const int dir, const string tag, const int score)
  {
   if(!InpAutoEntries) return;
   int side = (dir > 0) ? 0 : 1;
   int gMain = (side == 0) ? G_BUY : G_SELL;
   int gOpp  = (side == 0) ? G_SELL : G_BUY;
   if(g_b[gMain].legs > 0) return;                     // basket exists -> DCA manages it
   if(!InpAllowBothSides && (g_b[gOpp].legs > 0 || g_b[G_HEDGE_B].legs > 0 || g_b[G_HEDGE_S].legs > 0))
      return;

   MqlTick tk;
   if(!SymbolInfoTick(g_sym, tk) || !SpreadOK(tk)) return;

   ENUM_ORDER_TYPE t = (dir > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(OpenOrder(t, InpFixedLot, InpMagic, "GIE " + tag))
     {
      g_lastSignal = StringFormat("%s %s score %d @ %s", tag, dir > 0 ? "BUY" : "SELL", score,
                                  TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES));
      Notify("New " + g_lastSignal);
     }
  }

//+------------------------------------------------------------------+
//| SCALP engine (entry TF, closed bars)                              |
//+------------------------------------------------------------------+
void CheckScalp()
  {
   double e9[], e21[], e200[], rsi[], mMain[], mSig[], atr[];
   if(!Buf(g_hE9, 0, 3, e9) || !Buf(g_hE21, 0, 3, e21) || !Buf(g_hE200, 0, 2, e200) ||
      !Buf(g_hRsi, 0, 2, rsi) || !Buf(g_hMacd, 0, 3, mMain) || !Buf(g_hMacd, 1, 3, mSig) ||
      !Buf(g_hAtr, 0, 50, atr))
      return;

   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(g_sym, InpEntryTF, 1, 2, r) != 2) return;

   // index 0 = last closed bar (shift 1), 1 = shift 2
   bool crossUp = e9[0] > e21[0] && e9[1] <= e21[1];
   bool crossDn = e9[0] < e21[0] && e9[1] >= e21[1];
   if(!crossUp && !crossDn) return;

   double close = r[0].close;
   double range = r[0].high - r[0].low;
   double body  = MathAbs(r[0].close - r[0].open);
   bool   momOK = range > 0.0 && body / range * 100.0 >= InpMomBodyPct;

   double h0 = mMain[0] - mSig[0], h1 = mMain[1] - mSig[1];

   double avgAtr = 0.0;
   for(int i = 0; i < 50; i++) avgAtr += atr[i];
   avgAtr /= 50.0;
   double atrRatio = (avgAtr > 0.0) ? atr[0] / avgAtr : 0.0;
   if(atrRatio < InpATRMinRatio || atrRatio > InpATRMaxRatio) return;

   int dir = 0;
   if(crossUp && close > e200[0] && rsi[0] >= InpRSIBuyMin && rsi[0] <= InpRSIBuyMax &&
      h0 > 0.0 && h0 > h1 && momOK && r[0].close > r[0].open)
      dir = 1;
   else if(crossDn && close < e200[0] && rsi[0] >= InpRSISellMin && rsi[0] <= InpRSISellMax &&
           h0 < 0.0 && h0 < h1 && momOK && r[0].close < r[0].open)
      dir = -1;
   if(dir == 0) return;

   string why = "";
   int score = Confluence(dir, why);
   Print("SCALP ", dir > 0 ? "BUY" : "SELL", " base OK, confluence ", score, "/", InpScalpMinScore, " [", why, "]");
   if(score >= InpScalpMinScore) TryOpenFirst(dir, "SCALP", score);
  }

//+------------------------------------------------------------------+
//| SWING engine (swing TF golden-zone rejection, closed bars)        |
//+------------------------------------------------------------------+
void CheckSwing()
  {
   double s50[], s200[], rsi[], mMain[], mSig[];
   if(!Buf(g_hS50, 0, 1, s50) || !Buf(g_hS200, 0, 1, s200) || !Buf(g_hSRsi, 0, 1, rsi) ||
      !Buf(g_hSMacd, 0, 2, mMain) || !Buf(g_hSMacd, 1, 2, mSig))
      return;

   double swH, swL; int shH, shL;
   if(!FindSwings(InpSwingTF, InpSwingBars + 1, InpSwingBars, InpSwingLookback, swH, shH, swL, shL)) return;

   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(g_sym, InpSwingTF, 1, 1, r) != 1) return;

   double leg = swH - swL;
   if(leg <= 0.0) return;
   double h0 = mMain[0] - mSig[0], h1 = mMain[1] - mSig[1];
   int dir = 0;

   // Up-trend: impulse from swing low (older) to swing high (newer) -> buy the retracement
   if(s50[0] > s200[0] && shL > shH)
     {
      double lvl50  = swH - leg * InpFibZoneLow;
      double lvl618 = swH - leg * InpFibZoneHigh;
      bool touched  = r[0].low <= lvl50 && r[0].low > swL;
      bool rejected = r[0].close > lvl50 && r[0].close > r[0].open;
      if(touched && rejected && rsi[0] > 50.0 && h0 > h1)
        {
         dir = 1;
         Print(StringFormat("SWING BUY: golden zone %.2f-%.2f rejected (low %.2f)", lvl618, lvl50, r[0].low));
        }
     }
   // Down-trend: impulse from swing high (older) to swing low (newer) -> sell the retracement
   else if(s50[0] < s200[0] && shH > shL)
     {
      double lvl50  = swL + leg * InpFibZoneLow;
      double lvl618 = swL + leg * InpFibZoneHigh;
      bool touched  = r[0].high >= lvl50 && r[0].high < swH;
      bool rejected = r[0].close < lvl50 && r[0].close < r[0].open;
      if(touched && rejected && rsi[0] < 50.0 && h0 < h1)
        {
         dir = -1;
         Print(StringFormat("SWING SELL: golden zone %.2f-%.2f rejected (high %.2f)", lvl50, lvl618, r[0].high));
        }
     }
   if(dir == 0) return;

   string why = "";
   int score = Confluence(dir, why);
   Print("SWING confluence ", score, "/", InpSwingMinScore, " [", why, "]");
   if(score >= InpSwingMinScore) TryOpenFirst(dir, "SWING", score);
  }

//+------------------------------------------------------------------+
//| Confluence score                                                  |
//+------------------------------------------------------------------+
int Confluence(const int dir, string &why)
  {
   int score = 0;
   why = "";

   if(InpUseRibbon)
     {
      double a[], b[], c[], d[];
      if(Buf(g_hE9, 0, 1, a) && Buf(g_hE21, 0, 1, b) && Buf(g_hE34, 0, 1, c) && Buf(g_hE50, 0, 1, d))
        {
         bool ok = (dir > 0) ? (a[0] > b[0] && b[0] > c[0] && c[0] > d[0])
                             : (a[0] < b[0] && b[0] < c[0] && c[0] < d[0]);
         if(ok) { score++; why += "Ribbon "; }
        }
     }
   if(InpUseStochRSI)
     {
      double k, d;
      if(StochRSI(k, d))
        {
         bool ok = (dir > 0) ? (k > d && k < 80.0) : (k < d && k > 20.0);
         if(ok) { score++; why += StringFormat("StochRSI(%.0f) ", k); }
        }
     }
   if(InpUseVolume && VolumeSpike())                      { score++; why += "Volume "; }
   if(InpUseMTF)
     {
      int agree = MTFAgree(dir);
      if(agree >= InpMTFMinAgree) { score++; why += StringFormat("MTF %d/10 ", agree); }
     }
   if(InpUsePivot)
     {
      double h = iHigh(g_sym, PERIOD_D1, 1), l = iLow(g_sym, PERIOD_D1, 1), c = iClose(g_sym, PERIOD_D1, 1);
      double bid = SymbolInfoDouble(g_sym, SYMBOL_BID);
      if(h > 0.0 && l > 0.0 && c > 0.0)
        {
         double p = (h + l + c) / 3.0;
         if((dir > 0 && bid > p) || (dir < 0 && bid < p)) { score++; why += "Pivot "; }
        }
     }
   if(InpUseSMC)
     {
      string s = SMCSignal(dir);
      if(s != "") { score++; why += "SMC(" + s + ") "; }
     }
   if(InpUseCRT && CRTSignal(dir))                        { score++; why += "CRT "; }
   if(InpUseOrderBook && g_bookAdded && BookBias() == dir) { score++; why += "Book "; }
   return score;
  }

//+------------------------------------------------------------------+
//| Indicator helpers                                                 |
//+------------------------------------------------------------------+
bool Buf(const int handle, const int buffer, const int count, double &arr[])
  {
   ArraySetAsSeries(arr, true);
   return CopyBuffer(handle, buffer, 1, count, arr) == count;   // from last closed bar
  }

//+------------------------------------------------------------------+
//| Stochastic RSI on entry TF: %K and %D of the last closed bar      |
//+------------------------------------------------------------------+
bool StochRSI(double &k0, double &d0)
  {
   int P = InpStochRSIPeriod, K = InpStochK, D = InpStochD;
   int nStoch = K + D - 1;
   int need = nStoch + P;
   double rsi[];
   if(!Buf(g_hRsi, 0, need, rsi)) return false;

   double st[];
   ArrayResize(st, nStoch);
   for(int i = 0; i < nStoch; i++)
     {
      double mn = rsi[i], mx = rsi[i];
      for(int j = i; j < i + P; j++) { mn = MathMin(mn, rsi[j]); mx = MathMax(mx, rsi[j]); }
      st[i] = (mx - mn > 0.0) ? (rsi[i] - mn) / (mx - mn) * 100.0 : 50.0;
     }
   double kv[];
   ArrayResize(kv, D);
   for(int i = 0; i < D; i++)
     {
      double s = 0.0;
      for(int j = i; j < i + K; j++) s += st[j];
      kv[i] = s / K;
     }
   k0 = kv[0];
   double sum = 0.0;
   for(int i = 0; i < D; i++) sum += kv[i];
   d0 = sum / D;
   return true;
  }

//+------------------------------------------------------------------+
bool VolumeSpike()
  {
   long v[];
   ArraySetAsSeries(v, true);
   if(CopyTickVolume(g_sym, InpEntryTF, 1, 21, v) != 21) return false;
   double avg = 0.0;
   for(int i = 1; i < 21; i++) avg += (double)v[i];
   avg /= 20.0;
   return avg > 0.0 && (double)v[0] > avg * InpVolMult;
  }

//+------------------------------------------------------------------+
//| How many of 10 TFs agree with dir (M1..MN1 + synthetic 3D)        |
//+------------------------------------------------------------------+
int MTFAgree(const int dir)
  {
   int agree = 0;
   for(int i = 0; i < 9; i++)
     {
      double e[];
      if(!Buf(g_hMTF[i], 0, 1, e)) continue;
      double c = iClose(g_sym, g_mtf[i], 1);
      if(c <= 0.0) continue;
      int t = (c > e[0]) ? 1 : (c < e[0] ? -1 : 0);
      if(t == dir) agree++;
     }
   double c3 = iClose(g_sym, PERIOD_D1, 1), o3 = iOpen(g_sym, PERIOD_D1, 3);
   if(c3 > 0.0 && o3 > 0.0)
     {
      int t3 = (c3 > o3) ? 1 : (c3 < o3 ? -1 : 0);
      if(t3 == dir) agree++;
     }
   return agree;
  }

//+------------------------------------------------------------------+
//| Fractal swings. Most recent confirmed swing high / low at or      |
//| beyond startShift. Shifts are bar indexes (0 = forming bar).      |
//+------------------------------------------------------------------+
bool FindSwings(const ENUM_TIMEFRAMES tf, int startShift, const int N, const int lookback,
                double &swH, int &shH, double &swL, int &shL)
  {
   double hi[], lo[];
   ArraySetAsSeries(hi, true);
   ArraySetAsSeries(lo, true);
   if(CopyHigh(g_sym, tf, 0, lookback, hi) != lookback) return false;
   if(CopyLow(g_sym, tf, 0, lookback, lo) != lookback) return false;
   if(startShift < N + 1) startShift = N + 1;
   shH = -1; shL = -1; swH = 0.0; swL = 0.0;
   for(int i = startShift; i < lookback - N && (shH < 0 || shL < 0); i++)
     {
      if(shH < 0 && IsSwingHigh(hi, i, N)) { shH = i; swH = hi[i]; }
      if(shL < 0 && IsSwingLow(lo, i, N))  { shL = i; swL = lo[i]; }
     }
   return shH > 0 && shL > 0;
  }

bool IsSwingHigh(const double &hi[], const int i, const int N)
  {
   for(int k = 1; k <= N; k++)
      if(hi[i] <= hi[i - k] || hi[i] < hi[i + k]) return false;
   return true;
  }

bool IsSwingLow(const double &lo[], const int i, const int N)
  {
   for(int k = 1; k <= N; k++)
      if(lo[i] >= lo[i - k] || lo[i] > lo[i + k]) return false;
   return true;
  }

//+------------------------------------------------------------------+
//| SMC / ICT on InpSMCTF. Returns the event names found, "" if none. |
//|  sweep : wick beyond the reference swing, close back inside       |
//|  BOS   : close beyond the reference swing                         |
//|  FVG   : candle1 low > candle3 high (bull), still unfilled        |
//|  OB    : last opposite candle before a displacement candle,       |
//|          price now retesting it                                   |
//| Reference swing = last confirmed swing older than the lookback.   |
//+------------------------------------------------------------------+
string SMCSignal(const int dir)
  {
   int K = InpSMCLookback, N = InpSwingBars;
   int total = K + N + 60;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(g_sym, InpSMCTF, 0, total, r) != total) return "";

   double swH, swL; int shH, shL;
   if(!FindSwings(InpSMCTF, K + N + 1, N, total, swH, shH, swL, shL)) return "";

   // ATR(14) of the SMC TF, computed directly
   double atr = 0.0;
   for(int i = 1; i <= 14; i++)
      atr += MathMax(r[i].high, r[i + 1].close) - MathMin(r[i].low, r[i + 1].close);
   atr /= 14.0;

   double px = SymbolInfoDouble(g_sym, SYMBOL_BID);
   string out = "";
   bool sweep = false, bos = false, fvg = false, ob = false;

   for(int s = 1; s <= K; s++)
     {
      if(dir > 0)
        {
         if(!sweep && r[s].low < swL && r[s].close > swL) sweep = true;
         if(!bos && r[s].close > swH && r[s + 1].close <= swH) bos = true;
         if(!fvg && r[s].low > r[s + 2].high && px >= r[s + 2].high) fvg = true;
         if(!ob && r[s].close > r[s].open && (r[s].close - r[s].open) >= InpDispATR * atr &&
            r[s + 1].close < r[s + 1].open && px <= r[s + 1].high && px >= r[s + 1].low)
            ob = true;
        }
      else
        {
         if(!sweep && r[s].high > swH && r[s].close < swH) sweep = true;
         if(!bos && r[s].close < swL && r[s + 1].close >= swL) bos = true;
         if(!fvg && r[s].high < r[s + 2].low && px <= r[s + 2].low) fvg = true;
         if(!ob && r[s].close < r[s].open && (r[s].open - r[s].close) >= InpDispATR * atr &&
            r[s + 1].close > r[s + 1].open && px <= r[s + 1].high && px >= r[s + 1].low)
            ob = true;
        }
     }
   if(sweep) out += "Sweep ";
   if(bos)   out += "BOS ";
   if(fvg)   out += "FVG ";
   if(ob)    out += "OB ";
   StringTrimRight(out);
   return out;
  }

//+------------------------------------------------------------------+
//| CRT: last closed candle swept the previous candle's extreme and   |
//| closed back inside its range.                                     |
//+------------------------------------------------------------------+
bool CRTSignal(const int dir)
  {
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(g_sym, InpCRTTF, 1, 2, r) != 2) return false;   // r[0] = last closed, r[1] = previous
   if(dir > 0) return r[0].low  < r[1].low  && r[0].close > r[1].low  && r[0].close < r[1].high;
   return            r[0].high > r[1].high && r[0].close < r[1].high && r[0].close > r[1].low;
  }

//+------------------------------------------------------------------+
//| Order book bias: +1 bids dominate, -1 asks dominate, 0 none/n.a.  |
//+------------------------------------------------------------------+
int BookBias()
  {
   MqlBookInfo book[];
   if(!MarketBookGet(g_sym, book)) return 0;
   int n = ArraySize(book);
   if(n == 0) return 0;
   double bids = 0.0, asks = 0.0;
   for(int i = 0; i < n; i++)
     {
      if(book[i].type == BOOK_TYPE_BUY  || book[i].type == BOOK_TYPE_BUY_MARKET)  bids += book[i].volume_real;
      if(book[i].type == BOOK_TYPE_SELL || book[i].type == BOOK_TYPE_SELL_MARKET) asks += book[i].volume_real;
     }
   if(bids <= 0.0 || asks <= 0.0) return 0;
   if(bids > asks * InpOBRatio) return 1;
   if(asks > bids * InpOBRatio) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| Chart levels                                                      |
//+------------------------------------------------------------------+
void DrawAllLevels()
  {
   if(InpDrawD)  DrawPeriod("D",  "PD",  PERIOD_D1,  1, 1, clrGold);
   if(InpDraw3D) DrawPeriod("3D", "P3D", PERIOD_D1,  1, 3, clrOrange);
   if(InpDrawW)  DrawPeriod("W",  "PW",  PERIOD_W1,  1, 1, clrDodgerBlue);
   if(InpDrawM)  DrawPeriod("M",  "PM",  PERIOD_MN1, 1, 1, clrMagenta);
   if(InpDraw3M) DrawPeriod("3M", "P3M", PERIOD_MN1, 1, 3, clrMediumPurple);
   if(InpDraw6M) DrawPeriod("6M", "P6M", PERIOD_MN1, 1, 6, clrSienna);
   if(InpDrawY)  DrawYear();
   if(InpDrawH4x3)
      for(int i = 1; i <= 3; i++)
         DrawPeriod("H4_" + IntegerToString(i), "H4-" + IntegerToString(i), PERIOD_H4, i, 1, clrSlateGray);
   if(InpDrawPivots) DrawPivots();
   if(InpDrawFibo)   DrawFibo();
   if(InpDrawSR)     DrawSR();
   ChartRedraw();
  }

//+------------------------------------------------------------------+
void DrawPeriod(const string key, const string label, const ENUM_TIMEFRAMES tf,
                const int startShift, const int count, const color clr)
  {
   MqlRates r[];
   if(CopyRates(g_sym, tf, startShift, count, r) != count) return;   // r[0] oldest
   DrawOHLC(key, label, r, clr);
  }

//+------------------------------------------------------------------+
void DrawYear()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   datetime yStart = StringToTime(IntegerToString(dt.year - 1) + ".01.01");
   datetime yEnd   = StringToTime(IntegerToString(dt.year) + ".01.01") - 1;
   MqlRates r[];
   if(CopyRates(g_sym, PERIOD_MN1, yStart, yEnd, r) <= 0) return;
   DrawOHLC("Y", "PY", r, clrRed);
  }

//+------------------------------------------------------------------+
void DrawOHLC(const string key, const string label, const MqlRates &r[], const color clr)
  {
   int n = ArraySize(r);
   if(n <= 0) return;
   double h = r[0].high, l = r[0].low;
   for(int i = 1; i < n; i++) { h = MathMax(h, r[i].high); l = MathMin(l, r[i].low); }
   datetime t = r[0].time;
   DrawLine(key + "_H", label + " High",  t, h,             clr, STYLE_SOLID);
   DrawLine(key + "_L", label + " Low",   t, l,             clr, STYLE_SOLID);
   DrawLine(key + "_O", label + " Open",  t, r[0].open,     clr, STYLE_DOT);
   DrawLine(key + "_C", label + " Close", t, r[n - 1].close, clr, STYLE_DASH);
  }

//+------------------------------------------------------------------+
void DrawPivots()
  {
   double h = iHigh(g_sym, PERIOD_D1, 1), l = iLow(g_sym, PERIOD_D1, 1), c = iClose(g_sym, PERIOD_D1, 1);
   datetime t = iTime(g_sym, PERIOD_D1, 0);
   if(h <= 0.0 || l <= 0.0 || c <= 0.0 || t == 0) return;
   double p = (h + l + c) / 3.0;
   DrawLine("PV_P",  "Pivot P", t, p,                    clrSilver,    STYLE_SOLID);
   DrawLine("PV_R1", "R1",      t, 2.0 * p - l,          clrSeaGreen,  STYLE_DASHDOT);
   DrawLine("PV_R2", "R2",      t, p + (h - l),          clrSeaGreen,  STYLE_DASHDOT);
   DrawLine("PV_R3", "R3",      t, h + 2.0 * (p - l),    clrSeaGreen,  STYLE_DASHDOT);
   DrawLine("PV_S1", "S1",      t, 2.0 * p - h,          clrIndianRed, STYLE_DASHDOT);
   DrawLine("PV_S2", "S2",      t, p - (h - l),          clrIndianRed, STYLE_DASHDOT);
   DrawLine("PV_S3", "S3",      t, l - 2.0 * (h - p),    clrIndianRed, STYLE_DASHDOT);
  }

//+------------------------------------------------------------------+
void DrawFibo()
  {
   double swH, swL; int shH, shL;
   if(!FindSwings(InpSwingTF, InpSwingBars + 1, InpSwingBars, InpSwingLookback, swH, shH, swL, shL)) return;
   datetime tH = iTime(g_sym, InpSwingTF, shH), tL = iTime(g_sym, InpSwingTF, shL);
   string name = PFX + "FIBO";
   // draw from the older swing to the newer one, so 0.5 / 0.618 are the retracement levels
   datetime t1 = (shL > shH) ? tL : tH;  double p1 = (shL > shH) ? swL : swH;
   datetime t2 = (shL > shH) ? tH : tL;  double p2 = (shL > shH) ? swH : swL;
   if(ObjectFind(0, name) < 0)
     {
      if(!ObjectCreate(0, name, OBJ_FIBO, 0, t1, p1, t2, p2)) return;
      ObjectSetInteger(0, name, OBJPROP_COLOR, clrGoldenrod);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
     }
   else
     {
      ObjectMove(0, name, 0, t1, p1);
      ObjectMove(0, name, 1, t2, p2);
     }
  }

//+------------------------------------------------------------------+
void DrawSR()
  {
   int N = InpSwingBars, lb = InpSwingLookback;
   double hi[], lo[];
   ArraySetAsSeries(hi, true);
   ArraySetAsSeries(lo, true);
   if(CopyHigh(g_sym, InpSwingTF, 0, lb, hi) != lb || CopyLow(g_sym, InpSwingTF, 0, lb, lo) != lb) return;
   int nr = 0, ns = 0;
   for(int i = N + 1; i < lb - N && (nr < InpSRCount || ns < InpSRCount); i++)
     {
      datetime t = iTime(g_sym, InpSwingTF, i);
      if(nr < InpSRCount && IsSwingHigh(hi, i, N))
        { nr++; DrawLine("RES_" + IntegerToString(nr), "Resistance " + IntegerToString(nr), t, hi[i], clrTomato, STYLE_SOLID); }
      if(ns < InpSRCount && IsSwingLow(lo, i, N))
        { ns++; DrawLine("SUP_" + IntegerToString(ns), "Support " + IntegerToString(ns), t, lo[i], clrLimeGreen, STYLE_SOLID); }
     }
  }

//+------------------------------------------------------------------+
//| Horizontal ray from the level's origin time + text label          |
//+------------------------------------------------------------------+
void DrawLine(const string key, const string label, const datetime t, const double price,
              const color clr, const ENUM_LINE_STYLE style)
  {
   if(price <= 0.0) return;
   string name = PFX + key;
   string txt  = name + "_T";
   datetime t2 = TimeCurrent();
   if(t2 <= t) t2 = t + PeriodSeconds(PERIOD_M1);
   if(ObjectFind(0, name) < 0)
     {
      if(!ObjectCreate(0, name, OBJ_TREND, 0, t, price, t2, price)) return;
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
     }
   else
     {
      ObjectMove(0, name, 0, t, price);
      ObjectMove(0, name, 1, t2, price);
     }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetString(0, name, OBJPROP_TEXT, label + " " + DoubleToString(price, Digs()));

   if(ObjectFind(0, txt) < 0)
     {
      if(!ObjectCreate(0, txt, OBJ_TEXT, 0, t, price)) return;
      ObjectSetInteger(0, txt, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
      ObjectSetInteger(0, txt, OBJPROP_FONTSIZE, 7);
      ObjectSetInteger(0, txt, OBJPROP_SELECTABLE, false);
     }
   else
      ObjectMove(0, txt, 0, t, price);
   ObjectSetInteger(0, txt, OBJPROP_COLOR, clr);
   ObjectSetString(0, txt, OBJPROP_TEXT, label + " " + DoubleToString(price, Digs()));
  }

//+------------------------------------------------------------------+
//| Panel                                                             |
//+------------------------------------------------------------------+
void UpdatePanel()
  {
   if(MQLInfoInteger(MQL_OPTIMIZATION)) return;
   bool anyHedge = g_b[G_HEDGE_B].legs > 0 || g_b[G_HEDGE_S].legs > 0;
   bool anyDCA   = g_b[G_BUY].legs > 1 || g_b[G_SELL].legs > 1;
   string mode   = anyHedge ? "HEDGE ACTIVE" : (anyDCA ? "DCA" : "NORMAL");
   if(g_halted) mode = "HALTED (equity stop)";

   int d = Digs();
   double mainPL  = g_b[G_BUY].profit + g_b[G_SELL].profit;
   double hedgePL = g_b[G_HEDGE_B].profit + g_b[G_HEDGE_S].profit;
   double trig    = HedgeTrigger();

   string s = "==== GoldInstitutionalEA v1.00 ====\n";
   s += StringFormat("Symbol: %s | Entry TF: %s | Swing TF: %s\n", g_sym,
                     StringSubstr(EnumToString(InpEntryTF), 7), StringSubstr(EnumToString(InpSwingTF), 7));
   s += StringFormat("Fixed Lot: %.2f | DCA step: %.2f | Target: $%.2f | Hedge at: -$%.2f\n",
                     InpFixedLot, g_isGold ? InpDCAStepGold : InpDCAStepBTC, InpBasketTargetUSD, trig);
   s += "-----------------------------------------\n";
   s += StringFormat("BUY  : %d legs (DCA %d) | %.2f lots | Avg %s | P/L $%.2f\n",
                     g_b[G_BUY].legs, MathMax(0, g_b[G_BUY].legs - 1), g_b[G_BUY].lots,
                     DoubleToString(AvgPrice(G_BUY), d), g_b[G_BUY].profit);
   s += StringFormat("SELL : %d legs (DCA %d) | %.2f lots | Avg %s | P/L $%.2f\n",
                     g_b[G_SELL].legs, MathMax(0, g_b[G_SELL].legs - 1), g_b[G_SELL].lots,
                     DoubleToString(AvgPrice(G_SELL), d), g_b[G_SELL].profit);
   s += StringFormat("Hedge of BUY : %.2f lots | P/L $%.2f\n", g_b[G_HEDGE_B].lots, g_b[G_HEDGE_B].profit);
   s += StringFormat("Hedge of SELL: %.2f lots | P/L $%.2f\n", g_b[G_HEDGE_S].lots, g_b[G_HEDGE_S].profit);
   s += "-----------------------------------------\n";
   s += StringFormat("Main P/L: $%.2f | Hedge P/L: $%.2f | TOTAL: $%.2f\n", mainPL, hedgePL, mainPL + hedgePL);
   s += StringFormat("Total lots  BUY: %.2f  SELL: %.2f\n",
                     g_b[G_BUY].lots + g_b[G_HEDGE_S].lots, g_b[G_SELL].lots + g_b[G_HEDGE_B].lots);
   s += "MODE: " + mode + "\n";
   s += "Last signal: " + g_lastSignal + "\n";
   s += InpManualManagement ? "Manual trades: MANAGED\n" : "Manual trades: ignored\n";
   s += "NO STOP LOSS - watch the account";
   Comment(s);
  }
//+------------------------------------------------------------------+
