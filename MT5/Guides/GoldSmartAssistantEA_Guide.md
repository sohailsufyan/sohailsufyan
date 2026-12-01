# Gold Smart Assistant EA v1.00 — Guide

File: `MT5/Experts/GoldSmartAssistantEA.mq5`. Ise **ek alag XAUUSD chart** par lagao (koi bhi TF). Ye khud koi strategy trade nahi karta. Aapke manual trades, ICTZoneScalperEA ke trades aur apne one-click trades sambhalta hai.

## Kaunse trades kaise sambhalta hai

| Kaam | ICT trades (2612010) | Scalping trades (2612011) | Manual (0) / one-click |
|---|---|---|---|
| Smart hedge, unlock, re-hedge | ✅ | ❌ | ✅ |
| Pair close / basket close | ✅ | ❌ | ✅ |
| Smart recovery | ✅ | ❌ | ✅ |
| Close buttons, Friday close | ✅ | ✅ | ✅ |
| Risk panel, report, alerts | ✅ | ✅ | ✅ |
| SL / TP / breakeven / trailing | ❌ (EA karta hai) | ❌ | ✅ |

Magic numbers inputs se badal sakte ho: `Trades to watch`, `Trades that can be hedged`, `EA trades: never change their SL / TP`. Assistant ka apna magic number **2612020** hai.

**Zaroori:** jab assistant kisi EA ke trade ko band karta hai (pair, basket, recovery, Friday ya buttons), to close usi EA ke magic number se bhejta hai. Isse ICTZoneScalperEA ka daily loss aur cooldown sahi gina jata hai.

## Smart hedge kaise kaam karta hai

1. **Trigger:** trade apne SL ka 50% rasta ulta chal chuka ho. SL na ho to $5 ulta.
2. **50% hedge:** trigger aate hi ulta trade, aapke lot ka 50% (`Adaptive hedge`).
3. **100% hedge:** M15 candle pichhle M15 swing ke paar ya trade ke zone ke paar close ho jaye (setup fail), to hedge 100% tak badha diya jata hai.
4. **Hedge ka SL** aapke trade ki entry par hota hai. **TP** agle zone (score 2+) se thoda pehle.
5. Hedge 0.5 × ATR(M15) profit me aa jaye, to uska SL breakeven par.
6. **Smart unlock:** M5 candle aapke trade ki taraf break de (M5 swing ke paar close), to hedge band.
7. **Dobara hedge** sirf naye M15 fail ke baad. Ek trade par max 3 hedge.
8. Parent trade band ho jaye aur hedge loss me ho, to hedge band. Profit me ho to breakeven aur trailing.

## Profit me bahar nikalna

- **Pair close:** koi loss wala trade aur ek ulta trade milkar **+$5** ho jayein, to dono band. Baaki chalte rahenge.
- **Basket close:** hedge khula ho aur hedge-group ke saare trades milkar **+$10** ho jayein, to sab band.
- **Smart recovery:** hedge profit me band hua, to us profit se loss wale trade ka utna hissa band kiya jata hai jitna wo profit cover kare.
- **Basket max loss:** hedge-group ka kul loss balance ka **2%** ho jaye, to sab band.

## Buttons

`BUY` / `SELL` (one-click, lot risk 0.5% se, SL 1 × ATR(M15), TP 2R), `CLOSE ALL`, `CLOSE +` (profit wale), `CLOSE -` (loss wale), `CLOSE BUY`, `CLOSE SELL`, `HEDGE: ON/OFF`, `PAUSE`, `REPORT`.

Close buttons saare watched trades par lagte hain, scalping wale bhi.

## Panel

- H1 trend, Fib zone, paas ka support / resistance zone (score aur sources)
- Spread, ATR, session, agla bada news
- Lot calculator
- Hedge-group trades aur unka kul P/L
- Basket breakeven aur +$10 target ka bhav (chart par peeli aur hari line bhi)
- Aaj kitne hedge, unlock, pair close, basket close, recovery hue
- Risk: kul BUY / SELL lot, net lot, margin level, margin call ka andaaza
- Last action aur kya ruka hua hai, aur kyun

## Guards

- Spread 0.3 × ATR(M15) se zyada ya bada USD news ±15 min: naya hedge / DCA / unlock nahi. Pair aur basket close chalte rehte hain.
- Friday 23:00 (server) ke baad saare watched trades band.
- Kul lot max 50.

## Alerts (popup + mobile)

Price kisi strong zone (score 3+) me ghuse, H1 trend palte, ya bada news 15 min me ho. Din badalne par report aati hai (`REPORT` button se kabhi bhi).

## Dhyan rakhna

- Same symbol par hedge naya profit nahi banata. Wo loss ko rok deta hai aur price ke wapas aane ka mauka deta hai. Fayda tab hai jab price ulta jaakar wapas mude.
- MT5 Strategy Tester ek saath do EA nahi chalata, isliye ye assistant aur ICTZoneScalperEA saath me tester me test nahi ho sakte. Demo par live parkho.
- Compile yahan nahi hua. F7 par error aaye to screenshot bhejna.
- Journal: `MQL5/Files/GoldAssistant_Journal.csv` (har hedge, unlock, pair close, recovery).
