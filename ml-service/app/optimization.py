"""
Multi-creator campaign optimization (Module 4, UC-08, SFR-017/018).
MLService.optimizeCombination(constraints): picks the best group of creators with
Integer Linear Programming (PuLP + the CBC solver).

Decision variables
    x_i ∈ {0, 1}      creator i is in the plan
    y_ij ∈ [0, 1]     both i and j are in the plan (only when audience overlap is modelled)

Objective (maximise)
    Σ v_i·x_i  −  Σ o_ij·y_ij
    v_i  = the creator's predicted contribution to the goal (XGBoost expected value), or a
           weighted, normalised mix of reach / conversions / engagement / match for BALANCED
    o_ij = estimated audience overlap between i and j (reach counted twice), so the solver
           prefers creators whose audiences do not overlap ("audience de-duplication")

Constraints
    Σ cost_i·x_i ≤ budget                       budget limit
    Σ x_i = creatorCount                        required number of creators
    x_i = 0 for creators above the risk limit    risk limit (removed from the pool)
    y_ij ≥ x_i + x_j − 1                        links y to x (maximisation keeps y as small as allowed)
"""

from __future__ import annotations

import time
from itertools import combinations

import pulp

GOALS = ("MAX_REACH", "MAX_CONVERSIONS", "MAX_ENGAGEMENT", "BALANCED")
GOAL_METRIC = {"MAX_REACH": "reach", "MAX_CONVERSIONS": "conversions",
               "MAX_ENGAGEMENT": "engagement", "BALANCED": None}
METRIC_LABEL = {"reach": "reach", "conversions": "conversions", "engagement": "engagements",
                "clicks": "clicks"}
BALANCED_WEIGHTS = {"reach": .3, "conversions": .3, "engagement": .2, "match": .2}
RISK_ALLOWED = {"LOW": {"LOW"}, "MEDIUM": {"LOW", "MEDIUM"}}
METRICS = ("reach", "engagement", "clicks", "conversions")

# Audience overlap between two creators, as a share of the smaller audience reached. Simple,
# explainable estimates: creators on the same platform always share some followers; more when
# they post in the same niche or are based in the same city.
OVERLAP_BASE, OVERLAP_SAME_NICHE, OVERLAP_SAME_CITY, OVERLAP_MAX = .05, .10, .08, .25
SOLVER_TIME_LIMIT = 10  # seconds (SRDS 4.1.3: result for 50 candidates within 15 s)


def overlap_rate(a: dict, b: dict) -> float:
    rate = OVERLAP_BASE
    if a.get("niche") and a.get("niche") == b.get("niche"):
        rate += OVERLAP_SAME_NICHE
    if a.get("location") and a.get("location") == b.get("location"):
        rate += OVERLAP_SAME_CITY
    return min(rate, OVERLAP_MAX)


def _expected(c: dict, metric: str) -> float:
    return float(c["prediction"][metric]["expected"])


def _overlaps(pool: list[dict]) -> dict[tuple[int, int], float]:
    """Expected reach counted twice for each pair (i, j)."""
    out = {}
    for i, j in combinations(range(len(pool)), 2):
        o = overlap_rate(pool[i], pool[j]) * min(_expected(pool[i], "reach"),
                                                 _expected(pool[j], "reach"))
        if o > 0:
            out[(i, j)] = o
    return out


def _values(pool: list[dict], goal: str) -> tuple[list[float], float]:
    """Objective coefficient per creator, and the factor that turns reach overlap into
    objective units (0 when the goal does not reward reach)."""
    metric = GOAL_METRIC[goal]
    if metric:
        return [_expected(c, metric) for c in pool], (1.0 if metric == "reach" else 0.0)
    top = {m: max(max(_expected(c, m) for c in pool), 1e-9)
           for m in ("reach", "conversions", "engagement")}
    w = BALANCED_WEIGHTS
    values = [100 * (w["reach"] * _expected(c, "reach") / top["reach"]
                     + w["conversions"] * _expected(c, "conversions") / top["conversions"]
                     + w["engagement"] * _expected(c, "engagement") / top["engagement"]
                     + w["match"] * float(c.get("matchScore") or 0) / 100)
              for c in pool]
    return values, 100 * w["reach"] / top["reach"]


def _solve(pool, values, overlap_factor, overlaps, budget, count):
    prob = pulp.LpProblem("infuze_creator_combination", pulp.LpMaximize)
    x = [pulp.LpVariable(f"x_{i}", cat="Binary") for i in range(len(pool))]
    pair_terms, y = [], {}
    if overlap_factor > 0:
        for (i, j), o in overlaps.items():
            y[i, j] = pulp.LpVariable(f"y_{i}_{j}", lowBound=0, upBound=1)
            prob += y[i, j] >= x[i] + x[j] - 1
            pair_terms.append(overlap_factor * o * y[i, j])
    # Tiny tie-breaker: between equally good plans prefer higher match scores.
    eps = 1e-6 * max(max(values), 1.0)
    prob += (pulp.lpSum(v * x[i] for i, v in enumerate(values))
             - pulp.lpSum(pair_terms)
             + pulp.lpSum(eps * float(c.get("matchScore") or 0) * x[i] for i, c in enumerate(pool)))
    prob += pulp.lpSum(float(c["cost"]) * x[i] for i, c in enumerate(pool)) <= budget, "budget"
    prob += pulp.lpSum(x) == count, "creator_count"

    started = time.perf_counter()
    status = prob.solve(pulp.PULP_CBC_CMD(msg=False, timeLimit=SOLVER_TIME_LIMIT))
    solver = {
        "name": "PuLP / CBC (Integer Linear Programming)",
        "status": pulp.LpStatus[status],
        "solveMs": round((time.perf_counter() - started) * 1000),
        "variables": len(prob.variables()),
        "constraints": len(prob.constraints),
        "objective": round(pulp.value(prob.objective) or 0, 3) if status == 1 else None,
    }
    chosen = [i for i, v in enumerate(x) if (v.value() or 0) > .5] if status == 1 else []
    return chosen, solver


def _range_sum(rows: list[dict], metric: str) -> dict:
    return {k: round(sum(float(r["prediction"][metric][k]) for r in rows))
            for k in ("low", "expected", "high")}


def _totals(selected: list[dict]) -> dict:
    totals = {m: _range_sum(selected, m) for m in METRICS}
    raw = totals["reach"]["expected"]
    dup = sum(overlap_rate(a, b) * min(_expected(a, "reach"), _expected(b, "reach"))
              for a, b in combinations(selected, 2))
    efficiency = (raw - dup) / raw if raw > 0 else 1.0
    return {
        "cost": round(sum(float(c["cost"]) for c in selected)),
        **totals,
        "uniqueReach": {k: round(v * efficiency) for k, v in totals["reach"].items()},
        "uniqueReachEfficiency": round(efficiency, 3),
        "engagementRate": round(totals["engagement"]["expected"] / raw, 4) if raw > 0 else None,
    }


def _infeasible(pool, all_ok_but_risk, budget, count, risk_limit) -> tuple[str, list[dict]]:
    """Why no plan exists, plus changes that would make one possible (UC-08 exception)."""
    suggestions = []
    if len(pool) < count:
        message = (f"Only {len(pool)} candidate creator{'s' if len(pool) != 1 else ''} meet the "
                   f"constraints, but the plan needs {count}.")
        if pool:
            suggestions.append({"label": f"Reduce to {len(pool)} creator{'s' if len(pool) != 1 else ''}",
                                "change": {"creatorCount": len(pool)}})
    else:
        costs = sorted(float(c["cost"]) for c in pool)
        cheapest = sum(costs[:count])
        message = (f"The {count} most affordable creators cost Rs. {cheapest:,.0f} together, "
                   f"above the Rs. {budget:,.0f} budget.")
        suggestions.append({"label": f"Increase budget to Rs. {cheapest:,.0f}",
                            "change": {"budget": round(cheapest)}})
        k, total = 0, 0.0
        for cost in costs:
            if total + cost > budget:
                break
            total, k = total + cost, k + 1
        if 0 < k < count:
            suggestions.append({"label": f"Reduce to {k} creator{'s' if k != 1 else ''}",
                                "change": {"creatorCount": k}})
    if risk_limit == "LOW" and len(all_ok_but_risk) > len(pool):
        suggestions.append({"label": "Allow medium-risk creators", "change": {"riskLimit": "MEDIUM"}})
    return message, suggestions


def optimize_combination(candidates: list[dict], budget: float, count: int, goal: str,
                         risk_limit: str = "MEDIUM", dedupe: bool = True) -> dict:
    """
    candidates[i]: {creatorId, name, niche, location, cost, matchScore, riskLevel,
                    prediction: {reach|engagement|clicks|conversions: {low, expected, high}}}
    Returns the plan (status OPTIMAL) or the reason and suggestions (status INFEASIBLE).
    """
    if goal not in GOALS:
        raise ValueError(f"Unknown goal {goal}")
    allowed = RISK_ALLOWED.get(risk_limit, RISK_ALLOWED["MEDIUM"])
    pool, ok_but_risk, excluded = [], [], {}
    for c in candidates:
        pred = c.get("prediction") or {}
        if not c.get("cost"):
            excluded[c["creatorId"]] = "No price per post, so the cost is unknown"
        elif any(m not in pred for m in METRICS):
            excluded[c["creatorId"]] = "No performance prediction yet"
        elif (c.get("riskLevel") or "MEDIUM") not in allowed:
            ok_but_risk.append(c)
            excluded[c["creatorId"]] = f"Risk level {c.get('riskLevel') or 'unknown'} is above the limit"
        else:
            pool.append(c)
            ok_but_risk.append(c)

    def candidate_rows(selected_ids=(), reasons=None, contributions=None):
        rows = []
        for c in candidates:
            cid = c["creatorId"]
            rows.append({
                "creatorId": cid,
                "name": c.get("name"),
                "niche": c.get("niche"),
                "location": c.get("location"),
                "segment": c.get("segment"),
                "matchScore": c.get("matchScore"),
                "riskLevel": c.get("riskLevel"),
                "cost": round(float(c["cost"])) if c.get("cost") else None,
                "prediction": c.get("prediction"),
                "selected": cid in selected_ids,
                "contribution": (contributions or {}).get(cid),
                "reason": excluded.get(cid) or (reasons or {}).get(cid),
            })
        rows.sort(key=lambda r: (not r["selected"], -(r["matchScore"] or 0)))
        return rows

    base = {"goal": goal, "budget": budget, "creatorCount": count, "riskLimit": risk_limit,
            "candidateCount": len(candidates), "eligibleCount": len(pool)}

    if len(pool) >= count:
        values, overlap_factor = _values(pool, goal)
        overlaps = _overlaps(pool) if dedupe else {}
        chosen, solver = _solve(pool, values, overlap_factor, overlaps, budget, count)
    else:
        chosen, solver = [], {"name": "PuLP / CBC (Integer Linear Programming)",
                              "status": "Infeasible", "solveMs": 0}

    if not chosen:
        message, suggestions = _infeasible(pool, ok_but_risk, budget, count, risk_limit)
        return base | {"status": "INFEASIBLE", "message": message, "suggestions": suggestions,
                       "solver": solver, "candidates": candidate_rows()}

    selected = [pool[i] for i in chosen]
    totals = _totals(selected)
    metric = GOAL_METRIC[goal] or "reach"
    sel_values = {pool[i]["creatorId"]: values[i] for i in chosen}
    value_sum = sum(sel_values.values()) or 1.0
    contributions = {c["creatorId"]: {
        "metric": metric if GOAL_METRIC[goal] else "value",
        "expected": round(_expected(c, metric)),
        "share": round(sel_values[c["creatorId"]] / value_sum, 3),
        "costShare": round(float(c["cost"]) / max(totals["cost"], 1), 3),
    } for c in selected}

    # Why each eligible creator was left out (SFR-018 "inform the business").
    sel_ids = {c["creatorId"] for c in selected}
    priciest = max(float(c["cost"]) for c in selected)
    label = METRIC_LABEL.get(GOAL_METRIC[goal] or "", "overall value")
    reasons = {}
    for c in pool:
        if c["creatorId"] in sel_ids:
            continue
        best_swap_total = totals["cost"] - priciest + float(c["cost"])
        if best_swap_total > budget:
            reasons[c["creatorId"]] = (f"Over budget: the plan would cost Rs. {best_swap_total:,.0f} "
                                       f"with them")
        else:
            reasons[c["creatorId"]] = f"Lower expected {label} than the creators chosen"

    constraints = [
        {"label": f"Budget: Rs. {totals['cost']:,.0f} of Rs. {budget:,.0f}",
         "met": totals["cost"] <= budget},
        {"label": f"{count} creator{'s' if count != 1 else ''} selected", "met": True},
        {"label": "Risk: low only" if risk_limit == "LOW" else "Risk: low or medium",
         "met": True},
    ]
    if dedupe and overlap_factor > 0:
        constraints.append({"label": "Audience overlap minimised", "met": True})

    return base | {
        "status": "OPTIMAL" if solver["status"] == "Optimal" else "FEASIBLE",
        "selected": [c["creatorId"] for c in selected],
        "totals": totals,
        "constraints": constraints,
        "solver": solver,
        "candidates": candidate_rows(sel_ids, reasons, contributions),
    }
