# Strategy Ideas – notes (abhi build NAHI karna, jab bolenge tab)

---

## Idea 1: Daily Candle Open Zone (Power of 3 / AMD) – H1 entry  ⭐ user ko pasand

**Status: BUILT – GoldSwingBreakoutEA v1.02 (engine "PO3", InpUsePO3).**

Screenshots: `img/daily_po3_buy.png`, `img/daily_po3_sell.png`

### Concept
Daily candle teen hisso me banti hai:
1. **Accumulation** – din ke open ke paas sideways
2. **Manipulation** – open ke ULTE taraf jhootha move (wick banata hai, stops lete hai)
3. **Distribution** – asli move, din ke close / high (ya low) tak

Bullish din ka **low** aksar **open ke neeche** banta hai (lower wick),
bearish din ka **high** aksar **open ke upar** banta hai (upper wick).
Isliye entry wahi lena jahan din ki wick banti hai.

### BUY (bullish daily bias) – image 1
- Zone = **Daily Open se neeche** (Open → Low ke beech, "Buy Here" green box)
- H1 par price open ke neeche aaye (manipulation / stop hunt)
- Wahan **neeche se reversal confirm** ho → BUY
- Target: daily close area → daily high (pichle din ka high / range high)

### SELL (bearish daily bias) – image 2
- Zone = **Daily Open se upar** (Open → High ke beech, "Sell Here" red box)
- H1 par price open ke upar jaaye (jhootha pump)
- Upar **reversal confirm** ho → SELL
- Target: daily close area → daily low

### Build karte waqt decide / add karna hai (proposal)
1. **Daily bias kaise:** H4 + D1 market structure (HH/HL = buy din, LH/LL = sell din) –
   v1.01 wala structure code reuse; option: pichle din ka close / D1 EMA
2. **Daily open:** broker server midnight (Vantage) ya New York 00:00 / 17:00 – input
3. **Zone depth:** open se kitna door tak entry (e.g. 0.3–1.5 × D1 ATR ka hissa), bahut gehra gaya to bias cancel
4. **Confirmation (H1/M15):** zone me CHoCH (LH/LL ke baad HH/HL), ya sweep of
   previous H1 low + bullish engulfing / close back above, ya pichle din ke low ka sweep
5. **Time filter:** London / New York open (manipulation aksar Asia ke baad hoti hai)
6. **Ek din me max 1–2 trade per direction**
7. **Exit:** user rule – sirf profit me: partial at daily open wapas, BE, trailing; target daily high/low
8. **Recovery:** zone fail ho (H1 close zone ke neeche + structure tootey) → swing EA wala
   fast recovery (hedge 70%, hedge DCA, trend bank, cycle exit) reuse
9. **Alag magic** (e.g. 7007 / 7008), apne chart par; Recovery Manager me watch list se bahar
10. Chart par daily Open / High / Low lines + Buy/Sell zone box draw

Option: isko alag EA banana ya GoldSwingBreakoutEA me 3rd engine ("Daily PO3") ke roop me add karna.

---

## Pending ideas (pichli baat-cheet se)
- **RecoveryHedgeManager chop filter** – range market (ADX kam / H1 range ke andar) me naya hedge / hedge DCA na khule (Strategy Book improvement #5)
- Scalper lot 7 ya kam rakhna (10–20 lot par range day me bada DD)
