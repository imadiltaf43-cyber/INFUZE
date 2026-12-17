-- 008: Account recovery (SFR-003, User.resetPassword(email)).
-- The reset code emailed to the user is stored only as an HMAC hash, valid for 15 minutes and
-- for at most 5 wrong guesses. password_changed_at signs out every session (JWT) issued before
-- the last password change.

alter table users
  add column if not exists reset_code_hash     text,
  add column if not exists reset_expires_at    timestamptz,
  add column if not exists reset_attempts      integer not null default 0,
  add column if not exists password_changed_at timestamptz;
