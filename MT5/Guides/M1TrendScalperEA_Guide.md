# M1TrendScalperEA v1.03 – Guide (Gold aur BTC)

**Pehle yeh padhein:** is EA me SL nahi hai. DCA, martingale aur hedge hain. Ek taraf lamba move sab legs ko nuksaan deta hai. Profit ka koi promise nahi. Pehle demo par chalayein. Hedging account chahiye.

## v1.03 me kya badla (trade kyun nahi le raha tha)
- **Trend ki shart aasaan:** pehle H1, H4 aur M1 structure teeno ek taraf hone chahiye the. Asli Gold data (23–31 Dec) pe kuch din ye 0–1% samay hi milta tha, isliye trade hi nahi hota tha.
- **Ab (InpTrendMode = 1):** H1 ka trend side tay karta hai. Entry tab hoti hai jab M1 ki EMA 7/21 bhi usi taraf ho. Usi data pe ye har din lagbhag 50% samay milta hai.
- Purana niyam chahiye to `InpTrendMode = 0`.
- **Chhota account:** "agle zone tak loss" wala check ab pehli trade nahi rokta. DCA aur martingale pe ye check pehle jaisa lagta hai.
- **Sideways block** (seekha hua) ab default me band hai: `InpSideBlock = false`.
- **Equity stop** ke baad EA 24 ghante me khud dobara shuru hota hai (`InpStopHours = 24`). 0 rakhoge to RESUME dabana padega.
- **Wajah likhta hai:** trade nahi ho raha to Experts tab me `M1TS: status ...` line aati hai (zyada se zyada minute me ek baar).
- **Bug fix:** Algo Trading band ho to EA broker ko order ya close ki request nahi bhejta (pehle har 2 second bhejta tha). Hedge band na ho paaye to har tick pe log line nahi likhta. Basket system 2 me SELL basket ek kone ke case me bina wajah band ho sakta tha, wo theek kiya.

## Lagana
1. `M1TrendScalperEA.mq5` ko `MQL5/Experts` me daalein, MetaEditor me **F7** dabayein.
2. XAUUSD ya BTCUSD ka M1 chart kholein, EA lagayein, Algo Trading ON karein.
3. Panel ki doosri line me `Trend UP/DOWN` dikhega. Status line batati hai ki trade kyun ruka hai.

## Panel status
| Status | Matlab |
|---|---|
| WAITING: M1 EMA 7/21 AGAINST THE H1 TREND | M1 abhi trend ke ulta hai, thodi der me trade lega |
| MAX OPEN TREND TRADES | ek side me `InpMaxTrend` (3) trades khule hain |
| BASKET IN RECOVERY | us side me DCA/hedge chal raha hai, nayi trend trade nahi |
| LOSS AT NEXT ZONE TOO BIG | DCA/doosri trade balance ke hisaab se zyada risky hai (`InpProject = false` se hat jaata hai, risk badhega) |
| NOT ENOUGH MARGIN | margin kam hai |
| STOPPED BY EQUITY STOP | 20% DD hua, sab band. RESUME dabayein ya 24 ghante rukein |
| PAUSED | PAUSE button dabaya hua hai |

## Simulator check (bug ke liye, profit ke liye nahi)
- Gold aur BTC, 2–5 din, broker ke stops/freeze level, requote, partial fill, restart ke saath chalaya. Basket system 1–10 aur MASTER bhi chalaye. EA ki galti se ek bhi broker reject nahi. ASan saaf.
- `InpTrendMode = 0` pe nateeja v1.02 jaisa hi nikla.
- $60 aur $80 ke account pe bhi trade khule.
- Simulator ka market banawati hai, uska P/L kuch nahi batata.
