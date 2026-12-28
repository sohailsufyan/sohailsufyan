//+------------------------------------------------------------------+
//| SwingZonePullbackEA.mq5                                          |
//| H1 + H4 trend, entries on M15 / M30 / H1. Any symbol.            |
//|                                                                  |
//| RULES (closed candles only, no repaint; SELL is the mirror):     |
//|  1. Bias : H4 and H1 must agree. UP = last close above EMA50 and |
//|            EMA50 higher than 3 candles ago.                      |
//|  2. Swing: pivot with 3 candles on each side. The first close    |
//|            beyond it is a break of structure (BOS).              |
//|  3. BREAKOUT entry: leg >= 3 ATR, close in the top 40% of the    |
//|     candle, and the leg contains a fair value gap (FVG).         |
//|     SL = Fib 0.786 of the leg - 0.15 ATR.                        |
//|  4. PULLBACK entry: after a BOS leg >= 2 ATR, price comes back   |
//|     within 48 candles and touches at least 3 of these 4 zones:   |
//|       Fibonacci 0.382-0.79, FVG, order block, breaker block      |
//|     and then prints an engulfing or hammer candle.               |
//|     SL = start of the leg - 0.15 ATR.                            |
//|  5. Exit : SL at the broker, or a close beyond the low of the    |
//|     previous 40 candles (20 on H1), or 10 days of candles.       |
//|     There is no fixed TP, so winners can run.                    |
//|  6. One signal at a time = InpLegs orders of InpLots each, same  |
//|     entry, SL and exit. Legs are cut when the total loss at the  |
//|     SL would be above InpMaxRiskPct of the balance.              |
//|                                                                  |
//| NEVER: DCA, grid, martingale, hedge, or touching other trades.   |
//| Tests, including the years it lost: SwingZonePullbackEA_Guide.md |
//+------------------------------------------------------------------+
#property copyright "SwingZonePullbackEA"
#property version   "1.00"
#property description "H1/H4 bias, M15/M30 entries: breakout + pullback into Fib, FVG, order block, breaker. Test on demo first."

#include <Trade/Trade.mqh>

enum ENUM_SZ_MODE
  {
   SZ_NORMAL=0,     // Normal trading
   SZ_CLOSE_STOP=1, // Close this EA's trades and stop
   SZ_RESET_DD=2    // Trade, and restart the drawdown count
  };
enum ENUM_SZ_SIDE
  {
   SZ_BOTH=0,       // BUY and SELL
   SZ_BUY=1,        // Only BUY
   SZ_SELL=2        // Only SELL
  };
enum ENUM_SZ_TF
  {
   SZ_M15=15,       // M15
   SZ_M30=30,       // M30
   SZ_H1=60         // H1
  };
enum ENUM_SZ_SETUP
  {
   SZ_ALL=0,        // Breakout and pullback
   SZ_BREAKOUT=1,   // Only breakout
   SZ_PULLBACK=2    // Only pullback
  };

input group "=== General ==="
input long          InpMagic        = 281328;    // Magic number
input ENUM_SZ_MODE  InpMode         = SZ_NORMAL; // EA mode
input ENUM_SZ_TF    InpEntryTF      = SZ_M15;    // Entry timeframe (bias is always H1 + H4)
input ENUM_SZ_SETUP InpSetup        = SZ_ALL;    // Setups
input ENUM_SZ_SIDE  InpSide         = SZ_BOTH;   // Trade direction

input group "=== Size and risk ==="
input double        InpLots         = 0.01;      // Lots per leg
input int           InpLegs         = 2;         // Legs per trade (1-20)
input double        InpMaxRiskPct   = 1.0;       // Max loss of all legs at SL, % of balance
input double        InpDailyLossPct = 3.0;       // Daily loss %: no new trades that day (0 = off)
input double        InpMaxDDPct     = 20.0;      // Drawdown % from peak: stop new trades (0 = off)

// Fixed settings, the same values as in the tests
const int    BIAS_EMA          = 50;
const int    PIVOT             = 3;       // candles on each side of a swing
const double BREAK_LEG_ATR     = 3.0;
const double PULL_LEG_ATR      = 2.0;
const double MIN_CLOSE_POS     = 0.60;
const double FIB_SL            = 0.786;
const double FIB_NEAR          = 0.382;
const double FIB_FAR           = 0.79;
const double MIN_PULLBACK      = 0.236;
const int    PULL_BARS         = 48;
const int    MIN_ZONES         = 3;
const int    BLOCK_SEARCH      = 5;       // candles searched for a block candle
const double SL_BUFFER_ATR     = 0.15;
const double MIN_SL_ATR        = 0.30;
const double MAX_SPREAD_PCT_SL = 10.0;    // max spread as % of the SL distance
const int    WINDOW            = 600;     // candles replayed at every new candle

struct Signal
  {
   bool     active;
   int      dir;        // 1 = BUY, -1 = SELL
   int      setup;      // 1 = breakout, 2 = pullback
   double   legStart;
   double   legEnd;
   double   sl;
   datetime barTime;    // open time of the entry candle
   datetime legTime;    // time of the leg start
   int      sent;       // legs opened so far
   string   zones;
  };

CTrade          trade;
Signal          g_sig;
ENUM_TIMEFRAMES TF=PERIOD_M15;
int      g_exitBars=40;
int      g_maxHold=960;
int      g_hATR=INVALID_HANDLE;
int      g_hH1=INVALID_HANDLE;
int      g_hH4=INVALID_HANDLE;
datetime g_lastBar=0;
datetime g_lastTry=0;
datetime g_lastClose=0;
datetime g_lastPanel=0;
string   g_exitWhy="";      // not empty = the open legs must be closed
bool     g_dataOk=true;
bool     g_draw=false;
string   g_status="Waiting for a setup";
string   g_prefix="SZP_";
string   g_gvPeak="";
string   g_gvDayEq="";
string   g_gvDay="";
string   g_gvFlow="";
string   g_gvEntry="";

// candles in "BUY view", oldest first: for a SELL all prices are negative
double   g_o[];
double   g_h[];
double   g_l[];
double   g_c[];
double   g_a[];
datetime g_t[];

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpLegs<1 || InpLegs>20)
     { Print("Invalid input: legs must be 1 to 20"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpMaxRiskPct<=0.0 || InpMaxRiskPct>10.0 || InpDailyLossPct<0.0 || InpMaxDDPct<0.0)
     { Print("Invalid input: max risk must be above 0 and at most 10%"); return(INIT_PARAMETERS_INCORRECT); }
   double vmin=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double vmax=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX);
   if(InpLots<=0.0 || InpLots<vmin-0.00000001 || (vmax>0.0 && InpLots>vmax))
     { PrintFormat("Invalid input: lots per leg must be %.3f to %.2f on this symbol",vmin,vmax); return(INIT_PARAMETERS_INCORRECT); }

   TF=(InpEntryTF==SZ_M15 ? PERIOD_M15 : InpEntryTF==SZ_M30 ? PERIOD_M30 : PERIOD_H1);
   g_exitBars=(InpEntryTF==SZ_H1 ? 20 : 40);
   g_maxHold=240*60/(int)InpEntryTF;

   g_hATR=iATR(_Symbol,TF,14);
   g_hH1=iMA(_Symbol,PERIOD_H1,BIAS_EMA,0,MODE_EMA,PRICE_CLOSE);
   g_hH4=iMA(_Symbol,PERIOD_H4,BIAS_EMA,0,MODE_EMA,PRICE_CLOSE);
   if(g_hATR==INVALID_HANDLE || g_hH1==INVALID_HANDLE || g_hH4==INVALID_HANDLE)
     { Print("Could not create the indicators"); return(INIT_FAILED); }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFillingBySymbol(_Symbol);

   string id="SZP_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+_Symbol+"_"+IntegerToString(InpMagic);
   g_gvPeak=id+"_peak";
   g_gvDayEq=id+"_dayeq";
   g_gvDay=id+"_day";
   g_gvFlow=id+"_flow";
   g_gvEntry=id+"_entry";
   if(InpMode==SZ_RESET_DD)
      GlobalVariableDel(g_gvPeak);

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
   if(g_hATR!=INVALID_HANDLE)
      IndicatorRelease(g_hATR);
   if(g_hH1!=INVALID_HANDLE)
      IndicatorRelease(g_hH1);
   if(g_hH4!=INVALID_HANDLE)
      IndicatorRelease(g_hH4);
   ObjectsDeleteAll(0,g_prefix);
  }
//+------------------------------------------------------------------+
void OnTick()
  {
   if(InpMode==SZ_CLOSE_STOP)
     {
      CloseLegs("EA mode");
      g_status="Close and stop mode, no trading";
      if(TimeCurrent()!=g_lastPanel)
        {
         g_lastPanel=TimeCurrent();
         DrawPanel();
        }
      return;
     }

   datetime bar=iTime(_Symbol,TF,0);
   if(bar!=0 && bar!=g_lastBar)
     {
      UpdateEquityMarks();
      CheckExit();
      if(DetectSignal(bar))
         g_lastBar=bar;
      DrawPanel();
     }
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
//| not mistaken for profit or drawdown                              |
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
//| Day-start equity and equity peak, once per bar, kept on restart  |
//+------------------------------------------------------------------+
void UpdateEquityMarks()
  {
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   if(eq<=0.0)
      return;
   double flow=NewCashFlow();
   if(flow!=0.0)
     {
      if(GlobalVariableCheck(g_gvPeak))
         GlobalVariableSet(g_gvPeak,GlobalVariableGet(g_gvPeak)+flow);
      if(GlobalVariableCheck(g_gvDayEq))
         GlobalVariableSet(g_gvDayEq,GlobalVariableGet(g_gvDayEq)+flow);
     }
   double day=(double)((long)TimeCurrent()/86400);
   if(!GlobalVariableCheck(g_gvDay) || GlobalVariableGet(g_gvDay)!=day)
     {
      GlobalVariableSet(g_gvDay,day);
      GlobalVariableSet(g_gvDayEq,eq);
     }
   if(!GlobalVariableCheck(g_gvPeak) || eq>GlobalVariableGet(g_gvPeak))
      GlobalVariableSet(g_gvPeak,eq);
  }
//+------------------------------------------------------------------+
bool TradingAllowed(string &why)
  {
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   double peak=GlobalVariableGet(g_gvPeak);
   double dayEq=GlobalVariableGet(g_gvDayEq);
   if(InpMaxDDPct>0.0 && peak>0.0 && (peak-eq)/peak*100.0>=InpMaxDDPct)
     { why="Max drawdown reached, new trades stopped"; return(false); }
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
      if(opened==0 || when<opened)
         opened=when;
      dir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY ? 1 : -1);
     }
   if(dir==0)
     { g_exitWhy=""; return; }
   int held=iBarShift(_Symbol,TF,opened,false);    // 0 = the entry candle is still open
   if(held<0)
     { g_dataOk=false; return; }
   if(held>g_maxHold)
     { g_exitWhy="max holding time"; return; }
   if(held==0)
      return;
   MqlRates r[];
   ArraySetAsSeries(r,true);
   int need=held+g_exitBars;
   if(CopyRates(_Symbol,TF,1,need,r)!=need)
     { g_dataOk=false; return; }                   // retried on the next tick
   for(int i=0; i<held; i++)
     {
      double ext=(dir>0 ? r[i+1].low : r[i+1].high);
      for(int q=i+2; q<=i+g_exitBars; q++)
         ext=(dir>0 ? MathMin(ext,r[q].low) : MathMax(ext,r[q].high));
      if((dir>0 && r[i].close<ext) || (dir<0 && r[i].close>ext))
        { g_exitWhy="channel exit"; return; }
     }
  }
//+------------------------------------------------------------------+
//| Bias of one timeframe as known at time `at`: 1 up, -1 down, 0.   |
//| Only candles that were already closed at that time are used.     |
//+------------------------------------------------------------------+
int BiasTF(const int handle,const ENUM_TIMEFRAMES tf,const datetime at)
  {
   int s=iBarShift(_Symbol,tf,at-1,false);
   if(s<0)
     { g_dataOk=false; return(0); }
   if(iTime(_Symbol,tf,s)+PeriodSeconds(tf)>at)
      s++;
   double e[];
   if(CopyBuffer(handle,0,s,4,e)!=4)
     { g_dataOk=false; return(0); }
   double c=iClose(_Symbol,tf,s);
   if(c<=0.0)
     { g_dataOk=false; return(0); }
   // e[3] = bar s, e[0] = three bars earlier
   if(c>e[3] && e[3]>e[0])
      return(1);
   if(c<e[3] && e[3]<e[0])
      return(-1);
   return(0);
  }
//+------------------------------------------------------------------+
int BiasAt(const datetime at)
  {
   int a=BiasTF(g_hH4,PERIOD_H4,at);
   if(a==0)
      return(0);
   return(BiasTF(g_hH1,PERIOD_H1,at)==a ? a : 0);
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
   ArraySetAsSeries(g_a,false);
   if(CopyBuffer(g_hATR,0,1,n,g_a)!=n)
      return(false);
   ArrayResize(g_o,n);
   ArrayResize(g_h,n);
   ArrayResize(g_l,n);
   ArrayResize(g_c,n);
   ArrayResize(g_t,n);
   for(int i=0; i<n; i++)
     {
      g_o[i]=dir*r[i].open;
      g_h[i]=(dir>0 ? r[i].high : -r[i].low);
      g_l[i]=(dir>0 ? r[i].low : -r[i].high);
      g_c[i]=dir*r[i].close;
      g_t[i]=r[i].time;
     }
   return(true);
  }
//+------------------------------------------------------------------+
//| Runs once per new candle. Replays the last candles through the   |
//| rules, so a restart gives exactly the same signals.              |
//| Returns false if data is not ready yet.                          |
//+------------------------------------------------------------------+
bool DetectSignal(const datetime bar)
  {
   g_sig.active=false;
   if(BarsCalculated(g_hATR)<120 || BarsCalculated(g_hH1)<BIAS_EMA || BarsCalculated(g_hH4)<BIAS_EMA)
     { g_status="Loading history"; return(false); }

   datetime last=iTime(_Symbol,TF,1);
   int dir=BiasAt(last+PeriodSeconds(TF));
   if(!g_dataOk)
     { g_status="Loading history"; return(false); }
   if(dir==0)
     { g_status="H1 and H4 do not agree on a trend"; return(true); }
   if((dir>0 && InpSide==SZ_SELL) || (dir<0 && InpSide==SZ_BUY))
     { g_status="This direction is switched off"; return(true); }
   if(!LoadCandles(dir))
     { g_status="Loading history"; return(false); }
   g_status=(dir>0 ? "Bias UP, waiting for a BUY setup" : "Bias DOWN, waiting for a SELL setup");

   int    n=ArraySize(g_c);
   int    k=-1,used=-1;                 // latest pivot, last broken pivot
   bool   live=false;                   // a pullback is being tracked
   double lo=0.0,hi=0.0,tl=0.0;
   int    m0=0,b0=0,k0=0;
   for(int i=2*PIVOT; i<n; i++)
     {
      bool   lastBar=(i==n-1);
      int    j=i-PIVOT;
      bool   piv=true;
      for(int q=j-PIVOT; q<=i && piv; q++)
         if(g_h[q]>g_h[j])
            piv=false;
      if(piv)
         k=j;
      if(i<20)
         continue;
      double c=g_c[i];
      double a=g_a[i];

      string zones="";
      bool   pull=false;
      double pullLo=0.0,pullHi=0.0;
      int    pullM=0;
      if(live)
        {
         if(g_h[i]>hi)
           { hi=g_h[i]; tl=DBL_MAX; }
         tl=MathMin(tl,g_l[i]);
         if(c<lo || i-b0>PULL_BARS)
            live=false;
         else
            if(i>b0+1 && hi-tl>=MIN_PULLBACK*(hi-lo) && ConfirmCandle(i) && CountZones(k0,m0,b0,lo,hi,tl,c,zones)>=MIN_ZONES
               && (lastBar || BiasAt(g_t[i]+PeriodSeconds(TF))==dir))
              {
               live=false;               // one entry per leg
               pull=true;
               pullLo=lo;
               pullHi=hi;
               pullM=m0;
              }
        }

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
         double top=g_h[m];
         for(int q=m; q<=i; q++)
            top=MathMax(top,g_h[q]);
         brkLo=g_l[m];
         double leg=g_h[i]-brkLo;
         double rg=g_h[i]-g_l[i];
         if(leg>=BREAK_LEG_ATR*a && rg>0.0 && (c-g_l[i])/rg>=MIN_CLOSE_POS)
            for(int q=(int)MathMax(m+1,2); q<=i && !brk; q++)
               if(g_l[q]>g_h[q-2])
                  brk=true;
         if(top-brkLo>=PULL_LEG_ATR*a)
           {
            live=true;
            lo=brkLo;
            hi=top;
            tl=DBL_MAX;
            m0=m;
            b0=i;
            k0=k;
           }
        }
      if(!lastBar || a<=0.0)
         continue;
      if(brk && InpSetup!=SZ_PULLBACK)
        {
         double sl=g_h[i]-FIB_SL*(g_h[i]-brkLo)-SL_BUFFER_ATR*a;
         if(c-sl>=MIN_SL_ATR*a)
            SetSignal(bar,dir,1,brkLo,g_h[i],sl,g_t[m],"FVG leg");
        }
      if(!g_sig.active && pull && InpSetup!=SZ_BREAKOUT)
        {
         double sl=pullLo-SL_BUFFER_ATR*a;
         if(c-sl>=MIN_SL_ATR*a)
            SetSignal(bar,dir,2,pullLo,pullHi,sl,g_t[pullM],zones);
        }
     }
   if(!g_dataOk)
     { g_sig.active=false; g_status="Loading history"; return(false); }
   return(true);
  }
//+------------------------------------------------------------------+
void SetSignal(const datetime bar,const int dir,const int setup,const double legStart,const double legEnd,const double sl,const datetime legTime,const string zones)
  {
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
   g_status=(dir>0 ? "BUY " : "SELL ")+(setup==1 ? "breakout" : "pullback")+" found: "+zones;
   if(CountLegs()==0)
      DrawSetup();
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
   Print(g_status);
   DrawPanel();
  }
//+------------------------------------------------------------------+
void TryEnter()
  {
   int open=CountLegs();
   if(TimeCurrent()-g_sig.barTime>PeriodSeconds(TF)/3)
     {
      if(g_sig.sent==0)
         Reject("entry window over");
      g_sig.active=false;
      return;
     }
   if(TimeCurrent()-g_lastTry<10)
      return;
   if(g_sig.sent==0)
     {
      // this signal was already traded before a restart or an input change
      if(GlobalVariableCheck(g_gvEntry) && GlobalVariableGet(g_gvEntry)==(double)(long)g_sig.barTime)
        { Reject("already traded"); return; }
      if(open>0)
        { Reject("a trade is already open"); return; }
      if(NettingConflict())
        { Reject("netting account already has a position here"); return; }
     }
   else
      if(open<g_sig.sent)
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
   double risk=(buy ? price-sl : sl-price);
   double minStop=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   if(risk<=minStop+spread)
     { Reject("price is already too close to the SL"); return; }
   if(spread>risk*MAX_SPREAD_PCT_SL/100.0)
     { g_status="Waiting: spread is high"; return; }     // retried inside the entry window

   double lots=LegLots();
   double loss=LossAtSL(buy,lots,price,sl);
   double bal=MathMin(AccountInfoDouble(ACCOUNT_BALANCE),AccountInfoDouble(ACCOUNT_EQUITY));
   if(lots<=0.0 || loss<=0.0 || bal<=0.0)
     { Reject("could not calculate the risk"); return; }
   double fit=MathFloor(bal*InpMaxRiskPct/100.0/loss+0.0000001);
   int    legs=(int)MathMin((double)InpLegs,fit);
   if(legs<1)
     { Reject(StringFormat("one leg risks %.2f%% of the balance, limit is %.2f%%",loss/bal*100.0,InpMaxRiskPct)); return; }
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
   string note=(g_sig.setup==1 ? "SZ breakout" : "SZ pullback");
   while(g_sig.sent<legs)
     {
      bool ok=(buy ? trade.Buy(lots,_Symbol,0.0,sl,0.0,note) : trade.Sell(lots,_Symbol,0.0,sl,0.0,note));
      uint rc=trade.ResultRetcode();
      if(!ok || (rc!=TRADE_RETCODE_DONE && rc!=TRADE_RETCODE_DONE_PARTIAL && rc!=TRADE_RETCODE_PLACED))
        {
         PrintFormat("Order failed: %u %s",rc,trade.ResultRetcodeDescription());   // the rest is retried after 10 seconds
         break;
        }
      g_sig.sent++;
      GlobalVariableSet(g_gvEntry,(double)(long)g_sig.barTime);
     }
   if(g_sig.sent==0)
      return;
   g_status=(buy ? "BUY " : "SELL ")+(g_sig.setup==1 ? "breakout" : "pullback")+" open";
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
//| Fibonacci levels of the traded leg and the SL                    |
//+------------------------------------------------------------------+
void DrawSetup()
  {
   if(!g_draw)
      return;
   double leg=g_sig.legEnd-g_sig.legStart;      // negative for SELL
   DrawLevel("L0",g_sig.legEnd,"Fib 0.0 (swing)",clrGray,STYLE_SOLID);
   DrawLevel("L382",g_sig.legEnd-FIB_NEAR*leg,"Fib 0.382",clrGoldenrod,STYLE_DOT);
   DrawLevel("L50",g_sig.legEnd-0.5*leg,"Fib 0.5",clrGoldenrod,STYLE_DOT);
   DrawLevel("L618",g_sig.legEnd-0.618*leg,"Fib 0.618",clrGoldenrod,STYLE_DOT);
   DrawLevel("L79",g_sig.legEnd-FIB_FAR*leg,"Fib 0.79",clrGoldenrod,STYLE_DOT);
   DrawLevel("L1",g_sig.legStart,"Fib 1.0 (leg start)",clrGray,STYLE_SOLID);
   DrawLevel("SL",g_sig.sl,"SL",clrTomato,STYLE_SOLID);
  }
//+------------------------------------------------------------------+
void DrawPanel()
  {
   if(!g_draw)
      return;
   string id=g_prefix+"panel";
   if(ObjectFind(0,id)<0)
     {
      ObjectCreate(0,id,OBJ_LABEL,0,0,0);
      ObjectSetInteger(0,id,OBJPROP_CORNER,CORNER_LEFT_UPPER);
      ObjectSetInteger(0,id,OBJPROP_XDISTANCE,10);
      ObjectSetInteger(0,id,OBJPROP_YDISTANCE,25);
      ObjectSetInteger(0,id,OBJPROP_FONTSIZE,10);
      ObjectSetInteger(0,id,OBJPROP_COLOR,clrGoldenrod);
      ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
     }
   int    legs=CountLegs();
   string state=(legs>0 ? IntegerToString(legs)+" leg(s) open | " : "");
   ObjectSetString(0,id,OBJPROP_TEXT,"SwingZone | "+state+g_status);
  }
//+------------------------------------------------------------------+
