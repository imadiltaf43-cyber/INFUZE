const { Pool, types } = require('pg');

// Return `date` columns as plain 'YYYY-MM-DD' strings (not JS Dates shifted by time zone).
types.setTypeParser(1082, (v) => v);

const connectionString = process.env.DATABASE_URL;

if (!connectionString) {
  throw new Error('DATABASE_URL is required and must be a PostgreSQL connection string.');
}

let databaseUrl;
try {
  databaseUrl = new URL(connectionString);
} catch {
  throw new Error('DATABASE_URL must be a valid PostgreSQL connection string.');
}

if (!['postgres:', 'postgresql:'].includes(databaseUrl.protocol)) {
  throw new Error(
    'Invalid DATABASE_URL: expected a PostgreSQL URI (postgres:// or postgresql://), but received a non-PostgreSQL URL. For Supabase, copy the PostgreSQL connection URI from your project dashboard (Database > Connect) and set DATABASE_URL to that value. Do not use the project API URL or an anon/service_role key.'
  );
}

const pool = new Pool({
  connectionString,
  ssl: { rejectUnauthorized: false },
  connectionTimeoutMillis: 5000,
});

module.exports = pool;