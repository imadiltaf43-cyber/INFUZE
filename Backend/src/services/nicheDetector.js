// Niche detection from a creator's own content (bio, captions / video titles, hashtags and
// YouTube topic categories). Uses OpenAI when OPENAI_API_KEY is set, otherwise (or if it
// fails) a weighted keyword classifier over the catalog niches.
const catalog = require('../lib/catalog');
const llm = require('./llm');

// Words and hashtags per niche (English + common Roman Urdu used by Pakistani creators).
const KEYWORDS = {
  Beauty: ['makeup', 'skincare', 'skin care', 'beauty', 'cosmetic', 'serum', 'lipstick', 'foundation',
    'glow', 'haircare', 'hair care', 'nails', 'grwm', 'get ready with me', 'mua', 'bridal makeup',
    'sunscreen', 'moisturizer', 'mehndi'],
  Fashion: ['fashion', 'outfit', 'ootd', 'style', 'styling', 'lawn', 'kurta', 'shalwar', 'dupatta',
    'pret', 'wear', 'lookbook', 'haul', 'designer', 'streetwear', 'shoes', 'sneakers', 'menswear',
    'eid collection', 'unstitched'],
  Food: ['food', 'recipe', 'cooking', 'kitchen', 'foodie', 'street food', 'biryani', 'karahi', 'nihari',
    'restaurant', 'food review', 'taste', 'khana', 'baking', 'dessert', 'chai', 'bbq', 'mukbang', 'eats'],
  Tech: ['tech', 'technology', 'unboxing', 'smartphone', 'phone', 'iphone', 'samsung', 'android',
    'gadget', 'laptop', 'pc build', 'tech review', 'camera', 'specs', 'ai', 'artificial intelligence',
    'coding', 'programming', 'developer', 'software', 'app', 'apps', 'startup', 'graphic design',
    'graphic designer', 'branddesign', 'brand design', 'logo design', 'ui', 'ux', 'figma', 'photoshop',
    'web design'],
  Fitness: ['fitness', 'workout', 'gym', 'exercise', 'training', 'protein', 'weight loss', 'fat loss',
    'muscle', 'bodybuilding', 'yoga', 'cardio', 'diet', 'meal prep', 'calisthenics', 'running', 'run',
    'runner', 'marathon', 'sport', 'athlete', 'football', 'cricket', 'basketball', 'tennis', 'athletics'],
  Travel: ['travel', 'trip', 'tour', 'explore', 'hunza', 'skardu', 'naran', 'swat', 'northern areas',
    'road trip', 'hiking', 'trek', 'hotel', 'vacation', 'wanderlust', 'backpacking', 'safar'],
  Lifestyle: ['lifestyle', 'vlog', 'daily vlog', 'day in my life', 'routine', 'family vlog', 'home',
    'decor', 'shopping', 'life update', 'minimal', 'morning routine'],
  Gaming: ['gaming', 'gamer', 'gameplay', 'pubg', 'free fire', 'fortnite', 'minecraft', 'gta', 'fifa',
    'valorant', 'call of duty', 'stream', 'esports', 'tournament', 'playstation', 'xbox', 'walkthrough', "let's play"],
  Education: ['education', 'study', 'exam', 'lecture', 'tutorial', 'learn', 'learning', 'explained',
    'course', 'mdcat', 'ecat', 'css exam', 'class', 'notes', 'science', 'math', 'english', 'ielts',
    'how to', 'tips', 'university', 'campus', 'student', 'studentlife', 'seminar', 'workshop',
    'college', 'school', 'webinar', 'graduation', 'scholarship'],
  Comedy: ['comedy', 'funny', 'prank', 'sketch', 'meme', 'jokes', 'parody', 'roast', 'standup',
    'stand up', 'mazaaq', 'mazahiya', 'lol', 'reaction', 'skit'],
  Parenting: ['parenting', 'mom', 'mother', 'baby', 'kids', 'toddler', 'pregnancy', 'newborn',
    'family', 'motherhood', 'dad', 'children', 'ammi'],
  Finance: ['finance', 'money', 'invest', 'investing', 'stocks', 'psx', 'crypto', 'saving', 'budget',
    'business', 'income', 'freelancing', 'trading', 'mutual fund', 'earn online', 'personal finance'],
};

// YouTube topicCategories (Wikipedia page names) → niche.
const TOPICS = [
  [/video game|action game|role-playing|strategy game|sports game|simulation video|puzzle video|music video game|casual game/i, 'Gaming'],
  [/fashion/i, 'Fashion'],
  [/physical attractiveness|beauty|cosmetic/i, 'Beauty'],
  [/food|cooking|recipe/i, 'Food'],
  [/physical fitness|sport|bodybuilding|exercise/i, 'Fitness'],
  [/tourism|travel/i, 'Travel'],
  [/technology|electronics|computer/i, 'Tech'],
  [/knowledge|education|science/i, 'Education'],
  [/humou?r|comedy/i, 'Comedy'],
  [/business|finance|economics/i, 'Finance'],
  [/lifestyle|hobby|pet/i, 'Lifestyle'],
  [/parent|family/i, 'Parenting'],
];

const escape = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
// Whole words only (optional plural), so "ai" does not match "Air" and "mom" not "moments".
const PATTERNS = Object.fromEntries(Object.entries(KEYWORDS).map(([niche, words]) => [
  niche, words.map((w) => new RegExp(`(^|[^a-z0-9])#?${escape(w.trim())}(?:s|es)?(?![a-z0-9])`, 'gi')),
]));

function countHits(text, niche) {
  return PATTERNS[niche].reduce((n, re) => n + ((text.match(re) || []).length), 0);
}

/** Keyword classifier: bio ×2, each caption ×1 (max 3 hits per caption), topics ×3. */
function detectWithKeywords({ bio, captions = [], topics = [] }) {
  const scores = Object.fromEntries(catalog.niches.map((n) => [n, 0]));
  for (const niche of catalog.niches) {
    if (!PATTERNS[niche]) continue;
    scores[niche] += 2 * countHits(` ${bio || ''} `, niche);
    for (const c of captions) scores[niche] += Math.min(3, countHits(` ${c || ''} `, niche));
  }
  for (const t of topics) {
    const hit = TOPICS.find(([re]) => re.test(t));
    if (hit && scores[hit[1]] !== undefined) scores[hit[1]] += 3;
  }
  const ranked = Object.entries(scores).sort((a, b) => b[1] - a[1]);
  const total = ranked.reduce((s, [, v]) => s + v, 0);
  const [niche, top] = ranked[0];
  if (top < 2) return null; // not enough evidence
  return {
    niche,
    confidence: Math.round((top / total) * 1000) / 1000,
    source: 'keywords',
    runnerUp: ranked[1][1] > 0 ? ranked[1][0] : null,
  };
}

/**
 * detectNiche({ bio, captions, topics }) → { niche, confidence, source } or null when the
 * content gives too little to go on.
 */
async function detectNiche(input) {
  if (llm.enabled()) {
    try {
      const r = await llm.classifyNiche(input);
      if (r && catalog.niches.includes(r.niche)) return { ...r, source: 'openai' };
    } catch (e) {
      console.warn('[niche] OpenAI failed, using keywords:', e.message);
    }
  }
  return detectWithKeywords(input);
}

module.exports = { detectNiche, detectWithKeywords };
