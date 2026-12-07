// Creator Intelligence (Module 2): collects a creator's metrics, asks the ML service to
// analyse them, and stores the result in creator_intelligence.
const pool = require('../db');
const ml = require('./mlClient');
const { ApiError } = require('../lib/http');

/** Social profiles + up to 26 weekly snapshots each, in the ML service's request format. */
async function loadMetricsPayload(creatorId) {
  const { rows } = await pool.query(
    `select sp.id, sp.platform, sp.audience,
            coalesce(json_agg(json_build_object(
              'recordedAt', m.recorded_at, 'followers', m.followers, 'avgReach', m.avg_reach,
              'avgLikes', m.avg_likes, 'avgComments', m.avg_comments, 'postCount', m.post_count)
              order by m.recorded_at) filter (where m.id is not null), '[]') as metrics
       from social_profiles sp
       left join lateral (
         select * from creator_metrics cm where cm.profile_id = sp.id
         order by cm.recorded_at desc limit 26
       ) m on true
      where sp.creator_id = $1
      group by sp.id`,
    [creatorId]
  );
  // Post-campaign ratings → long-term creator intelligence (Module 7 historical learning).
  const ratings = (await pool.query(
    'select overall_score, performance_ratio, ended_on from performance_ratings where creator_id = $1',
    [creatorId])).rows;
  return {
    creatorId,
    ratings: ratings.map((r) => ({
      overallScore: Number(r.overall_score),
      performanceRatio: Number(r.performance_ratio),
      endedOn: r.ended_on,
    })),
    profiles: rows.map((r) => ({
      platform: r.platform,
      audience: r.audience,
      metrics: r.metrics.map((m) => ({ ...m, avgLikes: Number(m.avgLikes), avgComments: Number(m.avgComments) })),
    })),
  };
}

const toIntelligence = (r) =>
  r && {
    creatorId: r.creator_id,
    audienceQuality: Number(r.audience_quality),
    engagementReliability: Number(r.engagement_reliability),
    reachReliability: Number(r.reach_reliability),
    growthStability: Number(r.growth_stability),
    overallScore: Number(r.overall_score),
    riskLevel: r.risk_level,
    anomalyScore: r.anomaly_score === null ? null : Number(r.anomaly_score),
    riskSignals: r.risk_signals,
    segment: r.segment,
    engagementPercentile: r.features?.engagementPercentile ?? null,
    historyScore: r.features?.history?.score ?? null,
    pastCampaigns: r.features?.history?.campaigns ?? 0,
    longTerm: r.features?.history ?? null, // { campaigns, score, classification, trend, ... }
    confidence: r.features?.confidence ?? null,
    limitedHistory: r.features?.limitedHistory ?? false,
    weeksOfData: r.features?.weeks_of_data ?? null,
    modelVersion: r.model_version,
    updatedAt: r.updated_at,
  };

/**
 * analyzeCreator(): runs the ML analysis for one creator and saves it.
 * Throws 404 if the creator does not exist, 422 if there are no metrics yet.
 */
async function analyzeCreator(creatorId) {
  const exists = await pool.query('select 1 from creator_profiles where id = $1', [creatorId]);
  if (!exists.rows.length) throw new ApiError(404, 'NOT_FOUND', 'Creator not found');

  const payload = await loadMetricsPayload(creatorId);
  if (!payload.profiles.some((p) => p.metrics.length)) {
    throw new ApiError(422, 'NO_METRICS',
      'Connect a social profile or upload analytics before running the analysis');
  }
  const result = await ml.analyzeCreator(payload);
  return updateScores(creatorId, result);
}

/** updateScores(): stores the ML result (scores, risk, segment, features) for the creator. */
async function updateScores(creatorId, result) {
  const s = result.scores;
  // Engineered features + a few display values the app needs later.
  const features = {
    ...result.features,
    engagementPercentile: result.engagementPercentile,
    history: result.history,
    confidence: result.confidence,
    anomalyPercentile: result.risk.anomalyPercentile,
    limitedHistory: result.limitedHistory ?? false,
  };
  const { rows } = await pool.query(
    `insert into creator_intelligence
       (creator_id, audience_quality, engagement_reliability, reach_reliability, growth_stability,
        risk_level, anomaly_score, risk_signals, segment, overall_score, features, model_version,
        updated_at)
     values ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, now())
     on conflict (creator_id) do update set
       audience_quality = excluded.audience_quality,
       engagement_reliability = excluded.engagement_reliability,
       reach_reliability = excluded.reach_reliability,
       growth_stability = excluded.growth_stability,
       risk_level = excluded.risk_level,
       anomaly_score = excluded.anomaly_score,
       risk_signals = excluded.risk_signals,
       segment = excluded.segment,
       overall_score = excluded.overall_score,
       features = excluded.features,
       model_version = excluded.model_version,
       updated_at = now()
     returning *`,
    [creatorId, s.audienceQuality, s.engagementReliability, s.reachReliability,
      s.growthStability, result.risk.level, result.risk.anomalyScore,
      JSON.stringify(result.risk.signals), result.segment, s.overall,
      JSON.stringify(features), result.modelVersion]
  );
  return toIntelligence(rows[0]);
}

/**
 * isUpToDate(): the stored intelligence is newer than the creator's latest metrics snapshot
 * and latest performance rating.
 */
async function isUpToDate(creatorId) {
  const r = (await pool.query(
    `select ci.updated_at,
            (select max(m.recorded_at) from creator_metrics m
               join social_profiles sp on sp.id = m.profile_id
              where sp.creator_id = $1) as last_metric,
            (select max(created_at) from performance_ratings where creator_id = $1) as last_rating
       from creator_profiles c
       left join creator_intelligence ci on ci.creator_id = c.id
      where c.id = $1`,
    [creatorId]
  )).rows[0];
  if (!r || !r.last_metric) return true; // nothing to analyse yet
  if (!r.updated_at) return false;
  const analysed = new Date(r.updated_at);
  const metricDay = new Date(r.last_metric);
  return metricDay <= analysed && (!r.last_rating || new Date(r.last_rating) <= analysed);
}

/**
 * getSummary(role): everything the Creator Intelligence Profile screen shows (UC-05).
 * Re-analyses first when the stored intelligence is out of date. A business sees the scores
 * and a summarised reliability indicator (risk level) only; the internal anomaly score and
 * risk signals are shown to the creator themselves (SRDS 4.2.1.2).
 */
async function getSummary(creatorId, role = 'creator') {
  if (!(await isUpToDate(creatorId))) {
    try {
      await analyzeCreator(creatorId);
    } catch (e) {
      console.warn('[intelligence] refresh failed:', e.message);
    }
  }
  const summary = await loadSummary(creatorId);
  if (role === 'business' && summary.intelligence) {
    summary.intelligence = { ...summary.intelligence, anomalyScore: null, riskSignals: [] };
  }
  return summary;
}

async function loadSummary(creatorId) {
  const creator = (await pool.query(
    `select c.id, c.display_name, c.niche, c.location, c.bio, c.price_per_post, ci.*
       from creator_profiles c
       left join creator_intelligence ci on ci.creator_id = c.id
      where c.id = $1`,
    [creatorId]
  )).rows[0];
  if (!creator) throw new ApiError(404, 'NOT_FOUND', 'Creator not found');

  const profiles = (await pool.query(
    `select sp.id, sp.platform, sp.handle, sp.profile_url, sp.data_source, sp.audience,
            sp.last_synced
       from social_profiles sp where sp.creator_id = $1
      order by sp.created_at`,
    [creatorId]
  )).rows;

  // Weekly totals across platforms (follower growth chart) and the latest 4 weeks of the
  // primary profile (post-level verification table).
  const weekly = (await pool.query(
    `select m.recorded_at, sum(m.followers)::int as followers,
            sum(m.avg_reach)::int as reach,
            round(sum(m.avg_likes + m.avg_comments) / nullif(sum(m.followers), 0), 5) as engagement
       from creator_metrics m join social_profiles sp on sp.id = m.profile_id
      where sp.creator_id = $1
      group by m.recorded_at order by m.recorded_at`,
    [creatorId]
  )).rows;

  const latestByProfile = (await pool.query(
    `select distinct on (sp.id) sp.id, m.followers
       from social_profiles sp join creator_metrics m on m.profile_id = sp.id
      where sp.creator_id = $1
      order by sp.id, m.recorded_at desc`,
    [creatorId]
  )).rows;
  const followersOf = Object.fromEntries(latestByProfile.map((r) => [r.id, r.followers]));
  const primary = [...profiles].sort((a, b) => (followersOf[b.id] || 0) - (followersOf[a.id] || 0))[0];

  const recent = primary ? (await pool.query(
    `select recorded_at, avg_likes, avg_comments, avg_reach, post_count, followers
       from creator_metrics where profile_id = $1 order by recorded_at desc limit 4`,
    [primary.id]
  )).rows : [];

  const first = weekly[0];
  const last = weekly[weekly.length - 1];
  const monthAgo = weekly[Math.max(0, weekly.length - 5)];
  return {
    creator: {
      id: creator.id,
      displayName: creator.display_name,
      niche: creator.niche,
      location: creator.location,
      bio: creator.bio,
      pricePerPost: creator.price_per_post === null ? null : Number(creator.price_per_post),
    },
    profiles: profiles.map((p) => ({
      id: p.id,
      platform: p.platform,
      handle: p.handle,
      url: p.profile_url,
      dataSource: p.data_source,
      lastSynced: p.last_synced,
      followers: followersOf[p.id] ?? null,
      audience: p.audience,
    })),
    summary: last ? {
      totalFollowers: last.followers,
      monthlyGrowth: monthAgo && monthAgo.followers ? last.followers / monthAgo.followers - 1 : null,
      growth6m: first && first.followers ? last.followers / first.followers - 1 : null,
      engagementRate: Number(last.engagement),
    } : null,
    intelligence: creator.creator_id ? toIntelligence(creator) : null,
    followerHistory: weekly.map((w) => ({ date: w.recorded_at, followers: w.followers })),
    recentPosts: recent.map((r) => ({
      weekOf: r.recorded_at,
      platform: primary.platform,
      avgLikes: Math.round(Number(r.avg_likes)),
      avgComments: Math.round(Number(r.avg_comments)),
      avgReach: r.avg_reach,
      posts: r.post_count,
    })),
  };
}

async function creatorIdForUser(userId) {
  const r = await pool.query('select id from creator_profiles where user_id = $1', [userId]);
  return r.rows[0]?.id ?? null;
}

module.exports = {
  analyzeCreator, updateScores, isUpToDate, getSummary, creatorIdForUser, loadMetricsPayload,
};
