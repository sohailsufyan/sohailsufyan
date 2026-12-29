//+------------------------------------------------------------------+
//|                                               USDNewsEngine.mq5  |
//|  News alerts only. This EA never opens, changes or closes trades.|
//|                                                                  |
//|  1) Morning + evening update (IST): HIGH impact USD calendar.    |
//|  2) Real time: result of a HIGH impact USD release               |
//|     (actual vs forecast -> USD STRONG / WEAK).                   |
//|  3) Real time: Trump posts, Trump / Fed chair speeches, Fed,     |
//|     tariff, war, gold and BTC headlines (RSS, polled).           |
//|  4) Live USD meter: 1 hour move of the dollar basket.            |
//|                                                                  |
//|  Tools > Options > Expert Advisors > Allow WebRequest for:       |
//|     https://www.trumpstruth.org                                  |
//|     https://news.google.com                                      |
//|     https://investinglive.com                                    |
//|     https://www.federalreserve.gov                               |
//|     https://www.coindesk.com                                     |
//+------------------------------------------------------------------+
#property copyright "USDNewsEngine"
#property version   "1.00"
#property description "USD high impact news: morning/evening update + real time Trump, Fed, gold, BTC alerts. No trading."

input group "=== Subah / Sham update (IST) ==="
input string InpMorning     = "08:00"; // Morning update time (IST, HH:MM)
input string InpEvening     = "17:30"; // Evening update time (IST, HH:MM)
input group "=== Real time news ==="
input bool   InpDataResult  = true;    // USD data result (actual vs forecast)
input bool   InpSpeech      = true;    // Trump / Fed chair speech start
input bool   InpTrumpPosts  = true;    // Trump posts (Truth Social)
input bool   InpHeadlines   = true;    // Fed / tariff / war / gold / BTC headlines
input int    InpPollSec     = 60;      // Each feed is read every N seconds (min 30)
input int    InpMaxAgeMin   = 60;      // No alert for news older than N minutes
input group "=== Alerts ==="
input bool   InpPush        = true;    // Phone notification (MetaQuotes ID)
input bool   InpPopup       = true;    // Popup alert on the PC
input group "=== USD meter ==="
input double InpUsdMovePct  = 0.10;    // USD 1h move (%) for STRONG / WEAK

#define PFX        "UNE_"
#define FEEDS      5
#define NEWS_MAX   8
#define SEEN_MAX   2000
#define PAIRS      5
#define LINE_CHARS 62       // a chart label shows at most 63 characters
#define IST_SEC    19800    // GMT + 5:30

enum ENUM_CAT { CAT_NONE = 0, CAT_FED, CAT_USD, CAT_DATA, CAT_TRADE, CAT_GEO, CAT_GOLD, CAT_BTC, CAT_FISCAL, CAT_SPEECH };

struct CalRow  { ulong id; datetime t; string name; string vals; int usd; bool released; bool speech; };
struct NewsRow { datetime t; string src; string text; int cat; int usd; int asset; };

CalRow   gCal[];
NewsRow  gNews[];                      // newest first, shown on the panel
NewsRow  gHist[];                      // recent alerts, used to drop repeats
string   gQueue[];                     // phone messages waiting to be sent
ulong    gSeen[];
int      gSeenPos = 0;

string   gFeedName[FEEDS], gFeedUrl[FEEDS], gFeedErr[FEEDS];
bool     gFeedOn[FEEDS], gFeedFirst[FEEDS];
datetime gFeedNext[FEEDS];

string   gPair[PAIRS]  = {"EURUSD", "USDJPY", "GBPUSD", "USDCAD", "USDCHF"};
double   gPairW[PAIRS] = {-0.576, 0.136, -0.119, 0.091, 0.036};   // ICE dollar index weights
string   gPairSym[PAIRS];

ulong    gChangeId = 0;
bool     gChangeReady = false, gCalLoaded = false;
datetime gCalRetry = 0, gLastPush = 0, gBatchT = 0;
string   gBatch = "";
int      gBatchScore = 0;
double   gUsdPct = 0.0;
bool     gUsdOk = false, gPushWarned = false;
int      gInits = 0, gLines = 0, gMorningSec = 0, gEveningSec = 0;

//+------------------------------------------------------------------+
//| Text helpers                                                     |
//+------------------------------------------------------------------+
ulong Hash(string s)
{
   ulong h = 1469598103934665603;
   int n = StringLen(s);
   for(int i = 0; i < n; i++)
   {
      h ^= (ulong)StringGetCharacter(s, i);
      h *= 1099511628211;
   }
   return h;
}

// true the first time a key is met
bool MarkNew(string key)
{
   ulong h = Hash(key);
   int n = ArraySize(gSeen);
   for(int i = 0; i < n; i++) if(gSeen[i] == h) return false;
   if(n < SEEN_MAX) { ArrayResize(gSeen, n + 1, 256); gSeen[n] = h; }
   else { gSeen[gSeenPos] = h; gSeenPos = (gSeenPos + 1) % SEEN_MAX; }
   return true;
}

// HTML entities -> characters, tags removed, spaces collapsed
string CleanText(string s)
{
   StringReplace(s, "<![CDATA[", "");
   StringReplace(s, "]]>", "");
   for(int pass = 0; pass < 2; pass++) // some feeds escape twice
   {
      StringReplace(s, "&lt;", "<");
      StringReplace(s, "&gt;", ">");
      StringReplace(s, "&quot;", "\"");
      StringReplace(s, "&apos;", "'");
      StringReplace(s, "&nbsp;", " ");
      StringReplace(s, "&amp;", "&");
   }
   int p = StringFind(s, "&#");
   while(p >= 0)
   {
      int e = StringFind(s, ";", p);
      if(e < 0 || e - p > 8) { p = StringFind(s, "&#", p + 2); continue; }
      string num = StringSubstr(s, p + 2, e - p - 2);
      int code = 0;
      if(StringGetCharacter(num, 0) == 'x' || StringGetCharacter(num, 0) == 'X')
      {
         for(int i = 1; i < StringLen(num); i++)
         {
            int c = (int)StringGetCharacter(num, i);
            int d = (c >= '0' && c <= '9') ? c - '0' : ((c >= 'a' && c <= 'f') ? c - 'a' + 10 : ((c >= 'A' && c <= 'F') ? c - 'A' + 10 : 0));
            code = code * 16 + d;
         }
      }
      else code = (int)StringToInteger(num);
      string ch = (code >= 32 && code < 65536) ? ShortToString((ushort)code) : " ";
      s = StringSubstr(s, 0, p) + ch + StringSubstr(s, e + 1);
      p = StringFind(s, "&#", p + 1);
   }
   // typographic characters -> plain ones (they do not show in every label font)
   StringReplace(s, ShortToString(0x2018), "'");
   StringReplace(s, ShortToString(0x2019), "'");
   StringReplace(s, ShortToString(0x201C), "\"");
   StringReplace(s, ShortToString(0x201D), "\"");
   StringReplace(s, ShortToString(0x2013), "-");
   StringReplace(s, ShortToString(0x2014), "-");
   StringReplace(s, ShortToString(0x2026), "...");
   StringReplace(s, ShortToString(0x00A0), " ");
   string out = "";
   int n = StringLen(s), from = 0;
   bool tag = false;
   for(int i = 0; i < n; i++)
   {
      ushort c = StringGetCharacter(s, i);
      if(c == '<' && !tag)      { out += StringSubstr(s, from, i - from) + " "; tag = true; }
      else if(c == '>' && tag)  { tag = false; from = i + 1; }
      else if(c < 32 && !tag)   { out += StringSubstr(s, from, i - from) + " "; from = i + 1; }
   }
   if(!tag && from < n) out += StringSubstr(s, from);
   while(StringReplace(out, "  ", " ") > 0) { }
   StringTrimLeft(out);
   StringTrimRight(out);
   return out;
}

// " lower case words with single spaces " so that whole words can be searched
string Norm(string s)
{
   StringToLower(s);
   StringReplace(s, "u.s.", "us");
   int n = StringLen(s);
   for(int i = 0; i < n; i++)
   {
      ushort c = StringGetCharacter(s, i);
      if(!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'))) StringSetCharacter(s, i, ' ');
   }
   s = " " + s + " ";
   while(StringReplace(s, "  ", " ") > 0) { }
   return s;
}

// first position of a whole word / phrase; "word*" also finds longer forms
int FindWord(string txt, string w, int start = 0)
{
   int n = StringLen(w);
   if(n > 0 && StringGetCharacter(w, n - 1) == '*') return StringFind(txt, " " + StringSubstr(w, 0, n - 1), start);
   return StringFind(txt, " " + w + " ", start);
}

bool HasAny(string txt, string list)
{
   string w[];
   int n = StringSplit(list, '|', w);
   for(int i = 0; i < n; i++) if(FindWord(txt, w[i]) >= 0) return true;
   return false;
}

// distance from a word of list A to the nearest following word of list B, -1 if none
// ("gold plunges as dollar surges": for gold the nearest move is "plunges")
int NearDist(string txt, string listA, string listB)
{
   string a[], b[];
   int na = StringSplit(listA, '|', a), nb = StringSplit(listB, '|', b), best = -1;
   for(int i = 0; i < na; i++)
   {
      int p = FindWord(txt, a[i]);
      while(p >= 0)
      {
         for(int j = 0; j < nb; j++)
         {
            int q = FindWord(txt, b[j], p + 1);
            if(q >= 0 && (best < 0 || q - p < best)) best = q - p;
         }
         p = FindWord(txt, a[i], p + 1);
      }
   }
   return best;
}

//+------------------------------------------------------------------+
//| Headline rules                                                   |
//+------------------------------------------------------------------+
#define W_UP    "surge*|soar*|jump*|spike*|rallies|rally|rallied|record high|all time high|highest"
#define W_DOWN  "slide*|plunge*|tumble*|slump*|sink|sinks|crash*|drop|drops|breaks below|selloff|lowest|plummet*"
#define W_FXUP  "gains|gain|climbs|climb|rises|strengthens|firms|higher|extends gain*"
#define W_FXDN  "falls|weakens|weaker|loses|lower|extends loss*"
#define W_USD   "dollar|dxy|greenback"
#define W_GOLD  "gold|bullion"
#define W_BTC   "bitcoin|btc"

int MoveDir(string t, string asset, bool fx)
{
   int up = NearDist(t, asset, fx ? W_UP + "|" + W_FXUP : W_UP);
   int dn = NearDist(t, asset, fx ? W_DOWN + "|" + W_FXDN : W_DOWN);
   if(up > 34) up = -1;                // too far away: the move belongs to something else
   if(dn > 34) dn = -1;
   if(up < 0 && dn < 0) return 0;
   if(up < 0) return -1;
   if(dn < 0) return 1;
   return (up < dn) ? 1 : -1;
}

// expected effect of the headline on the dollar: +1 strong, -1 weak, 0 not clear
int UsdDir(string t, int cat, bool trump)
{
   if(trump)
   {
      // Trump on the Fed is nearly always pressure for lower rates
      if(cat == CAT_FED && HasAny(t, "lower|lowest|cut|cuts|too high|too late|zero|ridiculous|reduce|fire|fired|resign")) return -1;
      if(cat == CAT_FED || cat == CAT_TRADE || cat == CAT_GEO) return 0;
   }
   int d = MoveDir(t, W_USD, true);
   if(d != 0) return d;
   bool pos = HasAny(t, "rate hike*|hike bets|hikes rates|hike rates|raises rates|raise rates|raises interest rates|hawkish|higher for longer|"
                        "inflation accelerates|inflation jumps|inflation rises|inflation heats up|hot inflation|hotter|"
                        "strong dollar|stronger dollar|firm dollar|firmer dollar|yields rise|yields jump|yields surge|yields climb|"
                        "strong jobs|unemployment falls|jobless claims fall");
   bool neg = HasAny(t, "rate cut*|cuts rates|cut rates|cuts interest rates|lowers rates|dovish|"
                        "inflation cools|inflation slows|inflation eases|inflation falls|cooler inflation|"
                        "weak dollar|weaker dollar|softer dollar|yields fall|yields drop|yields slide|yields tumble|"
                        "weak jobs|unemployment rises|jobless claims rise|recession|government shutdown|downgrade*|fed independence");
   if(pos == neg) return 0;
   // "no rate cut", "hopes fade": the plain reading would be wrong
   if(HasAny(t, "no|not|rule out|rules out|ruled out|fade|fades|unlikely|less likely|delay|delays|fewer|against|pare|pares|skip|skips|avoid*|if|could|may|end|ends")) return 0;
   return pos ? 1 : -1;
}

int Classify(string t, bool trump)
{
   if(trump)
   {
      if(HasAny(t, "interest rate*|federal reserve|the fed|fed|fomc|powell|warsh|rate cut*|rate hike*")) return CAT_FED;
      if(HasAny(t, "tariff*|trade deal|trade war|trade agreement|sanction*|export control*")) return CAT_TRADE;
      if(HasAny(t, "military strike*|precision strike*|airstrike*|air strike*|missile*|bomb|bombs|bombed|bombing|nuclear|ceasefire|cease fire|"
                   "hormuz|invasion|iran|declare war|declared war|southern command|central command")) return CAT_GEO;
      if(HasAny(t, "bitcoin|crypto*|stablecoin*")) return CAT_BTC;
      if(HasAny(t, "gold price*|gold reserve*|fort knox")) return CAT_GOLD;
      if(HasAny(t, "dollar|us dollar|inflation|treasury bond*|oil price*|stock market")) return CAT_USD;
      if(HasAny(t, "press conference|address the nation|address to the nation|major announcement|big announcement|will be speaking|be making a speech")) return CAT_SPEECH;
      return CAT_NONE;
   }
   // explainers, opinion, retail price pages, promotions
   if(HasAny(t, "opinion|chart of the day|technical analysis|prop trad*|rate today|price today|photos|catch up|here s|what to know|what s next|"
                "explainer|explained|podcast|review|how|why|final trade|option expir*|kickstarting|charts that|strategists|analyst*|sees|forecast*|"
                "prediction*|predict*|column|editorial|que saber")) return CAT_NONE;
   if(HasAny(t, "australian dollar|canadian dollar|singapore dollar|hong kong dollar|new zealand dollar|aussie dollar|billion dollar|million dollar")) return CAT_NONE;
   if(MoveDir(t, W_GOLD, false) != 0) return CAT_GOLD;
   if(MoveDir(t, W_BTC, false) != 0) return CAT_BTC;
   if(HasAny(t, "strategic bitcoin reserve|spot bitcoin etf*|mt gox|clarity act|genius act")) return CAT_BTC;
   if(HasAny(t, "bitcoin|crypto|exchange") && HasAny(t, "hacked|hack|stolen|halts withdrawals|bankruptcy")) return CAT_BTC;
   bool mild = HasAny(t, "steady|little changed|edges|edge|pauses|flat|consolidates");
   if(!mild && MoveDir(t, W_USD, true) != 0) return CAT_USD;
   if(HasAny(t, "cpi|ppi|pce|inflation|payrolls|jobs report|jobless claims|unemployment|retail sales|gdp") && HasAny(t, "us|fed|american") &&
      HasAny(t, "hot|hotter|cool*|rises|rose|falls|fell|jump*|accelerat*|slows|slowed|unexpectedly|beats|misses|tops|surge*|plunge*")) return CAT_DATA;
   if(HasAny(t, "fed|federal reserve|fomc|federal open market committee|powell|warsh") &&
      !HasAny(t, "eye|eyes|ahead|loom|looms|await|awaits|run up|preview|focus") &&
      HasAny(t, "cut|cuts|hike|hikes|raises|holds|hold|statement|minutes|emergency|fires|fired|fire|ousts|resigns|resign|hawkish|dovish|"
                "signals|warns|says|decision|economic projections|rates unchanged")) return CAT_FED;
   if(HasAny(t, "tariff*|trade war|trade deal|trade truce|trade talks|chip curbs|export curbs|sanctions") &&
      HasAny(t, "trump|us|china|white house|washington") &&
      HasAny(t, "announce*|impose*|sign|signs|slaps|raises|hikes|new|secure*|extend*|threaten*|pauses|suspend*|ends|reach|reaches|collapse*|become law|strikes down|blocks|vows|tougher")) return CAT_TRADE;
   if(!mild && !HasAny(t, "beyond|shrug*|never") && HasAny(t, "us|usa|trump|israel|iran|russia|china|taiwan|hormuz|nato|north korea|cuba") &&
      HasAny(t, "launches|strikes cuba|strikes iran|strikes venezuela|strikes russia|strikes ukraine|strikes china|strikes taiwan|strikes israel|attacks|bombs|invades|invasion|declares war|fires missile*|missile attack*|nuclear test|"
                "blockade|ceasefire|cease fire|retaliat*|airstrikes on|military strike*|peace deal|escalation")) return CAT_GEO;
   if(HasAny(t, "government shutdown|debt ceiling|credit rating") && HasAny(t, "us|moody s|fitch|congress|senate|trump")) return CAT_FISCAL;
   return CAT_NONE;
}

string CatName(int c)
{
   switch(c)
   {
      case CAT_FED:    return "FED";
      case CAT_USD:    return "USD";
      case CAT_DATA:   return "US DATA";
      case CAT_TRADE:  return "TARIFF/TRADE";
      case CAT_GEO:    return "WAR/GEO";
      case CAT_GOLD:   return "GOLD";
      case CAT_BTC:    return "BTC";
      case CAT_FISCAL: return "US GOVT";
      case CAT_SPEECH: return "SPEECH";
   }
   return "NEWS";
}

// verdict of a headline. It is a reading of the words, so the live USD meter is always sent with it.
string Verdict(int cat, int usd, int asset)
{
   string a = "";
   if(asset != 0) a = (cat == CAT_BTC ? "BTC " : "GOLD ") + (asset > 0 ? "UP" : "DOWN");
   string u = (usd > 0) ? "USD STRONG -> Gold/BTC pressure DOWN" : ((usd < 0) ? "USD WEAK -> Gold/BTC support UP" : "");
   if(a != "" && usd != 0) return a + ", USD " + (usd > 0 ? "STRONG" : "WEAK");
   if(a != "") return a;
   if(u != "") return u;
   return (cat == CAT_GEO) ? "USD NOT CLEAR, Gold/BTC fast move risk" : "USD NOT CLEAR";
}

//+------------------------------------------------------------------+
//| Time helpers                                                     |
//+------------------------------------------------------------------+
long     SrvOffset()          { return (long)MathRound((double)((long)TimeTradeServer() - (long)TimeGMT()) / 900.0) * 900; }
datetime SrvToIst(datetime t) { return (datetime)((long)t - SrvOffset() + IST_SEC); }
datetime GmtToIst(datetime t) { return (datetime)((long)t + IST_SEC); }
string   Hm(datetime ist)     { return TimeToString(ist, TIME_MINUTES); }

int ParseHm(string s, int def)
{
   int p = StringFind(s, ":");
   if(p <= 0) return def;
   int h = (int)StringToInteger(StringSubstr(s, 0, p)), m = (int)StringToInteger(StringSubstr(s, p + 1));
   return (h < 0 || h > 23 || m < 0 || m > 59) ? def : h * 3600 + m * 60;
}

// "Tue, 29 Dec 2026 18:18:38 GMT" / "+0000" / "-0500" -> GMT, 0 if not readable
datetime ParseRssDate(string s)
{
   StringTrimLeft(s);
   StringTrimRight(s);
   int c = StringFind(s, ",");
   if(c >= 0) s = StringSubstr(s, c + 1);
   StringTrimLeft(s);
   string p[];
   if(StringSplit(s, ' ', p) < 4) return 0;
   string mons = "janfebmaraprmayjunjulaugsepoctnovdec", mo = StringSubstr(p[1], 0, 3);
   StringToLower(mo);
   int m = StringFind(mons, mo);
   if(m < 0 || StringLen(mo) != 3) return 0;
   MqlDateTime d;
   ZeroMemory(d);
   d.year = (int)StringToInteger(p[2]);
   d.mon  = m / 3 + 1;
   d.day  = (int)StringToInteger(p[0]);
   string h[];
   int n = StringSplit(p[3], ':', h);
   if(n < 2 || d.year < 2000 || d.day < 1) return 0;
   d.hour = (int)StringToInteger(h[0]);
   d.min  = (int)StringToInteger(h[1]);
   d.sec  = (n > 2) ? (int)StringToInteger(h[2]) : 0;
   long t = (long)StructToTime(d);
   if(ArraySize(p) > 4 && StringLen(p[4]) == 5)
   {
      ushort sg = StringGetCharacter(p[4], 0);
      long off = StringToInteger(StringSubstr(p[4], 1, 2)) * 3600 + StringToInteger(StringSubstr(p[4], 3, 2)) * 60;
      if(sg == '+') t -= off;
      if(sg == '-') t += off;
   }
   return (datetime)t;
}

//+------------------------------------------------------------------+
//| Alerts: popup + phone. The phone allows 10 messages per minute.  |
//+------------------------------------------------------------------+
string Cut(string s, int n) { return (StringLen(s) <= n) ? s : StringSubstr(s, 0, n - 3) + "..."; }

void Notify(string msg)
{
   msg = Cut(msg, 250);
   Print(msg);
   if(InpPopup) Alert(msg);
   if(!InpPush) return;
   if(!TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED))
   {
      if(!gPushWarned) Print("Phone push is OFF: Tools > Options > Notifications, enable it and enter your MetaQuotes ID.");
      gPushWarned = true;
      return;
   }
   int n = ArraySize(gQueue);
   ArrayResize(gQueue, n + 1);
   gQueue[n] = msg;
}

void FlushQueue()
{
   int n = ArraySize(gQueue);
   if(n == 0 || TimeLocal() - gLastPush < 7) return;
   gLastPush = TimeLocal();
   ResetLastError();
   if(!SendNotification(gQueue[0]))
   {
      int err = GetLastError();
      if(err == 4518) return;          // too frequent: try the same message again
      Print("Phone push failed, error ", err);
   }
   for(int i = 1; i < n; i++) gQueue[i - 1] = gQueue[i];
   ArrayResize(gQueue, n - 1);
}

//+------------------------------------------------------------------+
//| Live USD meter                                                   |
//+------------------------------------------------------------------+
void FindPairs()
{
   int total = SymbolsTotal(false);
   for(int k = 0; k < PAIRS; k++)
   {
      gPairSym[k] = "";
      for(int i = 0; i < total; i++)
      {
         string s = SymbolName(i, false), up = s;
         StringToUpper(up);
         int p = StringFind(up, gPair[k]);
         if(p < 0 || p > 2) continue;                 // allows a short broker prefix
         if(SymbolInfoInteger(s, SYMBOL_TRADE_MODE) == SYMBOL_TRADE_MODE_DISABLED) continue;
         if(gPairSym[k] == "" || StringLen(s) < StringLen(gPairSym[k])) gPairSym[k] = s;
      }
      if(gPairSym[k] != "") SymbolSelect(gPairSym[k], true);
   }
}

void UpdateUsd()
{
   double sum = 0.0, w = 0.0;
   for(int k = 0; k < PAIRS; k++)
   {
      if(gPairSym[k] == "") continue;
      double bid = SymbolInfoDouble(gPairSym[k], SYMBOL_BID);
      datetime tk = (datetime)SymbolInfoInteger(gPairSym[k], SYMBOL_TIME);
      double old = iOpen(gPairSym[k], PERIOD_M5, 12);
      if(bid <= 0.0 || old <= 0.0 || TimeTradeServer() - tk > 900) continue;   // no data or market closed
      sum += gPairW[k] * (bid / old - 1.0) * 100.0;
      w   += MathAbs(gPairW[k]);
   }
   gUsdOk  = (w >= 0.5);               // at least EURUSD
   gUsdPct = gUsdOk ? sum / w : 0.0;
}

int UsdState() { return !gUsdOk ? 0 : ((gUsdPct >= InpUsdMovePct) ? 1 : ((gUsdPct <= -InpUsdMovePct) ? -1 : 0)); }

string UsdMeter()
{
   if(!gUsdOk) return "USD live: no price";
   int s = UsdState();
   return "USD live 1h " + (gUsdPct >= 0.0 ? "+" : "") + DoubleToString(gUsdPct, 2) + "% " + (s > 0 ? "STRONG" : (s < 0 ? "WEAK" : "FLAT"));
}

//+------------------------------------------------------------------+
//| Economic calendar (built into MT5), USD only                     |
//+------------------------------------------------------------------+
string CalVal(long v, const MqlCalendarEvent &ev)
{
   if(v == LONG_MIN) return "-";
   string s = DoubleToString((double)v / 1000000.0, (int)MathMin(4, ev.digits));
   if(ev.multiplier == CALENDAR_MULTIPLIER_THOUSANDS) s += "K";
   if(ev.multiplier == CALENDAR_MULTIPLIER_MILLIONS)  s += "M";
   if(ev.multiplier == CALENDAR_MULTIPLIER_BILLIONS)  s += "B";
   if(ev.multiplier == CALENDAR_MULTIPLIER_TRILLIONS) s += "T";
   if(ev.unit == CALENDAR_UNIT_PERCENT) s += "%";
   return s;
}

// speeches that count even when the calendar rates them as moderate
bool KeySpeech(string name)
{
   string t = Norm(name);
   return HasAny(t, "trump|us president|fed chair|fed chairman|fomc press conference") && HasAny(t, "speech|speaks|testimony|press conference|address");
}

bool Wanted(const MqlCalendarEvent &ev) { return ev.importance == CALENDAR_IMPORTANCE_HIGH || KeySpeech(ev.name); }

int ImpactUsd(const MqlCalendarValue &v)
{
   if(v.impact_type == CALENDAR_IMPACT_POSITIVE) return 1;
   if(v.impact_type == CALENDAR_IMPACT_NEGATIVE) return -1;
   return 0;
}

void FillRow(CalRow &r, const MqlCalendarValue &v, const MqlCalendarEvent &ev)
{
   r.id       = v.id;
   r.t        = v.time;
   r.name     = ev.name;
   r.released = (v.actual_value != LONG_MIN);
   r.usd      = r.released ? ImpactUsd(v) : 0;
   r.speech   = (ev.type == CALENDAR_TYPE_EVENT && ev.time_mode == CALENDAR_TIMEMODE_DATETIME);
   r.vals     = "";
   if(r.released) r.vals += "A " + CalVal(v.actual_value, ev) + " ";
   if(v.forecast_value != LONG_MIN) r.vals += "F " + CalVal(v.forecast_value, ev) + " ";
   if(v.prev_value != LONG_MIN)     r.vals += "P " + CalVal(v.prev_value, ev);
   StringTrimRight(r.vals);
}

// last 12 hours + next 24 hours
bool LoadCalendar()
{
   MqlCalendarValue v[];
   datetime now = TimeTradeServer();
   ResetLastError();
   int got = CalendarValueHistory(v, now - 12 * 3600, now + 24 * 3600, NULL, "USD");
   int err = GetLastError();
   if(got <= 0 && err != 0) { Print("Calendar not ready, error ", err, ". Trying again."); return false; }
   ArrayResize(gCal, 0);
   for(int i = 0; i < got; i++)
   {
      MqlCalendarEvent ev;
      if(!CalendarEventById(v[i].event_id, ev) || !Wanted(ev)) continue;
      int n = ArraySize(gCal);
      ArrayResize(gCal, n + 1);
      FillRow(gCal[n], v[i], ev);
   }
   for(int a = 1; a < ArraySize(gCal); a++)         // by time
      for(int b = a; b > 0 && gCal[b].t < gCal[b - 1].t; b--)
      {
         CalRow x = gCal[b];
         gCal[b] = gCal[b - 1];
         gCal[b - 1] = x;
      }
   gCalLoaded = true;
   return true;
}

// one phone message holds 255 characters, so a long list goes out in parts
void SendDigest(bool morning)
{
   datetime now = TimeTradeServer();
   string head = (morning ? "SUBAH UPDATE " : "SHAM UPDATE ") + StringSubstr(TimeToString(SrvToIst(now), TIME_DATE), 8) + "." + StringSubstr(TimeToString(SrvToIst(now), TIME_DATE), 5, 2) + " | " + UsdMeter() + " | ";
   string msg = head;
   int next = 0;
   for(int pass = 0; pass < 2; pass++)              // 0 = coming news, 1 = results of the last 12 hours
      for(int i = 0; i < ArraySize(gCal); i++)
      {
         bool ahead = (gCal[i].t > now);
         if(ahead != (pass == 0) || (!ahead && !gCal[i].released)) continue;
         if(ahead) next++;
         if(pass == 0 && next == 0) continue;
         string item = (pass == 0 ? "" : "DONE ") + Hm(SrvToIst(gCal[i].t)) + " " + Cut(gCal[i].name, 45) + (gCal[i].vals != "" ? " " + gCal[i].vals : "") +
                       (gCal[i].usd > 0 ? " USD STRONG" : (gCal[i].usd < 0 ? " USD WEAK" : "")) + "; ";
         if(StringLen(msg) + StringLen(item) > 245) { Notify(msg); msg = (morning ? "SUBAH UPDATE (more) " : "SHAM UPDATE (more) "); }
         msg += item;
      }
   if(next == 0) msg += "Agle 24 ghante me koi high impact USD news nahi.";
   Notify(msg);
}

void CheckDigest()
{
   long ist = (long)GmtToIst(TimeGMT());
   double day = (double)(ist / 86400);
   int sec = (int)(ist % 86400);
   for(int k = 0; k < 2; k++)
   {
      int slot = (k == 0) ? gMorningSec : gEveningSec;
      string gv = PFX + (k == 0 ? "MORNING" : "EVENING");
      if(sec < slot || sec >= slot + 3 * 3600) continue;          // PC was off: still sent up to 3 hours late
      if(GlobalVariableCheck(gv) && GlobalVariableGet(gv) == day) continue;
      if(TimeLocal() < gCalRetry) return;
      if(!LoadCalendar()) { gCalRetry = TimeLocal() + 30; return; }
      GlobalVariableSet(gv, day);
      GlobalVariablesFlush();
      SendDigest(k == 0);
   }
}

// a released number: all results of the same minute go out as one message
void PollResults()
{
   MqlCalendarValue v[];
   if(!gChangeReady)
   {
      CalendarValueLast(gChangeId, v, NULL, "USD");  // first call only reads the current change id
      gChangeReady = (gChangeId > 0);
      return;
   }
   int got = CalendarValueLast(gChangeId, v, NULL, "USD");
   datetime now = TimeTradeServer();
   for(int i = 0; i < got; i++)
   {
      MqlCalendarEvent ev;
      if(v[i].actual_value == LONG_MIN || !CalendarEventById(v[i].event_id, ev) || !Wanted(ev)) continue;
      for(int k = 0; k < ArraySize(gCal); k++) if(gCal[k].id == v[i].id) FillRow(gCal[k], v[i], ev);
      if(!InpDataResult || MathAbs((double)((long)now - (long)v[i].time)) > 1800) continue;   // old revision
      if(!MarkNew("C" + IntegerToString((long)v[i].id))) continue;
      CalRow r;
      FillRow(r, v[i], ev);
      if(gBatch == "") { gBatchT = TimeLocal(); gBatchScore = 0; }
      gBatchScore += r.usd;
      gBatch += Cut(r.name, 34) + " " + r.vals + (r.usd > 0 ? " (USD+)" : (r.usd < 0 ? " (USD-)" : "")) + "; ";
   }
   if(gBatch != "" && TimeLocal() - gBatchT >= 3)
   {
      string res = (gBatchScore > 0) ? "USD STRONG -> Gold/BTC pressure DOWN" : ((gBatchScore < 0) ? "USD WEAK -> Gold/BTC support UP" : "USD MIXED / as expected");
      Notify("US DATA: " + res + " | " + Cut(gBatch, 170));
      gBatch = "";
   }
}

void CheckSpeeches()
{
   if(!InpSpeech) return;
   datetime now = TimeTradeServer();
   for(int i = 0; i < ArraySize(gCal); i++)
      if(gCal[i].speech && now >= gCal[i].t && now - gCal[i].t < 600 && MarkNew("S" + IntegerToString((long)gCal[i].id)))
         Notify("LIVE NOW: " + gCal[i].name + " | Gold/BTC fast move risk | " + UsdMeter());
}

//+------------------------------------------------------------------+
//| RSS feeds                                                        |
//+------------------------------------------------------------------+
void SetFeed(int i, string name, string url, bool on)
{
   gFeedName[i] = name; gFeedUrl[i] = url; gFeedOn[i] = on; gFeedErr[i] = "";
   gFeedFirst[i] = (gInits == 0 || !on);  // a timeframe change keeps the memory, so nothing is missed
   gFeedNext[i] = TimeLocal() + 2 + i * 3;
}

bool HttpGet(int f, string &out)
{
   char data[], res[];
   string rh;
   ResetLastError();
   int code = WebRequest("GET", gFeedUrl[f], "User-Agent: Mozilla/5.0\r\n", 6000, data, res, rh);
   int err = GetLastError();
   if(code == 200) { out = CharArrayToString(res, 0, WHOLE_ARRAY, CP_UTF8); gFeedErr[f] = ""; return true; }
   string why = (code == -1 && err == 4014) ? "URL not allowed" : ((code == -1) ? "error " + IntegerToString(err) : "HTTP " + IntegerToString(code));
   if(gFeedErr[f] != why)
   {
      int p = StringFind(gFeedUrl[f], "/", 8);
      Print(gFeedName[f], " feed: ", why, ". Check Tools > Options > Expert Advisors > Allow WebRequest: ", StringSubstr(gFeedUrl[f], 0, p));
   }
   gFeedErr[f] = why;
   return false;
}

string TagText(string item, string tag)
{
   int a = StringFind(item, "<" + tag);
   if(a < 0) return "";
   a = StringFind(item, ">", a);
   int b = StringFind(item, "</" + tag + ">", a);
   return (a < 0 || b < 0) ? "" : StringSubstr(item, a + 1, b - a - 1);
}

// same story from another outlet: at least 60% of the longer words are shared
bool Similar(string a, string b)
{
   string w[];
   string na = Norm(a), nb = Norm(b);
   if(StringLen(na) > StringLen(nb)) { string x = na; na = nb; nb = x; }
   StringTrimLeft(na);
   StringTrimRight(na);
   int n = StringSplit(na, ' ', w), all = 0, hit = 0;
   for(int i = 0; i < n; i++)
   {
      if(StringLen(w[i]) < 4) continue;
      all++;
      if(FindWord(nb, w[i]) >= 0) hit++;
   }
   return all >= 3 && hit * 10 >= all * 6;
}

bool Repeat(const NewsRow &r, bool trump)
{
   for(int i = 0; i < ArraySize(gHist); i++)
   {
      long gap = (long)MathAbs((double)((long)r.t - (long)gHist[i].t));
      if(gap < 6 * 3600 && Similar(r.text, gHist[i].text)) return true;
      // Fed, US data and US government headlines are never held back by an earlier one
      if(trump || gHist[i].src == "TRUMP POST" || r.cat == CAT_FED || r.cat == CAT_DATA || r.cat == CAT_FISCAL) continue;
      if(r.cat != gHist[i].cat || r.usd != gHist[i].usd || r.asset != gHist[i].asset) continue;
      if(gap < ((r.cat == CAT_GEO) ? 2700 : 600)) return true;    // many outlets write about the same event
   }
   return false;
}

void AddNews(const NewsRow &r)
{
   int n = ArraySize(gNews), at = 0;
   while(at < n && gNews[at].t >= r.t) at++;
   if(at < NEWS_MAX)
   {
      if(n < NEWS_MAX) { ArrayResize(gNews, n + 1); n++; }
      for(int i = n - 1; i > at; i--) gNews[i] = gNews[i - 1];
      gNews[at] = r;
   }
   int h = ArraySize(gHist);
   if(h >= 60) { for(int i = 1; i < h; i++) gHist[i - 1] = gHist[i]; h--; }
   ArrayResize(gHist, h + 1);
   gHist[h] = r;
}

void ParseFeed(int f, string xml)
{
   bool trump = (f == 0), first = gFeedFirst[f];
   datetime now = TimeGMT();
   int p = StringFind(xml, "<item"), items = 0;
   while(p >= 0)
   {
      int e = StringFind(xml, "</item>", p);
      if(e < 0) break;
      string item = StringSubstr(xml, p, e - p);
      p = StringFind(xml, "<item", e);
      items++;
      string key = TagText(item, "guid");
      if(key == "") key = TagText(item, "link");
      if(key == "") key = TagText(item, "title");
      if(!MarkNew(key)) continue;
      datetime t = ParseRssDate(CleanText(TagText(item, "pubDate")));
      if(t == 0 || now - t > (first ? 12 * 3600 : InpMaxAgeMin * 60)) continue;
      string title = CleanText(TagText(item, "title"));
      string body = title;
      NewsRow r;
      r.src = trump ? "TRUMP POST" : gFeedName[f];
      if(f == 1)                        // Google News: "headline - Outlet"
      {
         int k = -1, q = StringFind(title, " - ");
         while(q >= 0) { k = q; q = StringFind(title, " - ", q + 3); }
         if(k > 0) { r.src = StringSubstr(title, k + 3); body = StringSubstr(title, 0, k); }
      }
      if(!trump && StringGetCharacter(body, StringLen(body) - 1) == '?') continue;
      string s = Norm(body);
      r.t     = (t > now) ? now : t;
      r.text  = body;
      r.cat   = Classify(s, trump);
      if(r.cat == CAT_NONE) continue;
      r.usd   = UsdDir(s, r.cat, trump);
      r.asset = (trump || (r.cat != CAT_GOLD && r.cat != CAT_BTC)) ? 0 : MoveDir(s, r.cat == CAT_GOLD ? W_GOLD : W_BTC, false);
      if(Repeat(r, trump)) continue;
      AddNews(r);
      if(first) continue;               // at the start old news only fills the panel
      string tail = " | " + Verdict(r.cat, r.usd, r.asset) + " | " + UsdMeter() + " | " + Hm(GmtToIst(r.t)) + " IST";
      string head = "[" + CatName(r.cat) + "] " + r.src + ": ";
      Notify(head + Cut(r.text, 250 - StringLen(head) - StringLen(tail)) + tail);
   }
   if(items > 0) gFeedFirst[f] = false;
   else gFeedErr[f] = "no items";
}

// one feed per second at most, so the timer is never blocked for long
void PollFeeds()
{
   datetime now = TimeLocal();
   for(int f = 0; f < FEEDS; f++)
   {
      if(!gFeedOn[f] || now < gFeedNext[f]) continue;
      string xml = "";
      bool ok = HttpGet(f, xml);
      if(ok) ParseFeed(f, xml);
      gFeedNext[f] = TimeLocal() + (ok ? MathMax(30, InpPollSec) : 120);
      return;
   }
}

//+------------------------------------------------------------------+
//| Panel                                                            |
//+------------------------------------------------------------------+
void Line(string txt, color c)
{
   string n = PFX + "L" + IntegerToString(gLines);
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_XDISTANCE, 20);
      ObjectSetInteger(0, n, OBJPROP_YDISTANCE, 30 + gLines * 17);
      ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, n, OBJPROP_FONT, "Consolas");
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   }
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetString(0, n, OBJPROP_TEXT, txt == "" ? " " : Cut(txt, LINE_CHARS));
   gLines++;
}

color DirColor(int d) { return (d > 0) ? clrLime : ((d < 0) ? clrTomato : clrSilver); }

void DrawPanel()
{
   string bg = PFX + "BG";
   if(ObjectFind(0, bg) < 0)
   {
      ObjectCreate(0, bg, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, bg, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, bg, OBJPROP_XDISTANCE, 10);
      ObjectSetInteger(0, bg, OBJPROP_YDISTANCE, 22);
      ObjectSetInteger(0, bg, OBJPROP_XSIZE, 480);
      ObjectSetInteger(0, bg, OBJPROP_BGCOLOR, C'16,20,28');
      ObjectSetInteger(0, bg, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, bg, OBJPROP_COLOR, clrDimGray);
      ObjectSetInteger(0, bg, OBJPROP_SELECTABLE, false);
   }
   int old = gLines;
   gLines = 0;
   datetime now = TimeTradeServer();
   Line("USD NEWS ENGINE            " + Hm(GmtToIst(TimeGMT())) + " IST", clrGold);
   Line(UsdMeter(), DirColor(UsdState()));
   Line("", clrSilver);
   Line("HIGH IMPACT USD (update " + InpMorning + " / " + InpEvening + " IST)", clrGold);
   int rows = 0;
   for(int i = 0; i < ArraySize(gCal) && rows < 10; i++)
   {
      if(gCal[i].t < now - 6 * 3600) continue;
      color c = gCal[i].released ? DirColor(gCal[i].usd) : (gCal[i].t < now ? clrGray : clrWhite);
      Line(Hm(SrvToIst(gCal[i].t)) + " " + Cut(gCal[i].name, 32) + " " + gCal[i].vals, c);
      rows++;
   }
   if(rows == 0) Line(gCalLoaded ? "Koi high impact USD news nahi" : "Calendar loading...", clrSilver);
   Line("", clrSilver);
   Line("REAL TIME (Trump, Fed, tariff, war, gold, BTC)", clrGold);
   int n = ArraySize(gNews);
   if(n == 0) Line("Abhi koi high impact news nahi", clrSilver);
   for(int i = 0; i < n; i++)
   {
      int d = (gNews[i].asset != 0) ? gNews[i].asset : gNews[i].usd;
      Line(Hm(GmtToIst(gNews[i].t)) + " " + gNews[i].src + ": " + gNews[i].text, clrWhite);
      Line("      " + Verdict(gNews[i].cat, gNews[i].usd, gNews[i].asset), DirColor(d));
   }
   for(int f = 0; f < FEEDS; f++)
      if(gFeedOn[f] && gFeedErr[f] != "") Line("! " + gFeedName[f] + ": " + gFeedErr[f], clrOrange);
   if(InpPush && !TerminalInfoInteger(TERMINAL_NOTIFICATIONS_ENABLED)) Line("! Phone push OFF (Options > Notifications)", clrOrange);
   ObjectSetInteger(0, bg, OBJPROP_YSIZE, 16 + gLines * 17);
   for(int i = gLines; i < old; i++) ObjectDelete(0, PFX + "L" + IntegerToString(i));
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Events                                                           |
//+------------------------------------------------------------------+
int OnInit()
{
   if(MQLInfoInteger(MQL_TESTER))
   {
      Print("USDNewsEngine works on a live or demo chart only: the Strategy Tester has no calendar and no WebRequest.");
      return INIT_FAILED;
   }
   gMorningSec = ParseHm(InpMorning, 8 * 3600);
   gEveningSec = ParseHm(InpEvening, 17 * 3600 + 1800);
   SetFeed(0, "Trump",         "https://www.trumpstruth.org/feed", InpTrumpPosts);
   SetFeed(1, "Google News",   "https://news.google.com/rss/search?q=(Fed%20OR%20FOMC%20OR%20tariff%20OR%20dollar%20OR%20gold%20OR%20bitcoin%20OR%20Trump)"
                               "%20(site:reuters.com%20OR%20site:cnbc.com%20OR%20site:bloomberg.com%20OR%20site:apnews.com)%20when:1h&hl=en-US&gl=US&ceid=US:en", InpHeadlines);
   SetFeed(2, "InvestingLive", "https://investinglive.com/feed/", InpHeadlines);
   SetFeed(3, "Fed",           "https://www.federalreserve.gov/feeds/press_all.xml", InpHeadlines);
   SetFeed(4, "CoinDesk",      "https://www.coindesk.com/arc/outboundfeeds/rss/", InpHeadlines);
   gLines = 0;
   gInits++;
   FindPairs();
   UpdateUsd();
   LoadCalendar();
   DrawPanel();
   if(!EventSetTimer(1)) { Print("Timer could not start"); return INIT_FAILED; }
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   ObjectsDeleteAll(0, PFX);
}

void OnTimer()
{
   if(!gCalLoaded && TimeLocal() >= gCalRetry && !LoadCalendar()) gCalRetry = TimeLocal() + 30;
   UpdateUsd();
   PollResults();
   CheckSpeeches();
   CheckDigest();
   PollFeeds();
   FlushQueue();
   DrawPanel();
}

void OnTick() { }
//+------------------------------------------------------------------+
