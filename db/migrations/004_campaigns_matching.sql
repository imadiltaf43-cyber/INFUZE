-- 004: Campaigns, AI matching, predictions and shortlists (Module 3), aligned with the SRDS ERD
--   Campaign(campaignId, businessId, name, objective, budget, startDate, endDate, targetAudience,
--            niche, platform, creatorCount, optimizationGoal, status)
--   CreatorMatch(matchId, campaignId, creatorId, matchScore, rank, scoreBreakdown, explanation)
--   PerformancePrediction(predictionId, matchId, expectedReach, expectedEngagement,
--                         expectedClicks, expectedConversions, confidence)
--   Shortlist(shortlistId, campaignId, createdAt) CONTAINS creators -> shortlist_creators
-- Extra columns beyond the ERD are marked (+).

create table campaigns (
  id                  uuid primary key default gen_random_uuid(),
  business_id         uuid not null references business_profiles(id) on delete cascade,
  name                text not null,
  product             text,                                   -- (+) product / hero SKU
  description         text,                                   -- (+) free-text brief
  objective           text not null check (objective in
                        ('CONVERSIONS', 'AWARENESS', 'REACH', 'ENGAGEMENT', 'TRAFFIC', 'APP_INSTALLS')),
  budget              numeric(14, 2) not null check (budget > 0),
  start_date          date not null,
  end_date            date not null,
  target_audience     jsonb not null,                         -- { ageMin, ageMax }
  target_cities       text[] not null default '{}',           -- (+) empty = all of Pakistan
  niche               text not null,                          -- primary niche
  niches              text[] not null,                        -- (+) all preferred niches
  platform            text not null check (platform in ('instagram', 'tiktok', 'youtube')),
  deliverables        jsonb not null,                         -- (+) { "REEL": 2, "STORY": 3 }
  creator_count       integer not null check (creator_count between 1 and 20),
  optimization_goal   text not null check (optimization_goal in
                        ('MAX_CONVERSIONS', 'MAX_REACH', 'MAX_ENGAGEMENT')),
  status              text not null default 'DRAFT' check (status in ('DRAFT', 'ACTIVE', 'LIVE', 'COMPLETED')),
  requirement_profile jsonb,                                  -- (+) generateRequirementProfile()
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  check (end_date >= start_date)
);
create index campaigns_business_idx on campaigns (business_id, created_at desc);

create table creator_matches (
  id                 uuid primary key default gen_random_uuid(),
  campaign_id        uuid not null references campaigns(id) on delete cascade,
  creator_id         uuid not null references creator_profiles(id) on delete cascade,
  match_score        numeric(5, 2) not null check (match_score between 0 and 100),
  rank               integer not null,
  score_breakdown    jsonb not null,                -- components, facts, strengths, concerns
  explanation        text,
  explanation_source text check (explanation_source in ('openai', 'template')),   -- (+)
  created_at         timestamptz not null default now(),
  unique (campaign_id, creator_id)
);
create index creator_matches_campaign_idx on creator_matches (campaign_id, rank);

create table performance_predictions (
  id                   uuid primary key default gen_random_uuid(),
  match_id             uuid not null unique references creator_matches(id) on delete cascade,
  expected_reach       integer not null,
  expected_engagement  integer not null,
  expected_clicks      integer not null,
  expected_conversions integer not null,
  ranges               jsonb not null,     -- (+) { reach: {low, high}, ... }
  confidence           numeric(5, 2) not null check (confidence between 0 and 100),
  model_version        text,               -- (+)
  created_at           timestamptz not null default now()
);

create table shortlists (
  id          uuid primary key default gen_random_uuid(),
  campaign_id uuid not null unique references campaigns(id) on delete cascade,
  created_at  timestamptz not null default now()
);

create table shortlist_creators (
  shortlist_id uuid not null references shortlists(id) on delete cascade,
  creator_id   uuid not null references creator_profiles(id) on delete cascade,
  match_id     uuid references creator_matches(id) on delete set null,
  added_at     timestamptz not null default now(),
  primary key (shortlist_id, creator_id)
);
