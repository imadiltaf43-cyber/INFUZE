// Applies db/migrations/*.sql in filename order, once each.
// Applied versions are recorded in the schema_migrations table.
//   npm run migrate            apply pending migrations
//   npm run migrate -- --list  show applied / pending
require('dotenv').config({ quiet: true });
const fs = require('fs');
const path = require('path');
const pool = require('../src/db');

const dir = path.resolve(__dirname, '../../db/migrations');

async function main() {
  await pool.query(`create table if not exists schema_migrations (
    version text primary key,
    applied_at timestamptz not null default now()
  )`);
  const applied = new Set(
    (await pool.query('select version from schema_migrations')).rows.map((r) => r.version)
  );
  const files = fs.readdirSync(dir).filter((f) => /^\d+_.*\.sql$/.test(f)).sort();

  if (process.argv.includes('--list')) {
    files.forEach((f) => console.log(`${applied.has(f) ? 'applied' : 'PENDING'}  ${f}`));
    return;
  }

  const pending = files.filter((f) => !applied.has(f));
  if (!pending.length) return console.log('Database is up to date.');

  for (const file of pending) {
    const sql = fs.readFileSync(path.join(dir, file), 'utf8');
    const client = await pool.connect();
    try {
      await client.query('begin');
      await client.query(sql);
      await client.query('insert into schema_migrations (version) values ($1)', [file]);
      await client.query('commit');
      console.log(`applied  ${file}`);
    } catch (e) {
      await client.query('rollback');
      console.error(`FAILED   ${file}: ${e.message}`);
      process.exitCode = 1;
      return;
    } finally {
      client.release();
    }
  }
}

main()
  .catch((e) => {
    console.error(e);
    process.exitCode = 1;
  })
  .finally(() => pool.end());
