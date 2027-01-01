# M1TrendScalperEA: Gold + BTC, 1 minute

File: `MT5/Experts/M1TrendScalperEA.mq5` (v1.03)

## Lagane ka tarika
1. File ko `MQL5/Experts` me daalo, MetaEditor me kholo, **F7** dabao. 0 errors aana chahiye.
2. XAUUSD aur BTCUSD dono ke alag M1 chart par lagao. Dono par same default inputs chalenge: trend, trailing aur DCA ki doori ATR se apne aap set hoti hai.
3. **Hedging account** zaruri hai. Algo Trading ON rakho.
4. Pehle demo par chalao.

## Trade kab leta hai
- **Bias:** H1 aur H4 dono ek hi taraf (structure + EMA 7/21). Alag-alag hon to naya trade nahi. Panel par `MIXED` = us timeframe me structure aur EMA ulti taraf hain.
- `Bias timeframes` input: default **H1 + H4**. Doosra option **M15 + H1** tez hai, par bias jaldi palatne se hedge zyada khulte hain.
- **Pehla trade:** M1 par EMA 7/21 aur HH/HL (ya LH/LL) bias ki taraf aate hi.
- **Re-entry:** last candle ka break, EMA 7-21 pullback, 38-62% retracement, rejection wick (zone, EMA 21, HL/LH, VWAP, POC).
- Ek candle me ek side par ek hi trade.

## Trade ke baad
| Kaam | Kaise |
|---|---|
| SL / TP | Entry par koi nahi |
| Smart trailing | Sirf profit me. Trend strong = dheela, trend palta = tight |
| DCA | Zone par rejection candle aaye tab |
| Martingale | DCA ke 2nd leg se 1.3x lot (max 0.10) |
| Hedge | Bias ulta ho jaye to basket ka 50% |
| Recovery | Naye profit ka 50% purane loss wale trade band karne me |

Har ek ka alag input group aur ON/OFF hai.

## Basket system
`CUSTOM` = upar wala tarika. `1-10` aur `MASTER` = aapke bheje hue dollar wale plan. Inme entry EA ki apni hoti hai. Step aur target ko `Dollar step multiplier` aur `Dollar target multiplier` se chhota-bada karo.

## Learning
30 strategies aur 10 indicators trade na kholte hain na rokte hain. Har entry par record hote hain aur panel par 0-100 score dikhta hai. 30 band trades ke baad har tag ka weight uske win rate se badalta hai.

Sideways block (inbuilt): 7 me se 4+ sideways vote wale 30 trades total loss me rahe to aise market me naya trade band. 24 ghante baad 10 chhote test trades se dobara faisla.

## Suraksha
- **Equity stop 20%:** EA ke saare trades band, phir RESUME button dabane tak naya trade nahi.
- Max total lot 0.20 (har symbol ka alag: Gold + BTC dono chalein to total 0.40 tak), max 10 legs.
- Equity stop poore account ki equity dekhta hai. Deposit ya withdrawal ko profit/loss nahi maanta.
- PAUSE dabane par koi naya order nahi (hedge bhi nahi). Khule trades ki trailing chalti rehti hai.
- Har order se pehle agle zone tak ka loss check hota hai.
- News, spread, weekend, daily loss aur daily profit filter default OFF hain.

## Test me kya nikla
MetaTrader yahan nahi chal saka. Code ko C++ me badal kar nakli broker par asli 1-minute data chalaya: Gold 23-31 Dec 2026, BTC 6 Dec 2026 - 1 Jan 2027. Candle ke andar ki movement andaze se banayi gayi, spread fixed tha (Gold 0.25, BTC 15), swap 0.

| Account, 0.01 lot | Gold | BTC |
|---|---|---|
| $5,000 | +129, max drawdown 10% | +99, max drawdown 17% |
| $1,000 | **equity stop laga, -181** | **equity stop laga, -184** |
| $5,000, DCA OFF | -67 | -222 |

Bias ka comparison ($5,000, 0.01 lot):

| Bias | Gold | BTC |
|---|---|---|
| H1 + H4 (default) | +129, 156 trend trades, 0 hedge, drawdown 10% | +99, 322 trend trades, 7 hedge, drawdown 17% |
| M15 + H1 | +53, 164 trend trades, 21 hedge, drawdown 8% | -299, 331 trend trades, 41 hedge, drawdown 12% |

BTC ka test alag dinon se shuru karne par kabhi H1 + H4 aage raha, kabhi M15 + H1.

Matlab:
- $1,000 par 0.01 lot bhi bada hai. Test me $5,000 par hi chal paya.
- Sirf entry se paisa nahi bana. Profit DCA se aaya, aur DCA hi sabse bada risk hai.
- `Max open trend trades` ko 3 se 1 karne par drawdown kam hua (Gold 6.8%, BTC 7.6%), lekin trades lagbhag aadhe reh gaye.
- Yeh bahut chhota data hai. Isse aage ke profit ka pata nahi chalta.

## Risk
SL nahi hai. Ek lambi one-way move sab legs ko nuksan deti hai, aur gap me equity stop 20% se zyada par bhi lag sakta hai. Hedge loss ko rokta hai, khatam nahi karta.
