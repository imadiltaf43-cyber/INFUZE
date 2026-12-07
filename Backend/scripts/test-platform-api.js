// Offline check of SocialPlatformAPI parsing + niche detection (no network, no keys needed).
// Stubs fetch() with responses shaped like the YouTube Data API v3 and Instagram Graph API
// Business Discovery documentation.   npm run test:platform
const assert = require('assert');

process.env.YOUTUBE_API_KEY = 'test-key';
process.env.IG_ACCESS_TOKEN = 'test-token';
process.env.IG_BUSINESS_ACCOUNT_ID = '17841400000000000';
delete process.env.OPENAI_API_KEY; // keyword niche detection

const days = (n) => new Date(Date.now() - n * 86400e3).toISOString();
const json = (body, status = 200) => ({ ok: status < 400, status, json: async () => body });

const routes = {
  'youtube/channels': (q) => (q.get('forHandle') === '@techwithali' ? json({
    items: [{
      id: 'UCaaaaaaaaaaaaaaaaaaaaaa',
      snippet: { title: 'Tech With Ali', description: 'Phone reviews, unboxing and gadget tips in Urdu.',
        thumbnails: { default: { url: 'https://yt3.example/ali.jpg' } } },
      statistics: { subscriberCount: '245000', videoCount: '412', viewCount: '38000000', hiddenSubscriberCount: false },
      topicDetails: { topicCategories: ['https://en.wikipedia.org/wiki/Technology'] },
      contentDetails: { relatedPlaylists: { uploads: 'UUaaaa' } },
    }],
  }) : json({ items: [] })),
  'youtube/playlistItems': () => json({ items: [1, 2, 3, 4].map((i) => ({ contentDetails: { videoId: `v${i}` } })) }),
  'youtube/videos': () => json({
    items: [
      { id: 'v1', snippet: { publishedAt: days(3), title: 'Samsung S25 unboxing', tags: ['tech', 'smartphone'] }, statistics: { viewCount: '52000', likeCount: '3100', commentCount: '240' } },
      { id: 'v2', snippet: { publishedAt: days(10), title: 'Best budget phone review', tags: ['review'] }, statistics: { viewCount: '48000', likeCount: '2800', commentCount: '200' } },
      { id: 'v3', snippet: { publishedAt: days(20), title: 'Laptop buying guide', tags: [] }, statistics: { viewCount: '40000', likeCount: '2500', commentCount: '150' } },
      { id: 'v4', snippet: { publishedAt: days(45), title: 'Old gadget', tags: [] }, statistics: { viewCount: '30000', likeCount: '1000', commentCount: '90' } },
    ],
  }),
  instagram: (q) => (q.get('fields').includes('username(glow.by.hira)') ? json({
    business_discovery: {
      id: '1789', username: 'glow.by.hira', name: 'Hira | Skincare',
      biography: 'Skincare routines & honest makeup reviews 💄 Lahore',
      profile_picture_url: 'https://ig.example/hira.jpg', followers_count: 58000, media_count: 640,
      media: { data: [
        { id: 'm1', caption: 'My night skincare routine #skincare #glow', like_count: 2400, comments_count: 85, timestamp: days(2), media_type: 'VIDEO', media_product_type: 'REELS' },
        { id: 'm2', caption: 'Bridal makeup look ✨ #makeup', like_count: 3100, comments_count: 120, timestamp: days(6), media_type: 'IMAGE' },
        { id: 'm3', caption: 'Sunscreen review', like_count: 1900, comments_count: 60, timestamp: days(12), media_type: 'CAROUSEL_ALBUM' },
      ] },
    },
  }) : json({ error: { message: 'Invalid user id', code: 110, error_subcode: 2207013 } }, 400)),
};

global.fetch = async (url) => {
  const u = new URL(url);
  if (u.hostname === 'www.googleapis.com') return routes[`youtube/${u.pathname.split('/').pop()}`](u.searchParams);
  if (u.hostname === 'graph.facebook.com') return routes.instagram(u.searchParams);
  throw new Error(`unexpected ${url}`);
};

const api = require('../src/services/socialPlatformApi');
const { detectNiche } = require('../src/services/nicheDetector');

(async () => {
  const yt = await api.fetchCreatorData('youtube', 'techwithali');
  assert.equal(yt.profile.followers, 245000);
  assert.equal(yt.profile.totalPosts, 412);
  assert.equal(yt.posts.length, 4);
  assert.equal(yt.posts[0].views, 52000);
  assert.equal(yt.reachSource, 'views');
  const ytNiche = await detectNiche({ bio: yt.profile.bio, captions: yt.posts.map((p) => p.caption), topics: yt.profile.topics });
  assert.equal(ytNiche.niche, 'Tech');
  console.log('YouTube   ok:', yt.profile.displayName, yt.profile.followers, 'subs ·', ytNiche);

  await assert.rejects(api.fetchCreatorData('youtube', 'nobody'), (e) => e.reason === 'NOT_FOUND');

  const ig = await api.fetchCreatorData('instagram', 'glow.by.hira');
  assert.equal(ig.profile.followers, 58000);
  assert.equal(ig.posts[0].mediaType, 'REEL');
  assert.equal(ig.reachSource, 'estimated');
  const igNiche = await detectNiche({ bio: ig.profile.bio, captions: ig.posts.map((p) => p.caption), topics: [] });
  assert.equal(igNiche.niche, 'Beauty');
  console.log('Instagram ok:', ig.profile.displayName, ig.profile.followers, 'followers ·', igNiche);

  await assert.rejects(api.fetchCreatorData('instagram', 'personal.account'),
    (e) => e.reason === 'NOT_BUSINESS_ACCOUNT');
  await assert.rejects(api.fetchCreatorData('tiktok', 'someone'), (e) => e.reason === 'NOT_SUPPORTED');

  delete process.env.YOUTUBE_API_KEY;
  await assert.rejects(api.fetchCreatorData('youtube', 'techwithali'), (e) => e.reason === 'NOT_CONFIGURED');
  console.log('Fallback paths ok (not found, personal IG account, TikTok, missing key)');
})().catch((e) => {
  console.error('FAILED:', e.message);
  process.exitCode = 1;
});
