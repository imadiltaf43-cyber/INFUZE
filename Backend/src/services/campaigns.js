// Campaigns, AI recommendations and shortlists (Module 3: UC-06 Create Campaign,
// UC-07 Get Recommendations).
const pool = require('../db');
const ml = require('./mlClient');
const llm = require('./llm');
const catalog = require('../lib/catalog');
const { ApiError } = require('../lib/http');
const profiles = require('./profiles');

const DELIVERABLE_WEIGHT = { REEL: 1, POST: 0.6, STORY: 0.35, SHORT_VIDEO: 1, LONG_VIDEO: 1.4 };
const effectivePosts = (d) =>
  Object.entries(d).reduce((s, [t, n]) => s + (DELIVERABLE_WEIGHT[t] ?? 1) * n, 0);

const toCampaign = (r) => ({
  id: r.id,
  name: r.name,
  product: r.product,
  description: r.description,
  objective: r.objective,
  budget: Number(r.budget),
  startDate: r.start_date,
  endDate: r.end_date,
  ageMin: r.target_audience.ageMin,
  ageMax: r.target_audience.ageMax,
  cities: r.target_cities,
  niche: r.niche,
  niches: r.niches,
  platform: r.platform,
  deliverables: r.deliverables,
  creatorCount: r.creator_count,
  optimizationGoal: r.optimization_goal,
  status: r.status,
  requirementProfile: r.requirement_profile,
  createdAt: r.created_at,
  ...(r.match_count !== undefined && {
    matchCount: Number(r.match_count),
    shortlistCount: Number(r.shortlist_count),
    planStatus: r.plan_status ?? null, // latest OptimizationPlan: PROPOSED / ACCEPTED
  }),
});

async function businessIdForUser(userId) {
  const p = await profiles.getBusinessProfile(userId);
  if (!p) throw new ApiError(404, 'NOT_FOUND', 'Business profile not found');
  return p.id;
}

// ------------------------------------------------------------------------- campaigns
/** createCampaign(): the route has already validated the details (validate()); saveDraft(). */
async function createCampaign(businessId, d) {
  return saveDraft(businessId, d);
}

/** saveDraft(): stores the campaign with DRAFT status. */
async function saveDraft(businessId, d) {
  const { rows } = await pool.query(
    `insert into campaigns (business_id, name, product, description, objective, budget,
        start_date, end_date, target_audience, target_cities, niche, niches, platform,
        deliverables, creator_count, optimization_goal)
     values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16)
     returning *`,
    [businessId, d.name, d.product ?? null, d.description ?? null, d.objective, d.budget,
      d.startDate, d.endDate, JSON.stringify({ ageMin: d.ageMin, ageMax: d.ageMax }), d.cities,
      d.niches[0], d.niches, d.platform, JSON.stringify(d.deliverables), d.creatorCount,
      d.optimizationGoal]
  );
  return toCampaign(rows[0]);
}

async function listCampaigns(businessId) {
  const { rows } = await pool.query(
    `select c.*,
            (select count(*) from creator_matches m where m.campaign_id = c.id) as match_count,
            (select count(*) from shortlists s join shortlist_creators sc on sc.shortlist_id = s.id
              where s.campaign_id = c.id) as shortlist_count,
            (select o.status from optimization_plans o where o.campaign_id = c.id
              order by (o.status = 'ACCEPTED') desc, o.created_at desc limit 1) as plan_status
       from campaigns c where c.business_id = $1 order by c.created_at desc`,
    [businessId]
  );
  return rows.map(toCampaign);
}

async function getDetails(businessId, campaignId) {
  const { rows } = await pool.query(
    `select c.*,
            (select count(*) from creator_matches m where m.campaign_id = c.id) as match_count,
            (select count(*) from shortlists s join shortlist_creators sc on sc.shortlist_id = s.id
              where s.campaign_id = c.id) as shortlist_count,
            (select o.status from optimization_plans o where o.campaign_id = c.id
              order by (o.status = 'ACCEPTED') desc, o.created_at desc limit 1) as plan_status
       from campaigns c where c.id = $1 and c.business_id = $2`,
    [campaignId, businessId]
  );
  if (!rows[0]) throw new ApiError(404, 'NOT_FOUND', 'Campaign not found');
  return toCampaign(rows[0]);
}

/**
 * generateRequirementProfile(): turns the campaign into the structured requirements that
 * matching uses (target niches incl. related ones, audience, budget per creator, max fee
 * per post, deliverable load) and stores it on the campaign.
 */
async function generateRequirementProfile(businessId, campaignId) {
  const c = await getDetails(businessId, campaignId);
  const budgetPerCreator = c.budget / c.creatorCount;
  const eff = effectivePosts(c.deliverables);
  const related = [...new Set(c.niches.flatMap((n) => catalog.relatedNiches[n] || []))]
    .filter((n) => !c.niches.includes(n));
  const profile = {
    niches: c.niches,
    relatedNiches: related,
    platform: c.platform,
    deliverables: c.deliverables,
    effectivePosts: Math.round(eff * 100) / 100,
    audience: { ageMin: c.ageMin, ageMax: c.ageMax },
    geography: c.cities.length ? { cities: c.cities } : { allPakistan: true },
    budget: {
      total: c.budget,
      perCreator: Math.round(budgetPerCreator),
      maxPricePerPost: Math.round(budgetPerCreator / Math.max(eff, 0.35)),
    },
    objective: c.objective,
    optimizationGoal: c.optimizationGoal,
    creatorCount: c.creatorCount,
    weights: { niche: 22, audience: 15, location: 10, engagement: 15, budget: 15, reliability: 13, history: 10 },
    generatedAt: new Date().toISOString(),
  };
  const { rows } = await pool.query(
    `update campaigns set requirement_profile = $3, updated_at = now()
      where id = $1 and business_id = $2 returning *`,
    [campaignId, businessId, JSON.stringify(profile)]
  );
  return toCampaign(rows[0]);
}

// ------------------------------------------------------------------- recommendations
const mlCampaign = (c) => ({
  niches: c.niches,
  objective: c.objective,
  platform: c.platform,
  ageMin: c.ageMin,
  ageMax: c.ageMax,
  cities: c.cities,
  budget: c.budget,
  creatorCount: c.creatorCount,
  deliverables: c.deliverables,
});

/** Analysed creators on the campaign's platform, in the ML service's format. */
async function loadCandidates(platform) {
  const { rows } = await pool.query(
    `select c.id, c.display_name, c.niche, c.location, c.price_per_post,
            ci.audience_quality, ci.engagement_reliability, ci.reach_reliability,
            ci.growth_stability, ci.overall_score, ci.risk_level,
            coalesce((ci.features->>'weeks_of_data')::int, 26) as weeks,
            ci.features->'history' as history,
            sp.audience, lm.followers, r.avg_reach, r.avg_likes, r.avg_comments
       from creator_profiles c
       join creator_intelligence ci on ci.creator_id = c.id
       join social_profiles sp on sp.creator_id = c.id and sp.platform = $1
       join lateral (select followers from creator_metrics
                      where profile_id = sp.id order by recorded_at desc limit 1) lm on true
       join lateral (select avg(avg_reach) as avg_reach, avg(avg_likes) as avg_likes,
                            avg(avg_comments) as avg_comments
                       from (select * from creator_metrics where profile_id = sp.id
                              order by recorded_at desc limit 4) x) r on true`,
    [platform]
  );
  return rows.map((r) => ({
    creatorId: r.id,
    displayName: r.display_name,
    niche: r.niche,
    location: r.location,
    pricePerPost: r.price_per_post === null ? null : Number(r.price_per_post),
    weeksOfData: r.weeks,
    intelligence: {
      audienceQuality: Number(r.audience_quality),
      engagementReliability: Number(r.engagement_reliability),
      reachReliability: Number(r.reach_reliability),
      growthStability: Number(r.growth_stability),
      overallScore: Number(r.overall_score),
      riskLevel: r.risk_level,
    },
    // Long-term post-campaign rating (null until the creator has completed campaigns).
    history: r.history ? {
      campaigns: r.history.campaigns,
      score: r.history.score,
      performanceRatio: r.history.performanceRatio,
    } : null,
    platforms: [{
      platform,
      audience: r.audience,
      followers: r.followers,
      avgReach: Number(r.avg_reach),
      avgLikes: Number(r.avg_likes),
      avgComments: Number(r.avg_comments),
    }],
  }));
}

async function mapLimit(items, limit, fn) {
  const out = new Array(items.length);
  let i = 0;
  await Promise.all(Array.from({ length: Math.min(limit, items.length) }, async () => {
    while (i < items.length) {
      const k = i++;
      out[k] = await fn(items[k], k);
    }
  }));
  return out;
}

/** saveMatches(): replaces the campaign's ranked matches; returns creatorId → match id. */
async function saveMatches(client, campaignId, matches, explained) {
  await client.query('delete from creator_matches where campaign_id = $1', [campaignId]);
  // One statement per table (the database is remote, so round trips are expensive).
  const matchRows = matches.map((m, k) => ({
    creator_id: m.creatorId,
    match_score: m.matchScore,
    rank: m.rank,
    score_breakdown: { components: m.breakdown, facts: m.facts, strengths: m.strengths, concerns: m.concerns },
    explanation: explained[k].text,
    explanation_source: explained[k].source,
  }));
  const inserted = await client.query(
    `insert into creator_matches (campaign_id, creator_id, match_score, rank, score_breakdown,
        explanation, explanation_source)
     select $1, x.creator_id, x.match_score, x.rank, x.score_breakdown, x.explanation,
            x.explanation_source
       from jsonb_to_recordset($2::jsonb) as x(creator_id uuid, match_score numeric, rank int,
            score_breakdown jsonb, explanation text, explanation_source text)
     returning id, creator_id`,
    [campaignId, JSON.stringify(matchRows)]
  );
  return Object.fromEntries(inserted.rows.map((r) => [r.creator_id, r.id]));
}

/** savePrediction(): stores each matched creator's predicted ranges. */
async function savePrediction(client, predicted, matchIdByCreator) {
  const predRows = predicted.predictions
    .filter((p) => matchIdByCreator[p.creatorId])
    .map((p) => ({
      match_id: matchIdByCreator[p.creatorId],
      expected_reach: p.reach.expected,
      expected_engagement: p.engagement.expected,
      expected_clicks: p.clicks.expected,
      expected_conversions: p.conversions.expected,
      ranges: { reach: p.reach, engagement: p.engagement, clicks: p.clicks,
        conversions: p.conversions, engagementRate: p.engagementRate },
      confidence: p.confidence,
    }));
  if (!predRows.length) return;
  await client.query(
    `insert into performance_predictions (match_id, expected_reach, expected_engagement,
        expected_clicks, expected_conversions, ranges, confidence, model_version)
     select x.match_id, x.expected_reach, x.expected_engagement, x.expected_clicks,
            x.expected_conversions, x.ranges, x.confidence, $2
       from jsonb_to_recordset($1::jsonb) as x(match_id uuid, expected_reach int,
            expected_engagement int, expected_clicks int, expected_conversions int,
            ranges jsonb, confidence numeric)`,
    [JSON.stringify(predRows), predicted.modelVersion]
  );
}

/**
 * updateStatus(): moves the campaign forward along DRAFT → MATCHING → ACTIVE → LIVE →
 * COMPLETED. Never moves it backwards (e.g. re-running recommendations on a live campaign).
 */
const STATUS_ORDER = ['DRAFT', 'MATCHING', 'ACTIVE', 'LIVE', 'COMPLETED'];
async function updateStatus(db, campaignId, status) {
  const earlier = STATUS_ORDER.slice(0, STATUS_ORDER.indexOf(status));
  await db.query(
    `update campaigns set status = $2, updated_at = now() where id = $1 and status = any($3)`,
    [campaignId, status, earlier]
  );
}

/**
 * requestRecommendations(): matchCreators() + predictPerformance() + explanations, saved as
 * creator_matches / performance_predictions (replacing any earlier run for the campaign).
 */
async function requestRecommendations(businessId, campaignId) {
  let campaign = await getDetails(businessId, campaignId);
  if (!campaign.requirementProfile) {
    campaign = await generateRequirementProfile(businessId, campaignId);
  }
  const candidates = await loadCandidates(campaign.platform);
  if (!candidates.length) {
    throw new ApiError(422, 'NO_CREATORS',
      `No analysed creators are on ${campaign.platform} yet. Try another platform.`);
  }
  const limit = Math.min(25, Math.max(10, campaign.creatorCount * 4));
  const camp = mlCampaign(campaign);
  const matched = await ml.matchCreators({ campaign: camp, creators: candidates, limit });
  if (!matched.matches.length) {
    // UC-07 exception: suggest adjusting the requirements.
    throw new ApiError(422, 'NO_MATCHES',
      'No suitable creators were found. Try a larger budget, another niche or more cities.');
  }

  const byId = Object.fromEntries(candidates.map((c) => [c.creatorId, c]));
  const chosen = matched.matches.map((m) => byId[m.creatorId]);
  const predicted = await ml.predictPerformance({ campaign: camp, creators: chosen });
  const predById = Object.fromEntries(predicted.predictions.map((p) => [p.creatorId, p]));

  const explained = await mapLimit(matched.matches, 5, (m) =>
    llm.explainRecommendation(campaign, byId[m.creatorId], m, predById[m.creatorId]));

  const client = await pool.connect();
  try {
    await client.query('begin');
    const matchIdByCreator = await saveMatches(client, campaignId, matched.matches, explained);
    await savePrediction(client, predicted, matchIdByCreator);
    await updateStatus(client, campaignId, 'MATCHING'); // recommendations ready (UC-07 step 4)
    // Keep shortlisted creators linked to their new match rows.
    await client.query(
      `update shortlist_creators sc set match_id = m.id
         from shortlists s, creator_matches m
        where sc.shortlist_id = s.id and s.campaign_id = $1
          and m.campaign_id = s.campaign_id and m.creator_id = sc.creator_id`,
      [campaignId]
    );
    await client.query('commit');
  } catch (e) {
    await client.query('rollback');
    throw e;
  } finally {
    client.release();
  }

  return {
    ...(await getRecommendations(businessId, campaignId)),
    stats: {
      considered: matched.considered,
      eligible: matched.eligible,
      excludedHighRisk: matched.excludedHighRisk,
      explanationSource: explained[0]?.source,
    },
  };
}

const MATCH_SELECT = `
  select m.id, m.creator_id, m.match_score, m.rank, m.score_breakdown, m.explanation,
         m.explanation_source, m.created_at,
         c.display_name, c.niche, c.location, c.price_per_post,
         ci.overall_score, ci.risk_level, ci.segment, ci.audience_quality,
         ci.engagement_reliability, ci.reach_reliability, ci.growth_stability,
         p.expected_reach, p.expected_engagement, p.expected_clicks, p.expected_conversions,
         p.ranges, p.confidence,
         sp.handle, sp.audience, lm.followers,
         exists (select 1 from shortlists s join shortlist_creators sc on sc.shortlist_id = s.id
                  where s.campaign_id = m.campaign_id and sc.creator_id = m.creator_id) as shortlisted
    from creator_matches m
    join campaigns cp on cp.id = m.campaign_id
    join creator_profiles c on c.id = m.creator_id
    left join creator_intelligence ci on ci.creator_id = c.id
    left join performance_predictions p on p.match_id = m.id
    left join social_profiles sp on sp.creator_id = c.id and sp.platform = cp.platform
    left join lateral (select followers from creator_metrics
                        where profile_id = sp.id order by recorded_at desc limit 1) lm on true`;

const toMatch = (r, detail = false) => ({
  id: r.id,
  creatorId: r.creator_id,
  rank: r.rank,
  matchScore: Number(r.match_score),
  creator: {
    displayName: r.display_name,
    niche: r.niche,
    location: r.location,
    handle: r.handle,
    followers: r.followers,
    pricePerPost: r.price_per_post === null ? null : Number(r.price_per_post),
    segment: r.segment,
    riskLevel: r.risk_level,
    overallScore: r.overall_score === null ? null : Number(r.overall_score),
  },
  breakdown: r.score_breakdown.components,
  strengths: r.score_breakdown.strengths,
  concerns: r.score_breakdown.concerns,
  prediction: r.ranges ? {
    reach: r.ranges.reach,
    engagement: r.ranges.engagement,
    clicks: r.ranges.clicks,
    conversions: r.ranges.conversions,
    engagementRate: r.ranges.engagementRate,
    confidence: Number(r.confidence),
  } : null,
  explanation: r.explanation,
  explanationSource: r.explanation_source,
  shortlisted: r.shortlisted,
  ...(detail && {
    facts: r.score_breakdown.facts,
    audience: r.audience,
    intelligence: r.overall_score === null ? null : {
      audienceQuality: Number(r.audience_quality),
      engagementReliability: Number(r.engagement_reliability),
      reachReliability: Number(r.reach_reliability),
      growthStability: Number(r.growth_stability),
    },
  }),
});

async function getRecommendations(businessId, campaignId) {
  const campaign = await getDetails(businessId, campaignId);
  const { rows } = await pool.query(`${MATCH_SELECT} where m.campaign_id = $1 order by m.rank`,
    [campaignId]);
  return {
    campaign,
    generatedAt: rows[0]?.created_at ?? null,
    matches: rows.map((r) => toMatch(r)),
  };
}

async function getBreakdown(businessId, campaignId, matchId) {
  await getDetails(businessId, campaignId);
  const { rows } = await pool.query(`${MATCH_SELECT} where m.campaign_id = $1 and m.id = $2`,
    [campaignId, matchId]);
  if (!rows[0]) throw new ApiError(404, 'NOT_FOUND', 'Match not found');
  return toMatch(rows[0], true);
}

// --------------------------------------------------------------------------- shortlist
async function getCreators(businessId, campaignId) {
  await getDetails(businessId, campaignId);
  const { rows } = await pool.query(
    `select sc.creator_id, sc.added_at, c.display_name, c.niche, c.location, c.price_per_post,
            m.id as match_id, m.match_score, m.rank, p.ranges, p.confidence,
            ci.risk_level, ci.segment
       from shortlists s
       join shortlist_creators sc on sc.shortlist_id = s.id
       join creator_profiles c on c.id = sc.creator_id
       left join creator_matches m on m.id = sc.match_id
       left join performance_predictions p on p.match_id = m.id
       left join creator_intelligence ci on ci.creator_id = c.id
      where s.campaign_id = $1
      order by m.rank nulls last, sc.added_at`,
    [campaignId]
  );
  return rows.map((r) => ({
    creatorId: r.creator_id,
    matchId: r.match_id,
    addedAt: r.added_at,
    displayName: r.display_name,
    niche: r.niche,
    location: r.location,
    pricePerPost: r.price_per_post === null ? null : Number(r.price_per_post),
    matchScore: r.match_score === null ? null : Number(r.match_score),
    rank: r.rank,
    riskLevel: r.risk_level,
    segment: r.segment,
    prediction: r.ranges ? { ...r.ranges, confidence: Number(r.confidence) } : null,
  }));
}

async function addCreator(businessId, campaignId, creatorId) {
  await getDetails(businessId, campaignId);
  const match = (await pool.query(
    'select id from creator_matches where campaign_id = $1 and creator_id = $2',
    [campaignId, creatorId]
  )).rows[0];
  const creator = (await pool.query('select 1 from creator_profiles where id = $1', [creatorId])).rows[0];
  if (!creator) throw new ApiError(404, 'NOT_FOUND', 'Creator not found');
  const { rows } = await pool.query(
    `insert into shortlists (campaign_id) values ($1)
     on conflict (campaign_id) do update set campaign_id = excluded.campaign_id returning id`,
    [campaignId]
  );
  await pool.query(
    `insert into shortlist_creators (shortlist_id, creator_id, match_id) values ($1, $2, $3)
     on conflict (shortlist_id, creator_id) do nothing`,
    [rows[0].id, creatorId, match?.id ?? null]
  );
  return getCreators(businessId, campaignId);
}

async function removeCreator(businessId, campaignId, creatorId) {
  await getDetails(businessId, campaignId);
  await pool.query(
    `delete from shortlist_creators sc using shortlists s
      where sc.shortlist_id = s.id and s.campaign_id = $1 and sc.creator_id = $2`,
    [campaignId, creatorId]
  );
  return getCreators(businessId, campaignId);
}

// --------------------------------------------------------------------------- dashboard
async function viewDashboard(businessId) {
  const counts = (await pool.query(
    `select count(*) filter (where status = 'ACTIVE') as active,
            count(*) filter (where status = 'LIVE') as live,
            count(*) as total,
            coalesce(sum(budget) filter (where status in ('ACTIVE', 'LIVE', 'COMPLETED')
              and start_date >= date_trunc('quarter', now())), 0) as spend
       from campaigns where business_id = $1`,
    [businessId]
  )).rows[0];
  const recent = await listCampaigns(businessId);
  return {
    active: Number(counts.active),
    live: Number(counts.live),
    total: Number(counts.total),
    proposals: 0, // proposals are out of the current scope
    spendThisQuarter: Number(counts.spend),
    campaigns: recent.slice(0, 4),
  };
}

module.exports = {
  businessIdForUser,
  createCampaign,
  listCampaigns,
  getDetails,
  generateRequirementProfile,
  requestRecommendations,
  getRecommendations,
  getBreakdown,
  getCreators,
  addCreator,
  removeCreator,
  viewDashboard,
  saveDraft,
  saveMatches,
  savePrediction,
  updateStatus,
  MATCH_SELECT,
};
