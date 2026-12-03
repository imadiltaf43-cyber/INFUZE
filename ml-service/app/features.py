"""
Feature engineering for creators (used by training AND by the live API, so the two can
never drift apart).

Input: one creator with their social profiles and a time series of metric snapshots.
Output: a flat dict of engineered features.
"""

from __future__ import annotations

import math
from dataclasses import dataclass

import numpy as np

from .catalog import BASE_COMMENT_LIKE, BASE_ENGAGEMENT, BASE_REACH


@dataclass
class Snapshot:
    recorded_at: str
    followers: float
    avg_reach: float
    avg_likes: float
    avg_comments: float
    post_count: float


def _cv(x: np.ndarray) -> float:
    """Coefficient of variation (std / mean), 0 when undefined."""
    m = float(np.mean(x)) if len(x) else 0.0
    return float(np.std(x) / m) if m > 0 and len(x) > 1 else 0.0


def profile_features(platform: str, snaps: list[Snapshot]) -> dict:
    """Features of one social profile from its snapshots (oldest → newest)."""
    snaps = sorted(snaps, key=lambda s: s.recorded_at)
    f = np.array([max(s.followers, 1.0) for s in snaps])
    likes = np.array([s.avg_likes for s in snaps])
    comments = np.array([s.avg_comments for s in snaps])
    reach = np.array([s.avg_reach for s in snaps])
    posts = np.array([s.post_count for s in snaps])

    er = (likes + comments) / f
    rr = reach / f
    growth = np.diff(f) / f[:-1] if len(f) > 1 else np.array([0.0])
    recent = slice(max(0, len(snaps) - 4), len(snaps))  # last ~month

    return {
        "platform": platform,
        "weeks": len(snaps),
        "followers": float(f[-1]),
        "followers_start": float(f[0]),
        "engagement_rate": float(np.mean(er)),
        "engagement_rate_recent": float(np.mean(er[recent])),
        "engagement_cv": _cv(er),
        "reach_ratio": float(np.mean(rr)),
        "reach_ratio_recent": float(np.mean(rr[recent])),
        "reach_cv": _cv(rr),
        "comment_like_ratio": float(comments.sum() / likes.sum()) if likes.sum() > 0 else 0.0,
        "posts_per_week": float(np.mean(posts)),
        "growth_6m": float(f[-1] / f[0] - 1),
        "max_weekly_growth": float(np.max(growth)),
        "growth_volatility": float(np.std(growth)) if len(growth) > 1 else 0.0,
        "avg_reach_recent": float(np.mean(reach[recent])),
        "avg_engagements_recent": float(np.mean((likes + comments)[recent])),
    }


def creator_features(profiles: list[dict]) -> dict:
    """
    Combines per-profile features into one creator-level feature set.

    `profiles`: [{"platform": str, "audience": dict, "snapshots": [Snapshot, ...]}, ...]
    Rates are normalised by the platform's typical value and weighted by followers;
    growth signals come from the largest (primary) profile.
    """
    per = [profile_features(p["platform"], p["snapshots"]) | {"audience": p.get("audience") or {}}
           for p in profiles if p["snapshots"]]
    if not per:
        raise ValueError("Creator has no metrics to analyse")

    weights = np.array([p["followers"] for p in per])
    w = weights / weights.sum()
    primary = per[int(np.argmax(weights))]

    def wmean(key: str, base: dict | None = None) -> float:
        vals = [p[key] / (base[p["platform"]] if base else 1.0) for p in per]
        return float(np.dot(w, vals))

    pk_shares = [p["audience"].get("pakistanShare") for p in per]
    pk = [s for s in pk_shares if s is not None]
    total_followers = float(weights.sum())

    return {
        "followers_total": total_followers,
        "log_followers": math.log10(max(total_followers, 1.0)),
        "n_platforms": len(per),
        "primary_platform": primary["platform"],
        "weeks_of_data": max(p["weeks"] for p in per),
        "engagement_rate": wmean("engagement_rate"),
        "engagement_norm": wmean("engagement_rate", BASE_ENGAGEMENT),
        "reach_ratio": wmean("reach_ratio"),
        "reach_norm": wmean("reach_ratio", BASE_REACH),
        "comment_like_norm": wmean("comment_like_ratio", BASE_COMMENT_LIKE),
        "consistency": float(max(0.0, 1 - primary["engagement_cv"])),
        "reach_consistency": float(max(0.0, 1 - primary["reach_cv"])),
        "posting_frequency": float(sum(p["posts_per_week"] for p in per)),
        "growth_6m": primary["growth_6m"],
        "max_weekly_growth": primary["max_weekly_growth"],
        "growth_volatility": primary["growth_volatility"],
        "pk_audience_share": float(np.mean(pk)) if pk else 0.85,
    }


def platform_summary(platform: str, followers: float, avg_reach: float, avg_likes: float,
                     avg_comments: float) -> dict:
    """
    Recent per-platform numbers used by matching and prediction.
    Inputs are the latest follower count and the average of the last ~4 weekly snapshots
    (the Node API computes these in SQL; training computes them from the CSV the same way).
    """
    f = max(followers, 1.0)
    return {
        "platform": platform,
        "followers": f,
        "log_followers": math.log10(f),
        "engagement_norm": (avg_likes + avg_comments) / f / BASE_ENGAGEMENT[platform],
        "reach_norm": avg_reach / f / BASE_REACH[platform],
        "avg_reach": avg_reach,
        "avg_engagements": avg_likes + avg_comments,
    }


def recent_summary(platform: str, snaps: list[Snapshot], weeks: int = 4) -> dict:
    """platform_summary() from a snapshot series (training path)."""
    snaps = sorted(snaps, key=lambda s: s.recorded_at)
    last = snaps[-weeks:]
    return platform_summary(
        platform,
        followers=snaps[-1].followers,
        avg_reach=float(np.mean([s.avg_reach for s in last])),
        avg_likes=float(np.mean([s.avg_likes for s in last])),
        avg_comments=float(np.mean([s.avg_comments for s in last])),
    )


def snapshots_from_dicts(rows: list[dict]) -> list[Snapshot]:
    """API/CSV rows (camelCase or snake_case keys) → Snapshot list."""
    def g(r, *keys, default=0.0):
        for k in keys:
            if k in r and r[k] is not None:
                return r[k]
        return default

    return [
        Snapshot(
            recorded_at=str(g(r, "recordedAt", "recorded_at", default="")),
            followers=float(g(r, "followers")),
            avg_reach=float(g(r, "avgReach", "avg_reach")),
            avg_likes=float(g(r, "avgLikes", "avg_likes")),
            avg_comments=float(g(r, "avgComments", "avg_comments")),
            post_count=float(g(r, "postCount", "post_count")),
        )
        for r in rows
    ]
