const crypto = require('crypto');
const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { z } = require('zod');
const { OAuth2Client } = require('google-auth-library');
const pool = require('../db');
const { requireAuth, notePasswordChanged } = require('../middleware/auth');
const { fail, validate } = require('../lib/http');
const { createProfileFor } = require('../services/profiles');
const { sendPasswordResetCode } = require('../services/email');

const router = express.Router();
const googleClient = new OAuth2Client();

// Business accounts must give an organization name. Creators only need email + password
// (their name is collected later in the profile step).
const registerSchema = z
  .object({
    fullName: z.string().trim().optional(),
    email: z.string().trim().email('Enter a valid email address'),
    password: z.string().min(12, 'Password must be at least 12 characters'),
    role: z.enum(['business', 'creator']),
  })
  .refine((d) => d.role !== 'business' || (d.fullName && d.fullName.length >= 2), {
    message: 'Organization name is required for businesses',
    path: ['fullName'],
  });

const loginSchema = z.object({
  email: z.string().trim().email('Enter a valid email address'),
  password: z.string().min(1, 'Enter your password'),
});

const googleSchema = z.object({
  idToken: z.string().min(10),
  mode: z.enum(['signup', 'signin']),
  role: z.enum(['business', 'creator']).optional(),
});

function makeToken(user) {
  return jwt.sign({ id: user.id, role: user.role }, process.env.JWT_SECRET, { expiresIn: '7d' });
}

function publicUser(u) {
  return {
    id: u.id,
    email: u.email,
    fullName: u.full_name || '',
    role: u.role,
    hasPassword: Boolean(u.password_hash), // false for Google-only accounts
    passwordChangedAt: u.password_changed_at || null,
  };
}

/** Inserts the user and their matching Business/Creator profile in one transaction. */
async function createAccount(columns, values) {
  const client = await pool.connect();
  try {
    await client.query('begin');
    const placeholders = values.map((_, i) => `$${i + 1}`).join(', ');
    const result = await client.query(
      `insert into users (${columns.join(', ')}) values (${placeholders}) returning *`,
      values
    );
    const user = result.rows[0];
    await createProfileFor(client, user);
    await client.query('commit');
    return user;
  } catch (e) {
    await client.query('rollback');
    throw e;
  } finally {
    client.release();
  }
}

router.post('/register', async (req, res) => {
  const parsed = registerSchema.safeParse(req.body);
  if (!parsed.success) return fail(res, 400, 'VALIDATION', parsed.error.issues[0].message);
  const { fullName, email, password, role } = parsed.data;
  try {
    const existing = await pool.query('select id from users where email = $1', [email.toLowerCase()]);
    if (existing.rows.length) return fail(res, 409, 'EMAIL_TAKEN', 'Email already registered');

    const hash = await bcrypt.hash(password, 10);
    const user = await createAccount(
      ['email', 'password_hash', 'full_name', 'role', 'auth_provider'],
      [email.toLowerCase(), hash, fullName || null, role, 'password']
    );
    res.status(201).json({ user: publicUser(user), token: makeToken(user) });
  } catch (e) {
    console.error(e);
    fail(res, 500, 'SERVER_ERROR', 'Something went wrong');
  }
});

// Login protection (SRDS 4.3.1.6): after MAX_FAILED wrong passwords for an account within
// LOCK_MINUTES, that account's logins are blocked for LOCK_MINUTES. In memory: resets on restart.
const MAX_FAILED = 5;
const LOCK_MINUTES = 15;
const failedLogins = new Map(); // email → { count, first, lockedUntil }

function loginBlocked(email) {
  const f = failedLogins.get(email);
  if (!f) return 0;
  const now = Date.now();
  if (f.lockedUntil && f.lockedUntil > now) return Math.ceil((f.lockedUntil - now) / 60000);
  if (now - f.first > LOCK_MINUTES * 60000) failedLogins.delete(email);
  return 0;
}

function recordFailedLogin(email) {
  const now = Date.now();
  if (failedLogins.size > 10000) { // drop expired entries so unknown emails cannot grow it forever
    for (const [k, v] of failedLogins) {
      if (now - v.first > LOCK_MINUTES * 60000 && !(v.lockedUntil > now)) failedLogins.delete(k);
    }
  }
  const f = failedLogins.get(email);
  const entry = !f || now - f.first > LOCK_MINUTES * 60000 ? { count: 0, first: now } : f;
  entry.count += 1;
  if (entry.count >= MAX_FAILED) entry.lockedUntil = now + LOCK_MINUTES * 60000;
  failedLogins.set(email, entry);
}

router.post('/login', async (req, res) => {
  const parsed = loginSchema.safeParse(req.body);
  if (!parsed.success) return fail(res, 400, 'VALIDATION', parsed.error.issues[0].message);
  const { email, password } = parsed.data;
  const key = email.toLowerCase();
  const minutes = loginBlocked(key);
  if (minutes) {
    return fail(res, 429, 'TOO_MANY_ATTEMPTS',
      `Too many failed sign-in attempts. Try again in ${minutes} minute${minutes === 1 ? '' : 's'}.`);
  }
  try {
    const result = await pool.query('select * from users where email = $1', [email.toLowerCase()]);
    const user = result.rows[0];
    if (user && !user.password_hash) {
      return fail(res, 401, 'USE_GOOGLE', 'This account uses Google sign-in. Tap "Sign in with Google".');
    }
    if (!user || !(await bcrypt.compare(password, user.password_hash))) {
      recordFailedLogin(key);
      return fail(res, 401, 'BAD_LOGIN', 'Wrong email or password');
    }
    failedLogins.delete(key);
    res.json({ user: publicUser(user), token: makeToken(user) });
  } catch (e) {
    console.error(e);
    fail(res, 500, 'SERVER_ERROR', 'Something went wrong');
  }
});

// Google sign up / sign in. The app sends the Google ID token; we verify it with Google,
// then create or find the user and return OUR OWN login token.
router.post('/google', async (req, res) => {
  const parsed = googleSchema.safeParse(req.body);
  if (!parsed.success) return fail(res, 400, 'VALIDATION', 'Invalid Google sign-in request');
  const { idToken, mode, role } = parsed.data;

  if (!process.env.GOOGLE_CLIENT_ID) {
    return fail(res, 500, 'CONFIG', 'Google sign-in is not configured on the server');
  }

  let payload;
  try {
    const ticket = await googleClient.verifyIdToken({
      idToken,
      audience: process.env.GOOGLE_CLIENT_ID,
    });
    payload = ticket.getPayload();
  } catch (e) {
    console.error('Google token verify failed:', e.message);
    return fail(res, 401, 'BAD_GOOGLE_TOKEN', 'Google sign-in failed. Please try again.');
  }

  if (!payload || !payload.email || !payload.email_verified) {
    return fail(res, 401, 'EMAIL_UNVERIFIED', 'Your Google email is not verified');
  }

  const email = payload.email.toLowerCase();
  try {
    const found = await pool.query(
      'select * from users where google_sub = $1 or email = $2 limit 1',
      [payload.sub, email]
    );
    let user = found.rows[0];

    if (user) {
      // Existing account (password or Google). Link the Google id on first Google login.
      if (!user.google_sub) {
        await pool.query('update users set google_sub = $1 where id = $2', [payload.sub, user.id]);
      }
      return res.json({ user: publicUser(user), token: makeToken(user), isNewUser: false });
    }

    if (mode === 'signin') {
      return fail(res, 404, 'NO_ACCOUNT', 'No account found for this Google email. Please create one first.');
    }
    if (!role) return fail(res, 400, 'ROLE_REQUIRED', 'Choose Business or Creator first');

    user = await createAccount(
      ['email', 'full_name', 'role', 'auth_provider', 'google_sub'],
      [email, role === 'business' ? payload.name || null : null, role, 'google', payload.sub]
    );
    res.status(201).json({ user: publicUser(user), token: makeToken(user), isNewUser: true });
  } catch (e) {
    console.error(e);
    fail(res, 500, 'SERVER_ERROR', 'Something went wrong');
  }
});

// ---- Account recovery (SFR-003, User.resetPassword(email)) ---------------------------------
// 1. POST /forgot-password  { email }                 → emails a 6-digit code (valid 15 min)
// 2. POST /verify-reset-code { email, code }           → checks the code (app moves to step 3)
// 3. POST /reset-password   { email, code, password } → sets the new password and signs out
//                                                        every older session
// The reply to step 1 is the same whether or not the email is registered, so the form cannot be
// used to find out who has an account.
const RESET_MINUTES = 15;
const RESET_MAX_ATTEMPTS = 5;
const RESEND_SECONDS = 60;
const resetRequests = new Map(); // email → last request time (ms), for the resend cooldown

const emailSchema = z.object({ email: z.string().trim().email('Enter a valid email address') });
const codeSchema = emailSchema.extend({
  code: z.string().trim().regex(/^\d{6}$/, 'Enter the 6-digit code from the email'),
});
const resetSchema = codeSchema.extend({
  password: z.string().min(12, 'Password must be at least 12 characters'),
});

function hashResetCode(userId, code) {
  return crypto.createHmac('sha256', process.env.JWT_SECRET).update(`${userId}:${code}`).digest('hex');
}

router.post('/forgot-password', async (req, res) => {
  const body = validate(emailSchema, req.body, res);
  if (!body) return;
  const email = body.email.toLowerCase();

  const now = Date.now();
  const last = resetRequests.get(email);
  if (last && now - last < RESEND_SECONDS * 1000) {
    const wait = Math.ceil((RESEND_SECONDS * 1000 - (now - last)) / 1000);
    return fail(res, 429, 'TOO_SOON', `Please wait ${wait} seconds before asking for another code.`);
  }
  if (resetRequests.size > 10000) {
    for (const [k, t] of resetRequests) if (now - t > RESEND_SECONDS * 1000) resetRequests.delete(k);
  }
  resetRequests.set(email, now);

  const user = (await pool.query('select id, email from users where email = $1', [email])).rows[0];
  if (user) {
    const code = String(crypto.randomInt(0, 1000000)).padStart(6, '0');
    await pool.query(
      `update users set reset_code_hash = $2, reset_attempts = 0,
              reset_expires_at = now() + make_interval(mins => $3) where id = $1`,
      [user.id, hashResetCode(user.id, code), RESET_MINUTES]
    );
    try {
      await sendPasswordResetCode(user.email, code, RESET_MINUTES);
    } catch (e) {
      console.error('[forgot-password] email failed:', e.message);
      resetRequests.delete(email);
      return fail(res, 503, 'EMAIL_FAILED', 'We could not send the email right now. Please try again later.');
    }
  }
  res.json({
    message: `If ${email} has an INFUZE account, a reset code is on its way.`,
    expiresInMinutes: RESET_MINUTES,
    resendAfterSeconds: RESEND_SECONDS,
  });
});

/**
 * Checks the code for this email. Wrong guesses are counted; after RESET_MAX_ATTEMPTS the code
 * is cancelled. Returns the user row, or sends the error and returns null.
 */
async function checkResetCode(res, email, code) {
  const user = (await pool.query(
    `select id, reset_code_hash, reset_attempts, reset_expires_at > now() as valid
       from users where email = $1`, [email])).rows[0];
  if (!user || !user.reset_code_hash || !user.valid) {
    fail(res, 400, 'CODE_EXPIRED', 'This code has expired. Ask for a new one.');
    return null;
  }
  const expected = Buffer.from(user.reset_code_hash, 'hex');
  const given = Buffer.from(hashResetCode(user.id, code), 'hex');
  if (!crypto.timingSafeEqual(expected, given)) {
    const attempts = user.reset_attempts + 1;
    if (attempts >= RESET_MAX_ATTEMPTS) {
      await pool.query(
        'update users set reset_code_hash = null, reset_expires_at = null, reset_attempts = 0 where id = $1',
        [user.id]);
      fail(res, 400, 'CODE_EXPIRED', 'Too many wrong codes. Ask for a new one.');
    } else {
      await pool.query('update users set reset_attempts = $2 where id = $1', [user.id, attempts]);
      const left = RESET_MAX_ATTEMPTS - attempts;
      fail(res, 400, 'BAD_CODE', `That code is not correct. ${left} attempt${left === 1 ? '' : 's'} left.`);
    }
    return null;
  }
  return user;
}

router.post('/verify-reset-code', async (req, res) => {
  const body = validate(codeSchema, req.body, res);
  if (!body) return;
  if (await checkResetCode(res, body.email.toLowerCase(), body.code)) res.json({ valid: true });
});

router.post('/reset-password', async (req, res) => {
  const body = validate(resetSchema, req.body, res);
  if (!body) return;
  const email = body.email.toLowerCase();
  const user = await checkResetCode(res, email, body.code);
  if (!user) return;

  const hash = await bcrypt.hash(body.password, 10);
  // The API's clock, not the database's: token iat values come from this server.
  const changed = new Date();
  await pool.query(
    `update users set password_hash = $2, password_changed_at = $3,
            reset_code_hash = null, reset_expires_at = null, reset_attempts = 0
      where id = $1`, [user.id, hash, changed]);
  notePasswordChanged(user.id, changed);
  failedLogins.delete(email); // a successful reset lifts a login lockout
  res.json({ message: 'Your password has been updated. Sign in with your new password.' });
});

// ---- Change password (SFR-004, User.changePassword(oldPwd, newPwd)) ------------------------
// Signed-in users only. Wrong current passwords count towards the same lockout as sign-in.
// Every other session is signed out; this one gets a fresh token so it stays signed in.
const changePasswordSchema = z.object({
  currentPassword: z.string().min(1, 'Enter your current password'),
  newPassword: z.string().min(12, 'New password must be at least 12 characters'),
});

router.put('/password', requireAuth, async (req, res) => {
  const body = validate(changePasswordSchema, req.body, res);
  if (!body) return;
  const user = (await pool.query('select * from users where id = $1', [req.user.id])).rows[0];
  if (!user) return fail(res, 404, 'NOT_FOUND', 'User not found');
  if (!user.password_hash) {
    return fail(res, 400, 'NO_PASSWORD',
      'This account uses Google sign-in and has no password yet. Sign out and use "Recover access" to set one.');
  }
  const minutes = loginBlocked(user.email);
  if (minutes) {
    return fail(res, 429, 'TOO_MANY_ATTEMPTS',
      `Too many wrong passwords. Try again in ${minutes} minute${minutes === 1 ? '' : 's'}.`);
  }
  if (!(await bcrypt.compare(body.currentPassword, user.password_hash))) {
    recordFailedLogin(user.email);
    // 400, not 401: the app treats 401 as "signed out".
    return fail(res, 400, 'WRONG_PASSWORD', 'Your current password is not correct.');
  }
  if (await bcrypt.compare(body.newPassword, user.password_hash)) {
    return fail(res, 400, 'SAME_PASSWORD', 'Choose a password different from your current one.');
  }
  failedLogins.delete(user.email);

  const changed = new Date(); // API clock, as for reset-password
  const updated = (await pool.query(
    `update users set password_hash = $2, password_changed_at = $3,
            reset_code_hash = null, reset_expires_at = null, reset_attempts = 0
      where id = $1 returning *`,
    [user.id, await bcrypt.hash(body.newPassword, 10), changed])).rows[0];
  notePasswordChanged(user.id, changed);
  res.json({
    message: 'Password updated. Other devices have been signed out.',
    user: publicUser(updated),
    token: makeToken(updated),
  });
});

router.get('/me', requireAuth, async (req, res) => {
  const result = await pool.query(
    'select id, email, full_name, role, password_hash, password_changed_at from users where id = $1',
    [req.user.id]
  );
  const u = result.rows[0];
  if (!u) return fail(res, 404, 'NOT_FOUND', 'User not found');
  res.json({ user: publicUser(u) });
});

module.exports = router;
