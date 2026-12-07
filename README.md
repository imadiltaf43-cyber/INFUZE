# INFUZE

AI-Powered Business–Influencer Optimization and Collaboration Platform.
Final Year Project, COMSATS University Islamabad, Wah Campus (CS department).
Team: Syed Imad Iltaf and Subhan Afridi. Supervisor: Dr. Faisal Shafique Butt.

Businesses create campaigns. The system analyses creators, then matches and ranks them for each
campaign. It predicts how each creator will perform and explains why they fit. After the
campaign, it rates each creator against that prediction.

## Architecture

```
Flutter app (infuze/) ──► Node.js + Express API (Backend/, /api/v1) ──► PostgreSQL (Supabase)
                                      │
                                      ├──► ML service (ml-service/, FastAPI: Isolation Forest,
                                      │     K-Means, XGBoost, rating)
                                      ├──► OpenAI (optional: auto-fill, explanations, niche)
                                      └──► YouTube Data API v3 / Instagram Graph API
```

The app talks only to the Node API. Only the API talks to the database, the ML service,
OpenAI and the social platforms.

| Folder | What it holds |
|---|---|
| `infuze/` | Flutter app (Android + iOS). Business and Creator roles |
| `Backend/` | REST API, JWT auth, role checks, scripts (`migrate`, `smoke`, `analyze-all`) |
| `ml-service/` | Creator intelligence, matching, performance prediction, campaign rating |
| `db/` | SQL migrations (`migrations/001–007`), shared catalog, demo-data generator (`seed.py`) |
| `docs/ui/` | Approved screen designs |

## What works today (7th-semester scope)

1. **Authentication.** Register with a role, log in, Google sign-in. Five failed logins lock the
   account for 15 minutes.
2. **Creator onboarding (UC-04).** The creator pastes a profile link. The API fetches the data
   itself (YouTube, or an Instagram Business/Creator account) and detects the niche. TikTok and
   private accounts upload their analytics instead.
3. **Creator Intelligence (UC-05).** Features, anomaly detection (Isolation Forest), segments
   (K-Means: High Reach, High Engagement, Rising Creator, Best Value) and scores.
4. **Create Campaign (UC-06).** Includes AI auto-fill and a requirement profile.
5. **Get AI Creator Recommendations (UC-07).** Eight weighted factors, including XGBoost
   predicted performance. The top 3–5 creators get predicted reach, engagement, clicks and
   conversions plus an explanation of each match. The business can shortlist creators. A
   campaign overview screen shows each campaign's lifecycle.
6. **Review Campaign Performance (UC-14).** The business records final results, which are stored
   as performance snapshots. Each creator is rated against their prediction, and that rating
   feeds their long-term score.

Optimization, marketplace, proposals, the collaboration workspace and live monitoring come
later. In the app their buttons show "coming soon".

## How to run (Windows)

1. **Environment.** Copy `Backend/.env.example` to `Backend/.env` and fill it in. Never commit
   `.env`.
2. **Database.** Apply the migrations:
   ```
   cd Backend
   npm install
   npm run migrate
   ```
3. **ML service.** Set it up once, then start it:
   ```
   cd ml-service
   python -m venv .venv
   .venv\Scripts\python -m pip install -r requirements.txt -r ..\db\requirements.txt
   .venv\Scripts\python -m uvicorn app.main:app --reload --reload-dir app --port 8000
   ```
4. **Demo data and models.** Run these in order, and repeat all three after any re-seed:
   ```
   ml-service\.venv\Scripts\python db\seed.py          (from the repo root)
   cd ml-service && .venv\Scripts\python -m app.train
   cd Backend && npm run analyze-all                   (needs the ML service running)
   ```
5. **API.** Start it with `cd Backend && npm run dev`.
6. **App.** Run `cd infuze && flutter pub get && flutter run`.
   - The Android emulator uses `http://10.0.2.2:3000` by default.
   - On a phone, pass `--dart-define-from-file=config/phone.json`.

## Tests

- `cd Backend && npm run smoke` runs the full flow end to end against the running API and ML
  service.
- `cd Backend && npm run test:platform` checks YouTube/Instagram parsing and niche detection
  offline.
- `cd infuze && flutter analyze && flutter test` checks and tests the app.
- `ml-service/notebooks/ml_models_walkthrough.ipynb` runs each ML model on its own (Isolation
  Forest, K-Means, scores, XGBoost, matching, rating), with charts. Install the notebook
  packages once with `.venv\Scripts\python -m pip install -r requirements-notebook.txt`, then
  open it in VS Code or run `.venv\Scripts\python -m jupyter notebook` from `ml-service/`.

## Demo logins

Seeded creators sign in with their `@seed.infuze.pk` email and the password `InfuzeDemo#2026`.
To try the business side, register a new business account in the app.
