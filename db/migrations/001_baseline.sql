-- 001: baseline — the schema as it existed in Supabase before migrations were tracked
-- (created by hand during Module 1). Safe to run on that database: everything is IF NOT EXISTS.

create table if not exists users (
  id            uuid primary key default gen_random_uuid(),
  email         text not null unique,
  password_hash text,
  full_name     text,
  role          text not null check (role in ('business', 'creator')),
  created_at    timestamptz not null default now(),
  auth_provider text not null default 'password' check (auth_provider in ('password', 'google')),
  google_sub    text unique
);

-- Early drafts of the profile tables; replaced in 002/003.
create table if not exists business_profiles (
  user_id      uuid primary key references users(id) on delete cascade,
  company_name text,
  industry     text,
  city         text,
  created_at   timestamptz not null default now()
);

create table if not exists creator_profiles (
  user_id        uuid primary key references users(id) on delete cascade,
  niche          text,
  city           text,
  price_per_post numeric,
  bio            text,
  created_at     timestamptz not null default now()
);

create table if not exists social_profiles (
  id          uuid primary key default gen_random_uuid(),
  creator_id  uuid not null references creator_profiles(user_id) on delete cascade,
  platform    text not null,
  profile_url text not null,
  created_at  timestamptz not null default now()
);

create table if not exists creator_metrics (
  id                uuid primary key default gen_random_uuid(),
  social_profile_id uuid not null references social_profiles(id) on delete cascade,
  observed_on       date not null,
  followers         integer,
  avg_likes         numeric,
  avg_comments      numeric,
  avg_reach         numeric,
  data_source       text not null,
  created_at        timestamptz not null default now()
);
