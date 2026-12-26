#!/usr/bin/env python3
"""Fits the numbers of the power rating (PowerRating) and of the auto combat odds (AutoCombat) to simulated battles.

    pip install numpy scipy
    python3 tools/fit_power.py /tmp/power-*.jsonl /tmp/runs-*.jsonl

Reads the lines of tools/measure_power.gd and of tools/simulate_run.gd --probe, and prints the best numbers: power_factor for
every unit (data/units/), and power_combine_exponent, hero_bonus_* and auto_win_exponent (data/rules/default_rules.tres).
It finds them by maximum likelihood on three quarters of the battles and checks them on the rest. Copy them into data/ by
hand, rounded; measure_power.gd --report then checks what the game itself shows. The factors are scaled so that the creatures
of the measured enemies are worth on average what they are worth now, so XP does not move; --keep-scale=1 prints them raw.
"""
import json
import re
import sys
from pathlib import Path

import numpy as np
from scipy.optimize import minimize

UNITS_DIR = Path(__file__).resolve().parent.parent / "data" / "units"
WEIGHTS = ["hero_bonus_sp_kn_weight", "hero_bonus_skill_weight", "hero_bonus_tier_weight", "auto_win_exponent",
           "power_combine_exponent"]
START = [0.02, 0.12, 0.5, 8.0, 1.15]
BOUNDS = [(0.0, 0.3), (0.0, 0.5), (0.0, 2.0), (1.0, 20.0), (1.0, 2.0)]
FACTOR_PULL = 2e-4  # Keeps the factor of a unit that hardly fought near 1.


def load(paths):
    fights = []
    for path in paths:
        for line in Path(path).read_text().splitlines():
            entry = json.loads(line)
            fights += entry.get("probes", [entry])
    return fights


class Battles:
    def __init__(self, fights, ids):
        place = {unit_id: i for i, unit_id in enumerate(ids)}
        self.size = len(fights)
        self.won = np.array([fight["won"] for fight in fights], float)
        self.bonus = np.array([[f["sp"] + f["kn"], f["skills"], max(f["tier"] - 1.0, 0.0)] for f in fights])
        self.commander = np.zeros(self.size)
        self.sides = []
        for side in ("own_units", "enemy_units"):
            rows, units, stats = [], [], []
            for row, fight in enumerate(fights):
                for unit in fight[side]:
                    if unit["kind"] == "commander":
                        self.commander[row] = unit["stats"]
                    else:
                        rows.append(row)
                        units.append(place[unit["id"]])
                        stats.append(unit["stats"])
            self.sides.append((np.array(rows), np.array(units), np.array(stats)))

    def odds_log(self, numbers, ids):
        """ln(chance / (1 - chance)) of every battle, by the formula of the game."""
        factors = np.exp(numbers[: len(ids)])
        sp_kn, skill, tier, win_exponent, combine = numbers[len(ids):]
        own, enemy = (np.bincount(rows, (stats * factors[units]) ** combine, minlength=self.size) ** (1.0 / combine)
                      for rows, units, stats in self.sides)
        own = own * (1.0 + self.bonus @ [sp_kn, skill, tier]) + self.commander * factors[ids.index("commander")]
        return win_exponent * np.log(own / enemy)

    def error(self, numbers, ids):
        odds = self.odds_log(numbers, ids)
        return np.mean(np.logaddexp(0.0, odds) - self.won * odds)


def fit(battles, ids):
    def loss(numbers):
        return battles.error(numbers, ids) + FACTOR_PULL * np.sum(numbers[: len(ids)] ** 2)

    result = minimize(loss, np.r_[np.zeros(len(ids)), START], method="L-BFGS-B",
                      bounds=[(-2.0, 2.0)] * len(ids) + BOUNDS, options={"maxiter": 400, "maxfun": 100000})
    return result.x


def factor_now(unit_id):
    found = re.search(r"^power_factor = ([\d.]+)$", (UNITS_DIR / f"{unit_id}.tres").read_text(), re.M)
    return float(found[1]) if found else 1.0


def main():
    paths = [arg for arg in sys.argv[1:] if not arg.startswith("--")]
    fights = load(paths)
    ids = sorted({unit["id"] for fight in fights for side in ("own_units", "enemy_units") for unit in fight[side]})
    is_check = np.random.RandomState(1).rand(len(fights)) < 0.25
    numbers = fit(Battles([f for f, check in zip(fights, is_check) if not check], ids), ids)
    check = Battles([f for f, check in zip(fights, is_check) if check], ids)
    chance = 1.0 / (1.0 + np.exp(-check.odds_log(numbers, ids)))
    print(f"{len(fights)} battles. On the {check.size} kept for checking (error {check.error(numbers, ids):.4f}):")
    for low in np.arange(0.0, 1.0, 0.1):
        band = (chance >= low) & (chance < low + 0.1)
        if band.any():
            print(f"  odds {chance[band].mean():4.0%}  really won {check.won[band].mean():4.0%}  ({band.sum()} battles)")

    everything = Battles(fights, ids)
    numbers = fit(everything, ids)
    factors = np.exp(numbers[: len(ids)])
    if "--keep-scale=1" not in sys.argv:
        _, units, stats = everything.sides[1]
        now = np.array([factor_now(unit_id) for unit_id in ids])
        factors *= np.sum(stats * now[units]) / np.sum(stats * factors[units])
    print("\npower_factor:")
    for unit_id, factor in zip(ids, factors):
        print(f"  {unit_id:14} {factor:.2f}  (now {factor_now(unit_id):g})")
    print()
    for name, number in zip(WEIGHTS, numbers[len(ids):]):
        print(f"  {name} = {number:.3f}")


if __name__ == "__main__":
    main()
