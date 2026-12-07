"""
Creator intelligence (Module 2): anomaly/risk detection, segmentation and scores.

  * Isolation Forest  -> unsupervised anomaly score on behaviour features
  * Rule signals      -> human-readable reasons (follower spike, likes without comments, ...)
  * K-Means           -> creator segment (named from the cluster centroids)
  * Component scores  -> audience quality, engagement reliability, reach reliability,
                         growth stability (0-100) and an overall score

`IntelligenceModel.fit()` is called by app/train.py; `analyze()` by the API.
"""

from __future__ import annotations

import math

import numpy as np
from sklearn.cluster import KMeans
from sklearn.ensemble import IsolationForest
from sklearn.metrics import silhouette_score
from sklearn.preprocessing import StandardScaler

MODEL_VERSION = "intel-1.0"

ANOMALY_FEATURES = [
    "log_engagement_vs_expected", "log_comment_like_norm", "log_reach_norm",
    "log_spike", "growth_volatility", "pk_audience_share", "consistency",
]
# Size, momentum and engagement quality: the three things brands segment creators by.
SEGMENT_FEATURES = ["log_followers", "growth_6m_clipped", "log_engagement_vs_expected"]

# Features that need a time series. With fewer than MIN_HISTORY_WEEKS snapshots (e.g. a
# creator who just uploaded their analytics once) they are meaningless — one point has
# "perfect" consistency and zero volatility — so the population median is used instead.
TIME_SERIES_FEATURES = ["consistency", "reach_consistency", "growth_volatility", "growth_6m",
                        "max_weekly_growth"]
MIN_HISTORY_WEEKS = 4

# Rule thresholds for explainable risk signals.
SPIKE_THRESHOLD = .15       # +15% followers in a single week
LOW_COMMENTS = .35          # < 35% of the platform's typical comments-per-like
LOW_REACH = .45             # < 45% of the platform's typical reach-per-follower
FOREIGN_AUDIENCE = .60      # < 60% of the audience in Pakistan
ENGAGEMENT_TOO_HIGH = 2.8   # engagement > 2.8x what is normal for the account size


def _derived(f: dict, er_coef: tuple[float, float]) -> dict:
    """Adds model inputs derived from the raw engineered features."""
    a, b = er_coef
    expected = math.exp(a + b * f["log_followers"])  # expected engagement_norm for this size
    vs_expected = f["engagement_norm"] / expected
    spike = f["max_weekly_growth"] / (f["growth_volatility"] + .005)
    return f | {
        "engagement_vs_expected": vs_expected,
        "log_engagement_vs_expected": math.log(max(vs_expected, 1e-3)),
        "log_comment_like_norm": math.log(max(f["comment_like_norm"], 1e-3)),
        "log_reach_norm": math.log(max(f["reach_norm"], 1e-3)),
        "log_spike": math.log1p(max(spike, 0.0)),
        "growth_6m_clipped": float(np.clip(f["growth_6m"], -.3, 1.5)),
        "log_posting_frequency": math.log1p(f["posting_frequency"]),
    }


def _pct(sorted_values: np.ndarray, x: float) -> float:
    """Percentile (0-100) of x within a sorted reference sample."""
    return float(100 * np.searchsorted(sorted_values, x, side="right") / len(sorted_values))


def _clip100(x: float) -> float:
    return float(np.clip(x, 0, 100))


class IntelligenceModel:
    def __init__(self):
        self.er_coef: tuple[float, float] = (0.0, 0.0)
        self.if_scaler = StandardScaler()
        self.iforest: IsolationForest | None = None
        self.anomaly_ref: np.ndarray | None = None  # sorted anomaly scores of training set
        self.km_scaler = StandardScaler()
        self.kmeans: KMeans | None = None
        self.segment_names: dict[int, str] = {}
        self.ref: dict[str, np.ndarray] = {}  # sorted reference samples for percentiles
        self.silhouette_by_k: dict[int, float] = {}
        self.ts_medians: dict[str, float] = {}  # typical time-series values (see above)
        self.version = MODEL_VERSION

    # ---------------------------------------------------------------- training
    def fit(self, feature_rows: list[dict], k_range=range(2, 9), random_state=42) -> None:
        # Engagement naturally falls as accounts grow: fit log(er_norm) ~ a + b*log10(followers)
        x = np.array([r["log_followers"] for r in feature_rows])
        y = np.log(np.maximum([r["engagement_norm"] for r in feature_rows], 1e-4))
        b, a = np.polyfit(x, y, 1)
        self.er_coef = (float(a), float(b))
        self.ts_medians = {k: float(np.median([r[k] for r in feature_rows]))
                           for k in TIME_SERIES_FEATURES}
        rows = [_derived(r, self.er_coef) for r in feature_rows]

        X_if = self.if_scaler.fit_transform([[r[k] for k in ANOMALY_FEATURES] for r in rows])
        self.iforest = IsolationForest(n_estimators=300, contamination="auto",
                                       random_state=random_state).fit(X_if)
        self.anomaly_ref = np.sort(-self.iforest.score_samples(X_if))

        # Segments describe genuine creators, so fit K-Means without the high-risk ones
        # (otherwise the fakes take a cluster of their own). Everyone is assigned afterwards.
        genuine = [r for r in rows
                   if self.risk_level(self.anomaly(r)[1], len(self.signals(r))) != "HIGH"]
        X_km = self.km_scaler.fit_transform([[r[k] for k in SEGMENT_FEATURES] for r in genuine])
        self.silhouette_by_k = {}
        models = {}
        for k in k_range:
            km = KMeans(n_clusters=k, n_init=20, random_state=random_state).fit(X_km)
            models[k] = km
            self.silhouette_by_k[k] = float(silhouette_score(X_km, km.labels_))
        # Prefer 3-6 segments: few enough to explain, enough to be useful.
        best_k = max((k for k in self.silhouette_by_k if 3 <= k <= 6),
                     key=lambda k: self.silhouette_by_k[k])
        self.kmeans = models[best_k]
        self.segment_names = self._name_segments(genuine, self.kmeans.labels_)
        self.segment_fit_size = len(genuine)

        for key in ("engagement_vs_expected", "reach_norm", "comment_like_norm",
                    "growth_volatility", "consistency", "reach_consistency"):
            self.ref[key] = np.sort([r[key] for r in rows])

    @staticmethod
    def _name_segments(rows: list[dict], labels: np.ndarray) -> dict[int, str]:
        """Names clusters from their median behaviour, most distinctive first."""
        stats = {}
        for c in sorted(set(labels.tolist())):
            members = [r for r, l in zip(rows, labels) if l == c]
            stats[c] = {
                "followers": float(np.median([m["followers_total"] for m in members])),
                "growth": float(np.median([m["growth_6m"] for m in members])),
                "engagement": float(np.median([m["engagement_vs_expected"] for m in members])),
            }
        names: dict[int, str] = {}
        free = set(stats)

        def take(name, key, reverse=True):
            if not free:
                return
            c = sorted(free, key=lambda i: stats[i][key], reverse=reverse)[0]
            names[c] = name
            free.discard(c)

        # SRDS SFR-010 segment names.
        take("High Reach", "followers")
        take("Rising Creator", "growth")
        take("High Engagement", "engagement")
        take("Best Value", "followers", reverse=False)  # smallest accounts → lowest fees
        for c in free:
            names[c] = "Steady Performer"
        return names

    # ---------------------------------------------------------------- inference
    def anomaly(self, d: dict) -> tuple[float, float]:
        """(raw anomaly score, percentile 0-100 within the training population)."""
        x = self.if_scaler.transform([[d[k] for k in ANOMALY_FEATURES]])
        raw = float(-self.iforest.score_samples(x)[0])
        return raw, _pct(self.anomaly_ref, raw)

    @staticmethod
    def signals(d: dict) -> list[str]:
        out = []
        if d["max_weekly_growth"] > SPIKE_THRESHOLD:
            out.append(f"Sudden follower spike: +{d['max_weekly_growth'] * 100:.0f}% in one week")
        if d["comment_like_norm"] < LOW_COMMENTS:
            out.append("Very few comments compared with likes")
        if d["reach_norm"] < LOW_REACH:
            out.append("Posts reach few people for the follower count")
        if d["pk_audience_share"] < FOREIGN_AUDIENCE:
            out.append(f"Only {d['pk_audience_share'] * 100:.0f}% of the audience is in Pakistan")
        if d["engagement_vs_expected"] > ENGAGEMENT_TOO_HIGH:
            out.append("Engagement is unusually high for the account size")
        return out

    @staticmethod
    def risk_level(anomaly_pct: float, n_signals: int) -> str:
        if anomaly_pct >= 97 or n_signals >= 2 or (anomaly_pct >= 90 and n_signals >= 1):
            return "HIGH"
        if anomaly_pct >= 85 or n_signals == 1:
            return "MEDIUM"
        return "LOW"

    def detect_anomalies(self, d: dict) -> tuple[float, float, list[str], str]:
        """detectAnomalies(features): Isolation Forest score + rule signals → internal risk level."""
        raw, anomaly_pct = self.anomaly(d)
        sig = self.signals(d)
        return raw, anomaly_pct, sig, self.risk_level(anomaly_pct, len(sig))

    def assign_segment(self, d: dict) -> str:
        """assignSegment(features): K-Means cluster → segment name."""
        segment_id = int(self.kmeans.predict(
            self.km_scaler.transform([[d[k] for k in SEGMENT_FEATURES]]))[0])
        return self.segment_names[segment_id]

    def analyze(self, features: dict) -> dict:
        limited = features.get("weeks_of_data", 26) < MIN_HISTORY_WEEKS
        if limited and self.ts_medians:
            features = features | self.ts_medians
        d = _derived(features, self.er_coef)
        raw, anomaly_pct, sig, risk = self.detect_anomalies(d)
        segment = self.assign_segment(d)

        # Engagement reliability: how strong (vs. peers of similar size) and how steady.
        # Suspiciously high engagement is capped so it cannot buy a top score.
        evs = min(d["engagement_vs_expected"], ENGAGEMENT_TOO_HIGH)
        eng_strength = _pct(self.ref["engagement_vs_expected"], evs)
        if d["engagement_vs_expected"] > ENGAGEMENT_TOO_HIGH:
            eng_strength *= .6
        engagement = .6 * eng_strength + .4 * 100 * d["consistency"]

        reach = (.6 * _pct(self.ref["reach_norm"], d["reach_norm"])
                 + .4 * 100 * d["reach_consistency"])

        pk_score = 100 * np.clip((d["pk_audience_share"] - .5) / .45, 0, 1)
        audience = (.4 * _pct(self.ref["comment_like_norm"], min(d["comment_like_norm"], 2.0))
                    + .3 * pk_score + .3 * (100 - anomaly_pct))

        growth_level = 100 * np.clip((d["growth_6m"] + .10) / .70, 0, 1)  # -10% .. +60%
        steadiness = 100 - _pct(self.ref["growth_volatility"], d["growth_volatility"])
        growth = .5 * growth_level + .5 * steadiness
        if d["max_weekly_growth"] > SPIKE_THRESHOLD:
            growth *= .6

        overall = .30 * engagement + .25 * reach + .25 * audience + .20 * growth
        overall -= {"LOW": 0, "MEDIUM": 8, "HIGH": 25}[risk]

        return {
            "scores": {
                "audienceQuality": round(_clip100(audience), 1),
                "engagementReliability": round(_clip100(engagement), 1),
                "reachReliability": round(_clip100(reach), 1),
                "growthStability": round(_clip100(growth), 1),
                "overall": round(_clip100(overall), 1),
            },
            "risk": {
                "level": risk,
                "anomalyScore": round(raw, 4),
                "anomalyPercentile": round(anomaly_pct, 1),
                "signals": sig,
            },
            "segment": segment,
            # True when growth/consistency could not be measured yet (under 4 weekly snapshots).
            "limitedHistory": limited,
            # "Profile engagement beating X% of peers"
            "engagementPercentile": round(_pct(self.ref["engagement_vs_expected"],
                                               d["engagement_vs_expected"]), 0),
            "features": {k: (round(v, 6) if isinstance(v, float) else v)
                         for k, v in d.items()},
            "modelVersion": self.version,
        }
