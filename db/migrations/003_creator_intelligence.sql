-- 003: Creator data and intelligence (Module 2), aligned with the SRDS ERD
--   SocialProfile(profileId, creatorId, platform, profileUrl, handle, dataSource, lastSynced)
--   CreatorMetric(metricId, profileId, recordedAt, followers, avgReach, avgEngagement, postCount, dataSource)
--   CreatorIntelligence(intelligenceId, creatorId, audienceQuality, engagementReliability,
--                       reachReliability, growthStability, riskLevel, segment, overallScore, updatedAt)
-- Extra columns beyond the ERD are marked (+).

create table social_profiles (
  id          uuid primary key default gen_random_uuid(),
  creator_id  uuid not null references creator_profiles(id) on delete cascade,
  platform    text not null check (platform in ('instagram', 'tiktok', 'youtube')),
  profile_url text not null,
  handle      text not null,
  data_source text not null default 'manual' check (data_source in ('api', 'manual', 'seed')),
  -- (+) audience breakdown reported by the platform: age bands, gender split, top cities,
  --     share of audience in Pakistan. Used by matching (audience/location fit).
  audience    jsonb not null default '{}'::jsonb,
  last_synced timestamptz,
  created_at  timestamptz not null default now(),
  unique (platform, handle)
);
create index social_profiles_creator_idx on social_profiles (creator_id);

-- One row per profile per snapshot (weekly for seeded data).
create table creator_metrics (
  id             bigint generated always as identity primary key,
  profile_id     uuid not null references social_profiles(id) on delete cascade,
  recorded_at    date not null,
  followers      integer not null check (followers >= 0),
  avg_reach      integer check (avg_reach >= 0),
  avg_likes      numeric(14, 2) check (avg_likes >= 0),       -- (+) per post
  avg_comments   numeric(14, 2) check (avg_comments >= 0),    -- (+) per post
  avg_engagement numeric(9, 6) check (avg_engagement >= 0),   -- (likes + comments) / followers
  post_count     integer check (post_count >= 0),             -- posts in the period
  data_source    text not null default 'manual' check (data_source in ('api', 'manual', 'seed')),
  unique (profile_id, recorded_at)
);

create table creator_intelligence (
  id                     uuid primary key default gen_random_uuid(),
  creator_id             uuid not null unique references creator_profiles(id) on delete cascade,
  audience_quality       numeric(5, 2) not null check (audience_quality between 0 and 100),
  engagement_reliability numeric(5, 2) not null check (engagement_reliability between 0 and 100),
  reach_reliability      numeric(5, 2) not null check (reach_reliability between 0 and 100),
  growth_stability       numeric(5, 2) not null check (growth_stability between 0 and 100),
  risk_level             text not null check (risk_level in ('LOW', 'MEDIUM', 'HIGH')),
  anomaly_score          numeric(6, 4),          -- (+) Isolation Forest score, higher = more unusual
  risk_signals           jsonb not null default '[]'::jsonb, -- (+) human-readable reasons
  segment                text not null,
  overall_score          numeric(5, 2) not null check (overall_score between 0 and 100),
  features               jsonb not null default '{}'::jsonb, -- (+) engineered features used
  model_version          text,                   -- (+)
  updated_at             timestamptz not null default now()
);
create index creator_intelligence_segment_idx on creator_intelligence (segment);
