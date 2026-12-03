"""Shared value lists (db/catalog.json) and per-platform baselines."""

import json
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SERVICE_DIR = Path(__file__).resolve().parents[1]
MODELS_DIR = SERVICE_DIR / "models"
DATA_DIR = SERVICE_DIR / "data"
NOTEBOOKS_DIR = SERVICE_DIR / "notebooks"

_catalog_path = Path(os.environ.get("CATALOG_PATH", ROOT / "db" / "catalog.json"))
CATALOG = json.loads(_catalog_path.read_text(encoding="utf-8"))

NICHES: list[str] = CATALOG["niches"]
RELATED_NICHES: dict[str, list[str]] = CATALOG["relatedNiches"]
PROVINCES: dict[str, str] = CATALOG["provinces"]
PLATFORMS: list[str] = CATALOG["platforms"]
OBJECTIVES: list[str] = CATALOG["objectives"]
AGE_BANDS: list[str] = CATALOG["ageBands"]
DELIVERABLE_TYPES = ["REEL", "POST", "STORY", "SHORT_VIDEO", "LONG_VIDEO"]

# Typical values per platform. Features are divided by these so that a TikTok and a
# YouTube creator can be compared on the same scale ("1.0 = typical for the platform").
BASE_ENGAGEMENT = {"instagram": .030, "tiktok": .045, "youtube": .0135}
BASE_REACH = {"instagram": .25, "tiktok": .45, "youtube": .20}
BASE_COMMENT_LIKE = {"instagram": .025, "tiktok": .012, "youtube": .040}

# How much one deliverable counts relative to one feed video (used for reach and cost).
DELIVERABLE_WEIGHT = {"REEL": 1.0, "POST": .6, "STORY": .35, "SHORT_VIDEO": 1.0, "LONG_VIDEO": 1.4}
