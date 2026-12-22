# Market chart wall

36 trading charts ek dark wall par, **BTC aur Gold ka live data**. Upar BTC / Gold se market badlo.
Tile tap karo to bada interactive chart khulta hai, uske source ke saath.

## Data kahan se aata hai

Page Claude artifact ke andar chalta hai aur dekhne wale ke apne Claude connectors se data leta hai.
Koi API key page me nahi hai.

| Data | BTC | Gold |
|---|---|---|
| Live 1-minute candles, volume (tick count), VWAP, delta | VT Markets `BTCUSD` | VT Markets `XAUUSD` |
| Wahi candles agar VT Markets na chale | TradingView `BINANCE:BTCUSDT` | TradingView `OANDA:XAUUSD` |
| Daily data, volatility, returns | TradingView | TradingView |
| Open interest, basis | TradingView, Binance BTCUSDT perp | TradingView, Binance XAUUSDT perp |
| Asli Delta aur CVD, $100k+ trades, bade order books | TextToQuant, 14-15 exchanges, 1 se 2 ghante purana | nahi milta |
| US news time | TextToQuant | TextToQuant |
| Order book, trades | Crypto.com `BTCUSD-PERP` | Crypto.com `XAUUSD-PERP` |
| Funding, liquidations | TextToQuant BTC | TextToQuant PAXG (gold token) |
| Options | TextToQuant, Deribit | nahi milta, iski jagah gold ki realised volatility |

- TradingView order book aur individual trades nahi deta, isliye wo Crypto.com se hain.
- Crypto.com ka gold perp kam trade hota hai, uske trades der se aate hain.
- Volume Profile, Delta aur Cumulative Delta me buy/sell ka batwara candle ke close se **andaaza** hai.
- Delta, Cumulative Delta, Whale Prints aur Book Shape live hain. BTC me inhe kholkar "Sab exchanges" dabao to 15 exchanges ka asli record dikhta hai, jo 1 se 2 ghante purana hota hai.
- Candles, price, order book aur trades har 5 second me refresh hote hain. TradingView ka data 5 minute ya zyada me, kyunki TradingView ek din me limited calls deta hai. Funding aur options har 10 minute me.

## Local chalana

```bash
npm install
npm start        # phir http://127.0.0.1:8080 kholo
```

Local page me Claude connectors nahi hote, isliye wahan sirf layout dikhega, data nahi.

Python data tools (Python 3.10+):

```bash
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
git clone https://github.com/binance/binance-public-data   # historical data download scripts
```

## Files

- `market.js`: live data lena aur usse har series banana
- `tiles.js`: 36 chhoti drawings (D3 + canvas)
- `detail.js`: bade charts (Lightweight Charts, ECharts, Three.js)
- `vendor.js`: browser files ko `node_modules` se `vendor/` me copy karta hai

Install hain par abhi page me use nahi ho rahe: KLineChart, Plotly, uPlot, ccxt, OpenBB.
