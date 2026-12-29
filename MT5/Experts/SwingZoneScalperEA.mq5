//+------------------------------------------------------------------+
//| SwingZoneScalperEA.mq5                                           |
//| M1 scalper with the rules of SwingZonePullbackEA:                |
//| D1 + H4 + H1 structure, no new trade in a sideways market.       |
//| Runs beside SwingZonePullbackEA on another chart of the same     |
//| symbol (own magic number, own panel, hedging account).           |
//|                                                                  |
//| RULES (closed M1 candles only, no repaint; SELL is the mirror):  |
//|  1. Trend: on D1, H4 and H1 the last two swing highs and lows.   |
//|     HH + HL = up, LH + LL = down, mixed = no trend.              |
//|     Rule 0: at least two are up and none is down = only BUY.     |
//|     Rule 1: all three are up = only BUY.                         |
//|     Rule 2: as rule 0, and while it is mixed the last direction  |
//|     stays.                                                       |
//|     SIDEWAYS FILTER (always on, no input), for a BUY:            |
//|     - market: on H1, EMA 20 > EMA 50 > EMA 200. Anything else    |
//|       is sideways or against the trade = no new trade.           |
//|     - confirmation: on M1, EMA 20 > EMA 50 and the candle closed |
//|       above EMA 50.                                              |
//|  2. Setups on M1, the first one found gives the entry:           |
//|     breakout (BOS), pullback into Fibonacci 0.382-0.79, an FVG,  |
//|     an order block or a breaker block, re-entry, ICT (sweep, MSS,|
//|     FVG), CRT (H1 / H4), VWAP retest, EMA 20-50 zone, RSI 2 dip. |
//|  3. FLOW: fewer than InpMinTrades trades were opened in the last |
//|     5 minutes and rules 1 are met = entry at this candle close.  |
//|     So while the market trends there are at least that many      |
//|     trades in 5 minutes. A limit (max trades, risk, daily loss,  |
//|     spread, margin) still stops them.                            |
//|     Flow has no edge of its own beyond the trend. The spread     |
//|     decides whether it earns or loses.                           |
//|  4. Exit : SL at the broker, or a close beyond the low of the    |
//|     previous 40 candles, or 4 hours of candles.                  |
//|     InpFixedSL > 0: SL at that price distance from the entry.    |
//|     0 = SL from the setup, at least 1.5 x average range away.    |
//|     Trail (InpTrailStep, price distance, e.g. 2):                |
//|     +2 = SL to entry, +4 = SL to +2, +6 = SL to +4 ...           |
//|     Checked on every tick; the SL never moves back.              |
//|     InpLegs >= 2 (hedging account): every second leg has a TP at |
//|     1 x SL distance. There the SL of the other legs goes to the  |
//|     entry, and they run on with the trail.                       |
//|  5. Several trades may be open, all in ONE direction. A trade =  |
//|     InpLegs orders of InpLots. The loss of all open trades of    |
//|     this EA at their SL is kept below InpMaxRiskPct of the       |
//|     balance (0 = off).                                           |
//|                                                                  |
//| NEVER: bigger lots after a loss, grid, hedge, or touching trades |
//| with another magic number.                                       |
//| Tests, including the weeks it lost: SwingZoneScalperEA_Guide.md  |
//|                                                                  |
//| v1.01: VWAP from the start of the server day (also after 10:00), |
//| a withdrawal is no longer seen as a daily loss, a repeated skip  |
//| reason is printed once, no SL change inside the freeze level.    |
//+------------------------------------------------------------------+
#property copyright "SwingZoneScalperEA"
#property version   "1.01"
#property description "M1 scalper: D1/H4/H1 structure, no trades in a sideways market (H1 EMA 20/50/200). Needs a low spread. Test on demo first."

#include <Trade/Trade.mqh>

enum ENUM_SZ_TREND
  {
   SZ_TWO=0,        // Two of D1/H4/H1 agree, none against
   SZ_THREE=1,      // D1, H4 and H1 all agree (few trades)
   SZ_HOLD=2        // Two agree, last direction stays while mixed (most trades)
  };

input group "=== General ==="
input long          InpMagic        = 281348;    // Magic number (not the one of another EA)
input int           InpMinTrades    = 3;         // Min trades in 5 minutes while the market trends (0-5, 0 = only setups)
input ENUM_SZ_TREND InpTrendRule    = SZ_HOLD;   // Trend rule (HH-HL / LH-LL)
input int           InpMaxTrades    = 30;        // Max trades open together (1-50, 0 = no new trades)

input group "=== Size and risk ==="
input double        InpLots         = 0.01;      // Lots per leg
input int           InpLegs         = 1;         // Legs per trade (1-20). 2+: every second leg closes at 1 x SL, rest to BE
input double        InpMaxRiskPct   = 2.0;       // Max loss of ALL open trades at SL, % of balance (0-100, 0 = off)
input double        InpDailyLossPct = 3.0;       // Daily loss %: no new trades that day (0 = off)
input double        InpFixedSL      = 5.0;       // Fixed SL: price $ behind the entry (0 = SL from the setup)
input double        InpTrailStep    = 2.0;       // Trail in price $: 2 = BE at +2, +2 at +4, +4 at +6 (0 = off)

// Fixed settings, the same values as in the tests
const int    PIVOT             = 3;       // candles on each side of a swing
const int    RANGE_BARS        = 14;
const double BREAK_LEG         = 3.0;     // x average range
const double PULL_LEG          = 2.0;     // x average range
const double MIN_CLOSE_POS     = 0.60;
const double FIB_SL            = 0.786;
const double FIB_NEAR          = 0.382;
const double FIB_FAR           = 0.79;
const double MIN_PULLBACK      = 0.236;
const int    PULL_BARS         = 48;
const int    ICT_BARS          = 36;
const int    ADX_BARS          = 14;
const double ADX_MIN           = 25.0;
const int    ZONE_GAP          = 5;       // candles without a new EMA zone entry
const double VWAP_NEAR         = 0.10;    // x average range
const int    RSI_BARS          = 2;
const double RSI_LOW           = 10.0;
const int    EXTRA_SL_BARS     = 10;      // SL of VWAP, EMA zone, RSI 2 and flow: lowest low of these candles
const int    BLOCK_SEARCH      = 5;       // candles searched for a block candle
const double SL_BUFFER         = 0.15;    // x average range
const double MIN_SL            = 1.50;    // x average range, the SL of a setup is never closer
const double MAX_SPREAD_PCT_SL = 15.0;    // max spread as % of the SL distance
const int    FLOW_BARS         = 5;       // minutes in which InpMinTrades are wanted
const double MIN_STEP_SPREADS  = 2.0;     // a trail step below this many spreads = no trade
const int    EXIT_BARS         = 40;
const int    MAX_HOLD          = 240;     // candles
const int    WINDOW            = 600;     // candles replayed at every new candle
const int    TREND_WINDOW      = 600;     // candles read on D1, H4 and H1
const int    EMA_FAST          = 20;
const int    EMA_MID           = 50;
const int    EMA_SLOW          = 200;
const int    EMA_WINDOW        = 1500;    // H1 candles read, so that EMA 200 has settled
const int    EMA_MIN_BARS      = 400;     // fewer H1 candles than this = no trade

enum ENUM_SZ_SETUP { SETUP_BREAKOUT=1, SETUP_PULLBACK=2, SETUP_ICT=3, SETUP_CRT_H1=4, SETUP_CRT_H4=5, SETUP_REENTRY=6, SETUP_VWAP=7, SETUP_EMAZONE=8, SETUP_RSI2=9, SETUP_FLOW=10 };
const ENUM_TIMEFRAMES TF       = PERIOD_M1;

struct Signal
  {
   bool     active;
   int      dir;        // 1 = BUY, -1 = SELL
   int      setup;
   double   legStart;
   double   legEnd;
   double   sl;
   datetime barTime;    // open time of the entry candle
   datetime legTime;    // time of the leg start
   int      sent;       // legs opened so far
   string   zones;
  };

// structure of one timeframe: value and the time from which it is known
struct Structure
  {
   int      dir[];
   datetime from[];
  };

CTrade          trade;
Signal          g_sig;
Structure       g_d1;
Structure       g_h4;
Structure       g_h1;
datetime g_lastBar=0;
datetime g_lastTry=0;
datetime g_lastClose=0;
string   g_exitWhy="";      // not empty = all open legs must be closed
bool     g_dataOk=true;
bool     g_draw=false;
string   g_status="Waiting for a setup";
string   g_wait="";           // why the current entry is still waiting
string   g_trend="";
string   g_market="";       // TREND UP, TREND DOWN or SIDEWAYS
string   g_prefix="SZS_";
string   g_gvDayEq="";
string   g_gvDay="";
string   g_gvFlow="";
string   g_gvEntry="";
string   g_gvCount="";
string   g_gvMask="";         // minutes with an entry: bit 0 = the minute of the last entry, bit 1 = one before it ...
string   g_lastPrinted="";    // last skip reason printed, the same one is not printed again
ulong    g_failTk[];          // positions whose SL change failed, tried again 5 seconds later
datetime g_failAt[];
int      g_dir=0;             // direction of the candles in g_o ... g_c (1 = BUY view, -1 = SELL view)

// candles in "BUY view", oldest first: for a SELL all prices are negative
double   g_o[];
double   g_h[];
double   g_l[];
double   g_c[];
double   g_a[];             // average true range
double   g_v[];             // tick volume
datetime g_t[];

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpLegs<1 || InpLegs>20)
     { Print("Invalid input: legs must be 1 to 20"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpMaxTrades<0 || InpMaxTrades>50)
     { Print("Invalid input: max trades must be 0 to 50"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpMinTrades<0 || InpMinTrades>FLOW_BARS)
     { Print("Invalid input: min trades in 5 minutes must be 0 to 5"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpMaxRiskPct<0.0 || InpMaxRiskPct>100.0 || InpDailyLossPct<0.0 || InpTrailStep<0.0 || InpFixedSL<0.0)
     { Print("Invalid input: max risk must be 0 (off) to 100%, daily loss, fixed SL and trail step not negative"); return(INIT_PARAMETERS_INCORRECT); }
   double vmin=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   if(InpLots<=0.0 || InpLots<vmin-0.00000001 || (vmax>0.0 && InpLots>vmax))
     { PrintFormat("Invalid input: lots per leg must be %.3f to %.2f on this symbol",vmin,vmax); return(INIT_PARAMETERS_INCORRECT); }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFillingBySymbol(_Symbol);

   string id="SZS_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+_Symbol+"_"+IntegerToString(InpMagic);
   g_gvDayEq=id+"_dayeq";
   g_gvDay=id+"_day";
   g_gvFlow=id+"_flow";
   g_gvEntry=id+"_entry";
   g_gvCount=id+"_count";
   g_gvMask=id+"_mask";

   g_sig.active=false;
   g_lastBar=0;
   g_lastTry=0;
   g_lastClose=0;
   g_exitWhy="";
   // no drawing in a non-visual test, it only slows it down
   g_draw=(!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE));
   return(INIT_SUCCEEDED);
  }
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0,g_prefix);
  }
//+------------------------------------------------------------------+
void OnTick()
  {
   datetime bar=iTime(_Symbol,TF,0);
   if(bar!=0 && bar!=g_lastBar)
     {
      UpdateEquityMarks();
      CheckExit();
      if(DetectSignal(bar))
         g_lastBar=bar;
      DrawPanel();
     }
   if(g_lastBar!=0 && g_exitWhy=="")
      TrailStops();
   if(g_exitWhy!="")
     {
      if(CountLegs()>0)
         CloseLegs(g_exitWhy);
      if(CountLegs()==0)
         g_exitWhy="";
     }
   if(g_sig.active && g_exitWhy=="")
      TryEnter();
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
//| Day-start equity, checked once per bar, kept on restart          |
//+------------------------------------------------------------------+
void UpdateEquityMarks()
  {
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq<=0.0)
      return;
   double flow=NewCashFlow();
   if(flow!=0.0)
     {
      if(GlobalVariableCheck(g_gvDayEq))
         GlobalVariableSet(g_gvDayEq,GlobalVariableGet(g_gvDayEq)+flow);
     }
   double day=(double)((long)TimeCurrent()/86400);
   if(!GlobalVariableCheck(g_gvDay) || GlobalVariableGet(g_gvDay)!=day)
     {
      GlobalVariableSet(g_gvDay,day);
      GlobalVariableSet(g_gvDayEq,eq);
      GlobalVariableSet(g_gvCount,0.0);
     }
  }
//+------------------------------------------------------------------+
bool TradingAllowed(string &why)
  {
   UpdateEquityMarks();                     // a deposit or withdrawal of this minute is counted first
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   double dayEq=GlobalVariableGet(g_gvDayEq);
   if(InpDailyLossPct>0.0 && dayEq>0.0 && (dayEq-eq)/dayEq*100.0>=InpDailyLossPct)
     { why="Daily loss limit reached"; return(false); }
   long mode=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_MODE);
   if(mode!=SYMBOL_TRADE_MODE_FULL && !(mode==SYMBOL_TRADE_MODE_LONGONLY && g_sig.dir>0) && !(mode==SYMBOL_TRADE_MODE_SHORTONLY && g_sig.dir<0))
     { why="the broker does not allow this trade on this symbol"; return(false); }
   return(true);
  }
//+------------------------------------------------------------------+
//| Open legs of this EA on this symbol                              |
//+------------------------------------------------------------------+
int CountLegs()
  {
   int n=0;
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(t>0 && PositionGetString(POSITION_SYMBOL)==_Symbol && PositionGetInteger(POSITION_MAGIC)==InpMagic)
         n++;
     }
   return(n);
  }
//+------------------------------------------------------------------+
//| Two or more legs on a hedging account: half of them get a TP     |
//+------------------------------------------------------------------+
bool HalfBooking()
  {
   return(InpLegs>1 && AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
  }
//+------------------------------------------------------------------+
//| SL distance at the entry of the selected position, 0 = unknown.  |
//| Read from the opening order, because the SL itself moves later   |
//+------------------------------------------------------------------+
double EntryRisk(const bool buy,const double open)
  {
   ulong id=(ulong)PositionGetInteger(POSITION_IDENTIFIER);
   if(id==0 || !HistoryOrderSelect(id))
      return(0.0);
   double sl=HistoryOrderGetDouble(id,ORDER_SL);
   if(sl<=0.0)
      return(0.0);
   return(buy ? open-sl : sl-open);
  }
//+------------------------------------------------------------------+
//| Step trail: +1 step = SL to entry, +2 steps = SL to +1 step      |
//| Half booking: at 1 x SL distance the SL goes to the entry        |
//+------------------------------------------------------------------+
void TrailStops()
  {
   bool half=HalfBooking();
   if(InpTrailStep<=0.0 && !half)
      return;
   MqlTick tk;
   if(!SymbolInfoTick(_Symbol,tk) || tk.ask<=0.0 || tk.bid<=0.0)
      return;
   double freeze=(double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL)*_Point;
   double gap=MathMax((double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point,freeze);
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(t==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol || PositionGetInteger(POSITION_MAGIC)!=InpMagic)
         continue;
      bool   buy=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY);
      double open=PositionGetDouble(POSITION_PRICE_OPEN);
      double old=PositionGetDouble(POSITION_SL);
      double moved=(buy ? tk.bid-open : open-tk.ask);
      double sl=0.0;
      string how="";
      if(InpTrailStep>0.0)
        {
         double steps=MathFloor(moved/InpTrailStep+0.0000001);
         if(steps>=1.0)
           {
            double lock=(steps-1.0)*InpTrailStep;
            sl=NormPrice(buy ? open+lock : open-lock);
            how=(lock>0.0 ? string("+")+DoubleToString(lock,_Digits) : string("breakeven"));
           }
        }
      // the SL is still on the loss side: breakeven at 1 x the SL distance of the entry
      if(half && PositionGetDouble(POSITION_TP)<=0.0 && old>0.0 && (buy ? old<open-_Point/2.0 : old>open+_Point/2.0) && moved>=MathAbs(open-old)-_Point/2.0
         && (sl<=0.0 || (buy ? sl<open : sl>open)))
        {
         double risk=EntryRisk(buy,open);
         if(risk>0.0 && moved>=risk-_Point/2.0)
           {
            sl=NormPrice(open);
            how="breakeven, 1 x SL reached";
           }
        }
      if(sl<=0.0)
         continue;
      if(old>0.0 && (buy ? sl<=old+_Point/2.0 : sl>=old-_Point/2.0))
         continue;                              // the SL is already there or better
      if((buy ? tk.bid-sl : sl-tk.ask)<=gap)
         continue;                              // too close for the broker, tried again on the next tick
      // inside the freeze level of the old SL or of the TP the broker refuses every change
      double tp=PositionGetDouble(POSITION_TP);
      double px=(buy ? tk.bid : tk.ask);
      if(freeze>0.0 && ((old>0.0 && MathAbs(px-old)<=freeze) || (tp>0.0 && MathAbs(tp-px)<=freeze)))
         continue;
      if(TrailFailedRecently(t))
         continue;                              // this leg failed less than 5 seconds ago
      if(!trade.PositionModify(t,sl,tp) || trade.ResultRetcode()!=TRADE_RETCODE_DONE)
        {
         PrintFormat("SL change failed: %u %s",trade.ResultRetcode(),trade.ResultRetcodeDescription());
         TrailFailed(t);                        // next try for this leg after 5 seconds, the other legs go on now
         continue;
        }
      PrintFormat("Trail: #%s SL to %s (%s)",IntegerToString((long)t),DoubleToString(sl,_Digits),how);
     }
  }
//+------------------------------------------------------------------+
//| SL change of one leg failed: wait 5 seconds for that leg only    |
//+------------------------------------------------------------------+
bool TrailFailedRecently(const ulong t)
  {
   datetime now=TimeCurrent();
   for(int i=ArraySize(g_failTk)-1; i>=0; i--)
     {
      if(now-g_failAt[i]>=5)
        {
         // old entry: remove it (last element moves here)
         int last=ArraySize(g_failTk)-1;
         g_failTk[i]=g_failTk[last];
         g_failAt[i]=g_failAt[last];
         ArrayResize(g_failTk,last);
         ArrayResize(g_failAt,last);
         continue;
        }
      if(g_failTk[i]==t)
         return(true);
     }
   return(false);
  }
//+------------------------------------------------------------------+
void TrailFailed(const ulong t)
  {
   int n=ArraySize(g_failTk);
   if(n>=200)
      return;
   ArrayResize(g_failTk,n+1);
   ArrayResize(g_failAt,n+1);
   g_failTk[n]=t;
   g_failAt[n]=TimeCurrent();
  }
//+------------------------------------------------------------------+
//| Reads this EA's legs on this symbol. A trade = all legs opened   |
//| in the same candle. dir = 0 when nothing is open.                |
//+------------------------------------------------------------------+
void ReadOpen(int &legs,int &trades,int &dir,double &riskMoney,int &legsInBar,const datetime bar)
  {
   long seen[];
   int  period=PeriodSeconds(TF);
   legs=0;
   trades=0;
   dir=0;
   riskMoney=0.0;
   legsInBar=0;
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(t==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol || PositionGetInteger(POSITION_MAGIC)!=InpMagic)
         continue;
      bool   buy=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY);
      double open=PositionGetDouble(POSITION_PRICE_OPEN);
      double sl=PositionGetDouble(POSITION_SL);
      long   key=(long)PositionGetInteger(POSITION_TIME)/period;
      legs++;
      dir=(buy ? 1 : -1);
      if(sl>0.0 && (buy ? sl<open : sl>open))
         riskMoney+=LossAtSL(buy,PositionGetDouble(POSITION_VOLUME),open,sl);
      if(key==(long)bar/period)
         legsInBar++;
      bool known=false;
      for(int q=0; q<trades && !known; q++)
         known=(seen[q]==key);
      if(!known)
        {
         ArrayResize(seen,trades+1);
         seen[trades]=key;
         trades++;
        }
     }
  }
//+------------------------------------------------------------------+
void CloseLegs(const string why)
  {
   if(TimeCurrent()-g_lastClose<5)
      return;
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(t==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol || PositionGetInteger(POSITION_MAGIC)!=InpMagic)
         continue;
      g_lastClose=TimeCurrent();
      if(trade.PositionClose(t) && trade.ResultRetcode()==TRADE_RETCODE_DONE)
         Print("Leg closed: "+why);
      else
         PrintFormat("Close failed: %u %s",trade.ResultRetcode(),trade.ResultRetcodeDescription());   // retried after 5 seconds
     }
  }
//+------------------------------------------------------------------+
//| Channel exit and time exit. Every closed candle since the entry  |
//| is checked, so an exit missed while the EA was off is still done |
//+------------------------------------------------------------------+
void CheckExit()
  {
   g_dataOk=true;
   datetime opened=0;
   int      dir=0;
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(t==0 || PositionGetString(POSITION_SYMBOL)!=_Symbol || PositionGetInteger(POSITION_MAGIC)!=InpMagic)
         continue;
      datetime when=(datetime)PositionGetInteger(POSITION_TIME);
      if(iBarShift(_Symbol,TF,when,false)>MAX_HOLD)
        {
         if(trade.PositionClose(t) && trade.ResultRetcode()==TRADE_RETCODE_DONE)
           { Print("Leg closed: max holding time"); continue; }
        }
      if(opened==0 || when<opened)
         opened=when;
      dir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY ? 1 : -1);
     }
   if(dir==0)
     { g_exitWhy=""; return; }
   int held=iBarShift(_Symbol,TF,opened,false);    // 0 = the entry candle is still open
   if(held<0)
     { g_dataOk=false; return; }
   if(held==0)
      return;
   MqlRates r[];
   ArraySetAsSeries(r,true);
   int need=held+EXIT_BARS;
   if(CopyRates(_Symbol,TF,1,need,r)!=need)
     { g_dataOk=false; return; }                   // retried on the next tick
   for(int i=0; i<held; i++)
     {
      double ext=(dir>0 ? r[i+1].low : r[i+1].high);
      for(int q=i+2; q<=i+EXIT_BARS; q++)
         ext=(dir>0 ? MathMin(ext,r[q].low) : MathMax(ext,r[q].high));
      if((dir>0 && r[i].close<ext) || (dir<0 && r[i].close>ext))
        { g_exitWhy="channel exit"; return; }
     }
  }
//+------------------------------------------------------------------+
//| HH + HL = 1, LH + LL = -1, mixed = 0, for every closed candle    |
//+------------------------------------------------------------------+
bool LoadStructure(const ENUM_TIMEFRAMES tf,Structure &st)
  {
   MqlRates r[];
   ArraySetAsSeries(r,false);
   int n=CopyRates(_Symbol,tf,0,TREND_WINDOW,r);
   if(n<30)
      return(false);
   ArrayResize(st.dir,n);
   ArrayResize(st.from,n);
   double h1=0.0,h2=0.0,l1=0.0,l2=0.0;
   int    nh=0,nl=0;
   for(int i=0; i<n; i++)
     {
      int j=i-PIVOT;
      if(j>=PIVOT)
        {
         bool top=true,low=true;
         for(int q=j-PIVOT; q<=i; q++)
           {
            if(r[q].high>r[j].high)
               top=false;
            if(r[q].low<r[j].low)
               low=false;
           }
         if(top)
           { h2=h1; h1=r[j].high; nh++; }
         if(low)
           { l2=l1; l1=r[j].low; nl++; }
        }
      st.dir[i]=0;
      if(nh>1 && nl>1)
        {
         if(h1>h2 && l1>l2)
            st.dir[i]=1;
         if(h1<h2 && l1<l2)
            st.dir[i]=-1;
        }
      st.from[i]=r[i].time+PeriodSeconds(tf);   // the candle counts only after it has closed
     }
   return(true);
  }
//+------------------------------------------------------------------+
int StructureAt(const Structure &st,const datetime at)
  {
   for(int i=ArraySize(st.dir)-1; i>=0; i--)
      if(st.from[i]<=at)
         return(st.dir[i]);
   return(0);
  }
//+------------------------------------------------------------------+
int TrendAt(const datetime at)
  {
   int need=(InpTrendRule==SZ_THREE ? 3 : 2);
   int sum=StructureAt(g_d1,at)+StructureAt(g_h4,at)+StructureAt(g_h1,at);
   if(InpTrendRule==SZ_HOLD && MathAbs(sum)<need)
      // mixed: go back in H1 steps to the last clear trend
      for(int i=ArraySize(g_h1.from)-1; i>=0 && MathAbs(sum)<need; i--)
         if(g_h1.from[i]<=at)
            sum=StructureAt(g_d1,g_h1.from[i])+StructureAt(g_h4,g_h1.from[i])+StructureAt(g_h1,g_h1.from[i]);
   return(sum>=need ? 1 : sum<=-need ? -1 : 0);
  }
//+------------------------------------------------------------------+
double NextEMA(const double prev,const double price,const int period)
  {
   return(prev+(price-prev)*2.0/(period+1.0));
  }
//+------------------------------------------------------------------+
//| H1 closed candles: EMA 20 > 50 > 200 = 1, 20 < 50 < 200 = -1,    |
//| anything else is sideways = 0. False when H1 history is short.   |
//+------------------------------------------------------------------+
bool MarketState(const datetime at,int &state)
  {
   state=0;
   MqlRates r[];
   ArraySetAsSeries(r,false);
   int n=CopyRates(_Symbol,PERIOD_H1,0,EMA_WINDOW,r);
   while(n>0 && r[n-1].time+PeriodSeconds(PERIOD_H1)>at)
      n--;                                      // this candle is still open
   if(n<EMA_MIN_BARS)
      return(false);
   double fast=r[0].close,mid=r[0].close,slow=r[0].close;
   for(int i=1; i<n; i++)
     {
      fast=NextEMA(fast,r[i].close,EMA_FAST);
      mid=NextEMA(mid,r[i].close,EMA_MID);
      slow=NextEMA(slow,r[i].close,EMA_SLOW);
     }
   if(fast>mid && mid>slow)
      state=1;
   if(fast<mid && mid<slow)
      state=-1;
   return(true);
  }
//+------------------------------------------------------------------+
//| M1, in BUY view: EMA 20 > EMA 50, close > EMA 50                 |
//+------------------------------------------------------------------+
bool EmaConfirms()
  {
   int    n=ArraySize(g_c);
   double fast=g_c[0],mid=g_c[0];
   for(int i=1; i<n; i++)
     {
      fast=NextEMA(fast,g_c[i],EMA_FAST);
      mid=NextEMA(mid,g_c[i],EMA_MID);
     }
   return(fast>mid && g_c[n-1]>mid);
  }
//+------------------------------------------------------------------+
string TrendText(const int dir)
  {
   return(dir>0 ? "UP" : dir<0 ? "DOWN" : "-");
  }
//+------------------------------------------------------------------+
//| Engulfing or hammer candle, in BUY view                          |
//+------------------------------------------------------------------+
bool ConfirmCandle(const int i)
  {
   double rg=g_h[i]-g_l[i];
   if(rg<=0.0)
      return(false);
   if(g_c[i]>g_o[i] && g_c[i-1]<g_o[i-1] && g_c[i]>=g_o[i-1])
      return(true);
   return(MathMin(g_o[i],g_c[i])-g_l[i]>=0.5*rg && g_c[i]-g_l[i]>=0.6*rg);
  }
//+------------------------------------------------------------------+
//| Last bullish (up) or bearish candle from `from` backwards        |
//+------------------------------------------------------------------+
int LastCandle(const int from,const bool up,const int count)
  {
   for(int q=from; q>(int)MathMax(from-count,0); q--)
      if(up ? g_c[q]>g_o[q] : g_c[q]<g_o[q])
         return(q);
   return(-1);
  }
//+------------------------------------------------------------------+
//| Zones that the pullback low `tl` touched and the close held.     |
//| k = broken pivot, m = leg start, b = breakout candle             |
//+------------------------------------------------------------------+
int CountZones(const int k,const int m,const int b,const double lo,const double hi,const double tl,const double close,string &names)
  {
   int    n=0;
   double leg=hi-lo;
   names="";
   if(tl>=hi-FIB_FAR*leg && tl<=hi-FIB_NEAR*leg)
     { n++; names+="Fib "; }
   for(int q=(int)MathMax(m+1,2); q<=b+1; q++)
      if(g_l[q]>g_h[q-2] && tl<=g_l[q] && close>=g_h[q-2])
        { n++; names+="FVG "; break; }
   int  j1=LastCandle(m,false,BLOCK_SEARCH);
   int  j2=LastCandle(b-1,false,(int)MathMax(1,b-m));
   if((j1>=0 && tl<=g_h[j1] && close>=g_l[j1]) || (j2>=0 && tl<=g_h[j2] && close>=g_l[j2]))
     { n++; names+="OB "; }
   int j3=LastCandle(k,true,BLOCK_SEARCH);
   if(j3>=0 && tl<=g_h[k] && close>=g_l[j3])
     { n++; names+="Breaker "; }
   return(n);
  }
//+------------------------------------------------------------------+
bool LoadCandles(const int dir)
  {
   MqlRates r[];
   ArraySetAsSeries(r,false);
   int n=CopyRates(_Symbol,TF,1,WINDOW,r);
   if(n<100)
      return(false);
   ArrayResize(g_a,n);
   ArrayResize(g_o,n);
   ArrayResize(g_h,n);
   ArrayResize(g_l,n);
   ArrayResize(g_c,n);
   ArrayResize(g_t,n);
   ArrayResize(g_v,n);
   g_dir=dir;
   for(int i=0; i<n; i++)
     {
      g_o[i]=dir*r[i].open;
      g_h[i]=(dir>0 ? r[i].high : -r[i].low);
      g_l[i]=(dir>0 ? r[i].low : -r[i].high);
      g_c[i]=dir*r[i].close;
      g_t[i]=r[i].time;
      g_v[i]=MathMax((double)r[i].tick_volume,1.0);
      g_a[i]=0.0;
      if(i>=RANGE_BARS)
        {
         for(int q=i-RANGE_BARS+1; q<=i; q++)
            g_a[i]+=MathMax(r[q].high,r[q-1].close)-MathMin(r[q].low,r[q-1].close);
         g_a[i]/=RANGE_BARS;
        }
     }
   return(true);
  }
//+------------------------------------------------------------------+
//| CRT on the previous candle of `seconds` length (H1 or H4).       |
//| True when the LAST closed candle gives the entry.                |
//+------------------------------------------------------------------+
bool FindCRT(const int seconds,double &sweep,double &target,datetime &when)
  {
   int    n=ArraySize(g_c);
   bool   have=false,ready=false,swept=false,done=false;
   double cl=0.0,ch=0.0,pl=0.0,ph=0.0;
   for(int i=1; i<n; i++)
     {
      if((long)g_t[i]/seconds!=(long)g_t[i-1]/seconds)
        {
         ready=have;
         pl=cl;
         ph=ch;
         cl=g_l[i];
         ch=g_h[i];
         have=true;
         swept=false;
         done=false;
        }
      else
         if(have)
           {
            cl=MathMin(cl,g_l[i]);
            ch=MathMax(ch,g_h[i]);
           }
      if(!ready || done)
         continue;
      if(g_l[i]<pl)
        {
         if(!swept)
            when=g_t[i];
         sweep=(swept ? MathMin(sweep,g_l[i]) : g_l[i]);
         swept=true;
        }
      if(swept && g_c[i]>pl && g_c[i]<(pl+ph)/2.0 && g_c[i]>g_o[i])
        {
         done=true;               // one entry per candle range
         target=ph;
         if(i==n-1)
            return(true);
        }
     }
   return(false);
  }
//+------------------------------------------------------------------+
//| Runs once per new candle. Replays the last candles through the   |
//| rules, so a restart gives exactly the same signals.              |
//| Returns false if data is not ready yet.                          |
//+------------------------------------------------------------------+
bool DetectSignal(const datetime bar)
  {
   g_sig.active=false;
   if(!LoadStructure(PERIOD_D1,g_d1) || !LoadStructure(PERIOD_H4,g_h4) || !LoadStructure(PERIOD_H1,g_h1))
     { g_status="Loading history"; return(false); }
   datetime at=iTime(_Symbol,TF,1)+PeriodSeconds(TF);
   g_trend="D1 "+TrendText(StructureAt(g_d1,at))+", H4 "+TrendText(StructureAt(g_h4,at))+", H1 "+TrendText(StructureAt(g_h1,at));
   int  market=0;
   bool known=MarketState(at,market);
   g_market=(!known ? string("H1 history is short") : market>0 ? string("TREND UP") : market<0 ? string("TREND DOWN") : string("SIDEWAYS"));
   int dir=TrendAt(at);
   if(!known)
     { g_status="Not enough H1 history for EMA 200, no trade"; return(true); }
   if(market==0)
     { g_status="Sideways market, no trade"; return(true); }
   if(dir==0)
     { g_status="No clear trend, no trade"; return(true); }
   if(dir!=market)
     { g_status="H1 EMAs are against the trend, no trade"; return(true); }
   if(!LoadCandles(dir))
     { g_status="Loading history"; return(false); }
   g_status=(dir>0 ? string("Only BUY, waiting for a setup") : string("Only SELL, waiting for a setup"));

   int    n=ArraySize(g_c);
   int    k=-1,used=-1;                 // latest swing high, last broken swing high
   int    kl=-1,usedLow=-1;             // latest swing low, last swept swing low
   bool   live=false;                   // a pullback is being tracked
   double lo=0.0,hi=0.0,tl=0.0;
   int    m0=0,b0=0,k0=0;
   int    entries=0;                    // pullback entries of this leg so far
   bool   swept=false;                  // ICT: a sweep waits for the MSS
   double swLow=0.0,swHigh=0.0;
   int    swBar=0;
   bool   gap=false;                    // ICT: an FVG waits for the dip
   double gapLow=0.0,gapHigh=0.0,gapSL=0.0;
   int    gapBar=0;
   for(int i=2*PIVOT; i<n; i++)
     {
      bool lastBar=(i==n-1);
      int  j=i-PIVOT;
      bool top=true,low=true;
      for(int q=j-PIVOT; q<=i; q++)
        {
         if(g_h[q]>g_h[j])
            top=false;
         if(g_l[q]<g_l[j])
            low=false;
        }
      if(top)
         k=j;
      if(low)
         kl=j;
      if(i<30)
         continue;
      double c=g_c[i];
      double a=g_a[i];

      //--- pullback into a zone
      string zones="";
      bool   pull=false;
      double pullLo=0.0,pullHi=0.0,pullLeg=0.0;
      int    pullM=0;
      bool   again=false;
      if(live)
        {
         if(g_h[i]>hi)
           { hi=g_h[i]; tl=DBL_MAX; }
         tl=MathMin(tl,g_l[i]);
         if(c<lo || i-b0>PULL_BARS)
            live=false;
         else
            if(i>b0+1 && hi-tl>=MIN_PULLBACK*(hi-lo) && ConfirmCandle(i) && CountZones(k0,m0,b0,lo,hi,tl,c,zones)>=1
               && (lastBar || TrendAt(g_t[i]+PeriodSeconds(TF))==dir))
              {
               pull=true;
               again=(entries>0);
               // first entry: SL below the leg. Re-entry: below this dip
               pullLo=(again ? MathMax(lo,tl) : lo);
               pullLeg=lo;
               entries++;
               pullHi=hi;
               pullM=m0;
               tl=DBL_MAX;               // the next entry needs a new dip
              }
        }

      //--- breakout of a swing
      bool   brk=false;
      double brkLo=0.0;
      int    m=0;
      if(k>=0 && k!=used && c>g_h[k])
        {
         used=k;
         m=k;
         for(int q=k+1; q<=i; q++)
            if(g_l[q]<g_l[m])
               m=q;
         double high=g_h[m];
         for(int q=m; q<=i; q++)
            high=MathMax(high,g_h[q]);
         brkLo=g_l[m];
         double rg=g_h[i]-g_l[i];
         brk=(g_h[i]-brkLo>=BREAK_LEG*a && rg>0.0 && (c-g_l[i])/rg>=MIN_CLOSE_POS);
         if(high-brkLo>=PULL_LEG*a)
           {
            live=true;
            entries=0;
            lo=brkLo;
            hi=high;
            tl=DBL_MAX;
            m0=m;
            b0=i;
            k0=k;
           }
        }

      //--- ICT: sweep, market structure shift, FVG
      bool   ict=false;
      double ictLow=0.0;
      bool   shifted=false;
      if(kl>=0 && kl!=usedLow && g_l[i]<g_l[kl])
        {
         usedLow=kl;
         swept=true;
         swLow=g_l[i];
         swBar=i;
         swHigh=(k>=0 ? g_h[k] : DBL_MAX);
        }
      if(swept)
        {
         if(g_l[i]<swLow)
           { swLow=g_l[i]; swBar=i; }
         if(i-swBar>ICT_BARS)
            swept=false;
         else
            if(c>swHigh)
              {
               gap=false;
               for(int q=i; q>swBar && !gap; q--)
                  if(g_l[q]>g_h[q-2])
                    {
                     gap=true;
                     gapLow=g_h[q-2];
                     gapHigh=g_l[q];
                     gapSL=swLow;
                     gapBar=i;
                    }
               swept=false;
               shifted=true;
              }
        }
      if(!shifted && gap)
        {
         if(c<gapLow || i-gapBar>ICT_BARS)
            gap=false;
         else
            if(g_l[i]<=gapHigh && c>g_o[i])
              {
               ict=true;
               ictLow=gapSL;
               gap=false;
              }
        }

      if(!lastBar || a<=0.0)
         continue;
      if(brk)
         SetSignal(bar,dir,SETUP_BREAKOUT,brkLo,g_h[i],g_h[i]-FIB_SL*(g_h[i]-brkLo),a,c,g_t[m],"");
      if(!g_sig.active && pull)
         SetSignal(bar,dir,again ? SETUP_REENTRY : SETUP_PULLBACK,pullLeg,pullHi,pullLo,a,c,g_t[pullM],zones);
      if(!g_sig.active && ict)
         SetSignal(bar,dir,SETUP_ICT,ictLow,c,ictLow,a,c,g_t[gapBar],"");
      double   sweep=0.0,target=0.0;
      datetime when=g_t[i];
      if(!g_sig.active && FindCRT(3600,sweep,target,when))
         SetSignal(bar,dir,SETUP_CRT_H1,sweep,target,sweep,a,c,when,"");
      if(!g_sig.active && FindCRT(14400,sweep,target,when))
         SetSignal(bar,dir,SETUP_CRT_H4,sweep,target,sweep,a,c,when,"");
     }
   if(g_sig.active && !EmaConfirms())
      Reject(SetupName(g_sig.setup)+" without EMA confirmation");
   if(!g_sig.active && EmaConfirms())
     {
      int setup=ExtraSetup();
      if(setup==0 && TradesInFlow(bar)<InpMinTrades)
         setup=SETUP_FLOW;
      if(setup>0)
        {
         int low=n-1;
         for(int q=n-EXTRA_SL_BARS; q<n; q++)
            if(g_l[q]<g_l[low])
               low=q;
         SetSignal(bar,dir,setup,g_l[low],g_c[n-1],g_l[low],g_a[n-1],g_c[n-1],g_t[low],"");
        }
     }
   return(true);
  }
//+------------------------------------------------------------------+
//| Minutes with an entry among the 4 before candle `bar`. With this |
//| candle that makes 5 minutes. Kept in global variables, so a      |
//| restart does not forget them.                                    |
//+------------------------------------------------------------------+
int TradesInFlow(const datetime bar)
  {
   if(!GlobalVariableCheck(g_gvEntry) || !GlobalVariableCheck(g_gvMask))
      return(0);
   long ago=((long)bar-(long)GlobalVariableGet(g_gvEntry))/PeriodSeconds(TF);
   if(ago<0 || ago>=FLOW_BARS)
      return(0);
   int mask=((int)GlobalVariableGet(g_gvMask))<<(int)ago;
   int count=0;
   for(int i=1; i<FLOW_BARS; i++)
      if((mask&(1<<i))!=0)
         count++;
   return(count);
  }
//+------------------------------------------------------------------+
//| Remembers that a trade was opened in the minute `bar`            |
//+------------------------------------------------------------------+
void RememberEntry(const datetime bar)
  {
   int mask=1;
   if(GlobalVariableCheck(g_gvEntry) && GlobalVariableCheck(g_gvMask))
     {
      long ago=((long)bar-(long)GlobalVariableGet(g_gvEntry))/PeriodSeconds(TF);
      if(ago>=0 && ago<FLOW_BARS)
         mask|=(((int)GlobalVariableGet(g_gvMask))<<(int)ago)&((1<<FLOW_BARS)-1);
     }
   GlobalVariableSet(g_gvMask,(double)mask);
   GlobalVariableSet(g_gvEntry,(double)(long)bar);
  }
//+------------------------------------------------------------------+
//| VWAP retest, EMA 20-50 zone or RSI 2 dip on the LAST             |
//| closed candle, in BUY view. 0 = none.                            |
//+------------------------------------------------------------------+
int ExtraSetup()
  {
   int    n=ArraySize(g_c);
   double fast=g_c[0],mid=g_c[0];
   double tr=0.0,up=0.0,down=0.0,dx=0.0,adx=0.0;    // averages for the ADX
   double gain=0.0,loss=0.0,rsi=50.0,rsiBefore=50.0;
   double pv=0.0,vol=0.0;
   DayStartVWAP(pv,vol);                  // candles of today before the window
   bool   below=false,reclaimed=false;
   int    lastZone=-1000;
   bool   vwapHit=false,zoneHit=false;
   for(int i=1; i<n; i++)
     {
      double c=g_c[i];
      fast=NextEMA(fast,c,EMA_FAST);
      mid=NextEMA(mid,c,EMA_MID);

      //--- ADX, smoothed as by Wilder
      double rise=g_h[i]-g_h[i-1],fall=g_l[i-1]-g_l[i];
      tr+=(MathMax(g_h[i],g_c[i-1])-MathMin(g_l[i],g_c[i-1])-tr)/ADX_BARS;
      up+=((rise>fall && rise>0.0 ? rise : 0.0)-up)/ADX_BARS;
      down+=((fall>rise && fall>0.0 ? fall : 0.0)-down)/ADX_BARS;
      dx=(up+down>0.0 ? 100.0*MathAbs(up-down)/(up+down) : 0.0);
      adx+=(dx-adx)/ADX_BARS;

      //--- RSI
      gain+=(MathMax(c-g_c[i-1],0.0)-gain)/RSI_BARS;
      loss+=(MathMax(g_c[i-1]-c,0.0)-loss)/RSI_BARS;
      rsiBefore=rsi;
      rsi=(gain+loss>0.0 ? 100.0*gain/(gain+loss) : 50.0);

      //--- VWAP from the start of the server day
      if((long)g_t[i]/86400!=(long)g_t[i-1]/86400)
        { pv=0.0; vol=0.0; below=false; reclaimed=false; }
      pv+=(g_h[i]+g_l[i]+c)/3.0*g_v[i];
      vol+=g_v[i];
      double vwap=pv/vol;
      vwapHit=false;
      if(c<vwap)
        { below=true; reclaimed=false; }
      else
         if(below)
           { below=false; reclaimed=true; }
         else
            if(reclaimed && g_l[i]<=vwap+VWAP_NEAR*g_a[i] && c>g_o[i])
              { vwapHit=true; reclaimed=false; }

      //--- EMA 20-50 zone
      zoneHit=(adx>ADX_MIN && g_l[i]<=fast && c>mid && i-lastZone>ZONE_GAP && ConfirmCandle(i));
      if(zoneHit)
         lastZone=i;
     }
   if(vwapHit)
      return(SETUP_VWAP);
   if(zoneHit)
      return(SETUP_EMAZONE);
   return(rsi<RSI_LOW && rsiBefore>=RSI_LOW ? SETUP_RSI2 : 0);
  }
//+------------------------------------------------------------------+
//| Price x volume and volume of today's candles before the first    |
//| candle of the window, in BUY view. The window has 600 candles    |
//| (10 hours), so after 10:00 server time the day starts before it. |
//+------------------------------------------------------------------+
void DayStartVWAP(double &pv,double &vol)
  {
   pv=0.0;
   vol=0.0;
   int n=ArraySize(g_t);
   if(n<2)
      return;
   datetime first=g_t[0];
   datetime day=(datetime)(((long)first/86400)*86400);
   // the loop of ExtraSetup starts at candle 1 and starts again at a new day:
   // when candle 1 is already on a new day nothing before it counts
   if((long)g_t[1]/86400!=(long)first/86400)
      return;
   if(first>day)
     {
      MqlRates r[];
      int got=CopyRates(_Symbol,TF,day,first-1,r);
      for(int i=0; i<got; i++)
        {
         if(r[i].time<day || r[i].time>=first)
            continue;
         double v=MathMax((double)r[i].tick_volume,1.0);
         pv+=g_dir*(r[i].high+r[i].low+r[i].close)/3.0*v;
         vol+=v;
        }
     }
   // candle 0 of the window is not in that loop either: add it here
   pv+=(g_h[0]+g_l[0]+g_c[0])/3.0*g_v[0];
   vol+=g_v[0];
  }
//+------------------------------------------------------------------+
string SetupName(const int setup)
  {
   switch(setup)
     {
      case SETUP_BREAKOUT: return("Breakout");
      case SETUP_PULLBACK: return("Pullback");
      case SETUP_REENTRY:  return("Re-entry");
      case SETUP_ICT:      return("ICT sweep+MSS+FVG");
      case SETUP_CRT_H1:   return("CRT H1");
      case SETUP_CRT_H4:   return("CRT H4");
      case SETUP_VWAP:     return("VWAP retest");
      case SETUP_EMAZONE:  return("EMA zone");
      case SETUP_RSI2:     return("RSI 2 dip");
      case SETUP_FLOW:     return("Flow");
     }
   return("");
  }
//+------------------------------------------------------------------+
//| Prices come in BUY view. `level` is the SL without the buffer.   |
//+------------------------------------------------------------------+
void SetSignal(const datetime bar,const int dir,const int setup,const double legStart,const double legEnd,const double level,const double range,const double close,const datetime legTime,const string zones)
  {
   // not closer than MIN_SL, normal noise would hit it
   double sl=MathMin(level-SL_BUFFER*range,close-MIN_SL*range);
   g_wait="";
   g_sig.active=true;
   g_sig.dir=dir;
   g_sig.setup=setup;
   g_sig.legStart=dir*legStart;          // back to real prices
   g_sig.legEnd=dir*legEnd;
   g_sig.sl=dir*sl;
   g_sig.barTime=bar;
   g_sig.legTime=legTime;
   g_sig.sent=0;
   g_sig.zones=zones;
   g_status=(dir>0 ? string("BUY ") : string("SELL "))+SetupName(setup)+" found "+zones;
  }
//+------------------------------------------------------------------+
//| On a netting account an order would merge with other positions   |
//+------------------------------------------------------------------+
bool NettingConflict()
  {
   if(AccountInfoInteger(ACCOUNT_MARGIN_MODE)==ACCOUNT_MARGIN_MODE_RETAIL_HEDGING)
      return(false);
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(t>0 && PositionGetString(POSITION_SYMBOL)==_Symbol)
         return(true);
     }
   return(false);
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
//| Loss of `lots` at the SL in account money.                       |
//| OrderCalcProfit handles every contract type and quote currency.  |
//+------------------------------------------------------------------+
double LossAtSL(const bool buy,const double lots,const double price,const double sl)
  {
   double pl=0.0;
   if(OrderCalcProfit(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL,_Symbol,lots,price,sl,pl) && pl<0.0)
      return(-pl);
   double tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   double tickVal=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tickVal<=0.0)
      tickVal=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
   return(tickSize>0.0 ? MathAbs(price-sl)/tickSize*tickVal*lots : 0.0);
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
void Reject(const string why)
  {
   g_sig.active=false;
   g_status="Setup skipped: "+why;
   string key=WithoutNumbers(g_status);
   if(key!=g_lastPrinted)                  // the same reason every minute is printed once (numbers may change)
      Print(g_status);
   g_lastPrinted=key;
   DrawPanel();
  }
//+------------------------------------------------------------------+
//| Text without digits, dots and minus signs                        |
//+------------------------------------------------------------------+
string WithoutNumbers(const string text)
  {
   string out="";
   int    n=StringLen(text);
   for(int i=0; i<n; i++)
     {
      ushort ch=StringGetCharacter(text,i);
      if((ch>='0' && ch<='9') || ch=='.' || ch=='-')
         continue;
      out+=ShortToString(ch);
     }
   return(out);
  }
//+------------------------------------------------------------------+
void TryEnter()
  {
   int    legsOpen=0,tradesOpen=0,dirOpen=0,legsInBar=0;
   double riskOpen=0.0;
   ReadOpen(legsOpen,tradesOpen,dirOpen,riskOpen,legsInBar,g_sig.barTime);
   if(TimeCurrent()-g_sig.barTime>PeriodSeconds(TF)/2)
     {
      if(g_sig.sent==0)
         Reject(g_wait=="" ? string("entry window over") : g_wait);
      g_sig.active=false;
      return;
     }
   if(TimeCurrent()-g_lastTry<5)
      return;
   if(g_sig.sent==0)
     {
      // this signal was already traded before a restart or an input change
      if(GlobalVariableCheck(g_gvEntry) && GlobalVariableGet(g_gvEntry)==(double)(long)g_sig.barTime)
        { Reject("already traded"); return; }
      if(dirOpen!=0 && dirOpen!=g_sig.dir)
        { Reject("trades in the other direction are still open"); return; }
      if(tradesOpen>=InpMaxTrades)
        { Reject(InpMaxTrades==0 ? string("new trades are off (max trades = 0)") : string("max open trades reached")); return; }
      if(NettingConflict())
        { Reject("netting account already has a position here"); return; }
     }
   else
      if(legsInBar<g_sig.sent)
        { g_sig.active=false; return; }     // earlier legs are already closed, do not add
   string why="";
   if(!TradingAllowed(why))
     { Reject(why); return; }

   MqlTick tk;
   if(!SymbolInfoTick(_Symbol,tk) || tk.ask<=0.0 || tk.bid<=0.0)
      return;
   bool   buy=(g_sig.dir>0);
   double spread=tk.ask-tk.bid;
   double price=(buy ? tk.ask : tk.bid);
   // a SELL is closed at the ask, so its SL gets the spread on top
   double sl=NormPrice(buy ? g_sig.sl : g_sig.sl+spread);
   if(InpFixedSL>0.0)
     {
      sl=NormPrice(buy ? price-InpFixedSL : price+InpFixedSL);
      if(sl<=0.0)
        { Reject("fixed SL is larger than the price"); return; }
      g_sig.sl=sl;                             // for the line on the chart
     }
   double risk=(buy ? price-sl : sl-price);
   double minStop=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   if(risk<=minStop+spread)
     { Reject(InpFixedSL>0.0 ? string("fixed SL is too small for this broker") : string("price is already too close to the SL")); return; }
   if(InpTrailStep>0.0 && InpTrailStep<MIN_STEP_SPREADS*spread)
     { g_wait=StringFormat("trail step %s is too small for the spread %s",DoubleToString(InpTrailStep,_Digits),DoubleToString(spread,_Digits)); return; }
   if(spread>risk*MAX_SPREAD_PCT_SL/100.0)
     { g_wait=StringFormat("spread %s is above %.0f%% of the SL distance",DoubleToString(spread,_Digits),MAX_SPREAD_PCT_SL); return; }     // retried inside the entry window

   double lots=LegLots();
   double loss=LossAtSL(buy,lots,price,sl);
   double bal=MathMin(AccountInfoDouble(ACCOUNT_BALANCE),AccountInfoDouble(ACCOUNT_EQUITY));
   if(lots<=0.0 || loss<=0.0 || bal<=0.0)
     { Reject("could not calculate the risk"); return; }
   // legs of this trade that are already open are counted in riskOpen
   double room=bal*InpMaxRiskPct/100.0-riskOpen;
   int    legs=InpLegs;                     // InpMaxRiskPct = 0: no risk cap
   if(InpMaxRiskPct>0.0)
      legs=g_sig.sent+(int)MathMin((double)(InpLegs-g_sig.sent),MathFloor(MathMax(room,0.0)/loss+0.0000001));
   if(legs<1)
     { Reject(StringFormat("one leg risks %.2f%%, open trades %.2f%%, limit is %.2f%%",loss/bal*100.0,riskOpen/bal*100.0,InpMaxRiskPct)); return; }
   if(legs<=g_sig.sent)
     { g_sig.active=false; return; }
   if(legs<InpLegs && g_sig.sent==0)
      PrintFormat("Legs cut from %d to %d by the max risk limit",InpLegs,legs);

   // a netting account keeps one position per symbol, so all legs go in one order
   bool   netting=(AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING);
   if(netting)
     {
      if(g_sig.sent>0)
        { g_sig.active=false; return; }
      double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
      lots=NormalizeDouble(MathMin(lots*legs,vmax),8);
      legs=1;
     }
   double margin=0.0;
   if(!OrderCalcMargin(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL,_Symbol,lots*MathMax(1,legs-g_sig.sent),price,margin) || margin>AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     { Reject("not enough free margin"); return; }

   g_lastTry=TimeCurrent();
   trade.SetDeviationInPoints((ulong)MathMax(10.0,MathRound(0.05*risk/_Point)));   // slippage up to 5% of the SL distance
   string note="SZ1 "+SetupName(g_sig.setup);
   int    before=g_sig.sent;
   bool   half=HalfBooking();
   double target=NormPrice(buy ? price+risk : price-risk);
   while(g_sig.sent<legs)
     {
      double tp=(half && g_sig.sent%2==1 && target>0.0 ? target : 0.0);     // legs 2, 4, 6 ...
      bool   ok=(buy ? trade.Buy(lots,_Symbol,0.0,sl,tp,note) : trade.Sell(lots,_Symbol,0.0,sl,tp,note));
      uint rc=trade.ResultRetcode();
      if(!ok || (rc!=TRADE_RETCODE_DONE && rc!=TRADE_RETCODE_DONE_PARTIAL && rc!=TRADE_RETCODE_PLACED))
        {
         PrintFormat("Order failed: %u %s",rc,trade.ResultRetcodeDescription());   // the rest is retried after 5 seconds
         g_wait=StringFormat("order failed: %u %s",rc,trade.ResultRetcodeDescription());
         break;
        }
      g_sig.sent++;
      if(g_sig.sent==1)
         RememberEntry(g_sig.barTime);
     }
   if(g_sig.sent==0)
      return;
   g_lastPrinted="";                        // after a trade the next skip reason is printed again
   if(before==0)
     {
      GlobalVariableSet(g_gvCount,GlobalVariableGet(g_gvCount)+1.0);
      DrawSetup();
     }
   g_status=(buy ? string("BUY ") : string("SELL "))+SetupName(g_sig.setup)+" open";
   if(g_sig.sent>=legs)
     {
      g_sig.active=false;
      PrintFormat("%s: %d leg(s) x %s lots, SL %s, loss at SL about %.2f, %s",g_status,g_sig.sent,DoubleToString(lots,2),DoubleToString(sl,_Digits),loss*legs*(netting ? lots/LegLots() : 1.0),g_sig.zones);
     }
   DrawPanel();
  }
//+------------------------------------------------------------------+
void DrawLevel(const string name,const double price,const string text,const color clr,const ENUM_LINE_STYLE style)
  {
   string   id=g_prefix+name;
   datetime t2=g_sig.barTime+30*PeriodSeconds(TF);
   ObjectDelete(0,id);
   ObjectDelete(0,id+"_t");
   ObjectCreate(0,id,OBJ_TREND,0,g_sig.legTime,price,t2,price);
   ObjectSetInteger(0,id,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,id,OBJPROP_STYLE,style);
   ObjectSetInteger(0,id,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,id,OBJPROP_BACK,true);
   ObjectCreate(0,id+"_t",OBJ_TEXT,0,t2,price);
   ObjectSetString(0,id+"_t",OBJPROP_TEXT,text+"  "+DoubleToString(price,_Digits));
   ObjectSetInteger(0,id+"_t",OBJPROP_COLOR,clr);
   ObjectSetInteger(0,id+"_t",OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,id+"_t",OBJPROP_SELECTABLE,false);
  }
//+------------------------------------------------------------------+
//| SL of the newest trade, and Fibonacci of its leg                 |
//+------------------------------------------------------------------+
void DrawSetup()
  {
   if(!g_draw)
      return;
   DrawLevel("SL",g_sig.sl,"SL "+SetupName(g_sig.setup),clrTomato,STYLE_SOLID);
   string old[]= {"L0","L382","L50","L618","L79","L1"};
   for(int i=0; i<ArraySize(old); i++)
     {
      ObjectDelete(0,g_prefix+old[i]);
      ObjectDelete(0,g_prefix+old[i]+"_t");
     }
   if(g_sig.setup!=SETUP_BREAKOUT && g_sig.setup!=SETUP_PULLBACK && g_sig.setup!=SETUP_REENTRY)
      return;
   double leg=g_sig.legEnd-g_sig.legStart;      // negative for SELL
   DrawLevel("L0",g_sig.legEnd,"Fib 0.0 (swing)",clrGray,STYLE_SOLID);
   DrawLevel("L382",g_sig.legEnd-FIB_NEAR*leg,"Fib 0.382",clrGoldenrod,STYLE_DOT);
   DrawLevel("L50",g_sig.legEnd-0.5*leg,"Fib 0.5",clrGoldenrod,STYLE_DOT);
   DrawLevel("L618",g_sig.legEnd-0.618*leg,"Fib 0.618",clrGoldenrod,STYLE_DOT);
   DrawLevel("L79",g_sig.legEnd-FIB_FAR*leg,"Fib 0.79",clrGoldenrod,STYLE_DOT);
   DrawLevel("L1",g_sig.legStart,"Fib 1.0 (leg start)",clrGray,STYLE_SOLID);
  }
//+------------------------------------------------------------------+
void PanelLine(const int line,const string text)
  {
   string id=g_prefix+"panel"+IntegerToString(line);
   if(ObjectFind(0,id)<0)
     {
      ObjectCreate(0,id,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,id,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,id,OBJPROP_XDISTANCE,10);
      ObjectSetInteger(0,id,OBJPROP_YDISTANCE,25+18*line);
      ObjectSetInteger(0,id,OBJPROP_FONTSIZE,10);
      ObjectSetInteger(0,id,OBJPROP_COLOR,clrGoldenrod);
      ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
     }
   ObjectSetString(0,id,OBJPROP_TEXT,text);
  }
//+------------------------------------------------------------------+
//| Minutes with an entry in the current and the 4 previous candles  |
//+------------------------------------------------------------------+
int FlowNow()
  {
   datetime bar=iTime(_Symbol,TF,0);
   bool     now=(GlobalVariableCheck(g_gvEntry) && GlobalVariableGet(g_gvEntry)==(double)(long)bar);
   return(TradesInFlow(bar)+(now ? 1 : 0));
  }
//+------------------------------------------------------------------+
void DrawPanel()
  {
   if(!g_draw)
      return;
   int    legs=0,trades=0,dir=0,inBar=0;
   double risk=0.0;
   ReadOpen(legs,trades,dir,risk,inBar,0);
   PanelLine(0,"SwingZone M1 scalper | Market: "+g_market+" | "+g_trend);
   PanelLine(1,StringFormat("Open trades %d of %d, risk at SL %.2f | Today %d trades",trades,InpMaxTrades,risk,(int)GlobalVariableGet(g_gvCount)));
   PanelLine(2,g_status);
   PanelLine(3,StringFormat("Trades in the last 5 minutes: %d, wanted in a trend: %d",FlowNow(),InpMinTrades));
   PanelLine(4,"SL trail: "+(InpTrailStep<=0.0 ? string("off") : string("steps of ")+DoubleToString(InpTrailStep,2)));
  }
//+------------------------------------------------------------------+
