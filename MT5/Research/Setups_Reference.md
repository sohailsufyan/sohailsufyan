# Setups Reference – aage ke EA ke liye (Hinglish)

Ye note un saari images aur videos ka hai jo user ne EA banane ke liye diye. Maqsad: **zyada setups =
zyada trade ke chance, aur sirf confirmed setups = zyada winning trades.**
Images `images/` me, video ke frames `videos/` me hain. (Original 2 .mov videos ~53 MB ki thi, repo me
sirf unke frame sheets rakhe hain.)

> **Ye kya hai:** user ke personally use kiye jaane wale setups – Claude ki learning ke liye, taaki EA inhe
> pehchan sake. **EA ka kaam: inme se koi bhi setup dikhe → turant trade. Baaki (galat gaya to) recovery
> hedge manager sambhalega.**
>
> **USER KA RULE (sabse zaroori):** har setup apne aap me ek **alag, independent strategy** hai.
> "Ye ho tabhi trade" jaisi extra shart **nahi** lagani. **Koi bhi ek accha setup bane → turant trade.**
> Kai setup ek saath milein to sirf score / lot (5X) badhega – kisi setup ko dusre ka wait nahi karna.
>
> **USER KA RULE 2 – loss wali strategy mix nahi karni:** EA me sirf wahi setup jodna jo achha chalta ho.
> Jo strategy positions ko baar-baar loss me le jaye, use EA me **mix nahi karna**.
> - Har setup ka apna tag (comment me) hoga, taaki uska win/loss alag dikhe.
> - Naya setup jodne se pehle Strategy Tester (Gold/BTC, kuch mahine) pe alag se check; kamzor ho to nahi jodna.
> - Live/demo me koi setup lagatar loss de (jaise pichhle 20 trade me win rate kam ho) to EA use khud band kar de.
> - Note: koi bhi strategy 100% loss-free nahi hoti – maqsad sirf kamzor setups ko bahar rakhna hai.

Status column: ✅ = SMCTrendHedgeEA (v1.03) me laga hai, ➕ = abhi nahi laga, agle EA me add kar sakte hain.

---

## 1. Multi-timeframe ka dhancha
| # | Image | Rule | Status |
|---|---|---|---|
| 21 | `21_power_of_timeframe.jpg` | **4H** = direction, key levels, supply/demand. **1H** = trend, liquidity, breaks, reversal, OB, FVG. **5m** = confirmation | ✅ (scalp H4→H1→M5/M1, swing D1→H4→H1) |
| 05 | `05_liquidity_scalping_setup_15m_5m_1m.jpg` | 15M → 5M → 1M, SSL sweep → MSS → retracement entry, RR 1:3, TP next liquidity | ✅ (sweep + MSS + retrace) |
| 03, 06 | `03_/06_stockraft_ob_tap_1m_*.jpg` | XAUUSD: 1H candle direction, 1M pe displacement → OB, **OB tap on 1M = entry**, SL OB ke neeche, TP 1:2 ya next liquidity. Entry 1H candle ke 40–45 min window me | ✅ OB tap / ➕ 1H window (user ne OFF kaha) |

## 2. Liquidity
| # | Image | Rule | Status |
|---|---|---|---|
| 04 | `04_liquidity_sweep_setup.jpg` | POI / LQ sweep (SSL ke neeche wick), phir BOS, entry POI se, target BSL | ✅ |
| 17 | `17_where_liquidity_sits_bsl.jpg` | Barabar swing highs ke upar buy-side liquidity (stops + breakout buyers) | ✅ EQH/EQL + targets |
| 12 | `12_the_liquidity_sweep.jpg` | Price obvious high ke paar jaata hai aur turant range me wapas – breakout buyers trap | ✅ |
| 11 | `11_sweep_not_reversal_confirmation.jpg` | **Sirf rejection reversal nahi hai.** Bearish displacement + short-term swing low ka break (MSS) chahiye | ✅ (sweep tabhi valid jab displacement + MSS) |
| 07 | `07_entry_sl_target_eql_sweep_fvg.jpg` | EQL sweep → BOS → FVG retracement pe entry, SL sweep low ke neeche, target next liquidity / pichla swing high | ✅ (SL ki jagah hedge) |
| 08 | `08_liquidity_bos_fvg_title.jpg` | Liquidity + BOS + FVG setup (title) | ✅ |

## 3. Sweep vs real breakout
| # | Image | Rule | Status |
|---|---|---|---|
| 13 | `13_real_breakout.jpg` | Asli breakout = level ke upar strong candle close, range ke bahar tikna, follow-through | ✅ |
| 14 | `14_sweep_vs_breakout_table.jpg` | Sweep: level ke paar jaake jaldi wapas, wick/rejection, reversal sirf displacement/MSS se. Breakout: bahar tikta hai, momentum, retest karke chalta hai | ✅ |
| 16 | `16_retest_reveals_more.jpg` | Purana resistance retest pe support bane aur upar chale = breakout pakka | ✅ breakout + retest |
| 15 | `15_sweep_vs_breakout_title.jpg` | Series ka title | – |

## 4. Order blocks
| # | Image | Rule | Status |
|---|---|---|---|
| 18 | `18_ob_context_abc.jpg` | Downtrend → BOS (trend shift) → teen OB: A, B, C | ✅ |
| 19 | `19_ob_outcome_reversal_from_A.jpg` | B aur C ignore hue, price **A (origin OB, jisse displacement + BOS hua)** se palta | ✅ sirf origin OB, toota/mitigated OB invalid |
| 20 | `20_3_order_blocks_question.jpg` | "A, B ya C?" – jawab A | ✅ |
| 22 | `22_volume_profile_order_blocks.jpg` | OB + volume profile: HVN (support/resistance), POC. OB HVN/POC pe ho = smart money reaction ka zyada chance | ✅ (tick-volume profile, HVN/POC score) |

## 5. Candle sequence / confirmation
| # | Image | Rule | Status |
|---|---|---|---|
| 09 | `09_3candle_momentum_answer.jpg` | Candle 1 strong, candle 2 chhota pullback, candle 3 candle 2 ke high ke upar close = momentum wapas. Candle 3 fail = kamzor | ✅ |
| 10 | `10_3candle_at_demand.jpg` | Wahi sequence demand zone pe = reversal | ✅ |

## 6. Fibonacci
| # | Image | Rule | Status |
|---|---|---|---|
| 23 | `23_fibonacci_explained_ote.jpg` | Swing low → high. 23.6/38.2 shallow, 50 psychological, 61.8 golden, 78.6 deep, **OTE 61.8–78.6**, 100% ke paar setup khatam. Fib guide hai guarantee nahi – structure + liquidity + price action ke saath use karo | ✅ golden 0.5–0.618, OTE 0.618–0.786 |

## 7. Whale EA (sirf reference, copy nahi)
| # | Image | Note |
|---|---|---|
| 01 | `01_whale_ea_trade_history.jpg` | US30/NAS100 pe 5 lot ke buy, jode me (2-2 order), trailing SL se close |
| 02 | `02_whale_ea_myfxbook_stats.jpg` | Gain +952% sirf ek mahine me, **drawdown 41%**, deposit ~$10.7k – risk bahut zyada |

---

## 8. Video 1 – trading concepts overview (`videos/video1_concepts_*.jpg`)
| Concept | Kaam | Status |
|---|---|---|
| Fibonacci retracement | Key levels, swing low→high | ✅ |
| Breakout patterns: triangle, flag, rectangle, wedge | Range/pattern ke breakout pe entry | ➕ (sirf swing-level breakout hai, pattern detection nahi) |
| Reversal patterns: head & shoulders, double top/bottom, triple top/bottom, cup & handle | Trend ke end pe reversal | ➕ (EQH/EQL sweep se thoda cover) |
| Elliott wave (5 waves, wave 3 sabse lamba, wave 4 ~0.382 pullback) | Trend ke wave me entry | ➕ |
| Fair value gap (price gap bharne aata hai – "magnet") | FVG retrace entry | ✅ |
| Candlestick: hammer, shooting star, engulfing | Confirmation | ✅ engulfing + rejection wick |
| Harmonic patterns (bullish bat, XABCD) | Reversal zone | ➕ |
| Support & resistance, dynamic S/R | Levels | ✅ key levels + EMA |
| Trend lines | Trend line touch/break entry | ➕ |
| Momentum indicators (MACD), Parabolic SAR | Trending market me best | ➕ |
| Oscillators (stochastic, oversold/overbought) | Choppy/sideways market me best | ➕ |
| Divergence | Price vs indicator ulta signal | ✅ RSI regular + hidden (score) |
| Volume | Confirmation | ✅ volume spike (score) |
| Heikin Ashi, Renko, Gann angles, moon phases | – | ✗ (EA ke kaam ke nahi) |

## 9. Video 2 – Fibonacci strategies (`videos/video2_fib_strategies_*.jpg`)
| Part | Rule | Status |
|---|---|---|
| Fractals (Williams) | Swing high/low pehchanna; beginner indicator use kare, baad me khud major swings pehchane | ✅ (fractal swings) |
| Strategy #1 – S/R flip + Fib | Resistance toota → wahi support bana → Fib 0.5–0.618 isi level pe = entry | ✅ breakout-retest + Fib (alag-alag), ➕ dono ek saath = extra score |
| Strategy #2 – Moving average + Fib | MA (EMA 21/50) Fib golden zone ke andar ho = confluence | ➕ score booster |
| Strategy #3 – Anchored VWAP confluence | Swing se anchored VWAP, Fib zone ke saath mile = entry | ➕ |
| Entry trigger – engulfing bars | Zone pe engulfing candle = entry | ✅ |

---

## 10. Agle EA ke liye todo (zyada setups + zyada wins)
1. **Pattern breakouts:** triangle / flag / rectangle / wedge detection + retest entry.
2. **Reversal patterns:** double top/bottom (EQH/EQL sweep ke saath), head & shoulders neckline break.
3. **Confluence boosters:** EMA21/50 Fib zone ke andar, anchored VWAP Fib zone pe, S/R flip level Fib zone pe.
4. **Trend lines:** 3-touch trend line, bounce aur break + retest.
5. **Market regime:** trending me momentum setups (MACD/PSAR), sideways me oscillator setups (stochastic).
6. **Elliott wave 3 entry:** wave 2 ka 0.5–0.618 pullback + BOS.
7. **Harmonic (bat/gartley)** – baad me, sabse complex.
8. Har naya setup comment me apna tag likhe, taaki History se pata chale kaunsa setup zyada jeet raha hai,
   aur kamzor setup band ya kam score kiya ja sake.

## 11. Mindset (images 24, 25)
- `24_mindset_end_up_winning.jpg`: "No matter how much you lose, if you end up winning." Raste me loss aayenge,
  jeetna tabhi hai jab account bacha rahe. EA ke liye matlab: **Max DD hamesha ON**, lot capital ke hisaab se.
- `25_mindset_patience.jpg`: Zyada trade → experience → shaanti → **patience sabse badi trading skill.**
  EA ke liye matlab: sirf confirmed setup pe entry, NEUTRAL bias pe wait, averaging nahi.

## 12. Video 3 – FVG + entry candles (`videos/video3_fvg_entry_candles.jpg`)
Price FVG me wapas aaye, **FVG ke andar confirmation candle bane tab entry**:
| Bullish FVG (buy) | Bearish FVG (sell) | Status |
|---|---|---|
| Hammer | Inverted hammer / shooting star | ✅ rejection wick |
| Bullish engulfing | Bearish engulfing | ✅ |
| Bullish harami | Bearish harami | ➕ |
| Morning star | Evening star | ➕ (3C se thoda cover) |
| Three white soldiers | Three black crows | ➕ (3C se thoda cover) |

Agle EA me: harami, morning/evening star, three soldiers/crows ko bhi confirmation list me jodna.

## 13. Video 4 – 4H range + 5m scalping (BTC) (`videos/video4_4h_range_5m_scalp.jpg`)
1. **Step 1:** din ki pehli 4H candle ka High aur Low mark karo = range.
2. **Step 2:** 5m chart pe ek candle range ke **bahar close** kare (fake breakout / sweep).
3. **Step 3:** phir 5m candle wapas **range ke andar close** kare → entry range ke andar ki taraf.
   SL bahar gaye wick ke extreme pe, TP range ki doosri side (~2R).
4. Din khatam hone pe (end of day) nayi entry valid nahi.
5. Video ka claim: ~72% winrate (3 din ke examples) – khud bade sample pe test karna zaroori.
Status: ➕ – naya setup. Hamare sweep logic jaisa hai par **fixed 4H opening range** pe; Gold aur BTC dono ke
liye agle EA me "4H Range Reclaim" strategy ke roop me jod sakte hain (session ke hisaab se server time set karna hoga).

## 14. Video 2 dobara (poora version) (`videos/video2_fib_strategies_full.jpg`)
Section 9 wali hi video (~6 min): fractals, swing → Fib 0.5–0.618, swap zones (S/R flip), Strategy #2 MA
confluence (MA pe bounce + Fib), Strategy #3 anchored VWAP, entry trigger engulfing bar (2-candle, doosri
candle pehli ko poora engulf kare). Naya kuch nahi, notes section 9 me hain.

## Todo me jodo
9. **4H Range Reclaim** (video 4).
10. Harami / morning-evening star / three soldiers-crows confirmation (video 3).


## 15. Naye images (26–41) – sab alag-alag strategy banengi (koi extra shart nahi)
| # | Image | Setup (trade kab) |
|---|---|---|
| 26 | `26_institutional_pa_cheatsheet_qm.jpg` | **Quasimodo (QM/QML):** H → HH → LL (purana L tootna) → price QML (left shoulder level) pe wapas = entry. Variants: QM quick/late retest, QM shadow, QM re-entry (small QML), continuation QM, ignored QM (fakeout), 2R/2S fakeout, V-twin, ruler, MPL stop hunt + engulf, flag limit, fakeout V1/V2 (SR flip)/V3 (diamond), double SR, 3-drive, compression (CP), compression liquidity (CPLQ), can-can |
| 27 | `27_market_structure_lh_sell.jpg` | Downtrend: LL bane → pullback me LH (pichle low ke retest pe) → **LH pe sell**; reversal candle pe close; jab tak naya high pichle high ke upar na bane tab tak har LH pe sell (uptrend me ulta, HL pe buy) |
| 28 | `28_gold_3m_sweep_mss_ob_arrays.jpg` | XAUUSD 3m London: SSL sweep → MSS → OB high pe entry, target BSL; trend me har **OB open / MB / OB MT** (bullish arrays) pe add/re-entry |
| 29 | `29_rsi_trendline_breakout.jpg` | **RSI trendline breakout:** RSI oversold me apni downtrend line tode + price trendline tode → buy (overbought me ulta → sell) |
| 30 | `30_pullbacks_on_support.jpg` | Downtrend channel: tuta hua support → pullback me resistance bane → **wahan sell**, har pullback pe repeat (uptrend me ulta) |
| 31 | `31_reasons_to_enter_trade.jpg` | Uptrend + trendline + support zone confluence pe **massive bullish candle** → buy |
| 32 | `32_fibonacci_secrets_786_886.jpg` | 38.2% low probability, 61.8% good, **78.6–88.6% very good** (sell/buy area); 61.8 pe "manipulation" ho sakti hai |
| 33 | `33_trend_break_pullback_wicks.jpg` | Trendline break → pullback → **multiple wick rejections** pe entry |
| 34 | `34_moving_average_setups.jpg` | MA setups: 50 mid-term cross (key level), 25 short-term cross, **5-8-13 trend shift** (support/resistance pe), 50/200 golden/death cross, 100 aur 200 pullbacks, **8-15 short-term entries** (resistance pe) |
| 35 | `35_pullback_vs_breakout.jpg` | Pullback entry (sasta, par pullback na aaye) + breakout entry (bada move, par fake ho sakta) – **dono alag strategy** |
| 36 | `36_triple_candlestick_patterns.jpg` | Morning/evening star, morning/evening doji star, bullish/bearish abandoned baby, three white soldiers / black crows, bullish/bearish three line strike |
| 37 | `37_types_of_reversals.jpg` | Fakeout (EQH ke upar jaake girna), quasimodo (BoS + FVG), accumulation (range low pe accumulation phir breakout), V-shape (liquidity sweep ke baad seedha upar), sweep-the-sweep (do baar stop hunt), failure (resistance pe lower high) |
| 38 | `38_trade_explanation_trendline_volume.jpg` | Trendline toota → naya low → retest pe pichla high nahi toota → previous low break → **strong volume par price push nahi kar paya → sell** |
| 39 | `39_chart_patterns_buy_sell.jpg` | Bullish: flag, pennant, cup & handle, ascending triangle, symmetrical triangle, measured move up, ascending scallop, 3 rising valleys. Bearish: flag, pennant, inverted cup, descending triangle, symmetrical triangle, measured move down, descending scallop, 3 descending peaks. Reversal: double bottom, diamond bottom, tops rectangle, head & shoulders |
| 40 | `40_btc_structure_channel_discord.jpg` | BTC: HH/HL/LH/LL + CHoCH, descending channel ka breakout, demand zone (strong low) se reversal |
| 41 | `41_price_action_edges_volume.jpg` | **Edge:** imbalance se level bana → baad me price usi level pe aaye (unexpected volume aggression ke saath) → reaction / reversal |

## Todo (images 26–41 se) – har ek alag strategy, koi bhi mile to trade
11. Quasimodo (QML) + uske variants (fakeout, 3-drive, compression, MPL).
12. LH/HL pullback continuation (har LH pe sell / har HL pe buy jab tak structure na toote).
13. RSI trendline breakout.
14. Channel / support-resistance flip pullback.
15. Trendline + support confluence + massive candle.
16. Fib 78.6–88.6% deep zone.
17. Trendline break + pullback + multiple wick rejection.
18. MA setups: 5-8-13 shift, 8-15, 25/50 cross at key level, 100/200 pullback, golden/death cross.
19. Triple candle patterns (abandoned baby, three line strike, doji star) as confirmation.
20. Reversal types: accumulation, V-shape, sweep-the-sweep, failure.
21. Volume failure (high volume par push nahi) + price-action edge (imbalance level retest).
22. Chart patterns: flag, pennant, triangles, cup & handle, scallop, measured move, H&S, double/diamond bottom.

## 16. Naye setups (images 42–48) – har ek alag strategy, koi bhi mile to trade
| # | Image | Setup |
|---|---|---|
| 42 | `42_gold_1h_key_levels_3m_wo_4h_open_dsr.jpg` | Gold 1H: **4H open** ke upar hold + **D SR** (daily support/resistance) se bounce → buy, target **WO** (weekly open) aur **3M** level. Naye levels: **4H open, Weekly open, Daily SR** |
| 43 | `43_gold_h1_m15_bsl_sweep_mss_fvg_sell.jpg` | Gold H1→M15: BSL ke upar sweep → MSS → FVG retest pe sell → target SSL |
| 44 | `44_gold_h1_m15_bsl_ob_fvg_sell.jpg` | Gold H1→M15: BSL sweep, $$ (EQL liquidity) le ke upar jaana, bearish OB + FVG pe sell, target neeche ki liquidity |
| 45 | `45_guide_chart_patterns_sr.jpg` | Reversal (double top/bottom, H&S, inverse H&S, rising/falling wedge), continuation (wedge, rectangle, pennant), bilateral (asc/desc/sym triangle). **Trigger = breakout, entry = retest.** Bada TF = zyada reliable. S/R: horizontal, trendline, dynamic (EMA), structure flip |
| 46 | `46_guide_candlestick_patterns_all.jpg` | Saare bullish/bearish candle patterns: hammer, engulfing, piercing, morning star, harami, belt hold, three line strike, kicking, tasuki gap, rising/falling three methods, hanging man, shooting star, dark cloud, evening star, tower top/bottom, advance block. **Candle close ka wait** |
| 47 | `47_guide_candle_context_wicks_ema.jpg` | Context zaroori: candle ko location (S/R, EMA) ke saath dekho. Bade candle = strong trend, trend ke end me chhote candle = kamzori. Key level pe lambe wick = rejection. Evening star + MA rejection = sell |
| 48 | `48_guide_ema50_ema200_rules.jpg` | EMA50/200: golden cross (50 upar) / death cross (50 neeche) swing bias ke liye; price EMA200 ke upar = uptrend filter; EMA resistance se support ban jaata hai; steep EMA = strong trend |

(`26` wala QM cheat sheet dobara aaya tha – already saved.)

## 17. Mindset (images 49–55)
- **21 rules:** plan follow karo feelings nahi, discipline > intelligence, chhota loss = strength, trade jo dikhe
  wo (hope nahi), **zabardasti trade se miss karna behtar**, revenge nahi, risk pehle – profit baad me,
  "market impatient se patient ko paisa deta hai".
- **7 habits:** capital pehle bachao, weekend review, sirf apna edge trade karo, journal, backtest, kab trade
  nahi karna wo jaano, stats track karo.
- Discipline trades jitata hai, consistency game jitati hai. 0% focus money, **100% focus risk**.
  Calculated risk, all-in nahi. Retracement se mat daro – price seedhi line me nahi chalta.
  Opportunity na ho to **wait**, FOMO nahi, rules nahi todne.

**EA ke liye matlab:** Max DD ON, lot capital ke hisaab se, har trade ka tag + stats (kaunsa setup jeet raha),
setup na ho to trade nahi – par setup bane to bina extra shart turant trade.

## Todo (images 42–48 se)
23. Naye key levels: **4H open, Weekly open (WO), Daily SR** – target + reaction setup.
24. Candle pattern library poori (section 46 ki list) as confirmation / standalone at level.
25. EMA50/200 golden/death cross + EMA200 trend filter (score), EMA flip (resistance→support) setup.

## 18. Naye strategy prompts (user ne bheje) – abhi sirf note, EA "banao" bolne pe

### 18a. "1-Candle" Gold scalping (M1 chart + HTF M15, ya M5 chart + HTF H1)
1. **HTF fresh BOS:** HTF candle ki clean body (wick nahi) pehli baar last swing high/low ke paar close; 1–3 body momentum ke saath. Purana / retest ho chuka zone ignore.
2. **Engulfed candle zone:** BOS impulse leg me 1–3 chhoti ulti candles ko ek strong momentum candle engulf kare → chhoti candle(s) ka High–Low = POI zone (single use).
3. **First tap:** price pehli baar zone me aaye → zone mitigated (ek hi trade).
4. **LTF trigger (OR):** (A) chart TF pe MSS – body close last counter-trend swing ke paar, YA (B) zone se strong pro-trend engulfing candle → turant market order.
- SL zone ke extreme ke paar, TP 3R, 1R pe break-even (+commission buffer), phir LTF swing / ATR trail.
- Comment: `Mulham_1Candle_Gold`.

### 18b. M1 Gold – untested session liquidity + 8:00 AM EST opening range
- **Levels:** Asia / London / NY session High–Low (untested rehne tak), aur 8:00–8:15 AM EST box (High, Low, 50%).
  M5 body level ke paar decisively close kare → level mitigated (hat jaye).
- **Setup A (long):** untested session LOW tap/sweep, M1 aur M5 pe neeche close nahi, M1 candle wapas upar close → BUY.
- **Setup B (short):** untested session HIGH tap/sweep, upar close nahi, M1 wapas neeche close → SELL.
- **Setup C (ORB):** box breakout → box edge ya 50% retest → box ke bahar rejection candle → breakout direction me trade.
- SL swept level / ORB extreme ke paar (100–200 points buffer), 1R pe BE, trail opposing untested level ki taraf (default 3R).
- Vantage (GMT+2/+3) pe 8:00 AM New York = 15:00 server time (saal bhar).
- Comment: `M1_Gold_Session_ORB`.

### 18c. "CCT Rectangle Setup" (Candle Continuity Theory) – H4 / M15 / M1
1. **H4 direction candle:**
   - **Bullish:** closed H4 candle pichhli H4 candle ka Low sweep kare, phir pichhli candle ke High ke upar decisively close.
     Iska Close (= agli candle ka Open) premium/discount line, aur iska High = target.
   - **Bearish:** mirror – pichhla High sweep, pichhle Low ke neeche close. Close = line, Low = target.
   - **High probability:** retracement agli hi H4 candle me ho, aur direction candle ka protected extreme na toote.
2. **M15 weakness + rectangle:**
   - Price H4 Open line ke favourable side aaye (bullish me neeche, bearish me upar). Unfilled FVG ke andar swing ho to behtar.
   - M15 candle recent M15 swing low (bullish) / high (bearish) ko wick se sweep kare, lekin uske paar close na kare.
   - Rectangle = us candle ka wick zone (swept swing level se wick ki tip tak).
3. **M1 entry:** M1 body rectangle ke top ke upar close → BUY, bottom ke neeche close → SELL. Har box ek hi baar.
- SL rectangle ke wick extreme ke paar, 1R pe BE (+commission), phir M1 swing / ATR trail.
- TP: H4 direction candle ka High/Low, ya fixed RR (jaise 4R).
- Inputs: BiasTF H4, WeaknessTF M15, EntryTF M1, risk % / fixed lot, magic, max spread, TP mode.
- Comment: `CCT_Rectangle_EA`.

### 18d. "Advanced Liquidity Concepts on Gold" – No Man's Land + inducement sweep + liquidity block (M15, M5/H4 alignment)
1. **External range + No Man's Land (M15):** major unmitigated swing high (buy-side liquidity) aur swing low
   (sell-side liquidity). Beech ka zone = **No Man's Land** – price andar chop kare to koi entry nahi.
2. **Internal liquidity trail (fuel):** price ek extreme ki taraf jaate waqt peeche chhode intact swings
   (upar jaate higher lows → bearish setup ke TP; neeche jaate lower highs → bullish setup ke TP).
3. **Inducement sweep + liquidity block:**
   - **Short:** price external High tod ke upar jaye (buy stops sweep), aur untouched extreme **bearish liquidity block**
     (sharp drop se pehle ki last consolidation / up-move range) me tap kare.
   - **Long:** mirror – external Low sweep, untouched **bullish liquidity block** me tap.
   - Block = rectangle, internal targets = trend rays.
4. **Entry + exit:** block tap pe turant market order (optional LTF rejection), SL block ke bahar.
   TP1, TP2 = internal intact levels, final TP = opposite external extreme. TP1 sweep (ya 1.5R) pe SL break-even,
   phir naye lower highs / higher lows ke peeche trail. Har block ek hi baar.
- Comment: `IE_Gold_LiquidityBlock`.

**Status (18a–18d):** ✅ chaaron alag EA ban gaye (Mulham1CandleGoldEA, GoldSessionORBM1EA, CCTRectangleEA, GoldLiquidityBlockEA) – guide `Guides/NewStrategies_Guide.md`.
Rule 2 lagega: pehle Strategy Tester me alag se test, kamzor nikle to SMCTrendHedgeEA me mix nahi.

### 18e. Gold Swing Breakout ("Scraper Gold" style, René Balke video) – pending stop orders
1. **Swing detection (SwingTF H1 default, ya M15):** fractal / pivot swing high aur low, sirf closed candles
   (index >= 1), repaint nahi. Fresh aur unmitigated swings hi lene hain.
2. **Pending orders:** recent swing high ke upar + buffer pe **Buy Stop**, recent swing low ke neeche − buffer pe
   **Sell Stop**. Har swing level pe sirf ek Buy Stop aur ek Sell Stop (duplicate stacking nahi).
   Naya valid swing bane to order update ho, purana stale order ya session khatam hone pe order delete ho.
3. **Filters:** spread > MaxSpreadPoints ho to order place / modify nahi. Trading session start/end hours.
4. **SL / TP:** initial SL aur TP points me ya ATR se.
5. **Management (har tick):** profit threshold pe SL break-even + commission buffer, phir tight trailing
   (distance + step) taaki Gold breakout ka momentum lock ho.
6. **Performance:** swing calculation sirf naye SwingTF bar pe, trailing har tick.
- Inputs: SwingTF (H1), swing lookback bars, breakout buffer (points), SL/TP (points ya ATR), risk % / fixed lot,
  magic, max spread (points), session start/end hours, BE trigger + buffer, trail distance + step.
- Comment: `Gold_Swing_Breakout`.

**Status (18a–18e):** ✅ user ke kehne pe SMCTrendHedgeEA v1.12 me jod diye (tags 1C, SESS, ORB, CCT, LQB, SBO), har ek ka ON/OFF input, recovery hedge ke saath. Rule 2: jo tag loss de use OFF karna. 18a–18d ke alag EA bhi repo me hain (SL/TP wale).

### 18f. MODULE 28 – Pure Price-Action AMD Range Reclaim (Accumulation → Manipulation → Distribution)
Source: Discount Trader ("The Accumulation, Manipulation & Distribution Strategy").
Banana hai: MT5 EA (MQL5) + TradingView (Pine Script v6). Long + Short dono, koi bhi timeframe / instrument.
Entry signal me koi lagging indicator nahi (ATR sirf range / tolerance / buffer naapne ke liye).

1. **Accumulation (range box):**
   - Pichhle `InpAccLookback` bars (default 20–40) ka sideways box: `AccHigh`, `AccLow`.
   - Height compressed: `AccHigh - AccLow <= InpMaxRangeATR * ATR(14)` (ya tight channel).
   - `InpMinTouches` (2+) milte-julte highs `AccHigh` ke paas (BSL) aur/ya 2+ lows `AccLow` ke paas (SSL),
     tolerance `InpTouchTolATR * ATR(14)`.
   - Box lock, `BSL = AccHigh`, `SSL = AccLow`. **Box ke andar koi entry nahi.**
2. **Manipulation (sweep):**
   - **Bullish:** price `AccLow` ke neeche kam se kam `InpMinSweepPts` / `InpMinSweepATR * ATR(14)` jaye;
     sabse neecha low = `ManipLow`.
   - **Bearish:** price `AccHigh` ke upar utna hi jaye; sabse uncha high = `ManipHigh`.
   - Sweep candle range ke bahar close ho aur rejection / reclaim na ho → us candle pe entry nahi.
   - **Invalid (asli breakout):** `InpMaxSweepBars` (8–12) se zyada bars bahar rahe, ya box height ke
     `InpMaxSweepDepthRatio` (1.0–1.5x) se zyada door jaye bina reclaim ke.
3. **Entry (reclaim → distribution):**
   - **BUY:** sweep pichhle `InpMaxSweepBars` ke andar + confirmed bullish candle wapas `AccLow` ke **upar close**.
   - **SELL:** sweep pichhle `InpMaxSweepBars` ke andar + confirmed bearish candle wapas `AccHigh` ke **neeche close**.
   - Optional strong body: `body >= InpMinBodyRatio * candle range`.
   - Entry candle close pe, ya optional limit retest (`AccLow` / `AccHigh`).
   - **Ek box = zyada se zyada 1 trade.**
4. **SL:** Long `ManipLow - InpSLBufferPts`, Short `ManipHigh + InpSLBufferPts` (spread / ATR buffer).
5. **TP (mode select):**
   - **A `RR_FIXED` (default):** `InpTargetRR` 3.0–4.5 (chart example ~3.27R–4.6R).
   - **B `RANGE_EXPANSION`:** Long `AccHigh + height * InpDistMult`, Short `AccLow - height * InpDistMult`;
     optional TP1 50% partial + break-even jab price opposite boundary pe pahunche.
6. **Lot:** `InpRiskPercent` (default 1.0% equity / balance) ÷ SL distance; min / max lot limit + spread filter.
7. **Visuals (MQL5 + Pine):** shaded Accumulation box, dashed liquidity line, sweep zone marker, Entry/SL/TP boxes,
   phase label (`ACCUMULATION` / `MANIPULATION` / `DISTRIBUTION`).

**Banate waqt tay karna (prompt me khula hai):**
- Touches: "aur/ya" likha hai – dono side 2+ chahiye, ya sirf sweep wali side?
- Range default wali values (lookback, sweep bars, depth ratio, RR) ke exact default; `InpMaxRangeATR`,
  `InpTouchTolATR`, `InpMinSweep*`, `InpMinBodyRatio`, `InpDistMult`, `InpSLBufferPts` ke default prompt me nahi hain.
- Sweep candle khud hi wapas andar close kare to usi pe entry? (Prompt sirf bahar close wali candle ko mana karta hai.)

**Status (18f):** ⏳ sirf note – abhi code nahi bana. User "banao" bole tabhi banana. Rule 2 lagega: pehle Strategy Tester me alag se test.

### 18g. MODULE 29 – 200 EMA Trend Pullback Breakout (3 mode + optional retest, stop orders)
Source: TRADING RUSH ("I TESTED Trend Breakout Strategy 100 TIMES and this happened…").
Banana hai: MT5 EA (MQL5) + TradingView (Pine Script v6). Source ka test: EURJPY M30, RR 1.5:1 (break-even win rate 40%).

1. **Trend filter:** `InpTrendEMAPeriod` = 200 EMA (Close). Price strictly upar → sirf BUY, strictly neeche → sirf SELL.
   Optional: EMA slope bhi usi taraf (flat market hatane ke liye). Range me immediate breakout nahi, chaho to Retest mode.
2. **Swing + pullback:** pivot `InpSwingLeft` 5 / `InpSwingRight` 5 (confirmed).
   - **BUY:** EMA ke upar valid `SwingHigh`, phir uske neeche pullback, price EMA ke upar hi rahe → `SwingHigh` = breakout level.
   - **SELL:** mirror – EMA ke neeche `SwingLow`, upar pullback, price EMA ke neeche hi rahe → `SwingLow` = breakout level.
   - Pullback kam se kam `InpMinPullbackBars` (2) bars aur depth `>= InpMinPullbackATR * ATR(14)`.
   - **Ek swing level = ek hi trade.**
3. **Entry + SL (`InpBreakoutMode`):**

| Mode | Entry | SL (Long; Short mirror) | Source win rate |
|---|---|---|---|
| **1 `IMMEDIATE_TIGHT_SL`** (default) | `BUY_STOP` `SwingHigh + InpEntryBufferPts` / `SELL_STOP` `SwingLow - InpEntryBufferPts` | `SwingHigh - InpSLBufferPts` (broker StopLevel + spread guard) | ~52% |
| **2 `IMMEDIATE_CANDLE_SL`** | Chalti candle pe live breakout | `EntryCandleLow - InpSLBufferPts` | ~40% |
| **3 `CLOSE_CONFIRM_LEVEL_SL`** | Breakout candle level ke paar **close** → market | `SwingHigh - InpSLBufferPts` | ~39% |
| **4 `BREAKOUT_RETEST`** (optional) | Paar close → level ka retest + rejection confirmation | prompt me nahi diya | – |

   - Mode 1 pending order cancel: price 200 EMA cross kare, ya naya lower Swing High (BUY) / higher Swing Low (SELL) bane.
   - **Mode 1 backtest sirf "Every tick based on real ticks"** (Pine me Bar Magnifier) – SL candle ki body ke andar aa sakta hai.
4. **TP / risk:** `InpTargetRR` 1.5 (entry–SL distance x 1.5). Optional: SL distance `> InpMaxSLATR * ATR(14)` ho to trade skip.
   Lot `InpRiskPercent` 1.0% ÷ SL distance. Spread filter `Spread <= InpMaxSpreadPts`.
5. **Visuals:** 200 EMA, active swing ray, pending entry line, SL/TP zones, label: trend (`BULL`/`BEAR`), mode (`M1`/`M2`/`M3`/`RETEST`), `SwingLevel`.

**Claude ki tippani (source ke number se hisaab, spread / commission se pehle):**
- Expectancy per trade = WR x 1.5 - (1 - WR): Mode 1 = **+0.30R**, Mode 2 = **0R**, Mode 3 = **-0.025R**.
  Yaani Mode 2 / 3 cost ke baad loss me; Rule 2 ke hisaab se default OFF, jab tak apna test achha na nikle.
- Mode 1 ka SL chhota hai, isliye spread / slippage R ka bada hissa kha sakta hai (Gold / BTC pe khaas check).
- Source ka test EURJPY M30 ka hai; Gold / BTC pe ye win rate maan ke nahi chalna.

**Banate waqt tay karna (prompt me khula hai):**
- Mode 2 ka SL: entry ke waqt candle bani nahi hoti. Us pal tak ka low, ya candle close hone pe SL update?
- Mode 4 ka SL aur retest kitne bars tak valid.
- Swing 5 bars baad confirm hota hai; tab tak level toot chuka ho to skip (default yahi rakhna)?
- Default nahi diye: `InpMinPullbackATR`, `InpEntryBufferPts`, `InpSLBufferPts`, `InpMaxSLATR`, `InpMaxSpreadPts`.

**Status (18g):** ⏳ sirf note – abhi code nahi bana. User "banao" bole tabhi banana. Rule 2 lagega: pehle Strategy Tester me alag se test.

### 18h. MODULE 30 – Fakeout + Breakout + Fibonacci Golden Zone retracement
Source: TradingLab ("How to Avoid False Breakouts (Avoid The Trap)").
Banana hai: MT5 EA (MQL5) + TradingView (Pine Script v6). Source ne win rate nahi diya.

1. **Definitions:** pivot `InpSwingLeft` / `InpSwingRight` 5/5 se `PriorHigh`, `PriorLow`.
   - **Fakeout (wick):** neeche – `Low < PriorLow` aur `Close > PriorLow` → `FakeoutLow`. Upar – `High > PriorHigh` aur
     `Close < PriorHigh` → `FakeoutHigh`.
   - **Asli breakout (body close):** `Close > PriorHigh` ya `Close < PriorLow`.
   - **Anti-chase:** sirf fakeout candle pe entry nahi, breakout candle ke close pe bhi entry nahi.
2. **Sequence (dono confluence zaroori):**
   - **BUY:** `PriorLow` pe fakeout → `InpMaxBreakoutBars` (20) ke andar, `FakeoutLow` ke neeche close hue bina, `PriorHigh` ke
     upar close → `BreakoutHigh` track (retrace shuru hone tak update).
   - **SELL:** mirror – `PriorHigh` pe fakeout → `PriorLow` ke neeche close → `BreakoutLow` track.
3. **Fib golden zone:** 1.0 = fakeout extreme, 0.0 = breakout extreme; levels 0.618 / 0.706 / 0.79.
   - Long: `GZ = BreakoutHigh - level * (BreakoutHigh - FakeoutLow)`.
   - Short: `GZ = BreakoutLow + level * (FakeoutHigh - BreakoutLow)`.
4. **Entry (`InpGZEntryMode`):**
   - `LIMIT_706` (default): 0.706 pe Buy Limit / Sell Limit.
   - `ZONE_TOUCH_618`: 0.618 touch hote hi entry.
   - `ZONE_REJECTION_CLOSE`: candle 0.618–0.79 me jaye aur trade direction me close kare → market.
   - **Cancel:** entry se pehle `FakeoutLow` / `FakeoutHigh` ke paar close, ya `InpSetupExpiryBars` (30) poore.
5. **SL / TP / risk:** SL `FakeoutLow - InpSLBufferPts` (Long), `FakeoutHigh + InpSLBufferPts` (Short).
   TP = 0.0 level (`BreakoutHigh` / `BreakoutLow`). Optional `InpMinRR` 1.8 se kam ho to skip.
   Lot `InpRiskPercent` 1.0% ÷ SL distance. Ek fakeout–breakout leg = ek trade.
6. **Visuals:** PriorHigh / PriorLow lines, `FAKEOUT` aur `BOS` markers, shaded golden zone + dashed 0.706, SL/TP lines,
   state label (`WAIT` / `FAKEOUT` / `BREAKOUT` / `IN_GOLDEN_ZONE`).

**Claude ki tippani (hisaab, SL buffer / spread se pehle):**

| Entry level | RR (TP 0.0, SL 1.0) | Break-even win rate |
|---|---|---|
| 0.618 | 1.62R | 38.2% |
| 0.706 | 2.40R | 29.4% |
| 0.79 | 3.76R | 21.0% |

- **Takraav:** `ZONE_TOUCH_618` sirf 1.62R deta hai, isliye `InpMinRR = 1.8` ON ho to is mode ki **har trade skip** hogi.
  1.8R ke liye entry kam se kam 0.643 retracement pe chahiye. `ZONE_REJECTION_CLOSE` me bhi 0.643 se pehle close = skip.

**Banate waqt tay karna (prompt me khula hai):**
- `InpMinRR` default ON ya OFF; ON ho to `ZONE_TOUCH_618` ke liye alag limit?
- "Retrace shuru" kab maana jaye (`BreakoutHigh` lock)? Sujhaav: 0.618 touch tak update, limit order bhi saath me move.
- `InpSetupExpiryBars` breakout candle se gine ya aakhri `BreakoutHigh` se?
- `InpSLBufferPts` ka default nahi diya.

**Status (18h):** ⏳ sirf note – abhi code nahi bana. User "banao" bole tabhi banana. Rule 2 lagega: pehle Strategy Tester me alag se test.

### 18i. VIDEO – Range Liquidity Fade / ping-pong ("The Only Liquidity Guide You'll EVER NEED")
Source: TradingLab, 27 Oct 2025, https://www.youtube.com/watch?v=9REzGB3R6HU (7:53). Sirf transcript padha gaya hai, video ke
chart nahi dekhe. Video me win rate, timeframe, SL ya exact settings **nahi** bataye gaye.

**Video ke rules:**
1. **Liquidity** = jahan bahut saare stop loss / orders pade hon: range ke equal highs ke upar aur equal lows ke neeche.
2. **Range:** strong move ke baad price sideways ho jaye (fair value) → range ka High aur Low mark karo.
3. **Entry (ulti direction):** price range High ke upar nikle → **SELL**; range Low ke neeche nikle → **BUY**.
   Wajah: breakout traders trap hote hain aur unke stop loss price ko wapas dhakelte hain.
4. **TP:** range ka opposite side (paas wali liquidity, door wali nahi).
5. **Ping-pong:** opposite side tootne pe TP, phir wahin se ulti trade – jab tak range chale.
6. **Entry wahan rakho jahan dusre SL rakhte hain** (David Paul ka idea).
7. Video khud kehta hai: kabhi price range tod ke usi taraf chalta rehta hai, isliye liquidity **akela signal nahi** –
   supply/demand, order flow, FVG ya indicator ke saath jodo.

**Claude ki tippani:**
- **18f (Module 28 AMD) se takraav:** dono range sweep ko fade karte hain. Video break hote hi entry leta hai; 18f break pe entry
  mana karta hai aur range me wapas close (reclaim) ka wait karta hai. 18f me SL aur asli breakout ka filter bhi hai.
- **Sabse bada risk:** SL nahi bataya. Asli breakout me ye trade trend ke khilaf phansti hai; bina SL ke nahi banana.
- **Sujhaav:** alag EA ke bajay 18f me option: entry `RECLAIM` (default) ya `IMMEDIATE_SWEEP`, TP `OPPOSITE_RANGE`,
  aur ping-pong ON/OFF (default OFF). 18f ka "ek box = 1 trade" ping-pong ON hone pe badalna padega.

**Banate waqt tay karna:**
- Alag EA ya 18f ka option? SL kahan (sweep extreme + buffer, ya box height ka hissa)?
- Ping-pong me ek box pe zyada se zyada kitni trade, aur kitne loss ke baad box band?

**Status (18i):** ⏳ sirf note – abhi code nahi bana. User "banao" bole tabhi banana. Rule 2 lagega: pehle Strategy Tester me alag se test.

### 18j. MODULE 31 – Fixed-Range Volume Profile (POC / VAH / VAL / HVN / LVN) mean reversion
Source: TradingLab ("The Secret To Using The Volume Profile").
Banana hai: MT5 EA (MQL5) + TradingView (Pine Script v6). Source ne win rate nahi diya.

1. **Volume Profile engine:**
   - `InpVPTimeframe` (HTF bias ke liye H4 / D1 / W1, ya chart TF). Anchor: sabse naya major swing Low → High (ya High → Low),
     `InpVPMinBars`–`InpVPMaxBars` 50–200 bars, `InpVPBins` 60.
   - Har bar ka volume (MT5 `TickVolume`, Pine `volume`) uske Low–High wale bins me proportion se baanto.
   - **POC** = sabse zyada volume wale bin ka midpoint. **VAH / VAL** = POC se bahar badho (upar / neeche ke padosi bin ka
     volume compare karke) jab tak `InpValueAreaPct` 70% volume andar aa jaye.
   - **HVN** `>= InpHVNMult` (1.5) x average bin volume = strong S&R. **LVN** `<= InpLVNMult` (0.5) x average = khaali zone, price tez.
2. **Entry:**
   - **BUY ("sasta"):** `Low <= VAL + InpZoneTolATR * ATR(14)`.
   - **SELL ("mehnga"):** `High >= VAH - InpZoneTolATR * ATR(14)`.
   - `InpRequireSDConfluence` (ON/OFF): VAL pe / thoda neeche unmitigated demand; VAH pe / thoda upar supply.
   - `InpRequireTriggerCandle` (ON/OFF): engulfing, lambi wick pin bar, ya VAL ke upar / VAH ke neeche wapas close.
   - Optional `InpEnablePOCBounce`: HTF uptrend me price VAH ke upar se POC tak aaye + bullish rejection → BUY, target VAH / prior high.
   - Optional LVN boost: entry → POC ke raaste me LVN ho to priority.
   - **Cooldown:** VAL / VAH ke ek excursion pe 1 trade, jab tak price POC pe na laute ya naya swing leg profile reset na kare.
3. **SL:** Long `SwingLow - InpSLBufferATR * ATR(14)` (rejection low / demand ke neeche); Short `SwingHigh + ...`.
4. **TP (2 stage):** TP1 = POC pe `InpTP1ClosePct` 50% close + baaki ka SL break-even (`Entry + InpBEOffsetPts`).
   TP2 = opposite side (Long VAH, Short VAL).
5. **Risk:** TP2 distance ÷ SL distance `< InpMinRR` (1.5) → skip. Lot `InpRiskPercent` 1.0%.
6. **Visuals:** histogram (HVN / LVN alag), shaded value area, red POC, dashed VAH / VAL, label: `ProfileTF`,
   zone (`CHEAP < VAL` / `FAIR VALUE` / `EXPENSIVE > VAH`), POC, VAH, VAL.

**Claude ki tippani:**
- **`InpMinRR` asli RR se bada dikhta hai:** gate TP2 dekhta hai, par aadhi position POC pe hi band hoti hai. Maan lo POC beech me hai
  aur TP2 = 1.5R: poori jeet = 0.5 x 0.75R + 0.5 x 1.5R = **1.125R**; TP1 ke baad break-even = **0.375R**; loss = -1R.
  Sirf poori jeet / poora loss ginein to bhi break-even win rate ~47%. Sujhaav: gate blended RR pe lagao.
- **Trend filter nahi:** strong downtrend me VAL ke neeche BUY baar-baar SL kha sakta hai. Sujhaav: HTF trend ke khilaf trade OFF
  ka option, aur `InpRequireTriggerCandle` default ON.
- **Volume asli nahi:** forex / Gold CFD me tick volume broker ka hota hai, isliye POC / VAH / VAL broker ke hisaab se badlenge,
  aur MT5 / TradingView ke levels alag aa sakte hain.

**Banate waqt tay karna (prompt me khula hai):**
- Trade khulne ke baad profile badle to TP1 / TP2 entry wale levels pe lock rahein ya update hon? (Sujhaav: lock.)
- "Major swing" ka pivot size; swing sirf confirm hone ke baad anchor ho (repaint se bachne ke liye).
- Dono confluence ke default ON/OFF; `InpZoneTolATR`, `InpSLBufferATR`, `InpBEOffsetPts` ke default nahi diye.
- POC bounce sirf BUY ke liye likha hai; SELL mirror bhi chahiye? Iska SL bhi nahi diya.

**Status (18j):** ⏳ sirf note – abhi code nahi bana. User "banao" bole tabhi banana. Rule 2 lagega: pehle Strategy Tester me alag se test.

### 18k. MODULE 32 – Weekly Lateral Box Breakout Swing (20-MA + MACD trail)
Source: Financial Wisdom ("The Only Swing Trading Strategy You Need | Weekly Breakout Strategy").
Banana hai: MT5 EA (MQL5) + TradingView (Pine Script v6). Mool roop se stocks ki strategy. Prompt me win rate nahi diya.

1. **Timeframe + trend filter:** `InpBoxTimeframe` default W1 (D1 / H4 bhi). Sirf BUY (`InpAllowShorts = false`; SELL optional).
   - Breakout candle `Close > MA(20)` aur MACD (12, 26, 9) `MACD Line > Signal Line`.
   - Optional `InpRequireMultiYearHigh` (OFF; stocks ke liye): close `InpHighLookbackBars` 520 weekly bars (10 saal) ke high ke upar.
2. **Box:** breakout se theek pehle kam se kam `InpMinBoxBars` 6 candles range me; height `<= InpMaxBoxHeightPct` 20%.
3. **Breakout candle (sab zaroori):**
   - Close `BoxHigh` se kam se kam `InpMinBreakoutPct` (1–3%) upar.
   - `(Close - Low) / (High - Low) >= InpMinClosePos` (0.50).
   - `Volume >= InpBreakoutVolMult` (1.2) x SMA(Volume, 20).
   - `BreakoutScore >= 65` (breakout %, close high ke kitne paas, volume) aur `RiskScore >= 60` (SL jitna tight, score utna zyada).
4. **Entry (agle bar pe, breakout close pe nahi):**
   - Buy Stop `BreakoutClose + InpEntryBufferPts`.
   - Naya week `BreakoutClose` ke upar gap se khule aur risk `<= InpMaxSLPct` ho → market entry (`InpAllowGapEntry = true`).
   - Cancel: `InpPendingExpiryBars` 1 bar me trigger na ho, ya price `BoxMid` ke neeche jaye.
5. **SL:** `BoxLow + InpSLBoxPosRatio (0.40–0.50) * (BoxHigh - BoxLow)`. SL distance `> InpMaxSLPct` → trade skip
   (stocks 20%, FX / Gold 2–5%).
6. **Exit:** fixed TP nahi. W1 `MACD Line` signal ke neeche close pe cross → band. Optional: +1R / +2R pe break-even,
   ya weekly close 20-MA ke neeche → band.
7. **Lot:** `InpRiskPercent` 1–2% ÷ SL distance.
8. **Visuals:** shaded box, 20-MA, Buy Stop line, SL line, panel: `BoxBars`, `SL%`, `BreakoutScore`, `RiskScore`, MACD trail status.

**Claude ki tippani:**
- **Gold / FX pe box aur SL cap ka takraav:** SL box ke 45% pe, isliye 20% ka box ~10–12% SL deta hai, jo 2–5% cap se skip hoga.
  Breakout 1% upar ho to 5% cap ke liye box zyada se zyada ~7.9%, 2% cap ke liye ~1.9%. Gold / FX pe
  `InpMaxBoxHeightPct` aur `InpMinBreakoutPct` dono chhote karne honge (ya ATR se naapna).
- **MACD MT5 aur TradingView me alag:** MT5 ke built-in `iMACD` ki signal line SMA hai, TradingView ki EMA. Dono me same
  signal chahiye to EA me signal line EMA se khud nikalni hogi. Entry aur exit dono isi pe hain.
- **Bahut kam trade:** W1 pe ek symbol pe saal me shayad gine-chune hi signal (andaza). Ek symbol ka test 30 trade tak nahi pahunchega;
  kai symbols, ya D1 / H4 pe bhi test karna.
- **Lamba hold:** hafto–mahino ka swap aur weekend gap ka risk (gap me SL slip ho sakta hai). Volume CFD me sirf tick volume.

**Banate waqt tay karna (prompt me khula hai):**
- `BreakoutScore` / `RiskScore` ka exact formula aur weights nahi diye. Pehle version me OFF rakh ke sirf seedhe rules test karein?
- Kaunse symbols (Gold / BTC / stocks CFD) aur kaunsa timeframe?
- Range wali values ke exact default: `InpMinBreakoutPct`, `InpSLBoxPosRatio`, `InpRiskPercent`, `InpMaxSLPct`; `InpEntryBufferPts` diya hi nahi.

**Status (18k):** ⏳ sirf note – abhi code nahi bana. User "banao" bole tabhi banana. Rule 2 lagega: pehle Strategy Tester me alag se test.

### 18l. MODULE 33 – Level-to-Level (LCE) Set-and-Forget Supply & Demand
Source: Tradewriter ("Why I stopped trading price action & now make $1k/day"). Title ka $1k/day sirf daawa hai; prompt me
win rate ya backtest nahi diya. Banana hai: MT5 EA (MQL5) + TradingView (Pine Script v6).

**L-C-E = Levels → Conditions → Execution.** Candlestick pattern nahi. Levels ke beech (no-man's land) koi entry nahi.

1. **L – Levels:**
   - Supply / Demand zone = base candle / cluster jahan se displacement `>= InpImpulseATR` (1.8) x ATR(14) nikla **aur**
     origin / breakout volume `>= InpVolSurgeMult` (1.5) x SMA(Volume, 20).
   - Unmitigated zones ki ladder: upar `NextSupplyLow` / `NextSupplyHigh`, neeche `NextDemandHigh` / `NextDemandLow`.
   - Setup tabhi check ho jab price zone ko touch kare.
2. **C – Conditions:**
   - **BUY (sirf demand se):** price `InpTrendEMA` (50 ya 200) ke upar **aur** momentum positive (RSI(14) > 50 ya MACD > Signal).
   - **SELL (sirf supply se):** price EMA ke neeche **aur** momentum negative.
   - Session (ON/OFF): jaise 09:30–11:30 New York; `InpSessionStartHr` / `InpSessionEndHr`.
   - **RR gate:** next opposing level tak distance ÷ zone invalidation tak distance `< InpMinRR` (2.0) → skip.
3. **E – Execution:**
   - Zone tap pe turant: BUY `NextDemandHigh`, SELL `NextSupplyLow`. Confirmation candle ka wait nahi.
   - SL: `NextDemandLow - InpSLBufferPts` / `NextSupplyHigh + InpSLBufferPts`.
   - TP: `NextSupplyLow - InpTPBufferPts` / `NextDemandHigh + InpTPBufferPts`.
   - **`InpSetAndForget = true`:** trade khulne ke baad sirf TP ya SL; beech me koi exit nahi. Risk `InpRiskPercent` 1.0%.
4. **Visuals:** supply (red) / demand (green) boxes, `ENTRY LEVEL`, `INVALIDATION SL`, `TARGET LEVEL` lines; panel: `Bias`,
   `Active Level`, `Next Opposing Level`, `Calculated R:R`, `Set-and-Forget Lock: ON`.

**Claude ki tippani:**
- **Momentum filter entry se takraata hai:** BUY demand tak girne pe hota hai, aur tab chart TF ka RSI aksar 50 ke neeche aur MACD
  signal ke neeche hota hai. Same TF pe filter lagaya to achhe pullback bhi skip honge. Sujhaav: trend / momentum HTF pe
  (jaise entry M15, filter H1 / H4), zone tap chart TF pe.
- **2R pe break-even win rate 33.3%** (kharche se pehle). RR gate me buffer aur spread wala asli entry / SL / TP lena, sirf zone distance nahi.
- **Bina confirmation tap entry:** tez news move zone ke aar-paar ja sakta hai. News filter ka option rakhna; NY 10:00 ke US data
  is session window ke andar aate hain.
- **Set-and-forget ka matlab** break-even, trailing aur recovery hedge bhi OFF. Isliye ise hedge / DCA wale EA me mix nahi karna;
  alag EA ya alag magic.
- **Server time:** 09:30–11:30 New York = 16:30–18:30 (18b wale Vantage GMT+2/+3 hisaab se). Code me sirf ghante (`Hr`) nahi,
  minute bhi chahiye, warna 09:30 set nahi ho sakta.

**Banate waqt tay karna (prompt me khula hai):**
- `InpTrendEMA` 50 ya 200? Momentum RSI ya MACD? Kaunsa timeframe?
- Opposing level na mile (naya high / low) to: skip ya fixed RR? (Sujhaav: skip.)
- Zone kab mitigated: pehle touch pe ya paar close pe? Ek zone = ek trade? (Sujhaav: ek touch, ek trade.)
- Base cluster kitni candles ka, zone kitna purana chalega, zone ki max height; `InpSLBufferPts`, `InpTPBufferPts` ke default nahi diye.

**Status (18l):** ⏳ sirf note – abhi code nahi bana. User "banao" bole tabhi banana. Rule 2 lagega: pehle Strategy Tester me alag se test.

### 18m. MODULE 34 – 3-Step A+ Supply & Demand + 6 Keys + Close-Only Trail
Source: Trade with Pat ("The 3 Step A+ Supply & Demand Strategy (That Actually Works)").
Banana hai: MT5 EA (MQL5) + TradingView (Pine Script v6). Prompt me win rate / backtest nahi diya.

**Step 1 – Zone:**
- Session London + New York (filter ON/OFF). Optional: NY 9:30 ka 15-min (3 x M5) ORB direction filter.
- Base se `InpMinImpulseBars` 3+ lagatar strong candles, kam se kam ek FVG. **Key 6:** us leg se BOS zaroori, warna zone reject.
- Zone size: origin candle badi (`Body >= InpLargeCandleATR * ATR(14)`) → sirf **body**; chhoti (ya 2–3 chhoti base candles) → **wick-to-wick**.

**Step 2 – Trend (3 layer):**
- Execution TF: HH/HL + bullish BOS (BUY), LH/LL + bearish BOS (SELL).
- `InpTrendEMA` 50 ke sahi side + doori `|Close - EMA| >= InpMinEMAGapATR * ATR(14)`. Pichhle 20 bars me EMA cross
  `>= InpMaxEMACrosses` (3) → pause.
- HTF (`InpHTF`) structure same direction: H1 entry → H4, M5 entry → H1.

**Step 3 – Entry aur 6 keys:**

| Key | Rule |
|---|---|
| 1 Fresh | Sirf **pehla touch**; use hua zone hamesha ke liye khatam |
| 2 Close / wick | Wick andar ya thoda paar + wapas andar close = valid. Far edge ke paar **close** = zone turant delete |
| 3 Confluence | Zone + purana S/R flip aur/ya Trend EMA = A+ (score ya optional gate) |
| 4 Extreme | Ek leg me kai zone → sabse neecha demand / sabse uncha supply (`InpPreferExtremeZone`) |
| 5 Discount / premium | Swing Low–High fib: demand 50% ke neeche, supply 50% ke upar |
| 6 BOS | Step 1 dekho |

- **Slow approach:** pullback me kam se kam 1 ulti-rang candle aur approach body `<= InpMaxApproachBodyATR * ATR(14)`. Seedha tez girta price → no entry.
- **Trigger:** valid tap ke baad pehli sahi rang ki candle ke **close** pe entry (demand pe bullish, supply pe bearish).

**SL / exit:**
- SL demand zone / sweep wick ke neeche (EMA paas ho to uske bhi peeche); supply ke upar.
- `InpExitMode` A `RECENT_STRUCTURE_RR`: recent swing high / low, `InpMinRR` 1.4 (1.4R–1.85R).
- `InpExitMode` B `CLOSE_ONLY_TRAIL`: ATR / SuperTrend line; wick pe exit nahi, sirf candle **close** line ke paar ho tab.
- Risk `InpRiskPercent` 1.0%.

**Visuals:** `FRESH` / `A+ STACK` zone boxes, 50% line, Trend EMA, pink trail line, 6-key checklist HUD.

**Claude ki tippani:**
- **Rules ka takraav:** Key 5 gehra pullback (50% se neeche) aur Key 3 zone EMA ke paas maangta hai, jabki Step 2 entry pe price ko EMA se
  **door** aur sahi side chahta hai. Entry ke waqt naapa to A+ setups hi skip honge. Sujhaav: EMA doori impulse / BOS ke waqt naapo,
  entry ke waqt sirf HTF trend.
- **Close-only trail ke saath broker pe hard SL hamesha rahe.** Warna news candle close hone tak loss SL se kaafi bada ho sakta hai.
- **RR kam:** 1.4R pe break-even win rate 41.7%, 1.85R pe 35.1% (kharche se pehle).
- **Bahut saare filter (~12):** trade kam aur overfit ka risk. Har filter ka alag ON/OFF; pehle zone + BOS + fresh + trigger
  test, phir ek-ek filter jod ke dekho kaunsa sach me madad karta hai.
- **18l (Module 33) ke saath:** dono supply / demand. 18l tap pe turant entry, 18m reaction candle ka wait. Zone engine ek hi
  banake dono entry modes option me de sakte hain.

**Banate waqt tay karna (prompt me khula hai):**
- Exit mode A ya B default?
- Tap ke baad reaction candle ka kitni candles tak wait? Tap ke baad entry na mile to zone khatam (Key 1)?
- ORB filter chahiye ya OFF?
- Default nahi diye: `InpLargeCandleATR`, `InpMinEMAGapATR`, `InpMaxApproachBodyATR`, trail ka ATR period / multiplier, SL buffer.

**Status (18m):** ⏳ sirf note – abhi code nahi bana. User "banao" bole tabhi banana. Rule 2 lagega: pehle Strategy Tester me alag se test.

### 18n. MODULE 35 – 3 Order-Flow Tricks (Delta Absorption + Volume-Void FVG + CVD Divergence)
Source: Fabervaale ENG ("3 Order-flow Trading Tricks Exposed!").
Banana hai: MT5 EA (tick / intrabar delta proxy) + TradingView (Pine Script v6, intrabar / CVD proxy). Win rate nahi diya.

1. **Delta / CVD engine:** har bar ka buy volume, sell volume, `Delta = Buy - Sell`, total volume, aur session pe reset hone wala CVD.
   - MT5: `CopyTicks` se bid/ask uptick–downtick. Ticks na milein to fallback
     `Delta = TickVol * ((2*Close - High - Low) / max(High - Low, Point))`.
   - Pine: `request.security_lower_tf` (1m / 1s), fallback bar ka rang.
   - `AvgVol = SMA(TotalVol, 20)`, `AvgAbsDelta = SMA(|Delta|, 20)`.
2. **Trick 1 – Range absorption + pre-breakout:**
   - **Bullish absorption (`RangeLow`):** `Delta <= -InpAbsDeltaMult * AvgAbsDelta`, `TotalVol >= InpVolSpikeMult` (1.8) x AvgVol,
     phir bhi `RangeLow` ke neeche close **nahi**. Bearish: `RangeHigh` pe mirror.
   - **Trigger:** uske baad surge bar `TotalVol >= InpBreakVolMult * AvgVol` aur `Delta >= InpAggDeltaMult * AvgAbsDelta` →
     breakout se pehle BUY (SELL mirror).
3. **Trick 2 – Volume Void:** impulse swing A–B pe Fixed-Range Volume Profile (`InpVPBins` 80), 70% Value Area ke **andar** sabse kam
   volume wala bin = `VoidPrice`. `VoidPrice ± InpVoidTolPts` pe tap + trade direction me close / delta shift → entry.
4. **Trick 3 – CVD vs price divergence** (pivot 3 / 3):
   - **Mode A (reversal):** support pe price Equal / Higher Low par CVD Lower Low → agli bullish / positive-delta bar pe BUY.
     Resistance pe price Equal / Lower High par CVD Higher High → SELL.
   - **Mode B (trend continuation):** Trick 1 / 3A ke baad trend me pullback bar: delta strong negative par price naya lower low na banaye →
     turant BUY (SELL mirror).
5. **SL / TP:** SL absorption extreme (`AbsorptionLow - InpSLBufferPts` / `AbsorptionHigh + ...`) ya void shelf ke peeche.
   TP opposite range / HVN, ya `InpTargetRR` 2.0R. Optional 50% close 1R pe + break-even. Risk 1.0%, spread filter,
   ek absorption zone = ek entry.
6. **Visuals:** CVD sub-window, `ABSORPTION` arrows, Volume Void line, HUD (`BarDelta`, `SessionCVD`, `Absorption State`, `Void Level`).

**Claude ki tippani:**
- **Gold / forex CFD pe asli order flow nahi milta.** Broker sirf quote ticks deta hai, asli buy / sell trades nahi. Tick direction se bana
  delta sirf andaza hai aur har broker pe alag hoga. Strategy poori tarah delta pe khadi hai, isliye ye sabse bada risk hai.
- **Fallback formula absorption nahi pakad sakta:** ye delta candle ke close se banata hai. Range low se rejection (close upar) pe fallback
  delta **positive** aata hai, jabki rule heavy **negative** maangta hai. Misaal: low 99.8, high 101, close 100.7 → +0.5 x volume.
  CVD divergence bhi phir price ka hi hisaab ban jata hai. Sujhaav: ticks na hon to Trick 1 aur 3 **OFF**, fallback nahi.
- **BTC sabse sahi jagah:** Binance klines me asli taker buy volume hota hai, usse asli delta banta hai. TradingView pe bhi BINANCE:BTCUSDT.
  MT5 Strategy Tester me `WebRequest` nahi chalta, isliye test ke liye data pehle file me lana hoga. Gold ke liye asli data COMEX futures (GC) ka hai.
- **Partial ke baad asli RR:** 2R target + 50% 1R pe = poori jeet 1.5R, TP1 ke baad break-even 0.5R.
- **Trick 2** ka volume profile 18j (Module 31) wala engine hi hai; dobara likhne ki zarurat nahi.

**Banate waqt tay karna (prompt me khula hai):**
- Pehle kis pe: BTC (asli delta) ya Gold (proxy)? Sujhaav: BTC.
- Teeno tricks alag strategy (apna tag + ON/OFF), ya milke? Sujhaav: alag tag, taaki win / loss alag dikhe.
- Range kaise pakdein (18f wala accumulation box use kar sakte hain)?
- Trick 2 ki direction: void pe trade impulse A–B ki direction me hi? (Sujhaav: haan.)
- Default nahi diye: `InpAbsDeltaMult`, `InpBreakVolMult`, `InpAggDeltaMult`, `InpVoidTolPts`, `InpSLBufferPts`, CVD session reset ka time.

**Status (18n):** ⏳ sirf note – abhi code nahi bana. User "banao" bole tabhi banana. Rule 2 lagega: pehle Strategy Tester me alag se test.

### 18o. MODULE 36 – LRL vs HRL Liquidity Trap (Near POI vs Extreme POI router)
Source: Brad Goh / The Trading Geek ("STEAL This EASY Liquidity TRAP Trading Strategy").
Banana hai: MT5 EA (MQL5) + TradingView (Pine Script v6). Prompt me win rate nahi diya.

1. **3 timeframe:**
   - **HTF** (`InpHTF`, H1 / H4): direction – HH/HL + bullish BOS, ya LH/LL + bearish BOS.
   - **MTF** (`InpMTF`: M15 intraday, M5 scalp, H4 swing): POI aur LRL / HRL **sirf yahin** (LTF pe kabhi nahi – noise).
   - **LTF** (`InpLTF`: M15 → M5, M5 → M1): sirf entry confirmation.
2. **Do POI (MTF BOS ke baad):**
   - **Extreme POI** = push ka origin supply / demand (external swing pe); toota to trend badla.
   - **Near POI** = push leg ke beech chhote pause ka sabse paas wala zone.
3. **Router (asli naya hissa) – MTF pullback kaisa hai:**

| | LRL (low resistance) | HRL (high resistance) |
|---|---|---|
| Pullback ki shuruaat | Tez V-shaped sweep **nahi** | Inducement + tez V-shaped sweep + MTF internal market shift |
| Shape | Dheere, saaf trendline / channel, `>= 2` kamzor internal swings (peeche stop loss jama) | Strong momentum; sweep ka origin = `HRL_OriginZone` |
| Trade zone | **Near POI** | Near POI **skip**, sirf **Extreme POI** |
| TP | Full external MTF swing | `HRL_OriginZone` (optional: 75% wahan + BE, 25% external swing tak) |

   - Optional `InpAllowHRLCounterTrend` (OFF): HRL sweep + shift ke baad Extreme POI tak counter-trend trade.
4. **LTF entry (chune hue POI ke tap ke baad, dono zaroori):** (a) LTF liquidity sweep POI ke andar / thoda paar,
   (b) LTF market shift (MSS / CHoCH) ka **close**. Blind limit nahi.
   - `AGGRESSIVE_SHIFT_CLOSE`: shift candle close pe market.
   - `CONSERVATIVE_ORIGIN_RETEST`: shift ke origin LTF zone ka retest.
5. **SL / risk:** SL LTF sweep high / low ke paar (ya Extreme POI ke paar + `InpSLBufferPts`). Set-and-forget: sirf SL, TP ya structure
   invalidation. `InpRiskPercent` 1.0%, `InpMinRR` 2.0.
6. **Visuals:** dono POI boxes (active wala highlight), LRL trendline `$$$`, `HRL_OriginZone` box, LTF `SWEEP` + `MSS`,
   HUD (`HTF Bias`, `MTF Regime`, `Active POI`, `Target Mode`).

**Claude ki tippani:**
- **Router hi asli edge hai, isliye use hi test karna:** same entry teen tarah chalao – hamesha Near, hamesha Extreme, aur router.
  Router dono se achha na ho to ye module sirf complexity hai.
- **Teesri haalat nahi batayi:** pullback na saaf LRL ho na saaf HRL (jaise sirf 1 swing, ya sweep bina market shift). Sujhaav: skip.
- **"V-shaped" aur "kamzor swing" number me nahi diye.** Code ko chahiye, jaise sweep ke baad N bars me X * ATR(14) ka ulta move.
  Inhi numbers pe LRL / HRL ka nateeja tikega, isliye overfit ka khatra yahin hai.
- **Set-and-forget aur 75% partial + break-even aapas me takraate hain.** Ek default chunna hoga.
- **Purana hissa:** HTF bias, sweep, MSS, OB / POI SMCTrendHedgeEA me pehle se hain (section 1–4). Naya sirf Near / Extreme + LRL / HRL router hai.

**Banate waqt tay karna (prompt me khula hai):**
- LRL me Near POI pe SL lage to usi leg me Extreme POI pe doosri trade allowed? (Sujhaav: OFF default, ek leg = ek trade.)
- Regime kab lock ho? (Sujhaav: Near POI ke tap pe, sirf closed MTF candles se – repaint nahi.)
- RR gate HRL me `HRL_OriginZone` tak naapna (external swing tak nahi). SL default: LTF sweep ya Extreme POI?
- Kaunsa TF set default: H4 / M15 / M5, ya H1 / M5 / M1?

**Status (18o):** ⏳ sirf note – abhi code nahi bana. User "banao" bole tabhi banana. Rule 2 lagega: pehle Strategy Tester me alag se test.

## 19. DD recovery ideas (user ne bheje) – alag EA, alag chart
1. **First-and-Last order offset:** poore basket ke profit ka wait nahi. Sabse naya trade achhe profit me aaye to
   usko aur sabse zyada loss wale trade (ka hissa) ek saath net profit (jaise +$50 / +$100) pe close karo.
2. **Dynamic partial hedge:** ek side ka net lot imbalance / DD limit (15–20%) cross kare tabhi opposite side me
   50–70% volume ka hedge. Pullback pe hedge profit me close, us profit se phanse trades ka load kam.
3. **Trend-scalper engine:** alag magic pe chhota trend-following scalper (EMA/SMC direction). Uska 100% profit
   sabse bade losing order ko partially close karne me lage.
4. **Volatility spike pause (BTC):** abnormal badi candle (ATR spike / $1,000–2,000) pe naye orders 10–15 min pause.
- User ki shart: trades unlimited, no SL, no TP, sirf smart trailing + smart fast recovery hedge.

**Spec (user):** recovery = scalper ka naya profit sabse purane loss ko kaate; exit sirf profit / group profit;
trend jitna strong utna wide trail, trend palte to tight; trades unlimited, spread shart nahi;
inputs sirf Lot, 5X multiplier, Max DD, Magic.
**Trade logic (user):** EMA trend (M5 9/21/50 + H1 EMA50, M15 for strong) + reaction zones:
H4 previous 5 candles HLOC, Y / 6M / 3M / 1M / 1W / 3D / D HLOC, M15/H1 support-resistance (2+ touches).
Entries: rejection (wick / engulf on M1) or break & retest, trend direction, room to the next big level.
Also (user: "saare add karo"): round numbers, Asia/London/NY session high-low, liquidity sweep reclaim,
M5/M15 FVG + order block confluence, daily VWAP pullback, RSI divergence / volume spike confirmation.
5X = strong trend + W-or-bigger level + rejection/sweep. Panel on chart (trend, trail mode, scalps, pool,
main basket, DD hedge, pause, nearest levels, last action). 4 symbols (XAU, BTC, ETH, USOUSD), one chart each,
recovers that symbol's main EA trades; presets magic 990100 / 990200 / 990300 / 990400.
**Fast recovery + day close (user):** every booked profit cuts the oldest loser on the same tick (min-lot cuts
allowed); First-Last keeps 20% net, 80% cuts the loss. Day close in profit: all closes are profit-only (trail,
group, pool-paid cuts), so booked day P/L never goes negative (except Max DD); from 23:00 server no new scalps,
profitable positions booked and fed to recovery. Panel: "Today: +$X booked, $Y loss recovered".
**Status (19):** ✅ `Experts/DDRecoveryScalperEA.mq5` bana – guide `Guides/DDRecoveryScalperEA_Guide.md`, load files `Presets/DDRecovery/`. No fixed $ anywhere: exits only by trend-based smart trail (user). v1.02: news filter + replay learning + setup score + AI lot sizing (optional ONNX via `Python/DDR_TrainONNX.py`).
