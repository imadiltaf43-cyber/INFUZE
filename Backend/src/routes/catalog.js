// GET /api/v1/catalog — the fixed lists the app shows in dropdowns (from db/catalog.json).
const express = require('express');
const catalog = require('../lib/catalog');

const router = express.Router();

router.get('/', (req, res) => {
  res.json({
    niches: catalog.niches,
    cities: catalog.cities,
    industries: catalog.industries,
    platforms: catalog.platforms,
    deliverableTypes: catalog.deliverableTypes,
    objectives: catalog.objectives,
    optimizationGoals: catalog.optimizationGoals,
    industryNiches: catalog.industryNiches,
  });
});

module.exports = router;
