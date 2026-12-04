# Setups Reference – aage ke EA ke liye (Hinglish)

Ye note un saari images aur videos ka hai jo user ne EA banane ke liye diye. Maqsad: **zyada setups =
zyada trade ke chance, aur sirf confirmed setups = zyada winning trades.**
Images `images/` me, video ke frames `videos/` me hain. (Original 2 .mov videos ~53 MB ki thi, repo me
sirf unke frame sheets rakhe hain.)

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
