const jwt = require('jsonwebtoken');

function requireAuth(req, res, next) {
  const header = req.headers.authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7) : null;
  if (!token) {
    return res.status(401).json({ error: { code: 'NO_TOKEN', message: 'Login required' } });
  }
  try {
    req.user = jwt.verify(token, process.env.JWT_SECRET);
    next();
  } catch (e) {
    res.status(401).json({ error: { code: 'BAD_TOKEN', message: 'Invalid or expired token' } });
  }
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

module.exports = { requireAuth, requireRole };
