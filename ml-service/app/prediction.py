"""
Performance prediction (Module 3, predictPerformance()).

One XGBoost model per target (reach, engagement, clicks, conversions), each trained with
the quantile loss at the 10th, 50th and 90th percentiles. The 50th is the expected value;
10th-90th is the range shown to the business. Targets are modelled on a log scale.
"""

from __future__ import annotations

import math

import numpy as np
from xgboost import XGBRegressor

from .catalog import DELIVERABLE_TYPES, OBJECTIVES, PLATFORMS
from .matching import effective_posts

MODEL_VERSION = "pred-1.0"
TARGETS = ["reach", "engagement", "clicks", "conversions"]
QUANTILES = np.array([.1, .5, .9])
RISK_NUM = {"LOW": 0, "MEDIUM": 1, "HIGH": 2}

FEATURES = (
    ["log_followers", "engagement_norm", "reach_norm", "log_avg_reach", "log_avg_engagements",
     "audience_quality", "engagement_reliability", "reach_reliability", "growth_stability",
     "risk", "niche_fit", "age_share", "geo_share", "all_pakistan", "n_cities",
     "log_budget_per_creator", "log_budget_ratio", "effective_posts", "age_span"]
    + [f"n_{t.lower()}" for t in DELIVERABLE_TYPES]
    + [f"objective_{o.lower()}" for o in OBJECTIVES]
    + [f"platform_{p}" for p in PLATFORMS]
)


def feature_row(campaign: dict, platform: dict, intel: dict, comp_facts: dict) -> dict:
    """One model input row for (campaign, creator on the campaign's platform)."""
    deliverables = campaign.get("deliverables") or {}
    cities = campaign.get("cities") or []
    ratio = comp_facts.get("budgetRatio")
    row = {
        "log_followers": platform["log_followers"],
        "engagement_norm": platform["engagement_norm"],
        "reach_norm": platform["reach_norm"],
        "log_avg_reach": math.log1p(platform["avg_reach"]),
        "log_avg_engagements": math.log1p(platform["avg_engagements"]),
        "audience_quality": float(intel.get("audienceQuality", 50)),
        "engagement_reliability": float(intel.get("engagementReliability", 50)),
        "reach_reliability": float(intel.get("reachReliability", 50)),
        "growth_stability": float(intel.get("growthStability", 50)),
        "risk": RISK_NUM.get(intel.get("riskLevel", "MEDIUM"), 1),
        "niche_fit": comp_facts["nicheFit"],
        # Typical values when the creator's audience breakdown is unknown.
        "age_share": comp_facts["audienceAgeShare"] if comp_facts["audienceAgeShare"] is not None else .45,
        "geo_share": comp_facts["audienceGeoShare"] if comp_facts["audienceGeoShare"] is not None else .3,
        "all_pakistan": 0 if cities else 1,
        "n_cities": len(cities),
        "log_budget_per_creator": math.log1p(comp_facts["budgetPerCreator"]),
        "log_budget_ratio": math.log(max(ratio, 1e-3)) if ratio else 0.0,
        "effective_posts": effective_posts(deliverables),
        "age_span": campaign["ageMax"] - campaign["ageMin"],
    }
    for t in DELIVERABLE_TYPES:
        row[f"n_{t.lower()}"] = int(deliverables.get(t, 0))
    for o in OBJECTIVES:
        row[f"objective_{o.lower()}"] = int(campaign.get("objective") == o)
    for p in PLATFORMS:
        row[f"platform_{p}"] = int(campaign.get("platform") == p)
    return row


def to_matrix(rows: list[dict]) -> np.ndarray:
    return np.array([[r[f] for f in FEATURES] for r in rows], dtype=float)


class PredictionModel:
    def __init__(self):
        self.models: dict[str, XGBRegressor] = {}
        self.ref_width: float = 1.0  # median log-width of the 10-90 range on training data
        # Conformal calibration: how much to widen each side of the range (log scale) so that
        # ~80% of real outcomes fall inside it. Set by calibrate().
        self.widen: dict[str, float] = {t: 0.0 for t in TARGETS}
        self.version = MODEL_VERSION

    @staticmethod
    def _new_model(random_state: int) -> XGBRegressor:
        return XGBRegressor(
            objective="reg:quantileerror",
            quantile_alpha=QUANTILES,
            n_estimators=500,
            learning_rate=.04,
            max_depth=5,
            min_child_weight=3,
            subsample=.85,
            colsample_bytree=.85,
            random_state=random_state,
        )

    def fit(self, X: np.ndarray, Y: dict[str, np.ndarray], random_state: int = 42) -> None:
        widths = []
        for t in TARGETS:
            m = self._new_model(random_state)
            m.fit(X, np.log1p(Y[t]))
            self.models[t] = m
            q = np.sort(m.predict(X), axis=1)
            widths.append(q[:, 2] - q[:, 0])
        self.ref_width = float(np.median(np.mean(widths, axis=0)))

    def log_quantiles(self, X: np.ndarray) -> dict[str, np.ndarray]:
        """target -> array (n, 3) of calibrated [low, expected, high] on the log1p scale."""
        out = {}
        for t in TARGETS:
            q = np.sort(self.models[t].predict(X), axis=1)  # enforce low <= mid <= high
            q[:, 0] -= self.widen[t]
            q[:, 2] += self.widen[t]
            out[t] = q
        return out

    def predict_quantiles(self, X: np.ndarray) -> dict[str, np.ndarray]:
        """target -> array (n, 3) of [low, expected, high] in original units."""
        return {t: np.maximum(np.expm1(q), 0) for t, q in self.log_quantiles(X).items()}

    def calibrate(self, oof_log_q: dict[str, np.ndarray], Y: dict[str, np.ndarray],
                  coverage: float = .8) -> None:
        """
        Conformalized quantile regression: from out-of-fold predictions, find the margin that
        makes the 10-90% range contain `coverage` of actual outcomes, and apply it at predict time.
        """
        widths = []
        for t in TARGETS:
            y = np.log1p(Y[t])
            q = oof_log_q[t]
            scores = np.maximum(q[:, 0] - y, y - q[:, 2])  # > 0 when y falls outside the range
            n = len(y)
            level = min(1.0, coverage * (n + 1) / n)
            self.widen[t] = float(np.quantile(scores, level))
            widths.append((q[:, 2] + self.widen[t]) - (q[:, 0] - self.widen[t]))
        self.ref_width = float(np.median(np.mean(widths, axis=0)))

    def predict(self, rows: list[dict], context: list[dict]) -> list[dict]:
        """
        `context[i]`: {"weeksOfData", "hasHistory", "riskLevel"} for confidence adjustments.
        """
        X = to_matrix(rows)
        q = self.predict_quantiles(X)
        results = []
        for i in range(len(rows)):
            width = float(np.mean([math.log1p(q[t][i, 2]) - math.log1p(q[t][i, 0])
                                   for t in TARGETS]))
            conf = 92 - 30 * (width / self.ref_width - 1)
            ctx = context[i]
            if ctx.get("weeksOfData", 26) < 8:
                conf -= 15
            if not ctx.get("hasHistory"):
                conf -= 5
            conf -= {"LOW": 0, "MEDIUM": 10, "HIGH": 25}.get(ctx.get("riskLevel", "LOW"), 0)
            pred = {
                t: {
                    "low": int(round(q[t][i, 0])),
                    "expected": int(round(q[t][i, 1])),
                    "high": int(round(q[t][i, 2])),
                }
                for t in TARGETS
            }
            reach = max(pred["reach"]["expected"], 1)
            pred["engagementRate"] = round(pred["engagement"]["expected"] / reach, 4)
            pred["confidence"] = int(np.clip(round(conf), 20, 95))
            results.append(pred)
        return results
