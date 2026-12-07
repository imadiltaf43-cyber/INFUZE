// GET/PUT /api/v1/profile/business and /api/v1/profile/creator (UC-03 Manage Profile).
const express = require('express');
const { z } = require('zod');
const { requireAuth, requireRole } = require('../middleware/auth');
const { fail, validate } = require('../lib/http');
const { NICHES, CITIES, INDUSTRIES } = require('../lib/catalog');
const profiles = require('../services/profiles');

const router = express.Router();

const optionalText = (max) =>
  z.string().trim().max(max).optional().nullable().transform((v) => (v ? v : null));

// "www.glowco.pk" → "https://www.glowco.pk"; empty → null.
const website = z
  .string()
  .trim()
  .max(200)
  .optional()
  .nullable()
  .transform((v) => (!v ? null : /^https?:\/\//i.test(v) ? v : `https://${v}`))
  .refine((v) => v === null || /^https?:\/\/[^\s.]+\.[^\s]+$/i.test(v), {
    message: 'Enter a valid website, e.g. www.example.com',
  });

const businessSchema = z.object({
  businessName: z.string().trim().min(2, 'Business name must be at least 2 characters').max(120),
  industry: z.enum(INDUSTRIES, { message: 'Choose an industry from the list' }).optional().nullable(),
  location: optionalText(80),
  website,
});

const creatorSchema = z.object({
  displayName: z.string().trim().min(2, 'Display name must be at least 2 characters').max(60),
  // Optional: detected automatically from the creator's linked social profiles.
  niche: z.enum(NICHES, { message: 'Choose a niche from the list' }).optional().nullable(),
  location: z.enum(CITIES, { message: 'Choose a city from the list' }),
  bio: optionalText(300),
  pricePerPost: z
    .number({ message: 'Price per post must be a number' })
    .min(0, 'Price per post cannot be negative')
    .max(10_000_000)
    .optional()
    .nullable(),
});

router.get('/business', requireAuth, requireRole('business'), async (req, res) => {
  const profile = await profiles.getBusinessProfile(req.user.id);
  if (!profile) return fail(res, 404, 'NOT_FOUND', 'Profile not found');
  res.json({ profile });
});

router.put('/business', requireAuth, requireRole('business'), async (req, res) => {
  const data = validate(businessSchema, req.body, res);
  if (!data) return;
  res.json({ profile: await profiles.updateBusinessProfile(req.user.id, data) });
});

router.get('/creator', requireAuth, requireRole('creator'), async (req, res) => {
  const profile = await profiles.getCreatorProfile(req.user.id);
  if (!profile) return fail(res, 404, 'NOT_FOUND', 'Profile not found');
  res.json({ profile });
});

router.put('/creator', requireAuth, requireRole('creator'), async (req, res) => {
  const data = validate(creatorSchema, req.body, res);
  if (!data) return;
  res.json({ profile: await profiles.updateCreatorProfile(req.user.id, data) });
});

module.exports = router;
