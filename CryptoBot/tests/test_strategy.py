"""Risk math ke tests. Chalane ke liye: python -m pytest CryptoBot/tests"""
import json
import sys
from pathlib import Path

import pytest

UD = Path(__file__).resolve().parents[1] / "user_data"
sys.path.insert(0, str(UD / "strategies"))
from SwingPullback import (SwingPullbackFutures, SwingPullbackSpot, risk_stake,  # noqa: E402
                           stop_price)


@pytest.mark.parametrize("lev", [1.0, 2.0])
def test_stop_loss_costs_exactly_the_risk(lev):
    stake = risk_stake(1000, 0.01, 0.03, 0.002, lev)
    assert stake * lev * (0.03 + 0.002) == pytest.approx(10)


def test_dca_keeps_total_risk_within_limit():
    stake = risk_stake(1000, 0.01, 0.03, 0.002, 1, legs_risk=1.5)
    loss = stake * (0.03 + 0.002) + stake * (0.015 + 0.002)
    assert loss <= 10 + 1e-9


def test_long_stop_is_fixed_until_1r_then_trails_and_never_widens():
    assert stop_price(100, 5, 104.9, 8, False) == 95
    assert stop_price(100, 5, 105, 8, False) == 97
    assert stop_price(100, 5, 120, 8, False) == 112
    assert stop_price(100, 5, 106, 20, False) == 95


def test_short_stop_mirrors_long():
    assert stop_price(100, 5, 95.1, 8, True) == 105
    assert stop_price(100, 5, 80, 8, True) == 88
    assert stop_price(100, 5, 94, 20, True) == 105


def test_defaults_are_safe():
    for mode, cls in (("spot", SwingPullbackSpot), ("futures", SwingPullbackFutures)):
        cfg = json.loads((UD / f"config_{mode}.json").read_text())
        assert cfg["dry_run"] is True
        assert cfg["exchange"]["key"] == cfg["exchange"]["secret"] == ""
        assert cfg["strategy"] == cls.__name__
        assert cls.RISK_PER_TRADE <= 0.01
        assert cls.position_adjustment_enable is False
        # isolated margin par liquidation lagbhag -100% margin; emergency stop kaafi pehle
        assert abs(cls.stoploss) <= 0.5
    assert SwingPullbackSpot.can_short is False and SwingPullbackFutures.can_short is True
