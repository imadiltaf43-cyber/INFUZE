-- 007: performance_snapshots (SRDS ERD / class PerformanceSnapshot).
-- Campaign metrics per creator over time. Live monitoring (Module 7, later) will add
-- 'periodic' snapshots every 30 minutes; today the business records a 'final' snapshot with
-- the end-of-campaign results, which evaluateCampaign() reads with getLatest() (UC-14).

create table if not exists performance_snapshots (
  id                     uuid primary key default gen_random_uuid(),
  campaign_id            uuid not null references campaigns(id) on delete cascade,
  creator_id             uuid not null references creator_profiles(id) on delete cascade,
  captured_at            timestamptz not null default now(),
  kind                   text not null default 'periodic' check (kind in ('periodic', 'final')),
  reach                  integer check (reach >= 0),
  impressions            integer check (impressions >= 0),
  likes                  integer check (likes >= 0),
  comments               integer check (comments >= 0),
  shares                 integer check (shares >= 0),
  engagement             integer check (engagement >= 0), -- total interactions when no split is known
  clicks                 integer check (clicks >= 0),
  conversions            integer check (conversions >= 0),
  deliverables_delivered integer check (deliverables_delivered >= 0), -- final snapshot only
  days_late              integer check (days_late >= 0),             -- final snapshot only
  payout                 numeric(12, 2) check (payout >= 0),          -- final snapshot only
  data_source            text not null default 'manual' check (data_source in ('manual', 'api'))
);

create index if not exists performance_snapshots_campaign_idx
  on performance_snapshots (campaign_id, creator_id, captured_at desc);
