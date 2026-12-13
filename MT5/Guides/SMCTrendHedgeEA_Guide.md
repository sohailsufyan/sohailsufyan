# SMCTrendHedgeEA – Guide (Hinglish)

> **Ab main EA ScalpSwingMasterEA hai.** SMCTrendHedgeEA ko har chart / VPS se hatao, uske **khule trade band mat karo** –
> ScalpSwingMasterEA (v1.01+) unhe manual trade ki tarah le leta hai (hedge, trail, DCA, pool). Dono EA ek symbol pe saath mat chalao.
> Details: `Guides/ScalpSwingMasterEA_Guide.md` section 9.

Gold (XAUUSD) aur BTC (BTCUSD) ke liye ek hi EA. Ek copy Gold chart pe, ek copy BTC chart pe lagao.
EA symbol ka naam padh ke khud Gold ya BTC setting le leta hai.

## Install
1. `SMCTrendHedgeEA.mq5` ko `MQL5/Experts/` me copy karo.
2. MetaEditor me kholo, **F7** dabao (compile). Koi error aaye to screenshot bhejo.
3. Chart pe lagao (koi bhi timeframe chalega, EA andar se M1/M5/H1/H4/D1 khud padhta hai).
4. **Hedging account** zaroori hai. Algo Trading ON karo.

## Inputs (bas itne)
| Input | Default | Matlab |
|---|---|---|
| Magic | 770100 | Scalp = Magic, Swing = Magic+1 |
| Lot | 3.00 | Har order ka lot (hedge bhi same lot) |
| Legs | 20 | Max open orders (hedge milake); hedge ke liye jagah bachi rehti hai |
| HighProbMult | 5 | High probability pe lot × 5 (3 → 15) |
| Gold hedge $ | 3 | Scalp order $3 ulta gaya → same lot hedge |
| BTC hedge $ | 100 | Scalp order $100 ulta gaya → same lot hedge |
| Max DD % | 30 | Itna DD → sab band, EA ruk jayega (reload karna padega). 0 = off |
| Max spread Gold / BTC | 0.50 / 30 | Price me ($). Isse zyada spread pe entry nahi |
| Slippage | 50 | Points |
| Dashboard | true | Dashboard + levels + HH/HL/LH/LL + OB/FVG/OTE/POC drawing |

## Kaise kaam karta hai
- **Bias:** fractal swings se HH/HL/LH/LL. HH+HL = BULLISH, LH+LL = BEARISH, CHoCH = NEUTRAL.
  Scalp: H4 + H1. Swing: D1 + H4. Dono same = STRONG. NEUTRAL pe nayi entry nahi.
  Scalp me agar H1 NEUTRAL ho (CHoCH ke baad) aur H4 + M5 ek hi taraf hon, to "M5 TREND" me scalp chalega
  (normal lot; 5X sirf H4 + H1 dono same hone pe).
- **Max DD halt:** input badalne ya EA dobara lagane pe halt hat jata hai.
- **Scalp engine:** H1 zone + M5 structure + M1 closed candle confirmation. Har M1 candle pe max 1 order.
- **Swing engine:** H4 zone + H1 structure + H1 closed candle confirmation.
- **Strategies (sab hamesha ON):** Liquidity sweep+MSS(+FVG), Origin OB tap, FVG retrace, Fib golden/OTE,
  Breakout+retest, 3-candle sequence, Key level / Volume profile (POC/HVN) reaction, EMA 9/21/50 fast scalp.
- **Confirmation:** engulfing, rejection wick, 3-candle.
- **High probability (5X):** STRONG bias + 2 ya zyada strategies + score 5+.
- **Key levels:** PY, P6M, P3M, PM, PW, P3D, PD – High/Low/Open/Close. Target bhi, aur W ya bade level ke
  bilkul paas entry block (breakout-retest chhod ke).
- **Exit (sirf profit):** koi SL/TP nahi. Smart trailing (trend saath ho to dheela, chop/ulta ho to tight),
  next liquidity/level pe booking, reversal candle / bias flip pe booking, group (buy+sell milake) trailing
  exit. Har booking ka ek hissa sabse bade loser ko kam karne me lagta hai (pairing), net phir bhi plus.
- **Lock rule (v1.02):** engine me koi hedge khula ho to us engine ki nayi entry band. Jis side ka order pehle se
  ulta chal raha ho (scalp: hedge distance ka 30%), us side pe aur order nahi (averaging nahi).
- **Trap rule (v1.03):** hedge khulne ke baad market wapas original ke trend me aa jaye (trap), to hedge
  lagbhag breakeven pe band (max spread jitna kharcha), taaki lock ka loss jama na ho. Phir 15 min (scalp) /
  4 ghante (swing) tak trend direction me ek re-entry allowed, comment me `TRAP` likha aayega.
  Naya hedge tabhi jab price phir se poori hedge distance ulta jaye.
- **Hedge trail + trend re-capture (v1.04):**
  - Hedge pehle target pe band nahi hota — tight trail karke move ke saath chalta hai (jitna trend, utna profit).
  - Market palte → hedge profit me bahar (trail hit / reversal candle / unlock), profit ka hissa original ka loss kam karta hai.
  - Uske baad market phir original direction me jaye aur koi setup mile → re-entry (15 min scalp / 4 h swing), comment `TRAP`.
- **Smart hedge (v1.05) – scalp + swing dono:**
  1. Loss lock hote hi BUY + SELL dono khule. Ab koi lock nahi – trend jidhar jaye, setup milte hi entry.
  2. Jo side jeete wo smart trail (trend saath = thoda dheela) / tight trail (trend kamzor ya ulta) kare.
     Market palte to profit book karke bahar.
  3. Loss wali trade: (a) pairing – har booking ke hisse se uska part close, (b) market wapas aaye to
     profit me aakar trail se band, (c) group exit – sab ka net plus to sab band. Max DD last safety.
  4. Phir jidhar trend jaye, setup milte hi re-entry (`TRAP`).
  - Averaging nahi: jo order bina hedge ke loss me hai, us side pe aur order nahi.
  - Inputs same hain (koi naya input nahi).
- **Entry fix (v1.06):** volatility me H4/H1 ulte ya NEUTRAL hon to bhi trade milega – scalp M5 trend,
  swing H1 trend follow karta hai (dashboard: `M5 TREND` / `H1 TREND`). Naye candle ka entry check ab kabhi
  skip nahi hota (pehle booking wale tick pe skip ho jata tha). Inputs same.
- **ETH + US Oil (v1.07, v1.10 me apne inputs):** BTC aur Gold jaise hi, sab rules same.
  - **ETHUSD:** `ETH Hedge USD` (default $5) aur `ETH Max Spread` (default $3). Load file `SMCTrendHedge_ETH.set` (magic 770300).
  - **USOUSD (WTI oil):** `Oil Hedge USD` (default $0.10) aur `Oil Max Spread` (default $0.10), Friday close rule bhi.
    Load file `SMCTrendHedge_Oil.set` (magic 770400).
  - **Oil warning:** contract 1000 → 1 lot pe $1 move = $1,000. Load file me Lot 0.10 rakha hai.
    Swap: SELL raat bhar ~−$66/lot (Vantage), lamba hedge lock mehenga.
- **Hedge:** ek order ka ek hi hedge (hedge ka hedge nahi). Swing hedge sirf H4 structure toot ne pe.
  Unlock: bias original ke saath ho + confirmation candle → hedge profit me band.
- **Gold Friday 21:00 (server time) ke baad:** nayi entry nahi, profit wale book.

## Risk (zaroor padho)
- SL nahi hai. Loss ki limit sirf **Max DD %** hai – ise apne capital ke hisaab se set karo.
- 3 lot (HP pe 15 lot) Gold pe $1 move = $300 ($1500). Bada account chahiye.
- Fast scalp me spread ka kharcha bahut hota hai (3 lot pe har trade ~$60).
- Pehle **demo / Strategy Tester** pe test karo. Koi bhi EA profit ki guarantee nahi deta.

## v1.09 – DXY (Dollar Index) strength
- EA dollar ki taakat dekhta hai: broker ka DXY symbol (DXY / USDX / DX ...) mile to wo, warna 6 FX pairs
  (EURUSD, USDJPY, GBPUSD, USDCAD, USDSEK, USDCHF) se DXY khud banata hai. H1 EMA 20/50 se trend.
- Gold / BTC / ETH / Oil dollar me hain: **dollar strong = SELL ko support, dollar weak = BUY ko support.**
- **Koi trade nahi rokta** (aapka rule: setup mile to trade). Sirf:
  - DXY trade ke favour me → score +1 (strong ho to +2), comment me `DXY` tag.
  - DXY strong aur trade ke against → 5X nahi lagega, normal lot.
- Panel ki last line: `DXY : 99.12 STRONG UP +0.35% -> SELL` (24h change, kis side ko support). DXY na mile to `n/a (ignored)`.
- Inputs same.

## v1.11 – Gold 5X aasaan + pairing bug fix
- **Gold high probability (5X):** ab 1 setup kaafi (pehle 2) + STRONG bias + score 5+ + DXY strong against na ho.
  BTC / ETH / Oil pe pehle jaisa (2 setup).
- **Pairing fix (sab symbols):** pehle hedge ka profit wala part close hota hai, uske confirm hone ke baad hi
  loss wala part. Hedge close fail ho to loss wala part close nahi hoga (Journal me "pairing skipped").
  Isse pairing me kabhi akela loss book nahi hoga.
- Inputs same.

## v1.12 – 5 nayi strategies EA ke andar (recovery hedge ke saath)
Aapke bheje prompts (Setups_Reference 18a–18e) ab SMCTrendHedgeEA me hi hain. Inme SL/TP nahi hai.
Hedge, pairing, smart/tight trailing, group exit aur Max DD baaki strategies jaisa hi lagta hai.
Har strategy ka apna **tag** (order comment + dashboard) aur **ON/OFF input** hai:

| Tag | Strategy | Engine |
|---|---|---|
| `1C` | 1-Candle: fresh BOS → engulfed candle zone → pehla tap + confirmation candle | scalp (M5 zone) + swing (H1 zone) |
| `SESS` | Untested Asia / London / NY session high-low ka sweep, M1 wapas andar close | scalp |
| `ORB` | 8:00–8:15 AM New York box ka break → edge / 50% retest → rejection candle | scalp |
| `CCT` | H4 direction candle → M15 wick rectangle → M1 close rectangle ke bahar | scalp |
| `LQB` | M15 external range sweep → untouched liquidity block me tap | scalp |
| `SBO` | Fresh swing high/low ke paar pehla strong close (swing breakout) | scalp (H1 swing) + swing (H4 swing) |

- Bias rule same hai: trade sirf TradeDir ki direction me (STRONG / WEAK / FAST TREND).
- `SBO` aur `ORB` breakout hain, isliye bade key level ke paas bhi chalte hain (jaise BRK).
- Session hours Vantage server time pe hain: Asia 1–9, London 9–15, NY 15–23, ORB 15:00 (`InpORBHour` / `InpORBMinute`).
  Doosra broker ho to ORB time badlo.
- Dashboard ki last line batati hai ki kaun si nayi strategies ON hain.
- **Rule 2 ab aise:** Strategy Tester / Journal me dekho kaun sa tag loss de raha hai (order comment me tag likha hota hai),
  usko input se `false` kar do.
- Baaki inputs same. Load files v1.12 me nayi lines judi hain.

## v1.13 – Aggressive: zyada trade + 5X aasaan
Naya input group **"Aggressive (v1.13)"** (sab Inputs window me, kabhi bhi badal sakte ho):

| Input | Default | Kya karta hai |
|---|---|---|
| `InpAggressive` | true | Zyada trade: 1C zone ke pehle tap pe turant entry; SESS / CCT / LQB trend NEUTRAL hone pe bhi (trend ke ulta kabhi nahi); SBO ki body 0.2 ATR; session levels 3 din tak |
| `InpHPMinScore` | 4 | 5X lot ke liye minimum score (pehle 5 tha) |
| `InpHPWeakBias` | true | WEAK bias pe bhi 5X, agar 2+ setup aur score 6+ |

- **Win rate ke liye:** aggressive mode me 5X tabhi lagega jab chhota trend (scalp M5 / swing H1) bhi saath ho
  aur DXY trade ke ulta na ho. NEUTRAL trend wale reversal trade hamesha normal lot pe.
- Dashboard: bina trend ke "NO TREND (reversals only)", last line me "AGGRESSIVE | HP score 4".
- `InpAggressive = false` → v1.12 jaisa (sirf `InpHPMinScore` / `InpHPWeakBias` lagenge).
- **Risk:** zyada trade + zyada 5X = zyada hedge aur DD. Max DD 0 (OFF) mat rakho – 30–40% rakho.
  Legs 40–60 kaafi hain.

