-- 005: Platform data retrieval (UC-04 Retrieve Creator Data), niche detection and
--      post-campaign performance ratings (UC-14, SFR-035..038), aligned with the SRDS ERD:
--   PerformanceRating(ratingId, campaignId, creatorId, overallScore, classification,
--                     campaignPerformance, reachReliability, engagementQuality,
--                     deliveryReliability, verdict)
-- Extra columns beyond the ERD are marked (+).

-- What the platform API returned for each linked profile (+).
alter table social_profiles
  add column display_name    text,
  add column bio             text,
  add column avatar_url      text,
  add column profile_stats   jsonb not null default '{}'::jsonb,
  -- fetch outcome: ok | unavailable (creator must upload analytics) | error (try again later)
  add column fetch_status    text check (fetch_status in ('ok', 'unavailable', 'error')),
  add column fetch_message   text,
  add column detected_niche  text,
  add column niche_confidence numeric(4, 3),
  add column niche_source    text check (niche_source in ('openai', 'keywords'));

-- Whether the creator's niche was picked by them or detected from their content (+).
alter table creator_profiles
  add column niche_source text not null default 'manual'
    check (niche_source in ('manual', 'detected'));

-- Post-level observations from the platform API (blueprint: creator_posts) (+).
create table creator_posts (
  id           bigint generated always as identity primary key,
  profile_id   uuid not null references social_profiles(id) on delete cascade,
  external_id  text not null,
  published_at timestamptz not null,
  media_type   text,
  caption      text,
  likes        integer check (likes >= 0),
  comments     integer check (comments >= 0),
  views        bigint check (views >= 0),
  fetched_at   timestamptz not null default now(),
  unique (profile_id, external_id)
);
create index creator_posts_profile_idx on creator_posts (profile_id, published_at desc);

-- Final campaign evaluation (SFR-037) (+).
alter table campaigns
  add column evaluation   jsonb,
  add column completed_at timestamptz;

-- One rating per creator per completed campaign.
-- Seeded history has no row in `campaigns` (those brands are not app users), so the campaign
-- is identified by campaign_ref and campaign_id is only set for campaigns run in the app.
create table performance_ratings (
  id                     uuid primary key default gen_random_uuid(),
  campaign_id            uuid references campaigns(id) on delete cascade,
  campaign_ref           text not null,                      -- (+) campaign id or seed id
  creator_id             uuid not null references creator_profiles(id) on delete cascade,
  campaign_name          text not null,                      -- (+)
  brand_name             text,                               -- (+)
  platform               text not null,                      -- (+)
  objective              text not null,                      -- (+)
  deliverables           jsonb not null default '{}'::jsonb, -- (+)
  payout                 numeric(14, 2),                     -- (+)
  ended_on               date not null,                      -- (+)
  predicted              jsonb not null,                     -- (+) ranges before the campaign
  actual                 jsonb not null,                     -- (+) final metrics
  overall_score          numeric(5, 2) not null check (overall_score between 0 and 100),
  classification         text not null check (classification in ('Excellent', 'Good', 'Average', 'Poor')),
  campaign_performance   numeric(5, 2),
  reach_reliability      numeric(5, 2),
  engagement_quality     numeric(5, 2),
  conversion_performance numeric(5, 2),                      -- (+)
  delivery_reliability   numeric(5, 2),
  deadline_reliability   numeric(5, 2),                      -- (+)
  expectation            text not null check (expectation in ('ABOVE', 'ON', 'BELOW')), -- (+)
  performance_ratio      numeric(8, 4) not null,             -- (+) actual / expected, primary metric
  verdict                text not null,
  partial_data           boolean not null default false,     -- (+)
  data_source            text not null check (data_source in ('seed', 'campaign')), -- (+)
  model_version          text,                               -- (+)
  created_at             timestamptz not null default now(),
  unique (campaign_ref, creator_id)
);
create index performance_ratings_creator_idx on performance_ratings (creator_id, ended_on desc);
