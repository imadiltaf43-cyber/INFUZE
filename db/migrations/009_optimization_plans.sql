-- 009: optimization_plans (SRDS ERD / class OptimizationPlan, UC-08 Optimize Creator Combination).
-- One row per optimization run that found a plan. ERD columns: goal, budget_limit, risk_limit,
-- total_cost, expected_reach, expected_conversions. `result` keeps the full solver output
-- (every candidate with cost, contribution or the reason it was left out, totals, constraints).
-- Lifecycle: PROPOSED → ACCEPTED (acceptPlan) ; an older plan becomes SUPERSEDED.

create table if not exists optimization_plans (
  id                   uuid primary key default gen_random_uuid(),
  campaign_id          uuid not null references campaigns(id) on delete cascade,
  goal                 text not null check (goal in
                         ('MAX_REACH', 'MAX_CONVERSIONS', 'MAX_ENGAGEMENT', 'BALANCED')),
  budget_limit         numeric not null check (budget_limit > 0),
  risk_limit           text not null check (risk_limit in ('LOW', 'MEDIUM')),
  creator_count        integer not null check (creator_count between 1 and 20),
  candidate_source     text not null check (candidate_source in ('shortlist', 'recommendations')),
  total_cost           numeric not null,
  expected_reach       jsonb not null,  -- {low, expected, high}, de-duplicated (unique) reach
  expected_conversions jsonb not null,  -- {low, expected, high}
  selected_creator_ids uuid[] not null,
  result               jsonb not null,
  status               text not null default 'PROPOSED'
                         check (status in ('PROPOSED', 'ACCEPTED', 'SUPERSEDED')),
  created_at           timestamptz not null default now(),
  accepted_at          timestamptz
);

create index if not exists optimization_plans_campaign_idx
  on optimization_plans (campaign_id, created_at desc);

-- At most one accepted plan per campaign.
create unique index if not exists optimization_plans_one_accepted
  on optimization_plans (campaign_id) where status = 'ACCEPTED';
