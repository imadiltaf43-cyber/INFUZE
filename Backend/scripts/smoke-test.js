// End-to-end check of the 7th-semester use case against a running API + ML service.
//   npm run smoke            (API at http://localhost:3000)
//   API_URL=http://localhost:3100 npm run smoke
// Creates a temporary business account and deletes it (with its campaign) at the end.
require('dotenv').config({ quiet: true });
const assert = require('assert/strict');
const pool = require('../src/db');
const { analyzeCreator } = require('../src/services/intelligence');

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

/**
 * UC-04: a new creator (no niche picked — it is detected from content when the platform API
 * is configured) links Instagram. Retrieve Creator Data runs; without platform keys it falls
 * back to Upload Creator Analytics, which then produces the intelligence.
 */
async function creatorFlow(email) {
  const handle = `smoke.creator.${Date.now()}`;
  const reg = await call('POST', '/auth/register', { email, password: 'smoke-test-password', role: 'creator' });
  token = reg.token;
  await call('PUT', '/profile/creator', {
    displayName: 'Smoke Creator', location: 'Lahore', pricePerPost: 20000,
  });
  step('register creator + profile (niche optional)');

  const bad = await call('POST', '/creator/me/social-profiles',
    { platform: 'instagram', url: `tiktok.com/@${handle}` }, 400);
  assert.match(bad.error.message, /TikTok link/);
  step('validateUrl() rejects a TikTok link for Instagram');

  const linked = await call('POST', '/creator/me/social-profiles',
    { platform: 'instagram', url: `https://www.instagram.com/${handle}/` }, 201);
  const profile = linked.profiles[0];
  assert.equal(profile.handle, handle);
  assert.ok(['ok', 'unavailable', 'error'].includes(linked.retrieval.status));
  if (linked.retrieval.status !== 'ok') {
    assert.equal(profile.latest, null);
    assert.ok(linked.retrieval.message, 'fallback must tell the creator why');
  }
  step(`Retrieve Creator Data → ${linked.retrieval.status}`
    + (linked.retrieval.message ? ` ("${linked.retrieval.message}")` : ''));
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
    assert.equal(top.breakdown.length, 8);
    assert.ok(top.breakdown.some((b) => b.key === 'performance'), 'XGBoost predicted-performance factor');
    assert.ok(top.prediction.reach.low <= top.prediction.reach.expected);
    assert.ok(top.prediction.reach.expected <= top.prediction.reach.high);
    assert.ok(top.explanation.length > 20);
    assert.ok(rec.matches.every((m) => m.creator.riskLevel !== 'HIGH'), 'HIGH risk creators must be excluded');
    assert.equal(rec.campaign.status, 'MATCHING', 'UC-07 step 4: status → Matching');
    const elapsed = Date.now() - t0;
    assert.ok(elapsed < 10_000, `recommendations took ${elapsed} ms (SRDS 4.1.2: within 10 s)`);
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

    // UC-08 Optimize Creator Combination (ILP). Empty shortlist → all recommendations.
    assert.equal((await call('GET', `/campaigns/${campaign.id}/plan`)).plan, null);
    const t1 = Date.now();
    const opt = await call('POST', `/campaigns/${campaign.id}/optimize`, {});
    const optMs = Date.now() - t1;
    assert.equal(opt.feasible, true, opt.message);
    const plan = opt.plan;
    assert.equal(plan.candidateSource, 'recommendations');
    assert.equal(plan.goal, 'MAX_CONVERSIONS');
    assert.equal(plan.selectedCreatorIds.length, 3);
    assert.ok(plan.totalCost <= 300000, 'plan must fit the budget');
    assert.ok(plan.candidates.filter((c) => !c.selected).every((c) => c.reason), 'left-out creators get a reason');
    assert.ok(optMs < 15_000, `optimization took ${optMs} ms (SRDS 4.1.3: within 15 s)`);
    step(`optimizeCampaign(): ${plan.selectedCreatorIds.length} of ${plan.candidates.length} creators, `
      + `Rs ${plan.totalCost} of 300000, ${plan.totals.conversions.expected} conversions expected, `
      + `${plan.solver.status} in ${optMs} ms`);

    const tight = await call('POST', `/campaigns/${campaign.id}/optimize`, { budget: 10000 });
    assert.equal(tight.feasible, false);
    const fix = tight.suggestions.find((s) => s.change.budget);
    assert.ok(fix, 'infeasible → suggest a budget');
    const fixed = await call('POST', `/campaigns/${campaign.id}/optimize`, { budget: fix.change.budget });
    assert.equal(fixed.feasible, true, 'the suggested budget must work');
    await call('POST', `/campaigns/${campaign.id}/plans/${plan.id}/accept`, undefined, 409);
    step(`no feasible plan → "${tight.message}" → suggested budget works`);

    const reach = await call('POST', `/campaigns/${campaign.id}/optimize`, { goal: 'MAX_REACH', riskLimit: 'LOW' });
    assert.equal(reach.feasible, true, reach.message);
    assert.ok(reach.plan.totals.uniqueReach.expected <= reach.plan.totals.reach.expected);
    const accepted = await call('POST', `/campaigns/${campaign.id}/plans/${reach.plan.id}/accept`);
    assert.equal(accepted.plan.status, 'ACCEPTED');
    const afterAccept = await call('GET', `/campaigns/${campaign.id}/shortlist`);
    assert.ok(reach.plan.selectedCreatorIds.every((id) => afterAccept.shortlist.some((s) => s.creatorId === id)),
      'accepted plan creators are shortlisted');
    assert.equal((await call('GET', `/campaigns/${campaign.id}`)).campaign.planStatus, 'ACCEPTED');
    assert.equal((await call('GET', `/campaigns/${campaign.id}/plan`)).plan.id, reach.plan.id);
    step('acceptPlan(): plan accepted, its creators added to the shortlist');

    // UC-14: final results → ratings vs prediction → campaign COMPLETED → creator history.
    const [a, b] = [...rec.matches].sort((x, y) => y.prediction.conversions.low - x.prediction.conversions.low);
    assert.ok(b.prediction.conversions.low >= 2, 'need a creator with a measurable conversion range');
    const before = await call('GET', `/creator/${a.creatorId}/performance-history`);
    const done = await call('POST', `/campaigns/${campaign.id}/results`, {
      results: [
        { creatorId: a.creatorId, reach: Math.round(a.prediction.reach.high * 1.2),
          engagement: a.prediction.engagement.expected, clicks: a.prediction.clicks.expected,
          conversions: Math.ceil(a.prediction.conversions.high * 1.3) + 1,
          deliverablesDelivered: 5, daysLate: 0, payout: 95000 },
        { creatorId: b.creatorId, reach: Math.floor(b.prediction.reach.low * 0.6),
          conversions: Math.floor(b.prediction.conversions.low * 0.5),
          deliverablesDelivered: 4, daysLate: 3 },
      ],
    });
    assert.equal(done.campaign.status, 'COMPLETED');
    const ra = done.ratings.find((r) => r.creatorId === a.creatorId);
    const rb = done.ratings.find((r) => r.creatorId === b.creatorId);
    assert.equal(ra.expectation, 'ABOVE');
    assert.equal(rb.expectation, 'BELOW');
    assert.ok(ra.overallScore > rb.overallScore, 'the over-performer must rate higher');
    assert.equal(rb.partialData, true, 'missing metrics → Partial Data');
    assert.ok(done.evaluation.summary.length > 20);
    step(`campaign results → ${ra.classification} ${ra.overallScore} vs ${rb.classification} `
      + `${rb.overallScore}; campaign ${done.evaluation.expectation}`);
    console.log(`    "${ra.verdict}"`);
    await call('POST', `/campaigns/${campaign.id}/results`, { results: [] }, 400);

    // PerformanceSnapshot: the results are stored as one 'final' snapshot per creator.
    const snaps = (await pool.query(
      `select creator_id, kind, reach from performance_snapshots where campaign_id = $1`,
      [campaign.id])).rows;
    assert.equal(snaps.length, 2);
    assert.ok(snaps.every((r) => r.kind === 'final'));
    assert.equal(snaps.find((r) => r.creator_id === a.creatorId).reach, Math.round(a.prediction.reach.high * 1.2));
    step('saveSnapshot() stores final snapshots; evaluateCampaign() reads getLatest()');

    // The rated creator sees the campaign report with only their own rating.
    const businessToken = token;
    const { email: aEmail } = (await pool.query(
      `select u.email from users u join creator_profiles c on c.user_id = u.id where c.id = $1`,
      [a.creatorId])).rows[0];
    token = aEmail === creatorEmail ? creator.creatorToken
      : (await call('POST', '/auth/login', { email: aEmail, password: 'InfuzeDemo#2026' })).token;
    const own = await call('GET', `/creator/me/campaigns/${campaign.id}/report`);
    assert.equal(own.ratings.length, 1);
    assert.equal(own.ratings[0].creatorId, a.creatorId);
    token = businessToken;
    step('creator campaign report shows only their own rating');

    const after = await call('GET', `/creator/${a.creatorId}/performance-history`);
    assert.equal(after.stats.completedCampaigns, before.stats.completedCampaigns + 1);
    assert.equal(after.longTerm.campaigns, before.stats.completedCampaigns + 1);
    assert.equal(after.ratings.find((r) => r.campaignId === campaign.id)?.overallScore, ra.overallScore);
    step(`creator history updated: ${before.longTerm?.score ?? '—'} → ${after.longTerm.score} `
      + `over ${after.longTerm.campaigns} campaigns`);

    const intel = await call('GET', `/creator/${top.creatorId}/intelligence`);
    assert.ok(intel.intelligence.overallScore >= 0);
    assert.equal(intel.intelligence.anomalyScore, null, 'businesses see only the summarised risk level');
    step(`creator intelligence profile (${intel.intelligence.segment}, risk ${intel.intelligence.riskLevel})`);

    const dash = await call('GET', '/business/dashboard');
    assert.equal(dash.total, 1);
    assert.equal((await call('GET', `/campaigns/${campaign.id}/evaluation`)).ratings.length, 2);
    step('business dashboard');

    // The creator who uploaded analytics is matchable like any seeded creator.
    const ranked = again.matches.find((m) => m.creatorId === creator.creatorId);
    step(ranked
      ? `new creator appears in recommendations at #${ranked.rank} (${ranked.matchScore})`
      : 'new creator not in the top matches for this campaign (allowed)');

    // SRDS 4.3.1.6: repeated failed sign-ins are blocked for a while.
    token = null;
    const victim = `lockout.${Date.now()}@example.com`;
    for (let i = 0; i < 5; i += 1) {
      await call('POST', '/auth/login', { email: victim, password: 'wrong-password-1' }, 401);
    }
    await call('POST', '/auth/login', { email: victim, password: 'wrong-password-1' }, 429);
    step('login blocked after 5 failed attempts (429)');

    token = creator.creatorToken;
    const removed2 = await call('DELETE', `/creator/me/social-profiles/${creator.profileId}`);
    assert.equal(removed2.profiles.length, 0);
    assert.equal(removed2.intelligence, null);
    step('remove social profile clears intelligence');

    // SFR-003 Account recovery. The code goes by email, so the test stores a known code's hash.
    token = null;
    await call('POST', '/auth/forgot-password', { email: `nobody.${Date.now()}@example.com` });
    await call('POST', '/auth/forgot-password', { email: creatorEmail });
    await call('POST', '/auth/forgot-password', { email: creatorEmail }, 429);
    const { id: creatorUserId } = (await pool.query(
      'select id from users where email = $1', [creatorEmail])).rows[0];
    const knownHash = require('crypto').createHmac('sha256', process.env.JWT_SECRET)
      .update(`${creatorUserId}:123456`).digest('hex');
    await pool.query('update users set reset_code_hash = $2 where id = $1', [creatorUserId, knownHash]);
    const wrong = await call('POST', '/auth/verify-reset-code', { email: creatorEmail, code: '000000' }, 400);
    assert.equal(wrong.error.code, 'BAD_CODE');
    await call('POST', '/auth/verify-reset-code', { email: creatorEmail, code: '123456' });
    await new Promise((r) => setTimeout(r, 1100)); // the old token must be from an earlier second
    await call('POST', '/auth/reset-password',
      { email: creatorEmail, code: '123456', password: 'new-smoke-password' });
    await call('POST', '/auth/verify-reset-code', { email: creatorEmail, code: '123456' }, 400);
    token = creator.creatorToken;
    const expired = await call('GET', '/auth/me', undefined, 401);
    assert.equal(expired.error.code, 'SESSION_EXPIRED');
    token = null;
    await call('POST', '/auth/login', { email: creatorEmail, password: 'smoke-test-password' }, 401);
    token = (await call('POST', '/auth/login', { email: creatorEmail, password: 'new-smoke-password' })).token;
    await call('GET', '/auth/me');
    step('password reset: code checked, password changed, old session signed out');

    // SFR-004 changePassword(oldPwd, newPwd): this session gets a new token, others end.
    const tokenBefore = token;
    const wrongOld = await call('PUT', '/auth/password',
      { currentPassword: 'not-my-password', newPassword: 'changed-smoke-password' }, 400);
    assert.equal(wrongOld.error.code, 'WRONG_PASSWORD');
    await call('PUT', '/auth/password',
      { currentPassword: 'new-smoke-password', newPassword: 'new-smoke-password' }, 400);
    await new Promise((r) => setTimeout(r, 1100));
    const changedPw = await call('PUT', '/auth/password',
      { currentPassword: 'new-smoke-password', newPassword: 'changed-smoke-password' });
    assert.equal(changedPw.user.hasPassword, true);
    assert.ok(changedPw.user.passwordChangedAt);
    token = changedPw.token;
    await call('GET', '/auth/me');
    token = tokenBefore;
    await call('GET', '/auth/me', undefined, 401);
    token = null;
    await call('POST', '/auth/login', { email: creatorEmail, password: 'changed-smoke-password' });
    step('change password: current password checked, new token issued, other sessions signed out');

    console.log('\nAll checks passed.');
  } finally {
    // Deleting the test business removes its campaign's ratings, so the rated creators'
    // long-term scores are recalculated afterwards.
    const rated = (await pool.query(
      `select distinct r.creator_id from performance_ratings r
         join campaigns c on c.id = r.campaign_id
         join business_profiles b on b.id = c.business_id
         join users u on u.id = b.user_id where u.email = $1`, [email])).rows;
    await pool.query('delete from users where email = any($1)', [[email, creatorEmail]]);
    for (const { creator_id: id } of rated) {
      await analyzeCreator(id).catch((e) => console.warn(`  could not re-analyse ${id}: ${e.message}`));
    }
    await pool.end();
  }
}

main().catch((e) => {
  console.error(`✗ ${e.message}`);
  process.exitCode = 1;
});
