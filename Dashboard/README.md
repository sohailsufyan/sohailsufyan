# Market chart wall

36 trading charts ek dark wall par. Tile tap karo to bada interactive chart khulta hai.
Abhi data **simulated** hai (`market.js`), real market se connected nahi.

## Chalana

```bash
npm install
npm start        # phir http://127.0.0.1:8080 kholo
```

Python data tools (Python 3.10+):

```bash
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
git clone https://github.com/binance/binance-public-data   # historical data download scripts
```

## Files

- `market.js`: simulated market. Price, flow aur order book tiles isi se chalti hain.
- `tiles.js`: 36 chhoti drawings (D3 + canvas)
- `detail.js`: bade charts (Lightweight Charts, ECharts, Three.js)
- `vendor.js`: browser files ko `node_modules` se `vendor/` me copy karta hai

Install hain par abhi page me use nahi ho rahe: KLineChart, Plotly, uPlot, ccxt, OpenBB.
