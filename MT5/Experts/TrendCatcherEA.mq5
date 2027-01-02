//+------------------------------------------------------------------+
//| TrendCatcherEA                                                   |
//|                                                                  |
//| Follows the 4H trend with four trend ideas. Each idea has its    |
//| own BUY and its own SELL trade, so a new setup is always taken,  |
//| also while older trades are in loss. Works on any chart          |
//| timeframe: all signals come from closed H4 candles.              |
//|                                                                  |
//| The four ideas (+1 BUY, -1 SELL):                                |
//|  Momentum   : 250-candle return / its volatility beyond 0.5      |
//|  Keltner    : close more than 2.5 ATR from EMA40, with the trend |
//|  Supertrend : Supertrend(10,3) turns, with the trend             |
//|  Donchian   : close beyond the high/low of 150 candles           |
//|  Re-entry   : the idea still points that way and the close is    |
//|               beyond the last 20 candles                         |
//| "With the trend" = close above / below the close 100 candles ago |
//|                                                                  |
//| High probability = all four ideas agree and the SMA300 points    |
//| the same way: the first entry is InpHighX times larger.          |
//|                                                                  |
//| One trade has up to InpEntries entries. After the first one:     |
//|  DCA        : the price is one DCA step against the last entry,  |
//|               only while the trade has no SL yet                 |
//|  Pullback   : the trade is in profit, the price came back to the |
//|               EMA20 within 3 candles and the 4H candle closes    |
//|               beyond the candle before it, with the trend        |
//|                                                                  |
//| Exits. There is no SL and no TP at the entry:                    |
//|  Breakeven  : optional, SL to the average price                  |
//|  Trailing   : SL order behind the best price, only in profit     |
//|  Recovery   : when the 4H trend has turned (3 of 4 measures and  |
//|               a 20-candle break against the trade) the trade is  |
//|               closed, also in loss                               |
//|  Max drawdown closes all trades of this EA and stops it          |
//|                                                                  |
//| WARNING: until breakeven or trailing starts a trade has no SL    |
//| at the broker. While the terminal is off nothing protects it.    |
//|                                                                  |
//| It only touches and counts its own trades on the chart symbol.   |
//| Needs a hedging account. Not financial advice, use a demo first. |
//+------------------------------------------------------------------+
#property copyright "TrendCatcherEA"
#property version   "1.01"
#property description "4H trend EA: four trend ideas, DCA, trailing, recovery when the trend turns. No SL at the entry. Test on demo first."

#include <Trade/Trade.mqh>

input group "=== Size ==="
input double InpLots       = 0.01;   // Lot size of each order
input int    InpLegs       = 1;      // Legs: orders per entry (1-10)
input double InpHighX      = 2.0;    // High probability setup: lot x (1 = off)

input group "=== Entries of one trade: first + DCA / pullback / re-entry ==="
input int    InpEntries    = 4;      // Entries per trade (1-10)
input double InpNextLots   = 0.0;    // Lot size of the DCA / pullback entries (0 = same as the first)
input double InpDcaStep    = 0.0;    // DCA step $ (step and increment 0 = auto)
input double InpDcaPlus    = 0.0;    // DCA increment $: each next step is larger by this

input group "=== Profit protection, price distance in $ ==="
input double InpBreakeven  = 0.0;    // Breakeven: SL to the entry after $ (0 = off)
input double InpTrailStart = 0.0;    // Trailing start after $ (0 = auto, 4 x average 4H candle)

input group "=== Protection ==="
input double InpMaxDDPct   = 20.0;   // Max drawdown % of this EA (0 = off)

// Fixed settings, the same values as in the tests
const long   MAGIC             = 283000; // + 10 x basket + entry number
const int    WINDOW            = 1000;   // H4 candles used at every new candle
const int    MIN_CANDLES       = 400;
const double DCA_ATR           = 2.0;    // auto steps: 2, 6, 10 ... x ATR
const double DCA_PLUS_ATR      = 4.0;
const double TRAIL_ATR         = 3.5;    // distance of the trailing SL
const double START_ATR         = 4.0;    // profit that starts it
const double TRAIL_STEP        = 0.03;   // x ATR: smaller SL changes are not sent
const int    ENTRY_SECONDS     = 3600;   // an entry that failed is tried again for this long
const double NONE              = 1.0e100;
const int    NOTE_CHARS        = 64;     // characters in one line at the bottom of the dashboard
const int    BOX_WIDTH         = 500;    // dashboard, pixels at 100% screen scaling

// A basket is one idea in one direction: 0 = Momentum BUY, 1 = Momentum SELL, 2 = Keltner BUY ...
#define BASKETS 8
#define IDEAS   4

CTrade   trade;

// result of the last closed H4 candle
int      g_state[IDEAS];     // where the idea points: 1, -1, 0
int      g_score=0;          // sum of the four trend measures, -4 to 4
int      g_day=0;            // SMA300: 1 up, -1 down
int      g_pullback=0;       // a pullback ended: 1 up, -1 down
double   g_atr=0.0;
datetime g_lastBar=0;
datetime g_lastTry=0;        // last try to read the candles

// open trades of each basket, read again on every tick
int      g_legs[BASKETS];
int      g_entries[BASKETS]; // number of the last entry, 1 = the first one
double   g_lots[BASKETS];
double   g_avg[BASKETS];
double   g_sl[BASKETS];      // best SL of the legs, 0 = none
double   g_last[BASKETS];    // average price of the last entry
double   g_firstLot[BASKETS];
double   g_profit[BASKETS];
datetime g_firstTime[BASKETS];
datetime g_lastTime[BASKETS];
double   g_deep[BASKETS];     // best entry price: the first entry or the last DCA
datetime g_deepTime[BASKETS];
bool     g_locked[BASKETS];  // breakeven or trailing has set the SL
ulong    g_sign=0;           // changes with every own position
bool     g_first=true;       // positions were not read yet

// orders that must still be sent
int      g_fill[BASKETS];    // entry number - 1, -1 = nothing
bool     g_fillPull[BASKETS];// it is a pullback entry
double   g_fillLots[BASKETS];
datetime g_fillUntil[BASKETS];
bool     g_fillHigh[BASKETS];
datetime g_wait[BASKETS];    // no order before this time
bool     g_noDca[BASKETS];
bool     g_exit[BASKETS];    // the trend has turned: close it
string   g_exitWhy[BASKETS];
double   g_best[BASKETS];    // best price since the first entry or the last DCA, 0 = unknown
datetime g_bestFor[BASKETS]; // entry time it belongs to
bool     g_bestRead[BASKETS];// the candles since that entry were read
datetime g_modWait[BASKETS];
datetime g_lastClose=0;
datetime g_lastOut[BASKETS]; // last exit in the history

// closed trades of this EA since it was attached
double   g_closed=0.0;
double   g_today=0.0;
int      g_deals=0;
int      g_wins=0;
datetime g_statTime=0;
datetime g_statUntil=0;
datetime g_ddSince=0;
datetime g_begin=0;          // first price after the start
datetime g_lowSince=0;       // since when trades or history are incomplete, 0 = complete
bool     g_ready=false;      // trades and history were complete once since the start
datetime g_doneBar=0;        // last candle whose exits are done
long     g_login=0;

string   g_block="";         // not empty = this chart must not trade
datetime g_blockTime=0;
bool     g_draw=false;
datetime g_lastDraw=0;
string   g_status="Waiting for the first price";
string   g_prefix="TC4_";
string   g_gvStart="";
string   g_gvPeak="";
string   g_gvHalt="";
string   g_gvSeen="";        // own open positions + own exits, this number never gets smaller
string   g_gvClosed="";
string   g_gvBar="";

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpLegs<1 || InpLegs>10)
     { Print("Invalid input: legs must be 1 to 10"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpHighX<1.0 || InpHighX>20.0)
     { Print("Invalid input: high probability lot x must be 1 to 20"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpEntries<1 || InpEntries>10)
     { Print("Invalid input: entries per trade must be 1 to 10"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpDcaStep<0.0 || InpDcaPlus<0.0 || InpBreakeven<0.0 || InpTrailStart<0.0)
     { Print("Invalid input: DCA step, DCA increment, breakeven and trailing start must not be negative"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpMaxDDPct<0.0 || InpMaxDDPct>=100.0)
     { Print("Invalid input: max drawdown must be 0 (off) to 99%"); return(INIT_PARAMETERS_INCORRECT); }
   double vmin=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   if(InpLots<=0.0 || InpLots<vmin-0.00000001 || (vmax>0.0 && InpLots>vmax))
     { PrintFormat("Invalid input: lot size must be %g to %g on this symbol",vmin,vmax); return(INIT_PARAMETERS_INCORRECT); }
   if(InpNextLots<0.0 || (InpNextLots>0.0 && InpNextLots<vmin-0.00000001) || (vmax>0.0 && InpNextLots>vmax))
     { PrintFormat("Invalid input: lot size of the DCA / pullback entries must be 0 or %g to %g on this symbol",vmin,vmax); return(INIT_PARAMETERS_INCORRECT); }

   SetNames();
   if(MQLInfoInteger(MQL_TESTER))     // every test starts without notes of an earlier one
      DeleteNotes();

   g_lastBar=0;
   g_lastTry=0;
   g_lastClose=0;
   g_lastDraw=0;
   g_statTime=0;
   g_statUntil=0;
   g_ddSince=0;
   g_begin=0;
   g_lowSince=0;
   g_ready=false;
   g_doneBar=0;
   g_first=true;
   g_sign=0;
   g_block="";
   g_blockTime=0;
   g_status="Waiting for the first price";
   for(int b=0; b<BASKETS; b++)
     {
      g_fill[b]=-1;
      g_wait[b]=0;
      g_modWait[b]=0;
      g_noDca[b]=false;
      g_exit[b]=false;
      g_best[b]=0.0;
      g_bestFor[b]=0;
      g_bestRead[b]=false;
      g_lastOut[b]=0;
     }
   // no drawing in a non-visual test, it only slows it down
   g_draw=(!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE));
   PrintFormat("Inputs in use: lots %g x %d legs, high probability x %g, %d entries, next lots %g, DCA step %s + %s, breakeven %s, trailing start %s, max drawdown %.1f%%",
               FixLots(InpLots),InpLegs,InpHighX,InpEntries,InpNextLots,DoubleToString(InpDcaStep,_Digits),DoubleToString(InpDcaPlus,_Digits),DoubleToString(InpBreakeven,_Digits),DoubleToString(InpTrailStart,_Digits),InpMaxDDPct);
   CheckBlock();
   ReadBaskets();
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
   if(reason==REASON_REMOVE && g_block=="")   // taken off the chart: the counting starts again next time
      DeleteNotes();
  }
//+------------------------------------------------------------------+
//| Notes that survive a restart belong to one account and symbol    |
//+------------------------------------------------------------------+
void SetNames()
  {
   g_login=AccountInfoInteger(ACCOUNT_LOGIN);
   string id=g_prefix+IntegerToString(g_login)+"_"+_Symbol;
   g_gvStart=id+"_start";
   g_gvPeak=id+"_peak";
   g_gvHalt=id+"_halt";
   g_gvSeen=id+"_seen";
   g_gvClosed=id+"_closed";
   g_gvBar=id+"_bar";
  }
//+------------------------------------------------------------------+
void DeleteNotes()
  {
   GlobalVariableDel(g_gvStart);
   GlobalVariableDel(g_gvPeak);
   GlobalVariableDel(g_gvHalt);
   GlobalVariableDel(g_gvSeen);
   GlobalVariableDel(g_gvClosed);
   GlobalVariableDel(g_gvBar);
  }
//+------------------------------------------------------------------+
bool Connected()
  {
   return(MQLInfoInteger(MQL_TESTER) || TerminalInfoInteger(TERMINAL_CONNECTED));
  }
//+------------------------------------------------------------------+
bool TradeAllowed()
  {
   return(MQLInfoInteger(MQL_TESTER) || (TerminalInfoInteger(TERMINAL_TRADE_ALLOWED) && MQLInfoInteger(MQL_TRADE_ALLOWED)));
  }
//+------------------------------------------------------------------+
void OnTimer()
  {
   ReadBaskets();
   DrawPanel();
  }
//+------------------------------------------------------------------+
void OnTick()
  {
   datetime now=TimeCurrent();
   if(AccountInfoInteger(ACCOUNT_LOGIN)!=g_login)      // it was not known yet at the start
     {
      SetNames();
      g_begin=0;
      g_ready=false;
      g_lastBar=0;
      g_doneBar=0;
      g_statTime=0;
     }
   if(g_begin==0)
      g_begin=now;
   if(now-g_blockTime>=2)
      CheckBlock();
   if(g_block!="")
     {
      ReadBaskets();
      if(now-g_lastDraw>=2)
         DrawPanel();
      return;
     }
   ReadBaskets();
   Statistics();
   if(!g_ready)
     {
      // after a terminal start the trades can show up later than the first prices
      g_status="Loading the trades and the history of this EA";
      if(now-g_lastDraw>=2)
         DrawPanel();
      return;
     }
   datetime bar=iTime(_Symbol,PERIOD_H4,0);
   bool     newBar=false;
   if(bar!=0 && bar!=g_lastBar && now!=g_lastTry)
     {
      g_lastTry=now;
      newBar=Analyse(bar);
      if(newBar)
         g_lastBar=bar;
     }
   CheckDrawdown();
   bool halted=Halted();
   for(int b=0; b<BASKETS; b++)
     {
      if(halted)
        { g_fill[b]=-1; g_exit[b]=true; g_exitWhy[b]="max drawdown"; }
      if(g_legs[b]==0)
        {
         if(now>=g_wait[b])
           {
            g_exit[b]=false;
            g_noDca[b]=false;
            if(g_fill[b]>0)
               g_fill[b]=-1;            // the trade is over, a DCA makes no sense any more
           }
        }
      else
         if(!g_exit[b] && g_lastBar!=0)
           {
            Protect(b);
            if(!g_exit[b])
               StartDca(b);
           }
     }
   CloseMarked();
   if(g_lastBar!=0 && g_doneBar!=g_lastBar)
     {
      bool pending=false;
      for(int b=0; b<BASKETS; b++)
         pending=(pending || (g_exit[b] && g_legs[b]>0));
      if(!pending)
        {
         g_doneBar=g_lastBar;
         GlobalVariableSet(g_gvBar,(double)(long)g_lastBar);
        }
     }
   if(!halted && g_lastBar!=0)
      for(int b=0; b<BASKETS; b++)
         if(g_fill[b]>=0 && !g_exit[b])
            SendMissing(b);
   if(newBar || now-g_lastDraw>=2)
      DrawPanel();
  }
//+------------------------------------------------------------------+
//| Reasons why this chart must not trade at all                     |
//+------------------------------------------------------------------+
void CheckBlock()
  {
   g_blockTime=TimeCurrent();
   string why="";
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      why="NOT TRADING: this EA needs a hedging account";
   else
      if(!MQLInfoInteger(MQL_TESTER))
        {
         // the same trades must not be managed by two charts
         string mark=g_prefix+"active";
         bool   mine=(ObjectFind(0,mark)>=0);
         for(long id=ChartFirst(); id>=0 && why==""; id=ChartNext(id))
            if(id!=ChartID() && ChartSymbol(id)==_Symbol && ObjectFind(id,mark)>=0 && (!mine || id<ChartID()))
               why="NOT TRADING: this EA already runs on another "+_Symbol+" chart";
         if(why=="" && !mine)
           {
            ObjectCreate(0,mark,OBJ_LABEL,0,0,0);
            ObjectSetString(0,mark,OBJPROP_TEXT," ");
            ObjectSetInteger(0,mark,OBJPROP_SELECTABLE,false);
           }
         if(why!="" && mine)
            ObjectDelete(0,mark);
        }
   if(why!=g_block)
     {
      g_block=why;
      g_status=(why=="" ? string("Waiting for a setup") : why);
      Print(g_status);
      g_lastBar=0;
      g_statTime=0;
     }
  }
//+------------------------------------------------------------------+
//| Names and numbers                                                |
//+------------------------------------------------------------------+
string IdeaName(const int w)
  {
   return(w==0 ? string("Momentum") : w==1 ? string("Keltner") : w==2 ? string("Supertrend") : string("Donchian"));
  }
//+------------------------------------------------------------------+
int Dir(const int b)
  {
   return(b%2==0 ? 1 : -1);
  }
//+------------------------------------------------------------------+
string BasketName(const int b)
  {
   return(IdeaName(b/2)+(Dir(b)>0 ? string(" BUY") : string(" SELL")));
  }
//+------------------------------------------------------------------+
//| Basket x 10 + entry number - 1 of an own magic number, else -1   |
//+------------------------------------------------------------------+
int SlotOf(const long magic)
  {
   long k=magic-MAGIC;
   return(k>=0 && k<BASKETS*10 && k%10<10 ? (int)k : -1);
  }
//+------------------------------------------------------------------+
double NormPrice(const double price)
  {
   double tick=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   if(tick<=0.0)
      tick=_Point;
   return(NormalizeDouble(MathRound(price/tick)*tick,_Digits));
  }
//+------------------------------------------------------------------+
double FixLots(const double want)
  {
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double vmin=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   double lots=want;
   if(step>0.0)
      lots=MathFloor(lots/step+0.000001)*step;
   if(vmax>0.0)
      lots=MathMin(lots,vmax);
   return(NormalizeDouble(MathMax(lots,vmin),8));
  }
//+------------------------------------------------------------------+
//| Distance from entry number `entry` to the next DCA               |
//+------------------------------------------------------------------+
double DcaDistance(const int entry)
  {
   if(InpDcaStep<=0.0 && InpDcaPlus<=0.0)
      return((DCA_ATR+(entry-1)*DCA_PLUS_ATR)*g_atr);
   return((InpDcaStep>0.0 ? InpDcaStep : DCA_ATR*g_atr)+(entry-1)*InpDcaPlus);
  }
//+------------------------------------------------------------------+
double TrailStart()
  {
   return(InpTrailStart>0.0 ? InpTrailStart : START_ATR*g_atr);
  }
//+------------------------------------------------------------------+
//| With an own trailing start the SL follows at the same distance,  |
//| so it begins at the entry price: start 6, at +12 the SL is at +6 |
//+------------------------------------------------------------------+
double TrailDistance()
  {
   return(InpTrailStart>0.0 ? MathMin(InpTrailStart,TRAIL_ATR*g_atr) : TRAIL_ATR*g_atr);
  }
//+------------------------------------------------------------------+
//| Is the selected position one of this EA on this symbol?          |
//+------------------------------------------------------------------+
int MySlot(const ulong ticket)
  {
   if(ticket==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol)
      return(-1);
   return(SlotOf(PositionGetInteger(POSITION_MAGIC)));
  }
//+------------------------------------------------------------------+
void ReadBaskets()
  {
   double   lastLots[BASKETS];
   ulong    sign=0;
   for(int b=0; b<BASKETS; b++)
     {
      g_legs[b]=0;
      g_entries[b]=0;
      g_lots[b]=0.0;
      g_avg[b]=0.0;
      g_sl[b]=0.0;
      g_last[b]=0.0;
      g_firstLot[b]=0.0;
      g_profit[b]=0.0;
      g_firstTime[b]=0;
      g_lastTime[b]=0;
      g_deep[b]=0.0;
      g_deepTime[b]=0;
      g_locked[b]=false;
      lastLots[b]=0.0;
     }
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      int   slot=MySlot(t);
      if(slot<0)
         continue;
      int    b=slot/10;
      int    e=slot%10+1;
      double lots=PositionGetDouble(POSITION_VOLUME);
      double open=PositionGetDouble(POSITION_PRICE_OPEN);
      double sl=PositionGetDouble(POSITION_SL);
      datetime when=(datetime)PositionGetInteger(POSITION_TIME);
      sign+=t*31+(ulong)MathRound(lots*100000.0);
      g_legs[b]++;
      g_lots[b]+=lots;
      g_avg[b]+=lots*open;
      g_profit[b]+=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
      if(sl>0.0 && (g_sl[b]<=0.0 || Dir(b)*(sl-g_sl[b])>0.0))
         g_sl[b]=sl;
      if(e>g_entries[b])
        { g_entries[b]=e; g_last[b]=0.0; lastLots[b]=0.0; }
      if(e==g_entries[b])
        { g_last[b]+=lots*open; lastLots[b]+=lots; }
      if(g_firstTime[b]==0 || when<g_firstTime[b])
        { g_firstTime[b]=when; g_firstLot[b]=lots; }
      if(when>g_lastTime[b])
         g_lastTime[b]=when;
      if(g_deep[b]<=0.0 || Dir(b)*(g_deep[b]-open)>0.0)
        { g_deep[b]=open; g_deepTime[b]=when; }
     }
   for(int b=0; b<BASKETS; b++)
      if(g_legs[b]>0)
        {
         g_avg[b]/=g_lots[b];
         g_last[b]/=lastLots[b];
         g_locked[b]=(g_sl[b]>0.0 && Dir(b)*(g_sl[b]-NormPrice(g_deep[b]))>=-_Point/2.0);
        }
   if(sign!=g_sign || g_first)
     {
      g_sign=sign;
      g_first=false;
      g_statUntil=TimeCurrent()+10;          // the history can be a moment later than the position list
     }
  }
//+------------------------------------------------------------------+
//| Closed profit of this EA on this symbol since it was attached.   |
//| A trade closed by hand has no magic number in its exit, so exits |
//| are found by the position number                                 |
//+------------------------------------------------------------------+
void Statistics()
  {
   datetime now=TimeCurrent();
   if(now==g_statTime || (g_statTime!=0 && now>g_statUntil && now-g_statTime<300))
      return;
   if(!GlobalVariableCheck(g_gvStart))
     {
      if(!Connected() || (now-g_begin<5 && !MQLInfoInteger(MQL_TESTER)))
         return;
      datetime start=now;
      for(int b=0; b<BASKETS; b++)
         if(g_firstTime[b]>0 && g_firstTime[b]<start)
            start=g_firstTime[b];            // trades that are open already belong to it
      GlobalVariableSet(g_gvStart,(double)(long)start);
     }
   if(!HistorySelect((datetime)(long)GlobalVariableGet(g_gvStart),now+86400))
      return;
   g_statTime=now;
   datetime day=now-now%86400;
   ulong  ids[];
   int    slots[];
   double money[];
   int    n=0;
   int    seen=0;
   double sum=0.0,today=0.0;
   int    total=HistoryDealsTotal();
   ArrayResize(ids,total);
   ArrayResize(slots,total);
   ArrayResize(money,total);
   for(int i=0; i<total; i++)
     {
      ulong t=HistoryDealGetTicket(i);
      if(t==0 || HistoryDealGetString(t,DEAL_SYMBOL)!=_Symbol)
         continue;
      ulong id=(ulong)HistoryDealGetInteger(t,DEAL_POSITION_ID);
      int   k=n-1;
      while(k>=0 && ids[k]!=id)
         k--;
      bool  out=(HistoryDealGetInteger(t,DEAL_ENTRY)!=DEAL_ENTRY_IN);
      if(k<0)
        {
         int slot=(out ? -1 : SlotOf(HistoryDealGetInteger(t,DEAL_MAGIC)));
         if(slot<0)
            continue;
         k=n;
         ids[n]=id;
         slots[n]=slot;
         money[n]=0.0;
         n++;
        }
      double p=HistoryDealGetDouble(t,DEAL_PROFIT)+HistoryDealGetDouble(t,DEAL_SWAP)+HistoryDealGetDouble(t,DEAL_COMMISSION)+HistoryDealGetDouble(t,DEAL_FEE);
      datetime when=(datetime)HistoryDealGetInteger(t,DEAL_TIME);
      sum+=p;
      money[k]+=p;
      if(when>=day)
         today+=p;
      if(out)
         seen++;
      if(out && when>g_lastOut[slots[k]/10])
         g_lastOut[slots[k]/10]=when;
     }
   // a position that is gone must have an exit in the history, otherwise something is not loaded yet
   for(int b=0; b<BASKETS; b++)
      seen+=g_legs[b];
   int known=(GlobalVariableCheck(g_gvSeen) ? (int)GlobalVariableGet(g_gvSeen) : 0);
   if(seen<known)
     {
      if(g_lowSince==0)
         g_lowSince=now;
      g_statUntil=now+10;
      if(now-g_lowSince<60)
         return;
      g_ready=true;                          // go on trading, with the last known result
      if(GlobalVariableCheck(g_gvClosed))
         g_closed=GlobalVariableGet(g_gvClosed);
      if(now-g_lowSince<3600)
         return;
      Print("The history of this EA is shorter than before, it goes on with what is there");
      if(GlobalVariableCheck(g_gvPeak) && GlobalVariableCheck(g_gvClosed))
         GlobalVariableSet(g_gvPeak,GlobalVariableGet(g_gvPeak)+sum-GlobalVariableGet(g_gvClosed));
     }
   g_lowSince=0;
   g_ready=true;
   if(seen!=known)
     {
      GlobalVariableSet(g_gvSeen,seen);
      GlobalVariableSet(g_gvClosed,sum);
      GlobalVariablesFlush();                // also there after a crash of the terminal
     }
   g_closed=sum;
   g_today=today;
   g_deals=0;
   g_wins=0;
   for(int k=0; k<n; k++)
     {
      bool open=false;
      for(int i=PositionsTotal()-1; i>=0 && !open; i--)
        {
         ulong t=PositionGetTicket(i);
         open=(t>0 && (ulong)PositionGetInteger(POSITION_IDENTIFIER)==ids[k]);
        }
      if(open)
         continue;
      g_deals++;
      if(money[k]>0.0)
         g_wins++;
     }
   if(!GlobalVariableCheck(g_gvPeak) || g_closed>GlobalVariableGet(g_gvPeak))
      GlobalVariableSet(g_gvPeak,g_closed);
  }
//+------------------------------------------------------------------+
double Floating()
  {
   double sum=0.0;
   for(int b=0; b<BASKETS; b++)
      sum+=g_profit[b];
   return(sum);
  }
//+------------------------------------------------------------------+
//| Loss of this EA since its best closed result, in % of the        |
//| balance at that time. Trades of others do not count              |
//+------------------------------------------------------------------+
double Drawdown()
  {
   if(!g_ready || !GlobalVariableCheck(g_gvPeak))
      return(0.0);
   double lost=MathMax(0.0,GlobalVariableGet(g_gvPeak)-g_closed);
   double base=AccountInfoDouble(ACCOUNT_BALANCE)+AccountInfoDouble(ACCOUNT_CREDIT)+lost;
   return(base>0.0 ? MathMax(0.0,lost-Floating())/base*100.0 : 0.0);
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
      if((g_lowSince!=0 && TimeCurrent()-g_lowSince<60) || Drawdown()<InpMaxDDPct)
        { g_ddSince=0; return; }
      if(g_ddSince==0)
         g_ddSince=TimeCurrent();
      if(TimeCurrent()-g_ddSince<5)
         return;                             // a trade that just closed can be missing in the history
      GlobalVariableSet(g_gvHalt,InpMaxDDPct);
      GlobalVariablesFlush();
      PrintFormat("Max drawdown %.1f%% reached: closing all trades of this EA, no new trades",InpMaxDDPct);
     }
   g_status=StringFormat("STOPPED: max drawdown %.1f%% reached. To go on, remove the EA from the chart and attach it again",InpMaxDDPct);
  }
//+------------------------------------------------------------------+
//| Reads the closed H4 candles. False = history not complete yet    |
//+------------------------------------------------------------------+
bool Analyse(const datetime bar)
  {
   MqlRates r[];
   ArraySetAsSeries(r,false);
   int n=CopyRates(_Symbol,PERIOD_H4,0,WINDOW,r)-1;      // without the open candle
   if(n<MIN_CANDLES || r[n].time!=bar)
     {
      g_status=(n<MIN_CANDLES ? StringFormat("Loading H4 candles: %d of %d",MathMax(n,0),MIN_CANDLES) : string("Loading H4 candles"));
      return(false);
     }
   double atr[],ema[],fast[];
   int    st[];
   ArrayResize(atr,n);
   ArrayResize(ema,n);
   ArrayResize(fast,n);
   ArrayResize(st,n);
   double a14=0.0,a10=0.0,up=0.0,dn=0.0;
   for(int i=0; i<n; i++)
     {
      double tr=(i>0 ? MathMax(r[i].high,r[i-1].close)-MathMin(r[i].low,r[i-1].close) : r[i].high-r[i].low);
      a14=(i<14 ? (a14*i+tr)/(i+1) : a14+(tr-a14)/14.0);
      a10=(i<10 ? (a10*i+tr)/(i+1) : a10+(tr-a10)/10.0);
      atr[i]=a14;
      ema[i]=(i>0 ? ema[i-1]+(r[i].close-ema[i-1])*2.0/41.0 : r[i].close);
      fast[i]=(i>0 ? fast[i-1]+(r[i].close-fast[i-1])*2.0/21.0 : r[i].close);
      double mid=(r[i].high+r[i].low)/2.0;
      double u=mid+3.0*a10;
      double d=mid-3.0*a10;
      if(i==0)
        { up=u; dn=d; st[i]=1; continue; }
      if(!(u<up || r[i-1].close>up))
         u=up;
      if(!(d>dn || r[i-1].close<dn))
         d=dn;
      st[i]=(st[i-1]<0 ? (r[i].close>u ? 1 : -1) : (r[i].close<d ? -1 : 1));
      up=u;
      dn=d;
     }
   int i=n-1;
   if(atr[i]<=0.0 || atr[i-1]<=0.0 || r[i].close<=0.0)
      return(false);
   g_atr=atr[i];
   double c=r[i].close;
   int mom=(c>r[i-100].close ? 1 : c<r[i-100].close ? -1 : 0);
   int b20=Break(r,i,20);
   int b150=Break(r,i,150);
   double k0=(c-ema[i])/atr[i];
   double k1=(r[i-1].close-ema[i-1])/atr[i-1];
   double m0=Momentum(r,i);
   double m1=Momentum(r,i-1);
   int go[IDEAS];
   go[0]=(m0>0.5 && m1<=0.5 ? 1 : m0<-0.5 && m1>=-0.5 ? -1 : 0);
   go[1]=(k0>2.5 && k1<=2.5 && mom==1 ? 1 : k0<-2.5 && k1>=-2.5 && mom==-1 ? -1 : 0);
   go[2]=(st[i]>0 && st[i-1]<0 && mom==1 ? 1 : st[i]<0 && st[i-1]>0 && mom==-1 ? -1 : 0);
   go[3]=b150;
   for(int w=0; w<IDEAS; w++)
      g_state[w]=State(w,r,ema,st,i);
   g_score=g_state[0]+g_state[1]+g_state[2]+g_state[3];
   // candles that closed while the EA was off: when did the trend turn against BUY / SELL?
   datetime turn[2];
   turn[0]=0;
   turn[1]=0;
   datetime done=(GlobalVariableCheck(g_gvBar) ? (datetime)(long)GlobalVariableGet(g_gvBar) : bar);
   for(int q=i-1; q>=260 && r[q+1].time>done; q--)
     {
      int sum=State(0,r,ema,st,q)+State(1,r,ema,st,q)+State(2,r,ema,st,q)+State(3,r,ema,st,q);
      int brk=Break(r,q,20);
      if(sum<=-3 && brk==-1 && turn[0]==0)
         turn[0]=r[q+1].time;
      if(sum>=3 && brk==1 && turn[1]==0)
         turn[1]=r[q+1].time;
     }
   double s0=Average(r,i,300);
   double s1=Average(r,i-30,300);
   g_day=(c>s0 && s0>s1 ? 1 : c<s0 && s0<s1 ? -1 : 0);
   bool low=false,high=false;
   for(int q=i-2; q<=i; q++)
     {
      low=(low || r[q].low<=fast[q]);
      high=(high || r[q].high>=fast[q]);
     }
   g_pullback=(low && c>fast[i] && c>r[i-1].high && g_score>=3 ? 1 : high && c<fast[i] && c<r[i-1].low && g_score<=-3 ? -1 : 0);

   datetime until=TimeCurrent()+ENTRY_SECONDS;
   string   taken="";
   for(int b=0; b<BASKETS; b++)
     {
      int w=b/2;
      int d=Dir(b);
      if(g_fill[b]==0 || (g_fill[b]>0 && g_fillPull[b]))
         g_fill[b]=-1;                       // an entry of the candle before is out of date
      if(g_legs[b]>0)
        {
         if((d*g_score<=-3 && b20==-d && g_firstTime[b]<bar) || (d*g_score<0 && turn[b%2]>g_firstTime[b]))
           { g_exit[b]=true; g_exitWhy[b]="the 4H trend has turned"; }
         else
            if(g_pullback==d && g_fill[b]<0 && g_entries[b]<InpEntries && g_lastTime[b]<bar && d*(c-g_avg[b])>0.0)
              {
               Next(b,true);
               taken+=(taken=="" ? string("") : string(", "))+BasketName(b)+" pullback";
              }
         continue;
        }
      int s=(go[w]!=0 ? go[w] : g_state[w]!=0 && g_state[w]==b20 ? b20 : 0);
      if(s!=d || g_lastOut[b]>=bar)
         continue;
      g_fillHigh[b]=(d*g_score==4 && g_day==d);
      g_fill[b]=0;
      g_fillLots[b]=FixLots(InpLots*(g_fillHigh[b] ? InpHighX : 1.0));
      g_fillUntil[b]=until;
      taken+=(taken=="" ? string("") : string(", "))+BasketName(b);
     }
   g_status=(taken=="" ? string("Waiting for a setup, next check at the next 4H candle") : "New setup: "+taken);
   return(true);
  }
//+------------------------------------------------------------------+
//| Where idea w points at candle i: 1, -1 or 0                      |
//+------------------------------------------------------------------+
int State(const int w,const MqlRates &r[],const double &ema[],const int &st[],const int i)
  {
   double c=r[i].close;
   int    mom=(c>r[i-100].close ? 1 : c<r[i-100].close ? -1 : 0);
   if(w==0)
     {
      double m=Momentum(r,i);
      return(m>0.5 ? 1 : m<-0.5 ? -1 : 0);
     }
   if(w==1)
      return(c>ema[i] && mom==1 ? 1 : c<ema[i] && mom==-1 ? -1 : 0);
   if(w==2)
      return(st[i]==mom ? mom : 0);
   return(mom);
  }
//+------------------------------------------------------------------+
//| 1 = the close of candle i is above the `count` candles before it |
//+------------------------------------------------------------------+
int Break(const MqlRates &r[],const int i,const int count)
  {
   double h=-NONE,l=NONE;
   for(int q=i-count; q<i; q++)
     {
      h=MathMax(h,r[q].high);
      l=MathMin(l,r[q].low);
     }
   return(r[i].close>h ? 1 : r[i].close<l ? -1 : 0);
  }
//+------------------------------------------------------------------+
double Average(const MqlRates &r[],const int i,const int count)
  {
   double sum=0.0;
   for(int q=i-count+1; q<=i; q++)
      sum+=r[q].close;
   return(sum/count);
  }
//+------------------------------------------------------------------+
//| Return of 250 candles divided by its normal size                 |
//+------------------------------------------------------------------+
double Momentum(const MqlRates &r[],const int i)
  {
   double sum=0.0,sq=0.0;
   for(int q=i-249; q<=i; q++)
     {
      if(r[q].close<=0.0 || r[q-1].close<=0.0)
         return(0.0);
      double x=MathLog(r[q].close/r[q-1].close);
      sum+=x;
      sq+=x*x;
     }
   double var=sq/250.0-(sum/250.0)*(sum/250.0);
   return(var>0.0 ? sum/MathSqrt(var*250.0) : 0.0);
  }
//+------------------------------------------------------------------+
//| Orders the next entry of an open trade                           |
//+------------------------------------------------------------------+
void Next(const int b,const bool pullback)
  {
   g_fill[b]=g_entries[b];
   g_fillPull[b]=pullback;
   g_fillHigh[b]=false;
   g_fillLots[b]=FixLots(InpNextLots>0.0 ? InpNextLots : g_firstLot[b]);
   g_fillUntil[b]=TimeCurrent()+ENTRY_SECONDS;
  }
//+------------------------------------------------------------------+
//| Breakeven and trailing SL. It is only moved in favour            |
//+------------------------------------------------------------------+
void Protect(const int b)
  {
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol,tk) || tk.ask<=0.0 || tk.bid<=0.0)
      return;
   int dir=Dir(b);
   if(g_best[b]<=0.0 || g_bestFor[b]!=g_deepTime[b])
     {
      // after a first entry, a DCA or a restart: candles that began after that entry
      g_best[b]=tk.bid;
      g_bestFor[b]=g_deepTime[b];
      g_bestRead[b]=false;
     }
   if(!g_bestRead[b])
     {
      MqlRates r[];
      ArraySetAsSeries(r,false);
      datetime now=TimeCurrent();
      int n=CopyRates(_Symbol,PERIOD_M15,g_deepTime[b]+1,now,r);
      for(int i=0; i<n; i++)
         if(r[i].time>g_deepTime[b])
            g_best[b]=(dir>0 ? MathMax(g_best[b],r[i].high) : MathMin(g_best[b],r[i].low));
      // right after a terminal start the candles can be missing: then it is read again
      g_bestRead[b]=(now-g_deepTime[b]<900 || (n>0 && r[n-1].time>now-900));
     }
   g_best[b]=(dir>0 ? MathMax(g_best[b],tk.bid) : MathMin(g_best[b],tk.bid));
   if(g_atr<=0.0 || TimeCurrent()<g_modWait[b])
      return;
   double price=(dir>0 ? tk.bid : tk.ask);          // the side that closes the trade
   double entry=NormPrice(g_avg[b]);
   double moved=dir*(g_best[b]-g_avg[b]);
   double want=0.0;
   string how="";
   if(InpBreakeven>0.0 && moved>=InpBreakeven-_Point/2.0)
     { want=entry; how="breakeven"; }
   if(g_locked[b] && (want<=0.0 || dir*(g_sl[b]-want)>0.0))
      want=g_sl[b];                          // also for the orders of a new pullback entry
   if(moved>=TrailStart()-_Point/2.0 || g_locked[b])
     {
      double level=NormPrice(g_best[b]-dir*TrailDistance()+(dir<0 ? tk.ask-tk.bid : 0.0));
      if((g_locked[b] || dir*(level-entry)>=-_Point/2.0) && (want<=0.0 || dir*(level-want)>_Point/2.0))
        { want=level; how="trailing"; }
     }
   if(want<=0.0)
      return;
   if(!g_locked[b] && dir*(price-want)<=0.0)
     {
      // the price is already back behind the SL that could not be set in time
      if(dir*(price-g_avg[b])>0.0)
        { g_exit[b]=true; g_exitWhy[b]=how; }
      return;
     }
   double gap=MathMax((double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL),(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL))*_Point;
   if(dir*(price-want)<=gap)
      return;
   bool changed=false;
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      int   slot=MySlot(t);
      if(slot<0 || slot/10!=b)
         continue;
      double old=PositionGetDouble(POSITION_SL);
      double need=(how=="trailing" && g_locked[b] && dir*(old-g_sl[b])>-_Point/2.0 ? MathMax(_Point/2.0,TRAIL_STEP*g_atr) : _Point/2.0);
      if(old>0.0 && dir*(want-old)<=need)
         continue;
      if(!trade.PositionModify(t,want,PositionGetDouble(POSITION_TP)) || trade.ResultRetcode()!=TRADE_RETCODE_DONE)
        {
         PrintFormat("SL change failed: %u %s",trade.ResultRetcode(),trade.ResultRetcodeDescription());
         g_modWait[b]=TimeCurrent()+5;
         continue;
        }
      changed=true;
     }
   if(changed)
      g_status=BasketName(b)+": SL "+DoubleToString(want,_Digits)+" ("+how+")";
  }
//+------------------------------------------------------------------+
//| The price is one step against the last entry: next DCA           |
//+------------------------------------------------------------------+
void StartDca(const int b)
  {
   if(g_fill[b]>=0 || g_noDca[b] || g_locked[b] || g_entries[b]>=InpEntries || g_atr<=0.0 || TimeCurrent()<g_wait[b])
      return;
   int    dir=Dir(b);
   double bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   double step=DcaDistance(g_entries[b]);
   if(bid<=0.0 || step<=0.0 || dir*(g_last[b]-bid)<step)
      return;
   if(Sent(b,g_entries[b],g_firstTime[b])>0)
     {
      g_noDca[b]=true;                       // this DCA was closed by hand, it is not opened again
      return;
     }
   Next(b,false);
  }
//+------------------------------------------------------------------+
//| Orders of this entry that were filled since `from`, also those   |
//| that are closed again                                            |
//+------------------------------------------------------------------+
int Sent(const int b,const int entry,const datetime from)
  {
   long magic=MAGIC+b*10+entry;
   int  open=0;
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(MySlot(t)==b*10+entry && (datetime)PositionGetInteger(POSITION_TIME)>=from)
         open++;
     }
   if(!HistorySelect(from,TimeCurrent()+86400))
      return(open);
   int  done=0;
   long seen[];
   for(int i=HistoryDealsTotal()-1; i>=0; i--)
     {
      ulong t=HistoryDealGetTicket(i);
      if(t==0 || HistoryDealGetString(t,DEAL_SYMBOL)!=_Symbol || HistoryDealGetInteger(t,DEAL_MAGIC)!=magic || HistoryDealGetInteger(t,DEAL_ENTRY)!=DEAL_ENTRY_IN)
         continue;
      long id=HistoryDealGetInteger(t,DEAL_POSITION_ID);
      bool known=false;
      for(int q=0; q<done && !known; q++)
         known=(seen[q]==id);
      if(known)
         continue;                           // one order can be filled in parts
      ArrayResize(seen,done+1);
      seen[done]=id;
      done++;
     }
   return(MathMax(open,done));
  }
//+------------------------------------------------------------------+
//| Sends the orders of an entry that are still missing              |
//+------------------------------------------------------------------+
void SendMissing(const int b)
  {
   datetime now=TimeCurrent();
   int      entry=g_fill[b];
   if(now<g_wait[b])
      return;
   if(now>g_fillUntil[b] || (entry>0 && (g_legs[b]==0 || (g_locked[b] && !g_fillPull[b]))))
     { g_fill[b]=-1; return; }
   int need=InpLegs-Sent(b,entry,entry==0 ? g_lastBar : g_firstTime[b]);
   if(need<=0)
     { g_fill[b]=-1; return; }
   if(!TradeAllowed() || !Connected())
      return;
   int  dir=Dir(b);
   long mode=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE);
   if(mode!=SYMBOL_TRADE_MODE_FULL && mode!=(dir>0 ? SYMBOL_TRADE_MODE_LONGONLY : SYMBOL_TRADE_MODE_SHORTONLY))
     { g_status="The broker does not allow this trade on this symbol"; g_wait[b]=now+60; return; }
   string name="TC4 "+IdeaName(b/2)+(entry==0 ? (g_fillHigh[b] ? string(" high") : string("")) : (g_fillPull[b] ? string(" pullback ") : string(" DCA "))+IntegerToString(entry+1));
   trade.SetTypeFillingBySymbol(_Symbol);
   trade.SetExpertMagicNumber(MAGIC+b*10+entry);
   trade.SetDeviationInPoints((ulong)MathMax(50.0,MathRound(0.25*g_atr/_Point)));    // the entry matters more than the price
   g_wait[b]=now+10;                         // time for the terminal to show the new positions
   if(entry>0 && !g_fillPull[b])
      g_best[b]=SymbolInfoDouble(_Symbol,SYMBOL_BID);   // a DCA starts the way to the trailing again
   int sent=0;
   for(int i=0; i<need; i++)
     {
      bool ok=(dir>0 ? trade.Buy(g_fillLots[b],_Symbol,0.0,0.0,0.0,name) : trade.Sell(g_fillLots[b],_Symbol,0.0,0.0,0.0,name));
      uint rc=trade.ResultRetcode();
      if(!ok || (rc!=TRADE_RETCODE_DONE && rc!=TRADE_RETCODE_DONE_PARTIAL && rc!=TRADE_RETCODE_PLACED))
        {
         g_status=StringFormat("%s: order failed, %u %s",BasketName(b),rc,trade.ResultRetcodeDescription());
         Print(g_status);
         g_wait[b]=now+(rc==TRADE_RETCODE_NO_MONEY ? 300 : 30);   // what is missing is counted and sent again then
         return;
        }
      sent++;
     }
   g_status=StringFormat("%s: %s, %d x %g lots",BasketName(b),entry==0 ? (g_fillHigh[b] ? string("high probability entry") : string("entry")) : (g_fillPull[b] ? string("pullback entry ") : string("DCA entry "))+IntegerToString(entry+1),sent,g_fillLots[b]);
   Print(g_status);
  }
//+------------------------------------------------------------------+
//| Closes the baskets that are marked, tried again after 5 seconds  |
//+------------------------------------------------------------------+
void CloseMarked()
  {
   if(TimeCurrent()-g_lastClose<5)
      return;
   trade.SetTypeFillingBySymbol(_Symbol);
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      int   slot=MySlot(t);
      if(slot<0 || !g_exit[slot/10])
         continue;
      int b=slot/10;
      g_lastClose=TimeCurrent();
      trade.SetDeviationInPoints((ulong)MathMax(50.0,MathRound(0.5*g_atr/_Point)));   // closing matters more than the price
      if(trade.PositionClose(t) && trade.ResultRetcode()==TRADE_RETCODE_DONE)
        {
         if(!Halted())
            g_status=BasketName(b)+" closed: "+g_exitWhy[b];
         Print(BasketName(b)+" closed: "+g_exitWhy[b]);
        }
      else
         PrintFormat("Close failed: %u %s",trade.ResultRetcode(),trade.ResultRetcodeDescription());
     }
  }
//+------------------------------------------------------------------+
//| Dashboard                                                        |
//+------------------------------------------------------------------+
int Px(const int size)
  {
   return((int)MathRound(size*MathMax(96.0,(double)TerminalInfoInteger(TERMINAL_SCREEN_DPI))/96.0));
  }
//+------------------------------------------------------------------+
void Text(const string name,const int x,const int y,const string text,const color clr,const int size,const bool right)
  {
   string id=g_prefix+"p_"+name;
   if(ObjectFind(0,id)<0)
     {
      ObjectCreate(0,id,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,id,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,id,OBJPROP_ANCHOR,right ? ANCHOR_RIGHT_UPPER : ANCHOR_LEFT_UPPER);
      ObjectSetString(0,id,OBJPROP_FONT,"Segoe UI");
      ObjectSetInteger(0,id,OBJPROP_FONTSIZE,size);
     }
   ObjectSetInteger(0,id,OBJPROP_XDISTANCE,Px(x));
   ObjectSetInteger(0,id,OBJPROP_YDISTANCE,Px(y));
   ObjectSetInteger(0,id,OBJPROP_COLOR,clr);
   ObjectSetString(0,id,OBJPROP_TEXT,text=="" ? string(" ") : text);   // an empty text would show the word "Label"
  }
//+------------------------------------------------------------------+
void Box(const string name,const int x,const int y,const int w,const int h,const color fill,const color border)
  {
   string id=g_prefix+"p_"+name;
   if(ObjectFind(0,id)<0)
     {
      ObjectCreate(0,id,OBJ_RECTANGLE_LABEL,0,0,0);
      ObjectSetInteger(0,id,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,id,OBJPROP_BORDER_TYPE,BORDER_FLAT);
     }
   ObjectSetInteger(0,id,OBJPROP_XDISTANCE,Px(x));
   ObjectSetInteger(0,id,OBJPROP_YDISTANCE,Px(y));
   ObjectSetInteger(0,id,OBJPROP_XSIZE,Px(w));
   ObjectSetInteger(0,id,OBJPROP_YSIZE,Px(h));
   ObjectSetInteger(0,id,OBJPROP_BGCOLOR,fill);
   ObjectSetInteger(0,id,OBJPROP_COLOR,border);
  }
//+------------------------------------------------------------------+
string Money(const double value)
  {
   if(MathAbs(value)<0.005)
      return("0.00");
   return((value>0.0 ? string("+") : string(""))+DoubleToString(value,2));
  }
//+------------------------------------------------------------------+
//| Large amounts without decimals, so the columns stay apart        |
//+------------------------------------------------------------------+
string Short(const double value)
  {
   string plus=(value>0.0 ? string("+") : string(""));
   double size=MathAbs(value);
   if(size>=1000000.0)
      return(plus+DoubleToString(value/1000000.0,2)+"M");
   return(plus+DoubleToString(value,size>=1000.0 ? 0 : 2));
  }
//+------------------------------------------------------------------+
color MoneyColor(const double value)
  {
   return(value>=0.005 ? C'0,214,143' : value<=-0.005 ? C'255,92,92' : C'150,160,178');
  }
//+------------------------------------------------------------------+
string Setting(const double value,const string zero)
  {
   return(value>0.0 ? StringFormat("$%g",value) : zero);
  }
//+------------------------------------------------------------------+
void DrawPanel()
  {
   if(!g_draw)
      return;
   g_lastDraw=TimeCurrent();
   const color BACK=C'16,20,31';
   const color CARD=C'25,31,46';
   const color LINE=C'44,54,78';
   const color GREY=C'150,160,178';
   const color GOOD=C'0,214,143';
   const color BAD=C'255,92,92';
   const color GOLD=C'255,200,87';
   int x=8;
   int y=(ChartGetInteger(0,CHART_SHOW_ONE_CLICK) ? 100 : 22);     // below the one-click trading buttons
   int mid=x+BOX_WIDTH/2;
   int end=x+BOX_WIDTH-14;
   if(ObjectFind(0,g_prefix+"p_back")<0 || ObjectFind(0,g_prefix+"p_head")<0)
      ObjectsDeleteAll(0,g_prefix+"p_");             // the boxes must be created before the texts
   Box("back",x,y,BOX_WIDTH,424,BACK,LINE);
   Box("head",x,y,BOX_WIDTH,34,C'33,43,70',LINE);

   bool   allowed=TradeAllowed();
   string state="RUNNING";
   color  clr=GOOD;
   if(g_block!="")
     { state="NOT TRADING"; clr=BAD; }
   else
      if(Halted())
        { state="STOPPED"; clr=BAD; }
      else
         if(!allowed)
           { state="ALGO TRADING IS OFF"; clr=BAD; }
         else
            if(!Connected())
              { state="NO CONNECTION"; clr=BAD; }
            else
               if(g_lastBar==0)
                 { state="LOADING"; clr=GOLD; }
   Text("title",x+14,y+7,"TREND CATCHER 4H   "+_Symbol,GOLD,11,false);
   Text("state",end,y+9,state,clr,9,true);

   // trend card
   bool   ready=(g_lastBar!=0);
   int    strong=MathAbs(g_score);
   int    side=(g_score>0 ? 1 : g_score<0 ? -1 : 0);
   bool   high=(ready && strong==4 && g_day==side);
   color  sideClr=(side>0 ? GOOD : side<0 ? BAD : GREY);
   Box("trend",x+8,y+42,BOX_WIDTH-16,62,CARD,LINE);
   Text("trend_n",x+18,y+47,"4H TREND",GREY,8,false);
   Text("trend_v",x+18,y+62,!ready ? string("...") : side==0 ? string("MIXED") : (strong>=3 ? string("STRONG ") : string("WEAK "))+(side>0 ? string("UP") : string("DOWN")),ready ? sideClr : GREY,15,false);
   for(int q=0; q<4; q++)
      Box("bar"+IntegerToString(q),mid+10+q*24,y+72,20,12,ready && q<strong ? sideClr : LINE,LINE);
   Text("power_n",mid+10,y+47,"STRENGTH",GREY,8,false);
   Text("high_n",end-4,y+47,"HIGH PROBABILITY",GREY,8,true);
   Text("high_v",end-4,y+66,!ready ? string("...") : high ? StringFormat("YES  lot x %g",InpHighX) : string("NO"),high ? GOLD : GREY,10,true);

   // the four ideas
   int top=y+112;
   Box("table",x+8,top,BOX_WIDTH-16,120,CARD,LINE);
   Text("h0",x+18,top+5,"SETUP",GREY,8,false);
   Text("h1",x+112,top+5,"POINTS",GREY,8,false);
   Text("h2",x+322,top+5,"BUY  lots, entries, profit",GREY,8,true);
   Text("h3",end-4,top+5,"SELL  lots, entries, profit",GREY,8,true);
   double buy=0.0,sell=0.0;
   int    open=0,locked=0;
   for(int w=0; w<IDEAS; w++)
     {
      string row=IntegerToString(w);
      int    ry=top+24+w*23;
      Text("n"+row,x+18,ry,IdeaName(w),clrWhite,10,false);
      Text("d"+row,x+112,ry,!ready || g_state[w]==0 ? string("-") : g_state[w]>0 ? string("UP") : string("DOWN"),!ready || g_state[w]==0 ? GREY : g_state[w]>0 ? GOOD : BAD,10,false);
      for(int s=0; s<2; s++)
        {
         int b=w*2+s;
         string cell="-";
         if(g_legs[b]>0)
           {
            cell=StringFormat("%g   %d/%d   ",NormalizeDouble(g_lots[b],8),g_entries[b],InpEntries)+Short(g_profit[b]);
            open+=g_legs[b];
            if(g_locked[b])
               locked++;
           }
         Text((s==0 ? string("b") : string("s"))+row,s==0 ? x+322 : end-4,ry,cell,g_legs[b]>0 ? MoneyColor(g_profit[b]) : GREY,9,true);
         if(s==0)
            buy+=g_lots[b];
         else
            sell+=g_lots[b];
        }
     }

   // money cards
   int    cy=top+128;
   int    cw=(BOX_WIDTH-32)/3;
   double now=Floating();
   string names[3];
   double values[3];
   names[0]="OPEN PROFIT";
   names[1]="CLOSED TODAY";
   names[2]="CLOSED TOTAL";
   values[0]=now;
   values[1]=g_today;
   values[2]=g_closed;
   for(int q=0; q<3; q++)
     {
      int cx=x+8+q*(cw+8);
      Box("card"+IntegerToString(q),cx,cy,cw,46,CARD,LINE);
      Text("cn"+IntegerToString(q),cx+10,cy+4,names[q],GREY,8,false);
      Text("cv"+IntegerToString(q),cx+10,cy+19,MathAbs(values[q])>=10000000.0 ? Short(values[q]) : Money(values[q]),MoneyColor(values[q]),12,false);
     }

   // drawdown bar
   int    dy=cy+54;
   double dd=Drawdown();
   double part=(InpMaxDDPct>0.0 ? MathMin(1.0,dd/InpMaxDDPct) : MathMin(1.0,dd/100.0));
   Box("dd",x+8,dy,BOX_WIDTH-16,40,CARD,LINE);
   Text("dd_n",x+18,dy+4,"DRAWDOWN",GREY,8,false);
   Text("dd_v",end-4,dy+3,InpMaxDDPct>0.0 ? StringFormat("%.1f%% of max %.1f%%",dd,InpMaxDDPct) : StringFormat("%.1f%% (limit off)",dd),part>=0.5 ? BAD : clrWhite,9,true);
   Box("dd_bar",x+18,dy+24,BOX_WIDTH-36,8,LINE,LINE);
   Box("dd_fill",x+18,dy+24,(int)MathMax(1.0,MathRound((BOX_WIDTH-36)*part)),8,part>=0.5 ? BAD : part>=0.25 ? GOLD : GOOD,LINE);

   int ty=dy+47;
   Text("t1",x+18,ty,StringFormat("BUY %g   SELL %g   Orders %d   SL in profit %d",NormalizeDouble(buy,8),NormalizeDouble(sell,8),open,locked),clrWhite,9,false);
   Text("t1r",end-4,ty,g_deals>0 ? StringFormat("Won %d of %d",g_wins,g_deals) : string(" "),GREY,9,true);
   Text("t2",x+18,ty+18,StringFormat("Entries %d  DCA ",InpEntries)+Setting(InpDcaStep,"auto")+(InpDcaPlus>0.0 ? StringFormat(" +%g",InpDcaPlus) : string(""))+"  BE "+Setting(InpBreakeven,"off")+"  Trail "+Setting(InpTrailStart,"auto"),GREY,9,false);

   // a long status goes on in the next line
   string rest=g_status;
   for(int i=0; i<2; i++)
     {
      int cut=StringLen(rest);
      if(cut>NOTE_CHARS-4)
        {
         cut=NOTE_CHARS-4;
         while(cut>1 && StringGetCharacter(rest,cut)!=' ')
            cut--;
        }
      Text("note"+IntegerToString(i),x+18,ty+39+i*17,StringSubstr(rest,0,cut),GOLD,9,false);
      rest=StringSubstr(rest,cut);
      StringTrimLeft(rest);
     }
   ChartRedraw(0);
  }
//+------------------------------------------------------------------+
