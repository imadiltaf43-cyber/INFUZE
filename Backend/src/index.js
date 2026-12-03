require('dotenv').config({ quiet: true });
const express = require('express');
const cors = require('cors');
const pool = require('./db');
const { fail, errorHandler } = require('./lib/http');

const app = express();
app.use(cors());
app.use(express.json({ limit: '1mb' }));

app.get('/', (req, res) => {
  res.json({
    name: 'INFUZE API',
    status: 'running',
    health: '/health',
    api: '/api/v1',
  });
});

app.get('/health', async (req, res) => {
  try {
    const r = await pool.query('select now()');
    res.json({ ok: true, databaseTime: r.rows[0].now });
  } catch (e) {
    console.error('[health] database check failed:', e);
    fail(res, 503, 'DATABASE_UNAVAILABLE',
      'The database is unavailable. Check the database connection and network access.');
  }
});

const v1 = express.Router();
v1.use('/auth', require('./routes/auth'));
v1.use('/catalog', require('./routes/catalog'));
v1.use('/profile', require('./routes/profile'));
v1.use('/creator', require('./routes/creators'));
v1.use('/campaigns', require('./routes/campaigns'));
v1.use('/business', require('./routes/business'));
app.use('/api/v1', v1);

app.use((req, res) => fail(res, 404, 'NOT_FOUND', `No route for ${req.method} ${req.path}`));
app.use(errorHandler);

const port = process.env.PORT || 3000;
app.listen(port, () => console.log(`API running on http://localhost:${port}`));
