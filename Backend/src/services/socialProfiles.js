// UC-04 Link Social Profile (SFR-005 / SFR-006).
// SocialProfile.validateUrl(url, platform) and saveProfile() from the SRDS class diagram,
// plus the "Upload Creator Analytics" fallback used while platform API access is not granted.
const pool = require('../db');
const { ApiError } = require('../lib/http');
const intelligence = require('./intelligence');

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
  await pool.query(
    `insert into social_profiles (creator_id, platform, profile_url, handle, data_source)
     values ($1, $2, $3, $4, 'manual')`,
    [creatorId, platform, canonical, handle]);
  return listProfiles(creatorId);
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
  await pool.query('update social_profiles set last_synced = now() where id = $1', [profileId]);
  return { profiles: await listProfiles(creatorId), ...(await refreshIntelligence(creatorId)) };
}

async function removeProfile(creatorId, profileId) {
  await getOwnedProfile(creatorId, profileId);
  await pool.query('delete from social_profiles where id = $1', [profileId]);
  return { profiles: await listProfiles(creatorId), ...(await refreshIntelligence(creatorId)) };
}

module.exports = { validateUrl, detectPlatform, listProfiles, saveProfile, uploadAnalytics, removeProfile };
