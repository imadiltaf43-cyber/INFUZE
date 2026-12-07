// After db/seed.py + `python -m app.train`:
//   1. rates the seeded past campaigns (ml-service/data/past_campaigns.csv) against the model's
//      out-of-fold predictions (past_predictions.csv) → performance_ratings (data_source 'seed')
//   2. runs Creator Intelligence for every creator with metrics (long-term score included)
//   npm run analyze-all            (both steps)
//   npm run analyze-all -- --skip-ratings
// Needs the ML service running (ML_SERVICE_URL, default http://localhost:8000).
require('dotenv').config({ quiet: true });
const fs = require('fs');
const path = require('path');
const pool = require('../src/db');
const ml = require('../src/services/mlClient');
const { analyzeCreator } = require('../src/services/intelligence');
const { saveRatings, ratingRow } = require('../src/services/ratings');

const CONCURRENCY = 8;
const DATA_DIR = path.join(__dirname, '..', '..', 'ml-service', 'data');
const METRICS = ['reach', 'engagement', 'clicks', 'conversions'];
const ACTUAL_COLUMN = { reach: 'reach', engagement: 'engagements', clicks: 'clicks', conversions: 'conversions' };
const DELIVERABLES = ['REEL', 'POST', 'STORY', 'SHORT_VIDEO', 'LONG_VIDEO'];

/** Minimal CSV reader (handles quoted fields). */
function readCsv(file) {
  const text = fs.readFileSync(file, 'utf8').replace(/\r\n/g, '\n').trim();
  const rows = [];
  for (const line of text.split('\n')) {
    const out = [];
    let cur = '';
    let quoted = false;
    for (let i = 0; i < line.length; i += 1) {
      const ch = line[i];
      if (quoted) {
        if (ch === '"' && line[i + 1] === '"') { cur += '"'; i += 1; } else if (ch === '"') quoted = false;
        else cur += ch;
      } else if (ch === '"') quoted = true;
      else if (ch === ',') { out.push(cur); cur = ''; } else cur += ch;
    }
    out.push(cur);
    rows.push(out);
  }
  const [header, ...body] = rows;
  return body.map((r) => Object.fromEntries(header.map((h, i) => [h, r[i]])));
}

async function importSeedRatings() {
  const campaignsFile = path.join(DATA_DIR, 'past_campaigns.csv');
  const predictionsFile = path.join(DATA_DIR, 'past_predictions.csv');
  if (!fs.existsSync(predictionsFile)) {
    console.log('No past_predictions.csv — run `python -m app.train` first. Skipping ratings.');
    return;
  }
  const results = readCsv(campaignsFile);
  const preds = Object.fromEntries(readCsv(predictionsFile)
    .map((p) => [`${p.campaign_id}|${p.creator_id}`, p]));
  const known = new Set((await pool.query('select id::text from creator_profiles')).rows.map((r) => r.id));

  // Group creator results by campaign.
  const byCampaign = new Map();
  for (const r of results) {
    const p = preds[`${r.campaign_id}|${r.creator_id}`];
    if (!p || !known.has(r.creator_id)) continue;
    if (!byCampaign.has(r.campaign_id)) byCampaign.set(r.campaign_id, []);
    byCampaign.get(r.campaign_id).push({ r, p });
  }
  const campaigns = [...byCampaign.entries()];
  console.log(`Rating ${results.length} past creator results from ${campaigns.length} campaigns ...`);

  await pool.query("delete from performance_ratings where data_source = 'seed'");
  let saved = 0;
  for (let i = 0; i < campaigns.length; i += 100) {
    const page = campaigns.slice(i, i + 100);
    const out = await ml.evaluateCampaign({
      campaigns: page.map(([id, items]) => ({
        campaignId: id,
        objective: items[0].r.objective,
        results: items.map(({ r, p }) => ({
          creatorId: r.creator_id,
          predicted: Object.fromEntries(METRICS.map((m) => [m, {
            low: Number(p[`${m}_low`]), expected: Number(p[`${m}_expected`]), high: Number(p[`${m}_high`]),
          }])),
          actual: Object.fromEntries(METRICS.map((m) => [m, Number(r[ACTUAL_COLUMN[m]])])),
          delivery: {
            planned: Number(r.deliverables_planned),
            delivered: Number(r.deliverables_delivered),
            daysLate: Number(r.days_late),
          },
        })),
      })),
    });
    const rows = [];
    out.campaigns.forEach((c, k) => {
      const items = page[k][1];
      const byCreator = Object.fromEntries(items.map((x) => [x.r.creator_id, x]));
      for (const rt of c.ratings) {
        const { r, p } = byCreator[rt.creatorId];
        rows.push(ratingRow({
          campaign_id: null,
          campaign_ref: r.campaign_id,
          creator_id: r.creator_id,
          campaign_name: r.campaign_name,
          brand_name: r.brand_name,
          platform: r.platform,
          objective: r.objective,
          deliverables: Object.fromEntries(DELIVERABLES
            .map((t) => [t, Number(r[`n_${t.toLowerCase()}`])]).filter(([, n]) => n > 0)),
          payout: Number(r.payout),
          ended_on: r.ended_on,
          predicted: Object.fromEntries(METRICS.map((m) => [m, {
            low: Number(p[`${m}_low`]), expected: Number(p[`${m}_expected`]), high: Number(p[`${m}_high`]),
          }])),
          actual: Object.fromEntries(METRICS.map((m) => [m, Number(r[ACTUAL_COLUMN[m]])])),
          data_source: 'seed',
        }, rt, out.ratingVersion));
      }
    });
    await saveRatings(pool, rows);
    saved += rows.length;
  }
  const dist = (await pool.query(
    `select classification, count(*)::int as n from performance_ratings
      where data_source = 'seed' group by 1 order by 2 desc`)).rows;
  console.log(`Saved ${saved} ratings:`, Object.fromEntries(dist.map((d) => [d.classification, d.n])));
}

async function analyzeAll() {
  const { rows } = await pool.query(
    `select distinct sp.creator_id from social_profiles sp
       join creator_metrics m on m.profile_id = sp.id`
  );
  console.log(`Analysing ${rows.length} creators ...`);
  const counts = { LOW: 0, MEDIUM: 0, HIGH: 0 };
  const segments = {};
  let failed = 0;
  let next = 0;

  async function worker() {
    while (next < rows.length) {
      const { creator_id: id } = rows[next++];
      try {
        const r = await analyzeCreator(id);
        counts[r.riskLevel] += 1;
        segments[r.segment] = (segments[r.segment] || 0) + 1;
      } catch (e) {
        failed += 1;
        console.error(`  ${id}: ${e.message}`);
      }
    }
  }
  await Promise.all(Array.from({ length: CONCURRENCY }, worker));

  console.log('Risk levels:', counts);
  console.log('Segments:', segments);
  if (failed) {
    console.log(`Failed: ${failed}`);
    process.exitCode = 1;
  }
}

async function main() {
  if (!process.argv.includes('--skip-ratings')) await importSeedRatings();
  await analyzeAll();
}

main()
  .catch((e) => {
    console.error(e.message);
    process.exitCode = 1;
  })
  .finally(() => pool.end());
