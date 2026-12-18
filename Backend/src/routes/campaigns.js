// /api/v1/campaigns — UC-06 Create Campaign, UC-07 Get Recommendations, shortlist.
// Business role only.
const express = require('express');
const { z } = require('zod');
const { requireAuth, requireRole } = require('../middleware/auth');
const { fail, validate } = require('../lib/http');
const catalog = require('../lib/catalog');
const llm = require('../services/llm');
const campaigns = require('../services/campaigns');
const ratings = require('../services/ratings');
const optimization = require('../services/optimization');

const router = express.Router();
router.use(requireAuth, requireRole('business'));

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
router.param('id', (req, res, next, id) =>
  UUID.test(id) ? next() : fail(res, 404, 'NOT_FOUND', 'Campaign not found'));

const isoDate = z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'Dates must be YYYY-MM-DD')
  .refine((s) => !Number.isNaN(Date.parse(s)), 'Invalid date');

/** validate(): the campaign rules from UC-06. */
const campaignSchema = z.object({
  name: z.string().trim().min(3, 'Campaign name must be at least 3 characters').max(120),
  product: z.string().trim().max(120).optional().nullable(),
  description: z.string().trim().max(2000).optional().nullable(),
  objective: z.enum(catalog.objectives, { message: 'Choose a campaign objective' }),
  budget: z.number({ message: 'Budget must be a number' })
    .min(10_000, 'Budget must be at least Rs. 10,000').max(100_000_000),
  startDate: isoDate,
  endDate: isoDate,
  ageMin: z.number().int().min(13, 'Minimum age is 13').max(65),
  ageMax: z.number().int().min(13).max(65),
  cities: z.array(z.enum(catalog.cities, { message: 'Unknown city' })).max(12).default([]),
  niches: z.array(z.enum(catalog.niches, { message: 'Unknown niche' }))
    .min(1, 'Choose at least one niche').max(3, 'Choose up to 3 niches'),
  platform: z.enum(catalog.platforms, { message: 'Choose a platform' }),
  deliverables: z.record(z.string(), z.number().int().min(0).max(20)),
  creatorCount: z.number().int().min(1, 'At least 1 creator').max(20, 'At most 20 creators'),
  optimizationGoal: z.enum(catalog.optimizationGoals).default('MAX_CONVERSIONS'),
})
  .refine((d) => d.ageMax >= d.ageMin, { message: 'Maximum age must be at least the minimum age', path: ['ageMax'] })
  .refine((d) => d.endDate >= d.startDate, { message: 'End date must be on or after the start date', path: ['endDate'] })
  .refine((d) => Object.keys(d.deliverables).every((t) => catalog.deliverableTypes[d.platform].includes(t)),
    { message: 'Those deliverables are not available on this platform', path: ['deliverables'] })
  .refine((d) => Object.values(d.deliverables).some((n) => n > 0),
    { message: 'Add at least one deliverable', path: ['deliverables'] })
  .refine((d) => d.budget / d.creatorCount >= 2_000,
    { message: 'Budget is too small for that many creators', path: ['budget'] })
  .transform((d) => ({
    ...d,
    deliverables: Object.fromEntries(Object.entries(d.deliverables).filter(([, n]) => n > 0)),
    niches: [...new Set(d.niches)],
    cities: [...new Set(d.cities)],
  }));

const bizId = (req) => campaigns.businessIdForUser(req.user.id);

// POST /api/v1/campaigns — createCampaign()
router.post('/', async (req, res) => {
  const data = validate(campaignSchema, req.body, res);
  if (!data) return;
  res.status(201).json({ campaign: await campaigns.createCampaign(await bizId(req), data) });
});

// GET /api/v1/campaigns
router.get('/', async (req, res) => {
  res.json({ campaigns: await campaigns.listCampaigns(await bizId(req)) });
});

// POST /api/v1/campaigns/autofill — extractRequirements(text) (OpenAI, rules fallback)
router.post('/autofill', async (req, res) => {
  const data = validate(z.object({
    text: z.string().trim().min(15, 'Describe the campaign in a sentence or two').max(2000),
  }), req.body, res);
  if (!data) return;
  res.json(await llm.extractRequirements(data.text));
});

// GET /api/v1/campaigns/:id
router.get('/:id', async (req, res) => {
  res.json({ campaign: await campaigns.getDetails(await bizId(req), req.params.id) });
});

// POST /api/v1/campaigns/:id/requirement-profile — generateRequirementProfile()
router.post('/:id/requirement-profile', async (req, res) => {
  res.json({ campaign: await campaigns.generateRequirementProfile(await bizId(req), req.params.id) });
});

// POST /api/v1/campaigns/:id/recommendations — requestRecommendations()
router.post('/:id/recommendations', async (req, res) => {
  res.json(await campaigns.requestRecommendations(await bizId(req), req.params.id));
});

// GET /api/v1/campaigns/:id/recommendations — the last saved recommendations
router.get('/:id/recommendations', async (req, res) => {
  res.json(await campaigns.getRecommendations(await bizId(req), req.params.id));
});

// GET /api/v1/campaigns/:id/matches/:matchId — Match Detail
router.get('/:id/matches/:matchId', async (req, res) => {
  if (!UUID.test(req.params.matchId)) return fail(res, 404, 'NOT_FOUND', 'Match not found');
  res.json({ match: await campaigns.getBreakdown(await bizId(req), req.params.id, req.params.matchId) });
});

// Shortlist
router.get('/:id/shortlist', async (req, res) => {
  res.json({ shortlist: await campaigns.getCreators(await bizId(req), req.params.id) });
});

router.post('/:id/shortlist', async (req, res) => {
  const data = validate(z.object({ creatorId: z.string().regex(UUID, 'Invalid creator') }), req.body, res);
  if (!data) return;
  res.status(201).json({
    shortlist: await campaigns.addCreator(await bizId(req), req.params.id, data.creatorId),
  });
});

router.delete('/:id/shortlist/:creatorId', async (req, res) => {
  if (!UUID.test(req.params.creatorId)) return fail(res, 404, 'NOT_FOUND', 'Creator not found');
  res.json({
    shortlist: await campaigns.removeCreator(await bizId(req), req.params.id, req.params.creatorId),
  });
});

// ---------------------------------------------------------------------------------------
// UC-08 Optimize Creator Combination (Module 4) — ILP over the shortlist / recommendations.
// ---------------------------------------------------------------------------------------
const optimizeSchema = z.object({
  goal: z.enum(['MAX_REACH', 'MAX_CONVERSIONS', 'MAX_ENGAGEMENT', 'BALANCED']).optional(),
  budget: z.number({ message: 'Budget must be a number' })
    .min(10000, 'Budget must be at least Rs. 10,000').max(1_000_000_000).optional(),
  creatorCount: z.number().int().min(1, 'At least 1 creator').max(20, 'At most 20 creators').optional(),
  riskLimit: z.enum(['LOW', 'MEDIUM']).optional(),
  source: z.enum(['shortlist', 'recommendations']).optional(),
});

// POST /api/v1/campaigns/:id/optimize — Campaign.optimize(constraints)
router.post('/:id/optimize', async (req, res) => {
  const data = validate(optimizeSchema, req.body || {}, res);
  if (!data) return;
  res.json(await optimization.optimizeCampaign(await bizId(req), req.params.id, data));
});

// GET /api/v1/campaigns/:id/plan — the accepted or latest proposed plan (or null)
router.get('/:id/plan', async (req, res) => {
  res.json({ plan: await optimization.getPlan(await bizId(req), req.params.id) });
});

// POST /api/v1/campaigns/:id/plans/:planId/accept — acceptPlan()
router.post('/:id/plans/:planId/accept', async (req, res) => {
  if (!UUID.test(req.params.planId)) return fail(res, 404, 'NOT_FOUND', 'Plan not found');
  res.json({ plan: await optimization.acceptPlan(await bizId(req), req.params.id, req.params.planId) });
});

// ---------------------------------------------------------------------------------------
// UC-14 Review Campaign Performance — final metrics → ratings + campaign evaluation.
// (Until live monitoring is built, the business enters each creator's final numbers.)
// ---------------------------------------------------------------------------------------
const count = (label) => z.number({ message: `${label} must be a number` }).int()
  .min(0, `${label} cannot be negative`).max(10_000_000_000).optional().nullable();
const resultsSchema = z.object({
  results: z.array(z.object({
    creatorId: z.string().regex(UUID, 'Invalid creator'),
    reach: count('Reach'),
    engagement: count('Engagements'),
    clicks: count('Clicks'),
    conversions: count('Conversions'),
    deliverablesDelivered: count('Deliverables delivered'),
    daysLate: z.number().int().min(0).max(365).optional().nullable(),
    payout: z.number().min(0).max(100_000_000).optional().nullable(),
  }).refine((r) => ['reach', 'engagement', 'clicks', 'conversions'].some((k) => r[k] != null), {
    message: 'Enter at least one final metric for every creator',
  })).min(1, 'Add the results of at least one creator').max(50)
    .refine((a) => new Set(a.map((r) => r.creatorId)).size === a.length, 'Each creator only once'),
});

// POST /api/v1/campaigns/:id/results — evaluateCampaign(): rates creators, marks COMPLETED
router.post('/:id/results', async (req, res) => {
  const data = validate(resultsSchema, req.body, res);
  if (!data) return;
  res.json(await ratings.evaluateCampaign(await bizId(req), req.params.id, data.results));
});

// GET /api/v1/campaigns/:id/evaluation — campaign report (evaluation + ratings)
router.get('/:id/evaluation', async (req, res) => {
  res.json(await ratings.getCampaignEvaluation(await bizId(req), req.params.id));
});

module.exports = router;
