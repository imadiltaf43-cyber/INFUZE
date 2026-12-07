// OpenAI calls (only the Node API talks to OpenAI). Every function has a non-LLM fallback,
// so the app works without OPENAI_API_KEY (the result says which source was used).
const catalog = require('../lib/catalog');

const MODEL = process.env.OPENAI_MODEL || 'gpt-4o-mini';
const enabled = () => Boolean(process.env.OPENAI_API_KEY);

async function chat(messages, { json = false, maxTokens = 400, timeoutMs = 20_000 } = {}) {
  const res = await fetch('https://api.openai.com/v1/chat/completions', {
    method: 'POST',
    headers: {
      authorization: `Bearer ${process.env.OPENAI_API_KEY}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify({
      model: MODEL,
      messages,
      temperature: 0.3,
      max_tokens: maxTokens,
      ...(json ? { response_format: { type: 'json_object' } } : {}),
    }),
    signal: AbortSignal.timeout(timeoutMs),
  });
  if (!res.ok) throw new Error(`OpenAI ${res.status}: ${(await res.text()).slice(0, 200)}`);
  const data = await res.json();
  return data.choices[0].message.content;
}

// ------------------------------------------------------------------------------------------
// extractRequirements(text): campaign brief → draft form fields
// ------------------------------------------------------------------------------------------
const NICHE_WORDS = {
  Beauty: ['skincare', 'skin care', 'makeup', 'beauty', 'cosmetic', 'serum', 'lipstick', 'glow', 'haircare'],
  Fashion: ['fashion', 'clothing', 'apparel', 'lawn', 'dress', 'outfit', 'wear', 'shoes', 'eid collection'],
  Food: ['food', 'restaurant', 'recipe', 'snack', 'drink', 'beverage', 'cafe', 'burger', 'pizza'],
  Tech: ['tech', 'phone', 'smartphone', 'gadget', 'laptop', 'app ', 'software', 'electronics'],
  Fitness: ['fitness', 'gym', 'workout', 'protein', 'health', 'sports'],
  Travel: ['travel', 'hotel', 'tour', 'trip', 'airline', 'resort'],
  Lifestyle: ['lifestyle', 'home', 'decor', 'daily'],
  Gaming: ['gaming', 'game', 'esports', 'pubg', 'console'],
  Education: ['education', 'course', 'student', 'school', 'university', 'learn'],
  Comedy: ['comedy', 'funny', 'entertainment', 'sketch'],
  Parenting: ['parent', 'baby', 'kids', 'mother', 'family'],
  Finance: ['finance', 'bank', 'invest', 'fintech', 'wallet', 'loan', 'insurance'],
};
const OBJECTIVE_WORDS = [
  ['APP_INSTALLS', ['install', 'download']],
  ['TRAFFIC', ['traffic', 'website visit', 'clicks', 'visit our']],
  ['CONVERSIONS', ['sales', 'sell', 'purchase', 'conversion', 'orders', 'buy']],
  ['ENGAGEMENT', ['engagement', 'interaction', 'comments', 'community']],
  ['REACH', ['reach', 'impressions', 'views']],
  ['AWARENESS', ['awareness', 'launch', 'introduce', 'brand recall']],
];

function parseAmount(num, unit) {
  let n = parseFloat(String(num).replace(/,/g, ''));
  const u = (unit || '').toLowerCase();
  if (u === 'k') n *= 1e3;
  else if (u.startsWith('lac') || u.startsWith('lakh')) n *= 1e5;
  else if (u === 'm' || u.startsWith('million') || u === 'mn') n *= 1e6;
  return Math.round(n);
}

/** Keyword/regex extraction used when OpenAI is not configured (or fails). */
function extractRequirementsWithRules(text) {
  const t = ` ${text.toLowerCase()} `;
  const fields = {};

  const niches = Object.entries(NICHE_WORDS)
    .map(([niche, words]) => [niche, words.filter((w) => t.includes(w)).length])
    .filter(([, n]) => n > 0)
    .sort((a, b) => b[1] - a[1])
    .slice(0, 3)
    .map(([n]) => n);
  if (niches.length) fields.niches = niches;

  if (/tik ?tok/.test(t)) fields.platform = 'tiktok';
  else if (/youtube|vlog|long video/.test(t)) fields.platform = 'youtube';
  else if (/insta|reel|story|stories/.test(t)) fields.platform = 'instagram';

  const objective = OBJECTIVE_WORDS.find(([, words]) => words.some((w) => t.includes(w)));
  if (objective) fields.objective = objective[0];

  const cities = catalog.cities.filter((c) => t.includes(c.toLowerCase()));
  if (cities.length) fields.cities = cities;
  else if (/pakistan|nationwide|all over/.test(t)) fields.cities = [];

  const budget = t.match(/(?:rs\.?|pkr|budget(?: of)?)\s*([\d,.]+)\s*(k|lac|lakh|lakhs|m|mn|million)?\b/)
    || t.match(/([\d,.]+)\s*(k|lac|lakh|lakhs|million)\b/);
  if (budget) fields.budget = parseAmount(budget[1], budget[2]);

  const creators = t.match(/(\d+)\s*(?:creators|influencers|content creators)/);
  if (creators) fields.creatorCount = Math.min(20, parseInt(creators[1], 10));

  const age = t.match(/(?:aged?|ages)?\s*(\d{2})\s*(?:-|–|to)\s*(\d{2})/);
  if (age) {
    fields.ageMin = Math.max(13, parseInt(age[1], 10));
    fields.ageMax = Math.min(65, parseInt(age[2], 10));
  }

  const deliverables = {};
  const count = (re) => {
    const m = t.match(re);
    return m ? parseInt(m[1], 10) : 0;
  };
  if (fields.platform === 'instagram' || !fields.platform) {
    const reels = count(/(\d+)\s*reels?/);
    const stories = count(/(\d+)\s*stor(?:y|ies)/);
    const posts = count(/(\d+)\s*(?:feed )?posts?/);
    if (reels) deliverables.REEL = reels;
    if (stories) deliverables.STORY = stories;
    if (posts) deliverables.POST = posts;
  }
  if (fields.platform === 'tiktok') {
    const v = count(/(\d+)\s*(?:videos?|tiktoks?)/);
    if (v) deliverables.SHORT_VIDEO = v;
  }
  if (fields.platform === 'youtube') {
    const long = count(/(\d+)\s*(?:videos?|vlogs?|long)/);
    const shorts = count(/(\d+)\s*shorts?/);
    if (long) deliverables.LONG_VIDEO = long;
    if (shorts) deliverables.SHORT_VIDEO = shorts;
  }
  if (Object.keys(deliverables).length) fields.deliverables = deliverables;

  const weeks = t.match(/(\d+)\s*weeks?/);
  const days = t.match(/(\d+)\s*days?/);
  const duration = weeks ? parseInt(weeks[1], 10) * 7 : days ? parseInt(days[1], 10) : null;
  if (duration) {
    const start = new Date(Date.now() + 7 * 86400e3);
    fields.startDate = start.toISOString().slice(0, 10);
    fields.endDate = new Date(start.getTime() + duration * 86400e3).toISOString().slice(0, 10);
  }

  const quoted = text.match(/["“]([^"”]{3,60})["”]/);
  if (quoted) fields.name = quoted[1].trim();

  return fields;
}

const EXTRACT_PROMPT = `You turn a brand's campaign description into form fields for an influencer
marketing platform in Pakistan. Reply with a JSON object containing ONLY the fields you can infer:
name (string), product (string), objective (one of ${catalog.objectives.join(', ')}),
niches (1-3 of ${catalog.niches.join(', ')}), platform (one of ${catalog.platforms.join(', ')}),
deliverables (object; keys allowed per platform: ${JSON.stringify(catalog.deliverableTypes)}; integer counts),
ageMin, ageMax (13-65), cities (subset of ${catalog.cities.join(', ')}; [] means all of Pakistan),
budget (PKR integer; 1 lakh = 100000), creatorCount (1-20), startDate, endDate (YYYY-MM-DD; today is
${new Date().toISOString().slice(0, 10)}), optimizationGoal (one of ${catalog.optimizationGoals.join(', ')}).`;

/** extractRequirements(text) → { fields, source } (fields are unvalidated suggestions). */
async function extractRequirements(text) {
  if (enabled()) {
    try {
      const raw = await chat(
        [{ role: 'system', content: EXTRACT_PROMPT }, { role: 'user', content: text }],
        { json: true, maxTokens: 500 }
      );
      return { fields: JSON.parse(raw), source: 'openai' };
    } catch (e) {
      console.warn('[llm] extractRequirements fell back to rules:', e.message);
    }
  }
  return { fields: extractRequirementsWithRules(text), source: 'rules' };
}

// ------------------------------------------------------------------------------------------
// explainRecommendation(): 2-3 sentence explanation of a match + prediction
// ------------------------------------------------------------------------------------------
const pct = (x) => `${Math.round(x * 100)}%`;
const compact = (n) =>
  n >= 1e6 ? `${(n / 1e6).toFixed(1)}M` : n >= 1e3 ? `${Math.round(n / 1e3)}K` : String(n);
const rs = (n) => `Rs. ${Math.round(n).toLocaleString('en-US')}`;

const METRIC_WORD = { reach: 'reach', engagement: 'engagement', clicks: 'clicks', conversions: 'conversions' };

/** Deterministic explanation built from the score breakdown (no LLM). */
function templateExplanation(campaign, creator, match, prediction) {
  const f = match.facts;
  const by = Object.fromEntries(match.breakdown.map((b) => [b.key, b.score]));
  const reasons = [];
  if (by.niche >= 99) reasons.push(`they create ${creator.niche} content, matching your campaign`);
  else if (by.niche >= 50) reasons.push(`they work in ${creator.niche}, a niche close to yours`);
  if (by.audience >= 70 && f.audienceAgeShare != null) {
    reasons.push(`${pct(f.audienceAgeShare)} of their audience is aged ${campaign.ageMin}–${campaign.ageMax}`);
  }
  if (f.sameCity) reasons.push(`they are based in ${creator.location}`);
  else if (by.location >= 70 && campaign.cities.length && f.audienceGeoShare != null) {
    reasons.push(`${pct(f.audienceGeoShare)} of their audience is in your target cities`);
  }
  if (by.engagement >= 70) reasons.push('their engagement is strong and consistent');
  if (by.performance >= 80 && f.predictedMetric) {
    reasons.push(`the AI model predicts strong ${METRIC_WORD[f.predictedMetric] || f.predictedMetric} for your budget`);
  }
  if (by.budget >= 99 && f.estimatedCost) {
    reasons.push(`their estimated fee (${rs(f.estimatedCost)}) fits your per-creator budget`);
  }

  const level = match.matchScore >= 75 ? 'a strong' : match.matchScore >= 60 ? 'a good' : 'a possible';
  let text = `${creator.displayName} is ${level} match (${Math.round(match.matchScore)}/100)`;
  const top = reasons.slice(0, 3);
  const joined = top.length > 1 ? `${top.slice(0, -1).join(', ')} and ${top[top.length - 1]}` : top[0];
  text += top.length ? ` because ${joined}.` : '.';

  if (prediction) {
    text += ` Expected reach is ${compact(prediction.reach.low)}–${compact(prediction.reach.high)}`
      + ` with about ${compact(prediction.engagement.expected)} engagements`
      + ` (${prediction.confidence}% confidence).`;
  }
  const watch = [];
  if (by.budget < 70 && f.estimatedCost) {
    watch.push(`their estimated fee ${rs(f.estimatedCost)} is above the ${rs(f.budgetPerCreator)} per-creator budget`);
  }
  if (f.riskLevel === 'MEDIUM') watch.push('one of their growth or engagement signals looks unusual');
  if (by.niche === 0) watch.push(`their niche (${creator.niche}) differs from yours`);
  if (watch.length) text += ` Note: ${watch[0]}.`;
  return text;
}

/** explainRecommendation() → { text, source }. */
async function explainRecommendation(campaign, creator, match, prediction) {
  if (enabled()) {
    try {
      const facts = {
        campaign: {
          name: campaign.name, objective: campaign.objective, niches: campaign.niches,
          platform: campaign.platform, ageRange: `${campaign.ageMin}-${campaign.ageMax}`,
          cities: campaign.cities.length ? campaign.cities : 'All Pakistan',
          budgetPerCreator: match.facts.budgetPerCreator,
        },
        creator: { name: creator.displayName, niche: creator.niche, city: creator.location },
        matchScore: match.matchScore,
        breakdown: match.breakdown.map((b) => ({ factor: b.label, score: b.score, weight: b.weight })),
        facts: match.facts,
        prediction,
      };
      const text = await chat([
        {
          role: 'system',
          content: 'You explain AI creator recommendations to a brand manager in Pakistan. Write 2-3 '
            + 'short, plain sentences: why this creator fits (use the strongest factors with numbers), '
            + 'what results to expect (use the predicted ranges), and one caution if any factor is weak. '
            + 'Use only the facts given. No markdown, no greetings.',
        },
        { role: 'user', content: JSON.stringify(facts) },
      ], { maxTokens: 180 });
      return { text: text.trim(), source: 'openai' };
    } catch (e) {
      console.warn('[llm] explainRecommendation fell back to template:', e.message);
    }
  }
  return { text: templateExplanation(campaign, creator, match, prediction), source: 'template' };
}

// ------------------------------------------------------------------------------------------
// classifyNiche(): creator content → one catalog niche (nicheDetector.js has the fallback)
// ------------------------------------------------------------------------------------------
async function classifyNiche({ bio, captions = [], topics = [] }) {
  const content = [
    `Bio: ${(bio || '').slice(0, 400)}`,
    topics.length ? `Platform topics: ${topics.join(', ')}` : '',
    'Recent posts:',
    ...captions.slice(0, 15).map((c) => `- ${String(c).replace(/\s+/g, ' ').slice(0, 160)}`),
  ].filter(Boolean).join('\n');
  const raw = await chat([
    {
      role: 'system',
      content: `You classify a social media creator into exactly one niche from this list: ${catalog.niches.join(', ')}. `
        + 'Base it only on the content given. Reply with JSON: {"niche": "<one of the list>", '
        + '"confidence": <0-1>}. Use confidence below 0.4 if the content is too thin to tell.',
    },
    { role: 'user', content },
  ], { json: true, maxTokens: 60 });
  const r = JSON.parse(raw);
  const confidence = Math.max(0, Math.min(1, Number(r.confidence) || 0));
  return confidence < 0.4 ? null : { niche: r.niche, confidence: Math.round(confidence * 1000) / 1000 };
}

module.exports = {
  extractRequirements, extractRequirementsWithRules, explainRecommendation, templateExplanation, enabled,
  classifyNiche,
};
