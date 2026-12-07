"""
Post-campaign intelligence (Module 7): Generate Performance Rating (SFR-036), Final Campaign
Evaluation (SFR-037) and Long-Term Creator Intelligence (SFR-038).

A creator is rated on what actually happened compared with what the prediction model said
*before* the campaign, plus whether they delivered everything on time. No star ratings.

Metric score (0-100) for actual `a` against the predicted range [low, expected, high]:
    a = expected → 70,  a = high (90th pct) → 100,  a = low (10th pct) → 45,
    linear on the log scale in between and beyond (clipped to 0-100). Using the model's own
    range means "good" is judged relative to how certain the prediction was.

Overall score (weights renormalised over the parts that are available → "Partial Data"):
    campaign performance 30% (objective-weighted mix of the four metrics)
    reach reliability 15% · engagement quality 15% · conversion performance 15%
    delivery reliability 15% (deliverables delivered / planned)
    deadline reliability 10% (−12 points per day late)
Classification: ≥85 Excellent · ≥70 Good · ≥50 Average · else Poor.
"""

from __future__ import annotations

import math
from datetime import date

RATING_VERSION = "rating-1.0"
METRICS = ["reach", "engagement", "clicks", "conversions"]
LABEL = {"reach": "reach", "engagement": "engagements", "clicks": "clicks",
         "conversions": "conversions"}
PRIMARY = {"CONVERSIONS": "conversions", "APP_INSTALLS": "conversions", "TRAFFIC": "clicks",
           "ENGAGEMENT": "engagement", "REACH": "reach", "AWARENESS": "reach"}
WEIGHTS = {"campaignPerformance": .30, "reachReliability": .15, "engagementQuality": .15,
           "conversionPerformance": .15, "deliveryReliability": .15, "deadlineReliability": .10}
HALF_LIFE_DAYS = 365  # older campaigns count half as much after a year
PRIOR_SCORE, PRIOR_WEIGHT = 60.0, 0.5  # pulls a single campaign slightly toward "average"


def _clip(x: float) -> float:
    return max(0.0, min(100.0, x))


def metric_score(actual: float, rng: dict) -> float:
    """0-100 score of one metric against its predicted {low, expected, high} range."""
    a, lo, e, hi = (math.log1p(max(v, 0)) for v in (actual, rng["low"], rng["expected"], rng["high"]))
    if a >= e:
        return _clip(70 + 30 * (a - e) / max(hi - e, .05))
    return _clip(70 - 25 * (e - a) / max(e - lo, .05))


def expectation(actual: float, rng: dict) -> str:
    if actual > rng["high"]:
        return "ABOVE"
    if actual < rng["low"]:
        return "BELOW"
    return "ON"


def classify(score: float) -> str:
    return "Excellent" if score >= 85 else "Good" if score >= 70 else "Average" if score >= 50 else "Poor"


def _compact(n: float) -> str:
    n = float(n)
    if n >= 1e6:
        return f"{n / 1e6:.1f}M"
    if n >= 1e4:
        return f"{n / 1e3:.0f}K"
    if n >= 1e3:
        return f"{n / 1e3:.1f}K"
    return f"{n:.0f}"


def rate_creator(objective: str, predicted: dict, actual: dict, delivery: dict | None) -> dict:
    """
    predicted: {metric: {low, expected, high}}; actual: {metric: value or None}
    delivery: {planned, delivered, daysLate} (any may be None)
    """
    scores = {m: metric_score(actual[m], predicted[m])
              for m in METRICS if actual.get(m) is not None and m in predicted}
    primary = PRIMARY.get(objective, "reach")
    if primary not in scores:  # fall back to the best available metric
        primary = next((m for m in ("conversions", "clicks", "engagement", "reach") if m in scores), None)
    if primary is None:
        raise ValueError("No final metrics to evaluate")

    others = [m for m in scores if m != primary]
    campaign_perf = (.5 * scores[primary] + sum(.5 / len(others) * scores[m] for m in others)
                     if others else scores[primary])
    parts = {
        "campaignPerformance": campaign_perf,
        "reachReliability": scores.get("reach"),
        "engagementQuality": scores.get("engagement"),
        "conversionPerformance": scores.get("conversions", scores.get("clicks")),
    }
    delivery = delivery or {}
    planned, delivered = delivery.get("planned"), delivery.get("delivered")
    parts["deliveryReliability"] = (_clip(100 * delivered / planned)
                                    if planned and delivered is not None else None)
    late = delivery.get("daysLate")
    parts["deadlineReliability"] = None if late is None else _clip(100 - 12 * late)

    available = {k: v for k, v in parts.items() if v is not None}
    total_w = sum(WEIGHTS[k] for k in available)
    overall = sum(WEIGHTS[k] * v for k, v in available.items()) / total_w
    partial = len(available) < len(parts)

    exp = expectation(actual[primary], predicted[primary])
    ratio = (actual[primary] + 1) / (predicted[primary]["expected"] + 1)
    return {
        "overallScore": round(overall, 1),
        "classification": classify(overall),
        **{k: (None if v is None else round(v, 1)) for k, v in parts.items()},
        "metricScores": {m: round(s, 1) for m, s in scores.items()},
        "primaryMetric": primary,
        "expectation": exp,
        "performanceRatio": round(ratio, 4),
        "partialData": partial,
        "verdict": _verdict(primary, exp, ratio, scores, actual, predicted, delivery, partial),
    }


def _verdict(primary, exp, ratio, scores, actual, predicted, delivery, partial) -> str:
    p = predicted[primary]
    head = {"ABOVE": "Above expectations", "ON": "On expectations", "BELOW": "Below expectations"}[exp]
    diff = round((ratio - 1) * 100)
    text = (f"{head}: {_compact(actual[primary])} {LABEL[primary]} against a predicted "
            f"{_compact(p['low'])}–{_compact(p['high'])} ({'+' if diff >= 0 else ''}{diff}% vs expected).")
    others = [m for m in scores if m != primary]
    if others:
        best = max(others, key=lambda m: scores[m])
        worst = min(others, key=lambda m: scores[m])
        if scores[best] >= 85:
            text += f" {LABEL[best].capitalize()} was a strength."
        if scores[worst] < 45 and worst != best:
            text += f" {LABEL[worst].capitalize()} fell short of the prediction."
    planned, delivered, late = delivery.get("planned"), delivery.get("delivered"), delivery.get("daysLate")
    if planned:
        if delivered is not None and delivered < planned:
            text += f" Delivered {delivered} of {planned} deliverables."
        elif late:
            text += f" All {planned} deliverables delivered, {late} day{'s' if late != 1 else ''} late."
        elif late == 0:
            text += f" All {planned} deliverables delivered on time."
    if partial:
        text += " Partial data: some final metrics were not available."
    return text


def evaluate_campaign(objective: str, results: list[dict]) -> dict:
    """
    Final Campaign Evaluation (SFR-037) from the creators' rated results.
    results[i]: {"predicted": {...}, "actual": {...}, "rating": rate_creator(...)}
    Campaign totals add up the creators' actuals and predicted ranges.
    """
    totals = {}
    for m in METRICS:
        rows = [r for r in results if r["actual"].get(m) is not None and m in r["predicted"]]
        if not rows:
            continue
        totals[m] = {
            "actual": sum(r["actual"][m] for r in rows),
            "low": sum(r["predicted"][m]["low"] for r in rows),
            "expected": sum(r["predicted"][m]["expected"] for r in rows),
            "high": sum(r["predicted"][m]["high"] for r in rows),
        }
        totals[m]["status"] = expectation(totals[m]["actual"], totals[m])
    primary = PRIMARY.get(objective, "reach")
    if primary not in totals:
        primary = next(iter(totals))
    exp = totals[primary]["status"]
    avg = sum(r["rating"]["overallScore"] for r in results) / len(results)
    best = max(results, key=lambda r: r["rating"]["overallScore"])
    t = totals[primary]
    diff = round(((t["actual"] + 1) / (t["expected"] + 1) - 1) * 100)
    summary = (f"{ {'ABOVE': 'Above', 'ON': 'On', 'BELOW': 'Below'}[exp] } expectations overall: "
               f"{_compact(t['actual'])} {LABEL[primary]} vs {_compact(t['low'])}–{_compact(t['high'])} "
               f"predicted ({'+' if diff >= 0 else ''}{diff}%). "
               f"Average creator score {avg:.0f}/100.")
    on_track = [m for m, v in totals.items() if v["status"] != "BELOW"]
    behind = [m for m, v in totals.items() if v["status"] == "BELOW"]
    if behind and on_track:
        summary += (f" {', '.join(LABEL[m] for m in on_track).capitalize()} met the prediction; "
                    f"{', '.join(LABEL[m] for m in behind)} did not.")
    return {
        "expectation": exp,
        "primaryMetric": primary,
        "averageScore": round(avg, 1),
        "totals": totals,
        "bestCreatorId": best.get("creatorId"),
        "partialData": any(r["rating"]["partialData"] for r in results),
        "summary": summary,
        "ratingVersion": RATING_VERSION,
    }


def long_term(ratings: list[dict], today: date | None = None) -> dict | None:
    """
    Long-Term Creator Intelligence (SFR-038 / blueprint step 30) from all past ratings:
    recency-weighted mean of overall scores, lightly shrunk toward an average score so one
    campaign does not define a creator. ratings[i]: {overallScore, performanceRatio, endedOn,
    expectation?, onTime?}
    """
    if not ratings:
        return None
    today = today or date.today()
    w_sum = s_sum = log_ratio = 0.0
    for r in ratings:
        age = max(0, (today - date.fromisoformat(str(r["endedOn"])[:10])).days)
        w = 0.5 ** (age / HALF_LIFE_DAYS)
        w_sum += w
        s_sum += w * float(r["overallScore"])
        log_ratio += w * math.log(max(float(r["performanceRatio"]), 1e-3))
    score = (s_sum + PRIOR_SCORE * PRIOR_WEIGHT) / (w_sum + PRIOR_WEIGHT)
    ordered = sorted(ratings, key=lambda r: str(r["endedOn"]))
    recent = [float(r["overallScore"]) for r in ordered[-3:]]
    earlier = [float(r["overallScore"]) for r in ordered[:-3]]
    return {
        "campaigns": len(ratings),
        "score": round(score, 1),
        "classification": classify(score),
        "performanceRatio": round(math.exp(log_ratio / w_sum), 3),
        "trend": round(sum(recent) / len(recent) - sum(earlier) / len(earlier), 1) if earlier else None,
    }
