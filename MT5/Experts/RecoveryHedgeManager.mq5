//+------------------------------------------------------------------+
//|                                       RecoveryHedgeManager.mq5   |
//|   Gold basket manager: smart hedge + hedge DCA + basket trailing  |
//+------------------------------------------------------------------+
#property copyright "sohailsufyan"
#property version   "1.06"
#property description "Runs on its own XAUUSD chart. Manages ALL gold positions (any EA + manual): no SL, smart hedge with $ DCA,"
#property description "and closes everything together only when the TOTAL basket is in profit, with trend-aware smart trailing."

/*
 =====================================================================
  WHAT IT DOES
 =====================================================================
  Attach to a separate XAUUSD chart. It does NOT open normal trades - it only
  hedges and exits. It manages every position on this symbol (all magics +
  manual) or only the magic numbers you list.

  1) BASKET EXIT - SMART TRAILING (all positions together)
     total = profit/loss of ALL managed buys + sells + this EA's hedges.
     Losing positions stay open; nothing is ever closed alone at a loss.
     - When total >= Trail Start, trailing turns ON and the peak is tracked.
     - Give-back allowed from the peak depends on the trend of the net side:
         trend WITH the net position  -> InpGiveTrendPct   (loose, let it run)
         mixed trend                  -> InpGiveNeutralPct
         trend AGAINST                -> InpGiveAgainstPct (tight, bank it)
       Once the peak is 2x the start, the give-back shrinks (step lock).
     - Lock level never goes below InpMinLockPct % of the start, so the exit is
       always in profit. If total drops below 0 before the lock is hit (a gap),
       trailing resets and waits again - it never closes the basket at a loss.
     - Exit = close ALL managed positions (winners first) + hedges.

  2) SMART HEDGE (no SL) while the basket is in drawdown
     net = managed buy lots - managed sell lots (other EAs + manual).
     - Trigger: basket loss >= trigger ($ or % of balance) AND trend (M5 + M15
       EMA 9/21) against the net side (optional).
     - First hedge = net x InpBaseRatio (default 50%).
     - Hedge DCA: every further InpHedgeStepUSD ($5) price move against the net
       side adds hedge up to +InpStepRatio, max InpMaxRatio (100%).
     - If the other EA keeps adding DCA, the hedge is topped back up to the base
       ratio so coverage does not fall behind.
     - Optional auto LOCK: at InpAutoLockPct % drawdown hedge to 100%.
     Orders are split into chunks of InpMaxOrderLot (broker max per order).

  3) HEDGE PROFIT BANK - trend-aware trailing (only while the basket is NOT in profit)
     The hedge alone is closed only when the hedge itself is in profit.
     - Trailing arms at InpBankStartUSD hedge profit. Give-back from the hedge peak:
         trend still WITH the hedge (against main side) -> InpBankGiveTrendPct  (loose)
         mixed                                           -> InpBankGiveNeutralPct
         trend turned AGAINST the hedge (back to main)  -> InpBankGiveAgainstPct (tight)
       never less than InpBankMinGiveUSD.
     - Also closes when the trend turns back to the main side and hedge profit
       >= half the start (optional).
     After banking, no new hedge for InpHedgeCooldownMin minutes.

  4) FAST RECOVERY (v1.01)
     Hedge profit that was banked in this cycle is added to the basket total
     (cycle P/L = floating P/L of all positions + banked hedge profit). The basket
     smart trailing works on the cycle P/L, so the whole cycle ends in profit
     sooner. The banked amount is saved (terminal global variable) and resets when
     all positions are closed.

  5) TREND BOOSTER (v1.02) - faster recovery
     While the cycle is in drawdown and NO hedge is open, when the trend (M5 + M15,
     plus M1 confirm) turns in favour of the MAIN side, small booster trades are
     opened in the main-side direction: lot = base net x InpBoostRatio (cap
     InpBoostMaxLot), a new one every InpBoostStepUSD further in favour, max
     InpBoostMaxOrders. Boosters use magic InpBoostMagic, count in net exposure
     (the hedge covers them too) and are closed together by trend-aware trailing
     (loose with trend, tight when it turns) or when the trend turns against while
     they are in profit. Their profit is added to "banked" -> cycle recovers faster.
     No SL. Booster recovery (v1.03): if the boosters are in loss and the trend turns
     against them, RESCUE mode starts - no new boosters, and the boosters are closed
     as soon as they are back to +InpBoostRescueUSD. Optionally, if their loss is
     <= InpBoostPayPct % of the banked profit, they are closed and the loss is paid
     from banked (cycle P/L unchanged, open risk removed). The main hedge also covers
     boosters because they count in the net exposure.

  6) TREND GROUP CLOSE (v1.05) - part of the basket exits in profit with the trend
     When M5 and M15 agree on a trend (BUY or SELL) and the positions WITH the trend
     in profit (each >= InpGroupMinWinnerUSD) total InpGroupArmUSD, a trend-aware
     trailing starts on that winners' profit:
         trend still the same  -> give back InpGroupGiveTrendPct of the peak (loose)
         trend mixed           -> InpGroupGiveNeutralPct
         trend turned          -> InpGroupGiveAgainstPct (tight)
     No fixed profit target: it books wherever the trailing hits ($100 or $10,000).
     Then the winners are closed and InpGroupLoserPct % of their profit is used to
     close losing positions AGAINST the trend (cheapest loss per lot first, last one
     partially). The rest stays as profit, so the group always closes in profit.
     The group's net profit is added to "banked". Own hedges keep their own trailing.

  7) GOLD-ONLY CYCLE FROM HISTORY (v1.06, default)
     cycle P/L = floating P/L of all managed gold positions
               + every gold profit/loss already CLOSED since the cycle start
                 (scalper winners, group closes, hedges, boosters - all managed magics).
     Other symbols (BTC) and deposits/withdrawals are never counted.
     Cycle start: InpCycleStart if set, otherwise the open time of the oldest open
     managed position. It is saved, and resets when all positions are closed.
     (Old mode: floating + this EA's banked only = CY_BANKED.)

  8) HEDGE FLIP FIX (v1.06)
     If this EA's old hedges now point the same way as the main exposure (the main
     side flipped), they are counted as exposure and the new hedge is sized on the
     total. Old hedges that are losing against the trend can also be closed by the
     trend group close (paid from with-trend winners).

  The other EA keeps running and doing its own DCA. Run both on one account;
  this manager uses its own magic (InpMagic) for hedges.
  Needs a HEDGING account. MT5 must stay online (VPS) - nothing works while the
  terminal is off. No profit is guaranteed.
*/

#include <Trade/Trade.mqh>
CTrade trade;

enum ENUM_CYCLE_MODE { CY_HISTORY = 0, // Floating + all CLOSED gold P/L since cycle start
                       CY_BANKED  = 1  // Floating + this EA's banked profit only
                     };
enum ENUM_MONEY_MODE { MM_USD = 0,  // Fixed $
                       MM_PCT = 1   // % of balance
                     };

//=== INPUTS =========================================================
input group "Scope"
input bool   InpManageAll     = true;               // Manage ALL positions on this symbol (any magic + manual)
input string InpWatchMagics   = "1001,2002,3003,0"; // If above = false: magics to manage (0 = manual)
input long   InpMagic         = 9009;               // This EA's magic (hedges)
input int    InpDeviationPts  = 50;                 // Max slippage (points)

input group "Basket exit - smart trailing (ALL positions together)"
input ENUM_MONEY_MODE InpTrailStartMode = MM_PCT;   // Trail start type
input double InpTrailStartUSD = 2000.0;             // Trail start: total profit ($)
input double InpTrailStartPct = 0.5;                // Trail start: total profit (% of balance)
input double InpGiveTrendPct  = 40.0;               // Give-back % of peak when trend is WITH the net side
input double InpGiveNeutralPct= 30.0;               // Give-back % of peak when trend is mixed
input double InpGiveAgainstPct= 15.0;               // Give-back % of peak when trend is AGAINST
input double InpMinGiveUSD    = 300.0;              // Minimum give-back ($)
input bool   InpStepLock      = true;               // Tighten give-back when peak >= 2x start
input double InpStepLockFactor= 0.7;                // Give-back multiplier after step lock
input double InpMinLockPct    = 50.0;               // Lock never below this % of trail start

input group "Trend filter (EMA fast/slow on two timeframes)"
input ENUM_TIMEFRAMES InpTrendTF1 = PERIOD_M5;      // Trend timeframe 1
input ENUM_TIMEFRAMES InpTrendTF2 = PERIOD_M15;     // Trend timeframe 2
input int    InpFastEMA       = 9;                  // Fast EMA
input int    InpSlowEMA       = 21;                 // Slow EMA

input group "Smart hedge (no SL)"
input bool   InpUseHedge      = true;               // Auto hedge ON
input ENUM_MONEY_MODE InpHedgeTrigMode = MM_PCT;    // Hedge trigger type
input double InpHedgeTrigUSD  = 5000.0;             // Hedge trigger: basket loss ($)
input double InpHedgeTrigPct  = 2.0;                // Hedge trigger: basket loss (% of balance)
input bool   InpNeedTrendAgainst = true;            // Hedge only when trend is against the net side
input double InpBaseRatio     = 0.5;                // First hedge = net lots x this
input double InpStepRatio     = 0.1;                // Hedge DCA: add this ratio per step
input double InpMaxRatio      = 1.0;                // Max hedge ratio (1.0 = full lock)
input double InpHedgeStepUSD  = 5.0;                // Hedge DCA step ($ price move against net side)
input double InpMaxOrderLot   = 50.0;               // Max lots per hedge order (split larger)
input double InpAutoLockPct   = 0.0;                // Auto LOCK 100% at this drawdown % (0 = off)
input double InpMaxSpreadUSD  = 0.80;               // Max spread for new hedge ($)

input group "Hedge profit bank - trend-aware trailing (only while basket is not in profit)"
input bool   InpBankHedge     = true;               // Close hedge alone when hedge is in profit
input double InpBankStartUSD  = 2000.0;             // Hedge profit to arm hedge trailing ($)
input double InpBankGiveTrendPct   = 40.0;          // Give-back % of hedge peak: trend still WITH hedge (loose)
input double InpBankGiveNeutralPct = 25.0;          // Give-back % of hedge peak: trend mixed
input double InpBankGiveAgainstPct = 12.0;          // Give-back % of hedge peak: trend turned AGAINST hedge (tight)
input double InpBankMinGiveUSD = 500.0;             // Minimum hedge give-back ($)
input bool   InpBankOnTrendFlip = true;             // Also close hedge when trend turns back to main side
input int    InpHedgeCooldownMin = 3;               // Minutes before a new hedge after banking

input group "Fast recovery"
input bool   InpCountBanked   = true;               // Add banked hedge profit to basket total (cycle P/L)
input ENUM_CYCLE_MODE InpCycleMode = CY_HISTORY;   // How the cycle P/L is measured
input datetime InpCycleStart  = 0;                  // Cycle start (0 = auto: oldest open position time)
input double InpSeedBanked    = 0.0;                // Hedge profit already banked before this version ($, used once if nothing saved)

input group "Trend Booster (faster recovery)"
input bool   InpUseBooster    = true;               // Open boosters with the trend in favour of the main side
input long   InpBoostMagic    = 9010;               // Booster magic
input double InpBoostRatio    = 0.25;               // Booster lot = base net lots x this
input double InpBoostMaxLot   = 20.0;               // Max lots per booster
input int    InpBoostMaxOrders= 3;                  // Max open boosters
input double InpBoostStepUSD  = 3.0;                // New booster every $ move further in favour
input double InpBoostTrailStartUSD = 1000.0;        // Booster profit to arm booster trailing ($)
input bool   InpBoostM1Confirm = true;              // Also need M1 EMA in the same direction
input bool   InpBoostOnlyInDD = true;               // Boosters only while the cycle is in drawdown
input double InpBoostRescueUSD = 100.0;             // Rescue: close boosters when back to this profit ($)
input bool   InpBoostPayFromBank = true;            // Rescue: pay booster loss from banked profit
input double InpBoostPayPct   = 50.0;               // Rescue: max % of banked that may pay booster loss

input group "Trend group close (winners WITH trend + losers AGAINST trend, together in profit)"
input bool   InpUseGroupClose = true;               // Enable trend group close
input double InpGroupMinWinnerUSD = 50.0;           // A with-trend position counts as winner from this profit ($)
input double InpGroupArmUSD   = 500.0;              // Start group trailing when with-trend winners total this ($)
input double InpGroupGiveTrendPct   = 40.0;         // Give-back % of peak: trend unchanged (loose)
input double InpGroupGiveNeutralPct = 25.0;         // Give-back % of peak: trend mixed
input double InpGroupGiveAgainstPct = 12.0;         // Give-back % of peak: trend turned (tight)
input double InpGroupMinGiveUSD = 150.0;            // Minimum give-back ($)
input double InpGroupLoserPct = 70.0;               // % of winners' profit used to close against-trend losers

input group "Alerts & panel"
input bool   InpAlerts        = true;               // Pop-up alerts
input bool   InpPush          = true;               // Push notifications
input bool   InpShowPanel     = true;               // Show panel + buttons

//=== GLOBALS ========================================================
#define PFX "RHM_"
struct SState
  {
   double wBuy, wSell, wBuyW, wSellW, wPL; int wCount;   // managed (other EAs + manual)
   double oBuy, oSell, oBuyW, oSellW, oPL; int oCount;   // own hedges
   double oLastPrice; long oLastMsc;
   double bBuy, bSell, bPL; int bCount;                  // boosters (also included in w*)
   double bLastPrice; long bLastMsc;
  };
SState   S;
long     g_watch[];
int      g_hF1 = INVALID_HANDLE, g_hS1 = INVALID_HANDLE, g_hF2 = INVALID_HANDLE, g_hS2 = INVALID_HANDLE;
int      g_hF0 = INVALID_HANDLE, g_hS0 = INVALID_HANDLE;   // M1 confirm for boosters
double   g_boostPeak = 0.0, g_boostLock = 0.0;
bool     g_boostRescue = false;
datetime g_cycleStart = 0;       // start of the current cycle (gold only)
double   g_realized = 0.0;        // closed gold P/L since cycle start (managed magics)
datetime g_lastHist = 0;
string   g_gvCyc = "";
bool     g_grpOn = false;
int      g_grpDir = 0;
double   g_grpPeak = 0.0, g_grpLock = 0.0, g_grpW = 0.0;
bool     g_autoHedge = true;
bool     g_trailOn = false;
double   g_peak = 0.0, g_lock = 0.0;
double   g_hedgePeak = 0.0;
datetime g_lastBank = 0;
string   g_status = "Watching";
double   g_banked = 0.0;          // hedge profit banked in the current cycle
double   g_hedgeLock = 0.0;       // current hedge trailing lock ($)
string   g_gv = "";

void SaveBanked()
  {
   if(!MQLInfoInteger(MQL_TESTER)) GlobalVariableSet(g_gv, g_banked);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpBaseRatio <= 0.0 || InpMaxRatio < InpBaseRatio || InpStepRatio <= 0.0)
     { Print("Invalid hedge ratios"); return INIT_PARAMETERS_INCORRECT; }
   if(InpHedgeStepUSD <= 0.0 || InpMaxOrderLot <= 0.0)
     { Print("Invalid hedge step / max order lot"); return INIT_PARAMETERS_INCORRECT; }
   if(InpGiveTrendPct <= 0.0 || InpGiveNeutralPct <= 0.0 || InpGiveAgainstPct <= 0.0)
     { Print("Give-back % must be > 0"); return INIT_PARAMETERS_INCORRECT; }
   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     { Print("Needs a HEDGING account"); return INIT_FAILED; }

   ParseMagics();
   trade.SetExpertMagicNumber((ulong)InpMagic);
   trade.SetDeviationInPoints(InpDeviationPts);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_hF1 = iMA(_Symbol, InpTrendTF1, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
   g_hS1 = iMA(_Symbol, InpTrendTF1, InpSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
   g_hF2 = iMA(_Symbol, InpTrendTF2, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
   g_hS2 = iMA(_Symbol, InpTrendTF2, InpSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
   g_hF0 = iMA(_Symbol, PERIOD_M1, InpFastEMA, 0, MODE_EMA, PRICE_CLOSE);
   g_hS0 = iMA(_Symbol, PERIOD_M1, InpSlowEMA, 0, MODE_EMA, PRICE_CLOSE);
   if(g_hF1 == INVALID_HANDLE || g_hS1 == INVALID_HANDLE || g_hF2 == INVALID_HANDLE || g_hS2 == INVALID_HANDLE ||
      g_hF0 == INVALID_HANDLE || g_hS0 == INVALID_HANDLE)
     { Print("EMA handle failed"); return INIT_FAILED; }
   if(InpBoostMagic == InpMagic) { Print("Booster magic must differ from hedge magic"); return INIT_PARAMETERS_INCORRECT; }

   g_autoHedge = InpUseHedge;
   g_gv = "RHM_BANK_" + _Symbol + "_" + IntegerToString(InpMagic);
   g_banked = (!MQLInfoInteger(MQL_TESTER) && GlobalVariableCheck(g_gv)) ? GlobalVariableGet(g_gv) : 0.0;
   if(g_banked == 0.0 && InpSeedBanked > 0.0) { g_banked = InpSeedBanked; SaveBanked(); }
   g_gvCyc = "RHM_CYC_" + _Symbol + "_" + IntegerToString(InpMagic);
   if(InpCycleStart > 0) g_cycleStart = InpCycleStart;
   else if(!MQLInfoInteger(MQL_TESTER) && GlobalVariableCheck(g_gvCyc)) g_cycleStart = (datetime)(long)GlobalVariableGet(g_gvCyc);
   if(InpShowPanel) CreateButtons();
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_hF1 != INVALID_HANDLE) IndicatorRelease(g_hF1);
   if(g_hS1 != INVALID_HANDLE) IndicatorRelease(g_hS1);
   if(g_hF2 != INVALID_HANDLE) IndicatorRelease(g_hF2);
   if(g_hS2 != INVALID_HANDLE) IndicatorRelease(g_hS2);
   if(g_hF0 != INVALID_HANDLE) IndicatorRelease(g_hF0);
   if(g_hS0 != INVALID_HANDLE) IndicatorRelease(g_hS0);
   ObjectsDeleteAll(0, PFX);
   Comment("");
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   Collect();
   if(S.wCount + S.oCount == 0)
     {
      g_trailOn = false; g_peak = 0.0; g_lock = 0.0; g_hedgePeak = 0.0;
      if(g_banked != 0.0) { g_banked = 0.0; SaveBanked(); }
      ResetCycle();
      g_status = "No positions";
      Panel();
      return;
     }

   double total  = S.wPL + S.oPL;                              // floating P/L of all positions
   UpdateRealized();
   double cycle  = total + ((InpCycleMode == CY_HISTORY) ? g_realized : (InpCountBanked ? g_banked : 0.0));
   double netAll = (S.wBuy + S.oBuy) - (S.wSell + S.oSell);
   double start  = TrailStart();

   //--- 1) basket smart trailing on the CYCLE P/L (all positions together)
   if(cycle >= start)
     {
      if(!g_trailOn)
        {
         g_trailOn = true;
         g_peak = cycle;
         Notify(StringFormat("Cycle in profit +$%.0f (floating $%.0f + %s $%.0f) - smart trailing ON", cycle, total,
                             InpCycleMode == CY_HISTORY ? "closed gold" : "banked", cycle - total));
        }
      if(cycle > g_peak) g_peak = cycle;
     }
   if(g_trailOn)
     {
      int ts = TrendScore(netAll);
      double givePct = (ts > 0) ? InpGiveTrendPct : (ts < 0 ? InpGiveAgainstPct : InpGiveNeutralPct);
      if(InpStepLock && g_peak >= 2.0 * start) givePct *= InpStepLockFactor;
      double give = MathMax(InpMinGiveUSD, g_peak * givePct / 100.0);
      g_lock = MathMax(start * InpMinLockPct / 100.0, g_peak - give);
      g_status = StringFormat("TRAILING  peak +$%.0f  lock +$%.0f", g_peak, g_lock);

      if(cycle <= g_lock && cycle > 0.0)
        {
         double booked = cycle;
         CloseAllManaged();
         Notify(StringFormat("CYCLE CLOSED IN PROFIT: about +$%.0f incl. banked hedge (peak +$%.0f)", booked, g_peak));
         g_trailOn = false; g_peak = 0.0; g_lock = 0.0; g_hedgePeak = 0.0;
         g_banked = 0.0; SaveBanked();
         ResetCycle();
         return;
        }
      if(cycle <= 0.0)
        {
         g_trailOn = false; g_peak = 0.0; g_lock = 0.0;   // never close at a loss - wait again
         Notify("Cycle fell back below 0 before lock - trailing reset, waiting");
        }
     }

   //--- 2) hedge profit bank (only while the basket is not trailing)
   if(InpBankHedge && S.oCount > 0 && !g_trailOn)
     {
      if(S.oPL > g_hedgePeak) g_hedgePeak = S.oPL;
      double wNet = S.wBuy - S.wSell;
      int    ms   = TrendScore(wNet);   // relative to MAIN side: -1 = trend with the hedge, +1 = turned back to main
      double gp   = (ms < 0) ? InpBankGiveTrendPct : (ms > 0 ? InpBankGiveAgainstPct : InpBankGiveNeutralPct);
      double give = MathMax(InpBankMinGiveUSD, g_hedgePeak * gp / 100.0);
      g_hedgeLock = (g_hedgePeak >= InpBankStartUSD) ? g_hedgePeak - give : 0.0;
      bool trailHit = g_hedgePeak >= InpBankStartUSD && S.oPL <= g_hedgePeak - give && S.oPL > 0.0;
      bool flipHit  = InpBankOnTrendFlip && ms > 0 && S.oPL >= InpBankStartUSD * 0.5;
      if(trailHit || flipHit)
        {
         double hp = S.oPL;
         CloseOwn();
         g_lastBank = TimeCurrent();
         g_hedgePeak = 0.0;
         g_hedgeLock = 0.0;
         g_banked += hp;
         SaveBanked();
         Notify(StringFormat("Hedge closed in profit +$%.0f (%s) | banked this cycle +$%.0f", hp,
                             trailHit ? "trend trailing" : "trend back to main side", g_banked));
         return;
        }
     }
   if(S.oCount == 0) { g_hedgePeak = 0.0; g_hedgeLock = 0.0; }

   //--- 2b) booster bank (trend-aware trailing on the boosters' own profit)
   if(S.bCount > 0 && !g_trailOn)
     {
      if(S.bPL > g_boostPeak) g_boostPeak = S.bPL;
      double baseNet = (S.wBuy - S.bBuy) - (S.wSell - S.bSell);
      int    ms   = TrendScore(baseNet);   // boosters trade WITH the main side
      double gp   = (ms > 0) ? InpBankGiveTrendPct : (ms < 0 ? InpBankGiveAgainstPct : InpBankGiveNeutralPct);
      double give = MathMax(InpBankMinGiveUSD, g_boostPeak * gp / 100.0);
      g_boostLock = (g_boostPeak >= InpBoostTrailStartUSD) ? g_boostPeak - give : 0.0;
      bool trailHit = g_boostPeak >= InpBoostTrailStartUSD && S.bPL <= g_boostPeak - give && S.bPL > 0.0;
      bool flipHit  = ms < 0 && S.bPL > 0.0;

      //--- booster recovery (rescue)
      if(!g_boostRescue && S.bPL < 0.0 && ms < 0)
        {
         g_boostRescue = true;
         Notify(StringFormat("Booster RESCUE mode: boosters -$%.0f and trend turned against - no new boosters", -S.bPL));
        }
      if(g_boostRescue)
        {
         if(S.bPL >= InpBoostRescueUSD)
           {
            double bp = S.bPL;
            CloseMagic(InpBoostMagic);
            g_banked += bp; SaveBanked();
            g_boostRescue = false; g_boostPeak = 0.0; g_boostLock = 0.0;
            Notify(StringFormat("Boosters RESCUED at +$%.0f | banked this cycle +$%.0f", bp, g_banked));
            return;
           }
         if(InpBoostPayFromBank && S.bPL < 0.0 && g_banked > 0.0 && -S.bPL <= g_banked * InpBoostPayPct / 100.0)
           {
            double bp = S.bPL;
            CloseMagic(InpBoostMagic);
            g_banked += bp; SaveBanked();                      // loss paid from banked: cycle P/L unchanged
            g_boostRescue = false; g_boostPeak = 0.0; g_boostLock = 0.0;
            Notify(StringFormat("Booster loss -$%.0f paid from banked profit (cycle unchanged, risk removed) | banked now +$%.0f", -bp, g_banked));
            return;
           }
        }
      if(trailHit || flipHit)
        {
         double bp = S.bPL;
         CloseMagic(InpBoostMagic);
         g_boostPeak = 0.0; g_boostLock = 0.0;
         g_banked += bp;
         SaveBanked();
         Notify(StringFormat("Boosters closed in profit +$%.0f (%s) | banked this cycle +$%.0f", bp,
                             trailHit ? "trend trailing" : "trend turned", g_banked));
         return;
        }
     }
   if(S.bCount == 0) { g_boostPeak = 0.0; g_boostLock = 0.0; g_boostRescue = false; }

   //--- 2c) booster entries (no hedge open, cycle in drawdown)
   if(InpUseBooster && S.oCount == 0 && !g_trailOn && !g_boostRescue && (!InpBoostOnlyInDD || cycle < 0.0))
      ManageBooster();

   //--- 2d) trend group close with trend-aware trailing
   if(InpUseGroupClose && !g_trailOn)
     {
      if(TrendGroupClose()) return;
     }
   else if(g_grpOn) { g_grpOn = false; g_grpPeak = 0.0; g_grpLock = 0.0; }

   //--- 3) smart hedge while the basket is in drawdown
   if(g_autoHedge && total < 0.0)
      ManageHedge(-total, false, 0.0);

   if(!g_trailOn)
      g_status = (cycle < 0.0) ? StringFormat("Cycle -$%.0f (needs +$%.0f to start trailing)", -cycle, start - cycle)
                               : StringFormat("Cycle +$%.0f (trail at +$%.0f)", cycle, start);
   Panel();
  }

//+------------------------------------------------------------------+
//| Positions                                                        |
//+------------------------------------------------------------------+
void ParseMagics()
  {
   string parts[];
   int n = StringSplit(InpWatchMagics, ',', parts);
   ArrayResize(g_watch, 0);
   for(int i = 0; i < n; i++)
     {
      string p = parts[i];
      StringTrimLeft(p);
      StringTrimRight(p);
      if(p == "") continue;
      int sz = ArraySize(g_watch);
      ArrayResize(g_watch, sz + 1);
      g_watch[sz] = StringToInteger(p);
     }
  }

bool IsWatched(const long magic)
  {
   if(magic == InpMagic) return false;
   if(magic == InpBoostMagic) return true;
   if(InpManageAll) return true;
   for(int i = 0; i < ArraySize(g_watch); i++)
      if(g_watch[i] == magic) return true;
   return false;
  }

void Collect()
  {
   ZeroMemory(S);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long   mg  = PositionGetInteger(POSITION_MAGIC);
      double v   = PositionGetDouble(POSITION_VOLUME);
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      double pl  = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      bool   buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(mg == InpMagic)
        {
         S.oCount++;
         S.oPL += pl;
         if(buy) { S.oBuy += v; S.oBuyW += v * op; }
         else    { S.oSell += v; S.oSellW += v * op; }
         long msc = PositionGetInteger(POSITION_TIME_MSC);
         if(msc > S.oLastMsc) { S.oLastMsc = msc; S.oLastPrice = op; }
        }
      else if(IsWatched(mg))
        {
         if(mg == InpBoostMagic)
           {
            S.bCount++;
            S.bPL += pl;
            if(buy) S.bBuy += v; else S.bSell += v;
            long bm = PositionGetInteger(POSITION_TIME_MSC);
            if(bm > S.bLastMsc) { S.bLastMsc = bm; S.bLastPrice = op; }
           }
         S.wCount++;
         S.wPL += pl;
         if(buy) { S.wBuy += v; S.wBuyW += v * op; }
         else    { S.wSell += v; S.wSellW += v * op; }
        }
     }
  }

//+------------------------------------------------------------------+
//| Trend: +1 both TFs with the net side, -1 both against, 0 mixed    |
//+------------------------------------------------------------------+
int TFDir(const int hf, const int hs)
  {
   double f[], s[];
   if(CopyBuffer(hf, 0, 1, 1, f) != 1 || CopyBuffer(hs, 0, 1, 1, s) != 1) return 0;
   return (f[0] > s[0]) ? 1 : (f[0] < s[0] ? -1 : 0);
  }

int TrendScore(const double net)
  {
   if(MathAbs(net) < SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN)) return 0;
   int side = (net > 0) ? 1 : -1;
   int d1 = TFDir(g_hF1, g_hS1), d2 = TFDir(g_hF2, g_hS2);
   if(d1 == side && d2 == side) return 1;
   if(d1 == -side && d2 == -side) return -1;
   return 0;
  }

double TrailStart()
  {
   if(InpTrailStartMode == MM_PCT) return AccountInfoDouble(ACCOUNT_BALANCE) * InpTrailStartPct / 100.0;
   return InpTrailStartUSD;
  }

double HedgeTrigger()
  {
   if(InpHedgeTrigMode == MM_PCT) return AccountInfoDouble(ACCOUNT_BALANCE) * InpHedgeTrigPct / 100.0;
   return InpHedgeTrigUSD;
  }

//+------------------------------------------------------------------+
//| Hedge                                                             |
//| force = true: manual button, hedge to forceRatio right away        |
//+------------------------------------------------------------------+
void ManageHedge(const double loss, const bool force, const double forceRatio)
  {
   double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double net    = S.wBuy - S.wSell;
   double ownNet = S.oBuy - S.oSell;
   double cover;
   if(net * ownNet > 0.0)
     {
      net += ownNet;                                            // old hedges flipped to the main side: count as exposure
      cover = 0.0;
     }
   else
      cover = MathAbs(ownNet);
   double absNet = MathAbs(net);
   if(absNet < vmin) return;

   int    hedgeDir = (net > 0) ? -1 : 1;                       // -1 = SELL hedge, +1 = BUY hedge
   double curRatio = cover / absNet;
   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double target;
   string why;

   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;

   if(force)
     {
      target = forceRatio;
      why = (forceRatio >= 1.0) ? "MANUAL LOCK 100%" : "MANUAL HEDGE";
     }
   else if(InpAutoLockPct > 0.0 && bal > 0.0 && loss >= bal * InpAutoLockPct / 100.0)
     {
      target = 1.0;
      why = "AUTO LOCK";
     }
   else
     {
      if(loss < HedgeTrigger()) return;
      if(TimeCurrent() - g_lastBank < InpHedgeCooldownMin * 60) return;
      if(InpNeedTrendAgainst && TrendScore(net) >= 0) return;   // only when trend is against the net side

      if(cover < vmin)
        {
         target = InpBaseRatio;
         why = "HEDGE ON";
        }
      else if(curRatio < InpBaseRatio - 0.05)
        {
         target = InpBaseRatio;                                  // other EA added DCA - top back up
         why = "HEDGE TOP-UP (exposure grew)";
        }
      else
        {
         bool moved = (net > 0) ? (tk.bid <= S.oLastPrice - InpHedgeStepUSD)
                                : (tk.ask >= S.oLastPrice + InpHedgeStepUSD);
         if(!moved) return;
         target = MathMin(InpMaxRatio, curRatio + InpStepRatio);
         why = StringFormat("HEDGE DCA +$%.1f", InpHedgeStepUSD);
        }
     }

   target = MathMin(target, 1.0);
   double add = NormVol(absNet * target - cover);
   if(add < vmin) return;
   if(!force && why != "AUTO LOCK" && tk.ask - tk.bid > InpMaxSpreadUSD) { g_status = "Hedge waiting: spread too wide"; return; }

   double done = OpenChunks(hedgeDir, add, "RHM " + why);
   if(done > 0.0)
      Notify(StringFormat("%s: %s %.2f lots (net %.2f, cover %.0f%% -> %.0f%%, basket -$%.0f)",
                          why, hedgeDir > 0 ? "BUY" : "SELL", done, absNet,
                          curRatio * 100.0, (cover + done) / absNet * 100.0, loss));
  }

//+------------------------------------------------------------------+
//| Trend Booster: trades WITH the main side when the trend turns     |
//+------------------------------------------------------------------+
void ManageBooster()
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double baseNet = (S.wBuy - S.bBuy) - (S.wSell - S.bSell);   // exposure of the other EAs / manual
   if(MathAbs(baseNet) < vmin) return;
   int dir = (baseNet > 0) ? 1 : -1;
   if(TrendScore(baseNet) <= 0) return;                          // M5 + M15 must favour the main side
   if(InpBoostM1Confirm && TFDir(g_hF0, g_hS0) != dir) return;
   if(S.bCount >= InpBoostMaxOrders) return;

   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   if(S.bCount > 0)
     {
      bool moved = (dir > 0) ? (tk.ask >= S.bLastPrice + InpBoostStepUSD) : (tk.bid <= S.bLastPrice - InpBoostStepUSD);
      if(!moved) return;
     }
   if(tk.ask - tk.bid > InpMaxSpreadUSD) return;

   double lots = NormVol(MathMin(InpBoostMaxLot, MathAbs(baseNet) * InpBoostRatio));
   if(lots < vmin) return;
   trade.SetExpertMagicNumber((ulong)InpBoostMagic);
   double done = OpenChunks(dir, lots, StringFormat("RHM BOOST %d", S.bCount + 1));
   trade.SetExpertMagicNumber((ulong)InpMagic);
   if(done > 0.0)
      Notify(StringFormat("BOOSTER %d: %s %.2f lots with the trend (main net %.2f, cycle in drawdown)",
                          S.bCount + 1, dir > 0 ? "BUY" : "SELL", done, MathAbs(baseNet)));
  }

//+------------------------------------------------------------------+
//| Trend group close                                                 |
//+------------------------------------------------------------------+
bool TrendGroupClose()
  {
   int d1 = TFDir(g_hF1, g_hS1), d2 = TFDir(g_hF2, g_hS2);
   int td = (d1 == d2) ? d1 : 0;                       // current trend: +1 BUY, -1 SELL, 0 mixed
   if(td == 0 && !g_grpOn) { g_grpW = 0.0; return false; }
   int gd = g_grpOn ? g_grpDir : td;                    // group direction (fixed once armed)
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);

   ulong  wT[];  double W = 0.0;
   ulong  lT[];  double lCost[];
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long mg = PositionGetInteger(POSITION_MAGIC);
      bool own = (mg == InpMagic);
      if(!own && !IsWatched(mg)) continue;
      int    dir = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      double pl  = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double vol = PositionGetDouble(POSITION_VOLUME);
      if(!own && dir == gd && pl >= InpGroupMinWinnerUSD)       // own hedges are never used as winners (own trailing)
        { int n = ArraySize(wT); ArrayResize(wT, n + 1); wT[n] = t; W += pl; }
      else if(dir == -gd && pl < 0.0 && vol > 0.0)
        { int n = ArraySize(lT); ArrayResize(lT, n + 1); ArrayResize(lCost, n + 1); lT[n] = t; lCost[n] = -pl / vol; }
     }
   g_grpW = W;
   int nL = ArraySize(lT);
   if(nL == 0)                                          // nothing against the trend: leave it to the cycle exit
     { if(g_grpOn) { g_grpOn = false; g_grpPeak = 0.0; g_grpLock = 0.0; } return false; }

   //--- arm
   if(!g_grpOn)
     {
      if(td == 0 || W < InpGroupArmUSD) return false;
      g_grpOn = true; g_grpDir = td; g_grpPeak = W;
      Notify(StringFormat("Group trailing ON (%s trend): with-trend winners +$%.0f", td > 0 ? "BUY" : "SELL", W));
     }
   if(W > g_grpPeak) g_grpPeak = W;

   //--- trend-aware give-back
   double gp = (td == g_grpDir) ? InpGroupGiveTrendPct : (td == -g_grpDir ? InpGroupGiveAgainstPct : InpGroupGiveNeutralPct);
   double give = MathMax(InpGroupMinGiveUSD, g_grpPeak * gp / 100.0);
   g_grpLock = g_grpPeak - give;

   if(W <= 0.0) { g_grpOn = false; g_grpPeak = 0.0; g_grpLock = 0.0; return false; }   // never close at a loss
   if(W > g_grpLock) return false;

   //--- execute: close winners, spend part of their profit on against-trend losers
   for(int a = 0; a < nL - 1; a++)
      for(int b = a + 1; b < nL; b++)
         if(lCost[b] < lCost[a])
           {
            double c = lCost[a]; lCost[a] = lCost[b]; lCost[b] = c;
            ulong  x = lT[a];    lT[a] = lT[b];       lT[b] = x;
           }
   for(int k = 0; k < ArraySize(wT); k++)
      if(!trade.PositionClose(wT[k], InpDeviationPts))
         Print("Group: close winner failed #", wT[k], ": ", trade.ResultRetcodeDescription());

   double budget = W * InpGroupLoserPct / 100.0;
   double paid = 0.0, lotsClosed = 0.0;
   for(int k = 0; k < nL && budget > 0.0; k++)
     {
      if(!PositionSelectByTicket(lT[k])) continue;
      double vol = PositionGetDouble(POSITION_VOLUME);
      double pl  = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double cpl = (pl < 0.0) ? -pl / vol : 0.0;
      double lots = (cpl > 0.0) ? NormVol(MathMin(vol, budget / cpl)) : vol;
      if(lots < vmin) break;
      bool ok = (lots >= vol - 1e-9) ? trade.PositionClose(lT[k], InpDeviationPts)
                                     : trade.PositionClosePartial(lT[k], lots, InpDeviationPts);
      if(!ok) { Print("Group: close loser failed #", lT[k], ": ", trade.ResultRetcodeDescription()); continue; }
      budget -= lots * cpl;
      paid   += lots * cpl;
      lotsClosed += lots;
     }
   double net = W - paid;
   g_banked += net;
   SaveBanked();
   Notify(StringFormat("TREND GROUP CLOSE (%s): winners +$%.0f (peak +$%.0f), %s losers %.2f lots -$%.0f, group net +$%.0f | banked +$%.0f",
                       g_grpDir > 0 ? "BUY" : "SELL", W, g_grpPeak, g_grpDir > 0 ? "SELL" : "BUY", lotsClosed, paid, net, g_banked));
   g_grpOn = false; g_grpPeak = 0.0; g_grpLock = 0.0;
   return true;
  }

void CloseMagic(const long magic)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != magic) continue;
      if(!trade.PositionClose(t, InpDeviationPts))
         Print("Close failed #", t, ": ", trade.ResultRetcodeDescription());
     }
  }

double OpenChunks(const int dir, const double lots, const string cmt)
  {
   double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double chunk = MathMin(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), InpMaxOrderLot);
   double left = lots, done = 0.0;
   for(int g = 0; g < 100 && left >= vmin - 1e-9; g++)
     {
      double v = NormVol(MathMin(left, chunk));
      if(v < vmin) break;
      bool ok = (dir > 0) ? trade.Buy(v, _Symbol, 0.0, 0.0, 0.0, cmt) : trade.Sell(v, _Symbol, 0.0, 0.0, 0.0, cmt);
      uint rc = trade.ResultRetcode();
      if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE_PARTIAL))
        { Print(cmt, " failed: ", rc, " ", trade.ResultRetcodeDescription()); break; }
      left -= v;
      done += v;
     }
   return done;
  }

//+------------------------------------------------------------------+
//| Closing                                                           |
//+------------------------------------------------------------------+
void CloseOwn()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(!trade.PositionClose(t, InpDeviationPts))
         Print("Close failed #", t, ": ", trade.ResultRetcodeDescription());
     }
  }

// Close every managed position + hedges: winners first, then the rest
void CloseAllManaged()
  {
   for(int pass = 0; pass < 2; pass++)
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
         long mg = PositionGetInteger(POSITION_MAGIC);
         if(mg != InpMagic && !IsWatched(mg)) continue;
         double pl = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
         if(pass == 0 && pl <= 0.0) continue;
         if(!trade.PositionClose(t, InpDeviationPts))
            Print("Close failed #", t, ": ", trade.ResultRetcodeDescription());
        }
  }

//+------------------------------------------------------------------+
//| Helpers                                                           |
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| Gold-only cycle: closed P/L since cycle start (managed magics)    |
//+------------------------------------------------------------------+
bool IsManagedMagic(const long mg) { return mg == InpMagic || IsWatched(mg); }

void ResetCycle()
  {
   g_cycleStart = 0;
   g_realized = 0.0;
   if(!MQLInfoInteger(MQL_TESTER) && GlobalVariableCheck(g_gvCyc)) GlobalVariableDel(g_gvCyc);
  }

void UpdateRealized()
  {
   if(InpCycleMode != CY_HISTORY) return;
   if(g_cycleStart == 0)
     {
      datetime oldest = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
         if(!IsManagedMagic(PositionGetInteger(POSITION_MAGIC))) continue;
         datetime ot = (datetime)PositionGetInteger(POSITION_TIME);
         if(oldest == 0 || ot < oldest) oldest = ot;
        }
      if(oldest == 0) return;
      g_cycleStart = oldest;
      if(!MQLInfoInteger(MQL_TESTER)) GlobalVariableSet(g_gvCyc, (double)(long)g_cycleStart);
      g_lastHist = 0;
     }
   if(TimeCurrent() - g_lastHist < 5) return;            // refresh every 5 seconds
   g_lastHist = TimeCurrent();
   if(!HistorySelect(g_cycleStart, TimeCurrent() + 60)) return;
   double sum = 0.0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      if(!IsManagedMagic(HistoryDealGetInteger(d, DEAL_MAGIC))) continue;
      long entry = HistoryDealGetInteger(d, DEAL_ENTRY);
      sum += HistoryDealGetDouble(d, DEAL_COMMISSION);
      if(entry == DEAL_ENTRY_OUT || entry == DEAL_ENTRY_INOUT || entry == DEAL_ENTRY_OUT_BY)
         sum += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP);
     }
   g_realized = sum;
  }

double NormVol(const double v)
  {
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) step = 0.01;
   double r = MathFloor(v / step + 1e-9) * step;
   int d = (int)MathMax(0.0, MathCeil(-MathLog10(step)));
   return NormalizeDouble(r, d);
  }

void Notify(const string msg)
  {
   string full = "[RHM " + _Symbol + "] " + msg;
   Print(full);
   if(MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_OPTIMIZATION)) return;
   if(InpAlerts) Alert(full);
   if(InpPush) SendNotification(full);
  }

//+------------------------------------------------------------------+
//| Panel + buttons                                                   |
//+------------------------------------------------------------------+
void MakeButton(const string name, const int x, const int y, const int w, const string text, const color bg)
  {
   if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, 24);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
  }

void CreateButtons()
  {
   MakeButton(PFX + "AUTO",  10, 250, 150, g_autoHedge ? "AUTO HEDGE: ON" : "AUTO HEDGE: OFF", g_autoHedge ? C'25,120,65' : C'120,40,40');
   MakeButton(PFX + "HEDGE", 165, 250, 150, "HEDGE 50% NOW", C'120,80,20');
   MakeButton(PFX + "LOCK",  10, 280, 150, "LOCK 100%", C'140,45,45');
   MakeButton(PFX + "CLOSEH",165, 280, 150, "CLOSE HEDGE (profit)", C'20,95,140');
   MakeButton(PFX + "CLOSEALL", 10, 310, 305, "CLOSE ALL (only if cycle in profit)", C'25,120,65');
  }

void Panel()
  {
   if(!InpShowPanel || MQLInfoInteger(MQL_OPTIMIZATION)) return;
   double total = S.wPL + S.oPL;
   double bl = S.wBuy + S.oBuy, sl = S.wSell + S.oSell;
   double netAll = bl - sl;
   double be = (MathAbs(netAll) > 1e-9) ? ((S.wBuyW + S.oBuyW) - (S.wSellW + S.oSellW)) / netAll : 0.0;
   double wNet = S.wBuy - S.wSell;
   double cover = (wNet > 0) ? (S.oSell - S.oBuy) : (S.oBuy - S.oSell);
   int ts = TrendScore(netAll);
   string tr = (ts > 0) ? "WITH net side" : (ts < 0 ? "AGAINST net side" : "MIXED");

   string s = "==== RECOVERY HEDGE MANAGER v1.06 ====\n";
   s += StringFormat("Managed: %d pos | BUY %.2f lot | SELL %.2f lot | P/L $%.0f\n", S.wCount, S.wBuy, S.wSell, S.wPL);
   s += StringFormat("Hedge  : %d pos | BUY %.2f | SELL %.2f | P/L $%.0f | cover %.0f%%\n",
                     S.oCount, S.oBuy, S.oSell, S.oPL, MathAbs(wNet) > 0 ? MathMax(0.0, cover) / MathAbs(wNet) * 100.0 : 0.0);
   s += StringFormat("NET %.2f lot | $1 move = $%.0f | Breakeven %s\n", netAll,
                     MathAbs(netAll) * SymbolInfoDouble(_Symbol, SYMBOL_TRADE_CONTRACT_SIZE),
                     MathAbs(netAll) > 1e-9 ? DoubleToString(be, _Digits) : "-");
   double cyc = total + ((InpCycleMode == CY_HISTORY) ? g_realized : (InpCountBanked ? g_banked : 0.0));
   if(InpCycleMode == CY_HISTORY)
      s += StringFormat("FLOATING: $%.0f | CLOSED gold since %s: $%.0f | CYCLE: $%.0f\n", total,
                        g_cycleStart > 0 ? TimeToString(g_cycleStart, TIME_DATE | TIME_MINUTES) : "-", g_realized, cyc);
   else
      s += StringFormat("FLOATING: $%.0f | BANKED: +$%.0f | CYCLE: $%.0f\n", total, g_banked, cyc);
   s += StringFormat("Basket trail start +$%.0f%s\n", TrailStart(), g_trailOn ? StringFormat(" | peak +$%.0f lock +$%.0f", g_peak, g_lock) : "");
   if(S.bCount > 0)
      s += StringFormat("Booster: %d pos | BUY %.2f | SELL %.2f | P/L $%.0f | %s\n", S.bCount, S.bBuy, S.bSell, S.bPL,
                        g_boostRescue ? "RESCUE (exit at +$" + DoubleToString(InpBoostRescueUSD, 0) + ")" :
                        (g_boostLock > 0.0 ? "lock +$" + DoubleToString(g_boostLock, 0) : "trail arms at +$" + DoubleToString(InpBoostTrailStartUSD, 0)));
   if(InpUseGroupClose)
      s += g_grpOn ? StringFormat("Group trail (%s): winners +$%.0f | peak +$%.0f | lock +$%.0f\n", g_grpDir > 0 ? "BUY" : "SELL", g_grpW, g_grpPeak, g_grpLock)
                   : StringFormat("Group trail: waiting (winners +$%.0f, arms at +$%.0f)\n", g_grpW, InpGroupArmUSD);
   if(S.oCount > 0)
      s += StringFormat("Hedge trail: peak +$%.0f | lock %s\n", g_hedgePeak, g_hedgeLock > 0.0 ? "+$" + DoubleToString(g_hedgeLock, 0) : "(arms at +$" + DoubleToString(InpBankStartUSD, 0) + ")");
   s += StringFormat("Trend (%s+%s): %s\n", StringSubstr(EnumToString(InpTrendTF1), 7), StringSubstr(EnumToString(InpTrendTF2), 7), tr);
   s += StringFormat("Hedge trigger -$%.0f | DCA step $%.1f | max %.0f%%\n", HedgeTrigger(), InpHedgeStepUSD, InpMaxRatio * 100.0);
   s += "Status: " + g_status + "\n";
   s += "No SL - exit only when the CYCLE (floating + banked hedge) is in profit";
   Comment(s);

   ObjectSetString(0, PFX + "AUTO", OBJPROP_TEXT, g_autoHedge ? "AUTO HEDGE: ON" : "AUTO HEDGE: OFF");
   ObjectSetInteger(0, PFX + "AUTO", OBJPROP_BGCOLOR, g_autoHedge ? C'25,120,65' : C'120,40,40');
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK || StringFind(sparam, PFX) != 0) return;
   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   Collect();
   double total = S.wPL + S.oPL;

   if(sparam == PFX + "AUTO")
      g_autoHedge = !g_autoHedge;
   else if(sparam == PFX + "HEDGE")
      ManageHedge(MathMax(0.0, -total), true, InpBaseRatio);
   else if(sparam == PFX + "LOCK")
      ManageHedge(MathMax(0.0, -total), true, 1.0);
   else if(sparam == PFX + "CLOSEH")
     {
      if(S.oCount > 0 && S.oPL > 0.0) { double hp = S.oPL; CloseOwn(); g_lastBank = TimeCurrent(); g_banked += hp; SaveBanked(); Notify(StringFormat("Hedge closed manually +$%.0f | banked +$%.0f", hp, g_banked)); }
      else Print("Close hedge skipped: hedge not in profit ($", DoubleToString(S.oPL, 0), ")");
     }
   else if(sparam == PFX + "CLOSEALL")
     {
      double cyc = total + ((InpCycleMode == CY_HISTORY) ? g_realized : (InpCountBanked ? g_banked : 0.0));
      if(cyc > 0.0) { CloseAllManaged(); Notify(StringFormat("ALL closed manually, cycle about +$%.0f", cyc)); g_trailOn = false; g_peak = 0.0; g_banked = 0.0; SaveBanked(); ResetCycle(); }
      else Print("Close all skipped: cycle not in profit ($", DoubleToString(cyc, 0), ")");
     }
   Panel();
  }
//+------------------------------------------------------------------+
