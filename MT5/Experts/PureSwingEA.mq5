//+------------------------------------------------------------------+
//| PureSwingEA.mq5                                                  |
//| Swing trades with pure price action, Smart Money, ICT and CRT.   |
//| No indicators. Any symbol, any chart timeframe.                  |
//|                                                                  |
//| RULES (closed candles only, no repaint; SELL is the mirror):     |
//|  1. BIAS: the last close beyond a swing (BOS) on D1 and on H4 is |
//|     up, and D1 makes HH + HL = only BUY. Down with LH + LL =     |
//|     only SELL. Anything else is sideways = no new trade.         |
//|     A swing has 3 candles on each side.                          |
//|  2. SETUPS on M15, with zones from H1, H4 and D1. Eight of the   |
//|     26 tested setups are in the EA:                              |
//|     OTE+FVG   pullback into Fibonacci 0.618-0.79 of the H1 leg,  |
//|               with a fair value gap (FVG) or inverse FVG.        |
//|     FLAG      shallow pullback after a strong H1 leg, close      |
//|               beyond the falling trendline.                      |
//|     BREAKOUT  strong close beyond the high of the last H4 or D1  |
//|               candle, then the first dip into its FVG.           |
//|     TRENDLINE rising H1 trendline and the broken H1 high at the  |
//|               same price.                                        |
//|     ASIA      London sweeps the Asia low, closes back above it   |
//|               with a break of structure, then an FVG retest.     |
//|     CRT H4    low of the last H4 candle swept in this H4 candle, |
//|               then a break of structure on M15.                  |
//|     CRT D1    the last D1 candle swept the low of the day before |
//|               and closed back inside, then a confirmation.       |
//|     SWEEP+BOS+FVG  liquidity below the last H1 swing low is      |
//|               swept, close back above it with a break of         |
//|               structure on M15, then an FVG retest.              |
//|  3. ENTRY: after the signal the EA waits up to 8 candles (M15)   |
//|     for a dip of half an average H1 candle. No dip = no trade.   |
//|  4. ONE TRADE AT A TIME, up to InpMaxEntry entries in it, each   |
//|     of InpLegs orders with InpLots. Every entry needs a new      |
//|     setup, at least half an average H1 candle from the last one: |
//|     DCA      while the SL is on the loss side: only at a better  |
//|              price than the last entry.                          |
//|     PYRAMID  once the SL is at breakeven: only in profit, and    |
//|              only if the SL still covers the new average price.  |
//|  5. EXITS, one common SL for the whole trade:                    |
//|     InpSL = 0: SL beyond the setup and the last H1 swing.        |
//|     InpTP = 0: no target, the trail ends the trade.              |
//|     InpBreakeven = 0: SL to the average price once the price has |
//|     moved as far as the first SL distance.                       |
//|     InpTrailStart = 0: the trail starts right after breakeven.   |
//|     Trail: SL behind the last H1 higher low (lower high). It     |
//|     never moves back.                                            |
//|     Values above 0 are price distances, e.g. 40 = $40 on gold.   |
//|  6. MAX DRAWDOWN (InpMaxDDPct, 0 = off): equity that many %      |
//|     below the highest balance since the EA was attached = all    |
//|     trades of this EA are closed and no new one is opened. Take  |
//|     the EA off the chart and attach it again (or raise the %) to |
//|     go on. Deposits and withdrawals do not count. A broker's     |
//|     credit counts as balance.                                    |
//|                                                                  |
//| NEVER: bigger lots after a loss, grid, hedge, or touching other  |
//| trades. RISK: with DCA all entries share one SL, so the full     |
//| loss is that of up to InpMaxEntry x InpLegs orders.              |
//| Tests, including the years it lost: PureSwingEA_Guide.md         |
//+------------------------------------------------------------------+
#property copyright "PureSwingEA"
#property version   "1.05"
#property description "Swing trades: D1/H4 bias, M15 entries at SMC / ICT / CRT zones, DCA and pyramid in one trade. Test on demo first."

#include <Trade/Trade.mqh>

input group "=== Size ==="
input double InpLots       = 0.01;   // Lot size of each order
input int    InpLegs       = 1;      // Legs: orders per entry (1-10)
input int    InpMaxEntry   = 4;      // Max entries in one trade (1-8)

input group "=== Exits, price distance in $ ==="
input double InpSL         = 0.0;    // SL $ from the first entry (0 = behind the swing)
input double InpTP         = 0.0;    // TP $ from the average price (0 = trail only)
input double InpBreakeven  = 0.0;    // Breakeven after $ (0 = at 1 x SL distance)
input double InpTrailStart = 0.0;    // Trailing start after $ (0 = after breakeven)

input group "=== Protection ==="
input double InpMaxDDPct   = 20.0;   // Max drawdown % (0 = off)

// Fixed settings, the same values as in the tests
const long   MAGIC             = 281500;
const int    PIVOT             = 3;      // candles on each side of a swing
const int    ATR_BARS          = 14;
const int    M15_WINDOW        = 800;    // M15 candles replayed at every new candle
const int    H1_WINDOW         = 1000;
const int    HTF_WINDOW        = 600;    // H4 and D1 candles
const int    MIN_CANDLES       = 60;     // fewer candles than this = no trade
const int    WAIT_BARS         = 8;      // candles to wait for the dip
const double DIP               = 0.50;   // x average H1 candle: dip before the entry
const double GAP               = 0.50;   // x average H1 candle: distance between two entries
const double BUFFER            = 0.25;   // x average candle, beyond a swing
const double MIN_SL            = 1.0;    // x average H1 candle
const double TRAIL_STEP        = 0.05;   // x average H1 candle: smaller SL changes are not sent
const double MAX_SL            = 6.0;    // x average H1 candle
const double FIB_NEAR          = 0.618;
const double FIB_FAR           = 0.79;
const int    COOLDOWN          = 16;     // candles between two signals of the same zone
const int    SWEEP_BARS        = 30;     // candles from the sweep to the break of structure
const int    RETEST_BARS       = 32;     // candles from the break of structure to the FVG retest
const double MAX_SPREAD_PCT_SL = 15.0;   // max spread as % of the SL distance
const double NONE              = 1.0e100;
const int    NOTE_CHARS        = 46;     // characters in one line at the bottom of the dashboard
const int    BOX_WIDTH         = 330;    // dashboard, pixels at 100% screen scaling
const int    ROW_HEIGHT        = 19;

// One timeframe in BUY view: for a SELL all prices are negative.
// Element i holds what is known at the close of candle i.
struct Frame
  {
   datetime t[];
   double   h[];
   double   l[];
   double   c[];
   double   atr[];
   double   ph[];       // last swing high
   double   pl[];       // last swing low
   int      dir[];      // last break of structure
   int      hl[];       // 1 = HH + HL, -1 = LH + LL, 0 = mixed
   double   brk[];      // swing high that was broken last
   double   legA[];     // low of that leg
   double   legB[];     // highest high since then
   double   line[];     // trendline over the last two rising lows, at the next candle
  };

CTrade   trade;
Frame    g_d1;
Frame    g_h4;
Frame    g_h1;
double   g_o[];              // M15 in BUY view, oldest first, closed candles only
double   g_h[];
double   g_l[];
double   g_c[];
double   g_a[];
datetime g_t[];

datetime g_lastBar=0;
datetime g_lastTry=0;
datetime g_lastClose=0;
datetime g_lastModify=0;     // last failed SL change
datetime g_lastDraw=0;
datetime g_lastMark=0;       // candle of the last balance check
int      g_bias=0;           // 1 BUY only, -1 SELL only, 0 no trade
string   g_biasText="";
double   g_h1Range=0.0;      // average H1 candle
double   g_swingLow=0.0;     // last H1 swings, real prices
double   g_swingHigh=0.0;

// first entry that waits for its dip
bool     g_wait=false;
double   g_waitPrice=0.0;    // real price
double   g_waitSL=0.0;       // real price of the setup SL, spread not included
string   g_waitName="";
// new setup while a trade is open
bool     g_add=false;
string   g_addName="";
// orders of the last entry that are not sent yet
int      g_left=0;
datetime g_leftUntil=0;
string   g_leftName="";
// an order that failed can still be filled when only its answer was lost (timeout)
double   g_failLots=-1.0;    // lots of the trade as far as confirmed, -1 = no failed order
double   g_failPrice=0.0;
string   g_failName="";

// the open trade, read again on every tick
int      g_dir=0;
int      g_legs=0;
double   g_lots=0.0;
double   g_avg=0.0;
double   g_sl=0.0;           // the worst SL of all legs, 0 = one has none
double   g_profit=0.0;

string   g_exitWhy="";       // not empty = all legs must be closed
bool     g_draw=false;
string   g_status="Waiting for a setup";
string   g_prefix="PSE_";
string   g_gvPeak="";
string   g_gvHalt="";
string   g_gvFlow="";
string   g_gvN="";           // entries in the open trade
string   g_gvLast="";        // price of the last entry
string   g_gvRisk="";        // SL distance of the first entry
string   g_gvTrail="";       // 1 = trailing start was reached
string   g_gvUsed="";        // candle of the last entry
datetime g_ddSince=0;
double   g_balSeen=0.0;

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpLegs<1 || InpLegs>10)
     { Print("Invalid input: legs must be 1 to 10"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpMaxEntry<1 || InpMaxEntry>8)
     { Print("Invalid input: max entries must be 1 to 8"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpSL<0.0 || InpTP<0.0 || InpBreakeven<0.0 || InpTrailStart<0.0)
     { Print("Invalid input: SL, TP, breakeven and trailing start must not be negative"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpMaxDDPct<0.0 || InpMaxDDPct>=100.0)
     { Print("Invalid input: max drawdown must be 0 (off) to 99%"); return(INIT_PARAMETERS_INCORRECT); }
   double vmin=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   if(InpLots<=0.0 || InpLots<vmin-0.00000001 || (vmax>0.0 && InpLots>vmax))
     { PrintFormat("Invalid input: lot size must be %g to %g on this symbol",vmin,vmax); return(INIT_PARAMETERS_INCORRECT); }

   trade.SetExpertMagicNumber(MAGIC);
   trade.SetTypeFillingBySymbol(_Symbol);

   string id="PSE_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+_Symbol;
   g_gvPeak=id+"_maxbal";
   g_gvHalt=id+"_halt";
   g_gvFlow=id+"_flow";
   g_gvN=id+"_n";
   g_gvLast=id+"_last";
   g_gvRisk=id+"_risk";
   g_gvTrail=id+"_trail";
   g_gvUsed=id+"_used";
   if(MQLInfoInteger(MQL_TESTER))     // every test starts without notes of an earlier one
      GlobalVariablesDeleteAll(id+"_");

   g_lastBar=0;
   g_lastTry=0;
   g_lastClose=0;
   g_lastModify=0;
   g_lastDraw=0;
   g_lastMark=0;
   g_bias=0;
   g_wait=false;
   g_add=false;
   g_left=0;
   g_failLots=-1.0;
   g_exitWhy="";
   g_ddSince=0;
   g_balSeen=0.0;
   g_status="Waiting for the first price";
   // no drawing in a non-visual test, it only slows it down
   g_draw=(!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE));
   if(LegLots()<InpLots-0.00000001)
      PrintFormat("Lot size %g is rounded down to %g, the step of this symbol",InpLots,LegLots());
   PrintFormat("Inputs in use: lots %g x %d legs, max entries %d, SL %s, TP %s, breakeven %s, trailing start %s, max drawdown %.1f%%",
               LegLots(),InpLegs,InpMaxEntry,DoubleToString(InpSL,_Digits),DoubleToString(InpTP,_Digits),DoubleToString(InpBreakeven,_Digits),DoubleToString(InpTrailStart,_Digits),InpMaxDDPct);
   ReadTrade();
   if(g_draw)
     {
      ChartSetInteger(0,CHART_FOREGROUND,false);   // or the candles would cover the dashboard
      if(!MQLInfoInteger(MQL_TESTER))
         EventSetTimer(2);                         // also up to date while no price comes in
     }
   DrawPanel();
   return(INIT_SUCCEEDED);
  }
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0,g_prefix);
   if(reason==REASON_REMOVE)          // taken off the chart: the drawdown count starts again next time
     {
      GlobalVariableDel(g_gvPeak);
      GlobalVariableDel(g_gvHalt);
     }
  }
//+------------------------------------------------------------------+
void OnTimer()
  {
   DrawPanel();
  }
//+------------------------------------------------------------------+
void OnTick()
  {
   datetime bar=iTime(_Symbol,PERIOD_M15,0);
   bool     newBar=(bar!=0 && bar!=g_lastBar);
   if(newBar)
     {
      if(bar!=g_lastMark)             // once per candle, also while the history is loading
        {
         g_lastMark=bar;
         UpdateEquityMarks();
        }
      if(Analyse(bar))
         g_lastBar=bar;
     }
   CheckDrawdown();
   ReadTrade();
   if(g_exitWhy!="")
     {
      if(g_legs>0)
         CloseLegs(g_exitWhy);
      else
         g_exitWhy="";
     }
   else
      if(!Halted())
        {
         if(g_legs>0)
           {
            ManageTrade();
            if(g_lastBar!=0 && g_exitWhy=="")
               AddToTrade();
           }
         else
           {
            if(TimeCurrent()-g_lastTry>=10)
              {
               g_left=0;              // the trade is over, its missing legs are not sent any more
               g_failLots=-1.0;
              }
            g_add=false;
            if(g_lastBar!=0)
               FirstEntry();
           }
        }
   if(newBar || TimeCurrent()-g_lastDraw>=2)
      DrawPanel();
  }
//+------------------------------------------------------------------+
//| Deposits and withdrawals since the last check, so that they are  |
//| not mistaken for profit or loss                                  |
//+------------------------------------------------------------------+
double NewCashFlow()
  {
   if(MQLInfoInteger(MQL_TESTER))
      return(0.0);
   datetime now=TimeCurrent();
   if(!GlobalVariableCheck(g_gvFlow))
     {
      GlobalVariableSet(g_gvFlow,(double)(long)now);
      return(0.0);
     }
   datetime last=(datetime)(long)GlobalVariableGet(g_gvFlow);
   if(!HistorySelect(last,now+86400))
      return(0.0);
   double   sum=0.0;
   datetime newest=last;
   for(int i=HistoryDealsTotal()-1; i>=0; i--)
     {
      ulong t=HistoryDealGetTicket(i);
      if(t==0)
         continue;
      datetime when=(datetime)HistoryDealGetInteger(t,DEAL_TIME);
      if(when<=last)
         continue;
      newest=(datetime)MathMax((double)newest,(double)when);
      long type=HistoryDealGetInteger(t,DEAL_TYPE);
      if(type==DEAL_TYPE_BALANCE || type==DEAL_TYPE_CREDIT || type==DEAL_TYPE_BONUS)
         sum+=HistoryDealGetDouble(t,DEAL_PROFIT);
     }
   GlobalVariableSet(g_gvFlow,(double)(long)newest);
   return(sum);
  }
//+------------------------------------------------------------------+
void ApplyCashFlow()
  {
   double flow=NewCashFlow();
   if(flow!=0.0 && GlobalVariableCheck(g_gvPeak))
      GlobalVariableSet(g_gvPeak,GlobalVariableGet(g_gvPeak)+flow);
  }
//+------------------------------------------------------------------+
//| Highest balance since the EA was attached, kept on restart. The  |
//| broker's credit is part of the equity, so it is counted here too |
//+------------------------------------------------------------------+
void UpdateEquityMarks()
  {
   double bal=AccountInfoDouble(ACCOUNT_BALANCE)+AccountInfoDouble(ACCOUNT_CREDIT);
   if(bal<=0.0)
      return;
   ApplyCashFlow();
   // the lower of two checks: a deposit can be in the balance before it is in the history,
   // and must not be counted twice
   double seen=(GlobalVariableCheck(g_gvPeak) ? MathMin(bal,g_balSeen) : bal);
   if(!GlobalVariableCheck(g_gvPeak) || seen>GlobalVariableGet(g_gvPeak))
      GlobalVariableSet(g_gvPeak,seen);
   g_balSeen=bal;
  }
//+------------------------------------------------------------------+
double Drawdown()
  {
   double peak=(GlobalVariableCheck(g_gvPeak) ? GlobalVariableGet(g_gvPeak) : 0.0);
   return(peak>0.0 ? MathMax(0.0,(peak-AccountInfoDouble(ACCOUNT_EQUITY))/peak*100.0) : 0.0);
  }
//+------------------------------------------------------------------+
//| Stays true after the limit was reached, also after a restart. A  |
//| higher InpMaxDDPct, 0, or attaching the EA again ends it.        |
//+------------------------------------------------------------------+
bool Halted()
  {
   return(InpMaxDDPct>0.0 && GlobalVariableCheck(g_gvHalt) && GlobalVariableGet(g_gvHalt)>=InpMaxDDPct);
  }
//+------------------------------------------------------------------+
void CheckDrawdown()
  {
   if(InpMaxDDPct<=0.0)
      return;
   if(!Halted())
     {
      if(Drawdown()<InpMaxDDPct)
        { g_ddSince=0; return; }
      ApplyCashFlow();                       // was it a withdrawal?
      if(Drawdown()<InpMaxDDPct)
        { g_ddSince=0; return; }
      if(g_ddSince==0)
         g_ddSince=TimeCurrent();
      if(TimeCurrent()-g_ddSince<3)
         return;                             // its history entry can come a moment later
      GlobalVariableSet(g_gvHalt,InpMaxDDPct);
      PrintFormat("Max drawdown %.1f%% reached: closing all trades of this EA, no new trades",InpMaxDDPct);
     }
   g_wait=false;
   g_add=false;
   g_left=0;
   g_exitWhy="max drawdown";
   string text=StringFormat("STOPPED: max drawdown %.1f%% reached. To go on, remove the EA from the chart and attach it again",InpMaxDDPct);
   if(g_status!=text)
     {
      g_status=text;
      DrawPanel();
     }
  }
//+------------------------------------------------------------------+
//| Is the selected position a leg of this EA on this symbol?        |
//+------------------------------------------------------------------+
bool MyLeg(const ulong ticket)
  {
   return(ticket>0 && PositionGetString(POSITION_SYMBOL)==_Symbol && PositionGetInteger(POSITION_MAGIC)==MAGIC);
  }
//+------------------------------------------------------------------+
void ReadTrade()
  {
   g_dir=0;
   g_legs=0;
   g_lots=0.0;
   g_avg=0.0;
   g_sl=0.0;
   g_profit=0.0;
   double   sum=0.0,last=0.0,risk=0.0;
   datetime newest=0,oldest=0;
   bool     noSL=false;
   long     seen[];
   int      entries=0;
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(!MyLeg(t))
         continue;
      double lots=PositionGetDouble(POSITION_VOLUME);
      double open=PositionGetDouble(POSITION_PRICE_OPEN);
      double sl=PositionGetDouble(POSITION_SL);
      datetime when=(datetime)PositionGetInteger(POSITION_TIME);
      g_dir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY ? 1 : -1);
      g_legs++;
      g_lots+=lots;
      sum+=lots*open;
      g_profit+=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
      if(sl<=0.0)
         noSL=true;
      else
         if(g_sl<=0.0 || g_dir*(g_sl-sl)>0.0)
            g_sl=sl;
      if(when>=newest)
        { newest=when; last=open; }
      if(oldest==0 || when<=oldest)
        { oldest=when; risk=(GlobalVariableCheck(g_gvN) ? 0.0 : EntryRisk(open)); }
      long key=(long)when/PeriodSeconds(PERIOD_M15);
      bool known=false;
      for(int q=0; q<entries && !known; q++)
         known=(seen[q]==key);
      if(!known)
        {
         ArrayResize(seen,entries+1);
         seen[entries]=key;
         entries++;
        }
     }
   if(g_legs==0)
     {
      // a new position can appear in the list a moment after its order was filled,
      // and the list is empty while the terminal starts and is not connected yet
      if(GlobalVariableCheck(g_gvN) && TimeCurrent()-g_lastTry>=10 && g_lastBar!=0 && TerminalInfoInteger(TERMINAL_CONNECTED))
        {
         if(!g_wait)
            g_status="Trade closed. Waiting for a setup";
         GlobalVariableDel(g_gvN);
         GlobalVariableDel(g_gvLast);
         GlobalVariableDel(g_gvRisk);
         GlobalVariableDel(g_gvTrail);
        }
      return;
     }
   g_avg=sum/g_lots;
   if(!GlobalVariableCheck(g_gvN))
     {
      // the notes of this trade are gone (another PC): rebuild them from the positions
      if(risk<=0.0)
         risk=(InpSL>0.0 ? InpSL : g_dir*(g_avg-g_sl));
      if(risk<=0.0 || noSL)
         risk=MathMax(risk,2.0*g_h1Range);
      if(risk<=0.0)
         return;                              // no history yet, next tick
      SaveTrade(entries,last,risk,0.0);
     }
   if(noSL)
      g_sl=0.0;
  }
//+------------------------------------------------------------------+
void SaveTrade(const int entries,const double last,const double risk,const double trail)
  {
   GlobalVariableSet(g_gvN,(double)entries);
   GlobalVariableSet(g_gvLast,last);
   GlobalVariableSet(g_gvRisk,risk);
   GlobalVariableSet(g_gvTrail,trail);
  }
//+------------------------------------------------------------------+
int Entries()
  {
   return(GlobalVariableCheck(g_gvN) ? (int)GlobalVariableGet(g_gvN) : 0);
  }
//+------------------------------------------------------------------+
//| SL distance at the entry of the selected position, 0 = unknown.  |
//| Read from the opening order, because the SL itself moves later   |
//+------------------------------------------------------------------+
double EntryRisk(const double open)
  {
   ulong id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
   if(id==0 || !HistoryOrderSelect(id))
      return(0.0);
   double sl=HistoryOrderGetDouble(id,ORDER_SL);
   return(sl>0.0 ? MathMax(0.0,g_dir*(open-sl)) : 0.0);
  }
//+------------------------------------------------------------------+
//| Breakeven, trail and TP. One SL for all legs, only in favour.    |
//+------------------------------------------------------------------+
void ManageTrade()
  {
   if(TimeCurrent()-g_lastModify<5 || !GlobalVariableCheck(g_gvN))
      return;
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol,tk) || tk.ask<=0.0 || tk.bid<=0.0)
      return;
   double price=(g_dir>0 ? tk.bid : tk.ask);
   double moved=g_dir*(price-g_avg);
   double risk=GlobalVariableGet(g_gvRisk);
   double gap=MathMax((double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL),(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL))*_Point;
   double want=g_sl;
   string how="";
   if(want<=0.0)                              // a leg has no SL (taken away by hand): the first one is set again
     {
      want=NormPrice(g_avg-g_dir*risk);
      how="missing SL";
     }
   double be=(InpBreakeven>0.0 ? InpBreakeven : risk);
   double entry=NormPrice(g_avg);
   if(moved>=be-_Point/2.0 && g_dir*(entry-want)>_Point/2.0)
     {
      want=entry;
      how="breakeven";
     }
   bool atEntry=(g_dir*(want-entry)>=-_Point/2.0);
   if(GlobalVariableGet(g_gvTrail)<1.0 && (InpTrailStart>0.0 ? moved>=InpTrailStart-_Point/2.0 : atEntry))
      GlobalVariableSet(g_gvTrail,1.0);
   if(GlobalVariableGet(g_gvTrail)>=1.0 && g_h1Range>0.0)
     {
      double swing=(g_dir>0 ? g_swingLow : g_swingHigh);
      // a SELL is closed at the ask
      double level=(swing>0.0 ? NormPrice(g_dir>0 ? swing-BUFFER*g_h1Range : swing+BUFFER*g_h1Range+(tk.ask-tk.bid)) : 0.0);
      if(level>0.0 && g_dir*(price-level)>gap && g_dir*(level-want)>MathMax(_Point/2.0,TRAIL_STEP*g_h1Range))
        {
         want=level;
         how="H1 swing";
        }
     }
   double target=(InpTP>0.0 ? NormPrice(g_avg+g_dir*InpTP) : 0.0);
   if(target>0.0 && g_dir*(price-target)>=0.0)
     { g_exitWhy="target"; return; }
   if(g_sl<=0.0 && g_dir*(price-want)<=0.0)
     { g_exitWhy="price is beyond the missing SL"; return; }
   bool changed=false;
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(!MyLeg(t))
         continue;
      double oldSL=PositionGetDouble(POSITION_SL);
      double oldTP=PositionGetDouble(POSITION_TP);
      double sl=oldSL;
      double tp=oldTP;
      if((oldSL<=0.0 || g_dir*(want-oldSL)>_Point/2.0) && g_dir*(price-want)>gap)
         sl=want;
      if(target>0.0 && MathAbs(target-oldTP)>_Point/2.0 && g_dir*(target-price)>gap)
         tp=target;
      if(sl==oldSL && tp==oldTP)
         continue;
      if(!trade.PositionModify(t,sl,tp) || trade.ResultRetcode()!=TRADE_RETCODE_DONE)
        {
         PrintFormat("SL/TP change failed: %u %s",trade.ResultRetcode(),trade.ResultRetcodeDescription());
         g_lastModify=TimeCurrent();          // next try after 5 seconds, the other legs go on now
         continue;
        }
      if(sl!=oldSL)
         changed=true;
     }
   if(changed)
     {
      PrintFormat("SL of the trade to %s (%s)",DoubleToString(want,_Digits),how);
      g_status="SL "+DoubleToString(want,_Digits)+" ("+how+")";
     }
  }
//+------------------------------------------------------------------+
void CloseLegs(const string why)
  {
   if(TimeCurrent()-g_lastClose<5)
      return;
   trade.SetDeviationInPoints((ulong)MathMax(50.0,MathRound(0.25*g_h1Range/_Point)));   // closing matters more than the price
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(!MyLeg(t))
         continue;
      g_lastClose=TimeCurrent();
      if(trade.PositionClose(t) && trade.ResultRetcode()==TRADE_RETCODE_DONE)
         Print("Leg closed: "+why);
      else
         PrintFormat("Close failed: %u %s",trade.ResultRetcode(),trade.ResultRetcodeDescription());   // retried after 5 seconds
     }
  }
//+------------------------------------------------------------------+
//| Swings, breaks and legs of one timeframe, in BUY view            |
//+------------------------------------------------------------------+
bool BuildFrame(const ENUM_TIMEFRAMES tf,const int count,const int dir,Frame &f)
  {
   MqlRates r[];
   ArraySetAsSeries(r,false);
   int n=CopyRates(_Symbol,tf,0,count,r);
   if(n<MIN_CANDLES)
      return(false);
   ArrayResize(f.t,n);
   ArrayResize(f.h,n);
   ArrayResize(f.l,n);
   ArrayResize(f.c,n);
   ArrayResize(f.atr,n);
   ArrayResize(f.ph,n);
   ArrayResize(f.pl,n);
   ArrayResize(f.dir,n);
   ArrayResize(f.hl,n);
   ArrayResize(f.brk,n);
   ArrayResize(f.legA,n);
   ArrayResize(f.legB,n);
   ArrayResize(f.line,n);
   double atr=0.0,ph=NONE,ph1=NONE,pl=NONE,pl1=NONE,brk=NONE,legA=NONE,legB=NONE;
   int    phBar=0,plBar=0,pl1Bar=0,bos=0;
   bool   phUsed=true,plUsed=true;
   for(int i=0; i<n; i++)
     {
      f.t[i]=r[i].time;
      f.h[i]=(dir>0 ? r[i].high : -r[i].low);
      f.l[i]=(dir>0 ? r[i].low : -r[i].high);
      f.c[i]=dir*r[i].close;
      double tr=(i>0 ? MathMax(f.h[i],f.c[i-1])-MathMin(f.l[i],f.c[i-1]) : f.h[i]-f.l[i]);
      atr=(i<ATR_BARS ? (atr*i+tr)/(i+1) : atr+(tr-atr)/ATR_BARS);
      if(i>=2*PIVOT)
        {
         int  j=i-PIVOT;
         bool top=true,low=true;
         for(int q=i-2*PIVOT; q<=i; q++)
           {
            if(f.h[q]>f.h[j])
               top=false;
            if(f.l[q]<f.l[j])
               low=false;
           }
         if(top)
           { ph1=ph; ph=f.h[j]; phBar=j; phUsed=false; }
         if(low)
           { pl1=pl; pl1Bar=plBar; pl=f.l[j]; plBar=j; plUsed=false; }
        }
      if(legB<NONE)
         legB=MathMax(legB,f.h[i]);
      if(!phUsed && f.c[i]>ph)
        {
         phUsed=true;
         bos=1;
         brk=ph;
         legA=f.l[i];
         for(int q=(int)MathMax(phBar,i-60); q<i; q++)
            legA=MathMin(legA,f.l[q]);
         legB=f.h[i];
        }
      if(!plUsed && f.c[i]<pl)
        { plUsed=true; bos=-1; }
      f.atr[i]=atr;
      f.ph[i]=ph;
      f.pl[i]=pl;
      f.dir[i]=bos;
      f.hl[i]=0;
      if(ph1<NONE && pl1<NONE)
         f.hl[i]=(ph>ph1 && pl>pl1 ? 1 : ph<ph1 && pl<pl1 ? -1 : 0);
      f.brk[i]=brk;
      f.legA[i]=legA;
      f.legB[i]=legB;
      f.line[i]=(pl1<NONE && pl>pl1 && plBar>pl1Bar ? pl+(pl-pl1)/(plBar-pl1Bar)*(i+1-plBar) : NONE);
     }
   return(true);
  }
//+------------------------------------------------------------------+
//| Candle of this timeframe that is open at the time `at`, -1 none. |
//| The candle before it is the last closed one.                     |
//+------------------------------------------------------------------+
int OpenCandle(const Frame &f,const datetime at,const int from)
  {
   int k=from;
   int n=ArraySize(f.t);
   while(k+1<n && f.t[k+1]<=at)
      k++;
   return(k);
  }
//+------------------------------------------------------------------+
//| True while MT5 still loads this timeframe: its open candle does  |
//| not reach to the time `at` yet                                   |
//+------------------------------------------------------------------+
bool Outdated(const Frame &f,const ENUM_TIMEFRAMES tf,const datetime at)
  {
   return(f.t[ArraySize(f.t)-1]+PeriodSeconds(tf)<=at);
  }
//+------------------------------------------------------------------+
//| 1 = the frames (in BUY view) allow this side, 0 = they do not    |
//+------------------------------------------------------------------+
int BiasAt(const int d,const int q)
  {
   return(d>=0 && q>=0 && g_d1.dir[d]==1 && g_d1.hl[d]==1 && g_h4.dir[q]==1 ? 1 : 0);
  }
//+------------------------------------------------------------------+
//| Hour in London. The server's distance from UTC comes from the    |
//| clock of the PC. The Strategy Tester does not know it: there     |
//| server time counts as UTC.                                       |
//+------------------------------------------------------------------+
int LondonHour(const datetime at)
  {
   long offset=(long)MathRound((double)((long)TimeTradeServer()-(long)TimeGMT())/900.0)*900;
   long utc=(long)at-offset;
   MqlDateTime d;
   TimeToStruct((datetime)utc,d);
   int  sunday=31-(d.day_of_week+31-d.day)%7;      // last Sunday of March and October
   bool summer=(d.mon>3 && d.mon<10);
   if(d.mon==3)
      summer=(d.day>sunday || (d.day==sunday && d.hour>=1));
   if(d.mon==10)
      summer=(d.day<sunday || (d.day==sunday && d.hour<1));
   return((d.hour+(summer ? 1 : 0))%24);
  }
//+------------------------------------------------------------------+
string SetupName(const int k)
  {
   switch(k)
     {
      case 0: return("OTE+FVG");
      case 1: return("Flag break");
      case 2: return("Breakout retest");
      case 3: return("Trendline+support");
      case 4: return("Asia sweep");
      case 5: return("CRT H4");
      case 6: return("CRT D1");
      case 7: return("Sweep+BOS+FVG");
     }
   return("");
  }
//+------------------------------------------------------------------+
double Lowest(const int i,const int count)
  {
   double x=g_l[i];
   for(int q=(int)MathMax(0,i-count+1); q<i; q++)
      x=MathMin(x,g_l[q]);
   return(x);
  }
//+------------------------------------------------------------------+
double Highest(const int i,const int count)
  {
   double x=g_h[i];
   for(int q=(int)MathMax(0,i-count+1); q<i; q++)
      x=MathMax(x,g_h[q]);
   return(x);
  }
//+------------------------------------------------------------------+
bool LoadM15(const int dir)
  {
   MqlRates r[];
   ArraySetAsSeries(r,false);
   int n=CopyRates(_Symbol,PERIOD_M15,1,M15_WINDOW,r);
   if(n<200)
      return(false);
   ArrayResize(g_o,n);
   ArrayResize(g_h,n);
   ArrayResize(g_l,n);
   ArrayResize(g_c,n);
   ArrayResize(g_a,n);
   ArrayResize(g_t,n);
   double atr=0.0;
   for(int i=0; i<n; i++)
     {
      g_t[i]=r[i].time;
      g_o[i]=dir*r[i].open;
      g_h[i]=(dir>0 ? r[i].high : -r[i].low);
      g_l[i]=(dir>0 ? r[i].low : -r[i].high);
      g_c[i]=dir*r[i].close;
      double tr=(i>0 ? MathMax(g_h[i],g_c[i-1])-MathMin(g_l[i],g_c[i-1]) : g_h[i]-g_l[i]);
      atr=(i<ATR_BARS ? (atr*i+tr)/(i+1) : atr+(tr-atr)/ATR_BARS);
      g_a[i]=atr;
     }
   return(true);
  }
//+------------------------------------------------------------------+
bool LoadFrames(const int dir)
  {
   return(BuildFrame(PERIOD_D1,HTF_WINDOW,dir,g_d1) && BuildFrame(PERIOD_H4,HTF_WINDOW,dir,g_h4) && BuildFrame(PERIOD_H1,H1_WINDOW,dir,g_h1));
  }
//+------------------------------------------------------------------+
//| Runs once per new M15 candle. Everything is worked out again     |
//| from the history, so a restart gives exactly the same signals.   |
//| Returns false if the history is not ready yet.                   |
//+------------------------------------------------------------------+
bool Analyse(const datetime bar)
  {
   g_wait=false;
   g_add=false;
   g_bias=0;
   if(!LoadFrames(1))
     { g_status="Loading history"; return(false); }
   if(Outdated(g_h1,PERIOD_H1,bar) || Outdated(g_h4,PERIOD_H4,bar) || Outdated(g_d1,PERIOD_D1,bar))
     { g_status="Loading history"; return(false); }
   int h=OpenCandle(g_h1,bar,0)-1;
   int q=OpenCandle(g_h4,bar,0)-1;
   int d=OpenCandle(g_d1,bar,0)-1;
   if(h<0 || q<0 || d<0)
     { g_status="Loading history"; return(false); }
   g_h1Range=g_h1.atr[h];
   g_swingLow=(g_h1.pl[h]<NONE ? g_h1.pl[h] : 0.0);
   g_swingHigh=(g_h1.ph[h]<NONE ? g_h1.ph[h] : 0.0);
   g_biasText="D1 "+DirText(g_d1.dir[d])+(g_d1.hl[d]>0 ? string(" HH+HL") : g_d1.hl[d]<0 ? string(" LH+LL") : string(" mixed"))+", H4 "+DirText(g_h4.dir[q]);
   if(g_d1.dir[d]!=0 && g_d1.dir[d]==g_d1.hl[d] && g_d1.dir[d]==g_h4.dir[q])
      g_bias=g_d1.dir[d];
   if(g_bias==0)
     {
      g_status="No clear bias: no new trade";
      return(true);
     }
   if(g_bias<0 && !LoadFrames(-1))
     { g_status="Loading history"; return(false); }
   if(!LoadM15(g_bias))
     { g_status="Loading history"; return(false); }
   g_status="Waiting for a setup";
   FindSetups();
   return(true);
  }
//+------------------------------------------------------------------+
string DirText(const int dir)
  {
   return(dir>0 ? "UP" : dir<0 ? "DOWN" : "-");
  }
//+------------------------------------------------------------------+
//| Replays the M15 candles through the eight setups. Sets g_add for |
//| a setup on the last closed candle, and g_wait while a setup of   |
//| the last WAIT_BARS candles still waits for its dip.              |
//+------------------------------------------------------------------+
void FindSetups()
  {
   int    n=ArraySize(g_c);
   int    kh=-1,kq=-1,kd=-1;
   //--- M15 swings and gaps
   double h0=NONE,h1=NONE;
   int    h0Bar=0,h1Bar=0;
   bool   h0Used=true;
   double gapTop=NONE,gapLow=NONE;                 // bullish FVG
   int    gapBar=-999;
   double bearTop=NONE,bearLow=NONE;               // bearish FVG
   double invTop=NONE,invLow=NONE;                 // broken bearish FVG
   int    invBar=-999;
   //--- memory of the setups
   int    oteBar=-999,breakBar=-999,lineBar=-999;
   bool   crtDay=false,crtH4=false;
   double h4Low=NONE;
   double asiaLow=NONE,asiaSL=NONE;
   int    asia=0;
   int    hourBefore=-1;
   int    sweep=0,sweepBar=-999,bosBar=-999;                   // 1 = low taken, 2 = break of structure
   double sweepLevel=NONE,sweepLow=NONE;
   double lineBefore=NONE;
   //--- first entry that waits for its dip
   double waitPrice=NONE,waitSL=0.0;
   int    waitBar=-999;
   string waitName="";
   for(int i=0; i<n; i++)
     {
      int  oldH4=kq,oldD1=kd;
      kh=OpenCandle(g_h1,g_t[i],kh);
      kq=OpenCandle(g_h4,g_t[i],kq);
      kd=OpenCandle(g_d1,g_t[i],kd);
      bool newH4=(kq!=oldH4 && i>0);
      bool newD1=(kd!=oldD1 && i>0);
      int  hour=LondonHour(g_t[i]);
      double o=g_o[i],h=g_h[i],l=g_l[i],c=g_c[i],atr=g_a[i];
      if(i<2*PIVOT || kh<1 || kq<2 || kd<2)
        { hourBefore=hour; continue; }
      int    x=kh-1,y=kq-1,z=kd-1;                 // last closed H1, H4 and D1 candle
      double c1=g_c[i-1];

      //--- candle
      double rg=MathMax(h-l,_Point*0.001);
      bool   strong=(c>o && c-l>=0.6*rg);
      bool   engulf=(strong && c>g_h[i-1] && c1<=g_o[i-1]);
      bool   hammer=(c-l>=0.6*rg && MathMin(o,c)-l>=0.5*rg);
      bool   confirm=(rg<=3.0*atr && (engulf || hammer || (strong && c>g_h[i-1])));
      bool   impulse=(c>o && c-o>=0.5*rg && rg>=1.2*atr);
      double lo10=Lowest(i,10);
      double lo4=Lowest(i,4);

      //--- swing high and break of structure
      int  j=i-PIVOT;
      bool top=true;
      for(int q=i-2*PIVOT; q<=i && top; q++)
         top=(g_h[q]<=g_h[j]);
      if(top)
        { h1=h0; h1Bar=h0Bar; h0=g_h[j]; h0Bar=j; h0Used=false; }
      bool bos=(!h0Used && c>h0);
      if(bos)
         h0Used=true;

      //--- fair value gaps
      if(l>g_h[i-2] && c1>g_o[i-1] && l-g_h[i-2]>0.05*atr)
        { gapTop=l; gapLow=g_h[i-2]; gapBar=i; }
      if(gapTop<NONE && c<gapLow)
         gapTop=NONE;
      if(h<g_l[i-2] && c1<g_o[i-1] && g_l[i-2]-h>0.05*atr)
        { bearTop=g_l[i-2]; bearLow=h; }
      if(bearTop<NONE && c>bearTop)
        { invTop=bearTop; invLow=bearLow; invBar=i; bearTop=NONE; }
      if(invTop<NONE && c<invLow)
         invTop=NONE;
      bool inGap=(gapTop<NONE && i>gapBar && l<=gapTop && c>=gapLow);
      bool inInverse=(invTop<NONE && i>invBar && l<=invTop && c>=invLow);

      double sl=NONE;                              // lowest SL of the setups that fire now
      int    setup=-1;
      double r1=g_h1.atr[x];
      bool   legUp=(g_h1.dir[x]==1 && g_h1.legA[x]<NONE);
      double legA=(legUp ? g_h1.legA[x] : 0.0);
      double legB=(legUp ? g_h1.legB[x] : 0.0);
      double legTop=(legUp ? MathMax(legB,Highest(i,8)) : 0.0);

      //--- 1. OTE + FVG
      if(legUp && legB-legA>1.5*r1 && lo4<=legTop-FIB_NEAR*(legTop-legA) && c>legTop-FIB_FAR*(legTop-legA)
         && confirm && (inGap || inInverse) && i-oteBar>COOLDOWN)
        {
         oteBar=i;
         setup=0;
         sl=MathMin(sl,MathMin(lo10,legA));
        }
      //--- 2. flag: close beyond the falling line over the last two swing highs
      double line=(h1<NONE && h1>h0 && h0Bar>h1Bar ? h0+(h0-h1)/(h0Bar-h1Bar)*(i-h0Bar) : NONE);
      bool   lineBreak=(line<NONE && c>line && c1<=(lineBefore<NONE ? lineBefore : line) && i-h0Bar>PIVOT);
      if(lineBreak && legUp && legB-legA>2.5*r1 && lo10>legTop-0.6*(legTop-legA) && strong)
        {
         if(setup<0)
            setup=1;
         sl=MathMin(sl,lo10);
        }
      lineBefore=line;
      //--- 7. CRT on D1
      if(newD1)
         crtDay=(g_d1.l[z]<g_d1.l[z-1] && g_d1.c[z]>g_d1.l[z-1] && g_d1.c[z]<g_d1.h[z-1]);
      if(crtDay && (bos || (confirm && c>g_d1.c[z])))
        {
         crtDay=false;
         if(setup<0)
            setup=6;
         sl=MathMin(sl,MathMin(g_d1.l[z],lo4));
        }
      //--- 6. CRT on H4
      if(newH4)
        { h4Low=l; crtH4=true; }
      if(h4Low<NONE)
         h4Low=MathMin(h4Low,l);
      if(crtH4 && h4Low<g_h4.l[y] && c>g_h4.l[y] && bos)
        {
         crtH4=false;
         if(setup<0)
            setup=5;
         sl=MathMin(sl,h4Low);
        }
      //--- 3. breakout of the last H4 or D1 candle, retest of its FVG
      if(impulse && ((c>g_h4.h[y] && c1<=g_h4.h[y]) || (c>g_d1.h[z] && c1<=g_d1.h[z])))
         breakBar=i;
      if(i>breakBar+1 && i-breakBar<=24 && inGap && gapBar>=breakBar && confirm)
        {
         breakBar=-999;
         if(setup<0)
            setup=2;
         sl=MathMin(sl,lo10);
        }
      //--- 4. H1 trendline + broken H1 high
      double rising=g_h1.line[x];
      if(rising<NONE && g_h1.brk[x]<NONE && l<=rising+0.2*r1 && c>rising && MathAbs(rising-g_h1.brk[x])<0.8*r1 && confirm && i-lineBar>COOLDOWN)
        {
         lineBar=i;
         if(setup<0)
            setup=3;
         sl=MathMin(sl,lo10);
        }
      //--- 5. Asia range, London sweep
      if(hour==0 && hourBefore!=0)
        { asiaLow=l; asia=0; }
      if(hour<7)
         asiaLow=(asiaLow<NONE ? MathMin(asiaLow,l) : l);
      if(hour>=7 && hour<13 && asia==0 && asiaLow<NONE && l<asiaLow)
        { asia=1; asiaSL=l; }
      if(asia==1)
        {
         asiaSL=MathMin(asiaSL,l);
         if(c>asiaLow && bos)
            asia=2;
        }
      if(asia==2 && hour<21 && inGap && confirm)
        {
         asia=3;
         if(setup<0)
            setup=4;
         sl=MathMin(sl,MathMax(asiaSL,c-5.0*atr));
        }
      //--- 8. liquidity sweep of the H1 swing low, BOS, FVG retest. One try per swing low
      double pool=g_h1.pl[x];
      if(pool<NONE && l<pool && pool!=sweepLevel)
        { sweep=1; sweepBar=i; sweepLevel=pool; sweepLow=l; }
      if(sweep==1)
        {
         sweepLow=MathMin(sweepLow,l);
         if(i-sweepBar>SWEEP_BARS)
            sweep=0;
         else
            if(c>sweepLevel && bos)
              { sweep=2; bosBar=i; }
        }
      else
         if(sweep==2)
           {
            if(c<sweepLow || i-bosBar>RETEST_BARS)
               sweep=0;
            else
               if(inGap && gapBar>=sweepBar && confirm)
                 {
                  sweep=0;
                  if(setup<0)
                     setup=7;
                  sl=MathMin(sl,sweepLow);
                 }
           }
      hourBefore=hour;

      //--- the bias must hold on this candle
      if(i<n-WAIT_BARS-1)
         continue;
      bool ok=(BiasAt(z,y)==1);
      if(waitPrice<NONE && (i-waitBar>WAIT_BARS || !ok || l<=waitPrice))
         waitPrice=NONE;
      if(!ok || setup<0)
         continue;
      waitPrice=c-DIP*r1;
      waitSL=sl-BUFFER*atr;
      waitBar=i;
      waitName=SetupName(setup);
      if(i==n-1)
        {
         g_add=true;
         g_addName=waitName;
        }
     }
   if(waitPrice<NONE && n-waitBar<=WAIT_BARS)
     {
      g_wait=true;
      g_waitPrice=NormPrice(g_bias*waitPrice);
      g_waitSL=g_bias*waitSL;
      g_waitName=waitName;
      g_status=(g_bias>0 ? string("BUY ") : string("SELL "))+waitName+": waiting for "+DoubleToString(g_waitPrice,_Digits);
     }
  }
//+------------------------------------------------------------------+
double NormPrice(const double p)
  {
   double ts=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(ts<=0.0)
      ts=_Point;
   return(NormalizeDouble(MathRound(p/ts)*ts,_Digits));
  }
//+------------------------------------------------------------------+
double LegLots()
  {
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(step<=0.0)
      return(InpLots);
   return(NormalizeDouble(MathFloor(InpLots/step+0.0000001)*step,8));
  }
//+------------------------------------------------------------------+
bool Hedging()
  {
   return(AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
  }
//+------------------------------------------------------------------+
//| Not empty = no order may be sent now                             |
//+------------------------------------------------------------------+
string Blocked(const int dir)
  {
   if(Halted())
      return("max drawdown reached");
   long mode=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE);
   if(mode!=SYMBOL_TRADE_MODE_FULL && !(mode==SYMBOL_TRADE_MODE_LONGONLY && dir>0) && !(mode==SYMBOL_TRADE_MODE_SHORTONLY && dir<0))
      return("the broker does not allow this trade on this symbol");
   if(!Hedging())
      // on a netting account an order would merge with the position of someone else
      for(int i=PositionsTotal()-1; i>=0; i--)
        {
         ulong t=PositionGetTicket(i);
         if(t>0 && PositionGetString(POSITION_SYMBOL)==_Symbol && !MyLeg(t))
            return("netting account already has a position here");
        }
   return("");
  }
//+------------------------------------------------------------------+
void Skip(const string why)
  {
   g_wait=false;
   g_add=false;
   g_left=0;
   g_status="Setup skipped: "+why;
   Print(g_status);
   DrawPanel();
  }
//+------------------------------------------------------------------+
void SpreadWait()
  {
   string text=StringFormat("Waiting: the spread is over %.0f%% of the SL distance",MAX_SPREAD_PCT_SL);
   if(g_status==text)
      return;
   g_status=text;
   Print(g_status);
   DrawPanel();
  }
//+------------------------------------------------------------------+
//| Sends `count` orders. Returns how many legs are open now.        |
//+------------------------------------------------------------------+
int SendLegs(const int dir,const int count,const double sl,const double price,const string name)
  {
   double lots=LegLots();
   int    orders=count;
   if(!Hedging())                             // one position per symbol, so all legs go in one order
     {
      double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
      lots=NormalizeDouble(vmax>0.0 ? MathMin(lots*count,vmax) : lots*count,8);
      orders=1;
     }
   double margin=0.0;
   if(!OrderCalcMargin(dir>0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL,_Symbol,lots*orders,price,margin) || margin>AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     { Skip("not enough free margin"); return(0); }
   if(InpTP>0.0 && InpTP<=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point+SymbolInfoDouble(_Symbol,SYMBOL_ASK)-SymbolInfoDouble(_Symbol,SYMBOL_BID))
     { Skip("TP is too small for this broker"); return(0); }
   double tp=(InpTP>0.0 ? NormPrice(price+dir*InpTP) : 0.0);
   if(tp<0.0)
      tp=0.0;
   g_lastTry=TimeCurrent();
   trade.SetDeviationInPoints((ulong)MathMax(10.0,MathRound(0.05*MathAbs(price-sl)/_Point)));   // slippage up to 5% of the SL distance
   int sent=0;
   for(int i=0; i<orders; i++)
     {
      bool ok=(dir>0 ? trade.Buy(lots,_Symbol,0.0,sl,tp,"PSE "+name) : trade.Sell(lots,_Symbol,0.0,sl,tp,"PSE "+name));
      uint rc=trade.ResultRetcode();
      if(!ok || (rc!=TRADE_RETCODE_DONE && rc!=TRADE_RETCODE_DONE_PARTIAL && rc!=TRADE_RETCODE_PLACED))
        {
         g_status=StringFormat("Order failed: %u %s",rc,trade.ResultRetcodeDescription());   // the rest is retried after 10 seconds
         Print(g_status);
         g_failLots=g_lots+sent*lots;
         g_failPrice=price;
         g_failName=name;
         break;
        }
      sent++;
     }
   if(sent==0)
      return(0);
   return(Hedging() ? sent : count);
  }
//+------------------------------------------------------------------+
//| The setup waits for its dip, seen on the bid like the chart      |
//+------------------------------------------------------------------+
void FirstEntry()
  {
   if(!g_wait || TimeCurrent()-g_lastTry<10)
      return;
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol,tk) || tk.ask<=0.0 || tk.bid<=0.0)
      return;
   int dir=g_bias;
   if(dir==0 || dir*(tk.bid-g_waitPrice)>0.0)
      return;
   // this candle was already traded before a restart or an input change
   if(GlobalVariableCheck(g_gvUsed) && GlobalVariableGet(g_gvUsed)==(double)(long)g_lastBar)
     { g_wait=false; return; }
   string why=Blocked(dir);
   if(why!="")
     { Skip(why); return; }
   double spread=tk.ask-tk.bid;
   double price=(dir>0 ? tk.ask : tk.bid);
   double risk=InpSL;
   if(risk<=0.0)
     {
      double swing=(dir>0 ? g_swingLow : g_swingHigh);
      if(swing<=0.0)
        { Skip("no H1 swing for the SL"); return; }
      double level=swing-dir*BUFFER*g_h1Range;
      if(dir*(g_waitSL-level)<0.0)            // the one that is further away
         level=g_waitSL;
      risk=MathMax(dir*(tk.bid-level),MIN_SL*g_h1Range);
      if(risk>MAX_SL*g_h1Range)
        { Skip("the swing is too far away for the SL"); return; }
      risk+=spread;                           // BUY pays it at the entry, SELL at the exit
     }
   double sl=NormPrice(price-dir*risk);
   if(sl<=0.0)
     { Skip("SL is larger than the price"); return; }
   double minStop=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   if(risk<=minStop+spread)
     { Skip("SL is too small for this broker"); return; }
   if(spread>risk*MAX_SPREAD_PCT_SL/100.0)
     { SpreadWait(); return; }               // tried again during this candle
   int sent=SendLegs(dir,InpLegs,sl,price,g_waitName);
   if(sent<=0)
      return;
   g_wait=false;
   g_add=false;
   SaveTrade(1,price,risk,0.0);
   EntryDone(dir,sent,g_waitName,"entry 1",sl);
  }
//+------------------------------------------------------------------+
//| Was the last failed order filled after all? Then it is counted,  |
//| so that it is not sent a second time                             |
//+------------------------------------------------------------------+
void CheckFailedOrder()
  {
   int extra=(int)MathRound((g_lots-g_failLots)/LegLots());
   bool first=(g_failLots<LegLots()/2.0);
   g_failLots=-1.0;
   if(extra<=0)
      return;
   Print("An order without an answer from the broker was filled: it is counted now");
   GlobalVariableSet(g_gvUsed,(double)(long)g_lastBar);
   g_add=false;
   if(g_left>0)                               // it was one of the missing legs
     { g_left=MathMax(0,g_left-extra); return; }
   if(!first)
      SaveTrade(Entries()+1,g_failPrice,GlobalVariableGet(g_gvRisk),GlobalVariableGet(g_gvTrail));
   g_left=MathMax(0,InpLegs-extra);
   g_leftUntil=TimeCurrent()+PeriodSeconds(PERIOD_M15)/3;
   g_leftName=g_failName;
  }
//+------------------------------------------------------------------+
//| DCA or pyramid in the open trade, and legs that are still missing|
//+------------------------------------------------------------------+
void AddToTrade()
  {
   MqlTick tk;
   if((!g_wait && !g_add && g_left<=0 && g_failLots<0.0) || !SymbolInfoTick(_Symbol,tk) || tk.ask<=0.0 || tk.bid<=0.0)
      return;
   // the dip came while a trade is open: it is used up
   if(g_wait && g_bias*(tk.bid-g_waitPrice)<=0.0)
      g_wait=false;
   if(TimeCurrent()-g_lastTry<10 || g_sl<=0.0 || Entries()<=0)
      return;
   if(g_failLots>=0.0)
      CheckFailedOrder();
   double price=(g_dir>0 ? tk.ask : tk.bid);
   double out=(g_dir>0 ? tk.bid : tk.ask);
   double minStop=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   bool   safe=(g_dir*(g_sl-NormPrice(g_avg))>=-_Point/2.0);          // SL at breakeven or better
   if(g_left>0)
     {
      if(TimeCurrent()>g_leftUntil || safe || g_dir*(out-g_sl)<=minStop)
         g_left=0;
      else
        {
         if(Blocked(g_dir)!="" || tk.ask-tk.bid>GlobalVariableGet(g_gvRisk)*MAX_SPREAD_PCT_SL/100.0)
            return;
         int more=SendLegs(g_dir,g_left,g_sl,price,g_leftName);
         g_left-=more;
         return;
        }
     }
   if(!g_add)
      return;
   if(g_bias!=g_dir || TimeCurrent()-g_lastBar>PeriodSeconds(PERIOD_M15)/3 || Entries()>=InpMaxEntry
      || (GlobalVariableCheck(g_gvUsed) && GlobalVariableGet(g_gvUsed)==(double)(long)g_lastBar))
     { g_add=false; return; }
   double last=GlobalVariableGet(g_gvLast);
   double lots=LegLots()*InpLegs;
   string kind="";
   if(!safe)
     {
      if(g_dir*(last-price)>GAP*g_h1Range && g_dir*(out-g_sl)>MathMax(0.3*g_h1Range,minStop))
         kind="DCA";
     }
   else
     {
      double avg=(g_avg*g_lots+price*lots)/(g_lots+lots);
      if(g_dir*(price-last)>GAP*g_h1Range && g_dir*(g_sl-avg)>=0.0 && g_dir*(out-g_sl)>minStop)
         kind="Pyramid";
     }
   if(kind=="")
     { g_add=false; return; }                 // wrong price for this setup
   string why=Blocked(g_dir);
   if(why!="")
     { Skip(why); return; }
   if(tk.ask-tk.bid>GlobalVariableGet(g_gvRisk)*MAX_SPREAD_PCT_SL/100.0)
     { SpreadWait(); return; }
   int sent=SendLegs(g_dir,InpLegs,g_sl,price,kind+" "+g_addName);
   if(sent<=0)
      return;
   g_add=false;
   int entries=Entries()+1;
   SaveTrade(entries,price,GlobalVariableGet(g_gvRisk),GlobalVariableGet(g_gvTrail));
   EntryDone(g_dir,sent,kind+" "+g_addName,"entry "+IntegerToString(entries),g_sl);
  }
//+------------------------------------------------------------------+
void EntryDone(const int dir,const int sent,const string name,const string which,const double sl)
  {
   GlobalVariableSet(g_gvUsed,(double)(long)g_lastBar);
   g_left=InpLegs-sent;
   g_leftUntil=TimeCurrent()+PeriodSeconds(PERIOD_M15)/3;
   g_leftName=name;
   ReadTrade();
   g_status=(dir>0 ? string("BUY ") : string("SELL "))+name+", "+which+" of "+IntegerToString(InpMaxEntry);
   PrintFormat("%s: %d leg(s) x %g lots, SL %s, loss of the whole trade at the SL about %.2f",g_status,sent,LegLots(),DoubleToString(sl,_Digits),LossAtSL());
   DrawPanel();
  }
//+------------------------------------------------------------------+
//| Loss of all open legs at the common SL in account money          |
//+------------------------------------------------------------------+
double LossAtSL()
  {
   if(g_legs==0 || g_sl<=0.0)
      return(0.0);
   double pl=0.0;
   if(!OrderCalcProfit(g_dir>0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL,_Symbol,g_lots,g_avg,g_sl,pl))
      return(0.0);
   return(MathMax(0.0,-pl));
  }
//+------------------------------------------------------------------+
void DrawLevel(const string name,const double price,const string text,const color clr,const ENUM_LINE_STYLE style)
  {
   string id=g_prefix+name;
   if(price<=0.0)
     {
      ObjectDelete(0,id);
      ObjectDelete(0,id+"_t");
      return;
     }
   datetime t1=iTime(_Symbol,PERIOD_M15,0)-20*PeriodSeconds(PERIOD_M15);
   datetime t2=t1+40*PeriodSeconds(PERIOD_M15);
   if(ObjectFind(0,id)<0)
     {
      ObjectCreate(0,id,OBJ_TREND,0,t1,price,t2,price);
      ObjectSetInteger(0,id,OBJPROP_COLOR,clr);
      ObjectSetInteger(0,id,OBJPROP_STYLE,style);
      ObjectSetInteger(0,id,OBJPROP_RAY_RIGHT,false);
      ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,id,OBJPROP_BACK,true);
     }
   if(ObjectFind(0,id+"_t")<0)
     {
      ObjectCreate(0,id+"_t",OBJ_TEXT,0,t2,price);
      ObjectSetInteger(0,id+"_t",OBJPROP_COLOR,clr);
      ObjectSetInteger(0,id+"_t",OBJPROP_FONTSIZE,8);
      ObjectSetInteger(0,id+"_t",OBJPROP_SELECTABLE,false);
     }
   ObjectMove(0,id,0,t1,price);
   ObjectMove(0,id,1,t2,price);
   ObjectMove(0,id+"_t",0,t2,price);
   ObjectSetString(0,id+"_t",OBJPROP_TEXT,text+"  "+DoubleToString(price,_Digits));
  }
//+------------------------------------------------------------------+
int Px(const int size)
  {
   return((int)MathRound(size*MathMax(96.0,(double)TerminalInfoInteger(TERMINAL_SCREEN_DPI))/96.0));
  }
//+------------------------------------------------------------------+
void PanelText(const string name,const int x,const int y,const string text,const color clr,const int size)
  {
   string id=g_prefix+"panel_"+name;
   if(ObjectFind(0,id)<0)
     {
      ObjectCreate(0,id,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,id,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
      ObjectSetString(0,id,OBJPROP_FONT,"Arial");
      ObjectSetInteger(0,id,OBJPROP_FONTSIZE,size);
     }
   ObjectSetInteger(0,id,OBJPROP_XDISTANCE,Px(x));
   ObjectSetInteger(0,id,OBJPROP_YDISTANCE,Px(y));
   ObjectSetInteger(0,id,OBJPROP_COLOR,clr);
   ObjectSetString(0,id,OBJPROP_TEXT,text=="" ? string(" ") : text);   // an empty text would show the word "Label"
  }
//+------------------------------------------------------------------+
void PanelBox(const string name,const int y,const int height,const color clr)
  {
   string id=g_prefix+"panel_"+name;
   if(ObjectFind(0,id)<0)
     {
      ObjectCreate(0,id,OBJ_RECTANGLE_LABEL,0,0,0);
      ObjectSetInteger(0,id,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,id,OBJPROP_BORDER_TYPE,BORDER_FLAT);
      ObjectSetInteger(0,id,OBJPROP_COLOR,clrGoldenrod);
      ObjectSetInteger(0,id,OBJPROP_BGCOLOR,clr);
      ObjectSetInteger(0,id,OBJPROP_XDISTANCE,Px(8));
      ObjectSetInteger(0,id,OBJPROP_XSIZE,Px(BOX_WIDTH));
      ObjectSetInteger(0,id,OBJPROP_YSIZE,Px(height));
     }
   ObjectSetInteger(0,id,OBJPROP_YDISTANCE,Px(y));
  }
//+------------------------------------------------------------------+
void PanelRow(const int row,const int top,const string name,const string value,const color clr)
  {
   int y=top+32+ROW_HEIGHT*row;
   PanelText("n"+IntegerToString(row),18,y,name,clrSilver,9);
   PanelText("v"+IntegerToString(row),112,y,value,clr,9);
  }
//+------------------------------------------------------------------+
string Distance(const double value,const string zero)
  {
   return(value>0.0 ? DoubleToString(value,_Digits) : zero);
  }
//+------------------------------------------------------------------+
void DrawPanel()
  {
   if(!g_draw)
      return;
   g_lastDraw=TimeCurrent();
   const int rows=9;
   const int notes=3;
   int top=(ChartGetInteger(0,CHART_SHOW_ONE_CLICK) ? 100 : 22);     // below the one-click trading buttons
   if(ObjectFind(0,g_prefix+"panel_box")<0 || ObjectFind(0,g_prefix+"panel_head")<0)
      ObjectsDeleteAll(0,g_prefix+"panel_");       // the boxes must be created before the texts
   PanelBox("box",top,40+ROW_HEIGHT*(rows+notes),C'18,24,38');
   PanelBox("head",top,26,C'38,52,84');

   bool   allowed=(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) && MQLInfoInteger(MQL_TRADE_ALLOWED));
   string state="RUNNING";
   color  clr=clrLime;
   if(Halted())
     { state="STOPPED"; clr=clrTomato; }
   else
      if(!allowed)
        { state="ALGO TRADING IS OFF"; clr=clrTomato; }
      else
         if(!TerminalInfoInteger(TERMINAL_CONNECTED))
           { state="NO CONNECTION"; clr=clrTomato; }
         else
            if(g_lastBar==0)
              { state="LOADING"; clr=clrOrange; }
   PanelText("title",18,top+5,"PureSwing  "+_Symbol,clrGold,10);
   PanelText("state",BOX_WIDTH-2,top+6,state,clr,9);
   ObjectSetInteger(0,g_prefix+"panel_state",OBJPROP_ANCHOR,ANCHOR_RIGHT_UPPER);

   if(g_lastBar==0)
      PanelRow(0,top,"Bias","waiting for prices",clrSilver);
   else
      PanelRow(0,top,"Bias",g_bias>0 ? string("BUY only") : g_bias<0 ? string("SELL only") : string("none, no new trade"),g_bias>0 ? clrLime : g_bias<0 ? clrTomato : clrOrange);
   PanelRow(1,top,"Trend",g_lastBar==0 ? string("") : g_biasText,clrWhite);
   if(g_legs>0)
     {
      PanelRow(2,top,"Trade",(g_dir>0 ? string("BUY ") : string("SELL "))+StringFormat("%g lots, entry %d of %d",NormalizeDouble(g_lots,8),Entries(),InpMaxEntry),g_dir>0 ? clrLime : clrTomato);
      PanelRow(3,top,"Average",DoubleToString(g_avg,_Digits)+StringFormat("  (%d orders)",g_legs),clrWhite);
      PanelRow(4,top,"SL now",g_sl>0.0 ? DoubleToString(g_sl,_Digits)+StringFormat("  (loss there %.2f)",LossAtSL()) : string("missing"),g_sl>0.0 ? clrWhite : clrTomato);
      PanelRow(5,top,"Profit now",StringFormat("%.2f",g_profit),g_profit>=0.0 ? clrLime : clrTomato);
     }
   else
     {
      PanelRow(2,top,"Trade","No open trade",clrWhite);
      PanelRow(3,top,"Average","-",clrWhite);
      PanelRow(4,top,"SL now","-",clrWhite);
      PanelRow(5,top,"Profit now","-",clrWhite);
     }
   double dd=Drawdown();
   PanelRow(6,top,"Drawdown",InpMaxDDPct<=0.0 ? StringFormat("%.1f%% (limit off)",dd) : StringFormat("%.1f%% of max %.1f%%",dd,InpMaxDDPct),InpMaxDDPct>0.0 && dd>=0.5*InpMaxDDPct ? clrTomato : clrWhite);
   PanelRow(7,top,"SL | TP",Distance(InpSL,"behind the swing")+" | "+Distance(InpTP,"trail only"),clrSilver);
   PanelRow(8,top,"BE | Trail",Distance(InpBreakeven,"1 x SL")+" | "+Distance(InpTrailStart,"after breakeven"),clrSilver);

   // a long status goes on in the next line
   string rest=g_status;
   for(int i=0; i<notes; i++)
     {
      int cut=StringLen(rest);
      if(cut>NOTE_CHARS)
        {
         cut=NOTE_CHARS;
         while(cut>1 && StringGetCharacter(rest,cut)!=' ')
            cut--;
        }
      PanelText("note"+IntegerToString(i),18,top+34+ROW_HEIGHT*(rows+i),StringSubstr(rest,0,cut),clrGold,9);
      rest=StringSubstr(rest,cut);
      StringTrimLeft(rest);
     }
   DrawLevel("WAIT",g_wait && g_legs==0 ? g_waitPrice : 0.0,"Entry "+g_waitName,clrDodgerBlue,STYLE_DOT);
   DrawLevel("AVG",g_legs>0 ? g_avg : 0.0,"Average price",clrGoldenrod,STYLE_DOT);
   ChartRedraw(0);
  }
//+------------------------------------------------------------------+
