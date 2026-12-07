const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { z } = require('zod');
const { OAuth2Client } = require('google-auth-library');
const pool = require('../db');
const { requireAuth } = require('../middleware/auth');
const { fail } = require('../lib/http');
const { createProfileFor } = require('../services/profiles');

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
  return { id: u.id, email: u.email, fullName: u.full_name || '', role: u.role };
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

router.get('/me', requireAuth, async (req, res) => {
  const result = await pool.query(
    'select id, email, full_name, role from users where id = $1',
    [req.user.id]
  );
  const u = result.rows[0];
  if (!u) return fail(res, 404, 'NOT_FOUND', 'User not found');
  res.json({ user: publicUser(u) });
});

module.exports = router;
