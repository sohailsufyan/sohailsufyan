# Swing Pullback Crypto Bot (Freqtrade)

BTC aur ETH ka bot, do versions me:

| Bot | Kya karta hai | Leverage | Dashboard |
|---|---|---|---|
| `SwingPullbackSpot` | sirf BUY | nahi | http://127.0.0.1:8080 |
| `SwingPullbackFutures` | BUY + SELL | 2x isolated | http://127.0.0.1:8081 |

Dono **paper trading (fake $1,000 each)** par set hain. API key ki zarurat nahi.

## Strategy

1. **Trend (4H):** EMA 9 > 21, RSI > 60 aur price EMA 200 ke upar = BUY. Ulta = SELL (sirf futures).
2. **Entry (5m):** price EMA 21 ko touch kare aur trend ki direction me band ho.
3. **Stop loss:** 2 x 4H ATR. Lot size aise banta hai ki stop lagne par account ka lagbhag 1% hi jaye. Achanak bade gap me zyada bhi ja sakta hai.
4. **Exit:** 1R profit ke baad trailing stop (3 x ATR), ya 4H EMA palatne par.
5. **Break:** 24 ghante me 4 stop loss par 12 ghante, aur 7 din me 6% drawdown par 3 din naya trade nahi.

DCA default OFF hai. ON karne ke liye config me `"position_adjustment_enable": true` likho: sirf 1 add hota hai aur kul risk 1% ke andar rehta hai.

## Backtest (Binance ka asli data, fees + slippage ke saath)

| Period | Bot | Net | Max drawdown | Profit factor | Trades | Win rate | Market |
|---|---|---|---|---|---|---|---|
| **2025 se Nov 2026 (unseen)** | Spot | **+3.2%** | 15.3% | 1.04 | 135 | 30% | -43% |
| **2025 se Nov 2026 (unseen)** | Futures | **+33.1%** | 17.4% | 1.21 | 290 | 36% | -43% |
| Mar 2023 se Dec 2024 (tuning) | Spot | +35.3% | 8.9% | | 160 | 44% | |
| Mar 2023 se Dec 2024 (tuning) | Futures | +44.8% | 17.6% | | 281 | 39% | |

Drawdown band trades par hai. Khule trades ginkar unseen period me spot 17.7% aur futures 20.6% tha.

**Dhyan se padho:**
- Pehla idea (1H trend) 2023-24 me fail hua: spot -32%, futures -47%. 6 variants test kiye, jinme 4H + EMA 200 chuna. Unseen period us chunav ke baad ek hi baar chalaya.
- Profit thode se bade trades se aata hai. Unseen period ke sirf 5 sabse acche trades hata do to spot -$239 aur futures -$21 ho jata hai.
- Spot ka edge lagbhag zero hai, aur 2026 me spot -$50 raha.
- Purana result aage ke profit ki guarantee nahi hai.

## Install (Windows / Mac / VPS)

1. [Docker Desktop](https://www.docker.com/products/docker-desktop/) install karke chalu karo.
2. Yeh repo download karo aur `CryptoBot` folder me terminal kholo.
3. Dashboard ka password banao (ek hi baar):
   ```
   docker compose run --rm --entrypoint python spot user_data/setup_private.py
   ```
   Screen par aaya password note kar lo. Woh `user_data/config_private.json` me bhi rehta hai, jo GitHub par nahi jaati.
4. Dono bots start karo:
   ```
   docker compose up -d
   ```
   Sirf ek chahiye to: `docker compose up -d futures`
5. Browser me dashboard kholo, user `admin` aur wahi password.

Linux VPS par "permission denied" aaye to: `sudo chown -R 1000:1000 user_data`

| Kaam | Command |
|---|---|
| Log dekhna | `docker compose logs -f futures` |
| Band karna | `docker compose down` |
| Restart | `docker compose restart` |

PC band hoga to bot bhi band hoga. 24x7 ke liye VPS use karo. Binance ka API kuch deshon/servers se block hota hai (log me error 451), isliye VPS ki location dekh kar lo.

**Telegram:** @BotFather se token lo aur `config_private.json` me token, chat_id aur `"enabled": true` bharo. Dono bots saath chalane ho to dono ko alag token chahiye.

## Backtest khud chalana

```
docker compose run --rm futures download-data --config user_data/config_futures.json --timeframes 5m 1h 4h --timerange 20241001-
docker compose run --rm futures backtesting --config user_data/config_futures.json --timerange 20250101- --fee 0.0007 --enable-protections
docker compose run --rm --entrypoint python -v ./chart:/freqtrade/chart futures chart/make_chart.py user_data/backtest_results/FILE.zip
```

Spot ke liye `futures` ki jagah `spot` aur `--fee 0.0012`. Aakhri command `chart/` me HTML chart page banati hai.

## Real paisa

Pehle kam se kam 2-3 mahine paper trading dekho. Phir bhi karna ho to:

1. Binance API key banao: **withdrawal OFF**, IP restriction ON. Futures me One-way mode aur Single-Asset mode rakho.
2. Key aur secret sirf `config_private.json` me daalo.
3. Us bot ki config me `"dry_run": false` karo. Paper wali history alag rakhne ke liye `db_url` me file ka naam bhi badlo.
4. Chhoti rakam se shuru karo. Futures me poora margin ja sakta hai.

Paanch repos me se: engine **Freqtrade**, exchange connection **CCXT** (Freqtrade ke andar), charts **Lightweight Charts**. Hummingbot aur Nautilus alag engines hain, isliye saath nahi jode.
