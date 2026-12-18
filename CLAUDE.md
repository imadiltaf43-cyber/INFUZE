# Infuze — project instructions for Claude Code

## What this project is
INFUZE: AI-Powered Business–Influencer Optimization and Collaboration Platform.
Final Year Project, COMSATS University Islamabad, Wah Campus (CS dept).
Team: Syed Imad Iltaf (modules 2, 3, 4, 7) and Subhan Afridi (modules 1, 5, 6).
Supervisor: Dr. Faisal Shafique Butt.

Businesses create campaigns; the system analyzes creators, matches and ranks them,
predicts campaign performance, optimizes a multi-creator selection under budget,
supports proposals → agreement → content approval, monitors live campaigns and
rates creators after the campaign.

## Stack
- `infuze/` — Flutter (Android + iOS). Two roles: Business and Creator.
- `Backend/` — Node.js + Express REST API (`/api/v1/...`), JWT auth, role middleware.
- `ml-service/` — Python + FastAPI (scikit-learn Isolation Forest + K-Means, XGBoost, PuLP ILP).
- Database — PostgreSQL on Supabase. Migrations in `db/migrations/` (numbered SQL files).
- OpenAI — called only from the Node API (requirement auto-fill, explanations, deal insight).
- Social platform APIs — Instagram, TikTok, YouTube (manual analytics upload as fallback).

The Flutter app talks ONLY to the Node API. Only the Node API talks to Supabase,
the ML service, OpenAI and social APIs.

## Modules
1. Authentication & Access Management — DONE
2. Creator Intelligence (onboarding, metrics, features, anomaly detection, segments, scores)
3. AI Campaign Matching & Performance Prediction (+ LLM explanations)
4. Multi-Creator Campaign Optimization (ILP)
5. Intelligent Creator Marketplace (search, compare, what-if, shortlist)
6. Smart Collaboration (proposals, negotiation, agreement, workspace, deliverables, revisions)
7. Live & Post-Campaign Intelligence (30-min snapshots, campaign health, reallocation, ratings)

## Current status
- Authentication: register with role selection, login, Google sign-in. No email verification.
- Password reset (SFR-003, migration 008): "Recover access" → Forgot Password screen
  (Request → Sent → Update). POST /auth/forgot-password emails a 6-digit code (HMAC-hashed in
  `users.reset_code_hash`, 15 min, 5 wrong tries, 60 s resend cooldown; same reply for unknown
  emails) → /auth/verify-reset-code → /auth/reset-password. `password_changed_at` makes
  `requireAuth` reject older JWTs (SESSION_EXPIRED). Email over SMTP (`services/email.js`,
  SMTP_* in .env); without SMTP_HOST the email is printed in the API console.
- Change password (SFR-004): Profile → "Change Password" bottom sheet → PUT /auth/password
  { currentPassword, newPassword }. Wrong current passwords count towards the login lockout;
  returns a new token (other sessions end). Google-only accounts (`hasPassword: false`) are told to
  use "Recover access". Shared `PasswordStrengthMeter` / `PasswordMatchLine` in shared/widgets.
  Run `npm run smoke` with `SMTP_HOST=` on the API so the test does not send real emails.
- Module 4 Optimization (UC-08, SFR-017/018/023, migration 009 `optimization_plans`): Campaign Overview
  "Optimize Creator Combination" or Shortlist "Optimize Shortlist" → Optimizer screen
  (docs/ui/04_multi_creator_campaign_optimizer). POST /campaigns/:id/optimize { goal, budget, creatorCount,
  riskLimit LOW|MEDIUM, source shortlist|recommendations } → ML `/ml/optimize` (`ml-service/app/optimization.py`,
  PuLP 2.9 + CBC; PuLP 3+ drops the bundled solver): binary x_i per creator, Σcost ≤ budget, Σx = count,
  risk filter, goal = XGBoost expected reach/conversions/engagement or BALANCED, pairwise audience-overlap
  penalty (y_ij ≥ x_i + x_j − 1) → unique reach. Infeasible → { feasible: false, message, suggestions[] }
  with one-tap changes. savePlan (older PROPOSED → SUPERSEDED); POST /plans/:planId/accept → ACCEPTED and
  the selected creators join the shortlist; campaign JSON has `planStatus` (stepper: Optimize done).
  Goals: Reach / Conversions / Engagement / Balanced (design's "ROI" not built). Checks:
  `ml-service: .venvScriptspython -m tests.test_optimization` (ILP = brute force on random problems).
- Design system is in `infuze/lib/core/theme/` and shared widgets in `infuze/lib/shared/widgets/`.
- Built for the 7th-semester use case: migrations 001–007; profiles (GET/PUT /profile/business|creator);
  role-based homes; generated demo data (db/seed.py); ml-service (analyze-creator, match, predict);
  Creator Intelligence screen; Create Campaign (+ AI auto-fill); AI Recommendations, Match Detail, Shortlist.
- UC-04 Link Social Profile: the creator only pastes a profile link (validateUrl + saveProfile). The API then
  fetches the data itself (`socialPlatformApi.js`): YouTube Data API v3 (YOUTUBE_API_KEY) and Instagram
  Graph API Business Discovery (IG_ACCESS_TOKEN + IG_BUSINESS_ACCOUNT_ID; Business/Creator accounts only).
  It stores profile + recent posts (`creator_posts`), writes an `api` metrics snapshot (followers,
  30-day likes/reach/engagement, posts), auto-detects the niche (`nicheDetector.js`: OpenAI, else keywords)
  and re-runs Creator Intelligence. API profiles refresh in the background after 7 days.
  TikTok (no approved API), private/personal accounts or missing keys → upload analytics fallback
  (`manual` snapshot). Under 4 weekly snapshots the ML uses population medians (`limitedHistory`).
  Niche is optional in the creator profile; a niche the creator picks is `manual` and never overwritten
  by a background refresh.
- Module 7 rating (UC-14), built early at the user's request: the business records final results
  (POST /campaigns/:id/results) → ML `/ml/evaluate-campaign` rates each creator against its prediction
  (`ml-service/app/rating.py`) → `performance_ratings`, campaign COMPLETED with an evaluation → each
  creator's long-term score (recency-weighted) updates in Creator Intelligence and is used by matching.
  Seeded past campaigns are rated too (analyze-all). Screens: Record Results, Campaign Report,
  Performance History (creator home + match detail). Live monitoring is still not built.
- Final results are stored as `performance_snapshots` (kind `final`, `saveSnapshot()` / `getLatest()`);
  live monitoring will add `periodic` ones. Creators open their own campaign report from Performance History.
- Matching has 8 factors: niche, audience, location, engagement, budget, reliability, history and
  `performance` (XGBoost predicted primary metric + value per rupee). Recommendations show the top 3–5
  (`creatorCount`), the rest under "Other Suitable Creators".
- Segments (SFR-010): High Reach, High Engagement, Rising Creator, Best Value (fallback Steady Performer).
  Businesses get a summarised risk level only (no anomaly score / signals).
- Campaign Overview screen (campaign taps open it): lifecycle stepper, requirement profile, actions per stage.
- Login lockout: 5 failed attempts → 429 for 15 minutes (in memory).
- `npm run smoke` (Backend) checks the whole flow end to end, including UC-04 and UC-14;
  `npm run test:platform` checks the YouTube/Instagram parsing and niche detection offline.
- OpenAI is optional: without OPENAI_API_KEY, auto-fill uses keyword rules and explanations use templates.
- Shared value lists (niches, cities, objectives, …) live in `db/catalog.json` (API, seed and ML read it).

## Current goal: 8th semester — the remaining modules, one vertical slice at a time
The 7th-semester 30% slice (recommendations + shortlist, social data, ratings) was shown at the internal viva.
Done since: password reset, change password, Module 4 optimization. Next, in the order agreed with the
user: Module 6 collaboration (proposals → agreement → workspace → deliverables), Module 7 live
monitoring, Module 5 marketplace, notifications. Build only what the user asks for next.
Bottom-nav tabs and screen buttons that lead to those features show a "coming soon" placeholder.

## Database (23 tables, from the SRDS ERD)
users, business_profiles, creator_profiles, notifications, social_profiles, creator_metrics,
creator_intelligence, campaigns, optimization_plans, campaign_health, creator_matches,
performance_predictions, shortlists, performance_snapshots, performance_ratings, proposals,
negotiation_offers, agreements, workspaces, messages, deliverables, content_submissions,
revision_requests.
Campaign status values: DRAFT, MATCHING (recommendations ready, UC-07), ACTIVE, LIVE, COMPLETED.

## Conventions
- Class and method names follow the SRDS class diagram, e.g. `createCampaign()`,
  `requestRecommendations()`, `generateRequirementProfile()`, `matchCreators()`,
  `predictPerformance()`, `optimizeCampaign()`, `optimizeCombination()`, `acceptPlan()`,
  `sendProposal()`, `confirm()`, `activate()`, `submit()`, `approve()`, `requestRevision()`,
  `markPublished()`, `fetchCampaignMetrics()`, `assessCampaignHealth()`, `evaluateCampaign()`,
  `updateScores()`. Keep code consistent with the SRDS use cases, class and sequence diagrams.
- Build one vertical slice at a time: migration → API endpoint → ML call (if any) → Flutter screen → test.
- Errors from the API: `{ "error": { "code": "...", "message": "..." } }`.
- Every protected route: JWT middleware, then role check (`business` / `creator`).
- Flutter: feature-first folders under `lib/features/<module>/`; one shared `ApiClient` that adds the token.
  Use the same state-management package that the auth feature already uses.
- Secrets live in `.env` files (never commit them); keep `.env.example` up to date.
- Do not add features outside the frozen scope above.

## UI designs
- The approved UI designs (Google Stitch exports) are in `docs/ui/`, one folder per screen,
  each with `screen.png` (how it must look) and `code.html` (exact colours, spacing, text).
- Always build a Flutter screen FROM its design: match layout, colours, fonts, spacing and text.
  Treat `code.html` as a visual reference only; never embed HTML/WebView in the app.
- All colours, text styles, radii and spacing live in `infuze/lib/core/theme/` (taken from the designs).
  Screens use the theme, never hard-coded hex colours or font sizes.
- Reusable pieces (buttons, cards, inputs, bottom navigation, app bars) go in `infuze/lib/shared/widgets/`.
- Business and Creator each have one consistent bottom navigation bar across all their screens.
- Do not show escrow/payment features in the UI; they are out of scope.

## How to run
- Database: `cd Backend && npm run migrate` (applies `db/migrations/*.sql` once each).
- ML service (Windows): `cd ml-service && python -m venv .venv && .venv\Scripts\python -m pip install -r requirements.txt -r ..\db\requirements.txt`,
  then `.venv\Scripts\python -m uvicorn app.main:app --reload --port 8000`.
- Demo data → models → intelligence (run in order; repeat all three after any re-seed):
  1. `ml-service\.venv\Scripts\python db\seed.py` (from repo root)
  2. `cd ml-service && .venv\Scripts\python -m app.train` (evaluation → `ml-service/notebooks/`)
  3. `cd Backend && npm run analyze-all` (needs the ML service running; rates the seeded past campaigns,
     then analyses every creator. `-- --skip-ratings` only re-analyses)
- Backend: `cd Backend && npm install && npm run dev`
- App: `cd infuze && flutter pub get && flutter run` (emulator uses http://10.0.2.2:3000; override with
  `--dart-define=API_BASE_URL=...`). Tests: `flutter test`.
- Seeded creators can sign in with their `@seed.infuze.pk` email and password `InfuzeDemo#2026`.
