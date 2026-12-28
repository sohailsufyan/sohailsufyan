//+------------------------------------------------------------------+
//| GoldBreakoutFibEA.mq5                                            |
//| Swing breakout EA for XAUUSD, H1 entries, H4 trend.              |
//| Fibonacci sets the stop, the target and the chart levels.        |
//|                                                                  |
//| RULES (closed candles only, no repaint):                         |
//|  1. Trend : last closed H4 close above EMA50 and EMA50 rising    |
//|             = BUY only. Mirror = SELL only. Otherwise no trade.  |
//|  2. Swing : H1 pivot with InpPivot bars on each side.            |
//|  3. Break : the FIRST H1 close beyond the latest pivot (BOS).    |
//|  4. Leg   : for a BUY, L = lowest low since that pivot and       |
//|             H = high of the breakout candle. The leg must be at  |
//|             least InpMinLegATR x ATR(14), and the candle must    |
//|             close in the strong end of its range.                |
//|  5. Entry : market order when the next H1 candle opens.          |
//|  6. SL    : H - 0.786 x leg - ATR buffer.                        |
//|  7. TP    : L + 2.618 x leg (Fibonacci extension).               |
//| One position at a time, always with a broker side SL and TP.     |
//|                                                                  |
//| CHART: Open, High, Low and Close of the previous Y, 6M, 3M, 1M,  |
//| 1W, 3D and D as support (S) / resistance (R) zones. The Close is |
//| the main one, so it has the thickest line. The zones are for     |
//| reading only: as an entry filter they did not help in tests.     |
//|                                                                  |
//| NEVER: DCA, grid, martingale, hedge, or touching other trades.   |
//| The 0.5 Fibonacci pullback entry was tested and left out because |
//| it lost money on unseen data. See GoldBreakoutFibEA_Guide.md.    |
//+------------------------------------------------------------------+
#property copyright "GoldBreakoutFibEA"
#property version   "1.00"
#property description "H1 swing breakout with H4 trend, Fibonacci SL (0.786) and TP (2.618). Test on demo first."

#include <Trade/Trade.mqh>

input group "=== General ==="
input long            InpMagic          = 281226;     // Magic number
input string          InpComment        = "BreakoutFib"; // Order comment
input ENUM_TIMEFRAMES InpTF             = PERIOD_H1;  // Entry timeframe
input ENUM_TIMEFRAMES InpTrendTF        = PERIOD_H4;  // Trend timeframe
input bool            InpAllowBuy       = true;       // Allow BUY
input bool            InpAllowSell      = true;       // Allow SELL

input group "=== Breakout ==="
input int             InpTrendEMA       = 50;         // Trend EMA period
input int             InpPivot          = 3;          // Pivot: bars on each side
input double          InpMinLegATR      = 3.0;        // Min breakout leg (x ATR)
input double          InpMinClosePos    = 0.60;       // Breakout close position in candle (0-1)

input group "=== Fibonacci SL / TP ==="
input double          InpFibSL          = 0.786;      // SL retracement level of the leg
input double          InpSLBufferATR    = 0.15;       // Extra SL buffer (x ATR)
input double          InpFibTP          = 2.618;      // TP extension level (from leg start)
input double          InpMinRR          = 1.0;        // Skip if reward / risk is below this
input double          InpBreakEvenR     = 0.0;        // Move SL to entry at this R (0 = off)
input int             InpMaxHoldBars    = 240;        // Close after this many bars (0 = off)

input group "=== Risk ==="
input double          InpRiskPercent    = 1.0;        // Risk per trade (% of balance)
input double          InpMinLotMaxRisk  = 2.0;        // Allow min lot if its risk is within this %
input double          InpMaxLots        = 5.0;        // Max lots per trade
input double          InpMaxSpreadPctSL = 5.0;        // Max spread (% of SL distance)

input group "=== Protection ==="
input double          InpDailyLossPct   = 3.0;        // Daily loss %: no new trades that day (0 = off)
input double          InpMaxDDPct       = 20.0;       // Drawdown % from peak: stop new trades (0 = off)
input bool            InpResetPeak      = false;      // Reset the saved peak when the EA starts
input bool            InpCloseAll       = false;      // Close this EA's trade now and stop trading
input int             InpFridayStopHour = 0;          // Friday: no new trades from this server hour (0 = off)

input group "=== Chart ==="
input bool            InpDraw           = true;       // Draw Fibonacci levels and panel
input bool            InpLevelY         = true;       // Previous Year O/H/L/C
input bool            InpLevel6M        = true;       // Previous Half-year O/H/L/C
input bool            InpLevel3M        = true;       // Previous Quarter O/H/L/C
input bool            InpLevel1M        = true;       // Previous Month O/H/L/C
input bool            InpLevel1W        = true;       // Previous Week O/H/L/C
input bool            InpLevel3D        = true;       // Last 3 closed days O/H/L/C
input bool            InpLevelD         = true;       // Previous Day O/H/L/C
input double          InpZoneATR        = 0.15;       // Support/resistance zone half-width (x ATR)

struct Signal
  {
   bool              active;
   int               dir;       // 1 = BUY, -1 = SELL
   double            legStart;  // L for BUY, H for SELL
   double            legEnd;    // H for BUY, L for SELL
   double            sl;
   double            tp;
   double            atr;
   datetime          barTime;   // open time of the entry candle
   datetime          pivotTime;
  };

CTrade   trade;
Signal   g_sig;
int      g_hATR=INVALID_HANDLE;
int      g_hEMA=INVALID_HANDLE;
datetime g_lastBar=0;
datetime g_lastTry=0;
bool     g_draw=false;
string   g_status="Waiting for a breakout";
string   g_prefix="GBF_";
string   g_gvPeak="";
string   g_gvDayEq="";
string   g_gvDay="";

const int LOOKBACK=300;       // bars searched for the latest pivot
const int ENTRY_WINDOW=900;   // seconds after the candle opens in which entry may be retried

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpPivot<1 || InpPivot>20 || InpTrendEMA<2 || InpMinLegATR<=0.0 || InpMinClosePos<0.0 || InpMinClosePos>1.0)
     { Print("Invalid breakout inputs"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpFibSL<=0.0 || InpFibSL>1.0 || InpFibTP<=1.0 || InpSLBufferATR<0.0 || InpBreakEvenR<0.0 || InpMaxHoldBars<0 || InpZoneATR<=0.0)
     { Print("Invalid Fibonacci or zone inputs: SL must be 0-1, TP above 1, zone width above 0"); return(INIT_PARAMETERS_INCORRECT); }
   if(InpRiskPercent<=0.0 || InpRiskPercent>5.0 || InpMaxLots<=0.0 || InpMaxSpreadPctSL<=0.0)
     { Print("Invalid risk inputs: risk per trade must be above 0 and at most 5%"); return(INIT_PARAMETERS_INCORRECT); }
   if(PeriodSeconds(InpTrendTF)<PeriodSeconds(InpTF))
     { Print("The trend timeframe must not be lower than the entry timeframe"); return(INIT_PARAMETERS_INCORRECT); }

   g_hATR=iATR(_Symbol,InpTF,14);
   g_hEMA=iMA(_Symbol,InpTrendTF,InpTrendEMA,0,MODE_EMA,PRICE_CLOSE);
   if(g_hATR==INVALID_HANDLE || g_hEMA==INVALID_HANDLE)
     { Print("Could not create the indicators"); return(INIT_FAILED); }

   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(50);
   trade.SetTypeFillingBySymbol(_Symbol);

   string id="GBF_"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+"_"+_Symbol+"_"+IntegerToString(InpMagic);
   g_gvPeak=id+"_peak";
   g_gvDayEq=id+"_dayeq";
   g_gvDay=id+"_day";
   if(InpResetPeak || !GlobalVariableCheck(g_gvPeak))
      GlobalVariableSet(g_gvPeak,AccountInfoDouble(ACCOUNT_EQUITY));

   g_sig.active=false;
   g_lastBar=0;
   g_lastTry=0;
   // no drawing in a non-visual test, it only slows it down
   g_draw=(InpDraw && (!MQLInfoInteger(MQL_TESTER) || MQLInfoInteger(MQL_VISUAL_MODE)));
   return(INIT_SUCCEEDED);
  }
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   if(g_hATR!=INVALID_HANDLE)
      IndicatorRelease(g_hATR);
   if(g_hEMA!=INVALID_HANDLE)
      IndicatorRelease(g_hEMA);
   ObjectsDeleteAll(0,g_prefix);
  }
//+------------------------------------------------------------------+
void OnTick()
  {
   UpdateEquityMarks();

   if(InpCloseAll)
     {
      ulong t=FindPosition();
      if(t>0 && TimeCurrent()-g_lastTry>=5)
        {
         g_lastTry=TimeCurrent();
         ClosePosition(t,"close-all input");
        }
      g_status="Close-all is ON, trading stopped";
      return;
     }

   ManagePosition();

   datetime bar=iTime(_Symbol,InpTF,0);
   if(bar!=0 && bar!=g_lastBar)
     {
      if(DetectSignal(bar))
         g_lastBar=bar;
      DrawPanel();
      DrawPeriodLevels();
     }
   if(g_sig.active)
      TryEnter();
  }
//+------------------------------------------------------------------+
//| Day-start equity and equity peak, kept across restarts           |
//+------------------------------------------------------------------+
void UpdateEquityMarks()
  {
   double eq=AccountInfoDouble(ACCOUNT_EQUITY);
   double day=(double)(long)(TimeCurrent()/86400);
   if(!GlobalVariableCheck(g_gvDay) || GlobalVariableGet(g_gvDay)!=day)
     {
      GlobalVariableSet(g_gvDay,day);
      GlobalVariableSet(g_gvDayEq,eq);
     }
   if(eq>GlobalVariableGet(g_gvPeak))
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
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(),dt);
   if(InpFridayStopHour>0 && dt.day_of_week==5 && dt.hour>=InpFridayStopHour)
     { why="Friday stop hour"; return(false); }
   return(true);
  }
//+------------------------------------------------------------------+
//| This EA's position on this symbol (0 = none)                     |
//+------------------------------------------------------------------+
ulong FindPosition()
  {
   for(int i=PositionsTotal()-1; i>=0; i--)
     {
      ulong t=PositionGetTicket(i);
      if(t==0)
         continue;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol && PositionGetInteger(POSITION_MAGIC)==InpMagic)
         return(t);
     }
   return(0);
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
int TrendDirection()
  {
   double e[];
   if(CopyBuffer(g_hEMA,0,1,4,e)!=4)
      return(0);
   double c=iClose(_Symbol,InpTrendTF,1);
   if(c<=0.0)
      return(0);
   // e[3] = last closed trend bar, e[0] = three bars earlier
   if(c>e[3] && e[3]>e[0])
      return(1);
   if(c<e[3] && e[3]<e[0])
      return(-1);
   return(0);
  }
//+------------------------------------------------------------------+
//| Runs once per new bar. Returns false if data is not ready yet.   |
//+------------------------------------------------------------------+
bool DetectSignal(const datetime bar)
  {
   g_sig.active=false;
   if(BarsCalculated(g_hATR)<20 || BarsCalculated(g_hEMA)<InpTrendEMA)
     { g_status="Loading history"; return(false); }

   MqlRates r[];
   ArraySetAsSeries(r,true);
   int n=CopyRates(_Symbol,InpTF,1,LOOKBACK,r);   // r[0] = last closed bar
   if(n<2*InpPivot+20)
     { g_status="Loading history"; return(false); }
   double a[];
   if(CopyBuffer(g_hATR,0,1,1,a)!=1 || a[0]<=0.0)
      return(false);

   int dir=TrendDirection();
   if(dir==0)
     { g_status="No clear H4 trend"; return(true); }
   g_status=(dir>0 ? "Trend UP, waiting for a BUY breakout" : "Trend DOWN, waiting for a SELL breakout");
   if((dir>0 && !InpAllowBuy) || (dir<0 && !InpAllowSell))
     { g_status="This direction is switched off"; return(true); }

   // latest confirmed pivot
   int k=-1;
   for(int j=InpPivot; j+InpPivot<n && k<0; j++)
     {
      bool ok=true;
      for(int q=j-InpPivot; q<=j+InpPivot && ok; q++)
        {
         if(dir>0 && r[q].high>r[j].high)
            ok=false;
         if(dir<0 && r[q].low<r[j].low)
            ok=false;
        }
      if(ok)
         k=j;
     }
   if(k<0)
      return(true);

   double level=(dir>0 ? r[k].high : r[k].low);
   if((dir>0 && r[0].close<=level) || (dir<0 && r[0].close>=level))
      return(true);
   // only the first close beyond this pivot counts
   for(int q=1; q<k; q++)
      if((dir>0 && r[q].close>level) || (dir<0 && r[q].close<level))
         return(true);

   double range=r[0].high-r[0].low;
   if(range<=0.0)
      return(true);
   double closePos=(dir>0 ? (r[0].close-r[0].low)/range : (r[0].high-r[0].close)/range);
   double legStart=(dir>0 ? r[0].low : r[0].high);
   for(int q=0; q<=k; q++)
      legStart=(dir>0 ? MathMin(legStart,r[q].low) : MathMax(legStart,r[q].high));
   double legEnd=(dir>0 ? r[0].high : r[0].low);
   double leg=MathAbs(legEnd-legStart);
   if(leg<InpMinLegATR*a[0])
     { g_status="Breakout skipped: leg too small"; return(true); }
   if(closePos<InpMinClosePos)
     { g_status="Breakout skipped: weak close"; return(true); }

   g_sig.dir=dir;
   g_sig.legStart=legStart;
   g_sig.legEnd=legEnd;
   g_sig.atr=a[0];
   g_sig.sl=legEnd-dir*(InpFibSL*leg+InpSLBufferATR*a[0]);
   g_sig.tp=legStart+dir*InpFibTP*leg;
   g_sig.barTime=bar;
   g_sig.pivotTime=r[k].time;
   if(MathAbs(r[0].close-g_sig.sl)<0.5*a[0])
     { g_status="Breakout skipped: SL too close"; return(true); }
   g_sig.active=true;
   g_status=(dir>0 ? "BUY breakout found" : "SELL breakout found");
   DrawFib();
   return(true);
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
//| Lot from risk %. 0 = the trade does not fit the risk limits.     |
//+------------------------------------------------------------------+
double CalcLots(const double slDist)
  {
   double tickSize=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_SIZE);
   double tickVal=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tickVal<=0.0)
      tickVal=SymbolInfoDouble(_Symbol,SYMBOL_TRADE_TICK_VALUE);
   double step=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   double vmin=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN);
   double vmax=MathMin(InpMaxLots,SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX));
   double bal=AccountInfoDouble(ACCOUNT_BALANCE);
   if(tickSize<=0.0 || tickVal<=0.0 || step<=0.0 || slDist<=0.0 || bal<=0.0 || vmax<vmin)
      return(0.0);
   double lossPerLot=slDist/tickSize*tickVal;
   double lots=MathFloor(bal*InpRiskPercent/100.0/lossPerLot/step+0.0000001)*step;
   lots=MathMin(lots,vmax);
   if(lots<vmin)
     {
      double minRisk=vmin*lossPerLot/bal*100.0;
      if(minRisk>InpMinLotMaxRisk)
        {
         PrintFormat("Skipped: the minimum lot would risk %.2f%% (limit %.2f%%)",minRisk,InpMinLotMaxRisk);
         return(0.0);
        }
      lots=vmin;
     }
   return(NormalizeDouble(lots,8));
  }
//+------------------------------------------------------------------+
void Reject(const string why)
  {
   g_sig.active=false;
   g_status="Breakout skipped: "+why;
   Print(g_status);
   DrawPanel();
  }
//+------------------------------------------------------------------+
void TryEnter()
  {
   if(TimeCurrent()-g_sig.barTime>ENTRY_WINDOW)
     { Reject("entry window over"); return; }
   if(TimeCurrent()-g_lastTry<10)
      return;
   if(FindPosition()>0)
     { Reject("a trade is already open"); return; }
   if(NettingConflict())
     { Reject("netting account already has a position here"); return; }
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
   double tp=NormPrice(g_sig.tp);
   double risk=(buy ? price-sl : sl-price);
   double reward=(buy ? tp-price : price-tp);
   double minStop=SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point;
   if(risk<=minStop+spread || reward<=minStop+spread)
     { Reject("price is already too close to SL or TP"); return; }
   if(spread>risk*InpMaxSpreadPctSL/100.0)
     { g_status="Waiting: spread is high"; return; }     // retried inside the entry window
   if(reward/risk<InpMinRR)
     { Reject("reward / risk too low"); return; }

   double lots=CalcLots(risk);
   if(lots<=0.0)
     { Reject("lot size does not fit the risk limit"); return; }
   double margin=0.0;
   if(!OrderCalcMargin(buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL,_Symbol,lots,price,margin) || margin>AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     { Reject("not enough free margin"); return; }

   g_lastTry=TimeCurrent();
   bool sent=(buy ? trade.Buy(lots,_Symbol,0.0,sl,tp,InpComment) : trade.Sell(lots,_Symbol,0.0,sl,tp,InpComment));
   uint rc=trade.ResultRetcode();
   if(sent && (rc==TRADE_RETCODE_DONE || rc==TRADE_RETCODE_DONE_PARTIAL || rc==TRADE_RETCODE_PLACED))
     {
      g_sig.active=false;
      g_status=(buy ? "BUY open" : "SELL open");
      PrintFormat("%s %.2f lots, SL %.2f, TP %.2f, reward/risk %.2f",(buy ? "BUY" : "SELL"),lots,sl,tp,reward/risk);
      DrawPanel();
     }
   else
      PrintFormat("Order failed: %u %s",rc,trade.ResultRetcodeDescription());   // retried after 10 seconds
  }
//+------------------------------------------------------------------+
void ClosePosition(const ulong ticket,const string why)
  {
   if(trade.PositionClose(ticket) && trade.ResultRetcode()==TRADE_RETCODE_DONE)
      Print("Position closed: "+why);
   else
      PrintFormat("Close failed: %u %s",trade.ResultRetcode(),trade.ResultRetcodeDescription());
  }
//+------------------------------------------------------------------+
//| Time exit and optional break-even. SL and TP sit at the broker.  |
//+------------------------------------------------------------------+
void ManagePosition()
  {
   if(InpMaxHoldBars<=0 && InpBreakEvenR<=0.0)
      return;
   ulong t=FindPosition();
   if(t==0 || !PositionSelectByTicket(t) || TimeCurrent()-g_lastTry<5)
      return;
   datetime opened=(datetime)PositionGetInteger(POSITION_TIME);
   if(InpMaxHoldBars>0 && iBarShift(_Symbol,InpTF,opened,false)>InpMaxHoldBars)
     {
      g_lastTry=TimeCurrent();
      ClosePosition(t,"max holding time");
      return;
     }
   if(InpBreakEvenR<=0.0)
      return;
   double open=PositionGetDouble(POSITION_PRICE_OPEN);
   double sl=PositionGetDouble(POSITION_SL);
   double tp=PositionGetDouble(POSITION_TP);
   double cur=PositionGetDouble(POSITION_PRICE_CURRENT);
   int    dir=(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY ? 1 : -1);
   double risk=dir*(open-sl);
   if(sl<=0.0 || risk<=_Point)       // no SL, or SL already at entry
      return;
   double minDist=MathMax(SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL),SymbolInfoInteger(_Symbol,SYMBOL_TRADE_FREEZE_LEVEL))*_Point;
   if(dir*(cur-open)>=InpBreakEvenR*risk && dir*(cur-open)>minDist)
     {
      g_lastTry=TimeCurrent();
      if(!trade.PositionModify(t,NormPrice(open),tp) || trade.ResultRetcode()!=TRADE_RETCODE_DONE)
         PrintFormat("Break-even failed: %u %s",trade.ResultRetcode(),trade.ResultRetcodeDescription());
     }
  }
//+------------------------------------------------------------------+
void DrawLevel(const string name,const double price,const string text,const color clr,const ENUM_LINE_STYLE style)
  {
   string id=g_prefix+name;
   datetime t2=g_sig.barTime+30*PeriodSeconds(InpTF);
   ObjectDelete(0,id);
   ObjectDelete(0,id+"_t");
   ObjectCreate(0,id,OBJ_TREND,0,g_sig.pivotTime,price,t2,price);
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
void DrawFib()
  {
   if(!g_draw)
      return;
   double leg=g_sig.legEnd-g_sig.legStart;      // negative for SELL
   DrawLevel("L0",g_sig.legEnd,"Fib 0.0 (breakout)",clrGray,STYLE_SOLID);
   DrawLevel("L382",g_sig.legEnd-0.382*leg,"Fib 0.382",clrGray,STYLE_DOT);
   DrawLevel("L50",g_sig.legEnd-0.5*leg,"Fib 0.5",clrGoldenrod,STYLE_DOT);
   DrawLevel("L618",g_sig.legEnd-0.618*leg,"Fib 0.618",clrGoldenrod,STYLE_DOT);
   DrawLevel("L1",g_sig.legStart,"Fib 1.0 (leg start)",clrGray,STYLE_SOLID);
   DrawLevel("X1618",g_sig.legStart+1.618*leg,"Fib ext 1.618",clrGray,STYLE_DOT);
   DrawLevel("SL",g_sig.sl,"SL (Fib "+DoubleToString(InpFibSL,3)+" + buffer)",clrTomato,STYLE_SOLID);
   DrawLevel("TP",g_sig.tp,"TP (Fib ext "+DoubleToString(InpFibTP,3)+")",clrDodgerBlue,STYLE_SOLID);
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
   string state="";
   if(FindPosition()>0)
      state="Trade open | ";
   ObjectSetString(0,id,OBJPROP_TEXT,"BreakoutFib | "+state+g_status);
  }
//+------------------------------------------------------------------+
//| One support/resistance zone: box, middle line and label          |
//+------------------------------------------------------------------+
void DrawZone(const string id,const string text,const double price,const double half,const color clr,const int width,const ENUM_LINE_STYLE style)
  {
   datetime t1=iTime(_Symbol,InpTF,0)-60*PeriodSeconds(InpTF);
   datetime t2=iTime(_Symbol,InpTF,0)+12*PeriodSeconds(InpTF);
   double   bid=SymbolInfoDouble(_Symbol,SYMBOL_BID);
   ObjectDelete(0,id+"_z");
   ObjectDelete(0,id);
   ObjectDelete(0,id+"_t");
   ObjectCreate(0,id+"_z",OBJ_RECTANGLE,0,t1,price+half,t2,price-half);
   ObjectSetInteger(0,id+"_z",OBJPROP_COLOR,clr);
   ObjectSetInteger(0,id+"_z",OBJPROP_FILL,width>1);        // only Close zones are filled
   ObjectSetInteger(0,id+"_z",OBJPROP_BACK,true);
   ObjectSetInteger(0,id+"_z",OBJPROP_SELECTABLE,false);
   ObjectCreate(0,id,OBJ_TREND,0,t1,price,t2,price);
   ObjectSetInteger(0,id,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,id,OBJPROP_WIDTH,width);
   ObjectSetInteger(0,id,OBJPROP_STYLE,style);
   ObjectSetInteger(0,id,OBJPROP_RAY_RIGHT,false);
   ObjectSetInteger(0,id,OBJPROP_SELECTABLE,false);
   ObjectCreate(0,id+"_t",OBJ_TEXT,0,t2,price);
   ObjectSetString(0,id+"_t",OBJPROP_TEXT,(price>bid ? "R  " : "S  ")+text+"  "+DoubleToString(price,_Digits));
   ObjectSetInteger(0,id+"_t",OBJPROP_COLOR,clr);
   ObjectSetInteger(0,id+"_t",OBJPROP_FONTSIZE,8);
   ObjectSetInteger(0,id+"_t",OBJPROP_ANCHOR,ANCHOR_LEFT);
   ObjectSetInteger(0,id+"_t",OBJPROP_SELECTABLE,false);
  }
//+------------------------------------------------------------------+
void DrawOHLC(const string tag,const MqlRates &b,const double half,const color clr)
  {
   string id=g_prefix+"P_"+tag;
   DrawZone(id+"_O",tag+" Open",b.open,half,clr,1,STYLE_DOT);
   DrawZone(id+"_H",tag+" High",b.high,half,clr,1,STYLE_SOLID);
   DrawZone(id+"_L",tag+" Low",b.low,half,clr,1,STYLE_SOLID);
   DrawZone(id+"_C",tag+" CLOSE",b.close,half,clr,3,STYLE_SOLID);
  }
//+------------------------------------------------------------------+
//| Joins the closed bars shift..shift+count-1 and draws the zones.  |
//| Draws nothing when the broker does not have enough history.      |
//+------------------------------------------------------------------+
void DrawPeriod(const string tag,const ENUM_TIMEFRAMES tf,const int shift,const int count,const double half,const color clr)
  {
   MqlRates r[];
   ArraySetAsSeries(r,false);
   if(CopyRates(_Symbol,tf,shift,count,r)!=count)
      return;
   MqlRates b=r[0];
   for(int i=1; i<count; i++)
     {
      b.high=MathMax(b.high,r[i].high);
      b.low=MathMin(b.low,r[i].low);
      b.close=r[i].close;
     }
   DrawOHLC(tag,b,half,clr);
  }
//+------------------------------------------------------------------+
//| Runs once per new entry-timeframe bar                            |
//+------------------------------------------------------------------+
void DrawPeriodLevels()
  {
   if(!g_draw)
      return;
   datetime month=iTime(_Symbol,PERIOD_MN1,0);
   double a[];
   if(month==0 || CopyBuffer(g_hATR,0,1,1,a)!=1 || a[0]<=0.0)
      return;
   MqlDateTime dt;
   TimeToStruct(month,dt);
   int    m=dt.mon-1;                    // finished months in this year
   double half=InpZoneATR*a[0];
   if(InpLevelD)
      DrawPeriod("D",PERIOD_D1,1,1,half,clrSilver);
   if(InpLevel3D)
      DrawPeriod("3D",PERIOD_D1,1,3,half,clrMediumPurple);
   if(InpLevel1W)
      DrawPeriod("1W",PERIOD_W1,1,1,half,clrDodgerBlue);
   if(InpLevel1M)
      DrawPeriod("1M",PERIOD_MN1,1,1,half,clrLimeGreen);
   if(InpLevel3M)
      DrawPeriod("3M",PERIOD_MN1,m%3+1,3,half,clrOrange);
   if(InpLevel6M)
      DrawPeriod("6M",PERIOD_MN1,m%6+1,6,half,clrTomato);
   if(InpLevelY)
      DrawPeriod("Y",PERIOD_MN1,m+1,12,half,clrGold);
  }
//+------------------------------------------------------------------+
