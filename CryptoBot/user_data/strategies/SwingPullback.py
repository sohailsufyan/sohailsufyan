"""
Swing Pullback bot (Freqtrade).

Entry : 4H trend (EMA 9/21 + RSI 14 + EMA 200) ki direction me, 5m EMA 21 ke pullback par.
Stop  : 4H ATR se; stop lagne par nuksan = account ka RISK_PER_TRADE.
Exit  : trailing stop (1R profit ke baad), ya 4H trend palatne par.

SwingPullbackSpot    -> sirf BUY, bina leverage
SwingPullbackFutures -> BUY + SELL, isolated margin, LEVERAGE x
"""

from datetime import datetime

import talib.abstract as ta
from pandas import DataFrame

from freqtrade.persistence import Order, Trade
from freqtrade.strategy import IStrategy, merge_informative_pair, stoploss_from_absolute


def risk_stake(equity: float, risk: float, stop_pct: float, cost_pct: float,
               leverage: float, legs_risk: float = 1.0) -> float:
    """Itna margin ki stop lagne par (fees ke saath) `equity * risk` se zyada na jaye."""
    return equity * risk / ((stop_pct * legs_risk + cost_pct * (2 if legs_risk > 1 else 1)) * leverage)


def stop_price(entry: float, dist: float, best: float, trail: float, is_short: bool) -> float:
    """Fixed stop; best price 1R aage nikalne ke baad `trail` ki doori se peeche chalta hai."""
    sign = -1 if is_short else 1
    initial = entry - sign * dist
    if sign * (best - entry) < dist:
        return initial
    trailed = best - sign * trail
    return min(initial, trailed) if is_short else max(initial, trailed)


class SwingPullbackSpot(IStrategy):
    INTERFACE_VERSION = 3
    timeframe = "5m"
    can_short = False
    process_only_new_candles = True
    startup_candle_count = 400

    # --- Settings ---
    TREND_TF = "4h"         # trend, ATR aur trend-flip exit ka timeframe
    EMA_SLOW_FILTER = True  # True: BUY sirf EMA 200 ke upar, SELL sirf neeche
    RISK_PER_TRADE = 0.01   # ek trade ka max nuksan (1%)
    STOP_ATR = 2.0          # stop = 2 x 4H ATR
    TRAIL_ATR = 3.0         # trailing = 3 x 4H ATR
    COST_PCT = 0.0024       # aana-jaana fees + slippage
    LEVERAGE = 1.0
    RSI_UP = 60
    RSI_DOWN = 40

    minimal_roi = {}        # exit trailing stop / trend flip se hota hai
    stoploss = -0.15        # emergency stop; asli stop custom_stoploss me hai
    use_custom_stoploss = True
    use_exit_signal = True

    # DCA default OFF. ON karne par sirf 1 add hota hai aur kul risk wahi 1% rehta hai.
    position_adjustment_enable = False
    max_entry_position_adjustment = 1

    order_types = {
        "entry": "limit",
        "exit": "market",
        "stoploss": "limit",            # Binance spot par stop-market nahi milta
        "stoploss_on_exchange": True,   # PC band ho jaye tab bhi stop exchange par rahe
        "stoploss_on_exchange_limit_ratio": 0.99,
    }

    def bot_start(self, **kwargs) -> None:
        self._plans: dict = {}

    @property
    def protections(self):
        return [
            # 24 ghante me 4 stop loss -> 12 ghante break
            {"method": "StoplossGuard", "lookback_period_candles": 288, "trade_limit": 4,
             "stop_duration_candles": 144, "only_per_pair": False},
            # 7 din me 6% drawdown -> 3 din break
            {"method": "MaxDrawdown", "calculation_mode": "equity",
             "lookback_period_candles": 2016, "trade_limit": 3,
             "stop_duration_candles": 864, "max_allowed_drawdown": 0.06},
        ]

    # --- Indicators ---
    def informative_pairs(self):
        return [(pair, self.TREND_TF) for pair in self.dp.current_whitelist()]

    def populate_indicators(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        dataframe["ema21"] = ta.EMA(dataframe, timeperiod=21)
        trend = self.dp.get_pair_dataframe(metadata["pair"], self.TREND_TF)
        trend["ema9"] = ta.EMA(trend, timeperiod=9)
        trend["ema21"] = ta.EMA(trend, timeperiod=21)
        trend["ema200"] = ta.EMA(trend, timeperiod=200)
        trend["rsi"] = ta.RSI(trend, timeperiod=14)
        trend["atr"] = ta.ATR(trend, timeperiod=14)
        trend = trend[["date", "close", "ema9", "ema21", "ema200", "rsi", "atr"]]
        # merge_informative_pair sirf band ho chuki candle jodta hai (future data nahi)
        merged = merge_informative_pair(dataframe, trend, self.timeframe, self.TREND_TF, ffill=True)
        return merged.rename(columns=lambda c: c.replace(f"_{self.TREND_TF}", "_t"))

    def populate_entry_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        d = dataframe
        live = (d["volume"] > 0) & (d["atr_t"] > 0)
        up = (d["ema9_t"] > d["ema21_t"]) & (d["rsi_t"] > self.RSI_UP)
        if self.EMA_SLOW_FILTER:
            up &= d["close_t"] > d["ema200_t"]
        d.loc[live & up & (d["low"] <= d["ema21"]) & (d["close"] > d["ema21"])
              & (d["close"] > d["open"]), ["enter_long", "enter_tag"]] = (1, "pullback_buy")
        if self.can_short:
            down = (d["ema9_t"] < d["ema21_t"]) & (d["rsi_t"] < self.RSI_DOWN)
            if self.EMA_SLOW_FILTER:
                down &= d["close_t"] < d["ema200_t"]
            d.loc[live & down & (d["high"] >= d["ema21"]) & (d["close"] < d["ema21"])
                  & (d["close"] < d["open"]), ["enter_short", "enter_tag"]] = (1, "pullback_sell")
        return d

    def populate_exit_trend(self, dataframe: DataFrame, metadata: dict) -> DataFrame:
        d = dataframe
        d.loc[d["ema9_t"] < d["ema21_t"], ["exit_long", "exit_tag"]] = (1, "trend_flip")
        if self.can_short:
            d.loc[d["ema9_t"] > d["ema21_t"], ["exit_short", "exit_tag"]] = (1, "trend_flip")
        return d

    # --- Risk ---
    def _atr(self, pair: str) -> float | None:
        df, _ = self.dp.get_analyzed_dataframe(pair, self.timeframe)
        if df.empty:
            return None
        atr = df["atr_t"].iat[-1]
        return float(atr) if atr > 0 else None

    def _stop_dist(self, atr: float, rate: float) -> float:
        # Stop hamesha emergency stop ke andar rahe
        return min(self.STOP_ATR * atr, rate * abs(self.stoploss) / self.LEVERAGE * 0.8)

    def custom_stake_amount(self, pair: str, current_time: datetime, current_rate: float,
                            proposed_stake: float, min_stake: float | None, max_stake: float,
                            leverage: float, entry_tag: str | None, side: str, **kwargs) -> float:
        atr = self._atr(pair)
        if atr is None:
            return 0
        stake = risk_stake(
            self.wallets.get_total_stake_amount(), self.RISK_PER_TRADE,
            self._stop_dist(atr, current_rate) / current_rate, self.COST_PCT, leverage,
            legs_risk=1.5 if self.position_adjustment_enable else 1.0)
        # proposed_stake = account / max_open_trades, taaki doosre coin ke liye paisa bache
        stake = min(stake, proposed_stake, max_stake)
        # Minimum order chhota pade to risk badhane ke bajay trade chhodo
        return 0 if min_stake and stake < min_stake else stake

    def order_filled(self, pair: str, trade: Trade, order: Order, current_time: datetime,
                     **kwargs) -> None:
        if order.ft_order_side == trade.entry_side and trade.nr_of_successful_entries == 1:
            atr = self._atr(pair) or trade.open_rate * 0.01
            trade.set_custom_data("entry", trade.open_rate)
            trade.set_custom_data("atr", atr)
            trade.set_custom_data("dist", self._stop_dist(atr, trade.open_rate))

    def _plan(self, trade: Trade) -> tuple[float, float, float] | None:
        """(entry, stop ki doori, ATR). DB me save hai; cache sirf speed ke liye."""
        key = (trade.pair, trade.id, trade.open_date_utc)
        if key not in self._plans:
            plan = tuple(trade.get_custom_data(k) for k in ("entry", "dist", "atr"))
            if not all(plan):
                return None
            self._plans[key] = plan
        return self._plans[key]

    def custom_stoploss(self, pair: str, trade: Trade, current_time: datetime,
                        current_rate: float, current_profit: float, after_fill: bool,
                        **kwargs) -> float | None:
        plan = self._plan(trade)
        if plan is None:
            return None
        entry, dist, atr = plan
        best = (trade.min_rate if trade.is_short else trade.max_rate) or entry
        best = min(best, current_rate) if trade.is_short else max(best, current_rate)
        stop = stop_price(entry, dist, best, self.TRAIL_ATR * atr, trade.is_short)
        return stoploss_from_absolute(stop, current_rate, is_short=trade.is_short,
                                      leverage=trade.leverage)

    def adjust_trade_position(self, trade: Trade, current_time: datetime, current_rate: float,
                              current_profit: float, min_stake: float | None, max_stake: float,
                              current_entry_rate: float, current_exit_rate: float,
                              current_entry_profit: float, current_exit_profit: float,
                              **kwargs) -> float | None:
        """DCA (sirf ON hone par): aadhe stop tak price ulta jaye to ek barabar ka add."""
        plan = self._plan(trade)
        if plan is None or trade.has_open_orders or trade.nr_of_successful_entries != 1:
            return None
        entry, dist, _ = plan
        against = (current_rate - entry) if trade.is_short else (entry - current_rate)
        return min(trade.stake_amount, max_stake) if dist / 2 <= against < dist else None


class SwingPullbackFutures(SwingPullbackSpot):
    can_short = True
    LEVERAGE = 2.0
    COST_PCT = 0.0014
    stoploss = -0.30        # 2x leverage par 15% price move; liquidation se kaafi pehle

    order_types = {**SwingPullbackSpot.order_types, "stoploss": "market"}

    def leverage(self, pair: str, current_time: datetime, current_rate: float,
                 proposed_leverage: float, max_leverage: float, entry_tag: str | None,
                 side: str, **kwargs) -> float:
        return min(self.LEVERAGE, max_leverage)
