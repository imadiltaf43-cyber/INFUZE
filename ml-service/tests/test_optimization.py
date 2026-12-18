"""
Checks for the ILP optimizer (app/optimization.py).
Run:  .venv/Scripts/python -m tests.test_optimization      (from ml-service/)
The ILP answer is compared with brute force over every combination on random problems.
"""

from __future__ import annotations

import random
import time
from itertools import combinations

from app.optimization import (GOAL_METRIC, _overlaps, _values, optimize_combination,
                              overlap_rate)

NICHES = ["Beauty", "Fashion", "Food", "Tech"]
CITIES = ["Lahore", "Karachi", "Islamabad"]


def _rng(e: float) -> dict:
    return {"low": round(e * .7), "expected": round(e), "high": round(e * 1.4)}


def make_candidates(n: int, seed: int) -> list[dict]:
    r = random.Random(seed)
    out = []
    for i in range(n):
        reach = r.uniform(5_000, 120_000)
        out.append({
            "creatorId": f"c{i}",
            "name": f"Creator {i}",
            "niche": r.choice(NICHES),
            "location": r.choice(CITIES),
            "cost": round(r.uniform(10_000, 80_000), -3),
            "matchScore": round(r.uniform(50, 95), 1),
            "riskLevel": r.choice(["LOW", "LOW", "LOW", "MEDIUM"]),
            "prediction": {
                "reach": _rng(reach),
                "engagement": _rng(reach * r.uniform(.02, .08)),
                "clicks": _rng(reach * r.uniform(.003, .02)),
                "conversions": _rng(reach * r.uniform(.0003, .002)),
            },
        })
    return out


def brute_force(cands, budget, count, goal, risk_limit, dedupe=True):
    allowed = {"LOW"} if risk_limit == "LOW" else {"LOW", "MEDIUM"}
    pool = [c for c in cands if c["riskLevel"] in allowed]
    if len(pool) < count:
        return None, None
    values, factor = _values(pool, goal)
    best, best_val = None, None
    for combo in combinations(range(len(pool)), count):
        if sum(pool[i]["cost"] for i in combo) > budget:
            continue
        val = sum(values[i] for i in combo)
        if dedupe and factor:
            val -= factor * sum(
                overlap_rate(pool[i], pool[j]) * min(pool[i]["prediction"]["reach"]["expected"],
                                                     pool[j]["prediction"]["reach"]["expected"])
                for i, j in combinations(combo, 2))
        if best_val is None or val > best_val + 1e-9:
            best, best_val = {pool[i]["creatorId"] for i in combo}, val
    return best, best_val


def test_matches_brute_force():
    checked = 0
    for seed in range(40):
        cands = make_candidates(12, seed)
        goal = ["MAX_REACH", "MAX_CONVERSIONS", "MAX_ENGAGEMENT", "BALANCED"][seed % 4]
        risk = "LOW" if seed % 3 == 0 else "MEDIUM"
        count = 2 + seed % 3
        budget = 60_000 + 15_000 * (seed % 5)
        plan = optimize_combination(cands, budget, count, goal, risk)
        best, best_val = brute_force(cands, budget, count, goal, risk)
        if best is None:
            assert plan["status"] == "INFEASIBLE", seed
            continue
        assert plan["status"] == "OPTIMAL", (seed, plan.get("message"))
        got = set(plan["selected"])
        _, got_val = brute_force([c for c in cands if c["creatorId"] in got], budget, count,
                                 goal, risk)
        # Same objective value (ties may pick a different, equally good set).
        if got != best:
            pool = [c for c in cands if c["riskLevel"] in ({"LOW"} if risk == "LOW" else {"LOW", "MEDIUM"})]
            values, factor = _values(pool, goal)
            idx = {c["creatorId"]: i for i, c in enumerate(pool)}
            ov = _overlaps(pool)

            def val(ids):
                ii = sorted(idx[i] for i in ids)
                return sum(values[i] for i in ii) - factor * sum(ov.get((a, b), 0)
                                                                 for a, b in combinations(ii, 2))
            assert abs(val(got) - val(best)) < 1e-6 * max(1, abs(val(best))), (seed, got, best)
        assert plan["totals"]["cost"] <= budget
        assert len(got) == count
        checked += 1
    assert checked > 20, checked
    print(f"  matches brute force on {checked} feasible random problems")


def test_infeasible_suggestions():
    cands = make_candidates(6, 1)
    plan = optimize_combination(cands, 15_000, 3, "MAX_REACH", "MEDIUM")
    assert plan["status"] == "INFEASIBLE"
    changes = [s["change"] for s in plan["suggestions"]]
    assert any("budget" in c for c in changes), changes
    cheapest = sum(sorted(c["cost"] for c in cands if c["riskLevel"] in ("LOW", "MEDIUM"))[:3])
    assert next(c["budget"] for c in changes if "budget" in c) == round(cheapest)
    # The suggested budget really works.
    assert optimize_combination(cands, cheapest, 3, "MAX_REACH", "MEDIUM")["status"] == "OPTIMAL"

    plan = optimize_combination(cands, 10_000_000, 6, "MAX_REACH", "LOW")
    assert plan["status"] == "INFEASIBLE"
    assert {"riskLimit": "MEDIUM"} in [s["change"] for s in plan["suggestions"]]
    print("  infeasible plans explain why and suggest a working change")


def test_excluded_reasons_and_totals():
    cands = make_candidates(10, 7)
    cands[0]["cost"] = None
    del cands[1]["prediction"]["clicks"]
    plan = optimize_combination(cands, 150_000, 3, "MAX_CONVERSIONS", "MEDIUM")
    assert plan["status"] == "OPTIMAL"
    rows = {r["creatorId"]: r for r in plan["candidates"]}
    assert rows["c0"]["reason"].startswith("No price")
    assert rows["c1"]["reason"].startswith("No performance prediction")
    for r in plan["candidates"]:
        assert r["selected"] == (r["reason"] is None)
    sel = [c for c in cands if c["creatorId"] in plan["selected"]]
    assert plan["totals"]["conversions"]["expected"] == round(
        sum(c["prediction"]["conversions"]["expected"] for c in sel))
    assert abs(sum(rows[i]["contribution"]["share"] for i in plan["selected"]) - 1) < .01
    assert 0 < plan["totals"]["uniqueReachEfficiency"] <= 1
    print("  excluded creators get a reason; totals add up")


def test_speed_50_candidates():
    cands = make_candidates(50, 3)
    started = time.perf_counter()
    plan = optimize_combination(cands, 300_000, 6, "BALANCED", "MEDIUM")
    took = time.perf_counter() - started
    assert plan["status"] == "OPTIMAL", plan.get("message")
    assert took < 15, took
    print(f"  50 candidates, 6 creators, balanced with overlap: {took:.2f} s "
          f"({plan['solver']['variables']} variables)")


if __name__ == "__main__":
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            print(name)
            fn()
    print("All optimization checks passed.")
