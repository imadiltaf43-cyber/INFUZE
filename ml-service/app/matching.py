"""
Campaign ↔ creator matching (Module 3, matchCreators()).

Each creator gets seven component scores in [0, 1]. The match score is their weighted
sum on a 0-100 scale, and the breakdown is returned so the app (and the LLM
explanation) can show *why* a creator ranks where they do.
"""

from __future__ import annotations

import math

from .catalog import DELIVERABLE_WEIGHT, PROVINCES, RELATED_NICHES

WEIGHTS = {
    "niche": .22,
    "audience": .15,
    "location": .10,
    "engagement": .15,
    "budget": .15,
    "reliability": .13,
    "history": .10,
}
LABELS = {
    "niche": "Niche fit",
    "audience": "Audience age fit",
    "location": "Location fit",
    "engagement": "Engagement quality",
    "budget": "Budget fit",
    "reliability": "Reliability",
    "history": "Past campaign results",
}
RISK_FACTOR = {"LOW": 1.0, "MEDIUM": .75, "HIGH": .3}
AGE_RANGES = {"13-17": (13, 17), "18-24": (18, 24), "25-34": (25, 34), "35-44": (35, 44),
              "45+": (45, 65)}


# ---------------------------------------------------------------- building blocks
def effective_posts(deliverables: dict[str, int]) -> float:
    """Deliverables expressed as 'feed video equivalents' (a story counts 0.35, ...)."""
    return sum(DELIVERABLE_WEIGHT.get(t, 1.0) * int(n) for t, n in deliverables.items())


def niche_fit(campaign_niches: list[str], creator_niche: str | None) -> float:
    if not creator_niche or not campaign_niches:
        return 0.0
    if creator_niche in campaign_niches:
        return 1.0
    if any(creator_niche in RELATED_NICHES.get(n, []) for n in campaign_niches):
        return .6
    return 0.0


def age_share(audience: dict, age_min: int, age_max: int) -> float | None:
    """Share of the audience inside [age_min, age_max]; None when the age mix is unknown."""
    bands = audience.get("ageBands") or {}
    if not bands:
        return None
    share = 0.0
    for band, (lo, hi) in AGE_RANGES.items():
        overlap = max(0, min(hi, age_max) - max(lo, age_min) + 1)
        share += float(bands.get(band, 0)) * overlap / (hi - lo + 1)
    return share


def geo_share(audience: dict, cities: list[str]) -> float | None:
    """
    Share of the audience in the target cities (all of Pakistan when no cities given);
    None when the creator's city breakdown is unknown (e.g. manually entered analytics).
    """
    if not cities:
        return float(audience.get("pakistanShare", .85))
    if not audience.get("topCities"):
        return None
    tops = {t["city"]: float(t["share"]) for t in audience.get("topCities", [])}
    return sum(tops.get(c, .02) for c in cities)


def creation_cost(price_per_post: float | None, deliverables: dict[str, int]) -> float | None:
    if not price_per_post:
        return None
    return float(price_per_post) * effective_posts(deliverables)


# ---------------------------------------------------------------- components
def components(campaign: dict, creator: dict, platform: dict, history: dict | None) -> dict:
    """All seven component scores in [0, 1] plus the raw facts behind them."""
    audience = platform.get("audience") or {}
    intel = creator.get("intelligence") or {}
    cities = campaign.get("cities") or []

    niche = niche_fit(campaign.get("niches") or [], creator.get("niche"))

    # Unknown audience data (creator-provided analytics) counts as neutral, not as zero.
    a_share = age_share(audience, campaign["ageMin"], campaign["ageMax"])
    audience_score = .5 if a_share is None else min(1.0, a_share / .6)

    g_share = geo_share(audience, cities)
    if not cities:
        location = min(1.0, g_share / .9)
    else:
        loc = creator.get("location")
        same_city = loc in cities
        same_province = any(PROVINCES.get(loc) == PROVINCES.get(c) for c in cities)
        audience_part = .5 if g_share is None else min(1.0, g_share / .5)
        location = (.6 + .4 * audience_part if same_city
                    else .25 + .55 * audience_part if same_province
                    else .8 * audience_part)

    engagement = float(intel.get("engagementReliability", 50)) / 100

    per_creator_budget = campaign["budget"] / max(int(campaign.get("creatorCount", 1)), 1)
    cost = creation_cost(creator.get("pricePerPost"), campaign.get("deliverables") or {})
    budget_ratio = per_creator_budget / cost if cost else None
    budget = 1.0 if budget_ratio is None or budget_ratio >= 1 else budget_ratio ** 1.5

    risk = intel.get("riskLevel", "MEDIUM")
    reliability = ((float(intel.get("audienceQuality", 50)) + float(intel.get("reachReliability", 50))
                    + float(intel.get("growthStability", 50))) / 300) * RISK_FACTOR.get(risk, .75)

    if history and history.get("campaigns", 0) > 0 and history.get("score") is not None:
        past = float(history["score"]) / 100  # long-term post-campaign rating (Module 7)
    elif history and history.get("campaigns", 0) > 0 and history.get("performanceRatio"):
        ratio = max(float(history["performanceRatio"]), 1e-3)
        past = min(1.0, max(0.0, .5 + .5 * math.log2(ratio)))
    else:
        past = .5  # neutral when there is no history

    return {
        "scores": {
            "niche": niche, "audience": audience_score, "location": location,
            "engagement": engagement, "budget": budget, "reliability": reliability,
            "history": past,
        },
        "facts": {
            "nicheFit": niche,
            "audienceAgeShare": None if a_share is None else round(a_share, 3),
            "audienceGeoShare": None if g_share is None else round(g_share, 3),
            "sameCity": creator.get("location") in cities if cities else None,
            "estimatedCost": round(cost) if cost else None,
            "budgetPerCreator": round(per_creator_budget),
            "budgetRatio": round(budget_ratio, 3) if budget_ratio else None,
            "riskLevel": risk,
            "pastCampaigns": (history or {}).get("campaigns", 0),
            "pastPerformanceRatio": (history or {}).get("performanceRatio"),
            "pastScore": (history or {}).get("score"),
        },
    }


def score(comp: dict) -> tuple[float, list[dict]]:
    """Weighted 0-100 score and its breakdown (sorted by contribution)."""
    breakdown = [
        {
            "key": k,
            "label": LABELS[k],
            "weight": round(WEIGHTS[k] * 100),
            "score": round(comp["scores"][k] * 100, 1),
            "points": round(WEIGHTS[k] * comp["scores"][k] * 100, 1),
        }
        for k in WEIGHTS
    ]
    total = round(sum(b["points"] for b in breakdown), 1)
    return total, breakdown


def match(campaign: dict, creators: list[dict], history: dict[str, dict], limit: int = 20,
          exclude_high_risk: bool = True) -> dict:
    """
    Ranks creators for a campaign. Hard filter: the creator must be on the campaign's
    platform. High-risk creators are excluded by default and counted in the response.
    """
    results, excluded_risk, excluded_platform = [], 0, 0
    for c in creators:
        platform = next((p for p in c.get("platforms", [])
                         if p["platform"] == campaign["platform"]), None)
        if platform is None:
            excluded_platform += 1
            continue
        if exclude_high_risk and (c.get("intelligence") or {}).get("riskLevel") == "HIGH":
            excluded_risk += 1
            continue
        comp = components(campaign, c, platform, history.get(c["creatorId"]))
        total, breakdown = score(comp)
        ranked = sorted(breakdown, key=lambda b: b["score"], reverse=True)
        results.append({
            "creatorId": c["creatorId"],
            "matchScore": total,
            "breakdown": breakdown,
            "facts": comp["facts"],
            "strengths": [b["label"] for b in ranked[:2] if b["score"] >= 60],
            "concerns": [b["label"] for b in ranked[::-1][:2] if b["score"] < 50],
        })
    results.sort(key=lambda r: r["matchScore"], reverse=True)
    for i, r in enumerate(results, start=1):
        r["rank"] = i
    return {
        "matches": results[:limit],
        "considered": len(creators),
        "eligible": len(results),
        "excludedHighRisk": excluded_risk,
        "excludedNoPlatform": excluded_platform,
    }
