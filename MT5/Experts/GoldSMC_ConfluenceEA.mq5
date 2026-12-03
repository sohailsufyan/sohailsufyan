//+------------------------------------------------------------------+
//|                                        GoldSMC_ConfluenceEA.mq5 |
//|  XAUUSD multi-module confluence EA: SMC zones (M15 + H1), Asian   |
//|  range sweep, Daily open PO3, H1/H4 breakout - risk-based lots,   |
//|  3-step exits and smart fast recovery (Fibonacci re-entry).       |
//+------------------------------------------------------------------+
#property copyright "sohailsufyan"
#property version   "1.01"
#property description "SMC confluence (H4 structure bias, FVG / OB / IFVG / breaker zones, liquidity sweep, premium /"
#property description "discount, fib, key levels, killzones, volume, DXY) + Asian sweep + PO3 + H1/H4 breakout."
#property description "Risk / score / volatility based lots, chop + news filters, 3-step exits, structure trailing,"
#property description "smart recovery: staged hedge, H1 trend-back + fib re-entry, loss netting, cycle exit in profit."

/*
 =====================================================================
  BIAS
 =====================================================================
  H4 market structure (swing pivots, HH/HL/LH/LL, break of structure on close).
  D1 structure must not be against. Daily RSI regime (default: BUY only when RSI > 40,
  SELL only when RSI < 60; strict = needs 60 / 40). MIXED structure = no trade.

 =====================================================================
  MODULES (each ON/OFF)
 =====================================================================
  Z15 / Z60  SMC zones on M15 and H1: FVG with displacement + order block extension.
             Broken zones flip once (IFVG / breaker). Score: BOS, SWEEP, EQL/EQH,
             LIQ (key level swept), BIG, DISC/PREM, FIB 0.5-0.79, VOL, + killzone,
             - DXY against. Entry on an M5 trigger inside the zone: PIN / ENG /
             WICKS / CHOCH. Optional limit order at 50% of fresh FVGs (LIM).
  AS         Asian range sweep: London window, sweep of the Asia high / low and an
             M5 trigger back inside the range.
  PO3        Daily open zone (Power of 3) with H1 reversal confirmation.
  BO1 / BO4  H1 / H4 range breakout, armed (strong candle / continuation / retest).
  RE         Smart recovery re-entry (see below).

  v1.01: D1 against H4 no longer blocks - trade allowed with -1 score (B setup, half
  risk); H4 mixed -> H1 structure as bias (-1 score). More zones (smaller FVG /
  displacement), longer signal / session / Asia window, 6 trades a day.
  Profit lock $ caps: breakeven at min(0.8 ATR, $8), TP1 at min(1.2 ATR, $12),
  ATR trailing distance max $15 - so a $3-4k open profit is not given back.

 =====================================================================
  LOT SIZE
 =====================================================================
  Risk-based: loss up to the fail point = equity x InpRiskPct %. A+ setup (score
  >= InpScoreAPlus) full risk, B setup x InpBRiskMult. High volatility (ATR H1 /
  ATR100 > InpVolHighRatio) -> lot / ratio (min half). Losing streak brake.

 =====================================================================
  FILTERS (only block NEW trades, never close anything)
 =====================================================================
  Session, Friday cutoff, chop (ADX / ATR ratio / range compression votes), news
  (MT5 calendar, high impact, live only), margin level, floating DD, account lots,
  other EA magics, recovery side, max per side (+ pyramids when protected), max
  trades and recovery cycles per day, spread, key level right in front.

 =====================================================================
  EXITS (server-side, never a loss)
 =====================================================================
  TP1 (1.2 ATR) close 40% -> TP2 (ERL / key level) close 30% -> runner.
  Breakeven at 0.8 ATR or after TP1, then structure / ATR trailing (best).
  Time stop: no progress after N M15 candles and small profit -> close.

 =====================================================================
  SMART RECOVERY (no stop loss)
 =====================================================================
  Fail = close of the zone TF beyond the fail level, or 1.5 ATR(H1) against.
  1) Hedge 50% at once, 70% when an H1 close confirms the move against.
  2) Hedge DCA every ATR(H1) (not in chop / news), max ratio and max hedge lots.
  3) Trend back: H1 closes back above the previous H1 high (BUY side) after the
     drop A (avg entry) -> B (extreme): hedge banked if in profit, its profit
     cuts part of the losing trade (loss netting, always net >= 0).
  4) Re-entry: pullback to 0.5-0.618 of the B -> C bounce + M5 trigger -> RE trade
     in the main direction, partials at fib 0.382 / 0.618 of A -> B, runner to A.
  5) H1 close beyond B = turn failed -> hedge back on.
  6) Hedge bank (trend-aware trailing / trend flip / key level) + cycle exit: all
     trades and hedges close together only in profit.

  Magic: InpMagic (trades), InpHedgeMagic (hedges). Other EAs are never touched.
  Replaces GoldSwingBreakoutEA. In RecoveryHedgeManager set InpManageAll=false and
  InpWatchMagics=1001,2002,3003. No profit is guaranteed. Test on demo first.
*/

#include <Trade/Trade.mqh>
CTrade trade;

enum ENUM_RSI_MODE
  {
   RSI_OFF         = 0,   // Off
   RSI_NOT_AGAINST = 1,   // Not against (BUY needs RSI > 40, SELL < 60)
   RSI_STRICT      = 2    // Strict (BUY needs RSI >= 60, SELL <= 40)
  };
enum ENUM_STREAK
  {
   STREAK_HALF_LOT = 0,   // Half lot
   STREAK_PAUSE    = 1    // Pause new trades
  };
enum ENUM_D1_MODE
  {
   D1_BLOCK   = 0,   // Block the trade
   D1_PENALTY = 1    // Allow with -1 score (B setup, half risk)
  };
enum ENUM_TRAIL_MODE
  {
   TRAIL_ATR       = 0,   // ATR trailing
   TRAIL_STRUCTURE = 1,   // M15 structure (last HL / LH)
   TRAIL_BEST      = 2    // Best of both (tighter SL)
  };

//=== INPUTS =========================================================
input group "General"
input long   InpMagic          = 8008;     // Trades magic
input long   InpHedgeMagic     = 8009;     // Hedges magic
input double InpMaxSpreadUSD   = 0.80;     // Max spread for new trades ($)
input int    InpDeviationPts   = 50;       // Max slippage (points)
input int    InpATRPeriod      = 14;       // ATR period

input group "Lot size (risk + score + volatility + streak)"
input bool   InpUseRiskLot     = true;     // true = risk-based lot, false = fixed lot
input double InpRiskPct        = 0.5;      // Risk % of equity up to the fail point (A+ setup)
input double InpLot            = 3.0;      // Fixed lot (A+ setup) when risk lot is off
input double InpMinRiskATR     = 0.5;      // Sizing distance at least ATR(H1) x this
input double InpMinLot         = 0.50;     // Min lot
input double InpMaxLot         = 10.0;     // Max lot
input int    InpScoreAPlus     = 5;        // Score >= this = A+ setup (full risk)
input int    InpMinScore       = 2;        // Score >= this = B setup (min to trade)
input double InpBRiskMult      = 0.5;      // B setup lot multiplier
input bool   InpUseVolSizing   = true;     // Lower lot on high volatility
input double InpVolHighRatio   = 1.5;      // ATR(H1) / ATR100(H1) above this -> lot / ratio (min half)
input int    InpStreakFails    = 3;        // Losing streak: fails in a row
input ENUM_STREAK InpStreakMode = STREAK_HALF_LOT; // Losing streak action
input int    InpStreakPauseHours = 4;      // Pause hours (pause mode)

input group "Modules"
input bool   InpUseZonesM15    = true;     // SMC zones on M15
input bool   InpUseZonesH1     = true;     // SMC zones on H1
input bool   InpUseAsia        = true;     // Asian range sweep
input bool   InpUsePO3         = true;     // Daily open zone (PO3)
input bool   InpUseBreakout    = true;     // H1 / H4 range breakout
input bool   InpUseLimit       = true;     // Limit order at 50% of fresh FVG zones
input double InpLimitShare     = 0.5;      // Lot share on the limit (rest on the trigger)
input int    InpLimitExpiryBars= 16;       // Limit expires after this many zone-TF candles
input bool   InpUseIFVG        = true;     // Broken zones flip once (IFVG / breaker)
input bool   InpUsePyramid     = true;     // Add to winners (trades with protected SL)
input int    InpMaxPyramid     = 2;        // Extra trades per side when the others are protected
input int    InpReEntriesPerZone = 1;      // Re-entries on the same zone after a BE / profit exit

input group "Triggers (M5)"
input bool   InpTrigPin        = true;     // Pin bar
input bool   InpTrigEngulf     = true;     // Engulfing
input bool   InpTrigWicks      = true;     // Multiple wick rejections
input bool   InpTrigChoch      = true;     // CHoCH (close beyond last N candles)
input double InpPinWickPct     = 55.0;     // Pin bar: rejection wick >= % of range
input int    InpChochBars      = 5;        // CHoCH candles
input int    InpSignalBars     = 3;        // A signal stays valid this many M5 candles

input group "Bias (H4 structure + D1 + Daily RSI)"
input int    InpPivotBars      = 3;        // Swing = candle with this many candles on each side
input int    InpStructBars     = 200;      // Candles scanned for structure
input ENUM_D1_MODE InpD1AgainstMode = D1_PENALTY; // D1 structure against the bias
input bool   InpH1FallbackBias = true;     // H4 mixed -> use H1 structure as bias (-1 score)
input ENUM_RSI_MODE InpRSIMode = RSI_NOT_AGAINST; // Daily RSI regime
input int    InpRSIPeriod      = 7;        // Daily RSI period
input double InpRSIBull        = 60.0;     // RSI bull level
input double InpRSIBear        = 40.0;     // RSI bear level
input bool   InpDrawStructure  = true;     // Draw HH / HL / LH / LL (H1, H4)
input int    InpDrawCount      = 8;        // Labels per TF

input group "SMC zones"
input double InpMinFVGATR      = 0.25;     // FVG size >= ATR x this
input double InpDispBodyATR    = 0.7;      // Displacement candle body >= ATR x this
input int    InpOBLookback     = 3;        // Order block search candles
input double InpMaxZoneATR     = 2.0;      // Max zone height (ATR)
input int    InpZoneMaxAge     = 96;       // Max zone age (candles of its TF)
input int    InpTouchBars      = 6;        // Zone dead this many candles after the first touch
input int    InpPDBars         = 96;       // Premium / discount range candles
input double InpBigFVGATR      = 0.60;     // BIG FVG >= ATR x this
input double InpEqualATR       = 0.10;     // Equal highs / lows tolerance (ATR)
input double InpFailBufferATR  = 0.20;     // Fail buffer beyond the zone (ATR)
input double InpChaseATR       = 0.50;     // Max price past the zone at entry (ATR)
input bool   InpDrawZones      = true;     // Draw zones

input group "Entry quality"
input bool   InpUseKeyLevels   = true;     // PDH/PDL, PWH/PWL, round numbers
input double InpRoundStep      = 50.0;     // Round number step ($)
input double InpKeyBlockUSD    = 2.0;      // No entry with a key level closer than this ahead ($)
input bool   InpUseKillzone    = true;     // Killzone +1 score
input int    InpLonStart       = 10;       // London killzone start (server hour)
input int    InpLonEnd         = 13;       // London killzone end
input int    InpNYStart        = 15;       // New York killzone start
input int    InpNYEnd          = 18;       // New York killzone end
input bool   InpUseVolume      = true;     // Displacement tick volume +1 score
input double InpVolMult        = 1.2;      // Volume > average x this
input bool   InpUseDXY         = true;     // DXY against gold -1 score
input string InpDXYSymbol      = "";       // DXY symbol (empty = auto: DXY, USDX ...)

input group "Asian range sweep"
input int    InpAsiaStart      = 1;        // Asia range start (server hour)
input int    InpAsiaEnd        = 8;        // Asia range end (server hour)
input int    InpAsiaTradeStart = 9;        // Trade window start
input int    InpAsiaTradeEnd   = 15;       // Trade window end
input double InpAsiaSweepATR   = 0.05;     // Sweep beyond the range by ATR(M15) x this
input int    InpAsiaScore      = 3;        // Base score

input group "H1 / H4 breakout"
input int    InpH1RangeBars    = 24;       // H1 range candles
input int    InpH4RangeBars    = 30;       // H4 range candles
input double InpBufferATR      = 0.10;     // Close beyond the range by ATR x this
input double InpMinBodyPct     = 50.0;     // Strong candle body %
input double InpMaxBreakATR    = 2.5;      // Spike candle > ATR x this: wait retest / continuation
input double InpRetestATR      = 0.30;     // Retest within ATR x this
input double InpMaxChaseATR    = 2.0;      // Max ATR beyond the level
input int    InpArmBars        = 6;        // Armed candles
input bool   InpNeedHTFAgree   = true;     // H1 breakout: H4 not against
input int    InpBOScore        = 3;        // Base score

input group "Daily open zone (PO3)"
input double InpPO3MinDepthATR = 0.10;     // Price must go D1 ATR x this past the open
input double InpPO3MaxDepthATR = 0.60;     // H1 close beyond this cancels the side today
input double InpPO3ChaseATR    = 0.25;     // Entry max D1 ATR x this past the open
input int    InpPO3StartHour   = 9;        // Entry window start
input int    InpPO3EndHour     = 20;       // Entry window end
input bool   InpPO3NeedH4      = true;     // H4 not against
input int    InpPO3Score       = 3;        // Base score

input group "Filters"
input int    InpStartHour      = 0;        // Session start (server hour) - 0/24 = whole market time
input int    InpEndHour        = 24;       // Session end (server hour)
input int    InpFridayLastHour = 24;       // Friday: no new trades from this hour (24 = off)
input bool   InpUseChop        = true;     // Chop filter (no new trades, no hedge DCA)
input ENUM_TIMEFRAMES InpChopTF = PERIOD_H1; // Chop timeframe
input int    InpADXPeriod      = 14;       // ADX period
input double InpADXMin         = 20.0;     // Vote: ADX below this
input double InpATRRatioMin    = 0.75;     // Vote: ATR(14) / ATR(100) below this
input int    InpChopRangeBars  = 12;       // Vote: range of last N candles ...
input double InpChopRangeATR   = 2.5;      // ... below ATR x this
input int    InpChopVotes      = 2;        // Chop when votes >= this (1 = strictest)
input bool   InpUseNews        = true;     // News filter (MT5 calendar, live only)
input int    InpNewsBeforeMin  = 15;       // Minutes before high-impact news
input int    InpNewsAfterMin   = 15;       // Minutes after
input string InpNewsCurrency   = "USD";    // News currency
input double InpMinMarginLevel = 500.0;    // No new trades below this margin level % (0 = off)
input double InpMaxFloatDDPct  = 30.0;     // No new trades when account floating loss > this % of balance (0 = off)
input double InpMaxAcctDirLots = 0.0;      // Max XAUUSD lots per side, all EAs (0 = off)
input string InpBlockMagics    = "";       // No new trades while these magics have trades (e.g. 9010)
input int    InpMaxPerDir      = 2;        // Max unprotected trades per side
input int    InpMaxTradesDay   = 10;       // Max new trades per day (re-entries not counted)
input int    InpMaxCyclesDay   = 2;        // Max new recovery cycles per day, then no new trades

input group "Exits (server-side, always in profit)"
input double InpTP1ATR         = 1.2;      // TP1 at ATR(H1) x this
input double InpTP1Pct         = 40.0;     // TP1 closes % of the trade
input double InpTP2ATR         = 2.5;      // TP2 fallback (no ERL / key level) ATR x this
input double InpTP2Pct         = 30.0;     // TP2 closes % of the trade
input double InpBEAfterATR     = 0.8;      // Breakeven at ATR x this (or after TP1)
input double InpBELockUSD      = 1.0;      // Breakeven lock ($ price move)
input double InpBECapUSD       = 8.0;      // Breakeven also at this $ move, whichever first (0 = off)
input double InpTP1CapUSD      = 12.0;     // TP1 also at this $ move, whichever first (0 = off)
input double InpTP2CapUSD      = 25.0;     // TP2 fallback (no ERL / key level) max $ move (0 = off)
input double InpTrailCapUSD    = 15.0;     // ATR trailing distance max $ (0 = off)
input ENUM_TRAIL_MODE InpTrailMode = TRAIL_BEST; // Trailing mode
input double InpTrailATR       = 1.5;      // ATR trailing distance
input double InpStructBufATR   = 0.10;     // Structure trailing buffer (ATR)
input double InpTrailStepUSD   = 0.50;     // Move SL only by this $ or more
input int    InpTimeStopBars   = 12;       // Time stop: M15 candles (0 = off)
input double InpTimeStopMoveATR= 0.5;      // ... if the trade never moved ATR x this
input double InpTimeStopMinUSD = 100.0;    // ... and profit >= this $

input group "Recovery: hedge"
input double InpHardAdverseATR = 1.5;      // Failed when ATR(H1) x this against
input double InpHedgeRatio1    = 0.5;      // Hedge at the fail
input double InpHedgeRatio     = 0.7;      // Hedge after an H1 close confirms the move against
input double InpHedgeStepATR   = 1.0;      // Hedge DCA every ATR(H1) x this
input double InpHedgeAddRatio  = 0.15;     // Hedge DCA ratio
input double InpHedgeMaxRatio  = 1.0;      // Max hedge ratio
input double InpMaxHedgeLots   = 30.0;     // Max total hedge lots

input group "Recovery: smart re-entry (Fibonacci)"
input bool   InpSmartRecovery  = true;     // Trend back on H1 close + fib re-entry on M5
input double InpTurnMinATR     = 0.5;      // Drop A -> B at least ATR(H1) x this
input double InpReFibLo        = 0.5;      // Re-entry zone: retracement of B -> C from
input double InpReFibHi        = 0.618;    // ... to
input double InpReLotRatio     = 0.5;      // Re-entry lot = failed lots x this
input int    InpMaxReEntries   = 2;        // Max re-entries per cycle
input double InpReTP1Fib       = 0.382;    // Re-entry TP1 = fib of A -> B
input double InpReTP2Fib       = 0.618;    // Re-entry TP2 = fib of A -> B (runner to A)
input bool   InpNetting        = true;     // Banked hedge profit cuts the losing trade
input double InpNetUsePct      = 80.0;     // % of banked profit used for netting

input group "Recovery: hedge bank"
input double InpBankStartUSD   = 1500.0;   // Hedge profit to arm trailing ($)
input double InpBankGiveTrendPct   = 40.0; // Give-back %: trend with the hedge
input double InpBankGiveNeutralPct = 25.0; // Give-back %: mixed
input double InpBankGiveAgainstPct = 12.0; // Give-back %: against
input double InpBankMinGiveUSD = 400.0;    // Min give-back ($)
input bool   InpBankOnFlip     = true;     // Bank when trend turns back (>= half start)
input bool   InpBankAtKeyLevel = true;     // Bank at a key level (>= half start)
input int    InpHedgeCooldownMin = 15;     // Minutes before a new hedge after banking

input group "Recovery: cycle exit (all together, only in profit)"
input double InpCycleStartUSD  = 1000.0;   // Cycle P/L that starts the trailing ($)
input double InpCycleGiveTrendPct   = 40.0;// Give-back %: trend with the net side
input double InpCycleGiveNeutralPct = 30.0;// Give-back %: mixed
input double InpCycleGiveAgainstPct = 15.0;// Give-back %: against
input double InpCycleMinGiveUSD = 300.0;   // Min give-back ($)

input group "Alerts, panel, journal"
input bool   InpAlerts         = true;     // Pop-up alerts
input bool   InpPush           = true;     // Push notifications
input bool   InpShowPanel      = true;     // Panel + drawings
input bool   InpJournalCSV     = true;     // Journal CSV in MQL5/Files

//=== GLOBALS ========================================================
#define PFX "SMC_"
int      g_hA[4];                                       // ATR: M15, H1, H4, D1
int      g_hA100 = INVALID_HANDLE;                      // ATR 100 H1 (volatility sizing)
int      g_hCF = INVALID_HANDLE, g_hCS = INVALID_HANDLE; // chop ATR fast / slow
int      g_hADX = INVALID_HANDLE, g_hRSI = INVALID_HANDLE;
int      g_hDF = INVALID_HANDLE, g_hDS = INVALID_HANDLE; // DXY EMA 20 / 50 H1
string   g_dxy = "";
datetime g_lastM5 = 0, g_lastM15 = 0, g_lastH1 = 0, g_lastH4 = 0, g_lastChop = 0;
datetime g_lastGVClean = 0, g_lastBank = 0, g_lastRecSave = 0;
string   g_zStatus = "-";

struct SStruct
  {
   int      trend;
   string   hiLbl, loLbl;
   double   swH, swL;
   datetime calcBar;
  };
SStruct g_st[4];                                        // 0 M15, 1 H1, 2 H4, 3 D1

struct SZone
  {
   int      dir;
   double   top, bot, fvgTop, fvgBot, erl;
   datetime t;
   int      tf;                                         // seconds of the zone TF
   int      score;
   string   tags;
   bool     fresh;
  };
SZone g_z15[];
SZone g_z60[];

struct SSig
  {
   bool     on;
   int      dir;
   string   mod, trig, tags, note;
   int      score;
   double   top, bot, erl, failLvl, failAtr, fixedLots, tp1P, tp2P;
   ENUM_TIMEFRAMES failTf;
   datetime zt;
   int      ztf;
   datetime until;
  };
SSig g_sig;

// chop
bool     g_chop = false;
int      g_chopVotes = 0;
string   g_chopWhy = "";
double   g_adx = 0.0, g_atrRatio = 0.0, g_rangeATR = 0.0;
// news
datetime g_newsT[];
string   g_newsN[];
datetime g_newsLoad = 0;
// key levels
double   g_pdh = 0.0, g_pdl = 0.0, g_pwh = 0.0, g_pwl = 0.0;
// Asia
double   g_asHi = 0.0, g_asLo = 0.0;
datetime g_asDay = 0;
int      g_asCnt[2];
string   g_asStatus = "-";
// day counters, streak
datetime g_day = 0;
int      g_tradesToday = 0, g_cyclesToday = 0, g_streak = 0;
datetime g_pauseUntil = 0;
// other EA magics that block new trades
long     g_block[];
// breakout
struct SArm
  {
   bool   on;
   int    dir;
   double level, atr;
   int    left;
   bool   ready;
   string how;
   string note;
  };
SArm   g_arm[4];                                        // tf*2 + (dir>0 ? 0 : 1), tf 0 = H1, 1 = H4
double g_h1Hi = 0, g_h1Lo = 0, g_h4Hi = 0, g_h4Lo = 0;
// PO3
datetime g_po3Day = 0;
int      g_po3Cnt[2];
bool     g_po3Dead[2];
int      g_po3Bias = 0, g_po3Sig = 0;
double   g_po3Open = 0.0, g_po3Atr = 0.0, g_po3Lvl = 0.0;
string   g_po3Status = "-";
// recovery
struct SState
  {
   double sBuy, sSell, sPL; int sCount;                // all trades
   double fBuy, fSell, fBuyPx, fSellPx; int fCount;    // failed trades (px = sum open x lots)
   double hBuy, hSell, hPL; int hCount;                // hedges
   double hLastPrice; long hLastMsc;
   bool   anyLoss;
  };
SState   S;
int      g_recDir = 0, g_reCount = 0;
double   g_recA = 0.0, g_recB = 0.0, g_recC = 0.0;
bool     g_turn = false, g_stage2 = false;
double   g_hedgePeak = 0.0, g_hedgeLock = 0.0;
bool     g_cycOn = false;
double   g_cycPeak = 0.0, g_cycLock = 0.0, g_cycPL = 0.0, g_realized = 0.0;
datetime g_cycleStart = 0, g_lastHist = 0;

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpMagic == InpHedgeMagic)                                   { Print("Magics must differ"); return INIT_PARAMETERS_INCORRECT; }
   if(InpRiskPct <= 0.0 || InpMinLot <= 0.0 || InpMaxLot < InpMinLot) { Print("Invalid lot settings"); return INIT_PARAMETERS_INCORRECT; }
   if(InpHedgeRatio1 <= 0.0 || InpHedgeRatio < InpHedgeRatio1 || InpHedgeMaxRatio < InpHedgeRatio)
     { Print("Invalid hedge ratios"); return INIT_PARAMETERS_INCORRECT; }
   if(InpTP1Pct < 0.0 || InpTP2Pct < 0.0 || InpTP1Pct + InpTP2Pct >= 100.0) { Print("TP1% + TP2% must be < 100"); return INIT_PARAMETERS_INCORRECT; }
   if(InpPivotBars < 1 || InpStructBars < 4 * InpPivotBars + 10 || InpArmBars < 1 || InpChopVotes < 1 || InpChopVotes > 3)
     { Print("Invalid structure / arm / chop settings"); return INIT_PARAMETERS_INCORRECT; }
   if(InpLimitShare <= 0.0 || InpLimitShare >= 1.0) { Print("Limit share must be 0-1"); return INIT_PARAMETERS_INCORRECT; }
   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     { Print("Needs a HEDGING account"); return INIT_FAILED; }

   trade.SetDeviationInPoints(InpDeviationPts);
   trade.SetTypeFillingBySymbol(_Symbol);

   g_hA[0] = iATR(_Symbol, PERIOD_M15, InpATRPeriod);
   g_hA[1] = iATR(_Symbol, PERIOD_H1,  InpATRPeriod);
   g_hA[2] = iATR(_Symbol, PERIOD_H4,  InpATRPeriod);
   g_hA[3] = iATR(_Symbol, PERIOD_D1,  InpATRPeriod);
   g_hA100 = iATR(_Symbol, PERIOD_H1, 100);
   g_hCF   = iATR(_Symbol, InpChopTF, InpATRPeriod);
   g_hCS   = iATR(_Symbol, InpChopTF, 100);
   g_hADX  = iADX(_Symbol, InpChopTF, InpADXPeriod);
   g_hRSI  = iRSI(_Symbol, PERIOD_D1, InpRSIPeriod, PRICE_CLOSE);
   for(int i = 0; i < 4; i++) if(g_hA[i] == INVALID_HANDLE) { Print("ATR handle failed"); return INIT_FAILED; }
   if(g_hA100 == INVALID_HANDLE || g_hCF == INVALID_HANDLE || g_hCS == INVALID_HANDLE || g_hADX == INVALID_HANDLE || g_hRSI == INVALID_HANDLE)
     { Print("Indicator handle failed"); return INIT_FAILED; }

   //--- DXY (optional)
   if(InpUseDXY)
     {
      string cand[8] = {"DXY", "USDX", "DX", "USDIDX", "DXY.cash", "USDX.cash", "DXYm", "DXY.f"};
      if(InpDXYSymbol != "") { if(SymbolSelect(InpDXYSymbol, true)) g_dxy = InpDXYSymbol; }
      else
         for(int i = 0; i < 8 && g_dxy == ""; i++)
            if(SymbolSelect(cand[i], true)) g_dxy = cand[i];
      if(g_dxy != "")
        {
         g_hDF = iMA(g_dxy, PERIOD_H1, 20, 0, MODE_EMA, PRICE_CLOSE);
         g_hDS = iMA(g_dxy, PERIOD_H1, 50, 0, MODE_EMA, PRICE_CLOSE);
         Print("DXY filter uses ", g_dxy);
        }
      else Print("DXY symbol not found - DXY filter off");
     }

   //--- magics that block new trades
   string parts[];
   int k = StringSplit(InpBlockMagics, ',', parts);
   ArrayResize(g_block, 0);
   for(int i = 0; i < k; i++)
     {
      StringTrimLeft(parts[i]); StringTrimRight(parts[i]);
      if(parts[i] == "") continue;
      int n = ArraySize(g_block);
      ArrayResize(g_block, n + 1);
      g_block[n] = StringToInteger(parts[i]);
     }

   for(int i = 0; i < 4; i++)
     {
      g_st[i].trend = 0; g_st[i].calcBar = 0; g_st[i].hiLbl = "-"; g_st[i].loLbl = "-"; g_st[i].swH = 0; g_st[i].swL = 0;
      g_arm[i].on = false; g_arm[i].ready = false; g_arm[i].how = ""; g_arm[i].note = ""; g_arm[i].left = 0;
     }
   g_sig.on = false;
   g_po3Cnt[0] = 0; g_po3Cnt[1] = 0; g_po3Dead[0] = false; g_po3Dead[1] = false;
   g_asCnt[0] = 0; g_asCnt[1] = 0;

   //--- persisted state (live only)
   if(!MQLInfoInteger(MQL_TESTER))
     {
      if(GlobalVariableCheck(GVCyc())) g_cycleStart = (datetime)(long)GlobalVariableGet(GVCyc());
      g_streak     = (int)GVNamed("ST", 0.0);
      g_pauseUntil = (datetime)(long)GVNamed("PU", 0.0);
      LoadDay();
      LoadRec();
     }
   return INIT_SUCCEEDED;
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   for(int i = 0; i < 4; i++) if(g_hA[i] != INVALID_HANDLE) IndicatorRelease(g_hA[i]);
   int hs[7];
   hs[0] = g_hA100; hs[1] = g_hCF; hs[2] = g_hCS; hs[3] = g_hADX; hs[4] = g_hRSI; hs[5] = g_hDF; hs[6] = g_hDS;
   for(int i = 0; i < 7; i++) if(hs[i] != INVALID_HANDLE) IndicatorRelease(hs[i]);
   if(!MQLInfoInteger(MQL_TESTER)) SaveRec();
   ObjectsDeleteAll(0, PFX);
   Comment("");
  }

//+------------------------------------------------------------------+
void OnTick()
  {
   DayRoll();
   Collect();

   //--- structure (once per new candle of each TF)
   CalcStructure(PERIOD_M15);
   CalcStructure(PERIOD_H1);
   CalcStructure(PERIOD_H4);
   CalcStructure(PERIOD_D1);

   datetime tc = iTime(_Symbol, InpChopTF, 0);
   if(tc != 0 && tc != g_lastChop) { g_lastChop = tc; UpdateChop(); }

   //--- new closed candles
   datetime t1 = iTime(_Symbol, PERIOD_H1, 0);
   bool newH1 = (t1 != 0 && t1 != g_lastH1);
   if(newH1)
     {
      g_lastH1 = t1;
      UpdateKeyLevels();
      CheckFailures(PERIOD_H1);
      SmartRecoveryH1();
      if(InpUseBreakout) TryBreakout(PERIOD_H1, InpH1RangeBars);
      if(InpUsePO3) TryPO3();
      if(InpUseZonesH1) ScanZones(PERIOD_H1, g_z60);
     }
   datetime t4 = iTime(_Symbol, PERIOD_H4, 0);
   if(t4 != 0 && t4 != g_lastH4)
     {
      g_lastH4 = t4;
      CheckFailures(PERIOD_H4);
      if(InpUseBreakout) TryBreakout(PERIOD_H4, InpH4RangeBars);
     }
   datetime t15 = iTime(_Symbol, PERIOD_M15, 0);
   bool newM15 = (t15 != 0 && t15 != g_lastM15);
   if(newM15)
     {
      g_lastM15 = t15;
      CheckFailures(PERIOD_M15);
      if(InpUseZonesM15) ScanZones(PERIOD_M15, g_z15);
     }
   if(newM15 || newH1) PlaceLimits();

   datetime t5 = iTime(_Symbol, PERIOD_M5, 0);
   if(t5 != 0 && t5 != g_lastM5)
     {
      g_lastM5 = t5;
      MqlRates m5[];
      ArraySetAsSeries(m5, true);
      int need = (int)MathMax(InpChochBars + 1, 3);
      int got  = CopyRates(_Symbol, PERIOD_M5, 1, need, m5);
      if(got == need)
        {
         SmartReEntry(m5, got);                          // recovery first
         CheckZoneTriggers(m5, got);
         CheckAsia(m5, got);
        }
     }

   //--- entries
   ProcessSig();
   ProcessArms();
   ProcessPO3();
   ManageLimits();

   //--- trade management
   ManageTrades();

   //--- recovery
   Collect();
   SmartRecoveryTick();
   if(CycleExit()) { Panel(); return; }
   if(HedgeBank()) { Panel(); return; }
   ManageHedge();

   if(TimeCurrent() - g_lastGVClean >= 60) { CleanGV(); g_lastGVClean = TimeCurrent(); }
   Panel();
  }

//+------------------------------------------------------------------+
//| Journal: a trade of this EA closed completely                     |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &request, const MqlTradeResult &result)
  {
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   if(!HistoryDealSelect(trans.deal)) return;
   if(HistoryDealGetString(trans.deal, DEAL_SYMBOL) != _Symbol) return;
   if(HistoryDealGetInteger(trans.deal, DEAL_MAGIC) != InpMagic) return;
   long e = HistoryDealGetInteger(trans.deal, DEAL_ENTRY);
   if(e != DEAL_ENTRY_OUT && e != DEAL_ENTRY_OUT_BY) return;
   long pos = HistoryDealGetInteger(trans.deal, DEAL_POSITION_ID);
   if(PositionSelectByTicket((ulong)pos)) return;          // partial close, still open
   JournalClose(pos);
  }

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
double Buf(const int h, const int shift = 1)
  {
   if(h == INVALID_HANDLE) return 0.0;
   double b[];
   if(CopyBuffer(h, 0, shift, 1, b) != 1) return 0.0;
   return b[0];
  }

int TfIdx(const ENUM_TIMEFRAMES tf)
  {
   if(tf == PERIOD_M15) return 0;
   if(tf == PERIOD_H4)  return 2;
   if(tf == PERIOD_D1)  return 3;
   return 1;
  }
string TfStr(const ENUM_TIMEFRAMES tf)
  {
   if(tf == PERIOD_M5)  return "M5";
   if(tf == PERIOD_M15) return "M15";
   if(tf == PERIOD_H4)  return "H4";
   if(tf == PERIOD_D1)  return "D1";
   return "H1";
  }
ENUM_TIMEFRAMES TfFromSec(const int s)
  {
   if(s == PeriodSeconds(PERIOD_M5))  return PERIOD_M5;
   if(s == PeriodSeconds(PERIOD_M15)) return PERIOD_M15;
   if(s == PeriodSeconds(PERIOD_H4))  return PERIOD_H4;
   if(s == PeriodSeconds(PERIOD_D1))  return PERIOD_D1;
   return PERIOD_H1;
  }
string DirStr(const int dir)   { return dir > 0 ? "BUY" : "SELL"; }
string TrendStr(const int t)   { return t > 0 ? "UP" : (t < 0 ? "DOWN" : "MIXED"); }
double ATRof(const ENUM_TIMEFRAMES tf) { return Buf(g_hA[TfIdx(tf)]); }

//--- terminal global variables
string GVKey(const string k, const ulong t) { return StringFormat("SMC%I64d_%s_%I64u", InpMagic, k, t); }
string GVCyc()                              { return StringFormat("SMC%I64d_CYC_%s", InpMagic, _Symbol); }
string GVName(const string k)               { return StringFormat("SMC%I64d_%s_%s", InpMagic, k, _Symbol); }
double GVGet(const string k, const ulong t, const double def)
  {
   string n = GVKey(k, t);
   return GlobalVariableCheck(n) ? GlobalVariableGet(n) : def;
  }
void   GVSet(const string k, const ulong t, const double v) { GlobalVariableSet(GVKey(k, t), v); }
double GVNamed(const string k, const double def)
  {
   string n = GVName(k);
   return GlobalVariableCheck(n) ? GlobalVariableGet(n) : def;
  }
void   GVNamedSet(const string k, const double v) { if(!MQLInfoInteger(MQL_TESTER)) GlobalVariableSet(GVName(k), v); }

// zone keys: Z = entries taken, ZX = a trade from it failed, ZL = limit placed
string ZKey(const string tag, const datetime t, const int tfs, const int dir)
  {
   return StringFormat("SMC%I64d_%s_%I64d_%d_%s", InpMagic, tag, (long)t, tfs / 60, dir > 0 ? "B" : "S");
  }
int ZCount(const datetime t, const int tfs, const int dir)
  {
   string k = ZKey("Z", t, tfs, dir);
   return GlobalVariableCheck(k) ? (int)GlobalVariableGet(k) : 0;
  }

void CleanGV()
  {
   string pre = StringFormat("SMC%I64d_", InpMagic);
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
     {
      string n = GlobalVariableName(i);
      if(StringFind(n, pre) != 0) continue;
      string rest = StringSubstr(n, StringLen(pre));
      if(StringFind(rest, "Z_") == 0 || StringFind(rest, "ZX_") == 0 || StringFind(rest, "ZL_") == 0)
        {
         int a = StringFind(rest, "_");
         int b = StringFind(rest, "_", a + 1);
         if(a < 0 || b < 0) continue;
         long zt = StringToInteger(StringSubstr(rest, a + 1, b - a - 1));
         if(zt > 0 && TimeCurrent() - (datetime)zt > 3 * 86400) GlobalVariableDel(n);
         continue;
        }
      int p = StringFind(rest, "_");
      if(p < 0) continue;
      ulong t = (ulong)StringToInteger(StringSubstr(rest, p + 1));
      if(t > 0 && !PositionSelectByTicket(t) && !OrderSelect(t)) GlobalVariableDel(n);
     }
  }

double NormVol(const double v)
  {
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(step <= 0.0) step = 0.01;
   double r = MathFloor(v / step + 1e-9) * step;
   int d = (int)MathMax(0.0, MathCeil(-MathLog10(step)));
   return NormalizeDouble(r, d);
  }

double NormPrice(const double p)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(ts <= 0.0) ts = _Point;
   return NormalizeDouble(MathRound(p / ts) * ts, _Digits);
  }

void Notify(const string msg)
  {
   string full = "[SMC " + _Symbol + "] " + msg;
   Print(full);
   if(MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_OPTIMIZATION)) return;
   if(InpAlerts) Alert(full);
   if(InpPush) SendNotification(full);
  }

bool SpreadOK()
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return false;
   return (tk.ask - tk.bid) <= InpMaxSpreadUSD;
  }

bool InKillzone()
  {
   MqlDateTime tm;
   TimeToStruct(TimeCurrent(), tm);
   return (tm.hour >= InpLonStart && tm.hour < InpLonEnd) || (tm.hour >= InpNYStart && tm.hour < InpNYEnd);
  }

// position helpers
int  PosDir(void) { return (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1; }
bool IsOwn(const ulong t)
  {
   return t != 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic;
  }

int ModCode(const string m)
  {
   if(m == "Z15") return 1;
   if(m == "Z60") return 2;
   if(m == "AS")  return 3;
   if(m == "BO1") return 4;
   if(m == "BO4") return 5;
   if(m == "PO3") return 6;
   if(m == "RE")  return 7;
   return 0;
  }

bool HasOpenMod(const int code, const int dir)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(!IsOwn(t)) continue;
      if(PosDir() == dir && (int)GVGet("MD", t, 0.0) == code) return true;
     }
   return false;
  }

bool ZoneHasOpen(const datetime zt, const int ztf, const int dir)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(!IsOwn(t)) continue;
      if((datetime)(long)GVGet("QT", t, 0.0) == zt && (int)GVGet("QF", t, 0.0) == ztf && (int)GVGet("QD", t, 0.0) == dir) return true;
     }
   return false;
  }

// un = trades of this side without a protecting SL, all = all trades of this side
void CountOwn(const int dir, int &un, int &all)
  {
   un = 0; all = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(!IsOwn(t) || PosDir() != dir) continue;
      all++;
      double sl = PositionGetDouble(POSITION_SL), op = PositionGetDouble(POSITION_PRICE_OPEN);
      if(sl == 0.0 || (sl - op) * dir < 0.0) un++;
     }
  }

int CountFailed()
  {
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(IsOwn(t) && GVGet("FAIL", t, 0.0) > 0.0) c++;
     }
   return c;
  }

//--- day counters (trades today, recovery cycles today)
void SaveDay()
  {
   GVNamedSet("DAY", (double)(long)g_day);
   GVNamedSet("DTR", g_tradesToday);
   GVNamedSet("DCY", g_cyclesToday);
  }
void LoadDay()
  {
   datetime d = iTime(_Symbol, PERIOD_D1, 0);
   if(d != 0 && (datetime)(long)GVNamed("DAY", 0.0) == d)
     {
      g_day = d;
      g_tradesToday = (int)GVNamed("DTR", 0.0);
      g_cyclesToday = (int)GVNamed("DCY", 0.0);
     }
  }
void DayRoll()
  {
   datetime d = iTime(_Symbol, PERIOD_D1, 0);
   if(d == 0 || d == g_day) return;
   if(g_day != 0) JournalReport();
   g_day = d; g_tradesToday = 0; g_cyclesToday = 0;
   SaveDay();
  }

//--- recovery state (survives a restart)
void SaveRec()
  {
   GVNamedSet("RDIR", g_recDir); GVNamedSet("RA", g_recA); GVNamedSet("RB", g_recB); GVNamedSet("RC", g_recC);
   GVNamedSet("RTURN", g_turn ? 1.0 : 0.0); GVNamedSet("RST2", g_stage2 ? 1.0 : 0.0); GVNamedSet("RRE", g_reCount);
  }
void LoadRec()
  {
   g_recDir  = (int)GVNamed("RDIR", 0.0);
   g_recA    = GVNamed("RA", 0.0);
   g_recB    = GVNamed("RB", 0.0);
   g_recC    = GVNamed("RC", 0.0);
   g_turn    = GVNamed("RTURN", 0.0) > 0.0;
   g_stage2  = GVNamed("RST2", 0.0) > 0.0;
   g_reCount = (int)GVNamed("RRE", 0.0);
  }

//+------------------------------------------------------------------+
//| Market structure: fractal swings, HH/LH/HL/LL, BOS on close       |
//+------------------------------------------------------------------+
void CalcStructure(const ENUM_TIMEFRAMES tf)
  {
   int k = TfIdx(tf);
   datetime bt = iTime(_Symbol, tf, 0);
   if(bt == 0 || bt == g_st[k].calcBar) return;

   MqlRates r[];
   ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, tf, 1, InpStructBars, r);
   int N = InpPivotBars;
   if(n < 4 * N + 10) return;
   bool firstCalc = (g_st[k].calcBar == 0);
   g_st[k].calcBar = bt;

   double swH = 0.0, swL = 0.0, prH = 0.0, prL = 0.0;
   string hiL = "", loL = "";
   int state = 0;
   datetime pT[]; double pP[]; string pL[]; bool pHi[];
   int pc = 0;

   for(int i = N; i < n; i++)
     {
      int j = i - N;
      if(j >= N)
        {
         bool ph = true, pl = true;
         for(int m = 1; m <= N; m++)
           {
            if(!(r[j].high > r[j - m].high && r[j].high >= r[j + m].high)) ph = false;
            if(!(r[j].low  < r[j - m].low  && r[j].low  <= r[j + m].low))  pl = false;
           }
         if(ph)
           {
            prH = swH; swH = r[j].high;
            hiL = (prH > 0.0) ? (swH > prH ? "HH" : "LH") : "H";
            ArrayResize(pT, pc + 1); ArrayResize(pP, pc + 1); ArrayResize(pL, pc + 1); ArrayResize(pHi, pc + 1);
            pT[pc] = r[j].time; pP[pc] = swH; pL[pc] = hiL; pHi[pc] = true; pc++;
           }
         if(pl)
           {
            prL = swL; swL = r[j].low;
            loL = (prL > 0.0) ? (swL > prL ? "HL" : "LL") : "L";
            ArrayResize(pT, pc + 1); ArrayResize(pP, pc + 1); ArrayResize(pL, pc + 1); ArrayResize(pHi, pc + 1);
            pT[pc] = r[j].time; pP[pc] = swL; pL[pc] = loL; pHi[pc] = false; pc++;
           }
        }
      if(swH > 0.0 && r[i].close > swH)      state = 1;
      else if(swL > 0.0 && r[i].close < swL) state = -1;
     }

   bool bull = (hiL == "HH" && loL == "HL");
   bool bear = (hiL == "LH" && loL == "LL");
   int t = state;
   if(t == 0)              t = bull ? 1 : (bear ? -1 : 0);
   else if(t > 0 && bear)  t = 0;
   else if(t < 0 && bull)  t = 0;

   if(t != g_st[k].trend && !firstCalc && tf != PERIOD_M15)
      Print(TfStr(tf), " structure: ", TrendStr(g_st[k].trend), " -> ", TrendStr(t), " (", hiL, " / ", loL, ")");
   g_st[k].trend = t; g_st[k].hiLbl = hiL; g_st[k].loLbl = loL; g_st[k].swH = swH; g_st[k].swL = swL;

   if(!InpDrawStructure || !InpShowPanel || MQLInfoInteger(MQL_OPTIMIZATION)) return;
   if(tf != PERIOD_H1 && tf != PERIOD_H4) return;
   string pre = PFX + "ST" + TfStr(tf) + "_";
   ObjectsDeleteAll(0, pre);
   for(int q = (int)MathMax(0, pc - InpDrawCount); q < pc; q++)
     {
      string nm = pre + IntegerToString(q);
      if(!ObjectCreate(0, nm, OBJ_TEXT, 0, pT[q], pP[q])) continue;
      bool up = (pL[q] == "HH" || pL[q] == "HL");
      bool dn = (pL[q] == "LH" || pL[q] == "LL");
      ObjectSetString(0, nm, OBJPROP_TEXT, (tf == PERIOD_H1) ? pL[q] : pL[q] + " (H4)");
      ObjectSetString(0, nm, OBJPROP_FONT, (tf == PERIOD_H1) ? "Arial" : "Arial Bold");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, (tf == PERIOD_H4) ? 10 : 8);
      ObjectSetInteger(0, nm, OBJPROP_COLOR, up ? clrLimeGreen : (dn ? clrTomato : clrSilver));
      ObjectSetInteger(0, nm, OBJPROP_ANCHOR, pHi[q] ? ANCHOR_LOWER : ANCHOR_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
     }
  }

// +1 H1 and H4 both with dir, -1 both against, 0 mixed
int TrendScore(const int dir)
  {
   if(dir == 0) return 0;
   int a = g_st[1].trend, b = g_st[2].trend;
   if(a == dir && b == dir) return 1;
   if(a == -dir && b == -dir) return -1;
   return 0;
  }

//+------------------------------------------------------------------+
//| Bias: H4 structure, D1 not against, Daily RSI regime             |
//+------------------------------------------------------------------+
string g_biasWhy = "";
int Bias()
  {
   int t = g_st[2].trend;
   bool fb = false;
   if(t == 0 && InpH1FallbackBias) { t = g_st[1].trend; fb = true; }
   if(t == 0) { g_biasWhy = "H4 (and H1) structure mixed"; return 0; }
   if(g_st[3].trend == -t && (fb || InpD1AgainstMode == D1_BLOCK))
     { g_biasWhy = fb ? "H4 mixed and D1 against H1" : "D1 structure against H4"; return 0; }
   if(InpRSIMode != RSI_OFF)
     {
      double r = Buf(g_hRSI);
      if(r > 0.0)
        {
         if(InpRSIMode == RSI_NOT_AGAINST)
           {
            if(t > 0 && r <= InpRSIBear) { g_biasWhy = StringFormat("Daily RSI %.0f <= %.0f", r, InpRSIBear); return 0; }
            if(t < 0 && r >= InpRSIBull) { g_biasWhy = StringFormat("Daily RSI %.0f >= %.0f", r, InpRSIBull); return 0; }
           }
         else
           {
            if(t > 0 && r < InpRSIBull)  { g_biasWhy = StringFormat("Daily RSI %.0f < %.0f", r, InpRSIBull); return 0; }
            if(t < 0 && r > InpRSIBear)  { g_biasWhy = StringFormat("Daily RSI %.0f > %.0f", r, InpRSIBear); return 0; }
           }
        }
     }
   g_biasWhy = "";
   return t;
  }

//+------------------------------------------------------------------+
//| Chop filter: ADX low, ATR contraction, range compression votes    |
//+------------------------------------------------------------------+
void UpdateChop()
  {
   g_adx = Buf(g_hADX);
   double af = Buf(g_hCF), as = Buf(g_hCS);
   g_atrRatio = (as > 0.0) ? af / as : 1.0;
   MqlRates r[];
   ArraySetAsSeries(r, true);
   g_rangeATR = 99.0;
   if(af > 0.0 && CopyRates(_Symbol, InpChopTF, 1, InpChopRangeBars, r) == InpChopRangeBars)
     {
      double hi = r[0].high, lo = r[0].low;
      for(int i = 1; i < InpChopRangeBars; i++) { hi = MathMax(hi, r[i].high); lo = MathMin(lo, r[i].low); }
      g_rangeATR = (hi - lo) / af;
     }
   int v = 0;
   string why = "";
   if(g_adx > 0.0 && g_adx < InpADXMin)  { v++; why += StringFormat("ADX %.0f ", g_adx); }
   if(g_atrRatio < InpATRRatioMin)        { v++; why += StringFormat("ATR ratio %.2f ", g_atrRatio); }
   if(g_rangeATR < InpChopRangeATR)       { v++; why += StringFormat("range %.1f ATR ", g_rangeATR); }
   bool was = g_chop;
   g_chopVotes = v;
   g_chop = (v >= InpChopVotes);
   g_chopWhy = why;
   if(g_chop != was)
      Print(g_chop ? "CHOP ON (" + why + ") - no new trades, no hedge DCA" : "Chop OFF - market trending again");
  }

//+------------------------------------------------------------------+
//| News filter (MT5 economic calendar, live only)                    |
//+------------------------------------------------------------------+
void LoadNews()
  {
   if(g_newsLoad != 0 && TimeCurrent() - g_newsLoad < 600) return;
   g_newsLoad = TimeCurrent();
   ArrayResize(g_newsT, 0);
   ArrayResize(g_newsN, 0);
   datetime now = TimeTradeServer();
   MqlCalendarValue v[];
   int n = CalendarValueHistory(v, now - 3 * 3600, now + 12 * 3600, NULL, InpNewsCurrency);
   for(int i = 0; i < n; i++)
     {
      MqlCalendarEvent ev;
      if(!CalendarEventById(v[i].event_id, ev)) continue;
      if(ev.importance != CALENDAR_IMPORTANCE_HIGH) continue;
      int c = ArraySize(g_newsT);
      ArrayResize(g_newsT, c + 1);
      ArrayResize(g_newsN, c + 1);
      g_newsT[c] = v[i].time;
      g_newsN[c] = ev.name;
     }
  }

bool NewsNow(string &name)
  {
   if(!InpUseNews || MQLInfoInteger(MQL_TESTER)) return false;
   LoadNews();
   datetime now = TimeTradeServer();
   for(int i = 0; i < ArraySize(g_newsT); i++)
      if(now >= g_newsT[i] - InpNewsBeforeMin * 60 && now <= g_newsT[i] + InpNewsAfterMin * 60)
        { name = g_newsN[i] + " " + TimeToString(g_newsT[i], TIME_MINUTES); return true; }
   return false;
  }

//+------------------------------------------------------------------+
//| Key levels: PDH/PDL, PWH/PWL, round numbers                       |
//+------------------------------------------------------------------+
void UpdateKeyLevels()
  {
   g_pdh = iHigh(_Symbol, PERIOD_D1, 1); g_pdl = iLow(_Symbol, PERIOD_D1, 1);
   g_pwh = iHigh(_Symbol, PERIOD_W1, 1); g_pwl = iLow(_Symbol, PERIOD_W1, 1);
  }

// $ distance to the next key level in the trade direction
double KeyAheadDist(const int dir, const double px)
  {
   double best = 1e9;
   double lv[4];
   lv[0] = g_pdh; lv[1] = g_pdl; lv[2] = g_pwh; lv[3] = g_pwl;
   for(int i = 0; i < 4; i++)
     {
      if(lv[i] <= 0.0) continue;
      double d = (lv[i] - px) * dir;
      if(d > 0.0 && d < best) best = d;
     }
   if(InpRoundStep > 0.0)
     {
      double rn = (dir > 0) ? MathCeil((px + 0.01) / InpRoundStep) * InpRoundStep
                            : MathFloor((px - 0.01) / InpRoundStep) * InpRoundStep;
      double d = (rn - px) * dir;
      if(d > 0.0 && d < best) best = d;
     }
   return best;
  }

// the impulse origin took a key level (BUY: a low level just above the swept extreme)
bool SweptKey(const int dir, const double extreme, const double atr)
  {
   double lv[3];
   lv[0] = (dir > 0) ? g_pdl : g_pdh;
   lv[1] = (dir > 0) ? g_pwl : g_pwh;
   lv[2] = 0.0;
   if(InpRoundStep > 0.0)
      lv[2] = (dir > 0) ? MathCeil(extreme / InpRoundStep) * InpRoundStep : MathFloor(extreme / InpRoundStep) * InpRoundStep;
   for(int i = 0; i < 3; i++)
     {
      if(lv[i] <= 0.0) continue;
      double d = (lv[i] - extreme) * dir;                    // level beyond the extreme, inside the wick
      if(d > 0.0 && d <= 0.5 * atr) return true;
     }
   return false;
  }

//--- DXY: gold usually moves against the dollar index
int DxyTrend()
  {
   if(g_hDF == INVALID_HANDLE || g_hDS == INVALID_HANDLE) return 0;
   double f = Buf(g_hDF), s = Buf(g_hDS);
   if(f <= 0.0 || s <= 0.0) return 0;
   return (f > s) ? 1 : (f < s ? -1 : 0);
  }

// killzone +1, DXY against -1
int DynScore(const int dir)
  {
   int s = 0;
   if(InpUseKillzone && InKillzone()) s++;
   if(InpUseDXY && DxyTrend() == dir) s--;
   if(g_st[3].trend == -dir) s--;                           // D1 against
   if(g_st[2].trend != dir)  s--;                           // H4 not with the trade (H1 fallback / breakout)
   return s;
  }
string DynTags(const int dir)
  {
   string s = "";
   if(InpUseKillzone && InKillzone()) s += "KZ ";
   if(InpUseDXY && DxyTrend() == dir) s += "DXY- ";
   if(g_st[3].trend == -dir) s += "D1- ";
   if(g_st[2].trend != dir)  s += "H4- ";
   return s;
  }

//+------------------------------------------------------------------+
//| Lot: risk to the fail point x score x volatility x streak         |
//+------------------------------------------------------------------+
double ValuePerPrice()
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE), ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tv <= 0.0 || ts <= 0.0) return 100.0;
   return tv / ts;                                          // $ per 1.0 price move per lot
  }

double LotFor(const double entry, const double failPx, const int score, string &why)
  {
   double atrH1 = ATRof(PERIOD_H1);
   double dist  = MathMax(MathAbs(entry - failPx), InpMinRiskATR * atrH1);
   double lots  = InpLot;
   if(InpUseRiskLot && dist > 0.0)
      lots = AccountInfoDouble(ACCOUNT_EQUITY) * InpRiskPct / 100.0 / (dist * ValuePerPrice());
   double m = 1.0;
   if(score >= InpScoreAPlus) why += "A+ ";
   else { m *= InpBRiskMult; why += "B "; }
   if(InpUseVolSizing)
     {
      double a100 = Buf(g_hA100);
      if(a100 > 0.0 && atrH1 / a100 > InpVolHighRatio)
        {
         double f = MathMax(0.5, a100 / atrH1);
         m *= f;
         why += StringFormat("highVol x%.2f ", f);
        }
     }
   if(InpStreakMode == STREAK_HALF_LOT && g_streak >= InpStreakFails) { m *= 0.5; why += "streak x0.5 "; }
   lots *= m;
   lots = MathMax(InpMinLot, MathMin(InpMaxLot, lots));
   return NormVol(lots);
  }

//+------------------------------------------------------------------+
//| Gate: every reason that blocks a NEW trade ("" = allowed)        |
//| re = recovery re-entry (skips session / day / side limits)        |
//+------------------------------------------------------------------+
string Gate(const int dir, const bool re)
  {
   MqlDateTime tm;
   TimeToStruct(TimeCurrent(), tm);
   if(!re)
     {
      if(tm.hour < InpStartHour || tm.hour >= InpEndHour) return "outside session";
      if(tm.day_of_week == 5 && tm.hour >= InpFridayLastHour) return "Friday cutoff";
      if(InpMaxCyclesDay > 0 && g_cyclesToday >= InpMaxCyclesDay)
         return StringFormat("%d recovery cycles today - no new trades", g_cyclesToday);
      if(InpMaxTradesDay > 0 && g_tradesToday >= InpMaxTradesDay) return "max trades today";
      if(InpStreakMode == STREAK_PAUSE && TimeCurrent() < g_pauseUntil) return "losing streak pause";
      if((dir > 0 ? S.fBuy : S.fSell) > 0.0) return "this side is in recovery";
      int un = 0, all = 0;
      CountOwn(dir, un, all);
      if(un >= InpMaxPerDir) return "max open trades this side";
      if(all >= InpMaxPerDir + (InpUsePyramid ? InpMaxPyramid : 0)) return "max trades + pyramids this side";
      if(InpUseKeyLevels)
        {
         MqlTick tk;
         if(SymbolInfoTick(_Symbol, tk))
           {
            double ka = KeyAheadDist(dir, dir > 0 ? tk.ask : tk.bid);
            if(ka < InpKeyBlockUSD) return StringFormat("key level only %.2f$ ahead", ka);
           }
        }
     }
   if(InpUseChop && g_chop) return "CHOP: " + g_chopWhy;
   string nn = "";
   if(NewsNow(nn)) return "NEWS: " + nn;
   if(InpMinMarginLevel > 0.0 && AccountInfoDouble(ACCOUNT_MARGIN) > 0.0 &&
      AccountInfoDouble(ACCOUNT_MARGIN_LEVEL) < InpMinMarginLevel) return "margin level low";
   double balDD = AccountInfoDouble(ACCOUNT_BALANCE);
   if(InpMaxFloatDDPct > 0.0 && balDD > 0.0)
     {
      double ddPct = (balDD - AccountInfoDouble(ACCOUNT_EQUITY)) / balDD * 100.0;
      if(ddPct > InpMaxFloatDDPct) return StringFormat("account floating DD %.1f%% > %.1f%%", ddPct, InpMaxFloatDDPct);
     }
   int nb = ArraySize(g_block);
   if(InpMaxAcctDirLots > 0.0 || nb > 0)
     {
      double lots = 0.0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
         long mg = PositionGetInteger(POSITION_MAGIC);
         for(int b = 0; b < nb; b++)
            if(mg == g_block[b]) return StringFormat("magic %I64d has open trades", mg);
         if(PosDir() == dir) lots += PositionGetDouble(POSITION_VOLUME);
        }
      if(InpMaxAcctDirLots > 0.0 && lots >= InpMaxAcctDirLots) return StringFormat("account %s lots %.2f at limit", DirStr(dir), lots);
     }
   if(!SpreadOK()) return "spread too wide";
   return "";
  }

//+------------------------------------------------------------------+
//| Open a trade (all modules)                                       |
//+------------------------------------------------------------------+
void SetTradeGV(const ulong t, const string mod, const double failLvl, const ENUM_TIMEFRAMES failTf, const double failAtr,
                const double tgt, const double v0, const datetime zt, const int ztf, const int dir, const double tp1P, const double tp2P)
  {
   GVSet("MD",   t, ModCode(mod));
   GVSet("LVL",  t, failLvl);
   GVSet("FTF",  t, (double)PeriodSeconds(failTf));
   GVSet("FATR", t, failAtr);
   GVSet("ATR",  t, ATRof(PERIOD_H1));
   GVSet("TGT",  t, tgt);
   GVSet("V0",   t, v0);
   GVSet("QT",   t, (double)(long)zt);
   GVSet("QF",   t, ztf);
   GVSet("QD",   t, dir);
   GVSet("TP1P", t, tp1P);
   GVSet("TP2P", t, tp2P);
  }

// TP2 target: ERL, or a closer key level beyond TP1
double PickTarget(const int dir, const double px, const double erl)
  {
   double tgt = erl;
   if(InpUseKeyLevels)
     {
      double tp1 = InpTP1ATR * ATRof(PERIOD_H1);
      double d = KeyAheadDist(dir, px + dir * tp1);
      if(d < 1e8)
        {
         double kl = px + dir * (tp1 + d);
         if(tgt <= 0.0 || (kl - tgt) * dir < 0.0) tgt = kl;
        }
     }
   return tgt;
  }

bool OpenTrade(const int dir, const string mod, const string trig, const int score, const double failLvl,
               const ENUM_TIMEFRAMES failTf, const double failAtr, const double erl, const datetime zt, const int ztf,
               const double lotMult, const double tp1P, const double tp2P, const double fixedLots, const string tags)
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return false;
   double px = (dir > 0) ? tk.ask : tk.bid;
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   string why = "";
   double lots;
   if(fixedLots > 0.0) { lots = NormVol(MathMin(fixedLots, InpMaxLot)); why = "recovery "; }
   else
     {
      double failPx = failLvl - dir * InpFailBufferATR * failAtr;
      lots = NormVol(LotFor(px, failPx, score, why) * lotMult);
     }
   if(lots < vmin) lots = NormVol(vmin);
   double tgt = (tp2P > 0.0) ? erl : PickTarget(dir, px, erl);

   trade.SetExpertMagicNumber((ulong)InpMagic);
   string cmt = StringFormat("SMC %s %s %s s%d", mod, dir > 0 ? "B" : "S", trig, score);
   bool ok = (dir > 0) ? trade.Buy(lots, _Symbol, 0.0, 0.0, 0.0, cmt) : trade.Sell(lots, _Symbol, 0.0, 0.0, 0.0, cmt);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED))
     { Print(mod, " order failed: ", rc, " ", trade.ResultRetcodeDescription()); return false; }
   ulong pos = trade.ResultOrder();
   SetTradeGV(pos, mod, failLvl, failTf, failAtr, tgt, lots, zt, ztf, dir, tp1P, tp2P);
   if(zt > 0)
     {
      string zk = ZKey("Z", zt, ztf, dir);
      GlobalVariableSet(zk, ZCount(zt, ztf, dir) + 1);
     }
   if(mod != "RE") { g_tradesToday++; SaveDay(); }
   Notify(StringFormat("%s %s %.2f lots | %s | score %d [%s] | lot: %s| fail %.2f | target %.2f",
                       mod, DirStr(dir), lots, trig, score, tags, why, failLvl, tgt));
   return true;
  }

//+------------------------------------------------------------------+
//| SMC zones: FVG + displacement + OB, IFVG / breaker flip, score    |
//| r[] oldest first; FVG = r[i-2] / r[i], displacement = r[i-1]       |
//+------------------------------------------------------------------+
bool EvalZone(const MqlRates &r[], const int n, const int i, const int dir, const double atr,
              const double pdMid, const int tfs, SZone &z)
  {
   double fTop, fBot;
   if(dir > 0)
     {
      if(!(r[i-2].high < r[i].low)) return false;
      if(r[i-1].close - r[i-1].open < InpDispBodyATR * atr) return false;
      fBot = r[i-2].high; fTop = r[i].low;
     }
   else
     {
      if(!(r[i-2].low > r[i].high)) return false;
      if(r[i-1].open - r[i-1].close < InpDispBodyATR * atr) return false;
      fTop = r[i-2].low; fBot = r[i].high;
     }
   double gap = fTop - fBot;
   if(gap < InpMinFVGATR * atr) return false;

   //--- order block = last opposite candle before the displacement
   double top = fTop, bot = fBot;
   bool ob = false;
   for(int j = i - 2; j >= (int)MathMax(0, i - 2 - InpOBLookback); j--)
     {
      if(dir > 0 && r[j].close < r[j].open) { bot = MathMin(bot, r[j].low);  ob = true; break; }
      if(dir < 0 && r[j].close > r[j].open) { top = MathMax(top, r[j].high); ob = true; break; }
     }
   if(top - bot > InpMaxZoneATR * atr) { if(dir > 0) bot = top - InpMaxZoneATR * atr; else top = bot + InpMaxZoneATR * atr; }

   int score = 0;
   string tags = ob ? "OB " : "";

   //--- impulse origin (last 6 candles) and older window (pivots 7-30 back)
   double origin = (dir > 0) ? r[i-1].low : r[i-1].high;
   for(int j = (int)MathMax(0, i - 6); j <= i - 1; j++)
      origin = (dir > 0) ? MathMin(origin, r[j].low) : MathMax(origin, r[j].high);

   //--- BOS: displacement / next close beyond the prior 20-candle extreme
   double priorH = 0.0, priorL = DBL_MAX;
   for(int j = (int)MathMax(0, i - 22); j <= i - 2; j++) { priorH = MathMax(priorH, r[j].high); priorL = MathMin(priorL, r[j].low); }
   double cmax = MathMax(r[i-1].close, r[i].close), cmin = MathMin(r[i-1].close, r[i].close);
   if((dir > 0 && cmax > priorH) || (dir < 0 && cmin < priorL)) { score++; tags += "BOS "; }

   //--- liquidity sweep of older swing lows / highs (equal = pool)
   double o1 = (dir > 0) ? DBL_MAX : 0.0, o2 = o1;
   for(int j = (int)MathMax(1, i - 30); j <= i - 7; j++)
     {
      if(dir > 0)
        {
         if(!(r[j].low < r[j-1].low && r[j].low <= r[j+1].low)) continue;
         if(r[j].low < o1) { o2 = o1; o1 = r[j].low; } else if(r[j].low < o2) o2 = r[j].low;
        }
      else
        {
         if(!(r[j].high > r[j-1].high && r[j].high >= r[j+1].high)) continue;
         if(r[j].high > o1) { o2 = o1; o1 = r[j].high; } else if(r[j].high > o2) o2 = r[j].high;
        }
     }
   bool swept = (dir > 0) ? (o1 < DBL_MAX && origin < o1) : (o1 > 0.0 && origin > o1);
   if(swept)
     {
      score++; tags += "SWEEP ";
      bool eq = (dir > 0) ? (o2 < DBL_MAX && o2 - o1 <= InpEqualATR * atr) : (o2 > 0.0 && o1 - o2 <= InpEqualATR * atr);
      if(eq) { score++; tags += (dir > 0) ? "EQL " : "EQH "; }
     }
   if(InpUseKeyLevels && SweptKey(dir, origin, atr)) { score++; tags += "LIQ "; }
   if(gap >= InpBigFVGATR * atr) { score++; tags += "BIG "; }
   if(InpUseVolume && i >= 22)
     {
      double sum = 0.0;
      for(int j = i - 21; j <= i - 2; j++) sum += (double)r[j].tick_volume;
      double avg = sum / 20.0;
      if(avg > 0.0 && (double)r[i-1].tick_volume > avg * InpVolMult) { score++; tags += "VOL "; }
     }

   //--- after the zone: ERL, first touch, invalidation
   double erl = (dir > 0) ? r[i-1].high : r[i-1].low;
   int ft = -1, dead = -1;
   for(int k = i; k < n; k++)
     {
      if(k > i && ((dir > 0 && r[k].close < bot - InpFailBufferATR * atr) || (dir < 0 && r[k].close > top + InpFailBufferATR * atr)))
        { dead = k; break; }
      erl = (dir > 0) ? MathMax(erl, r[k].high) : MathMin(erl, r[k].low);
      if(k > i && ft < 0 && ((dir > 0 && r[k].low <= top) || (dir < 0 && r[k].high >= bot))) ft = k;
     }

   if(dead < 0)
     {
      if(ft >= 0 && (n - 1 - ft) >= InpTouchBars) return false;            // touched long ago, no reaction
      double mid = (top + bot) / 2.0;
      if(pdMid > 0.0 && ((dir > 0 && mid < pdMid) || (dir < 0 && mid > pdMid))) { score++; tags += (dir > 0) ? "DISC " : "PREM "; }
      double rng = (erl - origin) * dir;
      if(rng > 0.0)
        {
         double retr = (erl - mid) * dir / rng;
         if(retr >= 0.5 && retr <= 0.79) { score++; tags += "FIB "; }
        }
      z.dir = dir; z.top = top; z.bot = bot; z.fvgTop = fTop; z.fvgBot = fBot; z.erl = erl;
      z.t = r[i-1].time; z.tf = tfs; z.score = score; z.tags = tags; z.fresh = (ft < 0);
      return true;
     }

   //--- broken: flips once (IFVG for a plain FVG, breaker when it had an order block)
   if(!InpUseIFVG) return false;
   int nd = -dir;
   double nTop = ob ? top : fTop, nBot = ob ? bot : fBot;
   double nErl = (nd > 0) ? r[dead].high : r[dead].low;
   int nft = -1;
   for(int k = dead + 1; k < n; k++)
     {
      if((nd > 0 && r[k].close < nBot - InpFailBufferATR * atr) || (nd < 0 && r[k].close > nTop + InpFailBufferATR * atr)) return false;
      nErl = (nd > 0) ? MathMax(nErl, r[k].high) : MathMin(nErl, r[k].low);
      if(nft < 0 && ((nd > 0 && r[k].low <= nTop) || (nd < 0 && r[k].high >= nBot))) nft = k;
     }
   if(nft >= 0 && (n - 1 - nft) >= InpTouchBars) return false;
   int ns = 1;
   string nt = ob ? "BRK " : "IFVG ";
   double nmid = (nTop + nBot) / 2.0;
   if(pdMid > 0.0 && ((nd > 0 && nmid < pdMid) || (nd < 0 && nmid > pdMid))) { ns++; nt += (nd > 0) ? "DISC " : "PREM "; }
   if(gap >= InpBigFVGATR * atr) { ns++; nt += "BIG "; }
   z.dir = nd; z.top = nTop; z.bot = nBot; z.fvgTop = fTop; z.fvgBot = fBot; z.erl = nErl;
   z.t = r[i-1].time; z.tf = tfs; z.score = ns; z.tags = nt; z.fresh = (nft < 0);
   return true;
  }

void ScanZones(const ENUM_TIMEFRAMES tf, SZone &arr[])
  {
   ArrayResize(arr, 0);
   string pre = PFX + "Z" + TfStr(tf) + "_";
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int n = CopyRates(_Symbol, tf, 1, InpZoneMaxAge + 40, r);
   double atr = ATRof(tf);
   if(n < 60 || atr <= 0.0) return;
   int pd = (int)MathMin(InpPDBars, n);
   double hi = r[n - pd].high, lo = r[n - pd].low;
   for(int k = n - pd; k < n; k++) { hi = MathMax(hi, r[k].high); lo = MathMin(lo, r[k].low); }
   double pdMid = (hi + lo) / 2.0;
   int tfs = PeriodSeconds(tf);
   int cnt = 0;
   for(int i = (int)MathMax(32, n - InpZoneMaxAge); i < n; i++)
      for(int s = 0; s < 2; s++)
        {
         int dir = (s == 0) ? 1 : -1;
         SZone z;
         if(!EvalZone(r, n, i, dir, atr, pdMid, tfs, z)) continue;
         if(ZCount(z.t, tfs, z.dir) >= 1 + InpReEntriesPerZone) continue;
         ArrayResize(arr, cnt + 1);
         arr[cnt] = z;
         cnt++;
        }

   if(!InpShowPanel || !InpDrawZones || MQLInfoInteger(MQL_OPTIMIZATION)) return;
   ObjectsDeleteAll(0, pre);
   datetime te = TimeCurrent() + tfs * 6;
   for(int q = 0; q < cnt; q++)
     {
      color c = (arr[q].dir > 0) ? (arr[q].fresh ? C'20,90,45' : C'15,55,30') : (arr[q].fresh ? C'100,30,30' : C'60,20,20');
      Rect(pre + IntegerToString(q), arr[q].t, arr[q].top, te, arr[q].bot, c);
      ObjectSetString(0, pre + IntegerToString(q), OBJPROP_TOOLTIP,
                      StringFormat("%s %s zone s%d %s", TfStr(tf), DirStr(arr[q].dir), arr[q].score, arr[q].tags));
     }
  }

//+------------------------------------------------------------------+
//| M5 trigger inside a zone: PIN / ENG / WICKS / CHOCH               |
//| t[0] = last closed M5 candle                                      |
//+------------------------------------------------------------------+
string TriggerFor(const SZone &z, const MqlRates &t[], const int cnt)
  {
   int d = z.dir;
   if((d > 0 && t[0].close <= z.bot) || (d < 0 && t[0].close >= z.top)) return "";   // must hold the zone
   bool touched = false;
   for(int j = 0; j < 3 && j < cnt; j++)
      if((d > 0 && t[j].low <= z.top) || (d < 0 && t[j].high >= z.bot)) touched = true;
   if(!touched) return "";

   double rng  = t[0].high - t[0].low;
   double body = MathAbs(t[0].close - t[0].open);
   if(InpTrigPin && rng > 0.0)
     {
      double wick = (d > 0) ? MathMin(t[0].open, t[0].close) - t[0].low : t[0].high - MathMax(t[0].open, t[0].close);
      double pos  = (d > 0) ? (t[0].close - t[0].low) / rng : (t[0].high - t[0].close) / rng;
      bool inZ = (d > 0) ? (t[0].low <= z.top) : (t[0].high >= z.bot);
      if(inZ && wick / rng * 100.0 >= InpPinWickPct && body / rng <= 0.35 && pos >= 0.6) return "PIN";
     }
   if(InpTrigEngulf && cnt >= 2)
     {
      bool e = (d > 0) ? (t[0].close > t[0].open && t[1].close < t[1].open && t[0].close >= t[1].open && t[0].open <= t[1].close)
                       : (t[0].close < t[0].open && t[1].close > t[1].open && t[0].close <= t[1].open && t[0].open >= t[1].close);
      bool inZ = (d > 0) ? (MathMin(t[0].low, t[1].low) <= z.top) : (MathMax(t[0].high, t[1].high) >= z.bot);
      if(e && inZ) return "ENG";
     }
   if(InpTrigWicks && cnt >= 3)
     {
      int w = 0;
      for(int j = 0; j < 3; j++)
        {
         double rj = t[j].high - t[j].low;
         if(rj <= 0.0) continue;
         double wk = (d > 0) ? MathMin(t[j].open, t[j].close) - t[j].low : t[j].high - MathMax(t[j].open, t[j].close);
         bool inZ = (d > 0) ? (t[j].low <= z.top) : (t[j].high >= z.bot);
         if(inZ && wk / rj >= 0.40) w++;
        }
      bool dc = (d > 0) ? (t[0].close > t[0].open) : (t[0].close < t[0].open);
      if(w >= 2 && dc) return "WICKS";
     }
   if(InpTrigChoch && cnt >= InpChochBars + 1)
     {
      double hh = t[1].high, ll = t[1].low;
      for(int j = 1; j <= InpChochBars; j++) { hh = MathMax(hh, t[j].high); ll = MathMin(ll, t[j].low); }
      if(d > 0 && t[0].close > hh) return "CHOCH";
      if(d < 0 && t[0].close < ll) return "CHOCH";
     }
   return "";
  }

void PickZone(SZone &arr[], const int b, const MqlRates &t[], const int cnt, int &bestSc, SZone &best, string &bestTrig, bool &found)
  {
   for(int i = 0; i < ArraySize(arr); i++)
     {
      if(arr[i].dir != b) continue;
      int used = ZCount(arr[i].t, arr[i].tf, b);
      if(used >= 1 + InpReEntriesPerZone) continue;
      if(used >= 1 && (GlobalVariableCheck(ZKey("ZX", arr[i].t, arr[i].tf, b)) || ZoneHasOpen(arr[i].t, arr[i].tf, b))) continue;
      int sc = arr[i].score + DynScore(b);
      if(sc < InpMinScore) continue;
      string tr = TriggerFor(arr[i], t, cnt);
      if(tr == "") continue;
      if(sc > bestSc) { bestSc = sc; best = arr[i]; bestTrig = tr; found = true; }
     }
  }

void SigNote(const string why)
  {
   if(g_sig.note == why) return;
   g_sig.note = why;
   Print(StringFormat("%s %s signal (%s) waiting: %s", g_sig.mod, DirStr(g_sig.dir), g_sig.trig, why));
  }

void CheckZoneTriggers(const MqlRates &t[], const int cnt)
  {
   if(g_sig.on) return;
   int b = Bias();
   if(b == 0) { g_zStatus = "no bias: " + g_biasWhy; return; }
   int bestSc = -99;
   SZone best;
   string bestTrig = "";
   bool found = false;
   if(InpUseZonesH1)  PickZone(g_z60, b, t, cnt, bestSc, best, bestTrig, found);
   if(InpUseZonesM15) PickZone(g_z15, b, t, cnt, bestSc, best, bestTrig, found);
   if(!found)
     {
      g_zStatus = StringFormat("%s bias | zones M15 %d H1 %d | waiting for touch + M5 trigger", DirStr(b), ArraySize(g_z15), ArraySize(g_z60));
      return;
     }
   g_sig.on = true; g_sig.dir = b;
   g_sig.mod = (best.tf == PeriodSeconds(PERIOD_M15)) ? "Z15" : "Z60";
   g_sig.trig = bestTrig; g_sig.score = bestSc; g_sig.tags = best.tags + DynTags(b);
   g_sig.top = best.top; g_sig.bot = best.bot; g_sig.erl = best.erl;
   g_sig.failTf = TfFromSec(best.tf); g_sig.failAtr = ATRof(g_sig.failTf);
   g_sig.failLvl = (b > 0) ? best.bot : best.top;
   g_sig.fixedLots = 0.0; g_sig.tp1P = 0.0; g_sig.tp2P = 0.0;
   g_sig.zt = best.t; g_sig.ztf = best.tf;
   g_sig.until = TimeCurrent() + InpSignalBars * PeriodSeconds(PERIOD_M5);
   g_sig.note = "";
   g_zStatus = StringFormat("%s SIGNAL %s %s s%d", g_sig.mod, DirStr(b), bestTrig, bestSc);
   Print(StringFormat("%s %s SIGNAL: %s in zone %.2f-%.2f | score %d [%s] | ERL %.2f",
                      g_sig.mod, DirStr(b), bestTrig, best.bot, best.top, bestSc, g_sig.tags, best.erl));
  }

// trigger lot share: if a limit was placed for this zone and filled, the trigger takes the rest
double LimitShareLeft(const datetime zt, const int ztf, const int dir)
  {
   if(!GlobalVariableCheck(ZKey("ZL", zt, ztf, dir))) return 1.0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong o = OrderGetTicket(i);
      if(o == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol || OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      if((datetime)(long)GVGet("QT", o, 0.0) == zt && (int)GVGet("QF", o, 0.0) == ztf && (int)GVGet("QD", o, 0.0) == dir)
        { trade.OrderDelete(o); return 1.0; }                // limit still pending: trigger takes the full lot
     }
   return ZoneHasOpen(zt, ztf, dir) ? 1.0 - InpLimitShare : 1.0;
  }

// every tick: enter the pending signal (chase / spread / gates retry until it expires)
void ProcessSig()
  {
   if(!g_sig.on) return;
   if(TimeCurrent() > g_sig.until) { Print(g_sig.mod, " ", DirStr(g_sig.dir), " signal expired: ", g_sig.note); g_sig.on = false; return; }
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   int d = g_sig.dir;
   double px  = (d > 0) ? tk.ask : tk.bid;
   double buf = InpFailBufferATR * g_sig.failAtr;
   if((d > 0 && tk.bid < g_sig.failLvl - buf) || (d < 0 && tk.ask > g_sig.failLvl + buf))
     { Print(g_sig.mod, " ", DirStr(d), " signal cancelled: price beyond the fail level"); g_sig.on = false; return; }
   double chase = (d > 0) ? px - g_sig.top : g_sig.bot - px;
   if(chase > InpChaseATR * g_sig.failAtr) { SigNote(StringFormat("price %.2f$ past the zone - waiting for pullback", chase)); return; }
   bool re = (g_sig.mod == "RE");
   string g = Gate(d, re);
   if(g != "") { SigNote(g); return; }
   double mult = (g_sig.zt > 0) ? LimitShareLeft(g_sig.zt, g_sig.ztf, d) : 1.0;
   if(OpenTrade(d, g_sig.mod, g_sig.trig, g_sig.score, g_sig.failLvl, g_sig.failTf, g_sig.failAtr, g_sig.erl,
                g_sig.zt, g_sig.ztf, mult, g_sig.tp1P, g_sig.tp2P, g_sig.fixedLots, g_sig.tags))
     {
      if(re) { g_reCount++; SaveRec(); }
      if(g_sig.mod == "AS") g_asCnt[d > 0 ? 0 : 1]++;
      g_sig.on = false;
     }
   else SigNote("order failed - retrying");
  }

//+------------------------------------------------------------------+
//| Limit orders at 50% of fresh FVG zones (share of the lot)         |
//+------------------------------------------------------------------+
bool ZoneAlive(const datetime zt, const int ztf, const int dir)
  {
   if(ztf == PeriodSeconds(PERIOD_M15))
     { for(int i = 0; i < ArraySize(g_z15); i++) if(g_z15[i].t == zt && g_z15[i].dir == dir) return true; }
   else
     { for(int i = 0; i < ArraySize(g_z60); i++) if(g_z60[i].t == zt && g_z60[i].dir == dir) return true; }
   return false;
  }

void PlaceLimitsIn(SZone &arr[], const int b)
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   double stops = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   for(int i = 0; i < ArraySize(arr); i++)
     {
      if(arr[i].dir != b || !arr[i].fresh) continue;
      int sc = arr[i].score + DynScore(b);
      if(sc < InpMinScore) continue;
      if(ZCount(arr[i].t, arr[i].tf, b) > 0 || GlobalVariableCheck(ZKey("ZL", arr[i].t, arr[i].tf, b))) continue;
      if(Gate(b, false) != "") return;
      double px = NormPrice((arr[i].fvgTop + arr[i].fvgBot) / 2.0);
      if((b > 0 && px >= tk.ask - stops) || (b < 0 && px <= tk.bid + stops)) continue;
      ENUM_TIMEFRAMES ztf = TfFromSec(arr[i].tf);
      double fatr = ATRof(ztf);
      double failLvl = (b > 0) ? arr[i].bot : arr[i].top;
      string why = "";
      double lots = NormVol(LotFor(px, failLvl - b * InpFailBufferATR * fatr, sc, why) * InpLimitShare);
      if(lots < SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN)) continue;
      string mod = (ztf == PERIOD_M15) ? "Z15" : "Z60";
      string cmt = StringFormat("SMC %s %s LIM s%d", mod, b > 0 ? "B" : "S", sc);
      trade.SetExpertMagicNumber((ulong)InpMagic);
      bool ok = (b > 0) ? trade.BuyLimit(lots, px, _Symbol, 0.0, 0.0, ORDER_TIME_GTC, 0, cmt)
                        : trade.SellLimit(lots, px, _Symbol, 0.0, 0.0, ORDER_TIME_GTC, 0, cmt);
      if(!ok) { Print("Limit failed: ", trade.ResultRetcodeDescription()); continue; }
      ulong o = trade.ResultOrder();
      SetTradeGV(o, mod, failLvl, ztf, fatr, PickTarget(b, px, arr[i].erl), lots, arr[i].t, arr[i].tf, b, 0.0, 0.0);
      GVSet("EXP", o, (double)(long)(TimeCurrent() + InpLimitExpiryBars * arr[i].tf));
      GlobalVariableSet(ZKey("ZL", arr[i].t, arr[i].tf, b), 1.0);
      Notify(StringFormat("%s %s LIMIT %.2f lots at %.2f (50%% FVG) | score %d [%s]", mod, DirStr(b), lots, px, sc, arr[i].tags));
     }
  }

void PlaceLimits()
  {
   if(!InpUseLimit) return;
   int b = Bias();
   if(b == 0) return;
   if(InpUseZonesH1)  PlaceLimitsIn(g_z60, b);
   if(InpUseZonesM15) PlaceLimitsIn(g_z15, b);
  }

// every tick: delete limits that expired, lost their zone / bias, or are blocked by chop / news / session
void ManageLimits()
  {
   int b = -2;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong o = OrderGetTicket(i);
      if(o == 0 || OrderGetString(ORDER_SYMBOL) != _Symbol || OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      if(b == -2) b = Bias();
      datetime zt = (datetime)(long)GVGet("QT", o, 0.0);
      int ztf = (int)GVGet("QF", o, 0.0), zd = (int)GVGet("QD", o, 0.0);
      string why = "";
      if(TimeCurrent() >= (datetime)(long)GVGet("EXP", o, 0.0)) why = "expired";
      else if(!ZoneAlive(zt, ztf, zd))                          why = "zone gone";
      else if(b != zd)                                          why = "bias changed";
      else
        {
         string g = Gate(zd, false);
         if(g != "" && StringFind(g, "spread") < 0 && StringFind(g, "key level") < 0) why = g;
        }
      if(why == "") continue;
      if(trade.OrderDelete(o)) Print("Limit #", o, " deleted: ", why);
     }
  }

//+------------------------------------------------------------------+
//| Asian range sweep (London window, M5 trigger back inside)        |
//+------------------------------------------------------------------+
void CheckAsia(const MqlRates &t[], const int cnt)
  {
   if(!InpUseAsia) return;
   datetime day = iTime(_Symbol, PERIOD_D1, 0);
   if(day == 0) return;
   if(day != g_asDay) { g_asDay = day; g_asCnt[0] = 0; g_asCnt[1] = 0; g_asHi = 0.0; g_asLo = 0.0; }
   datetime aS = day + InpAsiaStart * 3600, aE = day + InpAsiaEnd * 3600;
   if(TimeCurrent() < aE) { g_asStatus = "building the Asia range"; return; }
   if(g_asHi <= 0.0)
     {
      MqlRates m[];
      int k = CopyRates(_Symbol, PERIOD_M15, aS, aE - 1, m);
      if(k <= 0) { g_asStatus = "no Asia data"; return; }
      g_asHi = m[0].high; g_asLo = m[0].low;
      for(int i = 1; i < k; i++) { g_asHi = MathMax(g_asHi, m[i].high); g_asLo = MathMin(g_asLo, m[i].low); }
      if(InpShowPanel && !MQLInfoInteger(MQL_OPTIMIZATION)) Rect(PFX + "ASIA", aS, g_asHi, aE, g_asLo, C'45,45,70');
     }
   MqlDateTime tm;
   TimeToStruct(TimeCurrent(), tm);
   if(tm.hour < InpAsiaTradeStart || tm.hour >= InpAsiaTradeEnd)
     { g_asStatus = StringFormat("Asia %.2f - %.2f | outside London window", g_asLo, g_asHi); return; }
   if(g_sig.on) return;
   double atr = ATRof(PERIOD_M15);
   if(atr <= 0.0) return;
   MqlRates p[];
   int q = CopyRates(_Symbol, PERIOD_M5, aE, TimeCurrent(), p);
   if(q <= 0) return;
   double lo = p[0].low, hi = p[0].high;
   for(int i = 1; i < q; i++) { lo = MathMin(lo, p[i].low); hi = MathMax(hi, p[i].high); }
   int h4 = g_st[2].trend;
   g_asStatus = StringFormat("Asia %.2f - %.2f | waiting for sweep", g_asLo, g_asHi);
   for(int s = 0; s < 2; s++)
     {
      int d = (s == 0) ? 1 : -1;
      if(g_asCnt[s] >= 1 || h4 == -d) continue;
      bool swept = (d > 0) ? (lo < g_asLo - InpAsiaSweepATR * atr) : (hi > g_asHi + InpAsiaSweepATR * atr);
      if(!swept) continue;
      if((d > 0 && t[0].close <= g_asLo) || (d < 0 && t[0].close >= g_asHi))
        { g_asStatus = StringFormat("Asia %s swept - waiting for close back inside", d > 0 ? "low" : "high"); continue; }
      SZone z;
      z.dir = d; z.top = (d > 0) ? g_asLo : hi; z.bot = (d > 0) ? lo : g_asHi;
      z.fvgTop = z.top; z.fvgBot = z.bot; z.erl = (d > 0) ? g_asHi : g_asLo;
      z.t = 0; z.tf = 0; z.score = 0; z.tags = "ASIA "; z.fresh = false;
      string tr = TriggerFor(z, t, cnt);
      if(tr == "") { g_asStatus = StringFormat("Asia %s swept - waiting for M5 trigger", d > 0 ? "low" : "high"); continue; }
      bool key = InpUseKeyLevels && SweptKey(d, d > 0 ? lo : hi, atr);
      int sc = InpAsiaScore + DynScore(d) + (key ? 1 : 0);
      g_sig.on = true; g_sig.dir = d; g_sig.mod = "AS"; g_sig.trig = tr; g_sig.score = sc;
      g_sig.tags = "ASIA " + (key ? "LIQ " : "") + DynTags(d);
      g_sig.top = z.top; g_sig.bot = z.bot; g_sig.erl = z.erl;
      g_sig.failTf = PERIOD_M15; g_sig.failAtr = atr; g_sig.failLvl = (d > 0) ? lo : hi;
      g_sig.fixedLots = 0.0; g_sig.tp1P = 0.0; g_sig.tp2P = 0.0; g_sig.zt = 0; g_sig.ztf = 0;
      g_sig.until = TimeCurrent() + InpSignalBars * PeriodSeconds(PERIOD_M5); g_sig.note = "";
      g_asStatus = StringFormat("Asia %s SIGNAL %s", DirStr(d), tr);
      Print(StringFormat("ASIA %s SIGNAL: sweep %.2f of range %.2f-%.2f, %s, score %d", DirStr(d), g_sig.failLvl, g_asLo, g_asHi, tr, sc));
      return;
     }
  }

//+------------------------------------------------------------------+
//| H1 / H4 BREAKOUT module (armed: strong candle / continuation /   |
//| retest), from GoldSwingBreakoutEA                                 |
//+------------------------------------------------------------------+
int ArmIdx(const ENUM_TIMEFRAMES tf, const int dir) { return (tf == PERIOD_H4 ? 2 : 0) + (dir > 0 ? 0 : 1); }

void ArmNote(const int idx, const string why)
  {
   if(g_arm[idx].note == why) return;
   g_arm[idx].note = why;
   Print(StringFormat("%s %s breakout %.2f waiting: %s", idx < 2 ? "H1" : "H4", DirStr(g_arm[idx].dir), g_arm[idx].level, why));
  }

void UpdateArm(const int idx, const MqlRates &c)
  {
   if(!g_arm[idx].on) return;
   int    dir = g_arm[idx].dir;
   double lv  = g_arm[idx].level, at = g_arm[idx].atr;
   string tfs = (idx < 2) ? "H1" : "H4";
   bool back = (dir > 0) ? (c.close < lv - InpFailBufferATR * at) : (c.close > lv + InpFailBufferATR * at);
   if(back) { Print(StringFormat("%s %s breakout %.2f cancelled: closed back inside", tfs, DirStr(dir), lv)); g_arm[idx].on = false; return; }
   g_arm[idx].left--;
   if(g_arm[idx].left <= 0) { Print(StringFormat("%s %s breakout %.2f expired", tfs, DirStr(dir), lv)); g_arm[idx].on = false; return; }
   bool cont = (dir > 0) ? (c.close > lv + InpBufferATR * at && c.close > c.open) : (c.close < lv - InpBufferATR * at && c.close < c.open);
   if(cont && !g_arm[idx].ready) { g_arm[idx].ready = true; g_arm[idx].how = "CT"; }
  }

void TryBreakout(const ENUM_TIMEFRAMES tf, const int rangeBars)
  {
   MqlRates r[];
   ArraySetAsSeries(r, true);
   if(CopyRates(_Symbol, tf, 1, rangeBars + 1, r) != rangeBars + 1) return;
   double hi = r[1].high, lo = r[1].low;
   for(int i = 2; i <= rangeBars; i++) { hi = MathMax(hi, r[i].high); lo = MathMin(lo, r[i].low); }
   if(tf == PERIOD_H1) { g_h1Hi = hi; g_h1Lo = lo; } else { g_h4Hi = hi; g_h4Lo = lo; }
   double atr = ATRof(tf);
   if(atr <= 0.0) return;
   UpdateArm(ArmIdx(tf, 1), r[0]);
   UpdateArm(ArmIdx(tf, -1), r[0]);

   int dir = 0;
   double level = 0.0;
   if(r[0].close > hi + atr * InpBufferATR && r[0].close > r[0].open)      { dir = 1;  level = hi; }
   else if(r[0].close < lo - atr * InpBufferATR && r[0].close < r[0].open) { dir = -1; level = lo; }
   if(dir == 0) return;
   double rng = r[0].high - r[0].low, body = MathAbs(r[0].close - r[0].open);
   bool spike = rng > InpMaxBreakATR * atr;
   bool weak  = rng <= 0.0 || body / rng * 100.0 < InpMinBodyPct;
   int idx = ArmIdx(tf, dir);
   g_arm[idx].on = true; g_arm[idx].dir = dir; g_arm[idx].level = level; g_arm[idx].atr = atr;
   g_arm[idx].left = InpArmBars; g_arm[idx].ready = !spike && !weak; g_arm[idx].how = g_arm[idx].ready ? "BO" : "";
   g_arm[idx].note = "";
   g_arm[ArmIdx(tf, -dir)].on = false;
   Print(StringFormat("%s %s BREAKOUT of %.2f (close %.2f): %s | structure %s", TfStr(tf), DirStr(dir), level, r[0].close,
                      g_arm[idx].ready ? "strong candle" : "spike / weak - waiting for retest / continuation", TrendStr(g_st[TfIdx(tf)].trend)));
  }

void ProcessArms()
  {
   if(!InpUseBreakout) return;
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   for(int idx = 0; idx < 4; idx++)
     {
      if(!g_arm[idx].on) continue;
      ENUM_TIMEFRAMES tf = (idx < 2) ? PERIOD_H1 : PERIOD_H4;
      string mod = (idx < 2) ? "BO1" : "BO4";
      int    dir = g_arm[idx].dir;
      double lv  = g_arm[idx].level, at = g_arm[idx].atr;
      if(HasOpenMod(ModCode(mod), dir)) { g_arm[idx].on = false; continue; }
      double beyond = (dir > 0) ? (tk.bid - lv) : (lv - tk.ask);
      if(beyond <= 0.0) continue;
      if(!g_arm[idx].ready && beyond <= InpRetestATR * at) { g_arm[idx].ready = true; g_arm[idx].how = "RT"; }
      if(!g_arm[idx].ready) { ArmNote(idx, "waiting for retest or continuation candle"); continue; }
      if(beyond > InpMaxChaseATR * at) { ArmNote(idx, StringFormat("%.1f ATR beyond level - waiting for pullback", beyond / at)); continue; }
      int tt = g_st[TfIdx(tf)].trend;
      if(tt != dir) { ArmNote(idx, StringFormat("%s structure %s", TfStr(tf), TrendStr(tt))); continue; }
      if(tf == PERIOD_H1 && InpNeedHTFAgree && g_st[2].trend == -dir) { ArmNote(idx, "H4 structure against"); continue; }
      string g = Gate(dir, false);
      if(g != "") { ArmNote(idx, g); continue; }
      int sc = InpBOScore + DynScore(dir);
      if(OpenTrade(dir, mod, g_arm[idx].how, sc, lv, tf, at, 0.0, 0, 0, 1.0, 0.0, 0.0, 0.0, "BREAKOUT " + DynTags(dir)))
         g_arm[idx].on = false;
      else ArmNote(idx, "order failed - retrying");
     }
  }

//+------------------------------------------------------------------+
//| DAILY OPEN ZONE (Power of 3) module, from GoldSwingBreakoutEA     |
//+------------------------------------------------------------------+
int PO3Bias()
  {
   int d = g_st[3].trend, h = g_st[2].trend;
   int b = (d != 0) ? d : h;
   if(b == 0) return 0;
   if(InpPO3NeedH4 && h == -b) return 0;
   return b;
  }

void TryPO3()
  {
   datetime day = iTime(_Symbol, PERIOD_D1, 0);
   if(day == 0) return;
   if(day != g_po3Day) { g_po3Day = day; g_po3Cnt[0] = 0; g_po3Cnt[1] = 0; g_po3Dead[0] = false; g_po3Dead[1] = false; }
   g_po3Sig = 0;
   double dOpen = iOpen(_Symbol, PERIOD_D1, 0), datr = ATRof(PERIOD_D1);
   if(dOpen <= 0.0 || datr <= 0.0) return;
   g_po3Open = dOpen; g_po3Atr = datr;
   int bias = PO3Bias();
   g_po3Bias = bias;
   if(bias == 0) { g_po3Status = "no daily bias"; return; }
   MqlRates h[];
   ArraySetAsSeries(h, true);
   if(CopyRates(_Symbol, PERIOD_H1, 1, 2, h) != 2) return;
   if(h[0].time < day) { g_po3Status = "new day - waiting for first H1 close"; return; }
   int    k = (bias > 0) ? 0 : 1;
   double minD = InpPO3MinDepthATR * datr, maxD = InpPO3MaxDepthATR * datr, chase = InpPO3ChaseATR * datr;
   string bs = DirStr(bias);
   bool broken = (bias > 0) ? (h[0].close < dOpen - maxD) : (h[0].close > dOpen + maxD);
   if(broken && !g_po3Dead[k]) { g_po3Dead[k] = true; Print("PO3 ", bs, " zone broken - no more ", bs, " today"); }
   if(g_po3Dead[k])        { g_po3Status = bs + " zone broken today"; return; }
   if(g_po3Cnt[k] >= 1)    { g_po3Status = bs + " done for today"; return; }
   MqlDateTime tm;
   TimeToStruct(h[0].time + PeriodSeconds(PERIOD_H1), tm);
   if(tm.hour < InpPO3StartHour || tm.hour > InpPO3EndHour) { g_po3Status = "outside entry window"; return; }
   double dLow = iLow(_Symbol, PERIOD_D1, 0), dHigh = iHigh(_Symbol, PERIOD_D1, 0);
   bool swept = (bias > 0) ? (dLow <= dOpen - minD) : (dHigh >= dOpen + minD);
   if(!swept) { g_po3Status = bs + " bias - waiting for the manipulation move"; return; }
   bool conf = (bias > 0) ? (h[0].close > h[0].open && h[0].close > h[1].high) : (h[0].close < h[0].open && h[0].close < h[1].low);
   if(!conf) { g_po3Status = bs + " zone swept - waiting for H1 reversal"; return; }
   bool near = (bias > 0) ? (h[0].close <= dOpen + chase) : (h[0].close >= dOpen - chase);
   if(!near) { g_po3Status = bs + " reversal too far past the open"; return; }
   if(HasOpenMod(ModCode("PO3"), bias)) { g_po3Status = bs + " trade already open"; return; }
   g_po3Sig = bias;
   g_po3Lvl = (bias > 0) ? dLow : dHigh;
   g_po3Status = bs + " SIGNAL";
   Print(StringFormat("PO3 %s signal: open %.2f | sweep %.2f | H1 close %.2f", bs, dOpen, g_po3Lvl, h[0].close));
  }

void ProcessPO3()
  {
   if(!InpUsePO3 || g_po3Sig == 0) return;
   int dir = g_po3Sig;
   if(HasOpenMod(ModCode("PO3"), dir)) { g_po3Sig = 0; return; }
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   double px = (dir > 0) ? tk.ask : tk.bid;
   if((dir > 0 && px > g_po3Open + InpPO3ChaseATR * g_po3Atr) || (dir < 0 && px < g_po3Open - InpPO3ChaseATR * g_po3Atr)) return;
   string g = Gate(dir, false);
   if(g != "") { g_po3Status = DirStr(dir) + " signal waiting: " + g; return; }
   int sc = InpPO3Score + DynScore(dir);
   double erl = (dir > 0) ? iHigh(_Symbol, PERIOD_D1, 1) : iLow(_Symbol, PERIOD_D1, 1);
   if((erl - px) * dir <= 0.0) erl = 0.0;
   if(OpenTrade(dir, "PO3", "PO3", sc, g_po3Lvl, PERIOD_H1, ATRof(PERIOD_H1), erl, 0, 0, 1.0, 0.0, 0.0, 0.0, "PO3 " + DynTags(dir)))
     {
      g_po3Cnt[dir > 0 ? 0 : 1]++;
      g_po3Sig = 0;
      g_po3Status = DirStr(dir) + " entered";
     }
  }

//+------------------------------------------------------------------+
//| Drawing helpers                                                   |
//+------------------------------------------------------------------+
void Rect(const string name, const datetime t1, const double p1, const datetime t2, const double p2, const color clr)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
     }
   ObjectSetInteger(0, name, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, name, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, name, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, name, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
  }

void HLine(const string name, const double price, const color clr, const ENUM_LINE_STYLE st = STYLE_DOT)
  {
   if(price <= 0.0) { ObjectDelete(0, name); return; }
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_HLINE, 0, 0, price);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
     }
   ObjectSetInteger(0, name, OBJPROP_STYLE, st);
   ObjectSetDouble(0, name, OBJPROP_PRICE, price);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
  }

//+------------------------------------------------------------------+
//| Trade management: 3-step exit, breakeven, structure / ATR trail,  |
//| time stop, hard adverse failure                                   |
//+------------------------------------------------------------------+
void ManageTrades()
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double stops = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(!IsOwn(t)) continue;
      int    dir  = PosDir();
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double vol  = PositionGetDouble(POSITION_VOLUME);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      double pl   = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double atrE = GVGet("ATR", t, ATRof(PERIOD_H1));
      if(atrE <= 0.0) continue;
      if(!GlobalVariableCheck(GVKey("V0", t))) GVSet("V0", t, vol);   // limit fill / restart safety
      double v0   = GVGet("V0", t, vol);
      double px   = (dir > 0) ? tk.bid : tk.ask;
      double move = (px - open) * dir;
      bool failed = GVGet("FAIL", t, 0.0) > 0.0;
      bool p1 = GVGet("P1", t, 0.0) > 0.0, p2 = GVGet("P2", t, 0.0) > 0.0;
      if(move > GVGet("MFE", t, 0.0)) GVSet("MFE", t, move);

      //--- hard adverse move -> failed (only while unprotected)
      if(!failed && sl == 0.0 && move <= -InpHardAdverseATR * atrE)
        { MarkFail(t, StringFormat("%.1f ATR against", -move / atrE)); continue; }

      //--- TP1: fib target (re-entry) or ATR
      double tp1P = GVGet("TP1P", t, 0.0), tp2P = GVGet("TP2P", t, 0.0);
      double d1 = (tp1P > 0.0) ? (tp1P - open) * dir : InpTP1ATR * atrE;
      if(tp1P <= 0.0 && InpTP1CapUSD > 0.0) d1 = MathMin(d1, InpTP1CapUSD);
      if(!p1 && d1 <= 0.0) { GVSet("P1", t, 1.0); p1 = true; }          // fib target already behind the entry
      if(!p1 && InpTP1Pct > 0.0 && d1 > 0.0 && move >= d1 && pl > 0.0)
        {
         double cl = NormVol(v0 * InpTP1Pct / 100.0);
         if(cl >= vmin && vol - cl >= vmin)
           {
            if(trade.PositionClosePartial(t, cl, InpDeviationPts))
              { GVSet("P1", t, 1.0); Notify(StringFormat("#%I64u TP1 %.2f lots closed in profit (+%.2f$ move)", t, cl, move)); continue; }
           }
         else GVSet("P1", t, 1.0);                          // too small to split: skip the partial
        }

      //--- TP2: fib target (re-entry), ERL / key level, or ATR fallback
      double tgt = GVGet("TGT", t, 0.0);
      double d2  = InpTP2ATR * atrE;
      if(InpTP2CapUSD > 0.0) d2 = MathMin(d2, MathMax(InpTP2CapUSD, d1 + 1.0));
      if(tp2P > 0.0) d2 = (tp2P - open) * dir;
      else if(tgt > 0.0 && (tgt - open) * dir > d1 + 0.2 * atrE) d2 = (tgt - open) * dir;
      if(p1 && !p2 && d2 <= 0.0) { GVSet("P2", t, 1.0); p2 = true; }
      if(p1 && !p2 && InpTP2Pct > 0.0 && d2 > 0.0 && move >= d2 && pl > 0.0)
        {
         double cl = NormVol(v0 * InpTP2Pct / 100.0);
         if(vol - cl < vmin) cl = NormVol(vol - vmin);
         if(cl >= vmin)
           {
            if(trade.PositionClosePartial(t, cl, InpDeviationPts))
              { GVSet("P2", t, 1.0); Notify(StringFormat("#%I64u TP2 %.2f lots closed in profit (+%.2f$ move), runner trails", t, cl, move)); continue; }
           }
         else GVSet("P2", t, 1.0);
        }

      //--- breakeven + trailing on the broker server (profit only)
      double beAt = InpBEAfterATR * atrE;
      if(InpBECapUSD > 0.0) beAt = MathMin(beAt, InpBECapUSD);
      if(move >= beAt || (p1 && move > InpBELockUSD + stops))
        {
         double be   = NormPrice(open + dir * InpBELockUSD);
         double want = be;
         double tDist = InpTrailATR * atrE;
         if(InpTrailCapUSD > 0.0) tDist = MathMin(tDist, InpTrailCapUSD);
         double aTr  = NormPrice(px - dir * tDist);
         double sTr  = 0.0;
         double swing = (dir > 0) ? g_st[0].swL : g_st[0].swH;            // M15 last HL / LH
         if(swing > 0.0 && (px - swing) * dir > 0.0) sTr = NormPrice(swing - dir * InpStructBufATR * atrE);
         double tr = aTr;
         if(InpTrailMode == TRAIL_STRUCTURE && sTr > 0.0) tr = sTr;
         if(InpTrailMode == TRAIL_BEST && sTr > 0.0) tr = (dir > 0) ? MathMax(aTr, sTr) : MathMin(aTr, sTr);
         want = (dir > 0) ? MathMax(be, tr) : MathMin(be, tr);
         bool better = (sl == 0.0) || (dir > 0 ? want >= sl + InpTrailStepUSD : want <= sl - InpTrailStepUSD);
         bool legal  = (dir > 0) ? (tk.bid - want > stops) : (want - tk.ask > stops);
         if(better && legal && trade.PositionModify(t, want, tp))
           {
            if(sl == 0.0) Notify(StringFormat("#%I64u breakeven SL %.2f", t, want));
            if(failed) GVSet("FAIL", t, 0.0);               // recovered on its own
           }
        }

      //--- time stop: no progress, small profit -> close (never in loss)
      if(InpTimeStopBars > 0 && !failed && !p1 && pl >= InpTimeStopMinUSD)
        {
         int bars = (int)((TimeCurrent() - (datetime)PositionGetInteger(POSITION_TIME)) / PeriodSeconds(PERIOD_M15));
         if(bars >= InpTimeStopBars && GVGet("MFE", t, 0.0) < InpTimeStopMoveATR * atrE)
            if(trade.PositionClose(t, InpDeviationPts))
               Notify(StringFormat("#%I64u TIME STOP: %d M15 candles without progress, closed +$%.0f", t, bars, pl));
        }
     }
  }

//+------------------------------------------------------------------+
//| Failure on a closed candle of the trade's fail TF                 |
//+------------------------------------------------------------------+
void MarkFail(const ulong t, const string why)
  {
   bool newCycle = (CountFailed() == 0);
   GVSet("FAIL", t, 1.0);
   GVSet("EVF", t, 1.0);
   double zt = GVGet("QT", t, 0.0);
   if(zt > 0.0)
      GlobalVariableSet(ZKey("ZX", (datetime)(long)zt, (int)GVGet("QF", t, 0.0), (int)GVGet("QD", t, 0.0)), 1.0);
   if(newCycle) { g_cyclesToday++; SaveDay(); }
   g_streak++;
   GVNamedSet("ST", g_streak);
   if(InpStreakMode == STREAK_PAUSE && g_streak >= InpStreakFails)
     {
      g_pauseUntil = TimeCurrent() + InpStreakPauseHours * 3600;
      GVNamedSet("PU", (double)(long)g_pauseUntil);
     }
   Notify(StringFormat("#%I64u FAILED (%s) -> recovery | fail streak %d | cycles today %d", t, why, g_streak, g_cyclesToday));
  }

void CheckFailures(const ENUM_TIMEFRAMES tf)
  {
   double c1 = iClose(_Symbol, tf, 1);
   if(c1 <= 0.0) return;
   int tfs = PeriodSeconds(tf);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(!IsOwn(t)) continue;
      if((int)GVGet("FTF", t, (double)PeriodSeconds(PERIOD_H1)) != tfs) continue;
      if(GVGet("FAIL", t, 0.0) > 0.0 || PositionGetDouble(POSITION_SL) != 0.0) continue;
      int    dir   = PosDir();
      double level = GVGet("LVL", t, PositionGetDouble(POSITION_PRICE_OPEN));
      double atrF  = GVGet("FATR", t, ATRof(tf));
      bool back = (dir > 0) ? (c1 < level - InpFailBufferATR * atrF) : (c1 > level + InpFailBufferATR * atrF);
      if(back) MarkFail(t, StringFormat("%s close %.2f beyond %.2f", TfStr(tf), c1, level));
     }
  }

//+------------------------------------------------------------------+
//| RECOVERY                                                          |
//+------------------------------------------------------------------+
void Collect()
  {
   ZeroMemory(S);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long mg = PositionGetInteger(POSITION_MAGIC);
      if(mg != InpMagic && mg != InpHedgeMagic) continue;
      bool   buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double v   = PositionGetDouble(POSITION_VOLUME);
      double pl  = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      double op  = PositionGetDouble(POSITION_PRICE_OPEN);
      if(pl < 0.0) S.anyLoss = true;
      if(mg == InpMagic)
        {
         S.sCount++; S.sPL += pl;
         if(buy) S.sBuy += v; else S.sSell += v;
         if(GVGet("FAIL", t, 0.0) > 0.0)
           {
            S.fCount++;
            if(buy) { S.fBuy += v; S.fBuyPx += op * v; } else { S.fSell += v; S.fSellPx += op * v; }
           }
        }
      else
        {
         S.hCount++; S.hPL += pl;
         if(buy) S.hBuy += v; else S.hSell += v;
         long msc = PositionGetInteger(POSITION_TIME_MSC);
         if(msc > S.hLastMsc) { S.hLastMsc = msc; S.hLastPrice = op; }
        }
     }
  }

void ResetRec()
  {
   g_recDir = 0; g_recA = 0.0; g_recB = 0.0; g_recC = 0.0; g_turn = false; g_stage2 = false; g_reCount = 0;
   SaveRec();
   ObjectsDeleteAll(0, PFX + "REC");
  }

// every tick: main side, A (avg failed entry), B (extreme against), C (bounce high after the turn)
void SmartRecoveryTick()
  {
   if(S.fCount == 0 && S.hCount == 0) { if(g_recDir != 0) ResetRec(); return; }
   int d = 0;
   if(S.fBuy - S.fSell > 1e-9) d = 1; else if(S.fSell - S.fBuy > 1e-9) d = -1;
   if(d == 0) return;
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;
   double px = (d > 0) ? tk.bid : tk.ask;
   if(g_recDir != d)
     {
      g_recDir = d;
      g_recA = (d > 0) ? S.fBuyPx / S.fBuy : S.fSellPx / S.fSell;
      g_recB = px; g_recC = 0.0; g_turn = false; g_stage2 = false; g_reCount = 0;
      SaveRec();
      Print(StringFormat("Recovery cycle: main side %s, A (avg entry) %.2f", DirStr(d), g_recA));
     }
   if(!g_turn)
     {
      if((px - g_recB) * d < 0.0) g_recB = px;
     }
   else
     {
      if((px - g_recC) * d > 0.0) g_recC = px;
      double buf = 0.2 * ATRof(PERIOD_H1);
      if((g_recB - px) * d > buf)
        {
         g_turn = false; g_recB = px;
         Notify(StringFormat("Trend-back FAILED: price %.2f beyond B - hedge goes back on", px));
        }
     }
   if(TimeCurrent() - g_lastRecSave >= 10) { SaveRec(); g_lastRecSave = TimeCurrent(); }
  }

// new H1 candle: stage-2 hedge confirmation, trend-back detection, turn failure
void SmartRecoveryH1()
  {
   if(g_recDir == 0) return;
   MqlRates h[];
   ArraySetAsSeries(h, true);
   if(CopyRates(_Symbol, PERIOD_H1, 1, 2, h) != 2) return;
   int d = g_recDir;
   double c = h[0].close;
   if(!g_stage2 && !g_turn && ((d > 0 && c < h[1].low) || (d < 0 && c > h[1].high)))
     {
      g_stage2 = true;
      Notify(StringFormat("H1 close %.2f confirms the move against - hedge to %.0f%%", c, InpHedgeRatio * 100.0));
     }
   if(!InpSmartRecovery) { SaveRec(); return; }
   double atr = ATRof(PERIOD_H1);
   if(!g_turn)
     {
      bool deep = (g_recA - g_recB) * d >= InpTurnMinATR * atr;
      bool back = (d > 0) ? (c > h[1].high && c > h[0].open) : (c < h[1].low && c < h[0].open);
      if(deep && back)
        {
         g_turn = true;
         g_recC = (d > 0) ? h[0].high : h[0].low;
         Notify(StringFormat("TREND BACK %s (H1 close %.2f): A %.2f B %.2f C %.2f -> fib re-entry zone", DirStr(d), c, g_recA, g_recB, g_recC));
         if(S.hCount > 0 && S.hPL > 0.0) BankHedge("trend back (H1 close)");
        }
     }
   else if((c - g_recB) * d < 0.0)
     {
      g_turn = false;
      Notify(StringFormat("H1 closed %.2f beyond B %.2f - trend-back failed, hedge goes back on", c, g_recB));
     }
   SaveRec();
  }

// new M5 candle: pullback to 0.5-0.618 of B -> C + M5 trigger -> re-entry in the main direction
void SmartReEntry(const MqlRates &t[], const int cnt)
  {
   if(!InpSmartRecovery || !g_turn || g_recDir == 0 || g_sig.on) return;
   if(g_reCount >= InpMaxReEntries) return;
   int d = g_recDir;
   double atr = ATRof(PERIOD_H1);
   double leg = (g_recC - g_recB) * d;
   if(leg < 0.3 * atr) return;
   double zHi = g_recC - d * InpReFibLo * leg;                 // 0.5
   double zLo = g_recC - d * InpReFibHi * leg;                 // 0.618
   SZone z;
   z.dir = d; z.top = MathMax(zHi, zLo); z.bot = MathMin(zHi, zLo);
   z.fvgTop = z.top; z.fvgBot = z.bot; z.erl = g_recA;
   z.t = 0; z.tf = 0; z.score = 0; z.tags = "FIB-RE "; z.fresh = false;
   if(InpShowPanel && !MQLInfoInteger(MQL_OPTIMIZATION))
      Rect(PFX + "RECZ", iTime(_Symbol, PERIOD_H1, 3), z.top, TimeCurrent() + 4 * 3600, z.bot, C'70,60,10');
   string tr = TriggerFor(z, t, cnt);
   if(tr == "") return;
   double failedLots = (d > 0) ? S.fBuy : S.fSell;
   double lots = NormVol(MathMax(InpMinLot, failedLots * InpReLotRatio));
   double ab = (g_recA - g_recB) * d;
   g_sig.on = true; g_sig.dir = d; g_sig.mod = "RE"; g_sig.trig = tr; g_sig.score = 0;
   g_sig.tags = StringFormat("A %.2f B %.2f C %.2f", g_recA, g_recB, g_recC);
   g_sig.top = z.top; g_sig.bot = z.bot; g_sig.erl = g_recA;
   g_sig.failTf = PERIOD_H1; g_sig.failAtr = atr; g_sig.failLvl = g_recB;
   g_sig.fixedLots = lots;
   g_sig.tp1P = g_recB + d * InpReTP1Fib * ab;
   g_sig.tp2P = g_recB + d * InpReTP2Fib * ab;
   g_sig.zt = 0; g_sig.ztf = 0;
   g_sig.until = TimeCurrent() + InpSignalBars * PeriodSeconds(PERIOD_M5); g_sig.note = "";
   Print(StringFormat("RE-ENTRY %s signal: %s in fib zone %.2f-%.2f | TP1 %.2f TP2 %.2f runner to A %.2f",
                      DirStr(d), tr, z.bot, z.top, g_sig.tp1P, g_sig.tp2P, g_recA));
  }

double OpenHedge(const int dir, const double lots, const string cmt)
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = MathMin(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), 50.0);
   double left = NormVol(lots), done = 0.0;
   trade.SetExpertMagicNumber((ulong)InpHedgeMagic);
   for(int g = 0; g < 50 && left >= vmin - 1e-9; g++)
     {
      double v = NormVol(MathMin(left, vmax));
      if(v < vmin) break;
      bool ok = (dir > 0) ? trade.Buy(v, _Symbol, 0.0, 0.0, 0.0, cmt) : trade.Sell(v, _Symbol, 0.0, 0.0, 0.0, cmt);
      if(!ok) { Print(cmt, " failed: ", trade.ResultRetcodeDescription()); break; }
      left -= v; done += v;
     }
   return done;
  }

// staged hedge: ratio 1 at the fail, ratio 2 after H1 confirmation, DCA (not in chop / news), lot cap
void ManageHedge()
  {
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double net  = S.fBuy - S.fSell;
   double hNet = S.hBuy - S.hSell;
   double cover;
   if(net * hNet > 0.0) { net += hNet; cover = 0.0; }
   else cover = MathAbs(hNet);
   double absNet = MathAbs(net);
   if(absNet < vmin) return;
   if(g_turn) return;                                     // trend came back: no new hedge unless it fails
   if(TimeCurrent() - g_lastBank < InpHedgeCooldownMin * 60) return;
   if(!SpreadOK()) return;

   int    hDir = (net > 0) ? -1 : 1;
   double cur  = cover / absNet;
   double base = g_stage2 ? InpHedgeRatio : InpHedgeRatio1;
   double target;
   string why;
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol, tk)) return;

   if(cover < vmin) { target = base; why = "HEDGE ON"; }
   else if(cur < base - 0.05) { target = base; why = g_stage2 ? "HEDGE STAGE 2" : "HEDGE TOP-UP"; }
   else
     {
      if(!g_stage2) return;
      if(InpUseChop && g_chop) return;
      string nn = "";
      if(NewsNow(nn)) return;
      double step = ATRof(PERIOD_H1) * InpHedgeStepATR;
      if(step <= 0.0) return;
      bool moved = (net > 0) ? (tk.bid <= S.hLastPrice - step) : (tk.ask >= S.hLastPrice + step);
      if(!moved || cur >= InpHedgeMaxRatio - 1e-6) return;
      target = MathMin(InpHedgeMaxRatio, cur + InpHedgeAddRatio);
      why = "HEDGE DCA";
     }
   double add = NormVol(absNet * target - cover);
   double room = NormVol(InpMaxHedgeLots - (S.hBuy + S.hSell));
   if(add > room) add = room;
   if(add < vmin) return;
   double done = OpenHedge(hDir, add, "SMC " + why);
   if(done > 0.0)
      Notify(StringFormat("%s: %s %.2f lots (failed net %.2f, cover %.0f%% -> %.0f%%)", why, DirStr(hDir),
                          done, absNet, cur * 100.0, (cover + done) / absNet * 100.0));
  }

// banked hedge profit cuts the worst failed trade: loss closed <= budget, so the pair is always >= 0
void NetCut(double budget)
  {
   if(!InpNetting || budget <= 0.0) return;
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double used = 0.0, lots = 0.0;
   for(int pass = 0; pass < 5 && budget > 0.0; pass++)
     {
      ulong w = 0; double wpl = 0.0, wv = 0.0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(!IsOwn(t) || GVGet("FAIL", t, 0.0) <= 0.0) continue;
         double pl = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
         if(pl < wpl) { wpl = pl; w = t; wv = PositionGetDouble(POSITION_VOLUME); }
        }
      if(w == 0 || wv <= 0.0) break;
      double lpl = -wpl / wv;                               // loss per lot
      if(lpl <= 0.0) break;
      double x = NormVol(MathMin(wv, budget / lpl));
      if(x < vmin) break;
      bool full = (x >= wv - 1e-9);
      if(!full && wv - x < vmin)
        {
         if(wv * lpl <= budget) { x = wv; full = true; }
         else x = NormVol(wv - vmin);
        }
      if(x < vmin) break;
      bool ok = full ? trade.PositionClose(w, InpDeviationPts) : trade.PositionClosePartial(w, x, InpDeviationPts);
      if(!ok) break;
      budget -= x * lpl; used += x * lpl; lots += x;
     }
   if(lots > 0.0) Notify(StringFormat("LOSS NETTING: %.2f failed lots closed (-$%.0f) paid by banked hedge profit", lots, used));
  }

void BankHedge(const string why)
  {
   double hp = S.hPL;
   if(hp <= 0.0) return;
   CloseMagic(InpHedgeMagic, false);
   g_lastBank = TimeCurrent();
   g_hedgePeak = 0.0; g_hedgeLock = 0.0;
   Notify(StringFormat("Hedge banked +$%.0f (%s)", hp, why));
   NetCut(hp * InpNetUsePct / 100.0);
  }

bool HedgeBank()
  {
   if(S.hCount == 0) { g_hedgePeak = 0.0; g_hedgeLock = 0.0; return false; }
   if(g_cycOn) return false;
   if(S.hPL > g_hedgePeak) g_hedgePeak = S.hPL;
   int hDir = (S.hBuy - S.hSell > 0) ? 1 : -1;
   int ts   = TrendScore(hDir);
   double gp   = (ts > 0) ? InpBankGiveTrendPct : (ts < 0 ? InpBankGiveAgainstPct : InpBankGiveNeutralPct);
   double give = MathMax(InpBankMinGiveUSD, g_hedgePeak * gp / 100.0);
   g_hedgeLock = (g_hedgePeak >= InpBankStartUSD) ? g_hedgePeak - give : 0.0;
   bool trailHit = g_hedgePeak >= InpBankStartUSD && S.hPL <= g_hedgeLock && S.hPL > 0.0;
   bool flipHit  = InpBankOnFlip && ts < 0 && S.hPL >= InpBankStartUSD * 0.5;
   bool keyHit   = false;
   if(InpBankAtKeyLevel && InpUseKeyLevels && S.hPL >= InpBankStartUSD * 0.5)
     {
      MqlTick tk;
      if(SymbolInfoTick(_Symbol, tk))
         keyHit = KeyAheadDist(hDir, hDir > 0 ? tk.bid : tk.ask) <= 0.1 * ATRof(PERIOD_H1);
     }
   if(!trailHit && !flipHit && !keyHit) return false;
   BankHedge(trailHit ? "trend-aware trailing" : (flipHit ? "trend back to the main side" : "key level reached"));
   return true;
  }

void UpdateRealized()
  {
   if(g_cycleStart == 0)
     {
      datetime oldest = 0;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
         long mg = PositionGetInteger(POSITION_MAGIC);
         if(mg != InpMagic && mg != InpHedgeMagic) continue;
         datetime ot = (datetime)PositionGetInteger(POSITION_TIME);
         if(oldest == 0 || ot < oldest) oldest = ot;
        }
      if(oldest == 0) return;
      g_cycleStart = oldest;
      if(!MQLInfoInteger(MQL_TESTER)) GlobalVariableSet(GVCyc(), (double)(long)g_cycleStart);
      g_lastHist = 0;
     }
   if(TimeCurrent() - g_lastHist < 5) return;
   g_lastHist = TimeCurrent();
   if(!HistorySelect(g_cycleStart, TimeCurrent() + 60)) return;
   double sum = 0.0;
   for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0 || HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol) continue;
      long mg = HistoryDealGetInteger(d, DEAL_MAGIC);
      if(mg != InpMagic && mg != InpHedgeMagic) continue;
      long e = HistoryDealGetInteger(d, DEAL_ENTRY);
      sum += HistoryDealGetDouble(d, DEAL_COMMISSION);
      if(e == DEAL_ENTRY_OUT || e == DEAL_ENTRY_INOUT || e == DEAL_ENTRY_OUT_BY)
         sum += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP);
     }
   g_realized = sum;
  }

void ResetCycle()
  {
   g_cycleStart = 0; g_realized = 0.0;
   g_cycOn = false; g_cycPeak = 0.0; g_cycLock = 0.0; g_cycPL = 0.0;
   if(!MQLInfoInteger(MQL_TESTER) && GlobalVariableCheck(GVCyc())) GlobalVariableDel(GVCyc());
  }

bool CycleExit()
  {
   bool recovery = (S.fCount > 0 || S.hCount > 0) && (S.anyLoss || g_cycOn);
   if(!recovery) { if(g_cycleStart != 0 || g_cycOn) ResetCycle(); return false; }
   UpdateRealized();
   g_cycPL = S.sPL + S.hPL + g_realized;
   if(!g_cycOn)
     {
      if(g_cycPL < InpCycleStartUSD) return false;
      g_cycOn = true; g_cycPeak = g_cycPL;
      Notify(StringFormat("Recovery cycle in profit +$%.0f - cycle trailing ON", g_cycPL));
     }
   if(g_cycPL > g_cycPeak) g_cycPeak = g_cycPL;
   double netAll = (S.sBuy + S.hBuy) - (S.sSell + S.hSell);
   int ts = TrendScore(netAll > 0 ? 1 : (netAll < 0 ? -1 : 0));
   double gp = (ts > 0) ? InpCycleGiveTrendPct : (ts < 0 ? InpCycleGiveAgainstPct : InpCycleGiveNeutralPct);
   double give = MathMax(InpCycleMinGiveUSD, g_cycPeak * gp / 100.0);
   g_cycLock = MathMax(InpCycleStartUSD * 0.5, g_cycPeak - give);
   if(g_cycPL <= 0.0) { g_cycOn = false; g_cycPeak = 0.0; g_cycLock = 0.0; Notify("Cycle fell below 0 before lock - waiting again"); return false; }
   if(g_cycPL > g_cycLock) return false;
   double booked = g_cycPL;
   CloseMagic(InpMagic, true);
   CloseMagic(InpHedgeMagic, true);
   Notify(StringFormat("RECOVERY CYCLE CLOSED IN PROFIT: about +$%.0f (peak +$%.0f)", booked, g_cycPeak));
   ResetCycle();
   ResetRec();
   return true;
  }

void CloseMagic(const long magic, const bool winnersFirst)
  {
   for(int pass = 0; pass < (winnersFirst ? 2 : 1); pass++)
      for(int i = PositionsTotal() - 1; i >= 0; i--)
        {
         ulong t = PositionGetTicket(i);
         if(t == 0 || PositionGetString(POSITION_SYMBOL) != _Symbol || PositionGetInteger(POSITION_MAGIC) != magic) continue;
         if(winnersFirst && pass == 0 && PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP) <= 0.0) continue;
         if(!trade.PositionClose(t, InpDeviationPts)) Print("Close failed #", t, ": ", trade.ResultRetcodeDescription());
        }
  }

//+------------------------------------------------------------------+
//| JOURNAL: win %, fail %, net $ per module / trigger / score        |
//+------------------------------------------------------------------+
string JKey(const string tag, const string f) { return StringFormat("SMC%I64d_J_%s_%s", InpMagic, tag, f); }
double JGet(const string tag, const string f) { string k = JKey(tag, f); return GlobalVariableCheck(k) ? GlobalVariableGet(k) : 0.0; }

void JAdd(const string tag, const double net, const bool failed)
  {
   GlobalVariableSet(JKey(tag, "N"), JGet(tag, "N") + 1.0);
   if(net > 0.0) GlobalVariableSet(JKey(tag, "W"), JGet(tag, "W") + 1.0);
   if(failed)    GlobalVariableSet(JKey(tag, "F"), JGet(tag, "F") + 1.0);
   GlobalVariableSet(JKey(tag, "P"), JGet(tag, "P") + net);
  }

string JLine(const string tag, const string label)
  {
   double n = JGet(tag, "N");
   if(n <= 0.0) return "";
   return StringFormat("%s %d (win %.0f%% fail %.0f%% $%+.0f)  ", label, (int)n,
                       JGet(tag, "W") / n * 100.0, JGet(tag, "F") / n * 100.0, JGet(tag, "P"));
  }

void JournalClose(const long pos)
  {
   if(!HistorySelectByPosition(pos)) return;
   double net = 0.0;
   string cmt = "";
   int dir = 0;
   for(int i = 0; i < HistoryDealsTotal(); i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0) continue;
      net += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP) + HistoryDealGetDouble(d, DEAL_COMMISSION);
      if(HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN)
        {
         cmt = HistoryDealGetString(d, DEAL_COMMENT);
         dir = (HistoryDealGetInteger(d, DEAL_TYPE) == DEAL_TYPE_BUY) ? 1 : -1;
        }
     }
   string p[];
   int k = StringSplit(cmt, ' ', p);
   string mod = (k > 1) ? p[1] : "?";
   string trg = (k > 3) ? p[3] : "?";
   string sc  = (k > 4) ? p[4] : "s?";
   bool evf = GVGet("EVF", (ulong)pos, 0.0) > 0.0;
   JAdd("M_" + mod, net, evf);
   JAdd("T_" + trg, net, evf);
   JAdd("S_" + sc, net, evf);
   if(!evf && net > 0.0 && g_streak > 0) { g_streak = 0; GVNamedSet("ST", 0.0); g_pauseUntil = 0; GVNamedSet("PU", 0.0); }
   Print(StringFormat("JOURNAL #%I64d %s %s %s %s %s net $%.2f", pos, mod, dir > 0 ? "BUY" : "SELL", trg, sc, evf ? "FAILED-RECOVERED" : "OK", net));
   if(!InpJournalCSV) return;
   string fn = "SMC_Journal_" + IntegerToString(InpMagic) + ".csv";
   int h = FileOpen(fn, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_SHARE_READ, ',');
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) == 0) FileWrite(h, "close_time", "position", "module", "side", "trigger", "score", "status", "net_usd");
   FileSeek(h, 0, SEEK_END);
   FileWrite(h, TimeToString(TimeCurrent()), (string)pos, mod, dir > 0 ? "BUY" : "SELL", trg, sc, evf ? "FAILED" : "OK", DoubleToString(net, 2));
   FileClose(h);
  }

string JournalModules()
  {
   string m[7] = {"Z15", "Z60", "AS", "BO1", "BO4", "PO3", "RE"};
   string s = "";
   for(int i = 0; i < 7; i++) s += JLine("M_" + m[i], m[i]);
   return s;
  }
string JournalTriggers()
  {
   string t[9] = {"PIN", "ENG", "WICKS", "CHOCH", "LIM", "BO", "CT", "RT", "PO3"};
   string s = "";
   for(int i = 0; i < 9; i++) s += JLine("T_" + t[i], t[i]);
   return s;
  }
string JournalScores()
  {
   string s = "";
   for(int i = 0; i <= 9; i++) s += JLine("S_s" + IntegerToString(i), "s" + IntegerToString(i));
   return s;
  }

void JournalReport()
  {
   Print("==== SMC JOURNAL (all time) ====");
   Print("Modules : ", JournalModules());
   Print("Triggers: ", JournalTriggers());
   Print("Scores  : ", JournalScores());
  }

//+------------------------------------------------------------------+
//| Panel + drawings                                                  |
//+------------------------------------------------------------------+
void Panel()
  {
   if(!InpShowPanel || MQLInfoInteger(MQL_OPTIMIZATION)) return;

   if(InpUseKeyLevels)
     {
      HLine(PFX + "PDH", g_pdh, clrSteelBlue); HLine(PFX + "PDL", g_pdl, clrSteelBlue);
      HLine(PFX + "PWH", g_pwh, clrMediumPurple); HLine(PFX + "PWL", g_pwl, clrMediumPurple);
     }
   if(InpUseBreakout)
     {
      HLine(PFX + "H1HI", g_h1Hi, clrDodgerBlue); HLine(PFX + "H1LO", g_h1Lo, clrDodgerBlue);
      HLine(PFX + "H4HI", g_h4Hi, clrOrange);     HLine(PFX + "H4LO", g_h4Lo, clrOrange);
     }
   if(InpUsePO3 && g_po3Open > 0.0 && g_po3Day > 0)
     {
      HLine(PFX + "D1OPEN", g_po3Open, clrSilver);
      datetime e = g_po3Day + PeriodSeconds(PERIOD_D1);
      double a = InpPO3MinDepthATR * g_po3Atr, b = InpPO3MaxDepthATR * g_po3Atr;
      if(g_po3Bias > 0)      Rect(PFX + "PO3Z", g_po3Day, g_po3Open - a, e, g_po3Open - b, C'20,70,35');
      else if(g_po3Bias < 0) Rect(PFX + "PO3Z", g_po3Day, g_po3Open + a, e, g_po3Open + b, C'80,25,25');
      else ObjectDelete(0, PFX + "PO3Z");
     }
   if(g_recDir != 0)
     {
      HLine(PFX + "RECA", g_recA, clrGold, STYLE_DASH);
      HLine(PFX + "RECB", g_recB, clrRed, STYLE_DASH);
      HLine(PFX + "RECC", g_turn ? g_recC : 0.0, clrLime, STYLE_DASH);
      if(!g_turn) ObjectDelete(0, PFX + "RECZ");
     }

   double rsi = Buf(g_hRSI);
   int b = Bias();
   string s = "==== GOLD SMC CONFLUENCE v1.01 ====\n";
   s += StringFormat("Bias: %s | H4 %s %s/%s | D1 %s | Daily RSI %.0f%s\n", b > 0 ? "BUY" : (b < 0 ? "SELL" : "NONE"),
                     TrendStr(g_st[2].trend), g_st[2].hiLbl, g_st[2].loLbl, TrendStr(g_st[3].trend), rsi,
                     g_biasWhy != "" ? " (" + g_biasWhy + ")" : "");
   s += StringFormat("H1 %s %s/%s | M15 %s | ATR M15 %.2f H1 %.2f | KZ %s | DXY %s\n",
                     TrendStr(g_st[1].trend), g_st[1].hiLbl, g_st[1].loLbl, TrendStr(g_st[0].trend),
                     ATRof(PERIOD_M15), ATRof(PERIOD_H1), InKillzone() ? "YES" : "no",
                     g_dxy == "" ? "off" : g_dxy + " " + TrendStr(DxyTrend()));
   string nn = "";
   bool news = NewsNow(nn);
   s += StringFormat("Chop: %s (%d/%d votes %s) | News: %s\n", g_chop ? "YES - no new trades" : "no", g_chopVotes, InpChopVotes,
                     g_chopWhy, news ? "BLOCK " + nn : (InpUseNews ? "clear" : "off"));
   s += StringFormat("Zones M15 %d H1 %d | %s\n", ArraySize(g_z15), ArraySize(g_z60), g_zStatus);
   if(g_sig.on) s += StringFormat("SIGNAL %s %s %s s%d | %s\n", g_sig.mod, DirStr(g_sig.dir), g_sig.trig, g_sig.score, g_sig.note);
   string arms = "";
   for(int i = 0; i < 4; i++)
      if(g_arm[i].on) arms += StringFormat("%s %s %.2f (%s) ", i < 2 ? "H1" : "H4", DirStr(g_arm[i].dir), g_arm[i].level, g_arm[i].ready ? "ready" : "wait");
   s += StringFormat("Asia: %s | PO3: %s | BO: %s\n", InpUseAsia ? g_asStatus : "off", InpUsePO3 ? g_po3Status : "off",
                     InpUseBreakout ? (arms == "" ? "none armed" : arms) : "off");
   s += StringFormat("Key: PDH %.2f PDL %.2f | PWH %.2f PWL %.2f | round $%.0f\n", g_pdh, g_pdl, g_pwh, g_pwl, InpRoundStep);
   double a100 = Buf(g_hA100);
   s += StringFormat("Lot: %s %.2f%% | vol ratio %.2f | fail streak %d | trades today %d/%d | cycles today %d/%d\n",
                     InpUseRiskLot ? "risk" : "fixed", InpRiskPct, a100 > 0.0 ? ATRof(PERIOD_H1) / a100 : 0.0, g_streak,
                     g_tradesToday, InpMaxTradesDay, g_cyclesToday, InpMaxCyclesDay);
   s += StringFormat("Trades: %d | BUY %.2f SELL %.2f | P/L $%.0f | failed %d (B %.2f S %.2f)\n",
                     S.sCount, S.sBuy, S.sSell, S.sPL, S.fCount, S.fBuy, S.fSell);
   s += StringFormat("Hedge: %d | BUY %.2f SELL %.2f | P/L $%.0f%s\n", S.hCount, S.hBuy, S.hSell, S.hPL,
                     g_hedgeLock > 0.0 ? StringFormat(" | lock +$%.0f", g_hedgeLock) : "");
   if(g_recDir != 0)
      s += StringFormat("Recovery %s: A %.2f B %.2f%s | hedge stage %d | re-entries %d/%d\n", DirStr(g_recDir), g_recA, g_recB,
                        g_turn ? StringFormat(" C %.2f TREND BACK", g_recC) : "", g_stage2 ? 2 : 1, g_reCount, InpMaxReEntries);
   if(S.fCount > 0 || S.hCount > 0)
      s += StringFormat("CYCLE: $%.0f (floating $%.0f + closed $%.0f)%s\n", g_cycPL, S.sPL + S.hPL, g_realized,
                        g_cycOn ? StringFormat(" | peak +$%.0f lock +$%.0f", g_cycPeak, g_cycLock) : StringFormat(" | trail at +$%.0f", InpCycleStartUSD));
   string jm = JournalModules(), jt = JournalTriggers();
   if(jm != "") s += "Journal: " + jm + "\n";
   if(jt != "") s += "Triggers: " + jt + "\n";
   s += "Exits: TP1 / TP2 / runner, BE + trailing on server, recovery closes only in profit";
   Comment(s);
  }
//+------------------------------------------------------------------+
