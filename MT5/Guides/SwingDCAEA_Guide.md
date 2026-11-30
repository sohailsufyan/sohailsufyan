# Swing DCA EA v1.00 (30 Nov 2026): Guide

**Do EAs:** `GoldSwingDCAEA.mq5` (XAUUSD) + `BTCSwingDCAEA.mq5` (BTCUSD)

**Concept:** M1 entries on EMA 21 reactions (H1 trend direction only), DCA averaging down max 10 times ($7/$200 loss steps), adaptive hedging, Fib-based exits with BE lock.

---

## 1. Install

1. Copy `GoldSwingDCAEA.mq5` and `BTCSwingDCAEA.mq5` to `MT5/Experts/`.
2. MetaEditor: **F7** compile.
3. XAUUSD chart → Gold EA, BTCUSD → BTC EA. **Chart M1 rakho** (entries M1 par).
4. Inputs: Load → set file chuno.
5. **Algo Trading ON**.

---

## 2. H1 Trend Gate (Direction Only)

| Filter | UP | DOWN |
|---|---|---|
| **EMA 9 > 21** | ✓ | ✗ |
| **RSI 14 > 60** | ✓ | ✗ |
| **EMA 9 < 21** | ✗ | ✓ |
| **RSI 14 < 40** | ✗ | ✓ |

- **Uptrend = BUY only**, Downtrend = SELL only
- **No counter-trend trades** (no SELL jab H1 uptrend)

---

## 3. M1 Entry: EMA 21 + Multi-TF Confluence

**Trigger:** M1 price touches EMA 21 (within 0.5 × ATR)

**Confirmation:**
- M5 EMA 21 direction = trend direction
- M15 EMA 21 direction = trend direction
- H1 EMA 9 > 21 (up) or < 21 (down)
- RSI 7 divergence (optional, default ON)
- Volume spike (> 20-bar average × 1.5)

**High Prob:** 3+ TF aligned + div + volume → **0.15 lot**
**Medium Prob:** 2 TF aligned, partial filters → **0.10 lot**

---

## 4. Fibonacci Structure

**H1 Leg:** swing low (1.0) to swing high (0)

**Entry Level:** 0.618 (buy/sell at Fib reaction zone)
**TP1:** Fib 0 (high/low) → close 50%, rest to BE
**TP2:** Fib 1.272 → close 50% more
**TP3:** Fib 1.618 → close final
**Hard SL:** Beyond Fib 1.0 + 1×ATR (emergency only)

---

## 5. DCA: Averaging Down (Same Direction)

**Trigger:** Every $7 (Gold) or $200 (BTC) loss from entry

**Example (BUY entry 3520, loss $7 at 3515):**
- Add BUY 0.05 lot at ~3515 (averaging down)
- Next $7 loss (3510) → add BUY 0.05 lot
- Max 10 DCA additions per main trade

**Benefit:** Lower average price, faster recovery on retracement

---

## 6. Hedge: Opposite Direction Protection (Adaptive)

**Trigger:** When DCA count + unrealized loss suggests downside

**Example (if BUY losing, add SELL hedge):**
- Main: BUY 0.10 + DCA BUY 2×0.05 = 0.20 lot (long position)
- Hedge: SELL 0.05 lot (short protection)
- Hedge SL: Set to breakeven when trend resumes

**Max Hedges:** 2-3 (adaptive by ADX/volatility)

---

## 7. Exits

| Level | Action | Note |
|---|---|---|
| **TP1 (Fib 0)** | Close 50%, rest to BE | BE lock = average + $0.50 |
| **TP2 (1.272)** | Close 50% more | Remaining to BE or trail |
| **TP3 (1.618)** | Close all | Final profit |
| **Trailing SL** | Chandelier (swing − 2×ATR) | Protect gains |
| **H1 close+sustain beyond 1.0** | Emergency SL | Closes all |
| **Trend breaks (H1 close sustain)** | Exit remainder at BE/profit | Trend change detected |

---

## 8. Example Trade (BUY)

```
Entry: H1 uptrend, M1 price near EMA 21
  → BUY 0.15 lot at 3520 (Fib 0.618), avg price 3520
  → Set SL = 3500 (Fib 1.0)

Loss $7 (price 3515)
  → Add DCA BUY 0.05 lot, new avg = 3517.5

Loss $14 (price 3510)
  → Add DCA BUY 0.05 lot, new avg = 3515.3

Market retraces UP to 3525
  → TP1 at 3540 triggered: close 50% (0.15 lot)
  → Remaining 0.15 lot locked at BE (3540 + $0.50)
  → Continue to TP2/TP3 or trail on chandelier

Profit: Entry 3520, TP1 3540 = +$20 × 0.15 lot (before DCA avg impact)
```

---

## 9. Lot Sizing

| Scenario | Lot |
|---|---|
| High prob (3+ TF + div + vol) | 0.15 |
| Medium prob (2 TF + partial) | 0.10 |
| DCA (all additions) | 0.05 |
| Hedge (all) | 0.05 |

---

## 10. Set Files (`Presets/SwingDCA/`)

| File | Setting |
|---|---|
| `*_1_Default` | High/medium prob, max 10 DCA, adaptive hedge |
| `*_2_Safe` | Smaller lots (0.10/0.05/0.03), max 5 DCA, 2 hedge |

---

## 11. Panel Display

- Trend (UP / DOWN / --)
- P/L (unrealized)
- Lots open
- DCA count
- Hedge count

---

## 12. Important Notes

- **No DD limit** → manual watch, close manually if needed
- **Close on sustain:** Market must close beyond structure level on H1, not just touch
- **No hedging if trend strong** → hedge only adaptive when market shaky
- **DCA speed:** Add every $7/$200 unrealized loss, no time delay
- **Compile:** Press F7, resolve any errors

---

## 13. Test

1. **Strategy Tester:** 1 year, every tick, `1_Default` preset
2. **Demo:** 2-4 weeks
3. **Real:** Small account first, monitor manually

**F7 par compile karna, fir lagao. Profit me bahar aao! 💪**
