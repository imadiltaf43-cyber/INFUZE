// Post-campaign intelligence (Module 7, UC-14 Review Campaign Performance):
//   evaluateCampaign() — final metrics → ML "Generate Performance Rating" + final evaluation →
//                        performance_ratings, campaign COMPLETED, creators' intelligence updated
//   getHistory()       — View Performance History (PerformanceRating.getHistory(creatorId))
const pool = require('../db');
const ml = require('./mlClient');
const { ApiError } = require('../lib/http');
const intelligence = require('./intelligence');
const snapshots = require('./performanceSnapshots');

const METRICS = ['reach', 'engagement', 'clicks', 'conversions'];

const toRating = (r) => ({
  id: r.id,
  campaignId: r.campaign_id,
  campaignName: r.campaign_name,
  brandName: r.brand_name,
  platform: r.platform,
  objective: r.objective,
  deliverables: r.deliverables,
  payout: r.payout === null ? null : Number(r.payout),
  endedOn: r.ended_on,
  predicted: r.predicted,
  actual: r.actual,
  overallScore: Number(r.overall_score),
  classification: r.classification,
  components: {
    campaignPerformance: r.campaign_performance === null ? null : Number(r.campaign_performance),
    reachReliability: r.reach_reliability === null ? null : Number(r.reach_reliability),
    engagementQuality: r.engagement_quality === null ? null : Number(r.engagement_quality),
    conversionPerformance: r.conversion_performance === null ? null : Number(r.conversion_performance),
    deliveryReliability: r.delivery_reliability === null ? null : Number(r.delivery_reliability),
    deadlineReliability: r.deadline_reliability === null ? null : Number(r.deadline_reliability),
  },
  expectation: r.expectation,
  performanceRatio: Number(r.performance_ratio),
  verdict: r.verdict,
  partialData: r.partial_data,
  dataSource: r.data_source,
});

/** Inserts rated results (one statement; the database is remote). */
async function saveRating(db, rows) {
  if (!rows.length) return;
  await db.query(
    `insert into performance_ratings (campaign_id, campaign_ref, creator_id, campaign_name,
        brand_name, platform, objective, deliverables, payout, ended_on, predicted, actual,
        overall_score, classification, campaign_performance, reach_reliability,
        engagement_quality, conversion_performance, delivery_reliability, deadline_reliability,
        expectation, performance_ratio, verdict, partial_data, data_source, model_version)
     select x.campaign_id, x.campaign_ref, x.creator_id, x.campaign_name, x.brand_name,
            x.platform, x.objective, x.deliverables, x.payout, x.ended_on, x.predicted, x.actual,
            x.overall_score, x.classification, x.campaign_performance, x.reach_reliability,
            x.engagement_quality, x.conversion_performance, x.delivery_reliability,
            x.deadline_reliability, x.expectation, x.performance_ratio, x.verdict,
            x.partial_data, x.data_source, x.model_version
       from jsonb_to_recordset($1::jsonb) as x(campaign_id uuid, campaign_ref text,
            creator_id uuid, campaign_name text, brand_name text, platform text, objective text,
            deliverables jsonb, payout numeric, ended_on date, predicted jsonb, actual jsonb,
            overall_score numeric, classification text, campaign_performance numeric,
            reach_reliability numeric, engagement_quality numeric, conversion_performance numeric,
            delivery_reliability numeric, deadline_reliability numeric, expectation text,
            performance_ratio numeric, verdict text, partial_data boolean, data_source text,
            model_version text)
     on conflict (campaign_ref, creator_id) do update set
       overall_score = excluded.overall_score, classification = excluded.classification,
       campaign_performance = excluded.campaign_performance,
       reach_reliability = excluded.reach_reliability,
       engagement_quality = excluded.engagement_quality,
       conversion_performance = excluded.conversion_performance,
       delivery_reliability = excluded.delivery_reliability,
       deadline_reliability = excluded.deadline_reliability, expectation = excluded.expectation,
       performance_ratio = excluded.performance_ratio, verdict = excluded.verdict,
       partial_data = excluded.partial_data, actual = excluded.actual,
       predicted = excluded.predicted, payout = excluded.payout, ended_on = excluded.ended_on,
       model_version = excluded.model_version, created_at = now()`,
    [JSON.stringify(rows)]);
}

/** One ML rating → a performance_ratings row. */
function ratingRow(base, rating, modelVersion) {
  return {
    ...base,
    overall_score: rating.overallScore,
    classification: rating.classification,
    campaign_performance: rating.campaignPerformance,
    reach_reliability: rating.reachReliability,
    engagement_quality: rating.engagementQuality,
    conversion_performance: rating.conversionPerformance,
    delivery_reliability: rating.deliveryReliability,
    deadline_reliability: rating.deadlineReliability,
    expectation: rating.expectation,
    performance_ratio: rating.performanceRatio,
    verdict: rating.verdict,
    partial_data: rating.partialData,
    model_version: modelVersion,
  };
}

/**
 * evaluateCampaign() (UC-14, sequence 5.4.14): the business's final metrics are stored as a
 * 'final' PerformanceSnapshot (saveSnapshot), read back with getLatest(), and sent to the ML
 * service, which rates every creator against their prediction and evaluates the campaign;
 * ratings are stored (saveRating), the campaign becomes COMPLETED (updateStatus), and each
 * creator's long-term intelligence is recalculated (updateScores) (SFR-035..038).
 * results[i]: { creatorId, reach?, engagement?, clicks?, conversions?, deliverablesDelivered?,
 *               daysLate?, payout? }
 */
async function evaluateCampaign(businessId, campaignId, results) {
  const campaign = (await pool.query(
    `select c.*, b.business_name from campaigns c join business_profiles b on b.id = c.business_id
      where c.id = $1 and c.business_id = $2`, [campaignId, businessId])).rows[0];
  if (!campaign) throw new ApiError(404, 'NOT_FOUND', 'Campaign not found');

  // Predictions made for these creators when the campaign was planned.
  const preds = (await pool.query(
    `select m.creator_id, p.ranges from creator_matches m
       join performance_predictions p on p.match_id = m.id
      where m.campaign_id = $1 and m.creator_id = any($2::uuid[])`,
    [campaignId, results.map((r) => r.creatorId)])).rows;
  const predBy = Object.fromEntries(preds.map((p) => [p.creator_id, p.ranges]));
  const missing = results.filter((r) => !predBy[r.creatorId]);
  if (missing.length) {
    throw new ApiError(422, 'NO_PREDICTION',
      'Every creator must come from this campaign\'s AI recommendations (their prediction is needed to rate them)');
  }

  // saveSnapshot() → getLatest(): the final metrics the evaluation is based on.
  await snapshots.saveSnapshot(pool, campaignId, results, { kind: 'final' });
  const latest = (await snapshots.getLatest(pool, campaignId))
    .filter((snap) => predBy[snap.creatorId] && results.some((r) => r.creatorId === snap.creatorId));
  results = latest.map((snap) => ({ ...snap, creatorId: snap.creatorId }));

  const planned = Object.values(campaign.deliverables).reduce((s, n) => s + n, 0);
  const pick = (r) => Object.fromEntries(METRICS.map((m) => [m, r[m] ?? null]));
  const mlReq = {
    campaigns: [{
      campaignId,
      objective: campaign.objective,
      results: results.map((r) => ({
        creatorId: r.creatorId,
        predicted: Object.fromEntries(METRICS.map((m) => [m, predBy[r.creatorId][m]])),
        actual: pick(r),
        delivery: {
          planned,
          delivered: r.deliverablesDelivered ?? null,
          daysLate: r.daysLate ?? null,
        },
      })),
    }],
  };
  const out = await ml.evaluateCampaign(mlReq);
  const { ratings, evaluation } = out.campaigns[0];

  const endedOn = campaign.end_date < new Date().toISOString().slice(0, 10)
    ? campaign.end_date : new Date().toISOString().slice(0, 10);
  const byCreator = Object.fromEntries(results.map((r) => [r.creatorId, r]));
  const rows = ratings.map((rt) => ratingRow({
    campaign_id: campaignId,
    campaign_ref: campaignId,
    creator_id: rt.creatorId,
    campaign_name: campaign.name,
    brand_name: campaign.business_name,
    platform: campaign.platform,
    objective: campaign.objective,
    deliverables: campaign.deliverables,
    payout: byCreator[rt.creatorId].payout ?? null,
    ended_on: endedOn,
    predicted: predBy[rt.creatorId],
    actual: pick(byCreator[rt.creatorId]),
    data_source: 'campaign',
  }, rt, out.ratingVersion));

  const client = await pool.connect();
  try {
    await client.query('begin');
    await client.query('delete from performance_ratings where campaign_id = $1', [campaignId]);
    await saveRating(client, rows);
    await client.query(
      `update campaigns set status = 'COMPLETED', evaluation = $2, completed_at = now(),
          updated_at = now() where id = $1`,
      [campaignId, JSON.stringify(evaluation)]);
    await client.query('commit');
  } catch (e) {
    await client.query('rollback');
    throw e;
  } finally {
    client.release();
  }

  // Historical learning: each creator's long-term score now includes this campaign.
  for (const r of results) {
    await intelligence.analyzeCreator(r.creatorId).catch((e) =>
      console.warn('[ratings] could not refresh intelligence for', r.creatorId, e.message));
  }
  return getCampaignEvaluation(businessId, campaignId);
}

/** Campaign report: final evaluation + every creator's rating. */
async function getCampaignEvaluation(businessId, campaignId) {
  const campaign = (await pool.query(
    'select id, name, status, objective, evaluation, completed_at from campaigns where id = $1 and business_id = $2',
    [campaignId, businessId])).rows[0];
  if (!campaign) throw new ApiError(404, 'NOT_FOUND', 'Campaign not found');
  const { rows } = await pool.query(
    `select r.*, c.display_name from performance_ratings r
       join creator_profiles c on c.id = r.creator_id
      where r.campaign_id = $1 order by r.overall_score desc`, [campaignId]);
  return {
    campaign: {
      id: campaign.id, name: campaign.name, status: campaign.status,
      objective: campaign.objective, completedAt: campaign.completed_at,
    },
    evaluation: campaign.evaluation,
    ratings: rows.map((r) => ({ ...toRating(r), creatorId: r.creator_id, creatorName: r.display_name })),
  };
}

/**
 * Campaign report for a creator who took part (UC-14 step 5): the campaign's final
 * evaluation and only that creator's own rating (other creators' ratings stay private).
 */
async function getCampaignReportForCreator(creatorId, campaignId) {
  const { rows } = await pool.query(
    `select r.*, c.display_name, k.name as c_name, k.status, k.objective, k.evaluation,
            k.completed_at
       from performance_ratings r
       join creator_profiles c on c.id = r.creator_id
       join campaigns k on k.id = r.campaign_id
      where r.campaign_id = $1 and r.creator_id = $2`, [campaignId, creatorId]);
  const r = rows[0];
  if (!r) throw new ApiError(404, 'NOT_FOUND', 'No report for this campaign');
  return {
    campaign: { id: campaignId, name: r.c_name, status: r.status, objective: r.objective,
      completedAt: r.completed_at },
    evaluation: r.evaluation,
    ratings: [{ ...toRating(r), creatorId: r.creator_id, creatorName: r.display_name }],
  };
}

/** PerformanceRating.getHistory(creatorId): long-term score + every past rating. */
async function getHistory(creatorId) {
  const creator = (await pool.query(
    `select c.id, c.display_name, c.niche, c.location, ci.features->'history' as history
       from creator_profiles c left join creator_intelligence ci on ci.creator_id = c.id
      where c.id = $1`, [creatorId])).rows[0];
  if (!creator) throw new ApiError(404, 'NOT_FOUND', 'Creator not found');
  const { rows } = await pool.query(
    'select * from performance_ratings where creator_id = $1 order by ended_on desc', [creatorId]);
  const ratings = rows.map(toRating);
  const n = ratings.length;
  const withDelivery = ratings.filter((r) => r.components.deadlineReliability !== null);
  return {
    creator: { id: creator.id, displayName: creator.display_name, niche: creator.niche, location: creator.location },
    longTerm: creator.history || null,
    stats: {
      completedCampaigns: n,
      onTimeRate: withDelivery.length
        ? withDelivery.filter((r) => r.components.deadlineReliability === 100).length / withDelivery.length
        : null,
      aboveExpectationRate: n ? ratings.filter((r) => r.expectation === 'ABOVE').length / n : null,
      averageScore: n ? Math.round((ratings.reduce((s, r) => s + r.overallScore, 0) / n) * 10) / 10 : null,
    },
    ratings,
  };
}

module.exports = {
  evaluateCampaign, getCampaignEvaluation, getCampaignReportForCreator, getHistory, saveRating,
  ratingRow,
};
