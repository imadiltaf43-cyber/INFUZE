// Runs Creator Intelligence for every creator that has metrics (e.g. after db/seed.py).
//   npm run analyze-all
// Needs the ML service running (ML_SERVICE_URL, default http://localhost:8000).
require('dotenv').config({ quiet: true });
const pool = require('../src/db');
const { analyzeCreator } = require('../src/services/intelligence');

const CONCURRENCY = 8;

async function main() {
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

main()
  .catch((e) => {
    console.error(e.message);
    process.exitCode = 1;
  })
  .finally(() => pool.end());
