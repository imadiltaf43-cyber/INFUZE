"""
INFUZE demo data generator.

Creates realistic Pakistani-market creators with social profiles and 6 months of weekly
metrics, plants ~5% creators with fake-engagement patterns, and generates past campaigns
with outcomes for training the performance-prediction model.

Writes:
  * Supabase/PostgreSQL: users, creator_profiles, social_profiles, creator_metrics
    (all seeded accounts use emails ending in @seed.infuze.pk; re-running replaces them)
  * ml-service/data/*.csv: the same creators/metrics (with the hidden `is_fake` label used only
    for evaluation) and past_campaigns.csv for training.

Usage (from the repo root, using the ml-service virtualenv):
  ml-service/.venv/Scripts/python db/seed.py                 # 320 creators, 500 campaigns
  ml-service/.venv/Scripts/python db/seed.py --creators 400 --campaigns 600 --seed 7
  ml-service/.venv/Scripts/python db/seed.py --no-db         # CSVs only
"""

from __future__ import annotations

import argparse
import csv
import json
import math
import re
import uuid
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta, timezone
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
CATALOG = json.loads((ROOT / "db" / "catalog.json").read_text(encoding="utf-8"))
DATA_DIR = ROOT / "ml-service" / "data"
SEED_EMAIL_DOMAIN = "seed.infuze.pk"
DEMO_PASSWORD = "InfuzeDemo#2026"  # lets you sign in as any seeded creator in the demo
WEEKS = 26  # 6 months of weekly snapshots

NICHES: list[str] = CATALOG["niches"]
CITIES: list[str] = CATALOG["cities"]
PLATFORMS: list[str] = CATALOG["platforms"]
AGE_BANDS: list[str] = CATALOG["ageBands"]

# --------------------------------------------------------------------------------------
# Distributions (hand-tuned to look like the Pakistani creator market)
# --------------------------------------------------------------------------------------
NICHE_WEIGHTS = {
    "Beauty": .13, "Fashion": .12, "Food": .12, "Tech": .08, "Fitness": .08, "Travel": .07,
    "Lifestyle": .13, "Gaming": .07, "Education": .06, "Comedy": .07, "Parenting": .04,
    "Finance": .03,
}
CITY_WEIGHTS = {
    "Karachi": .24, "Lahore": .22, "Islamabad": .13, "Rawalpindi": .07, "Faisalabad": .06,
    "Multan": .05, "Peshawar": .06, "Quetta": .03, "Hyderabad": .04, "Sialkot": .03,
    "Gujranwala": .04, "Abbottabad": .03,
}
# Primary platform by niche: (instagram, tiktok, youtube)
NICHE_PLATFORMS = {
    "Beauty": (.65, .25, .10), "Fashion": (.65, .25, .10), "Food": (.45, .30, .25),
    "Tech": (.20, .15, .65), "Fitness": (.50, .30, .20), "Travel": (.45, .20, .35),
    "Lifestyle": (.55, .30, .15), "Gaming": (.10, .30, .60), "Education": (.20, .20, .60),
    "Comedy": (.25, .55, .20), "Parenting": (.60, .20, .20), "Finance": (.25, .15, .60),
}
# Share of female creators / female audience by niche
CREATOR_FEMALE = {
    "Beauty": .9, "Fashion": .75, "Parenting": .85, "Food": .55, "Lifestyle": .6, "Travel": .45,
    "Fitness": .4, "Tech": .2, "Gaming": .12, "Education": .4, "Comedy": .3, "Finance": .25,
}
AUDIENCE_FEMALE = {
    "Beauty": .82, "Fashion": .72, "Parenting": .8, "Food": .55, "Lifestyle": .62, "Travel": .48,
    "Fitness": .45, "Tech": .25, "Gaming": .18, "Education": .45, "Comedy": .4, "Finance": .3,
}
# Mean audience age mix by niche over AGE_BANDS (13-17, 18-24, 25-34, 35-44, 45+)
AUDIENCE_AGE = {
    "default": [.08, .38, .34, .13, .07],
    "Gaming": [.22, .45, .22, .08, .03], "Comedy": [.15, .45, .27, .09, .04],
    "Beauty": [.10, .42, .32, .11, .05], "Fashion": [.10, .42, .32, .11, .05],
    "Parenting": [.02, .15, .48, .25, .10], "Finance": [.02, .25, .40, .22, .11],
    "Education": [.18, .40, .27, .10, .05], "Tech": [.10, .40, .33, .12, .05],
    "Food": [.06, .33, .35, .16, .10], "Travel": [.05, .35, .37, .15, .08],
    "Fitness": [.06, .40, .36, .12, .06],
}
TIERS = [  # name, weight, follower range (log-uniform), base engagement rate, PKR per follower
    ("nano", .22, (2_000, 10_000), .065, 1.20),
    ("micro", .42, (10_000, 100_000), .042, .45),
    ("mid", .22, (100_000, 500_000), .028, .25),
    ("macro", .11, (500_000, 2_000_000), .019, .14),
    ("mega", .03, (2_000_000, 6_000_000), .013, .09),
]
PLATFORM_ER = {"instagram": 1.0, "tiktok": 1.5, "youtube": .45}
PLATFORM_CLR = {"instagram": .025, "tiktok": .012, "youtube": .04}  # comments per like
PLATFORM_REACH = {"instagram": .30, "tiktok": .55, "youtube": .25}  # reach per post / followers
PLATFORM_POSTS = {"instagram": 3.0, "tiktok": 5.0, "youtube": 1.2}  # posts per week
NICHE_ER = {"Comedy": 1.25, "Gaming": 1.1, "Food": 1.1, "Beauty": 1.05, "Finance": .8,
            "Education": .85, "Tech": .9}
TRAJECTORIES = [("rising", .2, (.012, .025)), ("steady", .6, (.0015, .006)),
                ("declining", .2, (-.003, .0005))]

FEMALE_NAMES = ["Ayesha", "Fatima", "Zainab", "Hira", "Mahnoor", "Areeba", "Sana", "Iqra",
                "Maryam", "Amna", "Laiba", "Noor", "Kinza", "Mehwish", "Sadia", "Rabia", "Anum",
                "Eman", "Hafsa", "Sidra", "Aleena", "Momina", "Urooj", "Bushra", "Javeria",
                "Komal", "Nimra", "Saba", "Tooba", "Yumna"]
MALE_NAMES = ["Ali", "Ahmed", "Hamza", "Usman", "Bilal", "Hassan", "Fahad", "Saad", "Zain",
              "Umar", "Talha", "Danish", "Haris", "Shahzaib", "Arslan", "Faizan", "Waleed",
              "Junaid", "Asad", "Rizwan", "Kamran", "Taimoor", "Shayan", "Daniyal", "Moiz",
              "Sameer", "Raza", "Owais", "Yasir", "Zohaib"]
LAST_NAMES = ["Khan", "Malik", "Sheikh", "Butt", "Qureshi", "Chaudhry", "Raza", "Hussain",
              "Siddiqui", "Abbasi", "Mirza", "Javed", "Iqbal", "Awan", "Baig", "Rana", "Kazmi",
              "Zaidi", "Shah", "Akhtar", "Farooq", "Nawaz", "Tariq", "Aslam", "Ansari", "Hashmi"]
HANDLE_TAILS = {
    "Beauty": ["glow", "beauty", "skin", "glam"], "Fashion": ["style", "wears", "closet", "fits"],
    "Food": ["eats", "kitchen", "foodie", "bites"], "Tech": ["tech", "gadgets", "unboxed", "bytes"],
    "Fitness": ["fit", "lifts", "moves", "strong"], "Travel": ["travels", "explores", "roams", "trails"],
    "Lifestyle": ["daily", "life", "vlogs", "diaries"], "Gaming": ["plays", "gg", "gaming", "live"],
    "Education": ["learns", "explains", "academy", "notes"], "Comedy": ["jokes", "laughs", "funny", "lol"],
    "Parenting": ["mom", "family", "parenting", "kids"], "Finance": ["money", "invests", "finance", "pk"],
}
BIOS = {
    "Beauty": "Skincare routines and honest product reviews from {city}.",
    "Fashion": "Everyday and festive looks, styled in {city}.",
    "Food": "Street food hunts and home recipes across {city}.",
    "Tech": "Phones, gadgets and unboxings — explained simply.",
    "Fitness": "Home workouts, gym splits and desi meal prep.",
    "Travel": "Exploring Pakistan one road trip at a time.",
    "Lifestyle": "Daily vlogs, finds and real life in {city}.",
    "Gaming": "PUBG, FIFA and new releases — streams every week.",
    "Education": "Study tips, exam prep and explainers for students.",
    "Comedy": "Sketches about desi families and everyday chaos.",
    "Parenting": "Honest parenting, kids' activities and family recipes.",
    "Finance": "Saving, investing and personal finance in Pakistan.",
}

DELIVERABLE_WEIGHT = {"REEL": 1.0, "POST": .6, "STORY": .35, "SHORT_VIDEO": 1.0, "LONG_VIDEO": 1.4}
DELIVERABLE_CTR = {"REEL": 1.0, "POST": .7, "STORY": 1.2, "SHORT_VIDEO": .8, "LONG_VIDEO": 1.3}
OBJECTIVE_WEIGHTS = {"CONVERSIONS": .25, "AWARENESS": .2, "REACH": .15, "ENGAGEMENT": .2,
                     "TRAFFIC": .12, "APP_INSTALLS": .08}
OBJECTIVE_CTR = {"TRAFFIC": .022, "CONVERSIONS": .016, "APP_INSTALLS": .018, "ENGAGEMENT": .009,
                 "AWARENESS": .006, "REACH": .005}
OBJECTIVE_CVR = {"CONVERSIONS": .055, "APP_INSTALLS": .08, "TRAFFIC": .025}

# Fictional brands and campaign names for the past-campaign history (made up, not real companies).
BRANDS = {
    "Beauty & Personal Care": ["GlowCo", "Noor Naturals", "Velvet Skin", "Saffron Glow"],
    "Fashion & Apparel": ["Threadline", "Lawn Story", "Kurta Lane", "Rang Studio"],
    "Food & Beverage": ["Chaska Bites", "Masala Box", "ChaiWala Co", "Crunchies"],
    "Technology": ["Volt Mobile", "Pixel Mart", "ByteNest", "Zing Audio"],
    "Health & Fitness": ["FitDesi", "ProteinPk", "Stride Gym", "Herbal Roots"],
    "Travel & Hospitality": ["Safar Tours", "Northern Stays", "SkyHop", "Roam PK"],
    "Education": ["LearnSmart", "Taleem Hub", "ExamAce", "SkillKar"],
    "Finance": ["PaySa", "BachatPlus", "Wallet Go", "InvestEasy"],
    "Retail & E-commerce": ["Bazaar Now", "CartPk", "DealDost", "ShopLane"],
    "Entertainment": ["Filmy Nights", "Beat Box PK", "Funzone", "StreamDesi"],
    "Other": ["Urban Basics", "Home Haven", "Daily Needs", "Kaam Pro"],
}
CAMPAIGN_THEMES = ["Summer", "Eid", "Monsoon", "Winter", "Ramadan", "Launch", "Back to School",
                   "Independence Day", "Weekend", "Festive", "Spring", "Wedding Season"]
OBJECTIVE_WORDS = {"CONVERSIONS": "Sale", "AWARENESS": "Launch", "REACH": "Spotlight",
                   "ENGAGEMENT": "Challenge", "TRAFFIC": "Drive", "APP_INSTALLS": "App Push"}


# --------------------------------------------------------------------------------------
# Data classes
# --------------------------------------------------------------------------------------
@dataclass
class Profile:
    id: str
    platform: str
    handle: str
    url: str
    audience: dict
    # hidden "true" parameters used to generate metrics and campaign outcomes
    er: float
    clr: float
    reach_ratio: float
    posts_per_week: float
    metrics: list[dict] = field(default_factory=list)
    organic_followers: int = 0  # followers without bought ones (== followers for real accounts)


@dataclass
class Creator:
    user_id: str
    creator_id: str
    email: str
    display_name: str
    niche: str
    city: str
    bio: str
    tier: str
    trajectory: str
    price_per_post: float = 0
    is_fake: bool = False
    fake_patterns: list[str] = field(default_factory=list)
    profiles: list[Profile] = field(default_factory=list)


def pick(rng: np.random.Generator, weights: dict):
    keys = list(weights)
    p = np.array([weights[k] for k in keys], dtype=float)
    return keys[rng.choice(len(keys), p=p / p.sum())]


# --------------------------------------------------------------------------------------
# Creator generation
# --------------------------------------------------------------------------------------
def make_audience(rng, niche: str, city: str, fake: bool) -> dict:
    mean = np.array(AUDIENCE_AGE.get(niche, AUDIENCE_AGE["default"]))
    ages = rng.dirichlet(mean * 40)
    female = float(np.clip(AUDIENCE_FEMALE[niche] + rng.normal(0, .06), .05, .95))
    pk_share = float(rng.uniform(.25, .5) if fake else rng.uniform(.72, .95))
    own = float(rng.uniform(.25, .45))
    others = [c for c in CITIES if c != city]
    w = np.array([CITY_WEIGHTS[c] for c in others])
    chosen = rng.choice(len(others), size=3, replace=False, p=w / w.sum())
    rest = rng.dirichlet(np.ones(3) * 2) * float(rng.uniform(.25, .4))
    top = [{"city": city, "share": round(own, 3)}] + [
        {"city": others[i], "share": round(float(s), 3)} for i, s in zip(chosen, rest)
    ]
    return {
        "ageBands": {b: round(float(a), 3) for b, a in zip(AGE_BANDS, ages)},
        "gender": {"female": round(female, 3), "male": round(1 - female, 3)},
        "topCities": sorted(top, key=lambda x: -x["share"]),
        "pakistanShare": round(pk_share, 3),
    }


def simulate_metrics(rng, prof: Profile, start_followers: float, weekly_growth: float,
                     volatility: float, fake_patterns: list[str], today: date) -> None:
    """26 weekly snapshots. Fake patterns are applied on top of an organic baseline."""
    organic = start_followers
    bought = 0.0
    spike_week = int(rng.integers(8, 22)) if "follower_spike" in fake_patterns else -1
    spike_size = float(rng.uniform(.4, 1.5))
    like_boost = float(rng.uniform(2.5, 5)) if "like_inflation" in fake_patterns else 1.0
    reach_cut = float(rng.uniform(.25, .45)) if "low_reach" in fake_patterns else 1.0

    for w in range(WEEKS):
        organic *= 1 + weekly_growth + rng.normal(0, .003 + volatility * .01)
        organic = max(organic, 500)
        if w == spike_week:
            bought += organic * spike_size * .6
        elif w == spike_week + 1:
            bought += organic * spike_size * .4
        elif bought > 0:
            bought *= 1 - rng.uniform(.002, .01)  # platforms slowly purge bots
        followers = organic + bought

        noise = math.exp(rng.normal(0, volatility))
        # Bought followers never engage: engagement & reach come from the organic audience.
        likes = organic * prof.er / (1 + prof.clr) * noise
        comments = likes * prof.clr * math.exp(rng.normal(0, .15))
        likes *= like_boost  # bought likes inflate likes but not comments
        reach = organic * prof.reach_ratio * reach_cut * math.exp(rng.normal(0, volatility * .8))
        posts = int(rng.poisson(prof.posts_per_week))
        if prof.platform != "youtube":
            posts = max(posts, 1)
        prof.metrics.append({
            "recorded_at": today - timedelta(days=7 * (WEEKS - 1 - w)),
            "followers": int(round(followers)),
            "avg_reach": int(round(reach)),
            "avg_likes": round(likes, 2),
            "avg_comments": round(comments, 2),
            "avg_engagement": round((likes + comments) / followers, 6),
            "post_count": posts,
        })
    prof.organic_followers = int(round(organic))


def make_creators(rng, n: int, fake_rate: float, today: date) -> list[Creator]:
    creators: list[Creator] = []
    used_handles: set[str] = set()
    n_fake = max(1, round(n * fake_rate))
    fake_idx = set(rng.choice(n, size=n_fake, replace=False).tolist())

    for i in range(n):
        niche = pick(rng, NICHE_WEIGHTS)
        city = pick(rng, CITY_WEIGHTS)
        female = rng.random() < CREATOR_FEMALE[niche]
        first = str(rng.choice(FEMALE_NAMES if female else MALE_NAMES))
        last = str(rng.choice(LAST_NAMES))
        tier_i = rng.choice(len(TIERS), p=np.array([t[1] for t in TIERS]))
        tier, _, (lo, hi), base_er, pkr_per_follower = TIERS[tier_i]
        traj_i = rng.choice(len(TRAJECTORIES), p=np.array([t[1] for t in TRAJECTORIES]))
        trajectory, _, (g_lo, g_hi) = TRAJECTORIES[traj_i]
        weekly_growth = float(rng.uniform(g_lo, g_hi))
        volatility = float(rng.uniform(.06, .30))
        quality = math.exp(rng.normal(0, .25))

        fake = i in fake_idx
        patterns: list[str] = []
        if fake:
            while len(patterns) < 2:
                patterns = [p for p, prob in (("follower_spike", .7), ("like_inflation", .7),
                                              ("low_reach", .6)) if rng.random() < prob]
            patterns.append("foreign_audience")

        # Handle: first name + niche word, made unique
        base = re.sub(r"[^a-z]", "", first.lower()) + "." + str(rng.choice(HANDLE_TAILS[niche]))
        handle = base
        while handle in used_handles:
            handle = f"{base}{int(rng.integers(2, 99))}"
        used_handles.add(handle)

        c = Creator(
            user_id=str(uuid.uuid4()),
            creator_id=str(uuid.uuid4()),
            email=f"{handle}@{SEED_EMAIL_DOMAIN}",
            display_name=f"{first} {last}",
            niche=niche,
            city=city,
            bio=BIOS[niche].format(city=city),
            tier=tier,
            trajectory=trajectory,
            is_fake=fake,
            fake_patterns=patterns,
        )

        primary = PLATFORMS[rng.choice(3, p=np.array(NICHE_PLATFORMS[niche]))]
        platforms = [primary]
        for other in [p for p in PLATFORMS if p != primary]:
            if rng.random() < (.45 if len(platforms) == 1 else .15):
                platforms.append(other)

        primary_followers = math.exp(rng.uniform(math.log(lo), math.log(hi)))
        # The 26-week simulation grows followers; start lower so "today" lands in the tier.
        start = primary_followers / (1 + weekly_growth) ** WEEKS
        for k, platform in enumerate(platforms):
            followers0 = start if k == 0 else start * rng.uniform(.1, .6)
            tier_reach = {"nano": 1.2, "mega": .8}.get(tier, 1.0)
            prof = Profile(
                id=str(uuid.uuid4()),
                platform=platform,
                handle=handle,
                url={"instagram": f"https://instagram.com/{handle}",
                     "tiktok": f"https://www.tiktok.com/@{handle}",
                     "youtube": f"https://www.youtube.com/@{handle}"}[platform],
                audience=make_audience(rng, niche, city, fake),
                er=base_er * PLATFORM_ER[platform] * NICHE_ER.get(niche, 1.0) * quality,
                clr=PLATFORM_CLR[platform] * math.exp(rng.normal(0, .3))
                    * (1.3 if niche in ("Education", "Finance") else 1.0),
                reach_ratio=min(PLATFORM_REACH[platform] * tier_reach
                                * math.exp(rng.normal(0, .25)), 1.6),
                posts_per_week=PLATFORM_POSTS[platform] * math.exp(rng.normal(0, .3)),
            )
            # Fake patterns hit the primary account; secondary accounts get the audience only.
            simulate_metrics(rng, prof, followers0, weekly_growth, volatility,
                             patterns if k == 0 else [], today)
            c.profiles.append(prof)

        # Price per post is quoted on the (possibly inflated) primary follower count.
        p0 = c.profiles[0]
        followers_now = p0.metrics[-1]["followers"]
        er_factor = math.sqrt(max(p0.er / (base_er * PLATFORM_ER[p0.platform]), .2))
        price = followers_now * pkr_per_follower * er_factor * rng.uniform(.8, 1.25)
        price *= 1.6 if p0.platform == "youtube" else 1.0
        c.price_per_post = float(min(max(round(price / 500) * 500, 2000), 3_500_000))
        creators.append(c)
    return creators


# --------------------------------------------------------------------------------------
# Past campaigns (training data for the prediction model)
# --------------------------------------------------------------------------------------
def age_share(audience: dict, age_min: int, age_max: int) -> float:
    bands = {"13-17": (13, 17), "18-24": (18, 24), "25-34": (25, 34), "35-44": (35, 44),
             "45+": (45, 65)}
    share = 0.0
    for band, (lo, hi) in bands.items():
        overlap = max(0, min(hi, age_max) - max(lo, age_min) + 1)
        share += audience["ageBands"].get(band, 0) * overlap / (hi - lo + 1)
    return share


def geo_share(audience: dict, cities: list[str]) -> float:
    if not cities:
        return audience.get("pakistanShare", .85)
    tops = {t["city"]: t["share"] for t in audience.get("topCities", [])}
    return sum(tops.get(c, .02) for c in cities)


def niche_fit(campaign_niche: str, creator_niche: str) -> float:
    if campaign_niche == creator_niche:
        return 1.0
    if creator_niche in CATALOG["relatedNiches"].get(campaign_niche, []):
        return .85
    return .65


def make_campaigns(rng, creators: list[Creator], n: int, today: date, seed: int = 42) -> list[dict]:
    # Names and delivery details come from their own random stream, so adding them did not
    # change the campaign outcomes the prediction model trains on.
    rng_d = np.random.default_rng([seed, 0x5EED])
    rows: list[dict] = []
    by_platform = {p: [c for c in creators if any(pr.platform == p for pr in c.profiles)]
                   for p in PLATFORMS}
    industries = CATALOG["industries"]
    for k in range(n):
        industry = str(rng.choice(industries))
        niche = (CATALOG["industryNiches"][industry][0] if rng.random() < .8
                 else str(rng.choice(NICHES)))
        objective = pick(rng, OBJECTIVE_WEIGHTS)
        platform = PLATFORMS[rng.choice(3, p=np.array(NICHE_PLATFORMS[niche]))]
        deliverables = {t: 0 for t in DELIVERABLE_WEIGHT}
        if platform == "instagram":
            deliverables.update(REEL=int(rng.integers(0, 4)), STORY=int(rng.integers(0, 6)),
                                POST=int(rng.integers(0, 3)))
            if sum(deliverables.values()) == 0:
                deliverables["REEL"] = 1
        elif platform == "tiktok":
            deliverables["SHORT_VIDEO"] = int(rng.integers(1, 5))
        else:
            deliverables.update(LONG_VIDEO=int(rng.integers(0, 3)),
                                SHORT_VIDEO=int(rng.integers(0, 4)))
            if sum(deliverables.values()) == 0:
                deliverables["LONG_VIDEO"] = 1
        age_min = int(rng.choice([13, 18, 18, 22, 25, 30]))
        age_max = int(min(55, age_min + rng.integers(7, 26)))
        cities = [] if rng.random() < .35 else [
            CITIES[i] for i in rng.choice(len(CITIES), size=int(rng.integers(1, 4)), replace=False,
                                          p=np.array([CITY_WEIGHTS[c] for c in CITIES]))]
        creator_count = int(rng.integers(1, 6))
        per_creator_budget = float(math.exp(rng.normal(math.log(60_000), .8)))
        budget = round(per_creator_budget * creator_count / 1000) * 1000
        started = today - timedelta(days=int(rng.integers(30, 730)))
        campaign_id = str(uuid.uuid4())
        duration = int(rng_d.integers(10, 36))
        ended = min(started + timedelta(days=duration), today - timedelta(days=1))
        brand = str(rng_d.choice(BRANDS[industry]))
        campaign_name = (f"{rng_d.choice(CAMPAIGN_THEMES)} {OBJECTIVE_WORDS[objective]}"
                         if rng_d.random() < .8 else f"{brand} {OBJECTIVE_WORDS[objective]}")

        pool = by_platform[platform]
        matching = [c for c in pool if niche_fit(niche, c.niche) >= .85]
        chosen: list[Creator] = []
        for _ in range(creator_count):
            src = matching if (matching and rng.random() < .65) else pool
            cand = src[int(rng.integers(len(src)))]
            if cand not in chosen:
                chosen.append(cand)

        eff_posts = sum(DELIVERABLE_WEIGHT[t] * n_ for t, n_ in deliverables.items())
        ctr_mix = (sum(DELIVERABLE_CTR[t] * n_ for t, n_ in deliverables.items())
                   / max(sum(deliverables.values()), 1))
        for c in chosen:
            prof = next(p for p in c.profiles if p.platform == platform)
            nf = niche_fit(niche, c.niche)
            a_fit = .6 + .8 * age_share(prof.audience, age_min, age_max)
            g = geo_share(prof.audience, cities)
            g_fit = .6 + (1.2 * g if cities else .4 * g / .85)
            reach = (prof.organic_followers * prof.reach_ratio * eff_posts ** .85 * nf * a_fit
                     * g_fit * math.exp(rng.normal(0, .22)))
            eng_per_reach = prof.er / max(prof.reach_ratio, .05)
            engagements = (reach * eng_per_reach * (1.2 if objective == "ENGAGEMENT" else 1.0)
                           * nf * math.exp(rng.normal(0, .2)))
            clicks = (reach * OBJECTIVE_CTR[objective] * ctr_mix * a_fit
                      * math.exp(rng.normal(0, .25)))
            conversions = (clicks * OBJECTIVE_CVR.get(objective, .015) * g_fit * nf
                           * (.5 if c.is_fake else 1.0) * math.exp(rng.normal(0, .3)))
            # Delivery record: most creators deliver everything on time; a few are late or
            # miss a deliverable (more often for low-quality / fake accounts).
            planned = sum(deliverables.values())
            sloppy = .35 if c.is_fake else .08
            delivered = planned - int(rng_d.binomial(planned, sloppy / 2))
            days_late = int(rng_d.poisson(3)) if rng_d.random() < sloppy * 2 else 0
            payout = round(c.price_per_post * eff_posts * rng_d.uniform(.85, 1.1) / 500) * 500
            rows.append({
                "campaign_id": campaign_id,
                "campaign_name": campaign_name,
                "brand_name": brand,
                "started_on": started.isoformat(),
                "ended_on": ended.isoformat(),
                "industry": industry,
                "niche": niche,
                "objective": objective,
                "platform": platform,
                "age_min": age_min,
                "age_max": age_max,
                "target_cities": "|".join(cities) if cities else "ALL",
                **{f"n_{t.lower()}": deliverables[t] for t in DELIVERABLE_WEIGHT},
                "budget": budget,
                "creator_count": creator_count,
                "creator_id": c.creator_id,
                "reach": int(round(reach)),
                "engagements": int(round(engagements)),
                "clicks": int(round(clicks)),
                "conversions": int(round(conversions)),
                "deliverables_planned": planned,
                "deliverables_delivered": delivered,
                "days_late": days_late,
                "payout": max(payout, 1000),
            })
    return rows


# --------------------------------------------------------------------------------------
# Output
# --------------------------------------------------------------------------------------
def write_csvs(creators: list[Creator], campaigns: list[dict]) -> None:
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    with open(DATA_DIR / "creators.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["creator_id", "display_name", "niche", "city", "price_per_post", "tier",
                    "trajectory", "is_fake", "fake_patterns"])
        for c in creators:
            w.writerow([c.creator_id, c.display_name, c.niche, c.city, c.price_per_post, c.tier,
                        c.trajectory, int(c.is_fake), "|".join(c.fake_patterns)])
    with open(DATA_DIR / "social_profiles.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["profile_id", "creator_id", "platform", "handle", "audience"])
        for c in creators:
            for p in c.profiles:
                w.writerow([p.id, c.creator_id, p.platform, p.handle, json.dumps(p.audience)])
    with open(DATA_DIR / "creator_metrics.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["profile_id", "recorded_at", "followers", "avg_reach", "avg_likes",
                    "avg_comments", "post_count"])
        for c in creators:
            for p in c.profiles:
                for m in p.metrics:
                    w.writerow([p.id, m["recorded_at"].isoformat(), m["followers"], m["avg_reach"],
                                m["avg_likes"], m["avg_comments"], m["post_count"]])
    with open(DATA_DIR / "past_campaigns.csv", "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(campaigns[0]))
        w.writeheader()
        w.writerows(campaigns)


def read_database_url() -> str:
    env = (ROOT / "Backend" / ".env").read_text(encoding="utf-8")
    m = re.search(r"^DATABASE_URL=(.+)$", env, re.M)
    if not m:
        raise SystemExit("DATABASE_URL not found in Backend/.env")
    return m.group(1).strip().strip('"').strip("'")


def write_database(creators: list[Creator]) -> None:
    import bcrypt
    import psycopg
    from psycopg.types.json import Jsonb

    pw_hash = bcrypt.hashpw(DEMO_PASSWORD.encode(), bcrypt.gensalt(10)).decode()
    now = datetime.now(timezone.utc)
    with psycopg.connect(read_database_url(), sslmode="require", connect_timeout=15) as conn:
        with conn.cursor() as cur:
            cur.execute("delete from users where email like %s", (f"%@{SEED_EMAIL_DOMAIN}",))
            print(f"  removed {cur.rowcount} previously seeded accounts")
            cur.executemany(
                "insert into users (id, email, password_hash, full_name, role, auth_provider) "
                "values (%s, %s, %s, %s, 'creator', 'password')",
                [(c.user_id, c.email, pw_hash, c.display_name) for c in creators])
            cur.executemany(
                "insert into creator_profiles (id, user_id, display_name, niche, location, bio, "
                "price_per_post) values (%s, %s, %s, %s, %s, %s, %s)",
                [(c.creator_id, c.user_id, c.display_name, c.niche, c.city, c.bio,
                  c.price_per_post) for c in creators])
            cur.executemany(
                "insert into social_profiles (id, creator_id, platform, profile_url, handle, "
                "data_source, audience, last_synced) values (%s, %s, %s, %s, %s, 'seed', %s, %s)",
                [(p.id, c.creator_id, p.platform, p.url, p.handle, Jsonb(p.audience), now)
                 for c in creators for p in c.profiles])
            with cur.copy(
                "copy creator_metrics (profile_id, recorded_at, followers, avg_reach, avg_likes, "
                "avg_comments, avg_engagement, post_count, data_source) from stdin") as cp:
                for c in creators:
                    for p in c.profiles:
                        for m in p.metrics:
                            cp.write_row((p.id, m["recorded_at"], m["followers"], m["avg_reach"],
                                          m["avg_likes"], m["avg_comments"], m["avg_engagement"],
                                          m["post_count"], "seed"))
        conn.commit()


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    ap.add_argument("--creators", type=int, default=320)
    ap.add_argument("--fake-rate", type=float, default=.05)
    ap.add_argument("--campaigns", type=int, default=500)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--no-db", action="store_true", help="only write the CSV files")
    args = ap.parse_args()

    rng = np.random.default_rng(args.seed)
    today = date.today()
    creators = make_creators(rng, args.creators, args.fake_rate, today)
    campaigns = make_campaigns(rng, creators, args.campaigns, today, args.seed)

    n_profiles = sum(len(c.profiles) for c in creators)
    n_metrics = sum(len(p.metrics) for c in creators for p in c.profiles)
    n_fake = sum(c.is_fake for c in creators)
    print(f"Generated {len(creators)} creators ({n_fake} with fake-engagement patterns), "
          f"{n_profiles} social profiles, {n_metrics} weekly metric rows, "
          f"{args.campaigns} past campaigns ({len(campaigns)} creator results).")

    write_csvs(creators, campaigns)
    print(f"CSV files written to {DATA_DIR.relative_to(ROOT)}/")
    if not args.no_db:
        print("Writing to the database ...")
        write_database(creators)
        print("Database seeded.")
        demo = next(c for c in creators if not c.is_fake and c.tier == "micro")
        print(f"Demo creator login: {demo.email} / {DEMO_PASSWORD}")


if __name__ == "__main__":
    main()
