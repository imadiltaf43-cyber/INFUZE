// SocialPlatformAPI (SRDS class diagram): fetchProfile(url) + fetchPostMetrics(handle) for
// UC-04 "Retrieve Creator Data". Only authorized, official APIs are used (SFR-006):
//   YouTube   — YouTube Data API v3 with an API key (public channel + video statistics)
//   Instagram — Instagram Graph API "Business Discovery" (public Business/Creator accounts),
//               called with our own Instagram Business account's access token
//   TikTok    — no official API can look up another account, so the creator uploads analytics
// When data cannot be retrieved, a PlatformDataUnavailable error says why, and the creator is
// asked to upload their own analytics (the UC-04 exception path).

class PlatformDataUnavailable extends Error {
  /** reason: NOT_SUPPORTED | NOT_CONFIGURED | NOT_FOUND | NOT_BUSINESS_ACCOUNT | API_ERROR */
  constructor(reason, message) {
    super(message);
    this.reason = reason;
  }
}

const TIMEOUT_MS = 15_000;
const POSTS_TO_FETCH = 25;

async function getJson(url) {
  let res;
  try {
    res = await fetch(url, { signal: AbortSignal.timeout(TIMEOUT_MS) });
  } catch (e) {
    throw new PlatformDataUnavailable('API_ERROR', 'The platform did not respond. Try again later.');
  }
  const body = await res.json().catch(() => ({}));
  return { ok: res.ok, status: res.status, body };
}

// ------------------------------------------------------------------------------- YouTube
const YT = 'https://www.googleapis.com/youtube/v3';

async function ytGet(path, params) {
  const qs = new URLSearchParams({ ...params, key: process.env.YOUTUBE_API_KEY });
  const { ok, body } = await getJson(`${YT}/${path}?${qs}`);
  if (!ok) {
    const reason = body?.error?.errors?.[0]?.reason;
    console.warn('[youtube]', path, reason || body?.error?.message);
    if (reason === 'quotaExceeded') {
      throw new PlatformDataUnavailable('API_ERROR', 'YouTube data limit reached for today. Try again tomorrow.');
    }
    throw new PlatformDataUnavailable('API_ERROR', 'YouTube could not be reached. Try again later.');
  }
  return body;
}

const CHANNEL_PARTS = 'snippet,statistics,topicDetails,contentDetails';

/** Finds the channel for a handle (@name), legacy username, custom /c/ name or channel id. */
async function ytFindChannel(handle) {
  if (/^UC[A-Za-z0-9_-]{22}$/.test(handle)) {
    return (await ytGet('channels', { part: CHANNEL_PARTS, id: handle })).items?.[0];
  }
  let ch = (await ytGet('channels', { part: CHANNEL_PARTS, forHandle: `@${handle}` })).items?.[0];
  if (!ch) ch = (await ytGet('channels', { part: CHANNEL_PARTS, forUsername: handle })).items?.[0];
  return ch;
}

async function fetchYouTube(handle) {
  const ch = await ytFindChannel(handle);
  if (!ch) throw new PlatformDataUnavailable('NOT_FOUND', `No YouTube channel found for @${handle}`);
  const st = ch.statistics || {};
  const profile = {
    externalId: ch.id,
    displayName: ch.snippet?.title ?? null,
    bio: ch.snippet?.description ?? null,
    avatarUrl: ch.snippet?.thumbnails?.default?.url ?? null,
    followers: st.hiddenSubscriberCount ? null : Number(st.subscriberCount || 0),
    totalPosts: Number(st.videoCount || 0),
    totalViews: Number(st.viewCount || 0),
    // e.g. https://en.wikipedia.org/wiki/Video_game_culture → "Video game culture"
    topics: (ch.topicDetails?.topicCategories || [])
      .map((u) => decodeURIComponent(u.split('/').pop()).replace(/_/g, ' ')),
  };
  if (profile.followers === null) {
    throw new PlatformDataUnavailable('NOT_FOUND', 'This channel hides its subscriber count');
  }

  // fetchPostMetrics(): latest uploads with their statistics.
  const uploads = ch.contentDetails?.relatedPlaylists?.uploads;
  let posts = [];
  if (uploads) {
    const items = (await ytGet('playlistItems', {
      part: 'contentDetails', playlistId: uploads, maxResults: String(POSTS_TO_FETCH),
    }).catch(() => ({ items: [] }))).items || [];
    const ids = items.map((i) => i.contentDetails.videoId).join(',');
    if (ids) {
      const videos = (await ytGet('videos', { part: 'snippet,statistics', id: ids })).items || [];
      posts = videos.map((v) => ({
        externalId: v.id,
        publishedAt: v.snippet.publishedAt,
        mediaType: 'VIDEO',
        caption: [v.snippet.title, (v.snippet.tags || []).join(' '), (v.snippet.description || '').slice(0, 300)]
          .join(' \n'),
        likes: v.statistics.likeCount === undefined ? null : Number(v.statistics.likeCount),
        comments: v.statistics.commentCount === undefined ? null : Number(v.statistics.commentCount),
        views: v.statistics.viewCount === undefined ? null : Number(v.statistics.viewCount),
      }));
    }
  }
  return { profile, posts, reachSource: 'views' };
}

// ----------------------------------------------------------------------------- Instagram
async function fetchInstagram(handle) {
  const token = process.env.IG_ACCESS_TOKEN;
  const igUserId = process.env.IG_BUSINESS_ACCOUNT_ID;
  const version = process.env.IG_GRAPH_VERSION || 'v23.0';
  const media = `media.limit(${POSTS_TO_FETCH}){id,caption,like_count,comments_count,timestamp,media_type,media_product_type}`;
  const fields = `business_discovery.username(${handle}){username,name,biography,profile_picture_url,followers_count,media_count,${media}}`;
  const qs = new URLSearchParams({ fields, access_token: token });
  const { ok, body } = await getJson(`https://graph.facebook.com/${version}/${igUserId}?${qs}`);
  if (!ok) {
    const err = body?.error || {};
    console.warn('[instagram]', err.code, err.error_subcode, err.message);
    // 110 / 2207013: the username is not a Business/Creator account (or does not exist).
    if (err.code === 110 || err.error_subcode === 2207013 || /cannot be found|Invalid user id/i.test(err.message || '')) {
      throw new PlatformDataUnavailable('NOT_BUSINESS_ACCOUNT',
        `Instagram only shares data for public Business or Creator accounts. Switch @${handle} to a Professional account, or upload your analytics.`);
    }
    if (err.code === 190) {
      throw new PlatformDataUnavailable('NOT_CONFIGURED', 'Instagram access has expired on the server. Upload your analytics for now.');
    }
    // 10 / 200: the server's token lacks a required permission (instagram_manage_insights, ads_read…).
    if (err.code === 10 || err.code === 200) {
      console.warn(/blocked/i.test(err.message || '')
        ? '[instagram] Meta has blocked API access for this app; check the app dashboard (Alerts)'
        : '[instagram] IG_ACCESS_TOKEN is missing a Business Discovery permission (see .env.example)');
      throw new PlatformDataUnavailable('NOT_CONFIGURED', 'Automatic Instagram data is not fully set up on this server yet. Upload your analytics for now.');
    }
    throw new PlatformDataUnavailable('API_ERROR', 'Instagram could not be reached. Try again later.');
  }
  const bd = body.business_discovery;
  if (!bd) throw new PlatformDataUnavailable('NOT_FOUND', `No Instagram account found for @${handle}`);
  return {
    profile: {
      externalId: bd.id,
      displayName: bd.name ?? null,
      bio: bd.biography ?? null,
      avatarUrl: bd.profile_picture_url ?? null,
      followers: Number(bd.followers_count || 0),
      totalPosts: Number(bd.media_count || 0),
      totalViews: null,
      topics: [],
    },
    posts: (bd.media?.data || []).map((m) => ({
      externalId: m.id,
      publishedAt: m.timestamp,
      mediaType: m.media_product_type === 'REELS' ? 'REEL' : m.media_type,
      caption: m.caption ?? '',
      // like_count is missing when the owner hides like counts.
      likes: m.like_count === undefined ? null : Number(m.like_count),
      comments: m.comments_count === undefined ? null : Number(m.comments_count),
      views: null,
    })),
    // Reach of another account's posts is private on Instagram; it is estimated from engagement.
    reachSource: 'estimated',
  };
}

// --------------------------------------------------------------------------------- public
/** Which platforms the server can fetch from right now (keys present). */
function availability() {
  return {
    youtube: Boolean(process.env.YOUTUBE_API_KEY),
    instagram: Boolean(process.env.IG_ACCESS_TOKEN && process.env.IG_BUSINESS_ACCOUNT_ID),
    tiktok: false,
  };
}

/**
 * fetchProfile(url) + fetchPostMetrics(handle) in one call.
 * Returns { profile, posts, reachSource }; throws PlatformDataUnavailable.
 */
async function fetchCreatorData(platform, handle) {
  const label = { instagram: 'Instagram', tiktok: 'TikTok', youtube: 'YouTube' }[platform];
  if (platform === 'tiktok') {
    throw new PlatformDataUnavailable('NOT_SUPPORTED',
      'TikTok does not let apps read other accounts\' statistics. Upload your analytics from TikTok Studio.');
  }
  if (!availability()[platform]) {
    throw new PlatformDataUnavailable('NOT_CONFIGURED',
      `Automatic ${label} data is not set up on this server yet. Upload your analytics for now.`);
  }
  return platform === 'youtube' ? fetchYouTube(handle) : fetchInstagram(handle);
}

module.exports = { fetchCreatorData, availability, PlatformDataUnavailable };
