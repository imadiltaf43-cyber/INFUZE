const jwt = require('jsonwebtoken');
const pool = require('../db');

// A token issued before the user's last password change (password reset) is no longer valid:
// resetting the password signs out every other session. The change time is cached per user
// for a minute so most requests do not need an extra database query.
const CACHE_MS = 60 * 1000;
const changedCache = new Map(); // userId → { changedAt: ms | null, exists, at }

async function passwordChangedAt(userId) {
  const hit = changedCache.get(userId);
  if (hit && Date.now() - hit.at < CACHE_MS) return hit;
  const r = await pool.query('select password_changed_at from users where id = $1', [userId]);
  const entry = {
    exists: r.rows.length > 0,
    changedAt: r.rows[0]?.password_changed_at ? new Date(r.rows[0].password_changed_at).getTime() : null,
    at: Date.now(),
  };
  if (changedCache.size > 10000) changedCache.clear();
  changedCache.set(userId, entry);
  return entry;
}

/** Called after a password change so this server rejects older tokens straight away. */
function notePasswordChanged(userId, date) {
  changedCache.set(userId, { exists: true, changedAt: date.getTime(), at: Date.now() });
}

async function requireAuth(req, res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) {
    return res.status(401).json({ error: { code: 'NO_TOKEN', message: 'Login required' } });
  }
  let payload;
  try {
    payload = jwt.verify(token, process.env.JWT_SECRET);
  } catch (e) {
    return res.status(401).json({ error: { code: 'BAD_TOKEN', message: 'Invalid or expired token' } });
  }
  try {
    const user = await passwordChangedAt(payload.id);
    if (!user.exists) {
      return res.status(401).json({ error: { code: 'BAD_TOKEN', message: 'Invalid or expired token' } });
    }
    // iat is in whole seconds; a token issued in the same second as the change is still valid.
    if (user.changedAt && payload.iat < Math.floor(user.changedAt / 1000)) {
      return res.status(401).json({
        error: { code: 'SESSION_EXPIRED', message: 'Your password was changed. Please sign in again.' },
      });
    }
  } catch (e) {
    return next(e);
  }
  req.user = payload;
  next();
}

/** Allows only the given role(s): requireRole('business') or requireRole('business', 'creator'). */
function requireRole(...roles) {
  return (req, res, next) => {
    if (!roles.includes(req.user.role)) {
      return res.status(403).json({ error: { code: 'FORBIDDEN', message: 'Wrong role' } });
    }
    next();
  };
}

module.exports = { requireAuth, requireRole, notePasswordChanged };
