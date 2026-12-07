// /api/v1/creator/:id/... — Creator Intelligence (Module 2).
// `:id` is a creator_profiles.id; creators may also use "me".
const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const { z } = require('zod');
const { fail, validate } = require('../lib/http');
const { PLATFORMS } = require('../lib/catalog');
const intelligence = require('../services/intelligence');
const social = require('../services/socialProfiles');
const ratings = require('../services/ratings');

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
  // Platform-linked profiles older than a week are fetched again in the background.
  if (req.user.role === 'creator') social.refreshStaleProfiles(id);
  res.json(await intelligence.getSummary(id, req.user.role));
});

// GET /api/v1/creator/me/campaigns/:campaignId/report — campaign report for the creator (UC-14)
router.get('/:id/campaigns/:campaignId/report', requireAuth, requireRole('creator'),
  async (req, res) => {
    const id = await resolveCreator(req, res);
    if (!id) return;
    if (!/^[0-9a-f-]{36}$/i.test(req.params.campaignId)) {
      return fail(res, 400, 'VALIDATION', 'Invalid campaign');
    }
    res.json(await ratings.getCampaignReportForCreator(id, req.params.campaignId));
  });

// GET /api/v1/creator/:id/performance-history — View Performance History (UC-14 extension)
router.get('/:id/performance-history', requireAuth, requireRole('creator', 'business'),
  async (req, res) => {
    const id = await resolveCreator(req, res);
    if (!id) return;
    res.json(await ratings.getHistory(id));
  });

// ---------------------------------------------------------------------------------------
// UC-04 Link Social Profile — creators manage their own profiles ("me" or their own id).
// ---------------------------------------------------------------------------------------
const linkSchema = z.object({
  platform: z.enum(PLATFORMS, { message: 'Choose Instagram, TikTok or YouTube' }),
  url: z.string().trim().min(5, 'Paste your profile link').max(300),
});

const analyticsSchema = z.object({
  followers: z.number({ message: 'Followers must be a number' }).int()
    .min(1, 'Followers must be at least 1').max(500_000_000),
  monthlyReach: z.number({ message: 'Monthly reach must be a number' })
    .min(0).max(10_000_000_000),
  engagementRate: z.number({ message: 'Engagement rate must be a number' })
    .min(0, 'Engagement rate cannot be negative').max(100, 'Engagement rate is a percentage (0-100)'),
  postsPerMonth: z.number().int().min(1).max(300).optional().nullable(),
});

const PROFILE_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

router.get('/:id/social-profiles', requireAuth, requireRole('creator'), async (req, res) => {
  const id = await resolveCreator(req, res);
  if (!id) return;
  social.refreshStaleProfiles(id); // background; the app sees the result on the next load
  res.json({ profiles: await social.listProfiles(id), autoFetch: social.availability() });
});

// POST /api/v1/creator/me/social-profiles — validateUrl() + saveProfile() + Retrieve Creator Data
// → { profiles, retrieval: { status: ok|unavailable|error, message?, stats?, detectedNiche? },
//     intelligence? }
router.post('/:id/social-profiles', requireAuth, requireRole('creator'), async (req, res) => {
  const id = await resolveCreator(req, res);
  if (!id) return;
  const data = validate(linkSchema, req.body, res);
  if (!data) return;
  res.status(201).json(await social.linkSocialProfile(id, data.platform, data.url));
});

// POST /api/v1/creator/me/social-profiles/:profileId/refresh — fetch platform data again now
router.post('/:id/social-profiles/:profileId/refresh', requireAuth, requireRole('creator'),
  async (req, res) => {
    const id = await resolveCreator(req, res);
    if (!id) return;
    if (!PROFILE_ID.test(req.params.profileId)) {
      return fail(res, 404, 'NOT_FOUND', 'Social profile not found');
    }
    res.json(await social.syncData(id, req.params.profileId));
  });

// POST /api/v1/creator/me/social-profiles/:profileId/analytics — Upload Creator Analytics
router.post('/:id/social-profiles/:profileId/analytics', requireAuth, requireRole('creator'),
  async (req, res) => {
    const id = await resolveCreator(req, res);
    if (!id) return;
    if (!PROFILE_ID.test(req.params.profileId)) {
      return fail(res, 404, 'NOT_FOUND', 'Social profile not found');
    }
    const data = validate(analyticsSchema, req.body, res);
    if (!data) return;
    res.json(await social.uploadAnalytics(id, req.params.profileId, data));
  });

router.delete('/:id/social-profiles/:profileId', requireAuth, requireRole('creator'),
  async (req, res) => {
    const id = await resolveCreator(req, res);
    if (!id) return;
    if (!PROFILE_ID.test(req.params.profileId)) {
      return fail(res, 404, 'NOT_FOUND', 'Social profile not found');
    }
    res.json(await social.removeProfile(id, req.params.profileId));
  });

module.exports = router;
