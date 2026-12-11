//+------------------------------------------------------------------+
//|                                     BE_Average_Dollar_Panel.mq5  |
//|  Breakeven + Average Entry + SL/TP in $ panel  (MT5 indicator)   |
//+------------------------------------------------------------------+
//  KYA KARTA HAI (sirf display, koi trade nahi kholta / band nahi karta):
//   - Chart ke symbol ki saari open positions padhta hai (Magic filter optional)
//   - BUY basket ka weighted average entry  = sum(lots x open) / sum lots
//   - SELL basket ka weighted average entry
//   - NET BREAKEVEN price: wo price jahan poori basket ka P/L = 0
//       (Buy + Sell dono, swap + commission bhi shamil - input se on/off)
//   - Agar sab SL hit hon to total kitne $ jaayenge
//   - Agar sab TP hit hon to total kitne $ milenge
//   - Floating P/L $, R:R, $ per 1.00 price move, aaj ka realized P/L $
//   - Chart par lines: BUY Avg, SELL Avg, BREAKEVEN (label ke saath)
//
//  $ calculation: OrderCalcProfit() se - broker ka tick value / currency
//  conversion apne aap lag jaata hai. Account currency USD nahi hai to
//  panel us currency ka code dikhata hai.
//
//  ASSUMPTIONS:
//   - Commission: position ke entry deal ki asli commission history se li
//     jaati hai. "Exit commission bhi" ON ho to utni hi commission close par
//     maan li jaati hai (zyada-tar brokers per side charge karte hain).
//   - Breakeven spread ko ignore karta hai (Buy Bid par, Sell Ask par band
//     hota hai - BE line ke aas-paas spread jitna farak pad sakta hai).
//   - Jis position ka SL nahi hai uska nuksan "If all SL hit" mein nahi
//     judta - panel "N pos without SL" warning dikhata hai (risk unlimited).
//
//  INSTALL: file ko MQL5/Indicators mein rakho -> MetaEditor mein F7 ->
//  Navigator > Indicators se chart par drag karo.
//+------------------------------------------------------------------+
#property copyright "Educational"
#property version   "1.00"
#property description "Breakeven, average entry, SL/TP and P/L in $ for the chart symbol. Display only."
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

//--------------------------------------------------------------------
input group "Filter"
input long   InpMagic        = -1;     // Magic (-1 = sab: manual + saare EA)

input group "Calculation"
input bool   InpIncSwap      = true;   // Swap shamil karo
input bool   InpIncComm      = true;   // Commission shamil karo
input bool   InpExitComm     = true;   // Close par bhi utni hi commission maano

input group "Panel"
input int    InpX            = 12;     // Panel X (left se)
input int    InpY            = 28;     // Panel Y (top se)
input int    InpWidth        = 330;    // Panel width (px)
input int    InpFont         = 9;      // Font size
input int    InpRefreshMs    = 500;    // Refresh (ms)

input group "Chart Lines"
input bool   InpShowLines    = true;              // Lines dikhao
input color  InpBuyClr       = clrDodgerBlue;     // BUY Avg line
input color  InpSellClr      = clrOrangeRed;      // SELL Avg line
input color  InpBEClr        = clrDarkGoldenrod;  // Breakeven line

//--------------------------------------------------------------------
#define PFX   "BEP_"
#define ROWS  12

color  CLR_BG    = clrWhite;
color  CLR_BRD   = C'209,212,220';
color  CLR_TXT   = C'19,23,34';
color  CLR_MUTE  = C'120,123,134';
color  CLR_UP    = C'8,153,129';
color  CLR_DN    = C'242,54,69';
string gCur      = "$";

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpRefreshMs < 100 || InpWidth < 200 || InpFont < 6)
     {
      Print("BE Panel: Refresh >= 100 ms, Width >= 200, Font >= 6 rakho.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   string ac = AccountInfoString(ACCOUNT_CURRENCY);
   gCur = (ac == "USD" || ac == "USC" || ac == "") ? "$" : ac + " ";
   BuildPanel();
   EventSetMillisecondTimer(InpRefreshMs);
   Update();
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total, const int prev_calculated,
                const datetime &time[], const double &open[], const double &high[],
                const double &low[], const double &close[], const long &tick_volume[],
                const long &volume[], const int &spread[])
  {
   Update();
   return(rates_total);
  }

void OnTimer() { Update(); }

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
string Money(const double v, const bool sign = true)
  {
   string s = (v < 0 ? "-" : (sign && v > 0 ? "+" : ""));
   return(s + gCur + DoubleToString(MathAbs(v), 2));
  }

string Px(const double p) { return(DoubleToString(p, _Digits)); }

color PnlClr(const double v) { return(v > 0 ? CLR_UP : (v < 0 ? CLR_DN : CLR_TXT)); }

// Position ke ENTRY deal ki commission (+ fee) history se
double EntryCommission(const long posId)
  {
   double c = 0.0;
   if(!HistorySelectByPosition(posId))
      return(0.0);
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0)
         continue;
      if(HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_IN)
         c += HistoryDealGetDouble(d, DEAL_COMMISSION) + HistoryDealGetDouble(d, DEAL_FEE);
     }
   return(c);
  }

// $ change per 1.00 price move per 1 lot (account currency)
double MoneyPerPoint1Lot()
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double k   = 0.0;
   if(bid > 0 && OrderCalcProfit(ORDER_TYPE_BUY, _Symbol, 1.0, bid, bid + 1.0, k) && k > 0)
      return(k);
   double tv = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   return(ts > 0 ? tv / ts : 0.0);
  }

// Aaj (server day) ka realized P/L is symbol par (profit + swap + commission + fee)
double TodayRealized()
  {
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0; dt.min = 0; dt.sec = 0;
   datetime dayStart = StructToTime(dt);
   if(!HistorySelect(dayStart, TimeCurrent() + 60))
      return(0.0);
   double sum = 0.0;
   int n = HistoryDealsTotal();
   for(int i = 0; i < n; i++)
     {
      ulong d = HistoryDealGetTicket(i);
      if(d == 0)
         continue;
      if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol)
         continue;
      if(InpMagic >= 0 && HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic)
         continue;
      sum += HistoryDealGetDouble(d, DEAL_PROFIT) + HistoryDealGetDouble(d, DEAL_SWAP)
           + HistoryDealGetDouble(d, DEAL_COMMISSION) + HistoryDealGetDouble(d, DEAL_FEE);
     }
   return(sum);
  }

//+------------------------------------------------------------------+
//| Panel objects                                                    |
//+------------------------------------------------------------------+
int RowH() { return(InpFont * 2 + 6); }

void MakeLabel(const string name, const int x, const int y, const int size, const bool bold)
  {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_FONT, bold ? "Arial Bold" : "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
   ObjectSetInteger(0, name, OBJPROP_COLOR, CLR_TXT);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetString(0, name, OBJPROP_TEXT, " ");
  }

void BuildPanel()
  {
   string bg = PFX + "bg";
   if(ObjectFind(0, bg) < 0)
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpX);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, InpY);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, InpWidth);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, RowH() * (ROWS + 1) + 10);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, CLR_BG);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, CLR_BRD);
   ObjectSetInteger(0, bg, OBJPROP_WIDTH, 1);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, bg, OBJPROP_BACK, false);

   MakeLabel(PFX + "title", InpX + 10, InpY + 6, InpFont + 1, true);
   int keyW = (int)(InpWidth * 0.40);
   for(int r = 0; r < ROWS; r++)
     {
      int y = InpY + 8 + RowH() * (r + 1);
      MakeLabel(PFX + "k" + IntegerToString(r), InpX + 10, y, InpFont, false);
      MakeLabel(PFX + "v" + IntegerToString(r), InpX + 10 + keyW, y, InpFont, true);
     }
  }

void SetRow(const int r, const string key, const string val, const color vc)
  {
   ObjectSetString(0, PFX + "k" + IntegerToString(r), OBJPROP_TEXT, key == "" ? " " : key);
   ObjectSetInteger(0, PFX + "k" + IntegerToString(r), OBJPROP_COLOR, CLR_MUTE);
   ObjectSetString(0, PFX + "v" + IntegerToString(r), OBJPROP_TEXT, val == "" ? " " : val);
   ObjectSetInteger(0, PFX + "v" + IntegerToString(r), OBJPROP_COLOR, vc);
  }

// Horizontal line + chhota label (price ke right side)
void SetLine(const string id, const bool show, const double price, const color c, const string txt)
  {
   string ln = PFX + "ln_" + id;
   string lb = PFX + "lb_" + id;
   if(!show || !InpShowLines || price <= 0)
     {
      ObjectDelete(0, ln);
      ObjectDelete(0, lb);
      return;
     }
   if(ObjectFind(0, ln) < 0)
     {
      ObjectCreate(0, ln, OBJ_HLINE, 0, 0, price);
      ObjectSetInteger(0, ln, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetInteger(0, ln, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, ln, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, ln, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, ln, OBJPROP_BACK, true);
     }
   ObjectSetDouble(0, ln, OBJPROP_PRICE, 0, price);
   ObjectSetInteger(0, ln, OBJPROP_COLOR, c);
   ObjectSetString(0, ln, OBJPROP_TOOLTIP, txt);

   datetime t = iTime(_Symbol, PERIOD_CURRENT, 0) + (datetime)(PeriodSeconds() * 2);
   if(ObjectFind(0, lb) < 0)
     {
      ObjectCreate(0, lb, OBJ_TEXT, 0, t, price);
      ObjectSetInteger(0, lb, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
      ObjectSetString(0, lb, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, lb, OBJPROP_FONTSIZE, InpFont);
      ObjectSetInteger(0, lb, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, lb, OBJPROP_HIDDEN, true);
     }
   ObjectMove(0, lb, 0, t, price);
   ObjectSetString(0, lb, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, lb, OBJPROP_COLOR, c);
  }

//+------------------------------------------------------------------+
//| Main calculation                                                 |
//+------------------------------------------------------------------+
void Update()
  {
   int    nB = 0, nS = 0, noSL = 0, noTP = 0;
   double bLots = 0, bPx = 0, sLots = 0, sPx = 0;
   double costs = 0;      // swap + commission (entry + estimated exit)
   double floatPL = 0;    // profit + swap + entry commission
   double slMoney = 0, tpMoney = 0;

   int total = PositionsTotal();
   for(int i = total - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0)
         continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if(InpMagic >= 0 && PositionGetInteger(POSITION_MAGIC) != InpMagic)
         continue;

      long   type = PositionGetInteger(POSITION_TYPE);
      double vol  = PositionGetDouble(POSITION_VOLUME);
      double op   = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      double pr   = PositionGetDouble(POSITION_PROFIT);
      double sw   = InpIncSwap ? PositionGetDouble(POSITION_SWAP) : 0.0;
      double cm   = 0.0;
      if(InpIncComm)
        {
         double ec = EntryCommission(PositionGetInteger(POSITION_IDENTIFIER));
         cm = InpExitComm ? ec * 2.0 : ec;
         floatPL += ec;
        }
      floatPL += pr + sw;
      double posCost = sw + cm;
      costs += posCost;

      ENUM_ORDER_TYPE ot = (type == POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(type == POSITION_TYPE_BUY)
        {
         nB++;
         bLots += vol;
         bPx   += vol * op;
        }
      else
        {
         nS++;
         sLots += vol;
         sPx   += vol * op;
        }

      double p = 0.0;
      if(sl > 0)
        {
         if(OrderCalcProfit(ot, _Symbol, vol, op, sl, p))
            slMoney += p + posCost;
        }
      else
         noSL++;
      if(tp > 0)
        {
         if(OrderCalcProfit(ot, _Symbol, vol, op, tp, p))
            tpMoney += p + posCost;
        }
      else
         noTP++;
     }

   double today = TodayRealized();
   double k     = MoneyPerPoint1Lot();
   double net   = bLots - sLots;
   double bAvg  = bLots > 0 ? bPx / bLots : 0.0;
   double sAvg  = sLots > 0 ? sPx / sLots : 0.0;
   int    nAll  = nB + nS;

   // Breakeven: k*(net*X - bPx + sPx) + costs = 0  ->  X = (bPx - sPx - costs/k) / net
   double be = 0.0;
   bool   hasBE = (nAll > 0 && MathAbs(net) > 1e-8 && k > 0);
   if(hasBE)
      be = (bPx - sPx - costs / k) / net;
   if(hasBE && be <= 0)
      hasBE = false;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   //---------------- Panel -----------------
   ObjectSetString(0, PFX + "title", OBJPROP_TEXT, "BREAKEVEN PANEL  |  " + _Symbol);
   ObjectSetInteger(0, PFX + "title", OBJPROP_COLOR, CLR_TXT);

   int r = 0;
   SetRow(r++, "BUY",  nB > 0 ? IntegerToString(nB) + " pos | " + DoubleToString(bLots, 2) + " lot | Avg " + Px(bAvg) : "-", nB > 0 ? InpBuyClr : CLR_MUTE);
   SetRow(r++, "SELL", nS > 0 ? IntegerToString(nS) + " pos | " + DoubleToString(sLots, 2) + " lot | Avg " + Px(sAvg) : "-", nS > 0 ? InpSellClr : CLR_MUTE);

   string netTxt = "-";
   if(nAll > 0)
      netTxt = MathAbs(net) < 1e-8 ? "0.00 lot  (fully hedged)" : DoubleToString(MathAbs(net), 2) + " lot " + (net > 0 ? "LONG" : "SHORT");
   SetRow(r++, "Net Position", netTxt, CLR_TXT);

   string beTxt = "-";
   color  beClr = CLR_MUTE;
   if(nAll > 0 && !hasBE)
      beTxt = MathAbs(net) < 1e-8 ? "Locked - BE nahi (hedged)" : "N/A";
   if(hasBE)
     {
      double ref  = net > 0 ? bid : ask;
      double dist = (net > 0 ? ref - be : be - ref) / _Point;
      beTxt = Px(be) + "  (" + (dist >= 0 ? "+" : "") + DoubleToString(dist, 0) + " pts)";
      beClr = InpBEClr;
     }
   SetRow(r++, "Breakeven", beTxt, beClr);
   SetRow(r++, "$ per 1.00 move", nAll > 0 ? Money(k * MathAbs(net), false) : "-", CLR_TXT);

   SetRow(r++, "Floating P/L", nAll > 0 ? Money(floatPL) : "-", PnlClr(floatPL));
   SetRow(r++, "Costs (swap+comm)", nAll > 0 ? Money(costs) : "-", PnlClr(costs));

   string slTxt = "-";
   if(nAll > 0)
      slTxt = (nAll - noSL > 0 ? Money(slMoney) : "no SL") + (noSL > 0 ? "   !! " + IntegerToString(noSL) + " pos without SL" : "");
   SetRow(r++, "If all SL hit", slTxt, noSL > 0 ? CLR_DN : PnlClr(slMoney));

   string tpTxt = "-";
   if(nAll > 0)
      tpTxt = (nAll - noTP > 0 ? Money(tpMoney) : "no TP") + (noTP > 0 ? "   (" + IntegerToString(noTP) + " pos without TP)" : "");
   SetRow(r++, "If all TP hit", tpTxt, nAll - noTP > 0 ? PnlClr(tpMoney) : CLR_MUTE);

   string rrTxt = "-";
   if(nAll > 0 && noSL == 0 && noTP == 0 && slMoney < 0 && tpMoney > 0)
      rrTxt = "1 : " + DoubleToString(tpMoney / MathAbs(slMoney), 2);
   SetRow(r++, "Risk : Reward", rrTxt, CLR_TXT);

   SetRow(r++, "Today realized", Money(today), PnlClr(today));

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double ml  = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   SetRow(r++, "Bal | Eq | ML", Money(bal, false) + " | " + Money(eq, false) + (ml > 0 ? " | " + DoubleToString(ml, 0) + "%" : ""), CLR_TXT);

   //---------------- Lines -----------------
   SetLine("buy",  nB > 0, bAvg, InpBuyClr,  "BUY Avg " + Px(bAvg) + "  (" + DoubleToString(bLots, 2) + " lot)");
   SetLine("sell", nS > 0, sAvg, InpSellClr, "SELL Avg " + Px(sAvg) + "  (" + DoubleToString(sLots, 2) + " lot)");
   SetLine("be",   hasBE, be, InpBEClr, "BREAKEVEN " + Px(be) + "  | Float " + Money(floatPL));

   ChartRedraw();
  }
//+------------------------------------------------------------------+
