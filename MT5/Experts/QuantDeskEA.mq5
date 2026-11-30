//+------------------------------------------------------------------+
//|                                                 QuantDeskEA.mq5  |
//|  XAUUSD + BTCUSD quant desk (M1)  v1.10  (30 Nov 2026)            |
//+------------------------------------------------------------------+
//  KYA KARTA HAI
//  1. MODEL: har symbol ke 6 model: BUY aur SELL, har ek 5 / 10 / 20 minute ke liye.
//     Har model 220 stumps (11 feature x 20 threshold, shrink 0.10). Sawal (BUY ke liye):
//     "spread dene ke baad TP pehle lagega ya SL?" -> p. M1 history se seekhta hai, live me bhi
//     seekhta rehta hai, aur har hafte (Saturday) poori retraining.
//     Features: VWAP doori, volatility, H1 close tak minute, candle pressure, momentum, RSI,
//     EMA 21 slope, EMA 200 doori, session ka ghanta, pichhle din ka high / low, round number.
//  2. KALMAN: har model ki p smooth.
//  3. EDGE PROOF: har model ki confident predictions ka out-of-sample hit rate. Kam = wo model trade nahi.
//  4. RANKING: score = fayda $ / (margin x expected minute). Dono symbol, sab model me best pehle.
//     Teeno horizon ek taraf = grade A (bada lot).
//  5. ENTRY: limit order (BUY bid par, SELL ask par), 1 candle me na bhare to cancel.
//  6. EXIT: TP / SL, breakeven, ulti taraf ka model strong = band, time stop.
//  7. USD GUARD: gold aur BTC ek hi dollar direction me = doosre ka lot aadha.
//  8. MANUAL TRADES: SL / TP na ho to lagata hai, breakeven (option: model palta, time stop).
//  Ek hi chart par lagao (koi bhi symbol / TF). EA dono symbol khud trade karta hai.
//+------------------------------------------------------------------+
#property copyright "QuantDeskEA"
#property version   "1.10"

#include <Trade/Trade.mqh>

#define TITLE    "QUANT DESK EA v1.10  30 NOV"
#define PFX      "QD_"
#define NF       11
#define NM       6
#define MAXK     40
#define HITN     200
#define MAXSYM   6
#define TRN      6
#define LIVEBARS 3200

enum ENUM_QD_SIZE { QD_FIXED_LOT = 0, QD_RISK_PCT = 1, QD_MARGIN_PCT = 2 };

input group "=== Symbols ==="
input string       InpSymbols        = "XAUUSD,BTCUSD"; // Symbols (comma se). Broker ka suffix khud dhoondhta hai

input group "=== Model ==="
input int          InpWarmBars       = 30000; // Shuru me kitni M1 candle se seekhe
input int          InpEpochs         = 3;     // Training passes (purane 80% data par)
input int          InpThresholds     = 20;    // Har feature ke stumps (11 x 20 = 220)
input double       InpShrink         = 0.10;  // Shrinkage (eta)
input double       InpLearnRate      = 0.05;  // Seekhne ki raftaar (history)
input double       InpLiveRate       = 0.02;  // Seekhne ki raftaar (live)
input bool         InpOnlineLearn    = true;  // Live me bhi seekhta rahe
input int          InpHorShort       = 5;     // Chhota horizon (minute)
input int          InpHorMid         = 10;    // Beech ka horizon (minute)
input int          InpHorLong        = 20;    // Lamba horizon (minute)
input double       InpBarrierATR     = 1.5;   // Beech wale horizon ka TP / SL = ATR(14, M1) x ye (baaki sqrt se)
input bool         InpNetLabel       = true;  // Model spread kaat kar seekhe
input bool         InpUseKalman      = true;  // Kalman filter se p smooth
input double       InpKalmanQ        = 0.05;  // Kalman process noise
input double       InpKalmanR        = 0.50;  // Kalman measurement noise
input bool         InpRetrainWeekly  = true;  // Har hafte poori retraining
input int          InpRetrainDow     = 6;     // Kis din (0 = Sunday, 6 = Saturday, server time)

input group "=== Edge proof ==="
input bool         InpRequireEdge    = true;  // Proof na ho to us model se trade nahi
input double       InpMinHitRate     = 0.52;  // Confident predictions ka min hit rate (spread ke baad)
input int          InpMinProofN      = 30;    // Kam se kam itni confident predictions

input group "=== Entry ==="
input bool         InpUseMulti       = true;  // 5 / 10 / 20 teeno model signal de sakte hain (false = sirf 10)
input double       InpMinProb        = 0.56;  // Model ki p isse upar = signal
input double       InpHighProb       = 0.63;  // Isse upar = grade A
input double       InpAgreeProb      = 0.55;  // Teeno horizon isse upar (ek taraf) = grade A
input double       InpMinEdgeR       = 0.03;  // Kam se kam itna edge (R me)
input bool         InpLimitEntry     = true;  // Limit order se entry (spread bachata hai)
input int          InpLimitBars      = 1;     // Itni candle me na bhare to cancel
input bool         InpTrendFilter    = false; // Sirf H1 EMA 21 trend ki taraf
input double       InpMaxSpreadATR   = 0.50;  // Spread <= ATR(M1) x ye
input int          InpMinGapBars     = 1;     // Ek symbol par do entry ke beech min candle
input int          InpHourStart      = 0;     // Trading shuru (server hour 0-23)
input int          InpHourEnd        = 24;    // Trading band (server hour 1-24)

input group "=== Size ==="
input ENUM_QD_SIZE InpSizeMode       = QD_RISK_PCT; // FIXED lot / RISK % / MARGIN %
input double       InpLotNormal      = 0.10;  // FIXED: grade B lot
input double       InpLotHigh        = 0.20;  // FIXED: grade A lot
input double       InpRiskPct        = 0.50;  // RISK: SL lage to equity ka itna % (grade B)
input double       InpMarginPct      = 5.0;   // MARGIN: equity ka itna % margin (grade B)
input double       InpHighMult       = 2.0;   // RISK / MARGIN: grade A = grade B x ye
input double       InpMaxLot         = 20.0;  // Ek order ka max lot
input double       InpCommission     = 0.0;   // Commission $ per lot (aana + jaana)
input bool         InpUSDGuard       = true;  // Gold aur BTC ek hi USD direction me = lot kam
input double       InpUSDMult        = 0.5;   // USD guard me lot x ye

input group "=== Exit ==="
input double       InpTPMult         = 1.0;   // TP = barrier x ye (1 rakho, model isi par seekha hai)
input double       InpSLMult         = 1.0;   // SL = barrier x ye (1 rakho)
input double       InpBEFrac         = 0.6;   // TP ka itna rasta = SL breakeven (0 = off)
input double       InpTrailFrac      = 0.0;   // BE ke baad trailing = SL doori x ye (0 = off)
input double       InpFlipProb       = 0.55;  // Ulti taraf ke model ki p isse upar = band (0 = off)
input double       InpHoldMult       = 2.0;   // Time stop = horizon x ye (0 = off)

input group "=== Manual trades ==="
input bool         InpManageManual   = true;  // Manual trades (magic 0) ko bhi sambhale (sirf desk symbols)
input bool         InpManualSLTP     = true;  // SL / TP na ho to lagaye (barrier wala)
input bool         InpManualBE       = true;  // Breakeven
input bool         InpManualFlip     = false; // Model palta = band
input bool         InpManualTimeStop = false; // Time stop

input group "=== Desk limits ==="
input int          InpMaxOpen        = 6;     // Kul khule trade (limit order bhi gine jaate hain)
input int          InpMaxPerSymbol   = 3;     // Ek symbol par
input int          InpMaxTradesDay   = 300;   // Din me max order
input double       InpDailyLossPct   = 10.0;  // Din ki equity se itna % loss = sab band, din khatam (0 = off)

input group "=== Other ==="
input long         InpMagic          = 2611302; // Magic
input bool         InpPush           = false;   // Mobile alert (din ka loss limit par)
input bool         InpJournal        = true;    // Har trade CSV me (MQL5/Files)
input string       InpJournalFile    = "QuantDesk_Journal.csv";
input int          InpPanelX         = 10;
input int          InpPanelY         = 25;

//==================== GLOBALS ====================
CTrade   trade;
bool     paused = false, learnOn = true, dayStopped = false;
int      dayKey = -1, retrainWk = -1;
int      ordersToday = 0, filledToday = 0, closedToday = 0, winsToday = 0, lossToday = 0;
double   dayStartEq = 0, plToday = 0, holdToday = 0, turnToday = 0;
string   trace[TRN];
datetime pendSince = 0;
int      HZ[3];
double   BM[3];

struct SerT { double atr[], atrL[], e21[], e200[], rsi[], vw[], pdh[], pdl[]; };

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
   ArrayResize(s.pdh, n);
   ArrayResize(s.pdl, n);
   double ag = 0, al = 0, cpv = 0, cv = 0, curH = 0, curL = 0, prH = -1, prL = -1;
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
         if(day >= 0)
           {
            prH = curH;
            prL = curL;
           }
         day = dd;
         cpv = 0;
         cv = 0;
         curH = h;
         curL = l;
        }
      else
        {
         curH = MathMax(curH, h);
         curL = MathMin(curL, l);
        }
      double v = (double)r[i].tick_volume;
      if(v < 1) v = 1;
      cpv += (h + l + c) / 3.0 * v;
      cv += v;
      s.vw[i] = cpv / cv;
      s.pdh[i] = prH > 0 ? prH : curH;
      s.pdl[i] = prL > 0 ? prL : curL;
     }
  }

// 11 features for closed bar i, written to X[off .. off+10]
bool Feat(const MqlRates &r[], const SerT &s, int i, double pt, double &X[], int off)
  {
   if(i < 6) return false;
   double a = MathMax(s.atr[i], pt * 5);
   double c = r[i].close;
   long tt = (long)r[i].time;
   X[off + 0] = Clp((c - s.vw[i]) / a, -12, 12);
   X[off + 1] = Clp(s.atrL[i] > 0 ? s.atr[i] / s.atrL[i] : 1.0, 0, 5);
   X[off + 2] = (59 - (int)((tt / 60) % 60)) / 60.0;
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
   X[off + 8] = ((tt / 3600) % 24 + ((tt / 60) % 60) / 60.0) / 24.0;
   double prg = s.pdh[i] - s.pdl[i];
   X[off + 9] = prg > pt * 10 ? Clp((c - s.pdl[i]) / prg, -1, 2) : 0.5;
   double step = 5.0 * MathPow(10, MathFloor(MathLog10(MathMax(c, 1e-6))) - 2);
   X[off + 10] = step > 0 ? Clp((c - MathRound(c / step) * step) / a, -20, 20) : 0;
   return true;
  }

// side 0 = BUY (entry ask = close + spread), side 1 = SELL (entry bid = close). Bars are bid.
// returns 1 = TP first, 0 = SL first, -1 = none / same candle
int Label(const MqlRates &r[], int i, int last, int side, double b, double sp, int H, int &hit)
  {
   double c = r[i].close;
   double up = side == 0 ? c + sp + b : c + b - sp;
   double dn = side == 0 ? c + sp - b : c - b - sp;
   for(int k = 1; k <= H && i + k <= last; k++)
     {
      bool hu = r[i + k].high >= up;
      bool hd = r[i + k].low <= dn;
      if(hu && hd) return -1;
      if(hu)
        {
         hit = k;
         return side == 0 ? 1 : 0;
        }
      if(hd)
        {
         hit = k;
         return side == 0 ? 0 : 1;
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

// +1 = long USD, -1 = short USD, 0 = no USD
int UsdDir(string sym, int dir)
  {
   int pos = StringFind(sym, "USD");
   if(pos < 0) return 0;
   return (pos == 0 ? 1 : -1) * dir;
  }

int HoldBars(string cm)
  {
   if(StringFind(cm, "QD ") == 0 && StringLen(cm) >= 4)
     {
      int n = (int)StringToInteger(StringSubstr(cm, 3));
      if(n >= 1 && n <= 240) return n;
     }
   return HZ[1];
  }

//==================== ONE SYMBOL ====================
class CDesk
  {
public:
   string            base, sym, status, why;
   bool              ok, ready;
   int               digits, nK, nS;
   double            point, atr, avgSpread;
   double            thr[], vL[], vR[];
   double            F0[NM], kx[NM], kP[NM], pRaw[NM], pKF[NM], avgHold[NM];
   bool              kInit[NM];
   int               hitBuf[NM * HITN];
   int               hitN[NM], hitPos[NM], hitSum[NM];
   long              learned;
   int               sig, sigSide, sigH;
   bool              sigA;
   double            sigP, evR, score;
   datetime          lastBar, lastDone, candTime, lastEntry, nextTry;
   double            pX[], pPx[], pSp[], pAtr[], pP[];
   int               pAge[], pDone[];
   int               pN, hTrend;

                     CDesk(string b)
     {
      base = b;
      sym = "";
      status = "init";
      why = "-";
      ok = false;
      ready = false;
      digits = 2;
      point = 0.01;
      atr = 0;
      avgSpread = 0;
      nK = InpThresholds;
      if(nK < 2) nK = 2;
      if(nK > MAXK) nK = MAXK;
      nS = NF * nK;
      ArrayResize(thr, nS);
      ArrayResize(vL, NM * nS);
      ArrayResize(vR, NM * nS);
      ArrayInitialize(thr, 0);
      ArrayInitialize(vL, 0);
      ArrayInitialize(vR, 0);
      ArrayInitialize(F0, 0);
      ArrayInitialize(kx, 0);
      ArrayInitialize(kP, 1);
      ArrayInitialize(pRaw, 0.5);
      ArrayInitialize(pKF, 0.5);
      for(int m = 0; m < NM; m++) kInit[m] = false;
      ArrayInitialize(hitBuf, 0);
      ArrayInitialize(hitN, 0);
      ArrayInitialize(hitPos, 0);
      ArrayInitialize(hitSum, 0);
      for(int m = 0; m < NM; m++) avgHold[m] = HZ[m % 3] / 2.0;
      learned = 0;
      sig = 0;
      sigSide = 0;
      sigH = 1;
      sigA = false;
      sigP = 0;
      evR = 0;
      score = 0;
      lastBar = 0;
      lastDone = 0;
      candTime = 0;
      lastEntry = 0;
      nextTry = 0;
      pN = 0;
      hTrend = INVALID_HANDLE;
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
      status = "training ho rahi hai";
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

   double            PU(int m) { return InpUseKalman ? pKF[m] : pRaw[m]; }

   double            Logit(int m, const double &X[], int off)
     {
      double sum = 0;
      int mb = m * nS;
      for(int j = 0; j < NF; j++)
        {
         double xv = X[off + j];
         int b = j * nK;
         for(int k = 0; k < nK; k++)
            sum += (xv < thr[b + k]) ? vL[mb + b + k] : vR[mb + b + k];
        }
      return F0[m] + InpShrink * sum;
     }

   void              Learn(int m, const double &X[], int off, int y, double lr)
     {
      double g = y - Sigm(Logit(m, X, off));
      double st = lr * g / (InpShrink * nS);
      int mb = m * nS;
      for(int j = 0; j < NF; j++)
        {
         double xv = X[off + j];
         int b = j * nK;
         for(int k = 0; k < nK; k++)
           {
            if(xv < thr[b + k]) vL[mb + b + k] += st;
            else vR[mb + b + k] += st;
           }
        }
      F0[m] += lr * 0.02 * g;
     }

   double            KF(int m, double z)
     {
      if(!kInit[m])
        {
         kx[m] = z;
         kP[m] = 1.0;
         kInit[m] = true;
         return z;
        }
      kP[m] += InpKalmanQ;
      double K = kP[m] / (kP[m] + InpKalmanR);
      kx[m] += K * (z - kx[m]);
      kP[m] *= (1.0 - K);
      return kx[m];
     }

   void              Predict(const double &X[], int off)
     {
      for(int m = 0; m < NM; m++)
        {
         double z = Logit(m, X, off);
         pRaw[m] = Sigm(z);
         pKF[m] = Sigm(KF(m, z));
        }
     }

   void              AddHit(int m, double p, int y)
     {
      if(p < InpMinProb) return;
      int h = (y == 1) ? 1 : 0;
      int ix = m * HITN + hitPos[m];
      if(hitN[m] < HITN)
        {
         hitBuf[ix] = h;
         hitN[m]++;
         hitSum[m] += h;
        }
      else
        {
         hitSum[m] += h - hitBuf[ix];
         hitBuf[ix] = h;
        }
      hitPos[m] = (hitPos[m] + 1) % HITN;
     }

   double            HitRate(int m) { return hitN[m] > 0 ? (double)hitSum[m] / hitN[m] : 0; }

   bool              ProofOK(int m) { return !InpRequireEdge || (hitN[m] >= InpMinProofN && HitRate(m) >= InpMinHitRate); }

   string            ProofTxt(int m)
     {
      if(hitN[m] < InpMinProofN) return "--";
      return StringFormat("%.0f", 100.0 * HitRate(m));
     }

   void              PushPend(const double &x[], double px, double sp, double a)
     {
      ArrayResize(pX, (pN + 1) * NF, 256);
      ArrayResize(pP, (pN + 1) * NM, 128);
      ArrayResize(pDone, (pN + 1) * NM, 128);
      ArrayResize(pPx, pN + 1, 32);
      ArrayResize(pSp, pN + 1, 32);
      ArrayResize(pAtr, pN + 1, 32);
      ArrayResize(pAge, pN + 1, 32);
      for(int j = 0; j < NF; j++) pX[pN * NF + j] = x[j];
      for(int m = 0; m < NM; m++)
        {
         pP[pN * NM + m] = PU(m);
         pDone[pN * NM + m] = 0;
        }
      pPx[pN] = px;
      pSp[pN] = sp;
      pAtr[pN] = a;
      pAge[pN] = 0;
      pN++;
     }

   void              DropPend(int q)
     {
      for(int t = q; t < pN - 1; t++)
        {
         for(int j = 0; j < NF; j++) pX[t * NF + j] = pX[(t + 1) * NF + j];
         for(int m = 0; m < NM; m++)
           {
            pP[t * NM + m] = pP[(t + 1) * NM + m];
            pDone[t * NM + m] = pDone[(t + 1) * NM + m];
           }
         pPx[t] = pPx[t + 1];
         pSp[t] = pSp[t + 1];
         pAtr[t] = pAtr[t + 1];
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
         int open = 0;
         for(int m = 0; m < NM; m++)
           {
            if(pDone[q * NM + m] != 0) continue;
            int side = m / 3, h = m % 3;
            double b = BM[h] * pAtr[q], c = pPx[q], sp = pSp[q];
            double up = side == 0 ? c + sp + b : c + b - sp;
            double dn = side == 0 ? c + sp - b : c - b - sp;
            bool hu = hi >= up, hd = lo <= dn;
            int y = -1;
            if(hu && !hd) y = side == 0 ? 1 : 0;
            if(hd && !hu) y = side == 0 ? 0 : 1;
            if(y >= 0)
              {
               AddHit(m, pP[q * NM + m], y);
               if(learnOn) Learn(m, pX, q * NF, y, InpLiveRate);
               avgHold[m] += (pAge[q] - avgHold[m]) * 0.02;
               learned++;
              }
            if(hu || hd || pAge[q] >= HZ[h]) pDone[q * NM + m] = 1;
            else open++;
           }
         if(open == 0) DropPend(q);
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
      int last = n - 2, s0 = 250;
      int mm = last - s0 + 1;
      double X[], SPX[];
      int Y[];
      ArrayResize(X, mm * NF);
      ArrayResize(SPX, mm);
      ArrayResize(Y, mm * NM);
      double curSp = (double)SymbolInfoInteger(sym, SYMBOL_SPREAD) * point;
      double hs[NM];
      int hn[NM];
      ArrayInitialize(hs, 0);
      ArrayInitialize(hn, 0);
      int cnt = 0;
      for(int i = s0; i <= last; i++)
        {
         if(!Feat(r, s, i, point, X, cnt * NF)) continue;
         double sp = r[i].spread > 0 ? r[i].spread * point : curSp;
         SPX[cnt] = sp;
         double spl = InpNetLabel ? sp : 0;
         for(int m = 0; m < NM; m++)
           {
            int side = m / 3, h = m % 3, hit = 0, y = -2;
            if(i + HZ[h] <= last) y = Label(r, i, last, side, BM[h] * s.atr[i], spl, HZ[h], hit);
            Y[cnt * NM + m] = y;
            if(y >= 0)
              {
               hs[m] += hit;
               hn[m]++;
              }
           }
         cnt++;
        }
      if(hn[1] < 1000 || hn[4] < 1000)
        {
         status = StringFormat("data kam hai (%d)", (hn[1] < hn[4] ? hn[1] : hn[4]));
         return false;
        }
      int nTr = (int)(cnt * 0.8);
      // stump thresholds = quantiles of the training part (shared by all 6 models)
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
      avgSpread = 0;
      for(int t = 0; t < nTr; t++) avgSpread += SPX[t];
      avgSpread /= MathMax(nTr, 1);
      ArrayInitialize(vL, 0);
      ArrayInitialize(vR, 0);
      for(int m = 0; m < NM; m++)
        {
         double ym = 0;
         int yn = 0;
         for(int t = 0; t < nTr; t++)
            if(Y[t * NM + m] >= 0)
              {
               ym += Y[t * NM + m];
               yn++;
              }
         ym = yn > 0 ? Clp(ym / yn, 0.05, 0.95) : 0.5;
         F0[m] = MathLog(ym / (1.0 - ym));
        }
      for(int e = 0; e < InpEpochs; e++)
         for(int t = 0; t < nTr; t++)
            for(int m = 0; m < NM; m++)
               if(Y[t * NM + m] >= 0) Learn(m, X, t * NF, Y[t * NM + m], InpLearnRate);
      // out-of-sample: predict first, learn only after the label would be known (H candles later)
      ArrayInitialize(hitN, 0);
      ArrayInitialize(hitPos, 0);
      ArrayInitialize(hitSum, 0);
      for(int m = 0; m < NM; m++) kInit[m] = false;
      for(int t = nTr; t < cnt; t++)
         for(int m = 0; m < NM; m++)
           {
            int H = HZ[m % 3];
            double z = Logit(m, X, t * NF);
            pRaw[m] = Sigm(z);
            pKF[m] = Sigm(KF(m, z));
            int y = Y[t * NM + m];
            if(t >= nTr + H && y >= 0) AddHit(m, PU(m), y);
            int u = t - H;
            if(u >= nTr && Y[u * NM + m] >= 0) Learn(m, X, u * NF, Y[u * NM + m], InpLearnRate);
           }
      for(int m = 0; m < NM; m++)
        {
         int H = HZ[m % 3];
         int t0 = cnt - H > nTr ? cnt - H : nTr;
         for(int t = t0; t < cnt; t++)
            if(Y[t * NM + m] >= 0) Learn(m, X, t * NF, Y[t * NM + m], InpLearnRate);
         avgHold[m] = hn[m] > 0 ? hs[m] / hn[m] : H / 2.0;
        }
      learned = hn[1] + hn[4];
      atr = s.atr[last];
      lastDone = r[last].time;
      lastBar = r[n - 1].time;
      pN = 0;
      ready = true;
      status = "ready";
      PrintFormat("%s: %d candle se seekha | proof BUY %s/%s/%s%% SELL %s/%s/%s%% (5/10/20 min) | spread avg %.2f",
                  sym, cnt, ProofTxt(0), ProofTxt(1), ProofTxt(2), ProofTxt(3), ProofTxt(4), ProofTxt(5), avgSpread);
      return true;
     }

   bool              OnBar()
     {
      MqlRates r[];
      ArraySetAsSeries(r, false);
      int n = CopyRates(sym, PERIOD_M1, 0, LIVEBARS, r);
      if(n < 1600) return false;
      int last = n - 2;
      if(r[last].time <= lastDone) return false;
      SerT s;
      BuildSeries(r, n, s);
      double curSp = (double)SymbolInfoInteger(sym, SYMBOL_SPREAD) * point;
      int i0 = last;
      while(i0 > 300 && r[i0 - 1].time > lastDone) i0--;
      double xb[NF];
      for(int i = i0; i <= last; i++)
        {
         UpdatePend(r[i].high, r[i].low);
         if(!Feat(r, s, i, point, xb, 0)) continue;
         Predict(xb, 0);
         double sp = r[i].spread > 0 ? r[i].spread * point : curSp;
         PushPend(xb, r[i].close, InpNetLabel ? sp : 0, s.atr[i]);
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

   double            Barrier(int h) { return BM[h] * atr; }

   void              Evaluate()
     {
      sig = 0;
      score = 0;
      evR = 0;
      sigP = 0;
      sigA = false;
      double bestP = 0;
      string rs = StringFormat("koi model %.2f se upar nahi", InpMinProb);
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
      double spNow = ask - bid;
      if(atr <= 0 || spNow > InpMaxSpreadATR * atr)
        {
         why = StringFormat("spread zyada %.2f", spNow);
         return;
        }
      double vpp = VPP();
      if(vpp <= 0)
        {
         why = "symbol data nahi";
         return;
        }
      double extra = (InpNetLabel ? MathMax(0, spNow - avgSpread) : spNow) + InpCommission / vpp;
      int td = InpTrendFilter ? TrendDir() : 0;
      double m1b = 0, m1s = 0;
      if(!OrderCalcMargin(ORDER_TYPE_BUY, sym, 1.0, ask, m1b) || m1b <= 0)
        {
         long lev = AccountInfoInteger(ACCOUNT_LEVERAGE);
         m1b = ask * SymbolInfoDouble(sym, SYMBOL_TRADE_CONTRACT_SIZE) / (lev > 0 ? lev : 100);
        }
      if(!OrderCalcMargin(ORDER_TYPE_SELL, sym, 1.0, bid, m1s) || m1s <= 0) m1s = m1b;
      for(int side = 0; side < 2; side++)
         for(int h = 0; h < 3; h++)
           {
            if(!InpUseMulti && h != 1) continue;
            int m = side * 3 + h;
            double p = PU(m);
            if(p < InpMinProb) continue;
            string nm = StringFormat("%s%d", side == 0 ? "BUY" : "SELL", HZ[h]);
            if(InpTrendFilter && td != (side == 0 ? 1 : -1))
              {
               if(p > bestP) { bestP = p; rs = nm + ": H1 trend ulta"; }
               continue;
              }
            if(!ProofOK(m))
              {
               if(p > bestP)
                 {
                  bestP = p;
                  rs = hitN[m] < InpMinProofN ? StringFormat("%s: proof %d/%d", nm, hitN[m], InpMinProofN)
                                              : StringFormat("%s: NO EDGE hit %.0f%%", nm, 100 * HitRate(m));
                 }
               continue;
              }
            double b = Barrier(h), tpD = b * InpTPMult, slD = b * InpSLMult;
            if(slD <= 0) continue;
            double ev = (p * tpD - (1.0 - p) * slD - extra) / slD;
            if(ev < InpMinEdgeR)
              {
               if(p > bestP) { bestP = p; rs = StringFormat("%s: edge %.2fR kam", nm, ev); }
               continue;
              }
            double mg = side == 0 ? m1b : m1s;
            double sc = ev * slD * vpp / (MathMax(mg, 1e-6) * MathMax(avgHold[m], 1.0));
            if(sig == 0 || sc > score)
              {
               sig = side == 0 ? 1 : -1;
               sigSide = side;
               sigH = h;
               sigP = p;
               evR = ev;
               score = sc;
              }
           }
      if(sig == 0)
        {
         why = rs;
         return;
        }
      bool agree = true;
      for(int h = 0; h < 3; h++)
         if(PU(sigSide * 3 + h) < InpAgreeProb) agree = false;
      sigA = agree || sigP >= InpHighProb;
      candTime = lastDone;
      why = StringFormat("%s%d signal (%s)", sigSide == 0 ? "BUY" : "SELL", HZ[sigH], sigA ? "A" : "B");
     }
  };

CDesk   *Desk[];
int      ND = 0;

CDesk *FindDesk(string sym)
  {
   for(int d = 0; d < ND; d++)
      if(Desk[d].ok && Desk[d].sym == sym) return Desk[d];
   return NULL;
  }

//==================== POSITIONS / ORDERS ====================
// EA positions + EA pending orders. dir: 0 = any, +1 = buy, -1 = sell. sym "" = all
int CountAll(string sym, int dir)
  {
   int c = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      if(sym != "" && PositionGetString(POSITION_SYMBOL) != sym) continue;
      int d = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
      if(dir != 0 && d != dir) continue;
      c++;
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      if(sym != "" && OrderGetString(ORDER_SYMBOL) != sym) continue;
      long ot = OrderGetInteger(ORDER_TYPE);
      int d = (ot == ORDER_TYPE_BUY_LIMIT || ot == ORDER_TYPE_BUY_STOP) ? 1 : -1;
      if(dir != 0 && d != dir) continue;
      c++;
     }
   return c;
  }

// another symbol already has EA exposure in the same USD direction?
bool UsdClash(string sym, int dir)
  {
   int u = UsdDir(sym, dir);
   if(u == 0) return false;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      string s = PositionGetString(POSITION_SYMBOL);
      if(s == sym) continue;
      int d = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? 1 : -1;
      if(UsdDir(s, d) == u) return true;
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      string s = OrderGetString(ORDER_SYMBOL);
      if(s == sym) continue;
      long ot = OrderGetInteger(ORDER_TYPE);
      int d = (ot == ORDER_TYPE_BUY_LIMIT || ot == ORDER_TYPE_BUY_STOP) ? 1 : -1;
      if(UsdDir(s, d) == u) return true;
     }
   return false;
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

void DeleteOrder(ulong tk, string reason)
  {
   if(!OrderSelect(tk)) return;
   string sym = OrderGetString(ORDER_SYMBOL);
   if(trade.OrderDelete(tk))
      AddTrace(StringFormat("%s %s limit cancel: %s", TS(), sym, reason));
  }

void CloseAll(string reason)
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      DeleteOrder(tk, reason);
     }
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0 || PositionGetInteger(POSITION_MAGIC) != InpMagic) continue;
      ClosePos(tk, reason);
     }
  }

// opposite-side model strong = close (EA trades; manual if allowed) and cancel EA limits
void FlipExit(CDesk *D)
  {
   if(InpFlipProb <= 0) return;
   double pB = D.PU(1), pS = D.PU(4);
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      long mg = PositionGetInteger(POSITION_MAGIC);
      if(!(mg == InpMagic || (mg == 0 && InpManageManual && InpManualFlip))) continue;
      if(PositionGetString(POSITION_SYMBOL) != D.sym) continue;
      bool buy = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
      double opp = buy ? pS : pB;
      if(opp >= InpFlipProb)
         ClosePos(tk, StringFormat("model palta (%s%d %.2f)%s", buy ? "SELL" : "BUY", HZ[1], opp, mg == 0 ? " manual" : ""));
     }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      if(OrderGetString(ORDER_SYMBOL) != D.sym) continue;
      long ot = OrderGetInteger(ORDER_TYPE);
      bool buy = (ot == ORDER_TYPE_BUY_LIMIT || ot == ORDER_TYPE_BUY_STOP);
      double opp = buy ? pS : pB;
      if(opp >= InpFlipProb) DeleteOrder(tk, "model palta");
     }
  }

void ManageOrders()
  {
   int lb = InpLimitBars < 1 ? 1 : InpLimitBars;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      ulong tk = OrderGetTicket(i);
      if(tk == 0 || OrderGetInteger(ORDER_MAGIC) != InpMagic) continue;
      datetime st = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
      if(TimeCurrent() - st >= (long)lb * 60) DeleteOrder(tk, "bhara nahi");
     }
  }

void ManagePositions()
  {
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      ulong tk = PositionGetTicket(i);
      if(tk == 0) continue;
      long mg = PositionGetInteger(POSITION_MAGIC);
      bool mine = (mg == InpMagic);
      bool man = (mg == 0 && InpManageManual);
      if(!mine && !man) continue;
      string sym = PositionGetString(POSITION_SYMBOL);
      CDesk *D = FindDesk(sym);
      if(man && D == NULL) continue;
      bool buy = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY;
      double op = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl = PositionGetDouble(POSITION_SL);
      double tp = PositionGetDouble(POSITION_TP);
      datetime ot = (datetime)PositionGetInteger(POSITION_TIME);
      string cm = PositionGetString(POSITION_COMMENT);
      double bid = SymbolInfoDouble(sym, SYMBOL_BID), ask = SymbolInfoDouble(sym, SYMBOL_ASK);
      if(bid <= 0 || ask <= 0) continue;
      double pt = SymbolInfoDouble(sym, SYMBOL_POINT);
      int dg = (int)SymbolInfoInteger(sym, SYMBOL_DIGITS);
      double minD = (SymbolInfoInteger(sym, SYMBOL_TRADE_STOPS_LEVEL) + 2) * pt;
      double bMid = (D != NULL && D.ready) ? D.Barrier(1) : 0;
      // manual trade without SL / TP: add barrier SL / TP
      if(man && InpManualSLTP && bMid > 0 && (sl <= 0 || tp <= 0))
        {
         double slD = bMid * InpSLMult, tpD = bMid * InpTPMult;
         double nsl = sl, ntp = tp;
         if(sl <= 0)
            nsl = buy ? ((bid - (op - slD) > minD) ? op - slD : bid - slD)
                      : (((op + slD) - ask > minD) ? op + slD : ask + slD);
         if(tp <= 0)
            ntp = buy ? (((op + tpD) - bid > minD) ? op + tpD : bid + tpD)
                      : ((ask - (op - tpD) > minD) ? op - tpD : ask - tpD);
         nsl = NormalizeDouble(nsl, dg);
         ntp = NormalizeDouble(ntp, dg);
         trade.SetTypeFillingBySymbol(sym);
         if(trade.PositionModify(tk, nsl, ntp))
           {
            AddTrace(StringFormat("%s %s manual: SL %.2f TP %.2f lagaya", TS(), sym, nsl, ntp));
            sl = nsl;
            tp = ntp;
           }
        }
      // time stop
      int hold = 0;
      if(InpHoldMult > 0)
        {
         if(mine) hold = (int)MathRound(HoldBars(cm) * InpHoldMult);
         else
            if(InpManualTimeStop) hold = (int)MathRound(HZ[1] * InpHoldMult);
        }
      if(hold > 0 && TimeCurrent() - ot >= (long)hold * 60)
        {
         ClosePos(tk, mine ? "time stop" : "time stop manual");
         continue;
        }
      // breakeven / trailing
      if(mine ? InpBEFrac <= 0 : !InpManualBE) continue;
      double tpD = tp > 0 ? MathAbs(tp - op) : bMid * InpTPMult;
      if(tpD <= 0) continue;
      double frac = InpBEFrac > 0 ? InpBEFrac : 0.6;
      double slD0 = InpTPMult > 0 ? tpD * InpSLMult / InpTPMult : tpD;
      double cur = buy ? bid : ask;
      double gain = buy ? cur - op : op - cur;
      if(gain < frac * tpD) continue;
      double spr = ask - bid;
      double nsl = buy ? op + spr : op - spr;
      if(InpTrailFrac > 0)
        {
         double tr = buy ? cur - InpTrailFrac * slD0 : cur + InpTrailFrac * slD0;
         nsl = buy ? MathMax(nsl, tr) : MathMin(nsl, tr);
        }
      nsl = NormalizeDouble(nsl, dg);
      bool better = buy ? (sl <= 0 || nsl > sl + pt) : (sl <= 0 || nsl < sl - pt);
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
   if(InpUSDGuard && UsdClash(D.sym, D.sig)) lot *= InpUSDMult;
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

bool TradeDone()
  {
   uint rc = trade.ResultRetcode();
   return rc == TRADE_RETCODE_DONE || rc == TRADE_RETCODE_DONE_PARTIAL || rc == TRADE_RETCODE_PLACED;
  }

bool OpenTrade(CDesk *D, int rank)
  {
   if(ordersToday >= InpMaxTradesDay) { D.why = "aaj ke max order ho gaye"; return false; }
   if(CountAll("", 0) >= InpMaxOpen) { D.why = "max khule trade"; return false; }
   if(CountAll(D.sym, 0) >= InpMaxPerSymbol) { D.why = "is symbol par max trade"; return false; }
   if(CountAll(D.sym, -D.sig) > 0) { D.why = "ulti position khuli hai"; return false; }
   if(D.lastEntry > 0 && TimeCurrent() - D.lastEntry < (long)InpMinGapBars * 60) { D.why = "pichhli entry abhi hui"; return false; }
   double ask = SymbolInfoDouble(D.sym, SYMBOL_ASK), bid = SymbolInfoDouble(D.sym, SYMBOL_BID);
   if(ask <= 0 || bid <= 0) return false;
   bool buy = D.sig > 0;
   long stops = SymbolInfoInteger(D.sym, SYMBOL_TRADE_STOPS_LEVEL);
   double b = D.Barrier(D.sigH);
   double minD = (stops + 5) * D.point + (ask - bid);
   double tpD = MathMax(b * InpTPMult, minD), slD = MathMax(b * InpSLMult, minD);
   double price = buy ? ask : bid;
   double lot = CalcLot(D, slD, D.sigA, price);
   if(lot <= 0) { D.why = "lot / margin kam"; return false; }
   string cm = StringFormat("QD %d %s", HZ[D.sigH], D.sigA ? "A" : "B");
   bool okp = false, lim = false;
   if(InpLimitEntry)
     {
      double lp = buy ? bid : ask;
      bool valid = buy ? (ask - lp >= (stops + 1) * D.point) : (lp - bid >= (stops + 1) * D.point);
      if(valid)
        {
         double lsl = NormalizeDouble(buy ? lp - slD : lp + slD, D.digits);
         double ltp = NormalizeDouble(buy ? lp + tpD : lp - tpD, D.digits);
         trade.SetTypeFillingBySymbol(D.sym);
         okp = buy ? trade.BuyLimit(lot, lp, D.sym, lsl, ltp, ORDER_TIME_GTC, 0, cm)
                   : trade.SellLimit(lot, lp, D.sym, lsl, ltp, ORDER_TIME_GTC, 0, cm);
         if(!okp || !TradeDone())
           {
            trade.SetTypeFilling(ORDER_FILLING_RETURN);
            okp = buy ? trade.BuyLimit(lot, lp, D.sym, lsl, ltp, ORDER_TIME_GTC, 0, cm)
                      : trade.SellLimit(lot, lp, D.sym, lsl, ltp, ORDER_TIME_GTC, 0, cm);
           }
         okp = okp && TradeDone();
         if(okp)
           {
            lim = true;
            price = lp;
           }
        }
     }
   if(!okp)
     {
      double sl = NormalizeDouble(buy ? price - slD : price + slD, D.digits);
      double tp = NormalizeDouble(buy ? price + tpD : price - tpD, D.digits);
      trade.SetTypeFillingBySymbol(D.sym);
      okp = buy ? trade.Buy(lot, D.sym, 0, sl, tp, cm) : trade.Sell(lot, D.sym, 0, sl, tp, cm);
      okp = okp && TradeDone();
     }
   if(!okp)
     {
      D.why = StringFormat("order fail %u", trade.ResultRetcode());
      AddTrace(StringFormat("%s %s order fail: %s", TS(), D.sym, trade.ResultRetcodeDescription()));
      return false;
     }
   ordersToday++;
   D.lastEntry = TimeCurrent();
   string side = buy ? "BUY" : "SELL";
   AddTrace(StringFormat("%s #%d %s %s%d %s %.2f lot (%s) p %.2f edge %+.2fR", TS(), rank, D.sym, side, HZ[D.sigH],
                         lim ? "limit" : "market", lot, D.sigA ? "A" : "B", D.sigP, D.evR));
   Journal(lim ? "LIMIT" : "OPEN", D.sym, side, lot, price, D.sigP, D.evR, 0,
           StringFormat("rank %d H%d %s score %.4f", rank, HZ[D.sigH], D.sigA ? "A" : "B", D.score));
   D.why = side + (lim ? " limit lagaya" : " khula");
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

//==================== DAY / WEEK ====================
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
      ordersToday = 0;
      filledToday = 0;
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

void CheckRetrain()
  {
   if(!InpRetrainWeekly) return;
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(t.day_of_week != InpRetrainDow) return;
   int wk = t.year * 100 + t.day_of_year / 7;
   if(wk == retrainWk) return;
   retrainWk = wk;
   for(int d = 0; d < ND; d++)
      if(Desk[d].ok && Desk[d].ready) Desk[d].Train();
   AddTrace(TS() + " hafte ki retraining ho gayi");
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

string OnOff(bool b) { return b ? "ON" : "OFF"; }

void Panel()
  {
   if(MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE)) return;
   int x = InpPanelX, y = InpPanelY, w = 720, lh = 15, row = 0;
   color hd = C'255,140,90', tx = C'220,210,200', dim = C'150,130,120';
   Rect("BG", x, y, w, 10, C'22,12,12', C'110,50,35');
   string st = dayStopped ? "DAY STOP" : (paused ? "PAUSED" : "LIVE");
   color stc = dayStopped ? clrTomato : (paused ? clrGold : clrLime);
   Lbl("R0", x + 8, y + 6 + lh * row, TITLE, hd, 10);
   Lbl("R0S", x + w - 90, y + 6 + lh * row, "[" + st + "]", stc, 10);
   row++;
   Lbl("R1", x + 8, y + 6 + lh * row,
       StringFormat("M1 | %d stumps x 6 model | H %d/%d/%d min | barrier %.1f ATR | net spread %s | limit %s | Kalman %s | learn %s",
                    NF * InpThresholds, HZ[0], HZ[1], HZ[2], InpBarrierATR, OnOff(InpNetLabel), OnOff(InpLimitEntry),
                    OnOff(InpUseKalman), OnOff(learnOn)), dim, 8);
   row++;
   Lbl("R1b", x + 8, y + 6 + lh * row,
       StringFormat("Manual: %s (SL/TP %s, BE %s, palta %s, time %s) | USD guard %s | hafte ki retraining %s",
                    OnOff(InpManageManual), OnOff(InpManualSLTP), OnOff(InpManualBE), OnOff(InpManualFlip),
                    OnOff(InpManualTimeStop), OnOff(InpUSDGuard), OnOff(InpRetrainWeekly)), dim, 8);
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
       StringFormat("Order %d | bhare %d | band %d  W %d / L %d  win %.1f%% | hold %.1f min | turnover %.2fx | khule %d/%d",
                    ordersToday, filledToday, closedToday, winsToday, lossToday, wr, ah, tu, CountAll("", 0), InpMaxOpen), tx, 9);
   row++;
   Lbl("R4", x + 8, y + 6 + lh * row, "------------------- SYMBOLS  (p: 5 / 10 / 20 min) -------------------", dim, 8);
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
      string sg = "-";
      if(D.sig != 0)
         sg = StringFormat("%s%d (%s) p %.2f edge %+.2fR %.3f%%/min", D.sig > 0 ? "BUY" : "SELL", HZ[D.sigH],
                           D.sigA ? "A" : "B", D.sigP, D.evR, 100.0 * D.score);
      color ac = D.sig > 0 ? clrLime : (D.sig < 0 ? clrTomato : tx);
      Lbl(a, x + 8, y + 6 + lh * row,
          StringFormat("%-9s BUY %.2f %.2f %.2f | SELL %.2f %.2f %.2f | %s",
                       D.sym, D.PU(0), D.PU(1), D.PU(2), D.PU(3), D.PU(4), D.PU(5), sg), ac, 9);
      row++;
      bool anyOK = false, anyWait = false;
      for(int m = 0; m < NM; m++)
        {
         if(D.hitN[m] < InpMinProofN) anyWait = true;
         else
            if(D.HitRate(m) >= InpMinHitRate) anyOK = true;
        }
      color rc = anyOK ? clrLime : (anyWait ? clrGold : clrTomato);
      Lbl(b, x + 8, y + 6 + lh * row,
          StringFormat("          %s | khule %d P/L %+.2f | proof BUY %s/%s/%s SELL %s/%s/%s %% | seekha %d",
                       D.why, CountAll(D.sym, 0), SymPL(D.sym), D.ProofTxt(0), D.ProofTxt(1), D.ProofTxt(2),
                       D.ProofTxt(3), D.ProofTxt(4), D.ProofTxt(5), (int)D.learned), rc, 8);
      row++;
     }
   Lbl("R5", x + 8, y + 6 + lh * row, "--------------------------- DECISION TRACE ---------------------------", dim, 8);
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
   CheckRetrain();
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
   ManageOrders();
   ManagePositions();
   Panel();
  }

int OnInit()
  {
   if(InpHorShort < 2 || InpHorMid <= InpHorShort || InpHorLong <= InpHorMid || InpHorLong > 120 ||
      InpBarrierATR <= 0 || InpMinProb <= 0.5 || InpMinProb >= 1.0 || InpWarmBars < 3000 ||
      InpShrink <= 0 || InpTPMult <= 0 || InpSLMult <= 0)
     {
      Print("Inputs galat: horizon 2 <= chhota < beech < lamba <= 120, Barrier > 0, MinProb 0.5 - 1, WarmBars >= 3000");
      return(INIT_PARAMETERS_INCORRECT);
     }
   HZ[0] = InpHorShort;
   HZ[1] = InpHorMid;
   HZ[2] = InpHorLong;
   for(int h = 0; h < 3; h++) BM[h] = InpBarrierATR * MathSqrt((double)HZ[h] / HZ[1]);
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
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   if(t.day_of_week == InpRetrainDow) retrainWk = t.year * 100 + t.day_of_year / 7;
   AddTrace(TS() + " desk shuru, training ho rahi hai");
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
   string sym = HistoryDealGetString(dl, DEAL_SYMBOL);
   double vol = HistoryDealGetDouble(dl, DEAL_VOLUME);
   double px = HistoryDealGetDouble(dl, DEAL_PRICE);
   if(entry == DEAL_ENTRY_IN)
     {
      filledToday++;
      long dt = HistoryDealGetInteger(dl, DEAL_TYPE);
      double m = 0;
      if(OrderCalcMargin(dt == DEAL_TYPE_BUY ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, sym, vol, px, m)) turnToday += m;
      return;
     }
   if(entry != DEAL_ENTRY_OUT && entry != DEAL_ENTRY_OUT_BY) return;
   double pr = HistoryDealGetDouble(dl, DEAL_PROFIT) + HistoryDealGetDouble(dl, DEAL_SWAP) +
               HistoryDealGetDouble(dl, DEAL_COMMISSION);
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
