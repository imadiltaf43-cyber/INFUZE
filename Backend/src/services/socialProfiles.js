// UC-04 Link Social Profile (SFR-005 / SFR-006), following the SRDS sequence diagram:
//   validateUrl(url, platform) → saveProfile() → SocialPlatformAPI.fetchProfile(url) +
//   fetchPostMetrics(handle) → CreatorMetric.addObservation(data)
//   opt [platform data unavailable] → the creator uploads their own analytics.
// Retrieved data also gives the creator's niche (detected from their content).
const pool = require('../db');
const { ApiError } = require('../lib/http');
const intelligence = require('./intelligence');
const platformApi = require('./socialPlatformApi');
const { detectNiche } = require('./nicheDetector');

const STALE_DAYS = 7; // API-linked profiles are fetched again after a week (builds history)
// Instagram does not share another account's reach, so it is estimated from engagement with
// the platform's typical reach-per-engagement (ml-service/app/catalog.py: BASE_REACH / BASE_ENGAGEMENT).
const REACH_PER_ENGAGEMENT = { instagram: 0.25 / 0.030, tiktok: 0.45 / 0.045, youtube: 0.20 / 0.0135 };

// Path segments that are not profiles (e.g. instagram.com/p/<post>).
const RESERVED = {
  instagram: ['p', 'reel', 'reels', 'explore', 'stories', 'accounts', 'direct', 'tv'],
  tiktok: [],
  youtube: ['watch', 'shorts', 'results', 'feed', 'playlist'],
};

const PATTERNS = {
  instagram: /^(?:https?:\/\/)?(?:www\.|m\.)?instagram\.com\/([A-Za-z0-9._]{1,30})\/?(?:[?#].*)?$/i,
  tiktok: /^(?:https?:\/\/)?(?:www\.|m\.|vm\.)?tiktok\.com\/@([A-Za-z0-9._]{2,24})\/?(?:[?#].*)?$/i,
  youtube: /^(?:https?:\/\/)?(?:www\.|m\.)?youtube\.com\/(?:@([A-Za-z0-9._-]{3,30})|(?:c|user)\/([A-Za-z0-9._-]{2,100})|channel\/(UC[A-Za-z0-9_-]{22}))\/?(?:[?#].*)?$/i,
};

const LABEL = { instagram: 'Instagram', tiktok: 'TikTok', youtube: 'YouTube' };
const CANONICAL = {
  instagram: (h) => `https://instagram.com/${h}`,
  tiktok: (h) => `https://www.tiktok.com/@${h}`,
  youtube: (h, kind) => (kind === 'channel' ? `https://www.youtube.com/channel/${h}`
    : kind === 'c' ? `https://www.youtube.com/c/${h}` : `https://www.youtube.com/@${h}`),
};

// Typical values used to turn the creator's summary numbers into a metrics snapshot.
const POSTS_PER_WEEK = { instagram: 3, tiktok: 5, youtube: 1.2 };
const COMMENTS_PER_LIKE = { instagram: 0.025, tiktok: 0.012, youtube: 0.04 };

const HOSTS = {
  instagram: /(^|[/.])instagram\.com/i,
  tiktok: /(^|[/.])tiktok\.com/i,
  youtube: /(^|[/.])(youtube\.com|youtu\.be)/i,
};

/** Which platform a URL belongs to, from its domain (or null). */
function detectPlatform(url) {
  const u = String(url).trim();
  return Object.keys(HOSTS).find((p) => HOSTS[p].test(u)) || null;
}

/**
 * validateUrl(url, platform): checks the link is a profile on that platform and returns
 * { handle, url } (canonical). Throws a 400 with a message the app shows under the field.
 */
function validateUrl(url, platform) {
  const raw = String(url || '').trim();
  const m = raw.match(PATTERNS[platform]);
  if (!m) {
    const other = detectPlatform(raw);
    const a = (p) => (p === 'instagram' ? 'an' : 'a');
    const hint = other && other !== platform ? ` (it looks like ${a(other)} ${LABEL[other]} link)` : '';
    throw new ApiError(400, 'BAD_URL',
      `This URL doesn't look like ${a(platform)} ${LABEL[platform]} profile${hint}`);
  }
  if (platform === 'youtube') {
    const [, at, cName, channelId] = m;
    const kind = at ? '@' : channelId ? 'channel' : 'c';
    const handle = at || cName || channelId;
    return { handle, url: CANONICAL.youtube(handle, kind) };
  }
  const handle = m[1].replace(/\.+$/, '');
  if (RESERVED[platform].includes(handle.toLowerCase())) {
    throw new ApiError(400, 'BAD_URL', `Paste your ${LABEL[platform]} profile link, not a post link`);
  }
  return { handle: handle.toLowerCase(), url: CANONICAL[platform](handle.toLowerCase()) };
}

const toProfile = (r) => ({
  id: r.id,
  platform: r.platform,
  handle: r.handle,
  url: r.profile_url,
  dataSource: r.data_source,
  lastSynced: r.last_synced,
  connectedAt: r.created_at,
  displayName: r.display_name,
  avatarUrl: r.avatar_url,
  fetchStatus: r.fetch_status,
  fetchMessage: r.fetch_message,
  stats: r.profile_stats && Object.keys(r.profile_stats).length ? r.profile_stats : null,
  detectedNiche: r.detected_niche,
  nicheConfidence: r.niche_confidence === null ? null : Number(r.niche_confidence),
  latest: r.recorded_at ? {
    recordedAt: r.recorded_at,
    followers: r.followers,
    engagementRate: r.avg_engagement === null ? null : Number(r.avg_engagement),
    avgReach: r.avg_reach,
    postsPerWeek: r.post_count,
  } : null,
  snapshots: Number(r.snapshots || 0),
});

async function listProfiles(creatorId) {
  const { rows } = await pool.query(
    `select sp.*, m.recorded_at, m.followers, m.avg_engagement, m.avg_reach, m.post_count,
            (select count(*) from creator_metrics x where x.profile_id = sp.id) as snapshots
       from social_profiles sp
       left join lateral (select * from creator_metrics where profile_id = sp.id
                           order by recorded_at desc limit 1) m on true
      where sp.creator_id = $1
      order by sp.created_at`,
    [creatorId]
  );
  return rows.map(toProfile);
}

async function getOwnedProfile(creatorId, profileId) {
  const { rows } = await pool.query(
    'select * from social_profiles where id = $1 and creator_id = $2', [profileId, creatorId]);
  if (!rows[0]) throw new ApiError(404, 'NOT_FOUND', 'Social profile not found');
  return rows[0];
}

// ------------------------------------------------------------------ Retrieve Creator Data
/**
 * addObservation(): turns the fetched profile + recent posts into today's metrics snapshot
 * (data_source 'api'), stores the posts, and returns the profile summary shown in the app.
 * Per-post averages use the last 30 days (or the latest 12 posts if fewer than 3 are recent).
 */
async function addObservation(profileRow, data) {
  const { profile, posts } = data;
  const now = Date.now();
  const sorted = [...posts].sort((a, b) => new Date(b.publishedAt) - new Date(a.publishedAt));
  const last30 = sorted.filter((p) => now - new Date(p.publishedAt) <= 30 * 86400e3);
  const sample = last30.length >= 3 ? last30 : sorted.slice(0, 12);
  const mean = (xs) => (xs.length ? xs.reduce((s, x) => s + x, 0) / xs.length : null);
  const sum = (xs) => xs.reduce((s, x) => s + x, 0);
  const val = (key, list) => list.map((p) => p[key]).filter((x) => x !== null && x !== undefined);

  const avgLikes = mean(val('likes', sample));
  const avgComments = mean(val('comments', sample));
  const avgViews = mean(val('views', sample));
  const engagements = (avgLikes ?? 0) + (avgComments ?? 0);
  const avgReach = data.reachSource === 'views' && avgViews !== null
    ? avgViews
    : engagements * REACH_PER_ENGAGEMENT[profileRow.platform];
  const followers = profile.followers;
  // posts per week, from the last 30 days (at least 1 when the creator posted at all)
  const perWeek = last30.length / 4.345;
  const postsPerWeek = last30.length ? Math.max(1, Math.round(perWeek)) : 0;

  if (posts.length) {
    await pool.query(
      `insert into creator_posts (profile_id, external_id, published_at, media_type, caption,
          likes, comments, views)
       select $1, x.external_id, x.published_at, x.media_type, x.caption, x.likes, x.comments, x.views
         from jsonb_to_recordset($2::jsonb) as x(external_id text, published_at timestamptz,
              media_type text, caption text, likes int, comments int, views bigint)
       on conflict (profile_id, external_id) do update set
         likes = excluded.likes, comments = excluded.comments, views = excluded.views,
         caption = excluded.caption, fetched_at = now()`,
      [profileRow.id, JSON.stringify(posts.map((p) => ({
        external_id: p.externalId, published_at: p.publishedAt, media_type: p.mediaType,
        caption: (p.caption || '').slice(0, 2000), likes: p.likes, comments: p.comments, views: p.views,
      })))]);
  }

  await pool.query(
    `insert into creator_metrics (profile_id, recorded_at, followers, avg_reach, avg_likes,
        avg_comments, avg_engagement, post_count, data_source)
     values ($1, current_date, $2, $3, $4, $5, $6, $7, 'api')
     on conflict (profile_id, recorded_at) do update set
       followers = excluded.followers, avg_reach = excluded.avg_reach,
       avg_likes = excluded.avg_likes, avg_comments = excluded.avg_comments,
       avg_engagement = excluded.avg_engagement, post_count = excluded.post_count,
       data_source = 'api'`,
    [profileRow.id, followers, Math.round(avgReach), (avgLikes ?? 0).toFixed(2),
      (avgComments ?? 0).toFixed(2), followers ? (engagements / followers).toFixed(6) : 0, postsPerWeek]);

  return {
    followers,
    totalPosts: profile.totalPosts,
    totalViews: profile.totalViews,
    postsLast30Days: last30.length,
    likesLast30Days: sum(val('likes', last30)),
    commentsLast30Days: sum(val('comments', last30)),
    viewsLast30Days: data.reachSource === 'views' ? sum(val('views', last30)) : null,
    avgLikes: avgLikes === null ? null : Math.round(avgLikes),
    avgComments: avgComments === null ? null : Math.round(avgComments),
    avgReach: Math.round(avgReach),
    reachEstimated: data.reachSource !== 'views',
    engagementRate: followers ? Math.round((engagements / followers) * 1e6) / 1e6 : null,
    sampledPosts: sample.length,
    likesHidden: sample.length > 0 && val('likes', sample).length === 0,
    fetchedAt: new Date().toISOString(),
  };
}

/**
 * Retrieve Creator Data for one linked profile. Never throws for platform problems: returns
 * { status: 'ok', ... } or { status: 'unavailable' | 'error', reason, message }.
 * `applyNiche`: 'always' (the creator just linked it) or 'ifDetected' (background refresh —
 * do not overwrite a niche the creator picked themselves).
 */
async function retrieveCreatorData(creatorId, profileRow, { applyNiche = 'ifDetected' } = {}) {
  let data;
  try {
    data = await platformApi.fetchCreatorData(profileRow.platform, profileRow.handle);
  } catch (e) {
    if (!(e instanceof platformApi.PlatformDataUnavailable)) throw e;
    const status = e.reason === 'API_ERROR' ? 'error' : 'unavailable';
    await pool.query(
      'update social_profiles set fetch_status = $2, fetch_message = $3 where id = $1',
      [profileRow.id, status, e.message]);
    return { status, reason: e.reason, message: e.message };
  }

  const stats = await addObservation(profileRow, data);
  const niche = await detectNiche({
    bio: data.profile.bio,
    captions: data.posts.map((p) => p.caption),
    topics: data.profile.topics,
  });
  await pool.query(
    `update social_profiles set data_source = 'api', last_synced = now(), fetch_status = 'ok',
        fetch_message = null, display_name = $2, bio = $3, avatar_url = $4, profile_stats = $5,
        detected_niche = coalesce($6, detected_niche), niche_confidence = coalesce($7, niche_confidence),
        niche_source = coalesce($8, niche_source)
      where id = $1`,
    [profileRow.id, data.profile.displayName, data.profile.bio, data.profile.avatarUrl,
      JSON.stringify(stats), niche?.niche ?? null, niche?.confidence ?? null, niche?.source ?? null]);

  if (niche) {
    await pool.query(
      `update creator_profiles set niche = $2, niche_source = 'detected', updated_at = now()
        where id = $1 and ($3 or niche is null or niche_source = 'detected')`,
      [creatorId, niche.niche, applyNiche === 'always']);
  }
  return { status: 'ok', stats, detectedNiche: niche };
}

const refreshing = new Set();

/** Fetches again any API-linked profile older than STALE_DAYS, then re-runs the analysis. */
async function refreshStaleProfiles(creatorId) {
  if (refreshing.has(creatorId)) return;
  refreshing.add(creatorId);
  try {
    const { rows } = await pool.query(
      `select * from social_profiles
        where creator_id = $1 and data_source = 'api'
          and (last_synced is null or last_synced < now() - make_interval(days => $2))`,
      [creatorId, STALE_DAYS]);
    if (!rows.length) return;
    let any = false;
    for (const row of rows) {
      any = (await retrieveCreatorData(creatorId, row)).status === 'ok' || any;
    }
    if (any) await refreshIntelligence(creatorId);
  } catch (e) {
    console.warn('[social] background refresh failed:', e.message);
  } finally {
    refreshing.delete(creatorId);
  }
}

/** POST .../refresh — fetch one profile again now. */
async function refreshProfile(creatorId, profileId) {
  const row = await getOwnedProfile(creatorId, profileId);
  const retrieval = await retrieveCreatorData(creatorId, row);
  const analysis = retrieval.status === 'ok' ? await refreshIntelligence(creatorId) : {};
  return { profiles: await listProfiles(creatorId), retrieval, ...analysis };
}

/**
 * linkSocialProfile(): validateUrl() + saveProfile() + Retrieve Creator Data + analysis.
 * Returns { profiles, retrieval, intelligence? }. When retrieval is not 'ok' the profile stays
 * linked and the app asks the creator to upload analytics.
 */
async function linkSocialProfile(creatorId, platform, url) {
  const row = await saveProfile(creatorId, platform, url);
  const retrieval = await retrieveCreatorData(creatorId, row, { applyNiche: 'always' });
  const analysis = retrieval.status === 'ok' ? await refreshIntelligence(creatorId) : {};
  return { profiles: await listProfiles(creatorId), retrieval, ...analysis };
}

/** saveProfile(): links a validated profile URL to the creator (one per platform). */
async function saveProfile(creatorId, platform, url) {
  const { handle, url: canonical } = validateUrl(url, platform);
  const existing = await pool.query(
    'select creator_id from social_profiles where platform = $1 and lower(handle) = lower($2)',
    [platform, handle]);
  if (existing.rows[0]) {
    throw new ApiError(409, 'ALREADY_LINKED', existing.rows[0].creator_id === creatorId
      ? `@${handle} is already connected`
      : `@${handle} is already connected to another INFUZE account`);
  }
  const mine = await pool.query(
    'select 1 from social_profiles where creator_id = $1 and platform = $2', [creatorId, platform]);
  if (mine.rows[0]) {
    throw new ApiError(409, 'PLATFORM_LINKED',
      `You already connected a ${LABEL[platform]} profile. Remove it first to connect another.`);
  }
  const { rows } = await pool.query(
    `insert into social_profiles (creator_id, platform, profile_url, handle, data_source)
     values ($1, $2, $3, $4, 'manual') returning *`,
    [creatorId, platform, canonical, handle]);
  return rows[0];
}

/** Re-runs Creator Intelligence; returns { intelligence } or { analysisError }. */
async function refreshIntelligence(creatorId) {
  try {
    return { intelligence: await intelligence.analyzeCreator(creatorId) };
  } catch (e) {
    if (e.code === 'NO_METRICS') {
      await pool.query('delete from creator_intelligence where creator_id = $1', [creatorId]);
      return { intelligence: null };
    }
    return { intelligence: null, analysisError: e.message };
  }
}

/**
 * Upload Creator Analytics: the creator's own numbers become a metrics snapshot for today
 * (marked as creator-provided), then the intelligence is recalculated.
 */
async function uploadAnalytics(creatorId, profileId, d) {
  const profile = await getOwnedProfile(creatorId, profileId);
  const p = profile.platform;
  const postsPerMonth = d.postsPerMonth ?? Math.round(POSTS_PER_WEEK[p] * 4.345);
  const engagements = d.followers * (d.engagementRate / 100); // likes + comments per post
  const likes = engagements / (1 + COMMENTS_PER_LIKE[p]);
  await pool.query(
    `insert into creator_metrics (profile_id, recorded_at, followers, avg_reach, avg_likes,
        avg_comments, avg_engagement, post_count, data_source)
     values ($1, current_date, $2, $3, $4, $5, $6, $7, 'manual')
     on conflict (profile_id, recorded_at) do update set
       followers = excluded.followers, avg_reach = excluded.avg_reach,
       avg_likes = excluded.avg_likes, avg_comments = excluded.avg_comments,
       avg_engagement = excluded.avg_engagement, post_count = excluded.post_count`,
    [profileId, d.followers, Math.round(d.monthlyReach / Math.max(postsPerMonth, 1)),
      likes.toFixed(2), (engagements - likes).toFixed(2), (d.engagementRate / 100).toFixed(6),
      Math.max(1, Math.round(postsPerMonth / 4.345))]);
  await pool.query(
    `update social_profiles set last_synced = now(), data_source = 'manual' where id = $1`,
    [profileId]);
  return { profiles: await listProfiles(creatorId), ...(await refreshIntelligence(creatorId)) };
}

async function removeProfile(creatorId, profileId) {
  await getOwnedProfile(creatorId, profileId);
  await pool.query('delete from social_profiles where id = $1', [profileId]);
  return { profiles: await listProfiles(creatorId), ...(await refreshIntelligence(creatorId)) };
}

module.exports = {
  validateUrl, detectPlatform, listProfiles, saveProfile, linkSocialProfile, refreshProfile,
  refreshStaleProfiles, retrieveCreatorData, addObservation, uploadAnalytics, removeProfile,
  availability: platformApi.availability,
};
