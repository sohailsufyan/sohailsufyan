"""Backtest result se ek HTML chart page banata hai (TradingView Lightweight Charts).

docker compose run --rm --entrypoint python -v ./chart:/freqtrade/chart spot \
    chart/make_chart.py user_data/backtest_results/<file>.zip
"""
import argparse
import json
import zipfile
from pathlib import Path

import pandas as pd

from freqtrade.data.history import load_pair_history
from freqtrade.enums import CandleType

HERE = Path(__file__).resolve().parent


def load_result(path: Path) -> dict:
    with zipfile.ZipFile(path) as z:
        name = next(n for n in z.namelist()
                    if n.endswith(".json") and not n.endswith("_config.json") and path.stem == n[:-5])
        return next(iter(json.loads(z.read(name))["strategy"].values()))


def build(result: dict, datadir: Path) -> dict:
    futures = result["trading_mode"] == "futures"
    start = pd.Timestamp(result["backtest_start_ts"], unit="ms", tz="UTC")
    end = pd.Timestamp(result["backtest_end_ts"], unit="ms", tz="UTC")
    hour = lambda ms: ms // 3_600_000 * 3600  # noqa: E731
    pairs = {}
    for pair in result["pairlist"]:
        df = load_pair_history(pair, "1h", datadir,
                               candle_type=CandleType.FUTURES if futures else CandleType.SPOT)
        df = df[(df["date"] >= start) & (df["date"] <= end)]
        times = (df["date"] - pd.Timestamp(0, tz="UTC")) // pd.Timedelta(seconds=1)
        pairs[pair] = {
            "candles": [list(r) for r in zip(times.tolist(), df["open"], df["high"], df["low"],
                                             df["close"])],
            "trades": [{"in": hour(t["open_timestamp"]), "out": hour(t["close_timestamp"]),
                        "short": t["is_short"], "entry": t["open_rate"], "exit": t["close_rate"],
                        "pnl": round(t["profit_abs"], 2), "reason": t["exit_reason"]}
                       for t in result["trades"] if t["pair"] == pair]}
    equity, balance = {}, result["starting_balance"]
    equity[hour(result["backtest_start_ts"])] = balance
    for t in sorted(result["trades"], key=lambda t: t["close_timestamp"]):
        balance += t["profit_abs"]
        equity[hour(t["close_timestamp"])] = round(balance, 2)
    wins = sum(t["profit_abs"] > 0 for t in result["trades"])
    return {"title": result["strategy_name"], "from": str(start.date()), "to": str(end.date()),
            "pairs": pairs, "equity": sorted(equity.items()),
            "stats": {"Net profit": f"{result['profit_total'] * 100:+.1f}%",
                      "Max drawdown": f"{result['max_drawdown_account'] * 100:.1f}%",
                      "Profit factor": f"{result['profit_factor']:.2f}",
                      "Trades": result["total_trades"],
                      "Win rate": f"{wins / max(1, result['total_trades']) * 100:.0f}%",
                      "Market (buy & hold)": f"{result['market_change'] * 100:+.1f}%"}}


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("result", type=Path)
    ap.add_argument("--data", type=Path, default=Path("user_data/data/binance"))
    ap.add_argument("--out", type=Path)
    a = ap.parse_args()
    data = build(load_result(a.result), a.data)
    out = a.out or HERE / f"{data['title']}.html"
    page = (HERE / "template.html").read_text(encoding="utf-8")
    page = page.replace("/*LIBRARY*/", (HERE / "lightweight-charts.js").read_text(encoding="utf-8"))
    page = page.replace("/*DATA*/null", json.dumps(data, separators=(",", ":")).replace("<", "\\u003c"))
    out.write_text(page, encoding="utf-8")
    print("Chart:", out)
