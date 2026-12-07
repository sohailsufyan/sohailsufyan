//+------------------------------------------------------------------+
//|                                            SMCTrendHedgeEA.mq5   |
//|   Gold + BTC | SMC multi-strategy scalping + swing | hedge mgr   |
//+------------------------------------------------------------------+
//
// OVERVIEW (attach one copy on an XAUUSD chart and one on a BTCUSD chart;
//           the EA reads its own symbol and picks the Gold or BTC settings)
//
//  ENGINES
//   Scalp : bias H4 + H1 structure, setup zones H1, micro structure M5,
//           entry confirmation on the closed M1 candle.      magic = Magic
//   Swing : bias D1 + H4 structure, setup zones H4, micro structure H1,
//           entry confirmation on the closed H1 candle.      magic = Magic+1
//
//  BIAS (market structure, fractal swings 2 bars each side, closed bars only)
//   last swing high > previous AND last swing low > previous  -> BULLISH (HH+HL)
//   last swing high < previous AND last swing low < previous  -> BEARISH (LH+LL)
//   close back through the last HL / LH (CHoCH)               -> NEUTRAL
//   Normal entries only in the bias direction of the lower bias TF, and never
//   against the higher bias TF. Both agree = STRONG bias.
//   v1.13 aggressive (InpAggressive): more trades - 1C enters on the first
//   tap, SESS/CCT/LQB may also trade when the trend is NEUTRAL (never against
//   it), SBO body 0.2 ATR, session levels kept 3 days. Easier 5X: score
//   InpHPMinScore (4), WEAK bias too with 2 setups + score 6 (InpHPWeakBias);
//   for win rate 5X then also needs the micro trend and the dollar on side.
//   v1.12: 5 more strategies from the standalone EAs, each its own tag and
//   ON/OFF input (switch off any tag that loses in the tester/journal):
//   1C (1-Candle: fresh BOS -> engulfed candle zone -> first tap + confirm),
//   SESS (untested Asia/London/NY high/low sweep, scalp), ORB (8:00 NY
//   15-min box break + retest, scalp), CCT (H4 direction candle -> M15 wick
//   rectangle -> M1 close-out, scalp), LQB (external range sweep -> untouched
//   liquidity block tap, scalp), SBO (first close through a fresh swing,
//   both engines). No SL/TP: they use the same hedge / recovery as the rest.
//   v1.11: Gold high probability needs 1 setup (not 2) + strong bias + score
//   5. Recovery pairing closes the hedge (profit) part first and the loser
//   part only after that fill, so a pairing never books a loss alone.
//   v1.09: DXY strength (broker DXY symbol or synthetic from 6 FX pairs, H1
//   EMA 20/50). Confluence only, never blocks a trade: dollar in favour adds
//   score and tag "DXY"; a strong dollar against the trade removes 5X.
//   v1.07/1.10: also ETHUSD and US Oil (USOUSD / WTI / XTI / OIL), each with
//   its own hedge $ and max spread inputs like Gold and BTC. Oil uses the
//   Friday close window like Gold.
//   v1.06: if the bias TFs conflict or are NEUTRAL (volatile market, CHoCH)
//   the faster trend is followed: scalp M5, swing H1 ("FAST TREND").
//   High probability (5X) always needs both bias TFs to agree.
//   An entry bar is never skipped: if a booking used that tick, the entry
//   check runs on the next tick.
//
//  STRATEGIES (any one valid setup = trade immediately, one order per candle)
//   SWEEP  liquidity sweep (wick through swing low/high, close back inside)
//          + displacement + MSS, entry on the retracement (+FVG if inside one)
//   OB     origin order block (last opposite candle before the displacement
//          that caused a BOS, not broken since), price tapping it
//   FVG    unfilled fair value gap, price retracing into it
//   FIB/OTE pullback 0.5-0.618 (golden) or 0.618-0.786 (OTE) of the last leg
//   BRK    real breakout (strong close + acceptance) then retest of the level
//   3C     3-candle sequence (continuation or reversal) at a zone or in trend
//   SD/VP  reaction at a key level (Y/6M/3M/M/W/3D/D H-L-O-C) or volume
//          profile POC/HVN (tick volume)
//   EMA    fast scalp: EMA 9>21>50 stack, pullback to EMA9, close back with trend
//   Confirmation candles: engulfing, rejection wick, 3-candle sequence.
//   HIGH PROBABILITY (lot x HighProbMult): strong bias, at least 2 strategies,
//   and 5+ confluences (strategies, EMA200 side, key level, HVN/POC,
//   RSI divergence, volume spike, fresh OB, OTE).
//   Normal entries are skipped when a big key level (W or larger) sits just
//   ahead, unless the setup is a breakout-retest.
//
//  EXITS (no SL, no TP on the server; positions are only closed in profit)
//   * smart trailing per position: ATR based, wide when the bias favours the
//     trade, tight when neutral/against; swing also trails behind H1 swings
//   * scalp books at the next liquidity / key level / HVN, on an opposite
//     confirmation candle, on M5 structure turning, or when the bias flips
//   * group exit per engine: once buys+sells together are in profit the group
//     profit is trailed and the whole engine basket closes in profit
//   * every booked winner pays down part of the worst loser (pairing) so the
//     combined close is still net positive
//   * Gold: Friday from 21:00 server time profitable positions are booked and
//     no new entries are opened
//
//  HEDGE / RECOVERY (hedge lot = same lot as the protected order)
//   Scalp: price InpGoldHedgeUSD / InpBTCHedgeUSD against the order -> hedge.
//   Swing: H1 close beyond the last H4 swing low (buy) / high (sell) -> hedge.
//   v1.05: no lock. Once a loss is hedged both sides are open and the EA
//   follows whichever way the trend goes: a setup on either side is taken.
//   It never adds on a side whose unhedged order is against it (no averaging).
//   The hedge trails smart (wider with the trend) and tight (trend weak or
//   against), books on reversal; part of each booking pays down the loser
//   (pairing); the loser itself trails out once back in profit; group exit
//   closes everything when the basket net is in profit.
//   v1.04: a hedge is not booked at the first target - it trails tight and
//   rides the move. When the market turns and the hedge is booked in profit,
//   one re-entry in the original order's direction is allowed (15 min scalp /
//   4 h swing) as soon as a setup appears, comment "TRAP".
//   Trap: if price comes back and the trend resumes for the original order,
//   the hedge is closed near breakeven (max ~spread cost) and one re-entry in
//   the trend is allowed for 15 min (scalp) / 4 h (swing), comment "TRAP".
//   Never a hedge of a hedge. Unlock: when the bias still favours the original
//   and a confirmation candle appears, the hedge is closed in profit (scalp
//   also pairs it with part of the original). A new hedge for the same order
//   needs a fresh move from the unlock price.
//
//  PROTECTION
//   Legs = max open orders (hedges included; room is kept for hedges).
//   Max DD % of balance -> close everything and stop until the EA is reloaded
//   (this is the ONLY path that can realise a loss; 0 = off).
//
//  RISK WARNING
//   No stop-loss + hedging + averaging means the loss is NOT capped unless
//   Max DD is set. 3 lots (15 lots high-probability) needs a large account.
//   Hedging account required. Test on demo / Strategy Tester first.
//   Nothing here guarantees profit.
//+------------------------------------------------------------------+
#property copyright "SMCTrendHedgeEA"
#property version   "1.13"
#property description "Gold / BTC / ETH / US Oil: SMC multi-strategy scalping (M1) + swing (H1), same-lot hedge, smart recovery, profit-only exits."

#include <Trade/Trade.mqh>

//--- inputs
input group "Main"
input long   InpMagic          = 770100;  // Magic number (scalp = Magic, swing = Magic+1)
input double InpLot            = 3.00;    // Lot (every order)
input int    InpLegs           = 20;      // Legs: max open orders (hedges included)
input double InpHighProbMult   = 5.0;     // High-probability lot multiplier

input group "Hedge"
input double InpGoldHedgeUSD   = 3.0;     // Gold: scalp hedge after this $ move against
input double InpBTCHedgeUSD    = 100.0;   // BTC: scalp hedge after this $ move against
input double InpETHHedgeUSD    = 5.0;     // ETH: scalp hedge after this $ move against
input double InpOilHedgeUSD    = 0.10;    // US Oil: scalp hedge after this $ move against

input group "Protection"
input double InpMaxDDPercent   = 30.0;    // Max DD % -> close all + stop (0 = off)
input double InpGoldMaxSpread  = 0.50;    // Gold: max spread ($ price)
input double InpBTCMaxSpread   = 30.0;    // BTC: max spread ($ price)
input double InpETHMaxSpread   = 3.0;     // ETH: max spread ($ price)
input double InpOilMaxSpread   = 0.10;    // US Oil: max spread ($ price)
input int    InpSlippagePoints = 50;      // Slippage (points)

input group "New strategies (v1.12)"
input bool   InpUse1C          = true;    // 1C: 1-Candle engulfed zone
input bool   InpUseSESS        = true;    // SESS: untested session high/low sweep (scalp)
input bool   InpUseORB         = true;    // ORB: 8:00 NY opening range break + retest (scalp)
input bool   InpUseCCT         = true;    // CCT: H4 candle + M15 rectangle + M1 close (scalp)
input bool   InpUseLQB         = true;    // LQB: liquidity block after range sweep (scalp)
input bool   InpUseSBO         = true;    // SBO: swing breakout (both engines)
input int    InpORBHour        = 15;      // ORB: 8:00 AM New York in server time (hour)
input int    InpORBMinute      = 0;       // ORB: minute

input group "Aggressive (v1.13)"
input bool   InpAggressive     = true;    // More trades (1C instant, reversals in NEUTRAL trend)
input int    InpHPMinScore     = 4;       // High probability: minimum score (old 5)
input bool   InpHPWeakBias     = true;    // High probability also on WEAK bias (2 setups + score+2)

input group "Display"
input bool   InpShowDashboard  = true;    // Dashboard + chart levels

//--- fixed settings
#define ENG_SCALP      0
#define ENG_SWING      1
#define KL_MAX         28
#define RECOVERY_SHARE 0.70   // part of a booked profit used to pay down losers
#define DASH_LINES     19

//+------------------------------------------------------------------+
//| Timeframe analyzer: structure, bias, OB, FVG, leg, EQ, sweep...  |
//| r[0] is always the last CLOSED bar of the timeframe.             |
//+------------------------------------------------------------------+
class CTFAnalyzer
  {
public:
   ENUM_TIMEFRAMES   tf;
   int               hATR;
   int               hEMA;
   datetime          lastBar;
   MqlRates          r[];
   int               n;
   double            atr;
   double            ema200;
   double            swHi[];
   int               swHiIdx[];
   int               nHi;
   double            swLo[];
   int               swLoIdx[];
   int               nLo;
   int               bias;
   // index 0 = bullish, 1 = bearish
   bool              obOk[2];
   double            obTop[2];
   double            obBot[2];
   bool              obFresh[2];
   datetime          obTime[2];
   bool              fvgOk[2];
   double            fvgTop[2];
   double            fvgBot[2];
   datetime          fvgTime[2];
   bool              legOk[2];
   double            legA[2];      // bull: leg low  | bear: leg high
   double            legB[2];      // bull: leg high | bear: leg low
   datetime          legTA[2];
   datetime          legTB[2];
   bool              eqOk[2];      // 0 = equal lows, 1 = equal highs
   double            eqLvl[2];
   bool              swpOk[2];
   double            swpExt[2];    // bull: sweep low  | bear: sweep high
   double            swpPost[2];   // bull: high after | bear: low after
   bool              brkOk[2];
   double            brkLvl[2];
   double            poc;
   double            hvn[];
   int               nHvn;

                     CTFAnalyzer(void);
   bool              Init(const ENUM_TIMEFRAMES t);
   void              Release(void);
   bool              Update(void);

private:
   void              Swings(void);
   void              CalcBias(void);
   void              FindOB(void);
   void              FindFVG(void);
   void              FindLeg(void);
   void              FindEQ(void);
   void              FindSweep(void);
   void              FindBreakout(void);
   void              Profile(void);
  };

CTFAnalyzer::CTFAnalyzer(void)
  {
   tf = PERIOD_CURRENT; hATR = INVALID_HANDLE; hEMA = INVALID_HANDLE;
   lastBar = 0; n = 0; atr = 0; ema200 = 0; nHi = 0; nLo = 0; bias = 0;
   poc = 0; nHvn = 0;
   for(int k = 0; k < 2; k++)
     {
      obOk[k] = false; fvgOk[k] = false; legOk[k] = false; eqOk[k] = false;
      swpOk[k] = false; brkOk[k] = false; obFresh[k] = false;
      obTop[k] = 0; obBot[k] = 0; obTime[k] = 0; fvgTop[k] = 0; fvgBot[k] = 0; fvgTime[k] = 0;
      legA[k] = 0; legB[k] = 0; legTA[k] = 0; legTB[k] = 0; eqLvl[k] = 0;
      swpExt[k] = 0; swpPost[k] = 0; brkLvl[k] = 0;
     }
  }

bool CTFAnalyzer::Init(const ENUM_TIMEFRAMES t)
  {
   tf   = t;
   hATR = iATR(_Symbol, tf, 14);
   hEMA = iMA(_Symbol, tf, 200, 0, MODE_EMA, PRICE_CLOSE);
   ArraySetAsSeries(r, true);
   return (hATR != INVALID_HANDLE && hEMA != INVALID_HANDLE);
  }

void CTFAnalyzer::Release(void)
  {
   if(hATR != INVALID_HANDLE) IndicatorRelease(hATR);
   if(hEMA != INVALID_HANDLE) IndicatorRelease(hEMA);
   hATR = INVALID_HANDLE; hEMA = INVALID_HANDLE;
  }

// Recalculates once per new closed bar. Returns true when recalculated.
bool CTFAnalyzer::Update(void)
  {
   datetime t = iTime(_Symbol, tf, 1);
   if(t == 0 || t == lastBar) return false;
   int got = CopyRates(_Symbol, tf, 1, 300, r);
   if(got < 40) return false;
   n = got;
   double b[];
   ArraySetAsSeries(b, true);
   if(CopyBuffer(hATR, 0, 1, 1, b) < 1) return false;
   atr = b[0];
   if(CopyBuffer(hEMA, 0, 1, 1, b) < 1) return false;
   ema200 = b[0];
   if(atr <= 0.0) return false;
   lastBar = t;
   Swings();
   CalcBias();
   FindOB();
   FindFVG();
   FindLeg();
   FindEQ();
   FindSweep();
   FindBreakout();
   Profile();
   return true;
  }

// Fractal swings, newest first (index = bar index in r[]).
void CTFAnalyzer::Swings(void)
  {
   nHi = 0; nLo = 0;
   ArrayResize(swHi, 30); ArrayResize(swHiIdx, 30);
   ArrayResize(swLo, 30); ArrayResize(swLoIdx, 30);
   for(int i = 2; i < n - 2; i++)
     {
      if(nHi < 30 && r[i].high > r[i-1].high && r[i].high > r[i-2].high &&
         r[i].high >= r[i+1].high && r[i].high >= r[i+2].high)
        { swHi[nHi] = r[i].high; swHiIdx[nHi] = i; nHi++; }
      if(nLo < 30 && r[i].low < r[i-1].low && r[i].low < r[i-2].low &&
         r[i].low <= r[i+1].low && r[i].low <= r[i+2].low)
        { swLo[nLo] = r[i].low; swLoIdx[nLo] = i; nLo++; }
      if(nHi >= 30 && nLo >= 30) break;
     }
  }

void CTFAnalyzer::CalcBias(void)
  {
   bias = 0;
   if(nHi < 2 || nLo < 2) return;
   double c   = r[0].close;
   bool   upS = (swHi[0] > swHi[1] && swLo[0] > swLo[1]);
   bool   dnS = (swHi[0] < swHi[1] && swLo[0] < swLo[1]);
   if(upS)      bias = (c < swLo[0]) ? 0 : 1;   // CHoCH below the last HL -> neutral
   else if(dnS) bias = (c > swHi[0]) ? 0 : -1;  // CHoCH above the last LH -> neutral
   else
     {
      if(swLo[0] > swLo[1] && c > swHi[0])      bias = 1;   // HL then break of the high
      else if(swHi[0] < swHi[1] && c < swLo[0]) bias = -1;  // LH then break of the low
     }
  }

// Origin order block: last opposite candle before a displacement that broke a swing.
void CTFAnalyzer::FindOB(void)
  {
   obOk[0] = false; obOk[1] = false;
   //--- bullish
   for(int s = 0; s < nHi && s < 8 && !obOk[0]; s++)
     {
      double lvl = swHi[s];
      int    idx = swHiIdx[s];
      int    j   = -1;
      for(int m = idx - 1; m >= 0; m--)
         if(r[m].close > lvl) { j = m; break; }
      if(j < 0) continue;
      int o = j;
      for(int m = j; m <= idx; m++)
         if(r[m].low < r[o].low) o = m;
      int ob = -1;
      for(int m = o; m <= o + 3 && m < n; m++)
         if(r[m].close < r[m].open) { ob = m; break; }
      if(ob < 0) ob = o;
      bool disp = ((r[j].close - r[o].low) >= 1.5 * atr);
      for(int m = j; m < o && !disp; m++)
         if(r[m].close - r[m].open >= 0.8 * atr) disp = true;
      if(!disp) continue;
      double top = r[ob].high, bot = r[ob].low;
      bool broken = false, touched = false;
      for(int m = j - 1; m >= 0; m--)
        {
         if(r[m].close < bot) { broken = true; break; }
         if(r[m].low <= top) touched = true;
        }
      if(broken) continue;
      obOk[0] = true; obTop[0] = top; obBot[0] = bot; obFresh[0] = !touched; obTime[0] = r[ob].time;
     }
   //--- bearish
   for(int s = 0; s < nLo && s < 8 && !obOk[1]; s++)
     {
      double lvl = swLo[s];
      int    idx = swLoIdx[s];
      int    j   = -1;
      for(int m = idx - 1; m >= 0; m--)
         if(r[m].close < lvl) { j = m; break; }
      if(j < 0) continue;
      int o = j;
      for(int m = j; m <= idx; m++)
         if(r[m].high > r[o].high) o = m;
      int ob = -1;
      for(int m = o; m <= o + 3 && m < n; m++)
         if(r[m].close > r[m].open) { ob = m; break; }
      if(ob < 0) ob = o;
      bool disp = ((r[o].high - r[j].close) >= 1.5 * atr);
      for(int m = j; m < o && !disp; m++)
         if(r[m].open - r[m].close >= 0.8 * atr) disp = true;
      if(!disp) continue;
      double top = r[ob].high, bot = r[ob].low;
      bool broken = false, touched = false;
      for(int m = j - 1; m >= 0; m--)
        {
         if(r[m].close > top) { broken = true; break; }
         if(r[m].high >= bot) touched = true;
        }
      if(broken) continue;
      obOk[1] = true; obTop[1] = top; obBot[1] = bot; obFresh[1] = !touched; obTime[1] = r[ob].time;
     }
  }

// Newest unfilled fair value gap (candle 1 = r[i+2], candle 3 = r[i]).
void CTFAnalyzer::FindFVG(void)
  {
   fvgOk[0] = false; fvgOk[1] = false;
   for(int i = 0; i + 2 < n && i < 60; i++)
     {
      if(!fvgOk[0] && r[i].low > r[i+2].high && (r[i].low - r[i+2].high) >= 0.1 * atr)
        {
         double top = r[i].low, bot = r[i+2].high;
         bool bad = false;
         for(int m = i - 1; m >= 0; m--)
            if(r[m].close < bot) { bad = true; break; }
         if(!bad) { fvgOk[0] = true; fvgTop[0] = top; fvgBot[0] = bot; fvgTime[0] = r[i+2].time; }
        }
      if(!fvgOk[1] && r[i].high < r[i+2].low && (r[i+2].low - r[i].high) >= 0.1 * atr)
        {
         double top = r[i+2].low, bot = r[i].high;
         bool bad = false;
         for(int m = i - 1; m >= 0; m--)
            if(r[m].close > top) { bad = true; break; }
         if(!bad) { fvgOk[1] = true; fvgTop[1] = top; fvgBot[1] = bot; fvgTime[1] = r[i+2].time; }
        }
      if(fvgOk[0] && fvgOk[1]) break;
     }
  }

// Last impulse leg for Fibonacci (bull: last swing low -> highest high after it).
void CTFAnalyzer::FindLeg(void)
  {
   legOk[0] = false; legOk[1] = false;
   if(nLo > 0)
     {
      int L = swLoIdx[0], h = -1;
      for(int m = 0; m < L; m++)
         if(h < 0 || r[m].high > r[h].high) h = m;
      if(h >= 0 && r[h].high - swLo[0] >= 1.5 * atr)
        { legOk[0] = true; legA[0] = swLo[0]; legB[0] = r[h].high; legTA[0] = r[L].time; legTB[0] = r[h].time; }
     }
   if(nHi > 0)
     {
      int H = swHiIdx[0], l = -1;
      for(int m = 0; m < H; m++)
         if(l < 0 || r[m].low < r[l].low) l = m;
      if(l >= 0 && swHi[0] - r[l].low >= 1.5 * atr)
        { legOk[1] = true; legA[1] = swHi[0]; legB[1] = r[l].low; legTA[1] = r[H].time; legTB[1] = r[l].time; }
     }
  }

// Equal lows / equal highs (liquidity pools).
void CTFAnalyzer::FindEQ(void)
  {
   eqOk[0] = false; eqOk[1] = false;
   double tol = 0.1 * atr;
   int cl = MathMin(nLo, 5), ch = MathMin(nHi, 5);
   for(int a = 0; a < cl && !eqOk[0]; a++)
      for(int b = a + 1; b < cl; b++)
         if(MathAbs(swLo[a] - swLo[b]) <= tol) { eqOk[0] = true; eqLvl[0] = MathMin(swLo[a], swLo[b]); break; }
   for(int a = 0; a < ch && !eqOk[1]; a++)
      for(int b = a + 1; b < ch; b++)
         if(MathAbs(swHi[a] - swHi[b]) <= tol) { eqOk[1] = true; eqLvl[1] = MathMax(swHi[a], swHi[b]); break; }
  }

// Liquidity sweep + displacement + MSS within the last 12 bars.
void CTFAnalyzer::FindSweep(void)
  {
   swpOk[0] = false; swpOk[1] = false;
   for(int i = 1; i < 12 && i < n && !swpOk[0]; i++)
     {
      double lvl = 0; bool has = false;
      for(int s = 0; s < nLo; s++) if(swLoIdx[s] > i + 2) { lvl = swLo[s]; has = true; break; }
      if(!has || !(r[i].low < lvl && r[i].close > lvl)) continue;
      double mss = 0; bool hm = false;
      for(int s = 0; s < nHi; s++) if(swHiIdx[s] > i) { mss = swHi[s]; hm = true; break; }
      if(!hm) continue;
      bool brk = false, disp = false, inval = false;
      double post = r[i].high;
      for(int m = i - 1; m >= 0; m--)
        {
         if(r[m].close < r[i].low) { inval = true; break; }
         if(r[m].close > mss) brk = true;
         if(r[m].close - r[m].open >= 0.6 * atr) disp = true;
         post = MathMax(post, r[m].high);
        }
      if(inval || !brk || !disp) continue;
      swpOk[0] = true; swpExt[0] = r[i].low; swpPost[0] = post;
     }
   for(int i = 1; i < 12 && i < n && !swpOk[1]; i++)
     {
      double lvl = 0; bool has = false;
      for(int s = 0; s < nHi; s++) if(swHiIdx[s] > i + 2) { lvl = swHi[s]; has = true; break; }
      if(!has || !(r[i].high > lvl && r[i].close < lvl)) continue;
      double mss = 0; bool hm = false;
      for(int s = 0; s < nLo; s++) if(swLoIdx[s] > i) { mss = swLo[s]; hm = true; break; }
      if(!hm) continue;
      bool brk = false, disp = false, inval = false;
      double post = r[i].low;
      for(int m = i - 1; m >= 0; m--)
        {
         if(r[m].close > r[i].high) { inval = true; break; }
         if(r[m].close < mss) brk = true;
         if(r[m].open - r[m].close >= 0.6 * atr) disp = true;
         post = MathMin(post, r[m].low);
        }
      if(inval || !brk || !disp) continue;
      swpOk[1] = true; swpExt[1] = r[i].high; swpPost[1] = post;
     }
  }

// Real breakout (strong close + acceptance) followed by a recent retest.
void CTFAnalyzer::FindBreakout(void)
  {
   brkOk[0] = false; brkOk[1] = false;
   for(int s = 0; s < nHi && s < 4 && !brkOk[0]; s++)
     {
      double lvl = swHi[s]; int k = swHiIdx[s], b = -1;
      for(int m = k - 1; m >= 1; m--) if(r[m].close > lvl) { b = m; break; }
      if(b < 2) continue;
      if(r[b].close - r[b].open < 0.5 * atr || r[b-1].close <= lvl) continue;
      bool fail = false, retest = false;
      for(int m = b - 1; m >= 0; m--)
        {
         if(r[m].close < lvl - 0.1 * atr) { fail = true; break; }
         if(m <= b - 2 && m < 5 && r[m].low <= lvl + 0.15 * atr && r[m].close > lvl) retest = true;
        }
      if(fail || !retest) continue;
      brkOk[0] = true; brkLvl[0] = lvl;
     }
   for(int s = 0; s < nLo && s < 4 && !brkOk[1]; s++)
     {
      double lvl = swLo[s]; int k = swLoIdx[s], b = -1;
      for(int m = k - 1; m >= 1; m--) if(r[m].close < lvl) { b = m; break; }
      if(b < 2) continue;
      if(r[b].open - r[b].close < 0.5 * atr || r[b-1].close >= lvl) continue;
      bool fail = false, retest = false;
      for(int m = b - 1; m >= 0; m--)
        {
         if(r[m].close > lvl + 0.1 * atr) { fail = true; break; }
         if(m <= b - 2 && m < 5 && r[m].high >= lvl - 0.15 * atr && r[m].close < lvl) retest = true;
        }
      if(fail || !retest) continue;
      brkOk[1] = true; brkLvl[1] = lvl;
     }
  }

// Tick-volume profile of the last 120 bars: POC and HVNs.
void CTFAnalyzer::Profile(void)
  {
   poc = 0; nHvn = 0;
   int bars = MathMin(n, 120);
   double lo = DBL_MAX, hi = -DBL_MAX;
   for(int i = 0; i < bars; i++) { lo = MathMin(lo, r[i].low); hi = MathMax(hi, r[i].high); }
   const int NB = 48;
   double step = (hi - lo) / NB;
   if(step <= 0.0) return;
   double vol[48];
   ArrayInitialize(vol, 0.0);
   for(int i = 0; i < bars; i++)
     {
      int b1 = (int)MathFloor((r[i].low  - lo) / step);
      int b2 = (int)MathFloor((r[i].high - lo) / step);
      b1 = MathMax(0, MathMin(NB - 1, b1));
      b2 = MathMax(0, MathMin(NB - 1, b2));
      double share = (double)r[i].tick_volume / (b2 - b1 + 1);
      for(int b = b1; b <= b2; b++) vol[b] += share;
     }
   int pb = 0; double sum = 0;
   for(int b = 0; b < NB; b++) { sum += vol[b]; if(vol[b] > vol[pb]) pb = b; }
   poc = lo + (pb + 0.5) * step;
   double avg = sum / NB;
   ArrayResize(hvn, NB);
   for(int b = 1; b < NB - 1; b++)
      if(vol[b] >= 1.5 * avg && vol[b] >= vol[b-1] && vol[b] >= vol[b+1])
        { hvn[nHvn] = lo + (b + 0.5) * step; nHvn++; }
  }

//+------------------------------------------------------------------+
//| Trigger timeframe data (confirmation candles, EMA, RSI)          |
//+------------------------------------------------------------------+
class CTrigger
  {
public:
   ENUM_TIMEFRAMES   tf;
   int               hE9, hE21, hE50, hRSI, hATR;
   datetime          lastBar;
   MqlRates          r[];
   double            e9[], e21[], e50[], rsi[];
   double            atr;
   int               n;

                     CTrigger(void) { tf = PERIOD_CURRENT; hE9 = hE21 = hE50 = hRSI = hATR = INVALID_HANDLE; lastBar = 0; atr = 0; n = 0; }
   bool              Init(const ENUM_TIMEFRAMES t);
   void              Release(void);
   bool              NewBar(void);
   bool              Load(void);
  };

bool CTrigger::Init(const ENUM_TIMEFRAMES t)
  {
   tf   = t;
   hE9  = iMA(_Symbol, tf, 9,  0, MODE_EMA, PRICE_CLOSE);
   hE21 = iMA(_Symbol, tf, 21, 0, MODE_EMA, PRICE_CLOSE);
   hE50 = iMA(_Symbol, tf, 50, 0, MODE_EMA, PRICE_CLOSE);
   hRSI = iRSI(_Symbol, tf, 14, PRICE_CLOSE);
   hATR = iATR(_Symbol, tf, 14);
   ArraySetAsSeries(r, true);   ArraySetAsSeries(e9, true); ArraySetAsSeries(e21, true);
   ArraySetAsSeries(e50, true); ArraySetAsSeries(rsi, true);
   return (hE9 != INVALID_HANDLE && hE21 != INVALID_HANDLE && hE50 != INVALID_HANDLE &&
           hRSI != INVALID_HANDLE && hATR != INVALID_HANDLE);
  }

void CTrigger::Release(void)
  {
   if(hE9  != INVALID_HANDLE) IndicatorRelease(hE9);
   if(hE21 != INVALID_HANDLE) IndicatorRelease(hE21);
   if(hE50 != INVALID_HANDLE) IndicatorRelease(hE50);
   if(hRSI != INVALID_HANDLE) IndicatorRelease(hRSI);
   if(hATR != INVALID_HANDLE) IndicatorRelease(hATR);
   hE9 = hE21 = hE50 = hRSI = hATR = INVALID_HANDLE;
  }

bool CTrigger::Load(void)
  {
   const int N = 60;
   double a[];
   ArraySetAsSeries(a, true);
   if(CopyRates(_Symbol, tf, 1, N, r) < N) return false;
   if(CopyBuffer(hE9,  0, 1, N, e9)  < N) return false;
   if(CopyBuffer(hE21, 0, 1, N, e21) < N) return false;
   if(CopyBuffer(hE50, 0, 1, N, e50) < N) return false;
   if(CopyBuffer(hRSI, 0, 1, N, rsi) < N) return false;
   if(CopyBuffer(hATR, 0, 1, 1, a)   < 1) return false;
   atr = a[0];
   n   = N;
   return (atr > 0.0);
  }

bool CTrigger::NewBar(void)
  {
   datetime t = iTime(_Symbol, tf, 0);
   if(t == 0 || t == lastBar) return false;
   if(!Load()) return false;
   lastBar = t;
   return true;
  }

//+------------------------------------------------------------------+
//| Globals                                                          |
//+------------------------------------------------------------------+
struct PosInfo
  {
   ulong             ticket;
   long              magic;
   int               eng;
   int               dir;       // +1 buy, -1 sell
   double            vol;
   double            open;
   double            net;       // profit + swap + commission (entry + exit)
   bool              hedge;
   ulong             parent;
  };

struct SigResult
  {
   bool              ok;
   bool              high;
   bool              fastOnly;
   int               strat;
   int               conf;
   string            tags;
  };

CTrade      trade;
CTFAnalyzer aD1, aH4, aH1, aM5;
CTrigger    tM1, tH1;

bool     g_isGold = false, g_isBTC = false, g_isETH = false, g_isOil = false;
string   g_symTag = "";
double   g_hedgeDist = 0, g_maxSpread = 0;
long     g_magic[2];
bool     g_halted = false;
bool     g_pendEntry[2];    // a new entry bar is waiting to be checked (never skipped)
bool     g_closing[2];
bool     g_grpActive[2];
double   g_grpPeak[2];
string   g_lastSignal[2];
string   g_entryState[2];
int      g_trapDir[2];      // trap re-entry side after a hedge closed at breakeven
datetime g_trapUntil[2];
PosInfo  g_pos[];
int      g_np = 0;

double   g_kl[KL_MAX];
int      g_klW[KL_MAX];
string   g_klName[KL_MAX];
int      g_klN = 0;
datetime g_klDay = 0;

ulong    g_commTicket[];
double   g_commValue[];

const string OBJ = "SMCO_";

//+------------------------------------------------------------------+
//| Engine accessors                                                 |
//+------------------------------------------------------------------+
CTFAnalyzer *AHi(const int e) { return (e == ENG_SCALP) ? GetPointer(aH4) : GetPointer(aD1); }
CTFAnalyzer *ALo(const int e) { return (e == ENG_SCALP) ? GetPointer(aH1) : GetPointer(aH4); }
CTFAnalyzer *AMi(const int e) { return (e == ENG_SCALP) ? GetPointer(aM5) : GetPointer(aH1); }
CTrigger    *TTr(const int e) { return (e == ENG_SCALP) ? GetPointer(tM1) : GetPointer(tH1); }

//+------------------------------------------------------------------+
//| Small helpers                                                    |
//+------------------------------------------------------------------+
double Bid(void)         { return SymbolInfoDouble(_Symbol, SYMBOL_BID); }
double Ask(void)         { return SymbolInfoDouble(_Symbol, SYMBOL_ASK); }
double SpreadPrice(void) { return Ask() - Bid(); }

double ValuePerUnit(void)
  {
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   return (ts > 0.0) ? tv / ts : 0.0;
  }

// Smallest net profit accepted for a close (covers the spread, never a loss).
double MinNet(const double vol)
  {
   return MathMax(0.5, SpreadPrice() * ValuePerUnit() * vol + 0.5);
  }

double FloorLot(const double v)
  {
   double st = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(st <= 0.0) st = 0.01;
   double x  = MathFloor(v / st + 1e-9) * st;
   int    dg = (int)MathMax(0.0, MathCeil(-MathLog10(st) - 1e-9));
   return NormalizeDouble(x, dg);
  }

double NormalizeLot(const double v)
  {
   double x = FloorLot(v);
   return MathMax(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), MathMin(SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX), x));
  }

string BiasStr(const int b) { return (b > 0) ? "BULLISH" : ((b < 0) ? "BEARISH" : "NEUTRAL"); }

bool InZone(const double p, const double bot, const double top, const double tol)
  {
   return (p >= bot - tol && p <= top + tol);
  }

double CurrentDDPct(void)
  {
   double bal = AccountInfoDouble(ACCOUNT_BALANCE), eq = AccountInfoDouble(ACCOUNT_EQUITY);
   return (bal > 0.0) ? MathMax(0.0, (bal - eq) / bal * 100.0) : 0.0;
  }

bool WeekendWindow(void)
  {
   if(!g_isGold && !g_isOil) return false;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   return (t.day_of_week == 5 && t.hour >= 21);
  }

//--- per-position memory kept in terminal global variables (survives restarts)
string GVKey(const ulong t, const string k) { return "SMCTH_" + IntegerToString(InpMagic) + "_" + k + "_" + IntegerToString((long)t); }
double GVGet(const ulong t, const string k, const double def)
  {
   string nm = GVKey(t, k);
   return GlobalVariableCheck(nm) ? GlobalVariableGet(nm) : def;
  }
void GVSet(const ulong t, const string k, const double v) { GlobalVariableSet(GVKey(t, k), v); }

void CleanupGV(void)
  {
   string pre = "SMCTH_" + IntegerToString(InpMagic) + "_";
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
     {
      string nm = GlobalVariableName(i);
      if(StringFind(nm, pre) != 0) continue;
      ulong tk = (ulong)StringToInteger(StringSubstr(nm, StringLen(pre) + 2));
      if(tk == 0 || !PositionSelectByTicket(tk))
         GlobalVariableDel(nm);
     }
  }

//+------------------------------------------------------------------+
//| Commission of an open position (entry deals, cached)             |
//+------------------------------------------------------------------+
double EntryCommission(const ulong ticket, const long positionId)
  {
   int n = ArraySize(g_commTicket);
   for(int i = 0; i < n; i++)
      if(g_commTicket[i] == ticket) return g_commValue[i];
   double comm = 0.0;
   int found = 0;
   if(HistorySelectByPosition(positionId))
     {
      int deals = HistoryDealsTotal();
      for(int d = 0; d < deals; d++)
        {
         ulong dt = HistoryDealGetTicket(d);
         if(dt == 0) continue;
         ENUM_DEAL_ENTRY en = (ENUM_DEAL_ENTRY)HistoryDealGetInteger(dt, DEAL_ENTRY);
         if(en == DEAL_ENTRY_IN || en == DEAL_ENTRY_INOUT)
           {
            comm += HistoryDealGetDouble(dt, DEAL_COMMISSION) + HistoryDealGetDouble(dt, DEAL_FEE);
            found++;
           }
        }
     }
   if(found > 0)
     {
      if(n > 500) { ArrayResize(g_commTicket, 0); ArrayResize(g_commValue, 0); n = 0; }
      ArrayResize(g_commTicket, n + 1);
      ArrayResize(g_commValue, n + 1);
      g_commTicket[n] = ticket;
      g_commValue[n]  = comm;
     }
   return comm;
  }

//+------------------------------------------------------------------+
//| Positions                                                        |
//+------------------------------------------------------------------+
void ReadPositions(void)
  {
   g_np = 0;
   int tot = PositionsTotal();
   ArrayResize(g_pos, tot);
   for(int i = 0; i < tot; i++)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      long mg = PositionGetInteger(POSITION_MAGIC);
      int  e  = -1;
      if(mg == g_magic[ENG_SCALP]) e = ENG_SCALP;
      else if(mg == g_magic[ENG_SWING]) e = ENG_SWING;
      if(e < 0) continue;
      PosInfo p;
      p.ticket = tk;
      p.magic  = mg;
      p.eng    = e;
      p.dir    = ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? 1 : -1;
      p.vol    = PositionGetDouble(POSITION_VOLUME);
      p.open   = PositionGetDouble(POSITION_PRICE_OPEN);
      string cm = PositionGetString(POSITION_COMMENT);
      p.hedge  = (StringSubstr(cm, 0, 1) == "H");
      p.parent = p.hedge ? (ulong)StringToInteger(StringSubstr(cm, 1)) : 0;
      double pr = PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
      long  pid = PositionGetInteger(POSITION_IDENTIFIER);
      p.net    = pr + 2.0 * EntryCommission(tk, pid);
      g_pos[g_np] = p;
      g_np++;
     }
  }

int FindIdx(const ulong ticket)
  {
   for(int i = 0; i < g_np; i++) if(g_pos[i].ticket == ticket) return i;
   return -1;
  }

int HedgeIdxOf(const ulong parent)
  {
   for(int i = 0; i < g_np; i++) if(g_pos[i].hedge && g_pos[i].parent == parent) return i;
   return -1;
  }

int CountUnhedged(void)
  {
   int c = 0;
   for(int i = 0; i < g_np; i++)
      if(!g_pos[i].hedge && HedgeIdxOf(g_pos[i].ticket) < 0) c++;
   return c;
  }

// Engine basket is locked when one of its orders has an open hedge.
// A hedged order: its loss is locked, so it does not block trend entries.
bool IsHedged(const int i)
  {
   return (!g_pos[i].hedge && HedgeIdxOf(g_pos[i].ticket) >= 0);
  }

// An order of engine e on side d is already clearly against us (no averaging down).
bool SameDirAgainst(const int e, const int d)
  {
   double lim = (e == ENG_SCALP) ? 0.3 * g_hedgeDist : 0.5 * AMi(e).atr;
   for(int i = 0; i < g_np; i++)
     {
      if(g_pos[i].eng != e || g_pos[i].hedge || g_pos[i].dir != d || IsHedged(i)) continue;
      double adv = (d > 0) ? g_pos[i].open - Bid() : Ask() - g_pos[i].open;
      if(adv >= lim) return true;
     }
   return false;
  }

bool SameDirScalpLoser(const int d)
  {
   for(int i = 0; i < g_np; i++)
      if(g_pos[i].eng == ENG_SCALP && !g_pos[i].hedge && g_pos[i].dir == d && g_pos[i].net < 0 && !IsHedged(i)) return true;
   return false;
  }

//+------------------------------------------------------------------+
//| Orders                                                           |
//+------------------------------------------------------------------+
bool SendMarket(const long magic, const int d, double vol, const string cmt)
  {
   vol = NormalizeLot(vol);
   ENUM_ORDER_TYPE ot = (d > 0) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double price  = (d > 0) ? Ask() : Bid();
   double margin = 0.0;
   if(!OrderCalcMargin(ot, _Symbol, vol, price, margin))
     { Print("OrderCalcMargin failed, error ", GetLastError()); return false; }
   double fm = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   if(margin > fm)
     { PrintFormat("Skip %s %.2f: margin %.2f > free %.2f", (d > 0 ? "BUY" : "SELL"), vol, margin, fm); return false; }
   trade.SetExpertMagicNumber((ulong)magic);
   bool ok = (d > 0) ? trade.Buy(vol, _Symbol, 0.0, 0.0, 0.0, cmt)
                     : trade.Sell(vol, _Symbol, 0.0, 0.0, 0.0, cmt);
   uint rc = trade.ResultRetcode();
   if(!ok || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_PLACED && rc != TRADE_RETCODE_DONE_PARTIAL))
     {
      PrintFormat("%s %.2f failed: %u %s", (d > 0 ? "BUY" : "SELL"), vol, rc, trade.ResultRetcodeDescription());
      return false;
     }
   return true;
  }

// Splits a lot above the broker maximum into several orders.
int OpenSplit(const long magic, const int d, const double lot, const string cmt)
  {
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double rest = FloorLot(lot);
   int opened = 0, guard = 0;
   while(rest >= vmin - 1e-9 && guard < 20)
     {
      double chunk = MathMin(rest, vmax);
      if(!SendMarket(magic, d, chunk, cmt)) break;
      opened++;
      rest = FloorLot(rest - chunk);
      guard++;
     }
   return opened;
  }

bool ClosePos(const ulong ticket)
  {
   if(!trade.PositionClose(ticket, (ulong)InpSlippagePoints)) return false;
   uint rc = trade.ResultRetcode();
   return (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL);
  }

// Close v lots of a position (whole position if v covers it); true only if the broker filled it
bool CloseVol(const ulong ticket, const double v, const double posVol)
  {
   if(v >= posVol - 1e-9) return ClosePos(ticket);
   if(!trade.PositionClosePartial(ticket, v, (ulong)InpSlippagePoints)) return false;
   uint rc = trade.ResultRetcode();
   return (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL);
  }

void CloseEngine(const int e, const string why)
  {
   g_closing[e] = true;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != g_magic[e]) continue;
      if(!ClosePos(tk))
         PrintFormat("Close #%I64u failed (%s): %u %s", tk, why, trade.ResultRetcode(), trade.ResultRetcodeDescription());
     }
   int left = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == g_magic[e]) left++;
     }
   if(left == 0)
     {
      g_closing[e] = false; g_grpActive[e] = false; g_grpPeak[e] = 0;
      PrintFormat("%s basket closed (%s).", (e == ENG_SCALP ? "Scalp" : "Swing"), why);
     }
  }

//+------------------------------------------------------------------+
//| Book a winner and use part of its profit to pay down a loser     |
//+------------------------------------------------------------------+
bool BookPosition(const int i, const bool pairing, const string why)
  {
   PosInfo w = g_pos[i];
   if(!ClosePos(w.ticket))
     {
      PrintFormat("Book #%I64u failed (%s): %u %s", w.ticket, why, trade.ResultRetcode(), trade.ResultRetcodeDescription());
      return false;
     }
   PrintFormat("Booked #%I64u %s %.2f net %.2f (%s)", w.ticket, (w.dir > 0 ? "BUY" : "SELL"), w.vol, w.net, why);
   if(w.hedge && w.parent > 0)                          // fresh move needed before the next hedge
      GVSet(w.parent, "R", (w.dir > 0) ? Ask() : Bid()); // parent is the opposite side
   if(w.hedge && w.net > 0.0)                           // hedge out in profit: market turned,
     {                                                  // re-enter if a setup comes back in the
      g_trapDir[w.eng]   = -w.dir;                      // original order's direction
      g_trapUntil[w.eng] = TimeCurrent() + ((w.eng == ENG_SCALP) ? 15 * 60 : 4 * 3600);
      PrintFormat("Hedge #%I64u booked in profit - re-entry %s allowed if a setup appears",
                  w.ticket, (w.dir > 0 ? "SELL" : "BUY"));
     }
   ReadPositions();
   if(!pairing) return true;

   double avail = (w.net - MinNet(w.vol)) * RECOVERY_SHARE;
   if(avail <= 0.0) return true;

   //--- choose what to pay down: own parent first, else the biggest loss
   int    li = -1, lh = -1;
   double cost = 0.0, worst = 0.0;
   if(w.hedge)
     {
      int pi = FindIdx(w.parent);
      if(pi >= 0 && g_pos[pi].net < 0 && HedgeIdxOf(g_pos[pi].ticket) < 0)
        { li = pi; cost = -g_pos[pi].net / g_pos[pi].vol; }
     }
   if(li < 0)
     {
      for(int j = 0; j < g_np; j++)
        {
         if(g_pos[j].hedge && FindIdx(g_pos[j].parent) >= 0) continue; // handled with its parent
         int    h   = g_pos[j].hedge ? -1 : HedgeIdxOf(g_pos[j].ticket);
         double tot = g_pos[j].net + (h >= 0 ? g_pos[h].net : 0.0);
         if(tot < worst)
           {
            worst = tot; li = j; lh = h;
            double v = (h >= 0) ? MathMin(g_pos[j].vol, g_pos[h].vol) : g_pos[j].vol;
            cost = -tot / v;
           }
        }
     }
   if(li < 0 || cost <= 0.0) return true;

   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double v    = FloorLot(avail / cost);
   if(v < vmin) return true;
   PosInfo L = g_pos[li];
   double cap = L.vol;
   if(lh >= 0) cap = MathMin(cap, g_pos[lh].vol);
   if(v > cap) v = cap;
   if(v < cap && cap - v < vmin) v = FloorLot(cap - vmin);
   if(v < vmin) return true;

   //--- hedge (profit) part first; the loser part only after it is really closed,
   //--- so pairing can never book the loss alone
   if(lh >= 0)
     {
      ulong ht = g_pos[lh].ticket;
      if(!CloseVol(ht, v, g_pos[lh].vol))
        {
         PrintFormat("Recovery pairing skipped: hedge #%I64u part close failed: %u %s",
                     ht, trade.ResultRetcode(), trade.ResultRetcodeDescription());
         ReadPositions();
         return true;
        }
     }
   if(!CloseVol(L.ticket, v, L.vol))
      PrintFormat("Recovery pairing: loser #%I64u part close failed (will retry on next booking): %u %s",
                  L.ticket, trade.ResultRetcode(), trade.ResultRetcodeDescription());
   PrintFormat("Recovery pairing: reduced #%I64u by %.2f lots%s", L.ticket, v, (lh >= 0 ? " (with its hedge)" : ""));
   ReadPositions();
   return true;
  }

//+------------------------------------------------------------------+
//| Key levels: Y, 6M, 3M, M, W, 3D, D  (previous period H/L/O/C)    |
//+------------------------------------------------------------------+
void AddLevel(const string nm, const double p, const int w)
  {
   if(p <= 0.0 || g_klN >= KL_MAX) return;
   g_klName[g_klN] = nm; g_kl[g_klN] = p; g_klW[g_klN] = w; g_klN++;
  }

void AddOHLC(const string tag, const double o, const double h, const double l, const double c, const int w)
  {
   AddLevel(tag + " High", h, w);
   AddLevel(tag + " Low", l, w);
   AddLevel(tag + " Open", o, w);
   AddLevel(tag + " Close", c, w);
  }

// Previous calendar block of `span` months (1 = month, 3 = quarter, 6 = half, 12 = year).
bool PrevCalendarPeriod(const int span, double &o, double &h, double &l, double &c)
  {
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int got = CopyRates(_Symbol, PERIOD_MN1, 0, 40, m);
   if(got < 2) return false;
   MqlDateTime t;
   TimeToStruct(m[0].time, t);
   int prev = (t.year * 12 + (t.mon - 1)) / span - 1;
   bool any = false;
   h = -DBL_MAX; l = DBL_MAX; o = 0; c = 0;
   for(int i = 0; i < got; i++)
     {
      TimeToStruct(m[i].time, t);
      if((t.year * 12 + (t.mon - 1)) / span != prev) continue;
      if(!any) c = m[i].close;        // newest month of the block
      o = m[i].open;                  // ends on the oldest month
      h = MathMax(h, m[i].high);
      l = MathMin(l, m[i].low);
      any = true;
     }
   return any;
  }

bool UpdateKeyLevels(void)
  {
   datetime d0 = iTime(_Symbol, PERIOD_D1, 0);
   if(d0 == 0 || d0 == g_klDay) return false;
   g_klN = 0;
   double o, h, l, c;
   if(PrevCalendarPeriod(12, o, h, l, c)) AddOHLC("PY", o, h, l, c, 5);
   if(PrevCalendarPeriod(6,  o, h, l, c)) AddOHLC("P6M", o, h, l, c, 4);
   if(PrevCalendarPeriod(3,  o, h, l, c)) AddOHLC("P3M", o, h, l, c, 4);
   if(PrevCalendarPeriod(1,  o, h, l, c)) AddOHLC("PM", o, h, l, c, 3);
   MqlRates w[];
   ArraySetAsSeries(w, true);
   if(CopyRates(_Symbol, PERIOD_W1, 1, 1, w) == 1) AddOHLC("PW", w[0].open, w[0].high, w[0].low, w[0].close, 3);
   MqlRates d[];
   ArraySetAsSeries(d, true);
   if(CopyRates(_Symbol, PERIOD_D1, 1, 3, d) == 3)
     {
      double h3 = MathMax(d[0].high, MathMax(d[1].high, d[2].high));
      double l3 = MathMin(d[0].low,  MathMin(d[1].low,  d[2].low));
      AddOHLC("P3D", d[2].open, h3, l3, d[0].close, 2);
      AddOHLC("PD",  d[0].open, d[0].high, d[0].low, d[0].close, 2);
     }
   g_klDay = d0;
   return true;
  }

bool NearKey(const double price, const double tol, const int minW)
  {
   for(int i = 0; i < g_klN; i++)
      if(g_klW[i] >= minW && MathAbs(g_kl[i] - price) <= tol) return true;
   return false;
  }

// A big level (W or larger) just ahead of the trade.
bool KeyBlock(const double price, const double dist, const int d)
  {
   for(int i = 0; i < g_klN; i++)
     {
      if(g_klW[i] < 3) continue;
      if(d > 0 && g_kl[i] > price && g_kl[i] - price < dist) return true;
      if(d < 0 && g_kl[i] < price && price - g_kl[i] < dist) return true;
     }
   return false;
  }

bool NearHVN(CTFAnalyzer *a, const double price, const double tol)
  {
   if(a.poc > 0.0 && MathAbs(a.poc - price) <= tol) return true;
   for(int i = 0; i < a.nHvn; i++) if(MathAbs(a.hvn[i] - price) <= tol) return true;
   return false;
  }

// Nearest liquidity / level beyond `from` in direction d (0 = none).
double NextTarget(const int e, const int d, const double from)
  {
   CTFAnalyzer *lo = ALo(e);
   CTFAnalyzer *mi = AMi(e);
   double best = 0.0;
   double c[];
   int    nc = 0;
   ArrayResize(c, 120);
   for(int i = 0; i < g_klN && nc < 120; i++) c[nc++] = g_kl[i];
   if(d > 0)
     {
      for(int i = 0; i < lo.nHi && i < 6 && nc < 120; i++) c[nc++] = lo.swHi[i];
      for(int i = 0; i < mi.nHi && i < 6 && nc < 120; i++) c[nc++] = mi.swHi[i];
      if(lo.eqOk[1] && nc < 120) c[nc++] = lo.eqLvl[1];
     }
   else
     {
      for(int i = 0; i < lo.nLo && i < 6 && nc < 120; i++) c[nc++] = lo.swLo[i];
      for(int i = 0; i < mi.nLo && i < 6 && nc < 120; i++) c[nc++] = mi.swLo[i];
      if(lo.eqOk[0] && nc < 120) c[nc++] = lo.eqLvl[0];
     }
   if(lo.poc > 0.0 && nc < 120) c[nc++] = lo.poc;
   for(int i = 0; i < lo.nHvn && nc < 120; i++) c[nc++] = lo.hvn[i];
   for(int i = 0; i < nc; i++)
     {
      if(d > 0 && c[i] > from && (best == 0.0 || c[i] < best)) best = c[i];
      if(d < 0 && c[i] < from && (best == 0.0 || c[i] > best)) best = c[i];
     }
   return best;
  }

//+------------------------------------------------------------------+
//| Candle patterns on the trigger timeframe (r[0] = last closed)    |
//+------------------------------------------------------------------+
bool Engulf(CTrigger *t, const int d)
  {
   MqlRates a = t.r[0], b = t.r[1];
   if(MathAbs(a.close - a.open) < 0.3 * t.atr) return false;
   if(d > 0) return (a.close > a.open && b.close < b.open && a.close > b.open && a.open <= b.close);
   return (a.close < a.open && b.close > b.open && a.close < b.open && a.open >= b.close);
  }

bool Reject(CTrigger *t, const int d)
  {
   MqlRates a = t.r[0];
   double body = MathAbs(a.close - a.open), rng = a.high - a.low;
   if(rng <= 0.0) return false;
   if(d > 0)
     {
      double lw = MathMin(a.open, a.close) - a.low;
      return (lw >= 2.0 * body && lw >= 0.3 * t.atr && (a.close - a.low) >= 0.6 * rng);
     }
   double uw = a.high - MathMax(a.open, a.close);
   return (uw >= 2.0 * body && uw >= 0.3 * t.atr && (a.high - a.close) >= 0.6 * rng);
  }

// 3-candle sequence: c1 = r[2], c2 = r[1], c3 = r[0].
bool Three(CTrigger *t, const int d)
  {
   MqlRates c1 = t.r[2], c2 = t.r[1], c3 = t.r[0];
   double strong = 0.4 * t.atr;
   double b1 = c1.close - c1.open, b2 = c2.close - c2.open, b3 = c3.close - c3.open;
   if(d > 0)
     {
      bool cont = (b1 >= strong && (b2 < 0 || MathAbs(b2) < 0.6 * b1) && c2.low > c1.low &&
                   b3 >= 0.7 * strong && c3.close > c2.high);
      bool rev  = (b1 <= -strong && MathAbs(b2) < 0.5 * MathAbs(b1) && b3 >= 0.7 * strong &&
                   c3.close > c2.high && c3.close > (c1.open + c1.close) / 2.0);
      return (cont || rev);
     }
   bool cont = (b1 <= -strong && (b2 > 0 || MathAbs(b2) < 0.6 * MathAbs(b1)) && c2.high < c1.high &&
                b3 <= -0.7 * strong && c3.close < c2.low);
   bool rev  = (b1 >= strong && MathAbs(b2) < 0.5 * b1 && b3 <= -0.7 * strong &&
                c3.close < c2.low && c3.close < (c1.open + c1.close) / 2.0);
   return (cont || rev);
  }

bool Confirm(CTrigger *t, const int d) { return (Engulf(t, d) || Reject(t, d) || Three(t, d)); }

bool EmaStack(CTrigger *t, const int d)
  {
   if(d > 0) return (t.e9[0] > t.e21[0] && t.e21[0] > t.e50[0]);
   return (t.e9[0] < t.e21[0] && t.e21[0] < t.e50[0]);
  }

bool Choppy(CTrigger *t)
  {
   if(MathAbs(t.e9[0] - t.e21[0]) < 0.1 * t.atr) return true;
   int crosses = 0;
   for(int i = 0; i < 15; i++)
     {
      double a = t.r[i].close - t.e21[i], b = t.r[i+1].close - t.e21[i+1];
      if((a > 0 && b <= 0) || (a < 0 && b >= 0)) crosses++;
     }
   return (crosses > 4);
  }

// Fast scalp: EMA stack, pullback to EMA9, candle closes back with the trend.
bool FastScalp(CTrigger *t, const int d)
  {
   if(!EmaStack(t, d) || Choppy(t)) return false;
   MqlRates a = t.r[0];
   if(d > 0) return (a.low <= t.e9[0] && a.close > t.e9[0] && a.close > a.open);
   return (a.high >= t.e9[0] && a.close < t.e9[0] && a.close < a.open);
  }

// Regular or hidden RSI divergence in direction d.
bool Divergence(CTrigger *t, const int d)
  {
   int ri = 0, pi = 5;
   if(d > 0)
     {
      for(int i = 0; i < 5; i++)  if(t.r[i].low < t.r[ri].low) ri = i;
      for(int i = 5; i < 30; i++) if(t.r[i].low < t.r[pi].low) pi = i;
      bool reg = (t.r[ri].low < t.r[pi].low && t.rsi[ri] > t.rsi[pi]);
      bool hid = (t.r[ri].low > t.r[pi].low && t.rsi[ri] < t.rsi[pi]);
      return (reg || hid);
     }
   for(int i = 0; i < 5; i++)  if(t.r[i].high > t.r[ri].high) ri = i;
   for(int i = 5; i < 30; i++) if(t.r[i].high > t.r[pi].high) pi = i;
   bool reg = (t.r[ri].high > t.r[pi].high && t.rsi[ri] < t.rsi[pi]);
   bool hid = (t.r[ri].high < t.r[pi].high && t.rsi[ri] > t.rsi[pi]);
   return (reg || hid);
  }

bool VolumeSpike(CTrigger *t)
  {
   double s = 0;
   for(int i = 1; i <= 20; i++) s += (double)t.r[i].tick_volume;
   return ((double)t.r[0].tick_volume >= 1.4 * s / 20.0);
  }

//+------------------------------------------------------------------+
//| v1.12 strategies (from the standalone EAs). Each one is a tag    |
//| with its own ON/OFF input; everything else (hedge, pairing,      |
//| trailing, group exit) is the same as for the other strategies.   |
//| r[0] = last closed bar everywhere.                               |
//+------------------------------------------------------------------+
bool StrongBody(const MqlRates &b, const double pct)
  {
   double rg = b.high - b.low;
   return (rg > 0.0 && MathAbs(b.close - b.open) >= pct * rg);
  }

// 1C "1-Candle": fresh BOS on a (strong body, first close beyond the newest swing),
// inside the BOS leg a momentum candle engulfing 1-3 small opposite candles ->
// zone = the small candles' High-Low. Unmitigated since, price now in it (first tap).
bool OneCandle(CTFAnalyzer *a, const int d, const double price)
  {
   if(a.n < 40 || a.atr <= 0.0) return false;
   int ns = (d > 0) ? a.nHi : a.nLo;
   int bos = -1;
   for(int s = 0; s < ns && s < 6 && bos < 0; s++)
     {
      int    k = (d > 0) ? a.swHiIdx[s] : a.swLoIdx[s];
      double L = (d > 0) ? a.swHi[s] : a.swLo[s];
      int    b = -1;
      for(int m = k - 1; m >= 0; m--)
         if((d > 0) ? (a.r[m].close > L) : (a.r[m].close < L)) { b = m; break; }
      if(b < 0) continue;                                  // this swing is not broken yet
      if(b > 30) return false;                             // newest BOS is too old
      bool pro = (d > 0) ? (a.r[b].close > a.r[b].open) : (a.r[b].close < a.r[b].open);
      if(!pro || !StrongBody(a.r[b], 0.55)) return false;  // wick / weak break does not count
      bos = b;
     }
   if(bos < 0) return false;
   //--- leg origin: extreme of the 20 bars before the BOS
   int org = bos, last = (bos + 20 < a.n - 4) ? bos + 20 : a.n - 4;
   for(int m = bos; m <= last; m++)
      if((d > 0) ? (a.r[m].low < a.r[org].low) : (a.r[m].high > a.r[org].high)) org = m;
   //--- momentum candle j engulfing 1-3 small opposite candles right before it
   for(int j = bos; j <= org; j++)
     {
      MqlRates c = a.r[j];
      bool pro = (d > 0) ? (c.close > c.open) : (c.close < c.open);
      if(!pro || !StrongBody(c, 0.55)) continue;
      double top = -DBL_MAX, bot = DBL_MAX, bHi = -DBL_MAX, bLo = DBL_MAX;
      int cnt = 0;
      for(int q = j + 1; q <= j + 3 && q < a.n; q++)
        {
         MqlRates o = a.r[q];
         bool opp = (d > 0) ? (o.close < o.open) : (o.close > o.open);
         if(!opp || MathAbs(o.close - o.open) >= MathAbs(c.close - c.open)) break;
         top = MathMax(top, o.high); bot = MathMin(bot, o.low);
         bHi = MathMax(bHi, MathMax(o.open, o.close)); bLo = MathMin(bLo, MathMin(o.open, o.close));
         cnt++;
        }
      if(cnt == 0) continue;
      bool engulf = (d > 0) ? (c.open <= bLo && c.close > top) : (c.open >= bHi && c.close < bot);
      if(!engulf) continue;
      //--- unmitigated: no closed bar after the momentum candle traded into the zone
      for(int m = j - 1; m >= 0; m--)
         if((d > 0) ? (a.r[m].low <= top) : (a.r[m].high >= bot)) return false;
      double tol = 0.05 * a.atr;
      return (price >= bot - tol && price <= top + tol);    // first tap, now
     }
   return false;
  }

// SESS: sweep of an untested Asia / London / NY session low (buy) / high (sell)
// of today or yesterday, M1 back inside. Session hours are server time.
#define SES_ASIA_S   1
#define SES_ASIA_E   9
#define SES_LON_S    9
#define SES_LON_E    15
#define SES_NY_S     15
#define SES_NY_E     23
bool SessionSweep(CTrigger *t, const int d)
  {
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int n = CopyRates(_Symbol, PERIOD_M5, 1, 1000, m);
   if(n < 100) return false;
   datetime tb  = t.r[0].time;
   datetime day = (datetime)((long)tb - (long)tb % 86400);
   int ss[3] = {SES_ASIA_S, SES_LON_S, SES_NY_S};
   int se[3] = {SES_ASIA_E, SES_LON_E, SES_NY_E};
   double tol = 0.05 * t.atr;
   for(int off = 0; off < (InpAggressive ? 3 : 2); off++)
      for(int k = 0; k < 3; k++)
        {
         datetime st = day - off * 86400 + ss[k] * 3600, en = day - off * 86400 + se[k] * 3600;
         if(en > tb) continue;                               // session not finished yet
         double hi = -DBL_MAX, lo = DBL_MAX;
         bool tested = false;
         for(int i = n - 1; i >= 0; i--)
           {
            if(m[i].time >= st && m[i].time < en) { hi = MathMax(hi, m[i].high); lo = MathMin(lo, m[i].low); }
            else if(m[i].time >= en && m[i].time + 300 <= tb - 300 && lo < DBL_MAX)
              {
               if((d > 0) ? (m[i].low < lo - tol) : (m[i].high > hi + tol)) { tested = true; break; }
              }
           }
         if(lo == DBL_MAX || tested) continue;
         double lvl = (d > 0) ? lo : hi;
         bool swept = false;
         for(int i = 0; i < 5; i++) if((d > 0) ? (t.r[i].low < lvl) : (t.r[i].high > lvl)) { swept = true; break; }
         if(!swept) continue;
         if((d > 0) ? (t.r[0].close > lvl && t.r[0].close > t.r[0].open)
                    : (t.r[0].close < lvl && t.r[0].close < t.r[0].open)) return true;
        }
   return false;
  }

// ORB: 8:00-8:15 AM New York box (InpORBHour:InpORBMinute server time), first M1
// close outside = breakout side, then a retest of the edge / 50% with a rejection
// candle closing outside the box. Valid 4 hours.
bool OrbRetest(CTrigger *t, const int d)
  {
   datetime tb  = t.r[0].time;
   datetime day = (datetime)((long)tb - (long)tb % 86400);
   datetime bs  = day + InpORBHour * 3600 + InpORBMinute * 60, be = bs + 15 * 60;
   if(tb < be + 60 || tb > be + 4 * 3600) return false;
   MqlRates m[];
   int n = CopyRates(_Symbol, PERIOD_M1, bs, tb, m);         // oldest first
   if(n < 20 || m[n - 1].time != tb) return false;
   double hi = -DBL_MAX, lo = DBL_MAX;
   int i = 0;
   for(; i < n && m[i].time < be; i++) { hi = MathMax(hi, m[i].high); lo = MathMin(lo, m[i].low); }
   if(lo == DBL_MAX || hi <= lo) return false;
   double mid = (hi + lo) / 2.0;
   int brk = -1, dir = 0;
   for(; i < n - 1; i++)
     {
      if(m[i].close > hi) { brk = i; dir = 1; break; }
      if(m[i].close < lo) { brk = i; dir = -1; break; }
     }
   if(brk < 0 || dir != d) return false;
   for(int k = brk + 1; k < n - 1; k++)
      if((d > 0) ? (m[k].close < mid) : (m[k].close > mid)) return false;   // failed breakout
   MqlRates c = m[n - 1];
   double rng = c.high - c.low, tol = 0.1 * t.atr;
   if(rng <= 0.0) return false;
   if(d > 0)
     {
      double wick = MathMin(c.open, c.close) - c.low;
      return (c.low <= hi + tol && c.close > hi && c.close > c.open && wick >= 0.35 * rng);
     }
   double wick = c.high - MathMax(c.open, c.close);
   return (c.high >= lo - tol && c.close < lo && c.close < c.open && wick >= 0.35 * rng);
  }

// CCT: H4 direction candle (sweeps the previous H4 Low and closes above its High = bull),
// M15 candle in the retracement sweeps an M15 swing with its wick and closes back ->
// rectangle = the wick; first M1 close beyond the rectangle = entry.
bool CCTSetup(CTrigger *t, const int d)
  {
   if(aH4.n < 5) return false;
   int di = -1;
   for(int i = 0; i < 3; i++)
     {
      MqlRates c = aH4.r[i], p = aH4.r[i + 1];
      if(d > 0 && c.low < p.low && c.close > p.high) { di = i; break; }
      if(d < 0 && c.high > p.high && c.close < p.low) { di = i; break; }
     }
   if(di < 0) return false;
   double   ref = aH4.r[di].close, tgt = (d > 0) ? aH4.r[di].high : aH4.r[di].low;
   datetime after = aH4.r[di].time + PeriodSeconds(PERIOD_H4);
   double   price = t.r[0].close;
   if((d > 0) ? (price >= tgt) : (price <= tgt)) return false;        // target already reached

   MqlRates q[];
   ArraySetAsSeries(q, true);
   int n = CopyRates(_Symbol, PERIOD_M15, 1, 60, q);
   if(n < 40) return false;
   for(int j = 0; j < 16 && q[j].time >= after; j++)
     {
      if((d > 0) ? (q[j].close >= ref) : (q[j].close <= ref)) continue;   // must be in the retracement
      for(int s = j + 3; s < n - 2; s++)
        {
         bool sw = (d > 0) ? (q[s].low < q[s - 1].low && q[s].low < q[s - 2].low && q[s].low <= q[s + 1].low && q[s].low <= q[s + 2].low)
                           : (q[s].high > q[s - 1].high && q[s].high > q[s - 2].high && q[s].high >= q[s + 1].high && q[s].high >= q[s + 2].high);
         if(!sw) continue;
         double L = (d > 0) ? q[s].low : q[s].high;
         bool sweep = (d > 0) ? (q[j].low < L && q[j].close > L) : (q[j].high > L && q[j].close < L);
         if(!sweep) break;                                  // only the newest swing counts
         double edge = (d > 0) ? MathMin(q[j].open, q[j].close) : MathMax(q[j].open, q[j].close);
         if(d > 0) return (t.r[0].close > edge && t.r[1].close <= edge && t.r[0].close > t.r[0].open);
         return (t.r[0].close < edge && t.r[1].close >= edge && t.r[0].close < t.r[0].open);
        }
     }
   return false;
  }

// LQB "liquidity block": M15 external range (bars 12-120), price swept beyond it in
// the last 12 bars and now taps an untouched block at / beyond that extreme
// (last opposite candle before a displacement candle). Middle of the range = no trade.
bool LiqBlock(CTrigger *t, const int d, const double price)
  {
   MqlRates q[];
   ArraySetAsSeries(q, true);
   int n = CopyRates(_Symbol, PERIOD_M15, 1, 300, q);
   if(n < 150) return false;
   double avg = 0.0;
   for(int i = 0; i < 20; i++) avg += q[i].high - q[i].low;
   avg /= 20.0;
   if(avg <= 0.0) return false;
   double extH = -DBL_MAX, extL = DBL_MAX;
   for(int i = 12; i <= 120; i++) { extH = MathMax(extH, q[i].high); extL = MathMin(extL, q[i].low); }
   bool swept = false;
   for(int i = 0; i < 12; i++) if((d > 0) ? (q[i].low < extL) : (q[i].high > extH)) { swept = true; break; }
   if(!swept) return false;
   for(int k = 13; k < n - 1; k++)
     {
      MqlRates b = q[k], x = q[k - 1];                     // b = block candle, x = displacement after it
      bool opp  = (d > 0) ? (b.close < b.open) : (b.close > b.open);
      bool disp = (d > 0) ? (x.close - x.open >= 1.5 * avg) : (x.open - x.close >= 1.5 * avg);
      if(!opp || !disp) continue;
      if((d > 0) ? (b.high > extL + 0.25 * avg) : (b.low < extH - 0.25 * avg)) continue;   // not at the extreme
      bool touched = false;
      for(int m = k - 2; m >= 12; m--)
         if((d > 0) ? (q[m].low <= b.high) : (q[m].high >= b.low)) { touched = true; break; }
      if(touched) continue;
      if(price < b.low - 0.1 * avg || price > b.high + 0.1 * avg) continue;
      return ((d > 0) ? (t.r[0].close > t.r[0].open) : (t.r[0].close < t.r[0].open));
     }
   return false;
  }

// SBO "swing breakout": first close beyond the newest fresh (never traded through)
// swing high / low of a, by a small buffer, with a real body (pending-stop style entry).
bool SwingBreak(CTFAnalyzer *a, CTrigger *t, const int d)
  {
   if(a.atr <= 0.0) return false;
   int ns = (d > 0) ? a.nHi : a.nLo;
   double buf = 0.05 * a.atr;
   for(int s = 0; s < ns && s < 4; s++)
     {
      int    k = (d > 0) ? a.swHiIdx[s] : a.swLoIdx[s];
      double L = (d > 0) ? a.swHi[s] : a.swLo[s];
      bool fresh = true;
      for(int m = k - 1; m >= 0; m--)
         if((d > 0) ? (a.r[m].high > L) : (a.r[m].low < L)) { fresh = false; break; }
      if(!fresh) continue;
      double lv = (d > 0) ? L + buf : L - buf;
      double body = MathAbs(t.r[0].close - t.r[0].open);
      double bmin = (InpAggressive ? 0.2 : 0.3) * t.atr;
      if(d > 0) return (t.r[0].close > lv && t.r[1].close <= lv && t.r[0].close > t.r[0].open && body >= bmin);
      return (t.r[0].close < lv && t.r[1].close >= lv && t.r[0].close < t.r[0].open && body >= bmin);
     }
   return false;
  }

string NewStratLine(void)
  {
   string s = "";
   if(InpUse1C)   s += "1C ";
   if(InpUseSESS) s += "SESS ";
   if(InpUseORB)  s += "ORB ";
   if(InpUseCCT)  s += "CCT ";
   if(InpUseLQB)  s += "LQB ";
   if(InpUseSBO)  s += "SBO ";
   return "New      : " + ((s == "") ? "all OFF" : s + "ON") +
          StringFormat(" | %sHP score %d", (InpAggressive ? "AGGRESSIVE | " : ""), InpHPMinScore);
  }

//+------------------------------------------------------------------+
//| Setup evaluation                                                 |
//+------------------------------------------------------------------+
// Direction normal entries may take for engine e (0 = none).
int TradeDir(const int e)
  {
   int h = AHi(e).bias, l = ALo(e).bias;
   if(l != 0 && h != -l) return l;                     // bias agrees (or higher TF neutral)
   return AMi(e).bias;                                 // conflict / neutral: follow the faster trend
                                                       // (scalp M5, swing H1) so volatile moves are traded
  }

void AddTag(SigResult &s, const string tg)
  {
   if(StringFind(s.tags, tg) >= 0) return;
   s.tags = (s.tags == "") ? tg : s.tags + "+" + tg;
   s.strat++;
  }

//+------------------------------------------------------------------+
//| DXY (US Dollar Index) strength - confluence only, never blocks   |
//| Gold / BTC / ETH / Oil are priced in USD: strong dollar favours  |
//| SELL, weak dollar favours BUY. Uses the broker's DXY symbol, or  |
//| builds the index from EURUSD, USDJPY, GBPUSD, USDCAD, USDSEK and |
//| USDCHF. If neither is available DXY is simply ignored.           |
//+------------------------------------------------------------------+
string   g_dxySym   = "";      // real index symbol, "" if synthetic / none
bool     g_dxySynth = false;
string   g_dxyPair[6];
int      g_dxyDir   = 0;       // +1 dollar up, -1 dollar down, 0 flat
bool     g_dxyStrong = false;
double   g_dxyLast  = 0.0, g_dxyPct = 0.0, g_dxyDay = 0.0;
datetime g_dxyTime  = 0;

bool DxyHas(const string nm)
  {
   bool cust = false;
   if(!SymbolExist(nm, cust)) return false;
   return SymbolSelect(nm, true);
  }

void DxyInit(void)
  {
   g_dxySym = ""; g_dxySynth = false; g_dxyDir = 0; g_dxyStrong = false; g_dxyLast = 0.0; g_dxyTime = 0;
   string up = _Symbol; StringToUpper(up);
   int    u  = StringFind(up, "USD", 3);
   string sfx = (u >= 0) ? StringSubstr(_Symbol, u + 3) : "";
   string names[] = {"DXY", "USDX", "DX", "USDINDEX", "DOLLARINDEX", "USIDX", "DXY_Z", "DX.F"};
   for(int i = 0; i < ArraySize(names); i++)
     {
      if(sfx != "" && DxyHas(names[i] + sfx)) { g_dxySym = names[i] + sfx; return; }
      if(DxyHas(names[i]))                    { g_dxySym = names[i];       return; }
     }
   string base[] = {"EURUSD", "USDJPY", "GBPUSD", "USDCAD", "USDSEK", "USDCHF"};
   for(int i = 0; i < 6; i++)
     {
      if(sfx != "" && DxyHas(base[i] + sfx)) g_dxyPair[i] = base[i] + sfx;
      else if(DxyHas(base[i]))               g_dxyPair[i] = base[i];
      else return;                                     // no index available
     }
   g_dxySynth = true;
  }

double DxyEma(const double &a[], const int n, const int per)
  {
   double k = 2.0 / (per + 1.0), e = a[0];
   for(int i = 1; i < n; i++) e = a[i] * k + e * (1.0 - k);
   return e;
  }

// H1 closes of the index, oldest first; refreshed every 5 minutes
void DxyUpdate(void)
  {
   if(g_dxySym == "" && !g_dxySynth) return;
   if(TimeCurrent() - g_dxyTime < 300) return;
   g_dxyTime = TimeCurrent();
   const int N = 80;
   double dx[];
   ArrayResize(dx, N);
   if(g_dxySym != "")
     {
      if(CopyClose(g_dxySym, PERIOD_H1, 0, N, dx) != N) return;
     }
   else
     {
      double w[] = {-0.576, 0.136, -0.119, 0.091, 0.042, 0.036};
      ArrayInitialize(dx, 50.14348112);
      for(int j = 0; j < 6; j++)
        {
         double c[];
         if(CopyClose(g_dxyPair[j], PERIOD_H1, 0, N, c) != N) return;
         for(int i = 0; i < N; i++)
           {
            if(c[i] <= 0.0) return;
            dx[i] *= MathPow(c[i], w[j]);
           }
        }
     }
   double c0  = dx[N - 1];
   double e20 = DxyEma(dx, N, 20), e50 = DxyEma(dx, N, 50);
   g_dxyLast = c0;
   g_dxyPct  = (e50 > 0.0) ? (c0 - e50) / e50 * 100.0 : 0.0;
   g_dxyDay  = (dx[N - 25] > 0.0) ? (c0 - dx[N - 25]) / dx[N - 25] * 100.0 : 0.0;
   g_dxyDir  = (c0 > e20 && e20 > e50) ? 1 : (c0 < e20 && e20 < e50) ? -1 : 0;
   g_dxyStrong = (g_dxyDir != 0 && MathAbs(g_dxyPct) >= 0.15);
  }

string DxyLine(void)
  {
   if(g_dxySym == "" && !g_dxySynth) return "DXY      : n/a (ignored)";
   if(g_dxyLast <= 0.0)              return "DXY      : loading...";
   string st = (g_dxyDir == 0) ? "FLAT" : (g_dxyStrong ? "STRONG " : "WEAK ") + (g_dxyDir > 0 ? "UP" : "DOWN");
   string fav = (g_dxyDir == 0) ? "-" : (g_dxyDir > 0 ? "SELL" : "BUY");
   return StringFormat("DXY      : %.2f %s %+.2f%% -> %s", g_dxyLast, st, g_dxyDay, fav);
  }

void Evaluate(const int e, const int d, SigResult &s)
  {
   s.ok = false; s.high = false; s.fastOnly = false; s.strat = 0; s.conf = 0; s.tags = "";
   CTFAnalyzer *hi = AHi(e);
   CTFAnalyzer *lo = ALo(e);
   CTFAnalyzer *mi = AMi(e);
   CTrigger    *t  = TTr(e);
   if(lo.atr <= 0.0 || mi.atr <= 0.0 || t.atr <= 0.0 || t.n < 31) return;

   //--- bias gate (scalp: when H1 is NEUTRAL after a CHoCH, follow H4 if M5 structure agrees)
   //    v1.13 aggressive: with no trend at all (NEUTRAL) only the reversal setups
   //    SESS / CCT / LQB may trade - never against a trend.
   int  td      = TradeDir(e);
   bool neutral = (InpAggressive && td == 0);
   if(td != d && !neutral) return;
   bool strong = (hi.bias == d && lo.bias == d);

   int    k     = (d > 0) ? 0 : 1;
   double price = (d > 0) ? Ask() : Bid();
   double tol   = 0.25 * lo.atr;
   bool   conf  = Confirm(t, d);

   bool inOB  = lo.obOk[k]  && InZone(price, lo.obBot[k],  lo.obTop[k],  tol);
   bool inFVG = lo.fvgOk[k] && InZone(price, lo.fvgBot[k], lo.fvgTop[k], 0.5 * tol);
   bool keyNr = NearKey(price, tol, 2);
   bool hvnNr = NearHVN(lo, price, tol);

   bool fast = false;
   if(!neutral)
   {
   //--- SWEEP (+FVG): sweep + displacement + MSS, then retracement
   if(mi.swpOk[k] && conf)
     {
      double ext = mi.swpExt[k], post = mi.swpPost[k];
      if(post != ext)
        {
         double retr = (d > 0) ? (post - price) / (post - ext) : (price - post) / (ext - post);
         if(retr >= 0.3 && retr <= 1.0)
           {
            AddTag(s, "SWEEP");
            if(mi.fvgOk[k] && InZone(price, mi.fvgBot[k], mi.fvgTop[k], 0.1 * mi.atr)) AddTag(s, "FVG");
           }
        }
     }
   //--- OB tap
   if(inOB && conf) { AddTag(s, "OB"); if(lo.obFresh[k]) s.conf++; }
   //--- FVG retrace
   if(inFVG && conf) AddTag(s, "FVG");
   //--- Fibonacci golden zone / OTE
   if(lo.legOk[k] && conf)
     {
      double span = MathAbs(lo.legB[k] - lo.legA[k]);
      if(span > 0.0)
        {
         double rr = (d > 0) ? (lo.legB[k] - price) / span : (price - lo.legB[k]) / span;
         if(rr >= 0.5 && rr <= 0.786) { AddTag(s, (rr >= 0.618) ? "OTE" : "FIB"); if(rr >= 0.618) s.conf++; }
        }
     }
   //--- breakout + retest
   if(mi.brkOk[k] && conf) AddTag(s, "BRK");
   //--- 3-candle sequence at a zone or with the trend
   if(Three(t, d) && (inOB || inFVG || keyNr || hvnNr || EmaStack(t, d))) AddTag(s, "3C");
   //--- supply/demand key level or volume profile reaction
   if(conf && (keyNr || hvnNr)) AddTag(s, "SD/VP");
   //--- fast EMA scalp
   fast = FastScalp(t, d);
   if(fast) AddTag(s, "EMA");
   //--- v1.12 strategies (v1.13 aggressive: 1C enters on the first tap, no confirmation wait)
   if(InpUse1C && (conf || InpAggressive) && OneCandle(mi, d, price)) AddTag(s, "1C");
   if(e == ENG_SCALP && InpUseORB && OrbRetest(t, d)) AddTag(s, "ORB");
   if(InpUseSBO && SwingBreak(lo, t, d)) AddTag(s, "SBO");
   }
   //--- reversal setups (also with a NEUTRAL trend in aggressive mode)
   if(e == ENG_SCALP)
     {
      if(InpUseSESS && SessionSweep(t, d))    AddTag(s, "SESS");
      if(InpUseCCT  && CCTSetup(t, d))        AddTag(s, "CCT");
      if(InpUseLQB  && LiqBlock(t, d, price)) AddTag(s, "LQB");
     }

   if(s.strat == 0) return;
   bool brkType = (StringFind(s.tags, "BRK") >= 0 || StringFind(s.tags, "SBO") >= 0 || StringFind(s.tags, "ORB") >= 0);
   if(!brkType && KeyBlock(price, 0.5 * lo.atr, d)) return;

   s.conf += s.strat;
   if(strong) s.conf++;
   if((d > 0 && price > lo.ema200) || (d < 0 && price < lo.ema200)) s.conf++;
   if(keyNr) s.conf++;
   if(hvnNr) s.conf++;
   if(Divergence(t, d)) s.conf++;
   if(VolumeSpike(t)) s.conf++;

   //--- DXY: dollar against the trade direction = confluence, never a block
   int  dxFav     = -g_dxyDir;                         // USD-priced symbols move opposite the dollar
   bool dxAgainst = (g_dxyStrong && dxFav == -d);
   if(g_dxyDir != 0 && dxFav == d) { s.conf++; if(g_dxyStrong) s.conf++; s.tags += "+DXY"; } // tag only, not a strategy

   s.ok       = true;
   //--- high probability (lot x HighProbMult)
   //    v1.13: score InpHPMinScore (default 4, was 5); WEAK bias also allowed with 2+ setups and
   //    score + 2 (InpHPWeakBias). Aggressive mode keeps the win rate up: the micro trend
   //    (scalp M5 / swing H1) must agree and the dollar must not be against the trade at all.
   int  hpStrat = g_isGold ? 1 : 2;                    // Gold: 1 setup + score is enough for 5X
   bool hpBias  = strong || (InpHPWeakBias && lo.bias == d && s.strat >= 2 && s.conf >= InpHPMinScore + 2);
   bool hpQual  = !InpAggressive || (mi.bias == d && !(g_dxyDir != 0 && dxFav == -d));
   s.high     = (!neutral && hpBias && s.strat >= hpStrat && s.conf >= InpHPMinScore && !dxAgainst && hpQual);
   s.fastOnly = (s.strat == 1 && fast);
  }

//+------------------------------------------------------------------+
//| Entries                                                          |
//+------------------------------------------------------------------+
void TryEntry(const int e)
  {
   if(g_halted)                { g_entryState[e] = "halted (Max DD)"; return; }
   if(g_closing[e])            { g_entryState[e] = "closing basket"; return; }
   if(SpreadPrice() > g_maxSpread)
     { g_entryState[e] = StringFormat("spread %.2f > %.2f", SpreadPrice(), g_maxSpread); return; }
   if(WeekendWindow())         { g_entryState[e] = "Friday close window"; return; }

   SigResult s;
   int dir = 1;
   Evaluate(e, 1, s);
   if(!s.ok) { dir = -1; Evaluate(e, -1, s); }
   if(!s.ok) { g_entryState[e] = "waiting for setup"; return; }

   bool trapRe = (g_trapDir[e] == dir && TimeCurrent() < g_trapUntil[e]);
   if(!trapRe && SameDirAgainst(e, dir))
     { g_entryState[e] = "same side already against - no averaging"; return; }
   if(!trapRe && e == ENG_SCALP && s.fastOnly && SameDirScalpLoser(dir))
     { g_entryState[e] = "EMA scalp skipped (same side in loss)"; return; }

   double lot    = InpLot * (s.high ? InpHighProbMult : 1.0);
   double vmax   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   int    chunks = (vmax > 0.0) ? (int)MathCeil(lot / vmax - 1e-9) : 1;
   if(chunks < 1) chunks = 1;
   if(g_np + CountUnhedged() + 2 * chunks > InpLegs)
     { g_entryState[e] = StringFormat("legs full (%d/%d, room kept for hedges)", g_np, InpLegs); return; }

   string cmt = (e == ENG_SCALP ? "SC|" : "SW|") + (trapRe ? "TRAP|" : "") + (s.high ? "HP|" : "") + s.tags;
   cmt = StringSubstr(cmt, 0, 30);
   if(OpenSplit(g_magic[e], dir, lot, cmt) > 0)
     {
      g_lastSignal[e] = StringFormat("%s %.2f %s%s @%s", (dir > 0 ? "BUY" : "SELL"), lot, (s.high ? "HP " : ""),
                                     s.tags, TimeToString(TimeCurrent(), TIME_MINUTES));
      g_entryState[e] = trapRe ? "trap re-entry sent" : "order sent";
      if(trapRe) { g_trapDir[e] = 0; g_trapUntil[e] = 0; }
      PrintFormat("%s entry: %s (score %d)", (e == ENG_SCALP ? "Scalp" : "Swing"), g_lastSignal[e], s.conf);
      ReadPositions();
     }
  }

//+------------------------------------------------------------------+
//| Hedge manager                                                    |
//+------------------------------------------------------------------+
bool OpenHedge(const int i)
  {
   if(g_np >= 2 * InpLegs) { Print("Hedge skipped: hard order cap reached."); return false; }
   PosInfo p = g_pos[i];
   string cmt = "H" + IntegerToString((long)p.ticket);
   if(!SendMarket(p.magic, -p.dir, p.vol, cmt)) return false;
   PrintFormat("Hedge opened for #%I64u (%s %.2f)", p.ticket, (p.dir > 0 ? "BUY" : "SELL"), p.vol);
   ReadPositions();
   return true;
  }

void ManageHedges(const bool swingBar)
  {
   for(int i = 0; i < g_np; i++)
     {
      if(g_pos[i].hedge) continue;                       // never a hedge of a hedge
      if(HedgeIdxOf(g_pos[i].ticket) >= 0) continue;
      double ref = GVGet(g_pos[i].ticket, "R", g_pos[i].open);
      bool   go  = false;
      if(g_pos[i].eng == ENG_SCALP)
        {
         double adv = (g_pos[i].dir > 0) ? ref - Bid() : Ask() - ref;
         go = (adv >= g_hedgeDist);
        }
      else if(swingBar && g_pos[i].net < 0 && tH1.n > 0)
        {
         // swing: H1 close beyond the last H4 swing below (buy) / above (sell) the entry
         if(g_pos[i].dir > 0)
           {
            double edge = MathMin(g_pos[i].open, ref);
            for(int s = 0; s < aH4.nLo; s++)
               if(aH4.swLo[s] < edge) { go = (tH1.r[0].close < aH4.swLo[s]); break; }
           }
         else
           {
            double edge = MathMax(g_pos[i].open, ref);
            for(int s = 0; s < aH4.nHi; s++)
               if(aH4.swHi[s] > edge) { go = (tH1.r[0].close > aH4.swHi[s]); break; }
           }
        }
      if(go && OpenHedge(i)) return;                     // positions re-read; next tick continues
     }
  }

// Hedge unlock: bias still with the original and a confirmation candle appears.
// Trap: the hedge was triggered, then price came back and the trend resumes in
// the original order's direction. The hedge is closed around breakeven (at most
// about the spread cost) so no locked loss builds up, and one re-entry in the
// trend direction is allowed for a short time (comment "TRAP").
bool ManageTrap(const bool scalpBar, const bool swingBar)
  {
   for(int i = 0; i < g_np; i++)
     {
      if(!g_pos[i].hedge) continue;
      int pi = FindIdx(g_pos[i].parent);
      if(pi < 0) continue;
      int    e  = g_pos[i].eng;
      int    pd = g_pos[pi].dir;
      double mn = MinNet(g_pos[i].vol);
      double hn = g_pos[i].net;
      if(hn >= mn || hn < -1.5 * mn) continue;          // profit: unlock/trail handles it | deep loss: wait
      if(TradeDir(e) != pd && AMi(e).bias != pd) continue;
      double hpk  = GVGet(g_pos[i].ticket, "P", g_pos[i].open);
      double ran  = (g_pos[i].dir > 0) ? hpk - g_pos[i].open : g_pos[i].open - hpk;
      double need = (e == ENG_SCALP) ? 0.25 * g_hedgeDist : 0.5 * AMi(e).atr;
      bool   bar  = (e == ENG_SCALP) ? scalpBar : swingBar;
      bool   trap = (need > 0.0 && ran >= need) || (bar && Confirm(TTr(e), pd));
      if(!trap) continue;
      ulong pt = g_pos[i].parent, ht = g_pos[i].ticket;
      if(!ClosePos(ht))
        {
         PrintFormat("Trap close of hedge #%I64u failed: %u %s", ht, trade.ResultRetcode(), trade.ResultRetcodeDescription());
         continue;
        }
      GVSet(pt, "R", (pd > 0) ? Bid() : Ask());           // next hedge needs a fresh full move
      g_trapDir[e]   = pd;
      g_trapUntil[e] = TimeCurrent() + ((e == ENG_SCALP) ? 15 * 60 : 4 * 3600);
      PrintFormat("TRAP: hedge #%I64u closed near breakeven (net %.2f), trend back to %s - re-entry allowed",
                  ht, hn, (pd > 0 ? "BUY" : "SELL"));
      ReadPositions();
      return true;
     }
   return false;
  }

bool ManageUnlock(const int e)
  {
   for(int i = 0; i < g_np; i++)
     {
      if(!g_pos[i].hedge || g_pos[i].eng != e) continue;
      int pi = FindIdx(g_pos[i].parent);
      if(pi < 0 || g_pos[pi].net >= 0) continue;
      if(g_pos[i].net < MinNet(g_pos[i].vol)) continue;
      int pd = g_pos[pi].dir;
      if(ALo(e).bias == pd && Confirm(TTr(e), pd))
         return BookPosition(i, (e == ENG_SCALP), "hedge unlock");
     }
   return false;
  }

//+------------------------------------------------------------------+
//| Smart trailing + market-based profit booking                     |
//+------------------------------------------------------------------+
bool ManageTrailing(const bool scalpBar, const bool swingBar)
  {
   for(int i = 0; i < g_np; i++)
     {
      int    e   = g_pos[i].eng;
      int    pd  = g_pos[i].dir;
      double atr = AMi(e).atr;
      if(atr <= 0.0) continue;
      double price = (pd > 0) ? Bid() : Ask();
      double fav   = (pd > 0) ? price - g_pos[i].open : g_pos[i].open - price;
      double peak  = GVGet(g_pos[i].ticket, "P", g_pos[i].open);
      if((pd > 0 && price > peak) || (pd < 0 && price < peak)) { peak = price; GVSet(g_pos[i].ticket, "P", peak); }
      bool inProfit = (g_pos[i].net >= MinNet(g_pos[i].vol));

      //--- regime: wide trail with the bias, tight when neutral or against
      int lb = ALo(e).bias, hb = AHi(e).bias;
      double k;
      if(lb == pd && hb == pd) k = (e == ENG_SCALP) ? 1.0  : 2.0;
      else if(lb == pd)        k = (e == ENG_SCALP) ? 0.7  : 1.4;
      else if(lb == 0)         k = (e == ENG_SCALP) ? 0.45 : 0.8;
      else                     k = (e == ENG_SCALP) ? 0.25 : 0.5;

      if(inProfit)
        {
         bool bar = (e == ENG_SCALP) ? scalpBar : swingBar;
         if(bar)
           {
            CTrigger *t = TTr(e);
            if(Engulf(t, -pd) || Three(t, -pd) || AMi(e).bias == -pd) return BookPosition(i, true, "reversal signal");
            if(lb == -pd) return BookPosition(i, true, "bias flip");
           }
         double tgt = NextTarget(e, pd, g_pos[i].open + pd * 0.3 * atr);
         if(tgt > 0.0 && ((pd > 0 && price >= tgt) || (pd < 0 && price <= tgt)))
           {
            if(e == ENG_SCALP && !g_pos[i].hedge) return BookPosition(i, true, "liquidity target");
            k = MathMin(k, (e == ENG_SCALP) ? 0.3 : 0.5); // hedge / swing: keep riding, trail tight
           }
        }

      bool   liveHedge = (g_pos[i].hedge && FindIdx(g_pos[i].parent) >= 0);
      if(liveHedge)                                    // hedge: smart + tight trail
         k = MathMin(k, (lb == pd) ? ((e == ENG_SCALP) ? 0.6 : 1.2)
                                   : ((e == ENG_SCALP) ? 0.25 : 0.5));
      double act = ((e == ENG_SCALP) ? 0.6 : 1.0) * atr * (liveHedge ? 0.7 : 1.0);
      if(fav < act) continue;
      double lvl = (pd > 0) ? peak - k * atr : peak + k * atr;
      if(e == ENG_SWING)                               // trail behind the H1 structure
        {
         if(pd > 0 && aH1.nLo > 0 && aH1.swLo[0] > g_pos[i].open) lvl = MathMax(lvl, aH1.swLo[0] - 0.1 * atr);
         if(pd < 0 && aH1.nHi > 0 && aH1.swHi[0] < g_pos[i].open) lvl = MathMin(lvl, aH1.swHi[0] + 0.1 * atr);
        }
      bool hit = (pd > 0) ? (price <= lvl) : (price >= lvl);
      if(hit && inProfit) return BookPosition(i, true, "smart trail");
     }
   return false;
  }

// Group exit per engine: trail the combined net once buys+sells are in profit.
void ManageGroup(const int e)
  {
   double net = 0, lots = 0, bl = 0, sl = 0;
   int cnt = 0;
   for(int i = 0; i < g_np; i++)
     {
      if(g_pos[i].eng != e) continue;
      net += g_pos[i].net; lots += g_pos[i].vol; cnt++;
      if(g_pos[i].dir > 0) bl += g_pos[i].vol; else sl += g_pos[i].vol;
     }
   if(cnt < 2) { g_grpActive[e] = false; g_grpPeak[e] = 0; return; }
   double atr = AMi(e).atr;
   if(atr <= 0.0) return;
   double thr = MathMax(2.0 * MinNet(lots), lots * ValuePerUnit() * 0.3 * atr);
   if(!g_grpActive[e])
     {
      if(net >= thr) { g_grpActive[e] = true; g_grpPeak[e] = net; }
      return;
     }
   g_grpPeak[e] = MathMax(g_grpPeak[e], net);
   int nd = (bl > sl) ? 1 : ((sl > bl) ? -1 : 0);
   int lb = ALo(e).bias;
   double give = (nd != 0 && lb == nd) ? 0.35 : ((lb == 0) ? 0.25 : 0.15);
   if(net <= g_grpPeak[e] * (1.0 - give))
     {
      if(net >= MinNet(lots)) CloseEngine(e, StringFormat("group trail, net %.2f", net));
      else if(net < 0.0) { g_grpActive[e] = false; g_grpPeak[e] = 0; }
     }
  }

//+------------------------------------------------------------------+
//| Chart drawing                                                    |
//+------------------------------------------------------------------+
bool CanDraw(void)
  {
   if(!InpShowDashboard) return false;
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return false;
   return true;
  }

void DrawText(const string nm, const datetime t, const double p, const string txt, const color clr, const ENUM_ANCHOR_POINT anc)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_TEXT, 0, t, p);
   ObjectMove(0, nm, 0, t, p);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, nm, OBJPROP_ANCHOR, anc);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void DrawHLine(const string nm, const double p, const color clr, const int width, const ENUM_LINE_STYLE st)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_HLINE, 0, 0, p);
   ObjectSetDouble(0, nm, OBJPROP_PRICE, p);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, st);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void DrawRect(const string nm, const datetime t1, const double p1, const datetime t2, const double p2, const color clr)
  {
   if(ObjectFind(0, nm) < 0) ObjectCreate(0, nm, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectMove(0, nm, 0, t1, p1);
   ObjectMove(0, nm, 1, t2, p2);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, nm, OBJPROP_FILL, true);
   ObjectSetInteger(0, nm, OBJPROP_BACK, true);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
  }

void DrawLevels(void)
  {
   ObjectsDeleteAll(0, OBJ + "KL");
   datetime tx = TimeCurrent();
   for(int i = 0; i < g_klN; i++)
     {
      color clr = clrSilver;
      if(StringFind(g_klName[i], "High") >= 0)       clr = clrTomato;
      else if(StringFind(g_klName[i], "Low") >= 0)   clr = clrMediumSeaGreen;
      else if(StringFind(g_klName[i], "Close") >= 0) clr = clrDodgerBlue;
      int width = (g_klW[i] >= 4) ? 2 : 1;
      ENUM_LINE_STYLE st = (g_klW[i] <= 2) ? STYLE_DOT : STYLE_DASH;
      DrawHLine(OBJ + "KL_L" + IntegerToString(i), g_kl[i], clr, width, st);
      DrawText(OBJ + "KL_T" + IntegerToString(i), tx, g_kl[i], g_klName[i], clr, ANCHOR_LEFT_LOWER);
     }
  }

void DrawStructure(void)
  {
   ObjectsDeleteAll(0, OBJ + "ST");
   for(int j = 0; j < aH1.nHi - 1 && j < 8; j++)
     {
      string tx = (aH1.swHi[j] > aH1.swHi[j+1]) ? "HH" : "LH";
      DrawText(OBJ + "ST_H" + IntegerToString(j), aH1.r[aH1.swHiIdx[j]].time, aH1.swHi[j], tx, clrGold, ANCHOR_LOWER);
     }
   for(int j = 0; j < aH1.nLo - 1 && j < 8; j++)
     {
      string tx = (aH1.swLo[j] > aH1.swLo[j+1]) ? "HL" : "LL";
      DrawText(OBJ + "ST_L" + IntegerToString(j), aH1.r[aH1.swLoIdx[j]].time, aH1.swLo[j], tx, clrAqua, ANCHOR_UPPER);
     }
  }

void DrawZones(void)
  {
   ObjectsDeleteAll(0, OBJ + "ZN");
   datetime now = TimeCurrent();
   if(aH1.obOk[0])  DrawRect(OBJ + "ZN_OBB",  aH1.obTime[0],  aH1.obTop[0],  now, aH1.obBot[0],  C'20,70,40');
   if(aH1.obOk[1])  DrawRect(OBJ + "ZN_OBS",  aH1.obTime[1],  aH1.obTop[1],  now, aH1.obBot[1],  C'90,30,30');
   if(aH1.fvgOk[0]) DrawRect(OBJ + "ZN_FVGB", aH1.fvgTime[0], aH1.fvgTop[0], now, aH1.fvgBot[0], C'30,60,90');
   if(aH1.fvgOk[1]) DrawRect(OBJ + "ZN_FVGS", aH1.fvgTime[1], aH1.fvgTop[1], now, aH1.fvgBot[1], C'80,40,90');
   int k = (aH1.bias >= 0) ? 0 : 1;
   if(aH1.legOk[k])
     {
      double span = aH1.legB[k] - aH1.legA[k];
      double p1 = aH1.legB[k] - 0.618 * span, p2 = aH1.legB[k] - 0.786 * span;
      DrawRect(OBJ + "ZN_OTE", aH1.legTB[k], p1, now, p2, C'90,80,20');
      DrawText(OBJ + "ZN_OTET", now, p1, "OTE 0.618-0.786", clrGold, ANCHOR_LEFT_LOWER);
     }
   ObjectsDeleteAll(0, OBJ + "VP");
   if(aH1.poc > 0.0) DrawHLine(OBJ + "VP_POC", aH1.poc, clrOrange, 2, STYLE_SOLID);
   for(int i = 0; i < aH1.nHvn && i < 6; i++)
      DrawHLine(OBJ + "VP_HVN" + IntegerToString(i), aH1.hvn[i], clrSandyBrown, 1, STYLE_DASHDOT);
  }

//+------------------------------------------------------------------+
//| Dashboard                                                        |
//+------------------------------------------------------------------+
void CreateDashboard(void)
  {
   string bg = OBJ + "DB_BG";
   if(ObjectFind(0, bg) < 0) ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, 8);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, 22);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, 380);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, 17 * DASH_LINES + 12);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'18,22,30');
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDimGray);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
   for(int i = 0; i < DASH_LINES; i++)
     {
      string nm = OBJ + "DB_" + IntegerToString(i);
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

void DashLine(const int i, const string txt, const color clr)
  {
   string nm = OBJ + "DB_" + IntegerToString(i);
   ObjectSetString(0, nm, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clr);
  }

string BiasLine(const int e)
  {
   int h = AHi(e).bias, l = ALo(e).bias, d = TradeDir(e);
   if(d == 0) return InpAggressive ? "NO TREND (reversals only)" : "NO TRADE";
   string side = (d > 0) ? "BUY" : "SELL";
   if(l == d && h == d) return "STRONG " + side;
   if(l == d)           return "WEAK " + side;
   return ((e == ENG_SCALP) ? "M5 TREND " : "H1 TREND ") + side;
  }

void UpdateDashboard(void)
  {
   if(!CanDraw()) return;
   static uint last = 0;
   uint now = GetTickCount();
   if(now - last < 500) return;
   last = now;

   int    nb = 0, ns = 0, nh = 0;
   double lb = 0, ls = 0, net0 = 0, net1 = 0;
   for(int i = 0; i < g_np; i++)
     {
      if(g_pos[i].dir > 0) { nb++; lb += g_pos[i].vol; } else { ns++; ls += g_pos[i].vol; }
      if(g_pos[i].hedge) nh++;
      if(g_pos[i].eng == ENG_SCALP) net0 += g_pos[i].net; else net1 += g_pos[i].net;
     }
   double comb = net0 + net1;
   string cur  = AccountInfoString(ACCOUNT_CURRENCY);
   string st   = g_halted ? "HALTED - Max DD hit (reload / change input)" : ((g_closing[0] || g_closing[1]) ? "CLOSING BASKET" : "ACTIVE");

   DashLine(0,  StringFormat("SMC TREND HEDGE EA  [%s]  %s", g_symTag, _Symbol), clrGold);
   DashLine(1,  "Status   : " + st, g_halted ? clrTomato : clrWhiteSmoke);
   DashLine(2,  StringFormat("Scalp    : H4 %s | H1 %s -> %s", BiasStr(aH4.bias), BiasStr(aH1.bias), BiasLine(ENG_SCALP)), clrWhiteSmoke);
   DashLine(3,  StringFormat("Swing    : D1 %s | H4 %s -> %s", BiasStr(aD1.bias), BiasStr(aH4.bias), BiasLine(ENG_SWING)), clrWhiteSmoke);
   DashLine(4,  StringFormat("Buy      : %d orders | %.2f lots", nb, lb), clrDodgerBlue);
   DashLine(5,  StringFormat("Sell     : %d orders | %.2f lots", ns, ls), clrOrange);
   DashLine(6,  StringFormat("Hedges   : %d", nh), clrWhiteSmoke);
   DashLine(7,  StringFormat("Scalp net: %.2f %s", net0, cur), net0 >= 0 ? clrLimeGreen : clrTomato);
   DashLine(8,  StringFormat("Swing net: %.2f %s", net1, cur), net1 >= 0 ? clrLimeGreen : clrTomato);
   DashLine(9,  StringFormat("COMBINED : %.2f %s", comb, cur), comb >= 0 ? clrLimeGreen : clrTomato);
   DashLine(10, StringFormat("Group    : scalp %s | swing %s",
                             (g_grpActive[0] ? StringFormat("TRAIL %.2f", g_grpPeak[0]) : "-"),
                             (g_grpActive[1] ? StringFormat("TRAIL %.2f", g_grpPeak[1]) : "-")), clrWhiteSmoke);
   DashLine(11, StringFormat("DD       : %.2f%%  (max %.1f%%)", CurrentDDPct(), InpMaxDDPercent), clrWhiteSmoke);
   DashLine(12, StringFormat("Spread   : %.2f  (max %.2f)", SpreadPrice(), g_maxSpread),
            SpreadPrice() > g_maxSpread ? clrTomato : clrWhiteSmoke);
   DashLine(13, StringFormat("Legs     : %d / %d   Lot %.2f  HP x%.1f", g_np, InpLegs, InpLot, InpHighProbMult), clrWhiteSmoke);
   DashLine(14, "Scalp    : " + g_entryState[ENG_SCALP] + " | " + g_lastSignal[ENG_SCALP], clrSilver);
   DashLine(15, "Swing    : " + g_entryState[ENG_SWING] + " | " + g_lastSignal[ENG_SWING], clrSilver);
   DashLine(16, StringFormat("Hedge at : scalp %.2f against | swing H4 structure break", g_hedgeDist), clrSilver);
   DashLine(17, DxyLine(), (g_dxyDir > 0) ? clrTomato : (g_dxyDir < 0) ? clrLimeGreen : clrSilver);
   DashLine(18, NewStratLine(), clrSilver);
   ChartRedraw(0);
  }

//+------------------------------------------------------------------+
//| Init / Deinit                                                    |
//+------------------------------------------------------------------+
int OnInit(void)
  {
   if(InpLot <= 0.0 || InpLegs < 2 || InpHighProbMult < 1.0 || InpGoldHedgeUSD <= 0.0 || InpBTCHedgeUSD <= 0.0 ||
      InpETHHedgeUSD <= 0.0 || InpOilHedgeUSD <= 0.0 || InpETHMaxSpread <= 0.0 || InpOilMaxSpread <= 0.0 ||
      InpMaxDDPercent < 0.0 || InpMaxDDPercent >= 100.0 || InpGoldMaxSpread <= 0.0 || InpBTCMaxSpread <= 0.0)
     {
      Print("Invalid inputs: Lot > 0, Legs >= 2, multiplier >= 1, hedge/spread > 0, Max DD 0..99.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpHPMinScore < 1 || InpHPMinScore > 20)
     {
      Print("Invalid HP min score: 1..20.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if(InpORBHour < 0 || InpORBHour > 23 || InpORBMinute < 0 || InpORBMinute > 59)
     {
      Print("Invalid ORB time: hour 0..23, minute 0..59.");
      return INIT_PARAMETERS_INCORRECT;
     }
   if((ENUM_ACCOUNT_MARGIN_MODE)AccountInfoInteger(ACCOUNT_MARGIN_MODE) != ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
     {
      Print("A HEDGING account is required (buy and sell on the same symbol).");
      return INIT_FAILED;
     }
   string up = _Symbol;
   StringToUpper(up);
   g_isGold = (StringFind(up, "XAU") >= 0 || StringFind(up, "GOLD") >= 0);
   g_isBTC  = (!g_isGold && StringFind(up, "BTC") >= 0);
   g_isETH  = (!g_isGold && !g_isBTC && StringFind(up, "ETH") >= 0);
   g_isOil  = (!g_isGold && !g_isBTC && !g_isETH &&
               (StringFind(up, "USO") >= 0 || StringFind(up, "WTI") >= 0 ||
                StringFind(up, "XTI") >= 0 || StringFind(up, "OIL") >= 0));
   if(!g_isGold && !g_isBTC && !g_isETH && !g_isOil)
     {
      Print("This EA trades Gold, BTC, ETH or US Oil (WTI) only. Symbol: ", _Symbol);
      return INIT_FAILED;
     }
   g_symTag = g_isGold ? "GOLD" : g_isBTC ? "BTC" : g_isETH ? "ETH" : "OIL";
   g_halted    = false;
   g_pendEntry[0] = false; g_pendEntry[1] = false;   // inputs changed / EA reloaded -> trading resumes
   g_hedgeDist = g_isGold ? InpGoldHedgeUSD : InpBTCHedgeUSD;
   g_maxSpread = g_isGold ? InpGoldMaxSpread : InpBTCMaxSpread;
   if(g_isETH) { g_hedgeDist = InpETHHedgeUSD; g_maxSpread = InpETHMaxSpread; }
   if(g_isOil) { g_hedgeDist = InpOilHedgeUSD; g_maxSpread = InpOilMaxSpread; }
   g_magic[ENG_SCALP] = InpMagic;
   g_magic[ENG_SWING] = InpMagic + 1;
   for(int e = 0; e < 2; e++)
     {
      g_closing[e] = false; g_grpActive[e] = false; g_grpPeak[e] = 0;
      g_lastSignal[e] = "-"; g_entryState[e] = "starting";
      g_trapDir[e] = 0; g_trapUntil[e] = 0;
     }

   trade.SetDeviationInPoints((ulong)InpSlippagePoints);
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetMarginMode();
   trade.LogLevel(LOG_LEVEL_ERRORS);

   if(!aD1.Init(PERIOD_D1) || !aH4.Init(PERIOD_H4) || !aH1.Init(PERIOD_H1) || !aM5.Init(PERIOD_M5) ||
      !tM1.Init(PERIOD_M1) || !tH1.Init(PERIOD_H1))
     {
      Print("Indicator handles failed, error ", GetLastError());
      return INIT_FAILED;
     }
   ArrayResize(g_commTicket, 0);
   ArrayResize(g_commValue, 0);
   DxyInit();
   DxyUpdate();
   PrintFormat("DXY source: %s", (g_dxySym != "") ? g_dxySym : (g_dxySynth ? "synthetic (6 FX pairs)" : "not available"));
   if(CanDraw()) CreateDashboard();
   PrintFormat("SMCTrendHedgeEA started on %s (%s): lot %.2f, legs %d, hedge %.2f, max spread %.2f, Max DD %.1f%%",
               _Symbol, g_symTag, InpLot, InpLegs, g_hedgeDist, g_maxSpread, InpMaxDDPercent);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   aD1.Release(); aH4.Release(); aH1.Release(); aM5.Release();
   tM1.Release(); tH1.Release();
   ObjectsDeleteAll(0, OBJ);
  }

//+------------------------------------------------------------------+
//| Main loop                                                        |
//+------------------------------------------------------------------+
void OnTick(void)
  {
   ReadPositions();

   //--- finish a basket close already started
   if(g_closing[ENG_SCALP] || g_closing[ENG_SWING])
     {
      if(g_closing[ENG_SCALP]) CloseEngine(ENG_SCALP, "finishing");
      if(g_closing[ENG_SWING]) CloseEngine(ENG_SWING, "finishing");
      ReadPositions();
      UpdateDashboard();
      return;
     }

   //--- Max DD circuit breaker
   double dd = CurrentDDPct();
   if(InpMaxDDPercent > 0.0 && g_np > 0 && dd >= InpMaxDDPercent)
     {
      if(!g_halted) PrintFormat("MAX DD %.2f%% >= %.2f%%: closing everything, EA stopped until reloaded.", dd, InpMaxDDPercent);
      g_halted = true;
      CloseEngine(ENG_SCALP, "Max DD");
      CloseEngine(ENG_SWING, "Max DD");
      UpdateDashboard();
      return;
     }

   //--- market analysis (each timeframe recalculates once per closed bar)
   bool redraw = UpdateKeyLevels();
   aD1.Update();
   aH4.Update();
   if(aH1.Update()) redraw = true;
   aM5.Update();
   bool scalpBar = tM1.NewBar();
   bool swingBar = tH1.NewBar();
   if(scalpBar) DxyUpdate();
   if(scalpBar) g_pendEntry[ENG_SCALP] = true;         // kept until the entry check really runs
   if(swingBar) g_pendEntry[ENG_SWING] = true;
   if(swingBar) CleanupGV();
   if(redraw && CanDraw()) { DrawLevels(); DrawStructure(); DrawZones(); }

   //--- hedges first (protection), then exits, then entries
   ManageHedges(swingBar);

   ManageGroup(ENG_SCALP);
   ManageGroup(ENG_SWING);
   if(g_closing[ENG_SCALP] || g_closing[ENG_SWING]) { UpdateDashboard(); return; }

   if(scalpBar && ManageUnlock(ENG_SCALP)) { UpdateDashboard(); return; }
   if(ManageTrap(scalpBar, swingBar)) { UpdateDashboard(); return; }
   if(swingBar && ManageUnlock(ENG_SWING)) { UpdateDashboard(); return; }

   if(ManageTrailing(scalpBar, swingBar)) { UpdateDashboard(); return; }

   if(WeekendWindow())
     {
      for(int i = 0; i < g_np; i++)
         if(g_pos[i].net >= MinNet(g_pos[i].vol)) { BookPosition(i, true, "Friday close"); break; }
     }

   if(g_pendEntry[ENG_SCALP]) { g_pendEntry[ENG_SCALP] = false; TryEntry(ENG_SCALP); }
   if(g_pendEntry[ENG_SWING]) { g_pendEntry[ENG_SWING] = false; TryEntry(ENG_SWING); }

   UpdateDashboard();
  }
//+------------------------------------------------------------------+
