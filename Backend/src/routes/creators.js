// /api/v1/creator/:id/... — Creator Intelligence (Module 2).
// `:id` is a creator_profiles.id; creators may also use "me".
const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const { fail } = require('../lib/http');
const intelligence = require('../services/intelligence');

const router = express.Router();
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * Resolves :id. Creators can only act on their own profile ("me" or their own id);
 * businesses can view any creator.
 */
async function resolveCreator(req, res) {
  let id = req.params.id;
  if (req.user.role === 'creator') {
    const own = await intelligence.creatorIdForUser(req.user.id);
    if (id === 'me') id = own;
    if (!own || id !== own) {
      fail(res, 403, 'FORBIDDEN', 'Creators can only view their own intelligence');
      return null;
    }
  }
  if (!UUID.test(id || '')) {
    fail(res, 404, 'NOT_FOUND', 'Creator not found');
    return null;
  }
  return id;
}

// POST /api/v1/creator/:id/analyze — runs the ML analysis and stores creator_intelligence.
router.post('/:id/analyze', requireAuth, requireRole('creator', 'business'), async (req, res) => {
  const id = await resolveCreator(req, res);
  if (!id) return;
  res.json({ intelligence: await intelligence.analyzeCreator(id) });
});

// GET /api/v1/creator/:id/intelligence — Creator Intelligence Profile screen data.
router.get('/:id/intelligence', requireAuth, requireRole('creator', 'business'), async (req, res) => {
  const id = await resolveCreator(req, res);
  if (!id) return;
  res.json(await intelligence.getIntelligenceProfile(id));
});

module.exports = router;
