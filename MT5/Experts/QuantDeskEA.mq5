//+------------------------------------------------------------------+
//|                                                 QuantDeskEA.mq5  |
//|  XAUUSD + BTCUSD quant desk (M1)  v1.00  (30 Nov 2026)            |
//+------------------------------------------------------------------+
//  KYA KARTA HAI
//  1. MODEL: har symbol ka apna 160-stump ensemble (8 feature x 20 threshold, shrink 0.10).
//     logit = F0 + 0.10 * sum(stumps). Sawal: "agle 10 candle me price pehle +1.5 ATR jayega
//     ya -1.5 ATR?" -> p_UP. Shuru me broker ki M1 history se seekhta hai, phir har candle
//     ke baad khud seekhta rehta hai (online).
//     Features: VWAP se doori, volatility, H1 close tak minute, candle pressure (order book
//     ki jagah), 5 candle momentum, RSI 14, EMA 21 slope, EMA 200 se doori.
//  2. KALMAN: logit ko Kalman filter se smooth karta hai.
//  3. EDGE PROOF: har prediction pehle likhi jaati hai, nateeja baad me dekha jaata hai.
//     Confident predictions ka hit rate kam = us symbol par trade nahi.
//  4. RANKING: Score = (p*TP - (1-p)*SL - kharcha) / (margin * expected minute).
//     Sabse achha score pehle. Trade band hote hi paisa agle best trade me.
//  5. EXIT: broker TP / SL (1.5 ATR), breakeven, model palta = band, time stop.
//  6. SURAKSHA: din ka loss %, din me max trade, max khule trade, spread filter, PAUSE.
//  Ek hi chart par lagao (koi bhi symbol / TF). EA dono symbol khud trade karta hai.
//+------------------------------------------------------------------+
#property copyright "QuantDeskEA"
#property version   "1.00"

#include <Trade/Trade.mqh>

#define TITLE    "QUANT DESK EA  30 NOV"
#define PFX      "QD_"
#define NF       8
#define MAXK     40
#define HITN     200
#define MAXSYM   6
#define TRN      6
#define LIVEBARS 2000

enum ENUM_QD_SIZE { QD_FIXED_LOT = 0, QD_RISK_PCT = 1, QD_MARGIN_PCT = 2 };

input group "=== Symbols ==="
input string       InpSymbols      = "XAUUSD,BTCUSD"; // Symbols (comma se). Broker ka suffix khud dhoondhta hai

input group "=== Model ==="
input int          InpWarmBars     = 30000; // Shuru me kitni M1 candle se seekhe
input int          InpEpochs       = 3;     // Training passes (purane 80% data par)
input int          InpThresholds   = 20;    // Har feature ke stumps (8 x 20 = 160)
input double       InpShrink       = 0.10;  // Shrinkage (eta)
input double       InpLearnRate    = 0.05;  // Seekhne ki raftaar (history)
input double       InpLiveRate     = 0.02;  // Seekhne ki raftaar (live)
input bool         InpOnlineLearn  = true;  // Live me bhi seekhta rahe
input int          InpHorizon      = 10;    // Kitni candle (minute) me barrier
input double       InpBarrierATR   = 1.5;   // Barrier = ATR(14, M1) x ye
input bool         InpUseKalman    = true;  // Kalman filter se p smooth
input double       InpKalmanQ      = 0.05;  // Kalman process noise
input double       InpKalmanR      = 0.50;  // Kalman measurement noise

input group "=== Edge proof ==="
input bool         InpRequireEdge  = true;  // Proof na ho to trade nahi
input double       InpMinHitRate   = 0.53;  // Confident predictions ka min hit rate
input int          InpMinProofN    = 30;    // Kam se kam itni confident predictions

input group "=== Entry ==="
input double       InpMinProb      = 0.58;  // p_UP isse upar = BUY, (1 - p_UP) isse upar = SELL
input double       InpHighProb     = 0.65;  // Isse upar = grade A (bada lot)
input double       InpMinEdgeR     = 0.05;  // Kharche ke baad kam se kam itna edge (R me)
input bool         InpTrendFilter  = false; // Sirf H1 EMA 21 trend ki taraf
input double       InpMaxSpreadATR = 0.50;  // Spread <= ATR(M1) x ye
input int          InpMinGapBars   = 2;     // Ek symbol par do entry ke beech min candle
input int          InpHourStart    = 0;     // Trading shuru (server hour 0-23)
input int          InpHourEnd      = 24;    // Trading band (server hour 1-24)

input group "=== Size ==="
input ENUM_QD_SIZE InpSizeMode     = QD_RISK_PCT; // FIXED lot / RISK % / MARGIN %
input double       InpLotNormal    = 0.10;  // FIXED: grade B lot
input double       InpLotHigh      = 0.20;  // FIXED: grade A lot
input double       InpRiskPct      = 0.50;  // RISK: SL lage to equity ka itna % (grade B)
input double       InpMarginPct    = 5.0;   // MARGIN: equity ka itna % margin (grade B)
input double       InpHighMult     = 2.0;   // RISK / MARGIN: grade A = grade B x ye
input double       InpMaxLot       = 20.0;  // Ek order ka max lot
input double       InpCommission   = 0.0;   // Commission $ per lot (aana + jaana)

input group "=== Exit ==="
input double       InpTPMult       = 1.0;   // TP = barrier x ye
input double       InpSLMult       = 1.0;   // SL = barrier x ye
input double       InpBEFrac       = 0.6;   // TP ka itna rasta = SL breakeven (0 = off)
input double       InpTrailFrac    = 0.0;   // BE ke baad trailing = SL doori x ye (0 = off)
input double       InpExitProb     = 0.45;  // Trade ki taraf p isse neeche = band (0 = off)
input int          InpMaxHoldBars  = 20;    // Itni candle (minute) baad band (0 = off)

input group "=== Desk limits ==="
input int          InpMaxOpen      = 4;     // Kul khule trade
input int          InpMaxPerSymbol = 2;     // Ek symbol par khule trade
input int          InpMaxTradesDay = 150;   // Din me max entry
input double       InpDailyLossPct = 10.0;  // Din ki equity se itna % loss = sab band, din khatam (0 = off)

input group "=== Other ==="
input long         InpMagic        = 2611302; // Magic
input bool         InpPush         = false;   // Mobile alert (din ka loss limit par)
input bool         InpJournal      = true;    // Har trade CSV me (MQL5/Files)
input string       InpJournalFile  = "QuantDesk_Journal.csv";
input int          InpPanelX       = 10;
input int          InpPanelY       = 25;

//==================== GLOBALS ====================
CTrade   trade;
bool     paused = false, learnOn = true, dayStopped = false;
int      dayKey = -1, tradesToday = 0, closedToday = 0, winsToday = 0, lossToday = 0;
double   dayStartEq = 0, plToday = 0, holdToday = 0, turnToday = 0;
string   trace[TRN];
datetime pendSince = 0;

struct SerT { double atr[], atrL[], e21[], e200[], rsi[], vw[]; };

//==================== HELPERS ====================
double Clp(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); }

double Sigm(double z)
  {
   if(z > 30) z = 30;
   if(z < -30) z = -30;
   return 1.0 / (1.0 + MathExp(-z));
  }

string TS() { return TimeToString(TimeCurrent(), TIME_MINUTES); }

void AddTrace(string s)
  {
   for(int i = TRN - 1; i > 0; i--) trace[i] = trace[i - 1];
   trace[0] = s;
  }

void BuildSeries(const MqlRates &r[], int n, SerT &s)
  {
   ArrayResize(s.atr, n);
   ArrayResize(s.atrL, n);
   ArrayResize(s.e21, n);
   ArrayResize(s.e200, n);
   ArrayResize(s.rsi, n);
   ArrayResize(s.vw, n);
   double ag = 0, al = 0, cpv = 0, cv = 0;
   long day = -1;
   for(int i = 0; i < n; i++)
     {
      double c = r[i].close, h = r[i].high, l = r[i].low;
      double tr = h - l;
      if(i > 0)
        {
         double pc = r[i - 1].close;
         tr = MathMax(tr, MathMax(MathAbs(h - pc), MathAbs(l - pc)));
        }
      if(i == 0)
        {
         s.atr[i] = tr;
         s.atrL[i] = tr;
         s.e21[i] = c;
         s.e200[i] = c;
         s.rsi[i] = 50;
        }
      else
        {
         s.atr[i]  = s.atr[i - 1]  + (tr - s.atr[i - 1]) / 14.0;
         s.atrL[i] = s.atrL[i - 1] + (tr - s.atrL[i - 1]) / 100.0;
         s.e21[i]  = s.e21[i - 1]  + (c - s.e21[i - 1]) * 2.0 / 22.0;
         s.e200[i] = s.e200[i - 1] + (c - s.e200[i - 1]) * 2.0 / 201.0;
         double d = c - r[i - 1].close;
         ag += ((d > 0 ? d : 0) - ag) / 14.0;
         al += ((d < 0 ? -d : 0) - al) / 14.0;
         s.rsi[i] = (al <= 0) ? (ag > 0 ? 100.0 : 50.0) : 100.0 - 100.0 / (1.0 + ag / al);
        }
      long dd = (long)r[i].time / 86400;
      if(dd != day)
        {
         day = dd;
         cpv = 0;
         cv = 0;
        }
      double v = (double)r[i].tick_volume;
      if(v < 1) v = 1;
      cpv += (h + l + c) / 3.0 * v;
      cv += v;
      s.vw[i] = cpv / cv;
     }
  }

// 8 features for closed bar i, written to X[off .. off+7]
bool Feat(const MqlRates &r[], const SerT &s, int i, double pt, double &X[], int off)
  {
   if(i < 6) return false;
   double a = MathMax(s.atr[i], pt * 5);
   double c = r[i].close;
   X[off + 0] = Clp((c - s.vw[i]) / a, -12, 12);
   X[off + 1] = Clp(s.atrL[i] > 0 ? s.atr[i] / s.atrL[i] : 1.0, 0, 5);
   int mn = (int)(((long)r[i].time / 60) % 60);
   X[off + 2] = (59 - mn) / 60.0;
   double num = 0, den = 0;
   for(int k = 0; k < 5; k++)
     {
      double rg = MathMax(r[i - k].high - r[i - k].low, pt);
      double v = (double)r[i - k].tick_volume;
      if(v < 1) v = 1;
      num += v * (r[i - k].close - r[i - k].open) / rg;
      den += v;
     }
   X[off + 3] = den > 0 ? num / den : 0;
   X[off + 4] = Clp((c - r[i - 5].close) / a, -12, 12);
   X[off + 5] = (s.rsi[i] - 50.0) / 50.0;
   X[off + 6] = Clp((s.e21[i] - s.e21[i - 5]) / a, -12, 12);
   X[off + 7] = Clp((c - s.e200[i]) / a, -30, 30);
   return true;
  }

// 1 = upper barrier first, 0 = lower first, -1 = none / same candle
int Barrier(const MqlRates &r[], int i, int last, double b, int H, int &hit)
  {
   double c = r[i].close;
   for(int k = 1; k <= H && i + k <= last; k++)
     {
      bool up = r[i + k].high >= c + b;
      bool dn = r[i + k].low <= c - b;
      if(up && dn) return -1;
      if(up)
        {
         hit = k;
         return 1;
        }
      if(dn)
        {
         hit = k;
         return 0;
        }
     }
   return -1;
  }

string ResolveSymbol(string base)
  {
   bool custom = false;
   if(SymbolExist(base, custom))
     {
      SymbolSelect(base, true);
      return base;
     }
   int tot = SymbolsTotal(false);
   for(int i = 0; i < tot; i++)
     {
      string nm = SymbolName(i, false);
      if(StringFind(nm, base) != 0) continue;
      SymbolSelect(nm, true);
      if(SymbolInfoInteger(nm, SYMBOL_TRADE_MODE) != SYMBOL_TRADE_MODE_DISABLED) return nm;
     }
   return "";
  }

double NormLot(string sym, double lot)
  {
   double st = SymbolInfoDouble(sym, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(sym, SYMBOL_VOLUME_MIN);
   double mx = SymbolInfoDouble(sym, SYMBOL_VOLUME_MAX);
   if(st <= 0) st = 0.01;
   lot = MathFloor(lot / st + 1e-9) * st;
   if(lot < mn) return 0;
   if(mx > 0 && lot > mx) lot = mx;
   int dg = (int)MathMax(0, MathCeil(-MathLog10(st) - 1e-9));
   return NormalizeDouble(lot, dg);
  }

string PBar(double p)
  {
   int f = (int)MathRound(Clp(p, 0, 1) * 20);
   string s = "";
   for(int i = 0; i < 20; i++) s += (i < f ? "|" : ".");
   return s;
  }

//==================== ONE SYMBOL ====================
class CDesk
  {
public:
   string            base, sym, status, why;
   bool              ok, ready;
   int               digits, nK, nS, sig;
   double            point;
   double            thr[], vL[], vR[];
   double            F0, kx, kP;
   bool              kInit;
   double            pRaw, pKF, pDir, atr, spreadPx, score, evR, avgHold;
   datetime          lastBar, lastDone, candTime, lastEntry, nextTry;
   int               hitBuf[HITN];
   int               hitN, hitPos, hitSum;
   long              learned;
   double            pX[], pPx[], pBar[], pP[];
   int               pAge[];
   int               pN, hTrend;
   double            trainHit;
   int               trainN;

                     CDesk(string b)
     {
      base = b;
      sym = "";
      status = "init";
      why = "-";
      ok = false;
      ready = false;
      kInit = false;
      digits = 2;
      point = 0.01;
      nK = InpThresholds;
      if(nK < 2) nK = 2;
      if(nK > MAXK) nK = MAXK;
      nS = NF * nK;
      ArrayResize(thr, nS);
      ArrayResize(vL, nS);
      ArrayResize(vR, nS);
      ArrayInitialize(thr, 0);
      ArrayInitialize(vL, 0);
      ArrayInitialize(vR, 0);
      ArrayInitialize(hitBuf, 0);
      F0 = 0;
      kx = 0;
      kP = 1;
      pRaw = 0.5;
      pKF = 0.5;
      pDir = 0.5;
      atr = 0;
      spreadPx = 0;
      score = 0;
      evR = 0;
      avgHold = InpHorizon / 2.0;
      sig = 0;
      lastBar = 0;
      lastDone = 0;
      candTime = 0;
      lastEntry = 0;
      nextTry = 0;
      hitN = 0;
      hitPos = 0;
      hitSum = 0;
      learned = 0;
      pN = 0;
      hTrend = INVALID_HANDLE;
      trainHit = 0;
      trainN = 0;
      sym = ResolveSymbol(b);
      if(sym == "")
        {
         status = "symbol nahi mila: " + b + " (Market Watch me naam dekho)";
         return;
        }
      digits = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      point = SymbolInfoDouble(sym, SYMBOL_POINT);
      hTrend = iMA(sym, PERIOD_H1, 21, 0, MODE_EMA, PRICE_CLOSE);
      ok = true;
      status = "history load ho rahi hai";
     }

                    ~CDesk()
     {
      if(hTrend != INVALID_HANDLE) IndicatorRelease(hTrend);
     }

   double            VPP()
     {
      double tv = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_VALUE);
      double ts = SymbolInfoDouble(sym, SYMBOL_TRADE_TICK_SIZE);
      return ts > 0 ? tv / ts : 0;
     }

   double            Logit(const double &X[], int off)
     {
      double sum = 0;
      for(int j = 0; j < NF; j++)
        {
         double xv = X[off + j];
         int b = j * nK;
         for(int k = 0; k < nK; k++)
            sum += (xv < thr[b + k]) ? vL[b + k] : vR[b + k];
        }
      return F0 + InpShrink * sum;
     }

   void              Learn(const double &X[], int off, int y, double lr)
     {
      double g = y - Sigm(Logit(X, off));
      double st = lr * g / (InpShrink * nS);
      for(int j = 0; j < NF; j++)
        {
         double xv = X[off + j];
         int b = j * nK;
         for(int k = 0; k < nK; k++)
           {
            if(xv < thr[b + k]) vL[b + k] += st;
            else vR[b + k] += st;
           }
        }
      F0 += lr * 0.02 * g;
     }

   double            KF(double z)
     {
      if(!kInit)
        {
         kx = z;
         kP = 1.0;
         kInit = true;
         return kx;
        }
      kP += InpKalmanQ;
      double K = kP / (kP + InpKalmanR);
      kx += K * (z - kx);
      kP *= (1.0 - K);
      return kx;
     }

   void              AddHit(double p, int y)
     {
      int h = 0;
      if(p >= InpMinProb) h = (y == 1) ? 1 : 0;
      else
         if(p <= 1.0 - InpMinProb) h = (y == 0) ? 1 : 0;
         else return;
      if(hitN < HITN)
        {
         hitBuf[hitPos] = h;
         hitN++;
         hitSum += h;
        }
      else
        {
         hitSum += h - hitBuf[hitPos];
         hitBuf[hitPos] = h;
        }
      hitPos = (hitPos + 1) % HITN;
     }

   double            HitRate() { return hitN > 0 ? (double)hitSum / hitN : 0; }

   void              PushPend(const double &x[], double px, double bar, double p)
     {
      ArrayResize(pX, (pN + 1) * NF, 64);
      ArrayResize(pPx, pN + 1, 16);
      ArrayResize(pBar, pN + 1, 16);
      ArrayResize(pP, pN + 1, 16);
      ArrayResize(pAge, pN + 1, 16);
      for(int j = 0; j < NF; j++) pX[pN * NF + j] = x[j];
      pPx[pN] = px;
      pBar[pN] = bar;
      pP[pN] = p;
      pAge[pN] = 0;
      pN++;
     }

   void              DropPend(int q)
     {
      for(int t = q; t < pN - 1; t++)
        {
         for(int j = 0; j < NF; j++) pX[t * NF + j] = pX[(t + 1) * NF + j];
         pPx[t] = pPx[t + 1];
         pBar[t] = pBar[t + 1];
         pP[t] = pP[t + 1];
         pAge[t] = pAge[t + 1];
        }
      pN--;
     }

   // a new closed candle: label older predictions, learn from them
   void              UpdatePend(double hi, double lo)
     {
      for(int q = pN - 1; q >= 0; q--)
        {
         pAge[q]++;
         bool up = hi >= pPx[q] + pBar[q];
         bool dn = lo <= pPx[q] - pBar[q];
         int y = -1;
         if(up && !dn) y = 1;
         if(dn && !up) y = 0;
         if(y >= 0)
           {
            AddHit(pP[q], y);
            if(learnOn) Learn(pX, q * NF, y, InpLiveRate);
            avgHold += (pAge[q] - avgHold) * 0.02;
            learned++;
           }
         if(up || dn || pAge[q] >= InpHorizon) DropPend(q);
        }
     }

   bool              Train()
     {
      if(!ok) return false;
      MqlRates r[];
      ArraySetAsSeries(r, false);
      int n = CopyRates(sym, PERIOD_M1, 0, InpWarmBars + 300, r);
      if(n < 3000)
        {
         status = StringFormat("history load ho rahi hai (%d candle)", n < 0 ? 0 : n);
         return false;
        }
      SerT s;
      BuildSeries(r, n, s);
      int last = n - 2, H = InpHorizon, s0 = 250;
      int m = last - s0 + 1;
      double X[];
      int Y[];
      ArrayResize(X, m * NF);
      ArrayResize(Y, m);
      int cnt = 0, lab = 0;
      double hs = 0;
      for(int i = s0; i <= last; i++)
        {
         if(!Feat(r, s, i, point, X, cnt * NF)) continue;
         int hit = 0, y = -2;
         if(i + H <= last) y = Barrier(r, i, last, InpBarrierATR * s.atr[i], H, hit);
         Y[cnt] = y;
         if(y >= 0)
           {
            hs += hit;
            lab++;
           }
         cnt++;
        }
      if(lab < 1000)
        {
         status = StringFormat("data kam hai (%d)", lab);
         return false;
        }
      int nTr = (int)(cnt * 0.8);
      // stump thresholds = quantiles of the training part
      double col[];
      ArrayResize(col, nTr);
      for(int j = 0; j < NF; j++)
        {
         for(int t = 0; t < nTr; t++) col[t] = X[t * NF + j];
         ArraySort(col);
         for(int k = 0; k < nK; k++)
           {
            int ix = (int)((k + 1.0) * nTr / (nK + 1.0));
            if(ix > nTr - 1) ix = nTr - 1;
            thr[j * nK + k] = col[ix];
           }
        }
      double ym = 0;
      int yn = 0;
      for(int t = 0; t < nTr; t++)
         if(Y[t] >= 0)
           {
            ym += Y[t];
            yn++;
           }
      ym = yn > 0 ? Clp(ym / yn, 0.05, 0.95) : 0.5;
      F0 = MathLog(ym / (1.0 - ym));
      ArrayInitialize(vL, 0);
      ArrayInitialize(vR, 0);
      for(int e = 0; e < InpEpochs; e++)
         for(int t = 0; t < nTr; t++)
            if(Y[t] >= 0) Learn(X, t * NF, Y[t], InpLearnRate);
      // out-of-sample: predict first, learn only after the label would be known (H candles later)
      hitN = 0;
      hitPos = 0;
      hitSum = 0;
      kInit = false;
      for(int t = nTr; t < cnt; t++)
        {
         double z = Logit(X, t * NF);
         double zk = KF(z);
         pRaw = Sigm(z);
         pKF = Sigm(zk);
         if(t >= nTr + H && Y[t] >= 0) AddHit(InpUseKalman ? pKF : pRaw, Y[t]);
         int u = t - H;
         if(u >= nTr && Y[u] >= 0) Learn(X, u * NF, Y[u], InpLearnRate);
        }
      for(int t = MathMax(nTr, cnt - H); t < cnt; t++)
         if(Y[t] >= 0) Learn(X, t * NF, Y[t], InpLearnRate);
      trainHit = HitRate();
      trainN = hitN;
      avgHold = lab > 0 ? hs / lab : H / 2.0;
      learned = lab;
      atr = s.atr[last];
      lastDone = r[last].time;
      lastBar = r[n - 1].time;
      pN = 0;
      ready = true;
      status = "ready";
      PrintFormat("%s: %d candle se seekha | proof (out-of-sample) hit %.1f%% n=%d | avg %.1f min",
                  sym, lab, 100.0 * trainHit, trainN, avgHold);
      return true;
     }

   bool              OnBar()
     {
      MqlRates r[];
      ArraySetAsSeries(r, false);
      int n = CopyRates(sym, PERIOD_M1, 0, LIVEBARS, r);
      if(n < 600) return false;
      int last = n - 2;
      if(r[last].time <= lastDone) return false;
      SerT s;
      BuildSeries(r, n, s);
      int i0 = last;
      while(i0 > 300 && r[i0 - 1].time > lastDone) i0--;
      double xb[NF];
      for(int i = i0; i <= last; i++)
        {
         UpdatePend(r[i].high, r[i].low);
         if(!Feat(r, s, i, point, xb, 0)) continue;
         double z = Logit(xb, 0);
         double zk = KF(z);
         pRaw = Sigm(z);
         pKF = Sigm(zk);
         PushPend(xb, r[i].close, InpBarrierATR * s.atr[i], InpUseKalman ? pKF : pRaw);
        }
      lastDone = r[last].time;
      atr = s.atr[last];
      return true;
     }

   int               TrendDir()
     {
      if(hTrend == INVALID_HANDLE) return 0;
      double e[];
      if(CopyBuffer(hTrend, 0, 1, 1, e) != 1) return 0;
      double c = iClose(sym, PERIOD_H1, 1);
      if(c <= 0) return 0;
      return c > e[0] ? 1 : (c < e[0] ? -1 : 0);
     }

   double            PU() { return InpUseKalman ? pKF : pRaw; }

   void              Evaluate()
     {
      sig = 0;
      score = 0;
      evR = 0;
      double pu = PU();
      int dir = pu >= InpMinProb ? 1 : (pu <= 1.0 - InpMinProb ? -1 : 0);
      pDir = dir < 0 ? 1.0 - pu : pu;
      if(dir == 0)
        {
         why = "p beech me, koi edge nahi";
         return;
        }
      if(InpRequireEdge)
        {
         if(hitN < InpMinProofN)
           {
            why = StringFormat("proof jama ho raha hai %d/%d", hitN, InpMinProofN);
            return;
           }
         if(HitRate() < InpMinHitRate)
           {
            why = StringFormat("NO EDGE: hit %.1f%% < %.1f%%", 100 * HitRate(), 100 * InpMinHitRate);
            return;
           }
        }
      MqlDateTime t;
      TimeToStruct(TimeCurrent(), t);
      if(t.hour < InpHourStart || t.hour >= InpHourEnd)
        {
         why = "time filter";
         return;
        }
      double ask = SymbolInfoDouble(sym, SYMBOL_ASK), bid = SymbolInfoDouble(sym, SYMBOL_BID);
      if(ask <= 0 || bid <= 0)
        {
         why = "price nahi";
         return;
        }
      spreadPx = ask - bid;
      if(atr <= 0 || spreadPx > InpMaxSpreadATR * atr)
        {
         why = StringFormat("spread zyada %.2f", spreadPx);
         return;
        }
      if(InpTrendFilter && TrendDir() != dir)
        {
         why = "H1 trend ulta";
         return;
        }
      double b = InpBarrierATR * atr, tpD = b * InpTPMult, slD = b * InpSLMult;
      double vpp = VPP();
      if(vpp <= 0 || slD <= 0)
        {
         why = "symbol data nahi";
         return;
        }
      double costPx = spreadPx + InpCommission / vpp;
      evR = (pDir * tpD - (1.0 - pDir) * slD - costPx) / slD;
      if(evR < InpMinEdgeR)
        {
         why = StringFormat("kharche ke baad edge %.2fR kam", evR);
         return;
        }
      double price = dir > 0 ? ask : bid, m = 0;
      if(!OrderCalcMargin(dir > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, 1.0, price, m) || m <= 0)
        {
         long lev = AccountInfoInteger(ACCOUNT_LEVERAGE);
         m = price * SymbolInfoDouble(sym, SYMBOL_TRADE_CONTRACT_SIZE) / (lev > 0 ? lev : 100);
        }
      if(m <= 0) m = 1;
      score = evR * slD * vpp / (m * MathMax(avgHold, 1.0));
      sig = dir;
      candTime = lastDone;
      why = dir > 0 ? "BUY signal" : "SELL signal";
     }
  };

CDesk   *Desk[];
int      ND = 0;

//==================== POSITIONS ====================
int CountPos(string sym, int dir)
  {
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(sym != "" && PositionGetString(POSITION_SYMBOL) != sym) continue;
      long tp = PositionGetInteger(POSITION_TYPE);
      if(dir > 0 && tp != POSITION_TYPE_BUY) continue;
      if(dir < 0 && tp != POSITION_TYPE_SELL) continue;
      c++;
     }
   return c;
  }

double SymPL(string sym)
  {
   double s = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(PositionGetString(POSITION_SYMBOL) != sym) continue;
      s += PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP);
     }
   return s;
  }

void ClosePos(ulong tk, string reason)
  {
   if(!PositionSelectByTicket(tk)) return;
   string sym = PositionGetString(POSITION_SYMBOL);
   trade.SetTypeFillingBySymbol(sym);
   if(trade.PositionClose(tk))
      AddTrace(StringFormat("%s %s band: %s", TS(), sym, reason));
  }

void CloseAll(string reason)
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      ClosePos(tk, reason);
     }
  }

void FlipExit(CDesk *D)
  {
   if(InpExitProb <= 0) return;
   double pu = D.PU();
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(PositionGetString(POSITION_SYMBOL) != D.sym) continue;
      double pd = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? pu : 1.0 - pu;
      if(pd < InpExitProb) ClosePos(tk, StringFormat("model palta (p %.2f)", pd));
     }
  }

void ManagePositions()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      string sym = PositionGetString(POSITION_SYMBOL);
      bool buy = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL);
      double tp = PositionGetDouble(POSITION_TP);
      datetime ot = (datetime)PositionGetInteger(POSITION_TIME);
      if(InpMaxHoldBars > 0 && TimeCurrent() - ot >= (long)InpMaxHoldBars * 60)
        {
         ClosePos(tk, "time stop");
         continue;
        }
      if(InpBEFrac <= 0 || tp <= 0) continue;
      double bid = SymbolInfoDouble(sym, SYMBOL_BID), ask = SymbolInfoDouble(sym, SYMBOL_ASK);
      if(bid <= 0 || ask <= 0) continue;
      double pt = SymbolInfoDouble(sym, SYMBOL_POINT);
      int dg = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      double tpD = MathAbs(tp - op);
      double slD0 = InpTPMult > 0 ? tpD * InpSLMult / InpTPMult : tpD;
      double cur = buy ? bid : ask;
      double gain = buy ? cur - op : op - cur;
      if(gain < InpBEFrac * tpD) continue;
      double spr = ask - bid;
      double nsl = buy ? op + spr : op - spr;
      if(InpTrailFrac > 0)
        {
         double tr = buy ? cur - InpTrailFrac * slD0 : cur + InpTrailFrac * slD0;
         nsl = buy ? MathMax(nsl, tr) : MathMin(nsl, tr);
        }
      nsl = NormalizeDouble(nsl, dg);
      bool better = buy ? (sl <= 0 || nsl > sl + pt) : (sl <= 0 || nsl < sl - pt);
      double minD = (SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) + 2) * pt;
      bool valid = buy ? (bid - nsl > minD) : (nsl - ask > minD);
      if(better && valid)
        {
         trade.SetTypeFillingBySymbol(sym);
         trade.PositionModify(tk, nsl, tp);
        }
     }
  }

//==================== ENTRY ====================
double CalcLot(CDesk *D, double slD, bool high, double price)
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double mult = high ? InpHighMult : 1.0;
   double m1 = 0;
   if(!OrderCalcMargin(D.sig > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, D.sym, 1.0, price, m1) || m1 <= 0) return 0;
   double lot = 0;
   if(InpSizeMode == QD_FIXED_LOT) lot = high ? InpLotHigh : InpLotNormal;
   else
      if(InpSizeMode == QD_RISK_PCT)
        {
         double vpp = D.VPP();
         if(vpp <= 0) return 0;
         lot = eq * InpRiskPct / 100.0 * mult / (slD * vpp + InpCommission);
        }
      else lot = eq * InpMarginPct / 100.0 * mult / m1;
   lot = MathMin(lot, InpMaxLot);
   lot = MathMin(lot, AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.9 / m1);
   return NormLot(D.sym, lot);
  }

void Journal(string ev, string sym, string side, double lot, double price, double p, double edge, double pl, string note)
  {
   if(!InpJournal) return;
   int h = FileOpen(InpJournalFile, FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_SHARE_READ, ',');
   if(h == INVALID_HANDLE) return;
   if(FileSize(h) == 0) FileWrite(h, "time", "event", "symbol", "side", "lot", "price", "p", "edge_R", "pl", "note");
   FileSeek(h, 0, SEEK_END);
   FileWrite(h, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), ev, sym, side, DoubleToString(lot, 2),
             DoubleToString(price, 5), DoubleToString(p, 3), DoubleToString(edge, 3), DoubleToString(pl, 2), note);
   FileClose(h);
  }

bool OpenTrade(CDesk *D, int rank)
  {
   if(tradesToday >= InpMaxTradesDay) { D.why = "aaj ki max trade ho gayi"; return false; }
   if(CountPos("", 0) >= InpMaxOpen) { D.why = "max khule trade"; return false; }
   if(CountPos(D.sym, 0) >= InpMaxPerSymbol) { D.why = "is symbol par max trade"; return false; }
   if(CountPos(D.sym, -D.sig) > 0) { D.why = "ulti position khuli hai"; return false; }
   if(D.lastEntry > 0 && TimeCurrent() - D.lastEntry < (long)InpMinGapBars * 60) { D.why = "pichhli entry abhi hui"; return false; }
   double ask = SymbolInfoDouble(D.sym, SYMBOL_ASK), bid = SymbolInfoDouble(D.sym, SYMBOL_BID);
   if(ask <= 0 || bid <= 0) return false;
   double b = InpBarrierATR * D.atr;
   double minD = (SymbolInfoInteger(D.sym, SYMBOL_TRADE_STOPS_LEVEL) + 5) * D.point + (ask - bid);
   double tpD = MathMax(b * InpTPMult, minD), slD = MathMax(b * InpSLMult, minD);
   bool high = D.pDir >= InpHighProb;
   double price = D.sig > 0 ? ask : bid;
   double lot = CalcLot(D, slD, high, price);
   if(lot <= 0) { D.why = "lot / margin kam"; return false; }
   double sl = NormalizeDouble(D.sig > 0 ? price - slD : price + slD, D.digits);
   double tp = NormalizeDouble(D.sig > 0 ? price + tpD : price - tpD, D.digits);
   trade.SetTypeFillingBySymbol(D.sym);
   string cm = StringFormat("QD %s %.2f", high ? "A" : "B", D.pDir);
   bool res = D.sig > 0 ? trade.Buy(lot, D.sym, 0, sl, tp, cm) : trade.Sell(lot, D.sym, 0, sl, tp, cm);
   uint rc = trade.ResultRetcode();
   if(!res || (rc != TRADE_RETCODE_DONE && rc != TRADE_RETCODE_DONE_PARTIAL && rc != TRADE_RETCODE_PLACED))
     {
      D.why = StringFormat("order fail %u", rc);
      AddTrace(StringFormat("%s %s order fail: %s", TS(), D.sym, trade.ResultRetcodeDescription()));
      return false;
     }
   tradesToday++;
   D.lastEntry = TimeCurrent();
   double m = 0;
   if(OrderCalcMargin(D.sig > 0 ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, D.sym, lot, price, m)) turnToday += m;
   string side = D.sig > 0 ? "BUY" : "SELL";
   AddTrace(StringFormat("%s #%d %s %s %.2f lot (%s) p %.2f edge %+.2fR", TS(), rank, D.sym, side, lot,
                         high ? "A" : "B", D.pDir, D.evR));
   Journal("OPEN", D.sym, side, lot, price, D.pDir, D.evR, 0, StringFormat("rank %d score %.4f", rank, D.score));
   D.why = side + " khula";
   return true;
  }

void Execute()
  {
   if(paused || dayStopped) return;
   int ord[];
   ArrayResize(ord, 0);
   for(int d = 0; d < ND; d++)
      if(Desk[d].ok && Desk[d].ready && Desk[d].sig != 0 && Desk[d].candTime == Desk[d].lastDone)
        {
         int k = ArraySize(ord);
         ArrayResize(ord, k + 1);
         ord[k] = d;
        }
   int c = ArraySize(ord);
   for(int a = 0; a < c - 1; a++)
      for(int b = a + 1; b < c; b++)
         if(Desk[ord[b]].score > Desk[ord[a]].score)
           {
            int t = ord[a];
            ord[a] = ord[b];
            ord[b] = t;
           }
   for(int a = 0; a < c; a++)
     {
      CDesk *D = Desk[ord[a]];
      OpenTrade(D, a + 1);
      D.candTime = 0;
     }
  }

//==================== DAY ====================
void CheckDay()
  {
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   int key = t.year * 1000 + t.day_of_year;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   if(key != dayKey)
     {
      dayKey = key;
      dayStartEq = eq;
      dayStopped = false;
      tradesToday = 0;
      closedToday = 0;
      winsToday = 0;
      lossToday = 0;
      plToday = 0;
      holdToday = 0;
      turnToday = 0;
     }
   if(InpDailyLossPct > 0 && !dayStopped && dayStartEq > 0 && eq <= dayStartEq * (1.0 - InpDailyLossPct / 100.0))
     {
      dayStopped = true;
      CloseAll("din ka loss limit");
      string msg = StringFormat("QuantDesk: din ka loss %.1f%% pura, aaj trade band", InpDailyLossPct);
      Print(msg);
      if(InpPush) SendNotification(msg);
     }
  }

//==================== PANEL ====================
void Rect(string n, int x, int y, int w, int h, color bg, color br)
  {
   string nm = PFX + n;
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nm, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, nm, OBJPROP_BACK, false);
     }
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, br);
  }

void Lbl(string n, int x, int y, string t, color c, int fs)
  {
   string nm = PFX + n;
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, fs);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, c);
   ObjectSetString(0, nm, OBJPROP_TEXT, t == "" ? " " : t);
  }

void Btn(string n, int x, int y, int w, int h, string t, color bg)
  {
   string nm = PFX + n;
   if(ObjectFind(0, nm) < 0)
     {
      ObjectCreate(0, nm, OBJ_BUTTON, 0, 0, 0);
      ObjectSetInteger(0, nm, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetString(0, nm, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, nm, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, nm, OBJPROP_HIDDEN, true);
     }
   ObjectSetInteger(0, nm, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, nm, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, nm, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, nm, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, nm, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, clrWhite);
   ObjectSetString(0, nm, OBJPROP_TEXT, t);
  }

void Panel()
  {
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;
   int x = InpPanelX, y = InpPanelY, w = 660, lh = 15, row = 0;
   color hd = C'255,140,90', tx = C'220,210,200', dim = C'150,130,120';
   Rect("BG", x, y, w, 10, C'22,12,12', C'110,50,35');
   string st = dayStopped ? "DAY STOP" : (paused ? "PAUSED" : "LIVE");
   color stc = dayStopped ? clrTomato : (paused ? clrGold : clrLime);
   Lbl("R0", x + 8, y + 6 + lh * row, TITLE, hd, 10);
   Lbl("R0S", x + w - 90, y + 6 + lh * row, "[" + st + "]", stc, 10);
   row++;
   Lbl("R1", x + 8, y + 6 + lh * row,
       StringFormat("M1 | %d stumps (8x%d) eta %.2f | H %d min | barrier %.1f ATR | Kalman %s | learn %s",
                    NF * InpThresholds, InpThresholds, InpShrink, InpHorizon, InpBarrierATR,
                    InpUseKalman ? "ON" : "OFF", learnOn ? "ON" : "OFF"), dim, 8);
   row++;
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);
   double dayPct = dayStartEq > 0 ? 100.0 * (eq - dayStartEq) / dayStartEq : 0;
   Lbl("R2", x + 8, y + 6 + lh * row,
       StringFormat("Equity %.2f | aaj P/L %+.2f (%+.2f%%) | din loss limit %.1f%%",
                    eq, eq - dayStartEq, dayPct, InpDailyLossPct), dayPct >= 0 ? clrLime : clrTomato, 9);
   row++;
   double wr = closedToday > 0 ? 100.0 * winsToday / closedToday : 0;
   double ah = closedToday > 0 ? holdToday / closedToday : 0;
   double tu = dayStartEq > 0 ? turnToday / dayStartEq : 0;
   Lbl("R3", x + 8, y + 6 + lh * row,
       StringFormat("Entry %d | band %d  W %d / L %d  win %.1f%% | avg hold %.1f min | turnover %.2fx | khule %d/%d",
                    tradesToday, closedToday, winsToday, lossToday, wr, ah, tu, CountPos("", 0), InpMaxOpen), tx, 9);
   row++;
   Lbl("R4", x + 8, y + 6 + lh * row, "---------------------------- SYMBOLS ----------------------------", dim, 8);
   row++;
   for(int d = 0; d < MAXSYM; d++)
     {
      string a = "S" + IntegerToString(d) + "a", b = "S" + IntegerToString(d) + "b";
      if(d >= ND)
        {
         ObjectDelete(0, PFX + a);
         ObjectDelete(0, PFX + b);
         continue;
        }
      CDesk *D = Desk[d];
      if(!D.ok || !D.ready)
        {
         Lbl(a, x + 8, y + 6 + lh * row, StringFormat("%-9s %s", D.ok ? D.sym : D.base, D.status), clrGold, 9);
         row++;
         Lbl(b, x + 8, y + 6 + lh * row, " ", tx, 9);
         row++;
         continue;
        }
      double pu = D.PU();
      color pc = pu >= InpMinProb ? clrLime : (pu <= 1 - InpMinProb ? clrTomato : tx);
      Lbl(a, x + 8, y + 6 + lh * row,
          StringFormat("%-9s p_UP %.3f [%s] raw %.3f | edge %+.2fR | score %.3f%%/min",
                       D.sym, pu, PBar(pu), D.pRaw, D.evR, 100.0 * D.score), pc, 9);
      row++;
      color rc = D.HitRate() >= InpMinHitRate ? clrLime : clrTomato;
      if(D.hitN < InpMinProofN) rc = clrGold;
      Lbl(b, x + 8, y + 6 + lh * row,
          StringFormat("          %s | khule %d P/L %+.2f | proof %.1f%% (n %d) | seekha %d | hold %.1f m",
                       D.why, CountPos(D.sym, 0), SymPL(D.sym), 100.0 * D.HitRate(), D.hitN, (int)D.learned, D.avgHold), rc, 8);
      row++;
     }
   Lbl("R5", x + 8, y + 6 + lh * row, "------------------------- DECISION TRACE -------------------------", dim, 8);
   row++;
   for(int i = 0; i < TRN; i++)
     {
      Lbl("T" + IntegerToString(i), x + 8, y + 6 + lh * row, trace[i], i == 0 ? tx : dim, 8);
      row++;
     }
   int by = y + 8 + lh * row;
   Btn("B_PAUSE", x + 8, by, 90, 20, paused ? "RESUME" : "PAUSE", paused ? C'120,90,0' : C'60,40,35');
   Btn("B_CLOSE", x + 104, by, 90, 20, "CLOSE ALL", C'130,30,30');
   Btn("B_LEARN", x + 200, by, 110, 20, learnOn ? "LEARN: ON" : "LEARN: OFF", learnOn ? C'30,90,50' : C'60,40,35');
   Lbl("NOTE", x + 320, by + 3, "Sirf ek chart par lagao", dim, 8);
   Rect("BG", x, y, w, lh * row + 40, C'22,12,12', C'110,50,35');
   ChartRedraw();
  }

//==================== EVENTS ====================
void Process()
  {
   CheckDay();
   bool fresh = false;
   for(int d = 0; d < ND; d++)
     {
      CDesk *D = Desk[d];
      if(!D.ok) continue;
      if(!D.ready)
        {
         if(TimeCurrent() >= D.nextTry)
           {
            D.nextTry = TimeCurrent() + 5;
            D.Train();
           }
         continue;
        }
      datetime t0 = iTime(D.sym, PERIOD_M1, 0);
      if(t0 == 0 || t0 == D.lastBar) continue;
      if(!D.OnBar()) continue;
      D.lastBar = t0;
      FlipExit(D);
      D.Evaluate();
      fresh = true;
     }
   // wait (max 3 s) until every symbol has its new candle, then rank all signals together
   if(fresh && pendSince == 0) pendSince = TimeLocal();
   if(pendSince > 0)
     {
      bool all = true;
      for(int d = 0; d < ND; d++)
         if(Desk[d].ok && Desk[d].ready && iTime(Desk[d].sym, PERIOD_M1, 0) != Desk[d].lastBar) all = false;
      if(all || TimeLocal() - pendSince >= 3)
        {
         Execute();
         pendSince = 0;
        }
     }
   ManagePositions();
   Panel();
  }

int OnInit()
  {
   if(InpHorizon < 2 || InpBarrierATR <= 0 || InpMinProb <= 0.5 || InpMinProb >= 1.0 ||
      InpWarmBars < 3000 || InpShrink <= 0 || InpTPMult <= 0 || InpSLMult <= 0)
     {
      Print("Inputs galat: Horizon >= 2, Barrier > 0, MinProb 0.5 - 1, WarmBars >= 3000, Shrink / TP / SL > 0");
      return(INIT_PARAMETERS_INCORRECT);
     }
   learnOn = InpOnlineLearn;
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetDeviationInPoints(30);
   for(int i = 0; i < TRN; i++) trace[i] = "";
   string parts[];
   int k = StringSplit(InpSymbols, ',', parts);
   ND = 0;
   ArrayResize(Desk, 0);
   bool any = false;
   for(int i = 0; i < k && ND < MAXSYM; i++)
     {
      string b = parts[i];
      StringTrimLeft(b);
      StringTrimRight(b);
      if(b == "") continue;
      CDesk *d = new CDesk(b);
      ArrayResize(Desk, ND + 1);
      Desk[ND] = d;
      ND++;
      if(d.ok) any = true;
      else Print(d.status);
     }
   if(!any)
     {
      Print("Koi symbol nahi mila. InpSymbols me Market Watch wala naam likho.");
      return(INIT_PARAMETERS_INCORRECT);
     }
   CheckDay();
   for(int i = 0; i < ND; i++)
      if(Desk[i].ok) Desk[i].Train();
   AddTrace(TS() + " desk shuru");
   EventSetTimer(1);
   Panel();
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   for(int i = 0; i < ND; i++)
      if(CheckPointer(Desk[i]) == POINTER_DYNAMIC) delete Desk[i];
   ArrayResize(Desk, 0);
   ND = 0;
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
  }

void OnTick()  { Process(); }
void OnTimer() { Process(); }

void OnTradeTransaction(const MqlTradeTransaction &trans, const MqlTradeRequest &req, const MqlTradeResult &res)
  {
   if(trans.type != TRADE_TRANSACTION_DEAL_ADD) return;
   ulong dl = trans.deal;
   if(dl == 0 || !HistoryDealSelect(dl)) return;
   if(HistoryDealGetInteger(dl, DEAL_MAGIC) != InpMagic) return;
   long entry = HistoryDealGetInteger(dl, DEAL_ENTRY);
   if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY) return;
   string sym = HistoryDealGetString(dl, DEAL_SYMBOL);
   double pr = HistoryDealGetDouble(dl, DEAL_PROFIT) + HistoryDealGetDouble(dl, DEAL_SWAP) +
               HistoryDealGetDouble(dl, DEAL_COMMISSION);
   double vol = HistoryDealGetDouble(dl, DEAL_VOLUME);
   double px = HistoryDealGetDouble(dl, DEAL_PRICE);
   long why = HistoryDealGetInteger(dl, DEAL_REASON);
   long pid = HistoryDealGetInteger(dl, DEAL_POSITION_ID);
   datetime tOut = (datetime)HistoryDealGetInteger(dl, DEAL_TIME), tIn = tOut;
   if(HistorySelectByPosition(pid))
      for(int i = 0; i < HistoryDealsTotal(); i++)
        {
         ulong d2 = HistoryDealGetTicket(i);
         if(HistoryDealGetInteger(d2, DEAL_ENTRY) != DEAL_ENTRY_IN) continue;
         tIn = (datetime)HistoryDealGetInteger(d2, DEAL_TIME);
         pr += HistoryDealGetDouble(d2, DEAL_COMMISSION);
         break;
        }
   double hold = (double)(tOut - tIn) / 60.0;
   string rs = why == DEAL_REASON_TP ? "TP" : (why == DEAL_REASON_SL ? "SL" : "EA");
   closedToday++;
   if(pr > 0) winsToday++;
   else lossToday++;
   plToday += pr;
   holdToday += hold;
   AddTrace(StringFormat("%s %s exit %s %+.2f (%.1f min)", TS(), sym, rs, pr, hold));
   Journal("CLOSE", sym, rs, vol, px, 0, 0, pr, StringFormat("hold %.1f min", hold));
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id != CHARTEVENT_OBJECT_CLICK) return;
   if(sparam == PFX + "B_PAUSE") paused = !paused;
   else
      if(sparam == PFX + "B_CLOSE") CloseAll("CLOSE ALL button");
      else
         if(sparam == PFX + "B_LEARN") learnOn = !learnOn;
         else return;
   ObjectSetInteger(0, sparam, OBJPROP_STATE, false);
   Panel();
  }
//+------------------------------------------------------------------+
