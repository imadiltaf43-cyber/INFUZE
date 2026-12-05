// End-to-end check of the 7th-semester use case against a running API + ML service.
//   npm run smoke            (API at http://localhost:3000)
//   API_URL=http://localhost:3100 npm run smoke
// Creates a temporary business account and deletes it (with its campaign) at the end.
require('dotenv').config({ quiet: true });
const assert = require('assert/strict');
const pool = require('../src/db');

const API = `${process.env.API_URL || `http://localhost:${process.env.PORT || 3000}`}/api/v1`;
let token = null;

async function call(method, path, body, expectStatus) {
  const res = await fetch(`${API}${path}`, {
    method,
    headers: {
      'content-type': 'application/json',
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  if (expectStatus) {
    assert.equal(res.status, expectStatus, `${method} ${path}: expected ${expectStatus}, got ${res.status} ${JSON.stringify(data)}`);
  } else if (!res.ok) {
    throw new Error(`${method} ${path} → ${res.status} ${JSON.stringify(data)}`);
  }
  return data;
}

const step = (msg) => console.log(`✓ ${msg}`);

/** UC-04: a new creator links Instagram, uploads analytics and gets intelligence. */
async function creatorFlow(email) {
  const handle = `smoke.creator.${Date.now()}`;
  const reg = await call('POST', '/auth/register', { email, password: 'smoke-test-password', role: 'creator' });
  token = reg.token;
  await call('PUT', '/profile/creator', {
    displayName: 'Smoke Creator', niche: 'Beauty', location: 'Lahore', pricePerPost: 20000,
  });
  step('register creator + profile');

  const bad = await call('POST', '/creator/me/social-profiles',
    { platform: 'instagram', url: `tiktok.com/@${handle}` }, 400);
  assert.match(bad.error.message, /TikTok link/);
  step('validateUrl() rejects a TikTok link for Instagram');

  const linked = await call('POST', '/creator/me/social-profiles',
    { platform: 'instagram', url: `https://www.instagram.com/${handle}/` }, 201);
  const profile = linked.profiles[0];
  assert.equal(profile.handle, handle);
  assert.equal(profile.latest, null);
  await call('POST', '/creator/me/social-profiles',
    { platform: 'instagram', url: `instagram.com/${handle}2` }, 409);
  step('saveProfile() links Instagram (one per platform)');

  const up = await call('POST', `/creator/me/social-profiles/${profile.id}/analytics`, {
    followers: 45000, monthlyReach: 180000, engagementRate: 4.8, postsPerMonth: 12,
  });
  assert.ok(up.intelligence, `analysis should run: ${up.analysisError}`);
  assert.equal(up.profiles[0].latest.followers, 45000);
  step(`upload analytics → intelligence ${up.intelligence.overallScore} (${up.intelligence.segment}, `
    + `risk ${up.intelligence.riskLevel})`);

  const own = await call('GET', '/creator/me/intelligence');
  assert.equal(own.profiles[0].dataSource, 'manual');
  return { creatorId: own.creator.id, profileId: profile.id, creatorToken: token };
}

async function main() {
  const email = `smoke.${Date.now()}@example.com`;
  const creatorEmail = `smoke.creator.${Date.now()}@example.com`;
  let creator = null;
  try {
    creator = await creatorFlow(creatorEmail);
    token = null;

    const reg = await call('POST', '/auth/register', {
      fullName: 'Smoke Test Brand', email, password: 'smoke-test-password', role: 'business',
    });
    token = reg.token;
    step('register business (profile row created)');

    const prof = await call('PUT', '/profile/business', {
      businessName: 'GlowCo Smoke', industry: 'Beauty & Personal Care', location: 'Lahore', website: 'glowco.pk',
    });
    assert.equal(prof.profile.profileComplete, true);
    step('update business profile');

    await call('GET', '/profile/creator', null, 403);
    step('role check blocks business from creator profile');

    const fill = await call('POST', '/campaigns/autofill', {
      text: 'Launching our "Summer Glow" sunscreen on Instagram in Karachi and Lahore for women 18-30. '
        + 'Budget Rs. 300K for 3 creators, 2 reels and 3 stories each, sales focused, 4 weeks.',
    });
    assert.ok(fill.fields.niches?.includes('Beauty'), 'autofill should detect Beauty');
    step(`autofill (${fill.source}): ${Object.keys(fill.fields).join(', ')}`);

    await call('POST', '/campaigns', { name: 'x' }, 400);
    step('campaign validation rejects bad input');

    const start = new Date(Date.now() + 7 * 86400e3).toISOString().slice(0, 10);
    const end = new Date(Date.now() + 35 * 86400e3).toISOString().slice(0, 10);
    const { campaign } = await call('POST', '/campaigns', {
      name: 'Summer Glow Launch', product: 'SPF 50 Sunscreen', objective: 'CONVERSIONS',
      budget: 300000, startDate: start, endDate: end, ageMin: 18, ageMax: 30,
      cities: ['Karachi', 'Lahore'], niches: ['Beauty'], platform: 'instagram',
      deliverables: { REEL: 2, STORY: 3 }, creatorCount: 3, optimizationGoal: 'MAX_CONVERSIONS',
    }, 201);
    assert.equal(campaign.status, 'DRAFT');
    step('createCampaign() → DRAFT');

    const rp = await call('POST', `/campaigns/${campaign.id}/requirement-profile`);
    assert.equal(rp.campaign.requirementProfile.budget.perCreator, 100000);
    step('generateRequirementProfile()');

    const t0 = Date.now();
    const rec = await call('POST', `/campaigns/${campaign.id}/recommendations`);
    assert.ok(rec.matches.length >= 5, 'expected at least 5 matches');
    const top = rec.matches[0];
    assert.ok(top.matchScore > 0 && top.matchScore <= 100);
    assert.equal(top.breakdown.length, 7);
    assert.ok(top.prediction.reach.low <= top.prediction.reach.expected);
    assert.ok(top.prediction.reach.expected <= top.prediction.reach.high);
    assert.ok(top.explanation.length > 20);
    assert.ok(rec.matches.every((m) => m.creator.riskLevel !== 'HIGH'), 'HIGH risk creators must be excluded');
    step(`requestRecommendations(): ${rec.matches.length} matches in ${Date.now() - t0} ms, `
      + `top = ${top.creator.displayName} (${top.matchScore}), excluded high-risk = ${rec.stats.excludedHighRisk}`);
    console.log(`    "${top.explanation}"`);

    const detail = await call('GET', `/campaigns/${campaign.id}/matches/${top.id}`);
    assert.ok(detail.match.facts);
    step('match detail');

    const sl = await call('POST', `/campaigns/${campaign.id}/shortlist`, { creatorId: top.creatorId }, 201);
    assert.equal(sl.shortlist.length, 1);
    const again = await call('POST', `/campaigns/${campaign.id}/recommendations`);
    assert.ok(again.matches.find((m) => m.creatorId === top.creatorId)?.shortlisted, 'shortlist survives re-run');
    const removed = await call('DELETE', `/campaigns/${campaign.id}/shortlist/${top.creatorId}`);
    assert.equal(removed.shortlist.length, 0);
    step('shortlist add / survives re-run / remove');

    const intel = await call('GET', `/creator/${top.creatorId}/intelligence`);
    assert.ok(intel.intelligence.overallScore >= 0);
    step(`creator intelligence profile (${intel.intelligence.segment}, risk ${intel.intelligence.riskLevel})`);

    const dash = await call('GET', '/business/dashboard');
    assert.equal(dash.total, 1);
    step('business dashboard');

    // The creator who uploaded analytics is matchable like any seeded creator.
    const ranked = again.matches.find((m) => m.creatorId === creator.creatorId);
    step(ranked
      ? `new creator appears in recommendations at #${ranked.rank} (${ranked.matchScore})`
      : 'new creator not in the top matches for this campaign (allowed)');

    token = creator.creatorToken;
    const removed2 = await call('DELETE', `/creator/me/social-profiles/${creator.profileId}`);
    assert.equal(removed2.profiles.length, 0);
    assert.equal(removed2.intelligence, null);
    step('remove social profile clears intelligence');

    console.log('\nAll checks passed.');
  } finally {
    await pool.query('delete from users where email = any($1)', [[email, creatorEmail]]);
    await pool.end();
  }
}

main().catch((e) => {
  console.error(`✗ ${e.message}`);
  process.exitCode = 1;
});
