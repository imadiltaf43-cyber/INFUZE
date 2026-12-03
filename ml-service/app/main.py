"""
INFUZE ML service (FastAPI). Called only by the Node API.

  POST /ml/analyze-creator   creator intelligence (features, risk, segment, scores)
  POST /ml/match             ranked creators with a 0-100 score breakdown
  POST /ml/predict           reach / engagement / clicks / conversions ranges + confidence
  GET  /health

Run:  .venv/Scripts/python -m uvicorn app.main:app --reload --port 8000
"""

from __future__ import annotations

import json
import math
import os
from contextlib import asynccontextmanager

import joblib
from fastapi import Depends, FastAPI, Header, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

from .catalog import MODELS_DIR
from .features import creator_features, platform_summary, snapshots_from_dicts
from .matching import components, match
from .prediction import feature_row
from .schemas import (AnalyzeRequest, CreatorIn, MatchRequest, PredictRequest)

state: dict = {}


def load_models() -> None:
    state.clear()
    try:
        state["intel"] = joblib.load(MODELS_DIR / "intelligence.joblib")
        state["pred"] = joblib.load(MODELS_DIR / "prediction.joblib")
        state["history"] = json.loads((MODELS_DIR / "history.json").read_text())
    except FileNotFoundError:
        state.clear()


@asynccontextmanager
async def lifespan(app: FastAPI):
    load_models()
    yield


app = FastAPI(title="INFUZE ML service", version="1.0", lifespan=lifespan)


def error(status: int, code: str, message: str) -> JSONResponse:
    return JSONResponse(status_code=status, content={"error": {"code": code, "message": message}})


@app.exception_handler(HTTPException)
async def http_error(_: Request, exc: HTTPException):
    detail = exc.detail if isinstance(exc.detail, dict) else {"code": "ERROR", "message": str(exc.detail)}
    return error(exc.status_code, detail["code"], detail["message"])


@app.exception_handler(RequestValidationError)
async def validation_error(_: Request, exc: RequestValidationError):
    first = exc.errors()[0]
    where = ".".join(str(p) for p in first["loc"][1:])
    return error(422, "VALIDATION", f"{where}: {first['msg']}")


def check_key(x_ml_key: str | None = Header(default=None)) -> None:
    """Optional shared secret between the Node API and this service (ML_API_KEY)."""
    expected = os.environ.get("ML_API_KEY")
    if expected and x_ml_key != expected:
        raise HTTPException(401, {"code": "BAD_KEY", "message": "Invalid ML API key"})


def models() -> dict:
    if not state:
        raise HTTPException(503, {"code": "MODELS_NOT_TRAINED",
                                  "message": "Models are not trained. Run: python -m app.train"})
    return state


@app.get("/health")
def health():
    return {
        "ok": True,
        "modelsLoaded": bool(state),
        "intelligenceVersion": state["intel"].version if state else None,
        "predictionVersion": state["pred"].version if state else None,
    }


# ------------------------------------------------------------------ helpers
def _platform_summaries(c: CreatorIn) -> list[dict]:
    return [
        platform_summary(p.platform, p.followers, p.avgReach, p.avgLikes, p.avgComments)
        | {"audience": p.audience}
        for p in c.platforms
    ]


def _creator_dict(c: CreatorIn) -> dict:
    return {
        "creatorId": c.creatorId,
        "niche": c.niche,
        "location": c.location,
        "pricePerPost": c.pricePerPost,
        "intelligence": c.intelligence.model_dump(),
        "platforms": _platform_summaries(c),
    }


# ------------------------------------------------------------------ endpoints
@app.post("/ml/analyze-creator", dependencies=[Depends(check_key)])
def analyze_creator(req: AnalyzeRequest):
    """Feature engineering + Isolation Forest risk + K-Means segment + scores."""
    m = models()
    profiles = [
        {"platform": p.platform, "audience": p.audience,
         "snapshots": snapshots_from_dicts([s.model_dump() for s in p.metrics])}
        for p in req.profiles
    ]
    if not any(p["snapshots"] for p in profiles):
        raise HTTPException(422, {"code": "NO_METRICS",
                                  "message": "The creator has no metrics to analyse yet"})
    features = creator_features(profiles)
    result = m["intel"].analyze(features)

    # Past campaign results (from the training history), as a 0-100 score.
    hist = m["history"].get(req.creatorId)
    if hist:
        ratio = max(hist["performanceRatio"], 1e-3)
        hist = hist | {"score": round(100 * min(1.0, max(0.0, .5 + .5 * math.log2(ratio))), 1)}
    result["history"] = hist

    # How much to trust these numbers: more weeks of data → more confidence.
    weeks = features["weeks_of_data"]
    confidence = min(98.0, 55 + 1.65 * weeks) - {"LOW": 0, "MEDIUM": 6, "HIGH": 15}[
        result["risk"]["level"]]
    result["confidence"] = round(confidence, 1)
    return {"creatorId": req.creatorId} | result


@app.post("/ml/match", dependencies=[Depends(check_key)])
def match_creators(req: MatchRequest):
    """Weighted 0-100 match score with breakdown, ranked."""
    m = models()
    campaign = req.campaign.model_dump()
    creators = [_creator_dict(c) for c in req.creators]
    return match(campaign, creators, m["history"], limit=req.limit,
                 exclude_high_risk=req.excludeHighRisk)


@app.post("/ml/predict", dependencies=[Depends(check_key)])
def predict(req: PredictRequest):
    """Predicted reach / engagement / clicks / conversions as ranges + confidence."""
    m = models()
    campaign = req.campaign.model_dump()
    rows, ctx, ids = [], [], []
    for c in req.creators:
        cd = _creator_dict(c)
        platform = next((p for p in cd["platforms"] if p["platform"] == campaign["platform"]), None)
        if platform is None:
            continue
        history = m["history"].get(c.creatorId)
        comp = components(campaign, cd, platform, history)
        intel = cd["intelligence"]
        rows.append(feature_row(campaign, platform, intel, comp["facts"]))
        ctx.append({"weeksOfData": c.weeksOfData, "hasHistory": bool(history),
                    "riskLevel": intel.get("riskLevel", "MEDIUM")})
        ids.append(c.creatorId)
    if not rows:
        return {"predictions": []}
    preds = m["pred"].predict(rows, ctx)
    return {
        "modelVersion": m["pred"].version,
        "predictions": [{"creatorId": i} | p for i, p in zip(ids, preds)],
    }


@app.post("/ml/reload", dependencies=[Depends(check_key)])
def reload_models():
    """Reload model files after retraining, without restarting the service."""
    load_models()
    return health()
