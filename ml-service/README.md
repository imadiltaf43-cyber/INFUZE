# INFUZE ML service

FastAPI service called only by the Node API.

| Endpoint | Purpose |
|---|---|
| `POST /ml/analyze-creator` | Feature engineering, Isolation Forest risk, K-Means segment, component + overall scores |
| `POST /ml/match` | Weighted 0–100 match score per creator with a 7-factor breakdown, ranked |
| `POST /ml/predict` | Reach / engagement / clicks / conversions as low–expected–high ranges + confidence |
| `POST /ml/reload` | Reload model files after retraining |
| `GET /health` | Service and model status |

## Setup (Windows)

```
cd ml-service
python -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt -r ..\db\requirements.txt
```

## Data → models → analysis

```
# 1. Generate demo creators, metrics and past campaigns (DB + data/*.csv)
.venv\Scripts\python ..\db\seed.py

# 2. Train all models; evaluation reports go to notebooks/
.venv\Scripts\python -m app.train

# 3. Start the service
.venv\Scripts\python -m uvicorn app.main:app --port 8000

# 4. Store Creator Intelligence for every creator (from Backend/)
npm run analyze-all
```

Re-run steps 2–4 after every re-seed: creator IDs change, and the prediction model's
creator history is keyed by ID.

## Files

- `app/features.py` — feature engineering (shared by training and the API)
- `app/intelligence.py` — Isolation Forest, rule signals, K-Means, scores
- `app/matching.py` — match score and breakdown
- `app/prediction.py` — XGBoost quantile models
- `app/train.py` — training + evaluation
- `data/` — generated dataset (`creators.csv` holds the hidden `is_fake` label used only for evaluation)
- `models/` — trained models
- `notebooks/` — evaluation results (`*_evaluation.md` / `.json`)
