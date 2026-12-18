// Module 4: Multi-Creator Campaign Optimization (UC-08 Optimize Creator Combination,
// SFR-017 / SFR-018 / SFR-023). Follows SRDS sequence 5.4.8:
//   Campaign.optimize(constraints) → Shortlist.getCreators() → PerformancePrediction.getPrediction()
//   → MLService.optimizeCombination(constraints) → OptimizationPlan.savePlan() → updateStatus()
//   → (business) OptimizationPlan.acceptPlan()
const pool = require('../db');
const ml = require('./mlClient');
const { ApiError } = require('../lib/http');
const campaigns = require('./campaigns');

const SOURCES = ['shortlist', 'recommendations'];

/** Candidate creators with their price and predicted results (sequence: loop per creator). */
async function loadCandidates(campaignId) {
  const { rows } = await pool.query(
    `${campaigns.MATCH_SELECT} where m.campaign_id = $1 order by m.rank`, [campaignId]);
  return rows.map((r) => ({
    shortlisted: r.shortlisted,
    creatorId: r.creator_id,
    name: r.display_name,
    niche: r.niche,
    location: r.location,
    segment: r.segment,
    cost: r.score_breakdown?.facts?.estimatedCost ?? null,
    matchScore: Number(r.match_score),
    riskLevel: r.risk_level,
    prediction: r.ranges ? {
      reach: r.ranges.reach,
      engagement: r.ranges.engagement,
      clicks: r.ranges.clicks,
      conversions: r.ranges.conversions,
    } : null,
  }));
}

const toPlan = (r) => ({
  id: r.id,
  campaignId: r.campaign_id,
  status: r.status,
  goal: r.goal,
  budgetLimit: Number(r.budget_limit),
  riskLimit: r.risk_limit,
  creatorCount: r.creator_count,
  candidateSource: r.candidate_source,
  totalCost: Number(r.total_cost),
  expectedReach: r.expected_reach,
  expectedConversions: r.expected_conversions,
  selectedCreatorIds: r.selected_creator_ids,
  totals: r.result.totals,
  constraints: r.result.constraints,
  solver: r.result.solver,
  candidates: r.result.candidates,
  createdAt: r.created_at,
  acceptedAt: r.accepted_at,
});

/** savePlan(): stores a solved plan. Earlier proposed (not accepted) plans are superseded. */
async function savePlan(db, campaignId, constraints, result) {
  await db.query(
    `update optimization_plans set status = 'SUPERSEDED'
      where campaign_id = $1 and status = 'PROPOSED'`, [campaignId]);
  const { rows } = await db.query(
    `insert into optimization_plans
       (campaign_id, goal, budget_limit, risk_limit, creator_count, candidate_source,
        total_cost, expected_reach, expected_conversions, selected_creator_ids, result)
     values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11) returning *`,
    [campaignId, constraints.goal, constraints.budget, constraints.riskLimit,
      constraints.creatorCount, constraints.source, result.totals.cost,
      JSON.stringify(result.totals.uniqueReach), JSON.stringify(result.totals.conversions),
      result.selected,
      JSON.stringify({ totals: result.totals, constraints: result.constraints,
        solver: result.solver, candidates: result.candidates })]
  );
  return rows[0];
}

/**
 * optimizeCampaign(): Campaign.optimize(constraints). Constraints default to the campaign's own
 * budget, creator count and goal (UC-08 step 2: the business confirms or edits them). Candidates
 * are the shortlist when it has enough creators (SFR-023), otherwise all recommendations.
 * Returns { feasible: true, plan } or { feasible: false, message, suggestions }.
 */
async function optimizeCampaign(businessId, campaignId, input = {}) {
  const campaign = await campaigns.getDetails(businessId, campaignId);
  const all = await loadCandidates(campaignId);
  if (!all.length) {
    throw new ApiError(409, 'NO_RECOMMENDATIONS',
      'Get AI recommendations for this campaign first, then optimize.');
  }
  const shortlisted = all.filter((c) => c.shortlisted);
  const constraints = {
    goal: input.goal || campaign.optimizationGoal,
    budget: input.budget ?? campaign.budget,
    creatorCount: input.creatorCount ?? campaign.creatorCount,
    riskLimit: input.riskLimit || 'MEDIUM',
    source: input.source
      || (shortlisted.length >= (input.creatorCount ?? campaign.creatorCount)
        ? 'shortlist' : 'recommendations'),
  };
  if (!SOURCES.includes(constraints.source)) constraints.source = 'recommendations';
  const candidates = (constraints.source === 'shortlist' ? shortlisted : all).slice(0, 50);
  if (!candidates.length) {
    throw new ApiError(409, 'EMPTY_SHORTLIST',
      'The shortlist is empty. Save creators to it or optimize over all recommendations.');
  }

  const result = await ml.optimizeCombination({
    goal: constraints.goal,
    budget: constraints.budget,
    creatorCount: constraints.creatorCount,
    riskLimit: constraints.riskLimit,
    candidates: candidates.map(({ shortlisted: _s, ...c }) => c),
  });

  if (result.status === 'INFEASIBLE') {
    const suggestions = [...result.suggestions];
    if (constraints.source === 'shortlist' && all.length > shortlisted.length) {
      suggestions.push({ label: `Use all ${all.length} recommended creators`,
        change: { source: 'recommendations' } });
    }
    return { feasible: false, constraints, message: result.message, suggestions,
      candidates: result.candidates };
  }

  const client = await pool.connect();
  try {
    await client.query('begin');
    const row = await savePlan(client, campaignId, constraints, result);
    await campaigns.updateStatus(client, campaignId, 'MATCHING');
    await client.query('commit');
    return { feasible: true, constraints, plan: toPlan(row) };
  } catch (e) {
    await client.query('rollback');
    throw e;
  } finally {
    client.release();
  }
}

/** The plan to show: the accepted one if there is one, else the latest proposed one. */
async function getPlan(businessId, campaignId) {
  await campaigns.getDetails(businessId, campaignId);
  const { rows } = await pool.query(
    `select * from optimization_plans where campaign_id = $1 and status <> 'SUPERSEDED'
      order by created_at desc limit 1`, [campaignId]);
  return rows[0] ? toPlan(rows[0]) : null;
}

/**
 * acceptPlan(): the business accepts the plan (UC-08 extension "Accept Campaign Plan").
 * Any previously accepted plan is superseded, and the selected creators are saved to the
 * campaign shortlist so proposals (Module 6) can be sent to them.
 */
async function acceptPlan(businessId, campaignId, planId) {
  await campaigns.getDetails(businessId, campaignId);
  const client = await pool.connect();
  try {
    await client.query('begin');
    const plan = (await client.query(
      'select * from optimization_plans where id = $1 and campaign_id = $2 for update',
      [planId, campaignId])).rows[0];
    if (!plan) throw new ApiError(404, 'NOT_FOUND', 'Plan not found');
    if (plan.status === 'SUPERSEDED') {
      throw new ApiError(409, 'PLAN_SUPERSEDED', 'A newer plan exists. Review the latest plan.');
    }
    if (plan.status !== 'ACCEPTED') {
      await client.query(
        `update optimization_plans set status = 'SUPERSEDED'
          where campaign_id = $1 and id <> $2 and status in ('ACCEPTED', 'PROPOSED')`,
        [campaignId, planId]);
      await client.query(
        `update optimization_plans set status = 'ACCEPTED', accepted_at = now() where id = $1`,
        [planId]);
      const list = (await client.query(
        `insert into shortlists (campaign_id) values ($1)
         on conflict (campaign_id) do update set campaign_id = excluded.campaign_id returning id`,
        [campaignId])).rows[0];
      await client.query(
        `insert into shortlist_creators (shortlist_id, creator_id, match_id)
         select $1, m.creator_id, m.id from creator_matches m
          where m.campaign_id = $2 and m.creator_id = any($3)
         on conflict (shortlist_id, creator_id) do nothing`,
        [list.id, campaignId, plan.selected_creator_ids]);
    }
    await client.query('commit');
  } catch (e) {
    await client.query('rollback');
    throw e;
  } finally {
    client.release();
  }
  return getPlan(businessId, campaignId);
}

module.exports = { optimizeCampaign, getPlan, acceptPlan, savePlan, loadCandidates };
