//+------------------------------------------------------------------+
//|                                        BE_Basket_Manager_EA.mq5  |
//|  One-tap SL / TP / Breakeven manager + $ panel  (MT5 EA)          |
//+------------------------------------------------------------------+
//  KYA KARTA HAI:
//   - Chart ke symbol ki open positions ko ek "basket" maanta hai
//     (Magic filter optional; default = sab, manual trades bhi)
//   - Panel: BUY/SELL weighted average entry, NET BREAKEVEN, floating P/L,
//     "If all SL hit" $, "If all TP hit" $, R:R, today realized, Bal/Eq/ML
//   - Chart lines: BUY Avg, SELL Avg, BREAKEVEN
//   - ONE-TAP BUTTONS (saari positions par ek saath):
//       SET SL    : poori basket ka SL ek level par
//       SET TP    : poori basket ka TP ek level par
//       SL -> BE  : SL breakeven par (profit mein ho tab) - risk free
//       QUICK TP +2 .. +10 : TP = Breakeven + utna price (Sell: BE - price)
//       QUICK SL -2 .. -10 : SL = Breakeven - utna price (Sell: BE + price)
//       LOCK +2 / +4 / +6 / +8 / +10 : SL = Breakeven + utna PRICE move
//                   (Buy: BE + 2.00, Sell: BE - 2.00). Gold mein 2.00 move
//                   = 0.10 lot par ~$20 lock. Values input se badal sakte ho.
//       TP -> BE  : TP breakeven par (loss mein ho tab) - price wapas BE
//                   par aate hi sab 0 P/L par band (DCA recovery exit)
//       REMOVE SL / REMOVE TP
//       CLOSE 25% / 50% / 75% / 100% : saari positions ka utna hissa
//                   market price par band (partial close)
//       CLOSE BUY      : chart symbol ki saari Buy band
//       CLOSE SELL     : chart symbol ki saari Sell band
//       CLOSE PROFIT   : chart symbol ki sirf profit wali (profit + swap > 0)
//       CLOSE <SYMBOL> : chart ka symbol (XAUUSD / BTCUSD / jo bhi) - sab band
//       CLOSE ALL      : poore account ki SAARI positions, har symbol
//                        (Magic filter laga ho to sirf us magic ki)
//       100%, CLOSE <SYMBOL>, CLOSE ALL par default Yes/No confirm aata hai.
//   - SL/TP value 2 tarah se de sakte ho (Mode button se toggle):
//       Price mode (DEFAULT): seedha price level likho (e.g. 2650.50)
//       $ mode    : "SL 100" = poori basket max -$100 par band,
//                   "TP 200" = poori basket +$200 par band
//                   (breakeven se, swap + commission shamil)
//
//  PARTIAL CLOSE ka hisaab:
//   - Poori basket ke total lot ka X% band hota hai, har position se
//     barabar hissa (broker ke lot step / min lot ke hisaab se round DOWN).
//   - Rounding ke baad jo kami bache, wo sabse zyada profit wali position
//     se poori ki jaati hai. Jaise 3 x 0.01 lot par 50% = 0.01 lot band
//     (0.015 possible nahi, min lot 0.01).
//   - Koi position min lot se chhoti nahi bachti.
//   - Buy + Sell dono khule hon to dono side se X% band hota hai.
//   - 100% = sab band. Iske liye default Yes/No confirm aata hai
//     (InpConfirmCloseAll = false karke band kar sakte ho).
//
//  ONE-TAP ENTRY (OPEN):
//   - "Lot" box = HAR leg ka lot, "Legs" box = kitni positions khulengi.
//     Misaal: Lot 1.00, Legs 10 -> 10 positions x 1.00 = 10.00 lot TOTAL.
//   - BUY / SELL button = sab legs turant market price par (bina SL/TP).
//     Uske baad QUICK SL / QUICK TP / SET SL se SL-TP lagao.
//   - Safety: Max legs, Max total lot, Max spread, free margin check -
//     inme se koi fail ho to EA ek bhi order nahi bhejta.
//   - Entries magic = InpEntryMagic (default 0 = manual jaisi), isliye panel
//     inhe baaki manual trades ke saath ek basket mein ginta hai.
//
//  KYA NAHI KARTA: koi automatic logic nahi - khud se trade nahi kholta,
//  khud se band nahi karta. Sab kuch sirf aapke button dabane par hota hai.
//
//  BUY + SELL dono khule (hedge) hon to:
//   Ek hi level L par Buy-side aur Sell-side dono band hon, isliye:
//   L price ke NEECHE ho -> Buys ka SL = L, Sells ka TP = L
//   L price ke UPAR  ho -> Buys ka TP = L, Sells ka SL = L
//   (net lot ke hisaab se basket ka total P/L wahi aata hai jo aapne maanga)
//   Fully hedged (net lot = 0) par level calculate nahi ho sakta - button
//   mana kar dega.
//
//  NOTE: MT5 MOBILE APP par EA nahi chalta. Yeh sirf MT5 desktop
//  (Windows / Mac) ya VPS par chalega. Mobile se manage karna ho to EA
//  VPS par chalne do - lekin buttons desktop chart par hi dabenge.
//
//  INSTALL: MQL5/Experts mein rakho -> MetaEditor F7 -> chart par drag ->
//  "Allow Algo Trading" ON + toolbar mein Algo Trading button ON.
//+------------------------------------------------------------------+
#property copyright "Educational"
#property version   "1.00"
#property description "One-tap basket entry (lot x legs), SL/TP/Breakeven manager with $ panel. Acts only on button taps."

#include <Trade/Trade.mqh>
CTrade trade;

//--------------------------------------------------------------------
input group "Filter"
input long   InpMagic        = -1;     // Magic (-1 = sab: manual + saare EA)

input group "Buttons"
input string InpDefSL        = "";     // Default SL box value (khaali)
input string InpDefTP        = "";     // Default TP box value (khaali)
input bool   InpStartDollar  = false;  // Start in $ mode (false = Price mode)
input double InpBEOffset     = 0.0;    // SL->BE offset (PRICE me, profit side; 0 = exact BE)
input string InpTPSteps      = "2,4,6,8,10"; // QUICK TP buttons: TP = BE + price (max 5, "" = band)
input string InpSLSteps      = "2,4,6,8,10"; // QUICK SL buttons: SL = BE - price (max 5, "" = band)
input string InpLockSteps    = "2,4,6,8,10"; // LOCK buttons: SL = BE + price (max 5, "" = band)
input bool   InpConfirm      = false;  // Har button par Yes/No confirm poochho
input bool   InpConfirmCloseAll = true; // 100% / CLOSE SYMBOL / CLOSE ALL par Yes/No confirm
input int    InpDeviation    = 30;     // Deviation (points)

input group "One-tap Entry"
input bool   InpEntryOn      = true;   // BUY / SELL entry buttons dikhao
input string InpDefLot       = "0.01"; // Default Lot box (HAR leg ka lot)
input string InpDefLegs      = "1";    // Default Legs box (kitni positions)
input int    InpMaxLegs      = 20;     // Max legs ek tap mein
input double InpMaxTotalLots = 10.0;   // Max TOTAL lot ek tap mein (0 = no limit)
input int    InpMaxSpreadPts = 0;      // Max spread (points) entry ke liye (0 = off)
input long   InpEntryMagic   = 0;      // Entry magic (0 = manual jaisa)
input string InpEntryComment = "BEM";  // Order comment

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
input bool   InpStartMin     = false;  // Panel minimized start ho
input bool   InpTwoCol       = true;   // 2 column panel (numbers left, buttons right - kam height)

input group "Chart Lines"
input bool   InpShowLines    = true;              // Lines dikhao
input color  InpBuyClr       = clrDodgerBlue;     // BUY Avg line
input color  InpSellClr      = clrOrangeRed;      // SELL Avg line
input color  InpBEClr        = clrDarkGoldenrod;  // Breakeven line

//--------------------------------------------------------------------
#define PFX   "BEM_"
#define ROWS  11

color  CLR_BG    = clrWhite;
color  CLR_BRD   = C'209,212,220';
color  CLR_TXT   = C'19,23,34';
color  CLR_MUTE  = C'120,123,134';
color  CLR_UP    = C'8,153,129';
color  CLR_DN    = C'242,54,69';
color  CLR_BTN   = C'240,243,250';
color  CLR_BLUE  = C'41,98,255';
string gCur      = "$";
bool   gDollar   = true;
string gMsg      = "Ready";
color  gMsgClr   = C'120,123,134';
bool   gMin      = false;   // panel minimized?
int    gFullH    = 0;       // panel ki poori height
int    gFullW    = 0;       // panel ki poori width
double gLock[5];            // LOCK button values (price)
int    gLockN    = 0;
double gTPq[5];             // QUICK TP values
int    gTPqN     = 0;
double gSLq[5];             // QUICK SL values
int    gSLqN     = 0;
string gLastBtn  = "";      // double-tap guard
ulong  gLastBtnMs = 0;
string gSym      = "";      // pichhla chart symbol (TF change par boxes bachao)
long   gCId[];              // entry commission cache: position id
double gCVol[];             //   volume jab cache bana
double gCVal[];             //   commission

struct Basket
  {
   int    nB, nS, noSL, noTP;
   double bLots, bPx, sLots, sPx;
   double costs, floatPL, slMoney, tpMoney;
   double k, net, be;
   bool   hasBE;
  };

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpRefreshMs < 100 || InpWidth < 300 || InpFont < 6 || InpBEOffset < 0 || InpMaxLegs < 1)
     {
      Print("BE Manager: Refresh >= 100 ms, Width >= 300, Font >= 6, BE offset >= 0, Max legs >= 1 rakho.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   string ac = AccountInfoString(ACCOUNT_CURRENCY);
   gCur    = (ac == "USD" || ac == "USC" || ac == "") ? "$" : ac + " ";
   bool tfChange = (_UninitReason == REASON_CHARTCHANGE && gSym != "");
   if(!tfChange)
     {
      gDollar = InpStartDollar;
      gMin    = InpStartMin;
     }
   gLockN = ParseSteps(InpLockSteps, gLock);
   gTPqN  = ParseSteps(InpTPSteps, gTPq);
   gSLqN  = ParseSteps(InpSLSteps, gSLq);
   trade.SetDeviationInPoints(InpDeviation);
   trade.SetTypeFillingBySymbol(_Symbol);
   BuildPanel();
   // Symbol badla (XAUUSD -> BTCUSD) to purane SL/TP price box saaf - galat level na lage
   if(gSym != "" && gSym != _Symbol)
     {
      ObjectSetString(0, PFX + "eSL", OBJPROP_TEXT, InpDefSL);
      ObjectSetString(0, PFX + "eTP", OBJPROP_TEXT, InpDefTP);
      ArrayResize(gCId, 0); ArrayResize(gCVol, 0); ArrayResize(gCVal, 0);
     }
   gSym = _Symbol;
   if(InpMagic >= 0 && InpEntryMagic != InpMagic)
      Msg("WARNING: Entry magic " + IntegerToString(InpEntryMagic) + " != filter magic " + IntegerToString(InpMagic)
          + " - BUY/SELL se khuli positions panel mein nahi dikhengi", CLR_DN);
   EventSetMillisecondTimer(InpRefreshMs);
   Update();
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   if(reason == REASON_CHARTCHANGE)
      return;                       // TF / symbol change: panel + typed Lot/Legs/SL/TP bache rahen
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

void OnTick()  { Update(); }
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

void Msg(const string m, const color c)
  {
   gMsg    = m;
   gMsgClr = c;
   Print("BE Manager: ", m);
  }

bool PosMatch()
  {
   if(PositionGetString(POSITION_SYMBOL) != _Symbol)
      return(false);
   if(InpMagic >= 0 && PositionGetInteger(POSITION_MAGIC) != InpMagic)
      return(false);
   return(true);
  }

// Cache: har tick par history select bahut bhaari hai (BTC fast ticks + 20 legs = lag)
double EntryCommission(const long posId, const double vol)
  {
   int n0 = ArraySize(gCId);
   for(int j = 0; j < n0; j++)
      if(gCId[j] == posId && MathAbs(gCVol[j] - vol) < 1e-9)
         return(gCVal[j]);
   double c = EntryCommissionRaw(posId);
   if(n0 > 500)
     {
      ArrayResize(gCId, 0); ArrayResize(gCVol, 0); ArrayResize(gCVal, 0);
      n0 = 0;
     }
   int k = -1;
   for(int j = 0; j < n0; j++)
      if(gCId[j] == posId) { k = j; break; }
   if(k < 0)
     {
      k = n0;
      ArrayResize(gCId, n0 + 1); ArrayResize(gCVol, n0 + 1); ArrayResize(gCVal, n0 + 1);
     }
   gCId[k] = posId; gCVol[k] = vol; gCVal[k] = c;
   return(c);
  }

double EntryCommissionRaw(const long posId)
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

double NormPrice(const double p)
  {
   double ts = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double v  = (ts > 0) ? MathRound(p / ts) * ts : p;
   return(NormalizeDouble(v, _Digits));
  }

//+------------------------------------------------------------------+
//| Basket calculation                                               |
//+------------------------------------------------------------------+
void Calc(Basket &b)
  {
   b.nB = 0; b.nS = 0; b.noSL = 0; b.noTP = 0;
   b.bLots = 0; b.bPx = 0; b.sLots = 0; b.sPx = 0;
   b.costs = 0; b.floatPL = 0; b.slMoney = 0; b.tpMoney = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PosMatch())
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
         double ec = EntryCommission(PositionGetInteger(POSITION_IDENTIFIER), vol);
         cm = InpExitComm ? ec * 2.0 : ec;
         b.floatPL += ec;
        }
      b.floatPL += pr + sw;
      double posCost = sw + cm;
      b.costs += posCost;

      ENUM_ORDER_TYPE ot = (type == POSITION_TYPE_BUY) ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
      if(type == POSITION_TYPE_BUY)
        {
         b.nB++;
         b.bLots += vol;
         b.bPx   += vol * op;
        }
      else
        {
         b.nS++;
         b.sLots += vol;
         b.sPx   += vol * op;
        }
      double p = 0.0;
      if(sl > 0)
        {
         if(OrderCalcProfit(ot, _Symbol, vol, op, sl, p))
            b.slMoney += p + posCost;
        }
      else
         b.noSL++;
      if(tp > 0)
        {
         if(OrderCalcProfit(ot, _Symbol, vol, op, tp, p))
            b.tpMoney += p + posCost;
        }
      else
         b.noTP++;
     }

   b.k   = MoneyPerPoint1Lot();
   b.net = b.bLots - b.sLots;
   b.be  = 0.0;
   // Basket P/L at price X:  k*(net*X - bPx + sPx) + costs = 0
   b.hasBE = (b.nB + b.nS > 0 && MathAbs(b.net) > 1e-8 && b.k > 0);
   if(b.hasBE)
      b.be = (b.bPx - b.sPx - b.costs / b.k) / b.net;
   if(b.hasBE && b.be <= 0)
      b.hasBE = false;
  }

//+------------------------------------------------------------------+
//| Trade actions                                                    |
//+------------------------------------------------------------------+
bool Confirm(const string text)
  {
   if(!InpConfirm || MQLInfoInteger(MQL_TESTER))
      return(true);
   return(MessageBox(text, "BE Basket Manager", MB_YESNO | MB_ICONQUESTION) == IDYES);
  }

// slAction = true  -> level loss side par hona chahiye (SL / SL->BE)
// slAction = false -> level profit side par hona chahiye (TP / TP->BE)
void ApplyLevel(const bool slAction, double L, const string what)
  {
   Basket b;
   Calc(b);
   if(b.nB + b.nS == 0)
     {
      Msg(what + ": koi position nahi", CLR_DN);
      return;
     }
   if(MathAbs(b.net) < 1e-8)
     {
      Msg(what + ": fully hedged (net 0) - level nahi ban sakta", CLR_DN);
      return;
     }
   L = NormPrice(L);
   if(L <= 0)
     {
      Msg(what + ": level galat hai", CLR_DN);
      return;
     }
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   bool longNet = (b.net > 0);
   bool behind  = longNet ? (L < bid) : (L > ask);   // loss side?
   if(slAction && !behind)
     {
      string h = "";
      if(StringFind(what, "LOCK") >= 0 || StringFind(what, "SL -> BE") >= 0)
         h = " - price abhi itna aage nahi gaya";
      else if(StringFind(what, "SL = BE-") >= 0)
         h = " - price pehle hi is level ke paar hai, bada number chuno";
      Msg(what + ": " + Px(L) + " loss side par nahi hai" + h, CLR_DN);
      return;
     }
   if(!slAction && behind)
     {
      string h = "";
      if(StringFind(what, "TP -> BE") >= 0)
         h = " - basket profit mein hai, SL->BE use karo";
      else if(StringFind(what, "TP = BE+") >= 0)
         h = " - price pehle hi is level ke paar hai, bada number ya LOCK use karo";
      Msg(what + ": " + Px(L) + " profit side par nahi hai" + h, CLR_DN);
      return;
     }
   if(!Confirm(what + " @ " + Px(L) + " - saari " + IntegerToString(b.nB + b.nS) + " positions par lagaun?"))
     {
      Msg(what + ": cancel", CLR_MUTE);
      return;
     }

   int    stopsPts = (int)MathMax(SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL), SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL));
   double minDist  = stopsPts * _Point;
   double half     = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE) / 2.0;
   int ok = 0, fail = 0, tooClose = 0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PosMatch())
         continue;
      long   type = PositionGetInteger(POSITION_TYPE);
      double cSL  = PositionGetDouble(POSITION_SL);
      double cTP  = PositionGetDouble(POSITION_TP);
      double nSL  = cSL, nTP = cTP;
      if(type == POSITION_TYPE_BUY)
        {
         if(L < bid)
           {
            if(bid - L < minDist) { tooClose++; continue; }
            nSL = L;
           }
         else
           {
            if(L - bid < minDist) { tooClose++; continue; }
            nTP = L;
           }
        }
      else
        {
         if(L > ask)
           {
            if(L - ask < minDist) { tooClose++; continue; }
            nSL = L;
           }
         else
           {
            if(ask - L < minDist) { tooClose++; continue; }
            nTP = L;
           }
        }
      if(MathAbs(nSL - cSL) < half && MathAbs(nTP - cTP) < half)
        {
         ok++;
         continue;
        }
      if(trade.PositionModify(tk, nSL, nTP) && trade.ResultRetcode() == TRADE_RETCODE_DONE)
         ok++;
      else
        {
         fail++;
         Print("BE Manager: #", tk, " modify fail: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
        }
     }
   string m = what + " @ " + Px(L) + ": " + IntegerToString(ok) + " ok";
   if(fail > 0)
      m += ", " + IntegerToString(fail) + " fail";
   if(tooClose > 0)
      m += ", " + IntegerToString(tooClose) + " price ke bahut paas (stops level)";
   Msg(m, fail + tooClose > 0 ? CLR_DN : CLR_UP);
  }

void RemoveField(const bool removeSL)
  {
   string what = removeSL ? "REMOVE SL" : "REMOVE TP";
   if(!Confirm(what + " - saari positions se hata dun?"))
     {
      Msg(what + ": cancel", CLR_MUTE);
      return;
     }
   int ok = 0, fail = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || !PosMatch())
         continue;
      double cSL = PositionGetDouble(POSITION_SL);
      double cTP = PositionGetDouble(POSITION_TP);
      if((removeSL && cSL == 0) || (!removeSL && cTP == 0))
         continue;
      if(trade.PositionModify(tk, removeSL ? 0.0 : cSL, removeSL ? cTP : 0.0) && trade.ResultRetcode() == TRADE_RETCODE_DONE)
         ok++;
      else
        {
         fail++;
         Print("BE Manager: #", tk, " modify fail: ", trade.ResultRetcode(), " ", trade.ResultRetcodeDescription());
        }
     }
   Msg(what + ": " + IntegerToString(ok) + " ok" + (fail > 0 ? ", " + IntegerToString(fail) + " fail" : ""), fail > 0 ? CLR_DN : CLR_UP);
  }

//+------------------------------------------------------------------+
//| Partial close: basket ke total lot ka pct (0.25 .. 1.0)          |
//+------------------------------------------------------------------+
int VolDigits(const double step)
  {
   int    d = 0;
   double s = step;
   while(s < 1.0 - 1e-9 && d < 8)
     {
      s *= 10.0;
      d++;
     }
   return(d);
  }

void PartialClose(const double pct)
  {
   string what = (pct >= 0.999) ? "CLOSE 100%" : "CLOSE " + IntegerToString((int)MathRound(pct * 100)) + "%";
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minV = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(step <= 0)
      step = 0.01;
   int minS = (int)MathMax(1, MathRound(minV / step));
   int vd   = VolDigits(step);

   ulong  tk[];
   int    n[], c[];
   double pf[];
   int    cnt = 0, totalS = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0 || !PosMatch())
         continue;
      ArrayResize(tk, cnt + 1);
      ArrayResize(n, cnt + 1);
      ArrayResize(c, cnt + 1);
      ArrayResize(pf, cnt + 1);
      tk[cnt] = t;
      n[cnt]  = (int)MathRound(PositionGetDouble(POSITION_VOLUME) / step);
      pf[cnt] = PositionGetDouble(POSITION_PROFIT);
      c[cnt]  = 0;
      totalS += n[cnt];
      cnt++;
     }
   if(cnt == 0)
     {
      Msg(what + ": koi position nahi", CLR_DN);
      return;
     }

   // Sort by profit (zyada profit pehle) - rounding ki kami inse poori hogi
   for(int a = 0; a < cnt - 1; a++)
      for(int b2 = a + 1; b2 < cnt; b2++)
         if(pf[b2] > pf[a])
           {
            ulong  tt = tk[a]; tk[a] = tk[b2]; tk[b2] = tt;
            int    tn = n[a];  n[a]  = n[b2];  n[b2]  = tn;
            double tp = pf[a]; pf[a] = pf[b2]; pf[b2] = tp;
           }

   int target = 0;
   if(pct >= 0.999)
     {
      for(int i = 0; i < cnt; i++)
         c[i] = n[i];
      target = totalS;
     }
   else
     {
      target = (int)MathFloor(totalS * pct + 1e-9);
      int sum = 0;
      for(int i = 0; i < cnt; i++)
        {
         int ci = (int)MathFloor(n[i] * pct + 1e-9);
         if(ci > 0 && ci < minS)
            ci = 0;
         if(n[i] - ci > 0 && n[i] - ci < minS)
            ci = n[i] - minS;
         if(ci < minS)
            ci = 0;
         c[i] = ci;
         sum += ci;
        }
      for(int i = 0; i < cnt && sum < target; i++)
        {
         while(sum < target)
           {
            int inc = (c[i] == 0) ? minS : 1;
            int rest = n[i] - (c[i] + inc);
            if(c[i] + inc > n[i] || inc > target - sum || (rest > 0 && rest < minS))
               break;
            c[i] += inc;
            sum  += inc;
           }
        }
      target = sum;
     }

   if(target <= 0)
     {
      Msg(what + ": lot bahut chhota (min lot " + DoubleToString(minV, vd) + ") - band nahi ho sakta", CLR_DN);
      return;
     }
   string lotTxt = DoubleToString(target * step, vd);
   bool needConfirm = (pct >= 0.999) ? (InpConfirmCloseAll || InpConfirm) : InpConfirm;
   if(needConfirm && !MQLInfoInteger(MQL_TESTER))
     {
      if(MessageBox(what + ": " + lotTxt + " lot (total " + DoubleToString(totalS * step, vd) + ") band karun?", "BE Basket Manager", MB_YESNO | MB_ICONQUESTION) != IDYES)
        {
         Msg(what + ": cancel", CLR_MUTE);
         return;
        }
     }

   int ok = 0, fail = 0;
   double done = 0;
   for(int i = 0; i < cnt; i++)
     {
      if(c[i] <= 0)
         continue;
      double v = NormalizeDouble(c[i] * step, vd);
      bool sent = (c[i] >= n[i]) ? trade.PositionClose(tk[i]) : trade.PositionClosePartial(tk[i], v);
      uint rc = trade.ResultRetcode();
      if(sent && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL))
        {
         ok++;
         done += v;
        }
      else
        {
         fail++;
         Print("BE Manager: #", tk[i], " close fail: ", rc, " ", trade.ResultRetcodeDescription());
        }
     }
   Msg(what + ": " + DoubleToString(done, vd) + " lot band (" + IntegerToString(ok) + " ok" + (fail > 0 ? ", " + IntegerToString(fail) + " fail" : "") + ")", fail > 0 ? CLR_DN : CLR_UP);
  }

//+------------------------------------------------------------------+
//| Close groups                                                     |
//| mode 0 = BUY, 1 = SELL, 2 = PROFIT, 3 = chart SYMBOL (sab),      |
//| mode 4 = ALL symbols (poora account)                             |
//+------------------------------------------------------------------+
void CloseGroup(const int mode)
  {
   string what = (mode == 0) ? "CLOSE BUY" : (mode == 1) ? "CLOSE SELL" : (mode == 2) ? "CLOSE PROFIT"
               : (mode == 3) ? "CLOSE " + _Symbol : "CLOSE ALL (all symbols)";
   ulong  tk[];
   string sy[];
   int    cnt  = 0;
   double lots = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong t = PositionGetTicket(i);
      if(t == 0)
         continue;
      if(mode <= 3)
        {
         if(!PosMatch())
            continue;
        }
      else
         if(InpMagic >= 0 && PositionGetInteger(POSITION_MAGIC) != InpMagic)
            continue;
      long type = PositionGetInteger(POSITION_TYPE);
      if(mode == 0 && type != POSITION_TYPE_BUY)
         continue;
      if(mode == 1 && type != POSITION_TYPE_SELL)
         continue;
      if(mode == 2 && PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP) <= 0.0)
         continue;
      ArrayResize(tk, cnt + 1);
      ArrayResize(sy, cnt + 1);
      tk[cnt] = t;
      sy[cnt] = PositionGetString(POSITION_SYMBOL);
      lots   += PositionGetDouble(POSITION_VOLUME);
      cnt++;
     }
   if(cnt == 0)
     {
      Msg(what + ": koi position nahi", CLR_MUTE);
      return;
     }
   bool needConfirm = (mode >= 3) ? (InpConfirmCloseAll || InpConfirm) : InpConfirm;
   if(needConfirm && !MQLInfoInteger(MQL_TESTER))
     {
      if(MessageBox(what + ": " + IntegerToString(cnt) + " positions (" + DoubleToString(lots, 2) + " lot) band karun?",
                    "BE Basket Manager", MB_YESNO | MB_ICONQUESTION) != IDYES)
        {
         Msg(what + ": cancel", CLR_MUTE);
         return;
        }
     }
   int ok = 0, fail = 0;
   for(int i = 0; i < cnt; i++)
     {
      trade.SetTypeFillingBySymbol(sy[i]);          // doosre symbol ka filling mode alag ho sakta hai
      bool sent = trade.PositionClose(tk[i]);
      uint rc   = trade.ResultRetcode();
      if(sent && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL))
         ok++;
      else
        {
         fail++;
         Print("BE Manager: #", tk[i], " ", sy[i], " close fail: ", rc, " ", trade.ResultRetcodeDescription());
        }
     }
   trade.SetTypeFillingBySymbol(_Symbol);
   Msg(what + ": " + IntegerToString(ok) + " band" + (fail > 0 ? ", " + IntegerToString(fail) + " fail" : ""), fail > 0 ? CLR_DN : CLR_UP);
  }

//+------------------------------------------------------------------+
//| One-tap entry: Legs x Lot                                        |
//+------------------------------------------------------------------+
void OpenLegs(const bool isBuy)
  {
   string side = isBuy ? "BUY" : "SELL";
   if(!MQLInfoInteger(MQL_TRADE_ALLOWED) || !TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
     {
      Msg(side + ": Algo Trading OFF hai - toolbar / EA settings mein ON karo", CLR_DN);
      return;
     }
   double lot  = EditValue(PFX + "eLot");
   int    legs = (int)MathRound(EditValue(PFX + "eLegs"));
   if(lot <= 0 || legs < 1)
     {
      Msg(side + ": Lot aur Legs box mein sahi number likho", CLR_DN);
      return;
     }
   if(legs > InpMaxLegs)
     {
      Msg(side + ": Legs " + IntegerToString(legs) + " > max " + IntegerToString(InpMaxLegs) + " (input InpMaxLegs)", CLR_DN);
      return;
     }
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double minV = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxV = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(step <= 0)
      step = 0.01;
   int    vd   = VolDigits(step);
   double lotN = NormalizeDouble(MathFloor(lot / step + 1e-9) * step, vd);
   if(lotN < minV)
     {
      Msg(side + ": lot " + DoubleToString(lot, vd) + " broker ke min " + DoubleToString(minV, vd) + " se kam", CLR_DN);
      return;
     }
   if(maxV > 0 && lotN > maxV)
     {
      Msg(side + ": ek order max " + DoubleToString(maxV, vd) + " lot (broker limit) - Legs badhao, Lot ghatao", CLR_DN);
      return;
     }
   double total = lotN * legs;
   if(InpMaxTotalLots > 0 && total > InpMaxTotalLots + 1e-9)
     {
      Msg(side + ": total " + DoubleToString(total, vd) + " lot > max " + DoubleToString(InpMaxTotalLots, 2) + " (input InpMaxTotalLots)", CLR_DN);
      return;
     }
   long spr = SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if(InpMaxSpreadPts > 0 && spr > InpMaxSpreadPts)
     {
      Msg(side + ": spread " + IntegerToString(spr) + " > max " + IntegerToString(InpMaxSpreadPts) + " pts - entry nahi li", CLR_DN);
      return;
     }
   double price  = isBuy ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double margin = 0.0;
   ENUM_ORDER_TYPE ot = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(OrderCalcMargin(ot, _Symbol, total, price, margin) && margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE))
     {
      Msg(side + ": margin kam - chahiye " + Money(margin, false) + ", free " + Money(AccountInfoDouble(ACCOUNT_MARGIN_FREE), false), CLR_DN);
      return;
     }
   string what = side + " " + IntegerToString(legs) + " x " + DoubleToString(lotN, vd) + " = " + DoubleToString(total, vd) + " lot";
   if(!Confirm(what + " kholun?"))
     {
      Msg(what + ": cancel", CLR_MUTE);
      return;
     }
   trade.SetExpertMagicNumber(InpEntryMagic);
   trade.SetTypeFillingBySymbol(_Symbol);
   int ok = 0;
   for(int i = 0; i < legs; i++)
     {
      string cmt  = InpEntryComment + " " + IntegerToString(i + 1) + "/" + IntegerToString(legs);
      bool   sent = isBuy ? trade.Buy(lotN, _Symbol, 0.0, 0.0, 0.0, cmt) : trade.Sell(lotN, _Symbol, 0.0, 0.0, 0.0, cmt);
      uint   rc   = trade.ResultRetcode();
      if(sent && (rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_PLACED || rc == TRADE_RETCODE_DONE_PARTIAL))
         ok++;
      else
        {
         Print("BE Manager: ", side, " leg ", i + 1, " fail: ", rc, " ", trade.ResultRetcodeDescription());
         Msg(what + ": " + IntegerToString(ok) + " khule, leg " + IntegerToString(i + 1) + " fail (" + trade.ResultRetcodeDescription() + ") - baaki roke", CLR_DN);
         return;
        }
     }
   Msg(what + ": " + IntegerToString(ok) + " ok - ab SL/TP lagao", CLR_UP);
  }

double EditValue(const string name)
  {
   string t = ObjectGetString(0, name, OBJPROP_TEXT);
   StringTrimLeft(t);
   StringTrimRight(t);
   StringReplace(t, "$", "");
   StringReplace(t, ",", ".");
   return(StringToDouble(t));
  }

void OnSetLevel(const bool isSL)
  {
   string what = isSL ? "SET SL" : "SET TP";
   double v = EditValue(PFX + (isSL ? "eSL" : "eTP"));
   if(v <= 0)
     {
      Msg(what + ": box mein positive number likho", CLR_DN);
      return;
     }
   if(!gDollar)
     {
      ApplyLevel(isSL, v, what);
      return;
     }
   Basket b;
   Calc(b);
   if(!b.hasBE)
     {
      Msg(what + ": BE nahi hai (koi position nahi / fully hedged)", CLR_DN);
      return;
     }
   // $ mode: basket P/L at L = -v (SL) / +v (TP)
   double L = isSL ? b.be - v / (b.k * b.net) : b.be + v / (b.k * b.net);
   ApplyLevel(isSL, L, what + " " + gCur + DoubleToString(v, 2));
  }

void OnBE(const bool asSL)
  {
   string what = asSL ? "SL -> BE" : "TP -> BE";
   Basket b;
   Calc(b);
   if(!b.hasBE)
     {
      Msg(what + ": BE nahi hai (koi position nahi / fully hedged)", CLR_DN);
      return;
     }
   double L = b.be + (b.net > 0 ? 1.0 : -1.0) * InpBEOffset;
   ApplyLevel(asSL, L, what);
  }

// "2,4,6,8,10" -> arr[], max 5 positive values
int ParseSteps(const string src, double &arr[])
  {
   string parts[];
   int np = StringSplit(src, ',', parts);
   int n  = 0;
   for(int i = 0; i < np && n < 5; i++)
     {
      string t = parts[i];
      StringTrimLeft(t);
      StringTrimRight(t);
      double v = StringToDouble(t);
      if(v > 0)
         arr[n++] = v;
     }
   return(n);
  }

// QUICK TP / SL: level = BE +/- X price
void OnQuick(const bool isTP, const int idx)
  {
   int n = isTP ? gTPqN : gSLqN;
   if(idx < 0 || idx >= n)
      return;
   double x = isTP ? gTPq[idx] : gSLq[idx];
   string what = isTP ? "TP = BE+" + LockTxt(x) : "SL = BE-" + LockTxt(x);
   Basket b;
   Calc(b);
   if(!b.hasBE)
     {
      Msg(what + ": BE nahi hai (koi position nahi / fully hedged)", CLR_DN);
      return;
     }
   double dir  = (b.net > 0 ? 1.0 : -1.0);
   double L    = isTP ? b.be + dir * x : b.be - dir * x;
   double amt  = b.k * MathAbs(b.net) * x;
   ApplyLevel(!isTP, L, what + " (~" + Money(isTP ? amt : -amt) + ")");
  }

string LockTxt(const double v)
  {
   return(MathAbs(v - MathRound(v)) < 1e-9 ? IntegerToString((int)MathRound(v)) : DoubleToString(v, 2));
  }

// LOCK: SL = BE + X price (Buy) / BE - X (Sell). Utna profit pakka.
void OnLock(const int idx)
  {
   if(idx < 0 || idx >= gLockN)
      return;
   Basket b;
   Calc(b);
   string what = "LOCK BE+" + LockTxt(gLock[idx]);
   if(!b.hasBE)
     {
      Msg(what + ": BE nahi hai (koi position nahi / fully hedged)", CLR_DN);
      return;
     }
   double L    = b.be + (b.net > 0 ? 1.0 : -1.0) * gLock[idx];
   double lock = b.k * MathAbs(b.net) * gLock[idx];
   ApplyLevel(true, L, what + " (~" + Money(lock) + ")");
  }

//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK || StringFind(sparam, PFX + "b") != 0)
      return;
   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   // Double-tap guard: wahi trade button 0.8 sec ke andar dobara = ignore
   // (galti se double click par 10 ki jagah 20 legs na khulein)
   bool tradeBtn = (sparam != PFX + "bMin" && sparam != PFX + "bMode");
   if(tradeBtn && sparam == gLastBtn && GetTickCount64() - gLastBtnMs < 800)
     {
      Msg("Double tap ignore kiya (0.8 sec ruk ke dobara dabao)", CLR_MUTE);
      Update();
      return;
     }
   if(sparam == PFX + "bMin")
     {
      gMin = !gMin;
      ApplyMin();
     }
   else if(sparam == PFX + "bMode")
     {
      gDollar = !gDollar;
      ObjectSetString(0, PFX + "bMode", OBJPROP_TEXT, gDollar ? "Mode: $" : "Mode: Price");
      Msg(gDollar ? "Mode: $ (box = dollars)" : "Mode: Price (box = price level)", CLR_BLUE);
     }
   else if(sparam == PFX + "bBuy")   OpenLegs(true);
   else if(sparam == PFX + "bSell")  OpenLegs(false);
   else if(sparam == PFX + "bSetSL") OnSetLevel(true);
   else if(sparam == PFX + "bSetTP") OnSetLevel(false);
   else if(sparam == PFX + "bSLBE")  OnBE(true);
   else if(sparam == PFX + "bTPBE")  OnBE(false);
   else if(StringFind(sparam, PFX + "bQT") == 0)
      OnQuick(true, (int)StringToInteger(StringSubstr(sparam, StringLen(PFX) + 3)));
   else if(StringFind(sparam, PFX + "bQS") == 0)
      OnQuick(false, (int)StringToInteger(StringSubstr(sparam, StringLen(PFX) + 3)));
   else if(StringFind(sparam, PFX + "bLk") == 0)
      OnLock((int)StringToInteger(StringSubstr(sparam, StringLen(PFX) + 3)));
   else if(sparam == PFX + "bRmSL")  RemoveField(true);
   else if(sparam == PFX + "bRmTP")  RemoveField(false);
   else if(sparam == PFX + "bC25")   PartialClose(0.25);
   else if(sparam == PFX + "bC50")   PartialClose(0.50);
   else if(sparam == PFX + "bC75")   PartialClose(0.75);
   else if(sparam == PFX + "bC100")  PartialClose(1.00);
   else if(sparam == PFX + "bCB")    CloseGroup(0);
   else if(sparam == PFX + "bCS")    CloseGroup(1);
   else if(sparam == PFX + "bCP")    CloseGroup(2);
   else if(sparam == PFX + "bCSym")  CloseGroup(3);
   else if(sparam == PFX + "bCAll")  CloseGroup(4);
   if(tradeBtn)
     {
      gLastBtn   = sparam;
      gLastBtnMs = GetTickCount64();   // action KHATAM hone ke baad ka time
     }
   Update();
  }

//+------------------------------------------------------------------+
//| Panel objects                                                    |
//+------------------------------------------------------------------+
int RowH() { return(InpFont * 2 + 6); }
int BtnH() { return(RowH() + 6); }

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
   ObjectSetString(0, name, OBJPROP_TEXT, " ");
  }

void MakeButton(const string name, const int x, const int y, const int w, const string txt, const color bg, const color fg)
  {
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, BtnH());
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, InpFont);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, fg);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, CLR_BRD);
   ObjectSetInteger(0, name, OBJPROP_STATE, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

void MakeEdit(const string name, const int x, const int y, const int w, const string txt)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_EDIT, 0, 0, 0);
      ObjectSetString(0, name, OBJPROP_TEXT, txt);
     }
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, BtnH());
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, InpFont);
   ObjectSetInteger(0, name, OBJPROP_ALIGN, ALIGN_CENTER);
   ObjectSetInteger(0, name, OBJPROP_READONLY, false);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_COLOR, CLR_TXT);
   ObjectSetInteger(0, name, OBJPROP_BORDER_COLOR, CLR_BLUE);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

void BuildPanel()
  {
   int rowsH  = RowH() * (ROWS + 1) + 8;
   int extra  = (gLockN > 0 ? 1 : 0) + (gTPqN > 0 ? 1 : 0) + (gSLqN > 0 ? 1 : 0);
   int ent    = InpEntryOn ? 1 : 0;
   int ctrlH  = (BtnH() + 6) * (8 + extra + 2 * ent) + RowH() * (3 + extra + ent) + 18;
   gFullW     = InpTwoCol ? InpWidth * 2 : InpWidth;
   string bg  = PFX + "bg";
   if(ObjectFind(0, bg) < 0)
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, InpX);
   ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, InpY);
   ObjectSetInteger(0, bg, OBJPROP_XSIZE, gFullW);
   gFullH = InpTwoCol ? MathMax(rowsH, RowH() + 8 + ctrlH) : rowsH + ctrlH;
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, gFullH);
   ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, CLR_BG);
   ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, bg, OBJPROP_COLOR, CLR_BRD);
   ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, bg, OBJPROP_HIDDEN, true);

   MakeLabel(PFX + "title", InpX + 10, InpY + 6, InpFont + 1, true);
   MakeButton(PFX + "bMin", InpX + InpWidth - 32, InpY + 4, 26, gMin ? "+" : "-", CLR_BTN, CLR_TXT);
   ObjectSetInteger(0, PFX + "bMin", OBJPROP_YSIZE, RowH());
   int keyW = (int)(InpWidth * 0.40);
   for(int r = 0; r < ROWS; r++)
     {
      int y = InpY + 8 + RowH() * (r + 1);
      MakeLabel(PFX + "k" + IntegerToString(r), InpX + 10, y, InpFont, false);
      MakeLabel(PFX + "v" + IntegerToString(r), InpX + 10 + keyW, y, InpFont, true);
     }

   // ---- Controls ----
   int x0   = InpX + (InpTwoCol ? InpWidth : 0) + 10;
   int full = InpWidth - 20;
   int half = (full - 6) / 2;
   int y    = InpTwoCol ? InpY + RowH() + 8 : InpY + rowsH;
   if(InpEntryOn)
     {
      MakeLabel(PFX + "lOpen", x0, y + 2, InpFont - 1, true);
      ObjectSetInteger(0, PFX + "lOpen", OBJPROP_COLOR, CLR_MUTE);
      y += RowH();
      int lw2 = 36;
      int ew  = (full - 2 * lw2 - 12) / 2;
      MakeLabel(PFX + "lLot", x0, y + 4, InpFont, true);
      ObjectSetString(0, PFX + "lLot", OBJPROP_TEXT, "Lot");
      MakeEdit(PFX + "eLot", x0 + lw2, y, ew, InpDefLot);
      MakeLabel(PFX + "lLegs", x0 + lw2 + ew + 12, y + 4, InpFont, true);
      ObjectSetString(0, PFX + "lLegs", OBJPROP_TEXT, "Legs");
      MakeEdit(PFX + "eLegs", x0 + 2 * lw2 + ew + 12, y, ew, InpDefLegs);
      y += BtnH() + 6;
      MakeButton(PFX + "bBuy",  x0,            y, half, "BUY",  InpBuyClr,  clrWhite);
      MakeButton(PFX + "bSell", x0 + half + 6, y, half, "SELL", InpSellClr, clrWhite);
      y += BtnH() + 6;
     }
   int lblW = 22;
   int modeW = 92;
   int editW = (full - modeW - 6 - 2 * lblW - 6) / 2;

   MakeButton(PFX + "bMode", x0, y, modeW, gDollar ? "Mode: $" : "Mode: Price", CLR_BTN, CLR_BLUE);
   int xs = x0 + modeW + 6;
   MakeLabel(PFX + "lSL", xs, y + 4, InpFont, true);
   ObjectSetString(0, PFX + "lSL", OBJPROP_TEXT, "SL");
   MakeEdit(PFX + "eSL", xs + lblW, y, editW, InpDefSL);
   int xt = xs + lblW + editW + 6;
   MakeLabel(PFX + "lTP", xt, y + 4, InpFont, true);
   ObjectSetString(0, PFX + "lTP", OBJPROP_TEXT, "TP");
   MakeEdit(PFX + "eTP", xt + lblW, y, editW, InpDefTP);

   y += BtnH() + 6;
   MakeButton(PFX + "bSetSL", x0,            y, half, "SET SL (all)", CLR_DN, clrWhite);
   MakeButton(PFX + "bSetTP", x0 + half + 6, y, half, "SET TP (all)", CLR_UP, clrWhite);
   y += BtnH() + 6;
   if(gTPqN > 0)
     {
      MakeLabel(PFX + "lQT", x0, y + 2, InpFont - 1, true);
      ObjectSetString(0, PFX + "lQT", OBJPROP_TEXT, "QUICK TP  (TP = BE + price)");
      ObjectSetInteger(0, PFX + "lQT", OBJPROP_COLOR, CLR_MUTE);
      y += RowH();
      int tw = (full - 6 * (gTPqN - 1)) / gTPqN;
      for(int i = 0; i < gTPqN; i++)
         MakeButton(PFX + "bQT" + IntegerToString(i), x0 + (tw + 6) * i, y, tw, "+" + LockTxt(gTPq[i]), C'230,246,242', CLR_UP);
      y += BtnH() + 6;
     }
   if(gSLqN > 0)
     {
      MakeLabel(PFX + "lQS", x0, y + 2, InpFont - 1, true);
      ObjectSetString(0, PFX + "lQS", OBJPROP_TEXT, "QUICK SL  (SL = BE - price)");
      ObjectSetInteger(0, PFX + "lQS", OBJPROP_COLOR, CLR_MUTE);
      y += RowH();
      int sw = (full - 6 * (gSLqN - 1)) / gSLqN;
      for(int i = 0; i < gSLqN; i++)
         MakeButton(PFX + "bQS" + IntegerToString(i), x0 + (sw + 6) * i, y, sw, "-" + LockTxt(gSLq[i]), C'253,236,238', CLR_DN);
      y += BtnH() + 6;
     }
   MakeButton(PFX + "bSLBE",  x0,            y, half, "SL -> BREAKEVEN", InpBEClr, clrWhite);
   MakeButton(PFX + "bTPBE",  x0 + half + 6, y, half, "TP -> BREAKEVEN", InpBEClr, clrWhite);
   y += BtnH() + 6;
   if(gLockN > 0)
     {
      MakeLabel(PFX + "lLk", x0, y + 2, InpFont - 1, true);
      ObjectSetString(0, PFX + "lLk", OBJPROP_TEXT, "LOCK PROFIT  (SL = BE + price)");
      ObjectSetInteger(0, PFX + "lLk", OBJPROP_COLOR, CLR_MUTE);
      y += RowH();
      int lw = (full - 6 * (gLockN - 1)) / gLockN;
      for(int i = 0; i < gLockN; i++)
         MakeButton(PFX + "bLk" + IntegerToString(i), x0 + (lw + 6) * i, y, lw, "+" + LockTxt(gLock[i]), C'255,248,225', InpBEClr);
      y += BtnH() + 6;
     }
   MakeButton(PFX + "bRmSL",  x0,            y, half, "REMOVE SL", CLR_BTN, CLR_TXT);
   MakeButton(PFX + "bRmTP",  x0 + half + 6, y, half, "REMOVE TP", CLR_BTN, CLR_TXT);
   y += BtnH() + 6;
   MakeLabel(PFX + "lPC", x0, y + 2, InpFont - 1, true);
   ObjectSetString(0, PFX + "lPC", OBJPROP_TEXT, "PARTIAL CLOSE (saari positions)");
   ObjectSetInteger(0, PFX + "lPC", OBJPROP_COLOR, CLR_MUTE);
   y += RowH();
   int q = (full - 18) / 4;
   MakeButton(PFX + "bC25",  x0,               y, q, "25%",  CLR_BTN, CLR_TXT);
   MakeButton(PFX + "bC50",  x0 + (q + 6),     y, q, "50%",  CLR_BTN, CLR_TXT);
   MakeButton(PFX + "bC75",  x0 + (q + 6) * 2, y, q, "75%",  CLR_BTN, CLR_TXT);
   MakeButton(PFX + "bC100", x0 + (q + 6) * 3, y, q, "100%", CLR_DN,  clrWhite);
   y += BtnH() + 6;
   MakeLabel(PFX + "lCG", x0, y + 2, InpFont - 1, true);
   ObjectSetString(0, PFX + "lCG", OBJPROP_TEXT, "CLOSE");
   ObjectSetInteger(0, PFX + "lCG", OBJPROP_COLOR, CLR_MUTE);
   y += RowH();
   MakeButton(PFX + "bCB",   x0,            y, half, "CLOSE BUY",  InpBuyClr,  clrWhite);
   MakeButton(PFX + "bCS",   x0 + half + 6, y, half, "CLOSE SELL", InpSellClr, clrWhite);
   y += BtnH() + 6;
   MakeButton(PFX + "bCP",   x0,            y, half, "CLOSE PROFIT", CLR_UP, clrWhite);
   MakeButton(PFX + "bCSym", x0 + half + 6, y, half, "CLOSE " + _Symbol, CLR_BTN, CLR_DN);
   y += BtnH() + 6;
   MakeButton(PFX + "bCAll", x0,            y, full, "CLOSE ALL POSITIONS (all symbols)", CLR_DN, clrWhite);
   y += BtnH() + 8;
   MakeLabel(PFX + "msg", x0, y, InpFont - 1, false);
   ApplyMin();
  }

// Minimize: sirf title bar (BE + floating P/L) dikhe, baaki panel chhup jaye
void ApplyMin()
  {
   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
     {
      string nm = ObjectName(0, i, -1, -1);
      if(StringFind(nm, PFX) != 0)
         continue;
      if(nm == PFX + "bg" || nm == PFX + "title" || nm == PFX + "bMin"
         || StringFind(nm, PFX + "ln_") == 0 || StringFind(nm, PFX + "lb_") == 0)
         continue;
      ObjectSetInteger(0, nm, OBJPROP_TIMEFRAMES, gMin ? OBJ_NO_PERIODS : OBJ_ALL_PERIODS);
     }
   ObjectSetInteger(0, PFX + "bg", OBJPROP_YSIZE, gMin ? RowH() + 12 : gFullH);
   ObjectSetInteger(0, PFX + "bg", OBJPROP_XSIZE, gMin ? InpWidth : gFullW);
   ObjectSetString(0, PFX + "bMin", OBJPROP_TEXT, gMin ? "+" : "-");
  }

void SetRow(const int r, const string key, const string val, const color vc)
  {
   ObjectSetString(0, PFX + "k" + IntegerToString(r), OBJPROP_TEXT, key == "" ? " " : key);
   ObjectSetInteger(0, PFX + "k" + IntegerToString(r), OBJPROP_COLOR, CLR_MUTE);
   ObjectSetString(0, PFX + "v" + IntegerToString(r), OBJPROP_TEXT, val == "" ? " " : val);
   ObjectSetInteger(0, PFX + "v" + IntegerToString(r), OBJPROP_COLOR, vc);
  }

void SetLine(const string id, const bool show, const double price, const color c, const string txt, const bool below = false)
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
      ObjectSetInteger(0, lb, OBJPROP_ANCHOR, below ? ANCHOR_LEFT_UPPER : ANCHOR_LEFT_LOWER);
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
//| Panel update                                                     |
//+------------------------------------------------------------------+
void Update()
  {
   Basket b;
   Calc(b);
   double today = TodayRealized();
   int    nAll  = b.nB + b.nS;
   double bAvg  = b.bLots > 0 ? b.bPx / b.bLots : 0.0;
   double sAvg  = b.sLots > 0 ? b.sPx / b.sLots : 0.0;
   double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   string ttl = "BASKET MANAGER  |  " + _Symbol;
   if(gMin)
      ttl = _Symbol + (b.hasBE ? "  BE " + Px(b.be) : "") + (nAll > 0 ? "  " + Money(b.floatPL) : "  flat");
   ObjectSetString(0, PFX + "title", OBJPROP_TEXT, ttl);
   ObjectSetInteger(0, PFX + "title", OBJPROP_COLOR, CLR_TXT);

   int r = 0;
   SetRow(r++, "BUY",  b.nB > 0 ? IntegerToString(b.nB) + " pos | " + DoubleToString(b.bLots, 2) + " lot | Avg " + Px(bAvg) : "-", b.nB > 0 ? InpBuyClr : CLR_MUTE);
   SetRow(r++, "SELL", b.nS > 0 ? IntegerToString(b.nS) + " pos | " + DoubleToString(b.sLots, 2) + " lot | Avg " + Px(sAvg) : "-", b.nS > 0 ? InpSellClr : CLR_MUTE);

   string netTxt = "-";
   if(nAll > 0)
      netTxt = MathAbs(b.net) < 1e-8 ? "0.00 lot  (fully hedged)" : DoubleToString(MathAbs(b.net), 2) + " lot " + (b.net > 0 ? "LONG" : "SHORT");
   SetRow(r++, "Net Position", netTxt, CLR_TXT);

   string beTxt = "-";
   color  beClr = CLR_MUTE;
   if(nAll > 0 && !b.hasBE)
      beTxt = MathAbs(b.net) < 1e-8 ? "Locked - BE nahi (hedged)" : "N/A";
   if(b.hasBE)
     {
      double ref  = b.net > 0 ? bid : ask;
      double dist = (b.net > 0 ? ref - b.be : b.be - ref) / _Point;
      beTxt = Px(b.be) + "  (" + (dist >= 0 ? "+" : "") + DoubleToString(dist, 0) + " pts)";
      beClr = InpBEClr;
     }
   SetRow(r++, "Breakeven", beTxt, beClr);
   SetRow(r++, "$ per 1.00 move", nAll > 0 ? Money(b.k * MathAbs(b.net), false) : "-", CLR_TXT);
   SetRow(r++, "Floating P/L", nAll > 0 ? Money(b.floatPL) : "-", PnlClr(b.floatPL));
   SetRow(r++, "Costs (swap+comm)", nAll > 0 ? Money(b.costs) : "-", PnlClr(b.costs));

   string slTxt = "-";
   if(nAll > 0)
      slTxt = (nAll - b.noSL > 0 ? Money(b.slMoney) : "no SL") + (b.noSL > 0 ? "   !! " + IntegerToString(b.noSL) + " pos without SL" : "");
   SetRow(r++, "If all SL hit", slTxt, b.noSL > 0 ? CLR_DN : PnlClr(b.slMoney));

   string tpTxt = "-";
   if(nAll > 0)
      tpTxt = (nAll - b.noTP > 0 ? Money(b.tpMoney) : "no TP") + (b.noTP > 0 ? "   (" + IntegerToString(b.noTP) + " pos without TP)" : "");
   SetRow(r++, "If all TP hit", tpTxt, nAll - b.noTP > 0 ? PnlClr(b.tpMoney) : CLR_MUTE);

   string rrTxt = "-";
   if(nAll > 0 && b.noSL == 0 && b.noTP == 0 && b.slMoney < 0 && b.tpMoney > 0)
      rrTxt = "1 : " + DoubleToString(b.tpMoney / MathAbs(b.slMoney), 2);
   SetRow(r++, "Risk : Reward", rrTxt, CLR_TXT);

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double ml  = AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   SetRow(r++, "Today | Bal | Eq", Money(today) + " | " + Money(bal, false) + " | " + Money(eq, false) + (ml > 0 ? " | ML " + DoubleToString(ml, 0) + "%" : ""), PnlClr(today));

   if(InpEntryOn)
     {
      double lotE  = EditValue(PFX + "eLot");
      int    legsE = (int)MathRound(EditValue(PFX + "eLegs"));
      string ot    = "OPEN (one tap)";
      if(lotE > 0 && legsE >= 1)
         ot = "OPEN  " + IntegerToString(legsE) + " x " + DoubleToString(lotE, 2) + " = " + DoubleToString(lotE * legsE, 2)
              + " lot  (" + Money(b.k * lotE * legsE, false) + " / 1.00)";
      ObjectSetString(0, PFX + "lOpen", OBJPROP_TEXT, ot);
     }
   ObjectSetString(0, PFX + "msg", OBJPROP_TEXT, gMsg);
   ObjectSetInteger(0, PFX + "msg", OBJPROP_COLOR, gMsgClr);

   SetLine("buy",  b.nB > 0, bAvg, InpBuyClr,  "BUY Avg " + Px(bAvg) + "  (" + DoubleToString(b.bLots, 2) + " lot)");
   SetLine("sell", b.nS > 0, sAvg, InpSellClr, "SELL Avg " + Px(sAvg) + "  (" + DoubleToString(b.sLots, 2) + " lot)");
   SetLine("be",   b.hasBE, b.be, InpBEClr, "BREAKEVEN " + Px(b.be) + "  | Float " + Money(b.floatPL), true);

   ChartRedraw();
  }
//+------------------------------------------------------------------+
