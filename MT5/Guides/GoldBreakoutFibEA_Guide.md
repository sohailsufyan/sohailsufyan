# GoldBreakoutFibEA – Guide (H1 swing breakout + Fibonacci)

Har symbol aur kisi bhi chart timeframe par chalta hai (andar H1 entry aur H4 trend hi use hota hai). Test me fayda saaf sirf Gold par dikha.

## 10 inputs
| Input | Gold | BTC | Kaam |
|---|---|---|---|
| InpMagic | 281226 | 281227 | EA ki pehchan |
| InpMode | 0 | 0 | 0 = normal, 1 = trade band karke ruk jao, 2 = drawdown ginti dobara shuru |
| InpSide | 0 | 0 | 0 = dono, 1 = sirf BUY, 2 = sirf SELL |
| InpMinLegATR | 3.0 | 3.0 | Breakout ki kam se kam taqat |
| InpFibSL | 0.786 | 0.786 | SL ka Fib level |
| InpFibTP | 2.618 | 2.618 | TP ka Fib extension |
| InpRiskPercent | 1.0 | 0.5 | Risk per trade % |
| InpDailyLossPct | 3 | 3 | Itna loss = us din nayi trade nahi |
| InpMaxDDPct | 20 | 20 | Itna drawdown = nayi trade band |
| InpShowZones | true | true | S/R zones dikhana |

Set files: `Presets/GoldBreakoutFib/XAUUSD_H1.set` aur `BTCUSD_H1.set`.

## Trade kaise leta hai
1. **Trend (H4):** last closed H4 candle EMA50 ke upar aur EMA50 upar ja raha ho = sirf BUY. Ulta = sirf SELL.
2. **Swing (H1):** dono taraf 3 candles wala high/low.
3. **Breakout:** H1 candle us swing ke paar **CLOSE** kare. Sirf wick aaye to trade nahi. Sirf pehla close gina jata hai.
4. **Taqat:** breakout ki leg kam se kam 3 x ATR ho, aur candle apni range ke strong hisse me close ho.
5. **Entry:** agli H1 candle khulte hi market order.
6. **SL:** leg ke Fib 0.786 ke peeche + 0.15 ATR buffer.
7. **TP:** Fib extension 2.618. Reward/risk aam taur par lagbhag 1 : 2.3.

Ek time par ek hi trade. DCA, grid, martingale, hedge nahi hai. Doosri trades ko haath nahi lagata.

## Support / Resistance zones
Pichle **Y, 6M, 3M, 1M, 1W, 3D, D** ke Open, High, Low, Close chart par zone (box) bankar aate hain.
- **CLOSE sabse important:** sirf uska box bhara hua aur line moti hoti hai.
- Label me `S` = support (price ke neeche), `R` = resistance (price ke upar).
- `InpShowZones = false` se saare zones band.
- Broker ke paas purani history na ho to woh period nahi dikhega.
- Zones sirf dekhne ke liye hain, entry nahi rokte (neeche test dekhein).

## Test ka sach
Data: Yahoo H1, COMEX gold futures (GC=F), Aug 2024 – Dec 2026. Yeh broker ka spot XAUUSD nahi hai. Swap shamil nahi.

| Gold | Trades | Win rate | Profit factor | Total | Max drawdown |
|---|---|---|---|---|---|
| Poora period | 128 | 41.4% | 1.60 | +45.0R | 7.7R |
| Sirf aakhri 40% | 53 | 41.5% | 1.55 | +17.2R | 5.0R |
| BUY | 80 | 46.2% | 1.94 | +40.2R | 6.6R |
| SELL | 48 | 33.3% | 1.15 | +4.8R | 10.8R |

1R = ek trade ka risk. Lagataar 7 loss tak aaye. Average trade 38 ghante chali.

**Dhyan dein:**
- **Trades kam hain:** hafte me lagbhag 1, roz 2-3 nahi.
- Pehla design (Fib 0.5 pullback entry) chhupaye hue data par fail hua, isliye hata diya. Uske baad yeh design chuna gaya, yaani aakhri 40% data doosri baar dekha gaya. Woh number poori tarah "unseen" nahi hai.
- **Wahi settings 7 doosre symbols par (1,097 trades): profit factor 1.04, yaani lagbhag zero.** ETH 1.28, GBPUSD 1.09, CL 1.05, USDJPY 1.03, EURUSD 0.97, Silver 0.92, Nasdaq 0.91. BTC poora 1.24, par aakhri 40% me 0.92.
- Is period me gold zyada-tar upar gaya, aur zyada-tar kamai BUY se aayi. Edge ka kuch hissa sirf gold ki tezi ho sakta hai.
- EA har symbol par chalega, par fayda saaf sirf Gold par dikha. BTC aur baaki symbols pehle demo par.
- Zones ko entry filter banakar bhi test kiya (Gold, BTC, ETH): pakka fayda nahi mila.

## Risk aur balance
- Default risk 1% per trade. SL aajkal lagbhag $42 - $76 door hota hai.
- 0.01 lot par $48 ka SL = lagbhag $48 risk. **1% risk ke liye lagbhag $4,800 balance chahiye.**
- BTC: SL aajkal lagbhag $630 - $2,480 door. 1 lot = 1 BTC wale broker par 0.01 lot ka risk lagbhag $6 - $25, yaani 0.5% risk ke liye lagbhag $2,700 balance (median SL $1,341).
- Balance chhota ho to 0.01 lot tabhi lagta hai jab uska risk `InpRiskPercent` ke dugne (Gold par 2%) ke andar ho, warna trade skip. $1,000 par aaj zyada-tar trades skip hongi.
- Daily loss 3% ya drawdown 20% par nayi trades band. Khuli trade apne SL/TP par rehti hai.
- Drawdown stop lagne ke baad dobara chalu karna ho: `InpMode = 2` karke EA lagayein, phir wapas `0`.
- `InpMode = 1`: is EA ki trade band aur trading band.
- Deposit ya withdrawal ko EA profit/loss nahi ginta.
- Gold aur BTC dono saath chalayein to dono ka risk judta hai.

## Win rate badhana ho to
`InpFibTP = 2.0` karne se training data par win rate 48% tha, par profit factor 1.63 se girkar 1.33.

## Install
1. File ko `MQL5/Experts/` me copy karein, MetaEditor me kholkar **F7** dabayein.
2. Chart par lagayein, Inputs > Load se set file chunein, Algo Trading ON karein.
3. Pehle Strategy Tester: "Every tick based on real ticks", 2+ saal, apne broker ka data.
4. Phir kam se kam 2-3 mahine demo. Trades kam hain, isliye jaldi faisla na karein.

Yeh code asli MetaEditor me compile nahi hua. Ek nakli MT5 (C++) me compile karke 8 symbols ke data par chalaya gaya. Python test ke 1,261 me se 1,245 trades usi waqt aur usi direction me mile; farq zyada-tar data ke shuru ka hai. F7 par error aaye to woh line bhej dein.

Profit ki guarantee nahi hai.
