-- 002: Business and Creator profiles, aligned with the SRDS ERD
--   Business(businessId, userId, businessName, industry, location) + website
--   Creator(creatorId, userId, displayName, niche, location) + bio, price_per_post
-- The draft tables from 001 held no rows, so they are recreated.
-- social_profiles / creator_metrics depend on creator_profiles; they are dropped here
-- and rebuilt properly in 003.

drop table if exists creator_metrics;
drop table if exists social_profiles;
drop table if exists creator_profiles;
drop table if exists business_profiles;

create table business_profiles (
  id            uuid primary key default gen_random_uuid(),
  user_id       uuid not null unique references users(id) on delete cascade,
  business_name text not null,
  industry      text,
  location      text,
  website       text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create table creator_profiles (
  id             uuid primary key default gen_random_uuid(),
  user_id        uuid not null unique references users(id) on delete cascade,
  display_name   text,                       -- creators sign up without a name; filled in later
  niche          text,
  location       text,
  bio            text,
  price_per_post numeric(12, 2) check (price_per_post is null or price_per_post >= 0),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

create index creator_profiles_niche_idx on creator_profiles (niche);

-- Every existing account gets its matching profile row (SRDS UC-01 step 5).
insert into business_profiles (user_id, business_name)
select id, coalesce(nullif(full_name, ''), split_part(email, '@', 1))
from users where role = 'business'
on conflict (user_id) do nothing;

insert into creator_profiles (user_id, display_name)
select id, nullif(full_name, '')
from users where role = 'creator'
on conflict (user_id) do nothing;
