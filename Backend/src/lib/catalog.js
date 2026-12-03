// Fixed value lists shared by validation, the app's dropdowns (GET /api/v1/catalog),
// the seed script (db/seed.py) and the ML service. Single source: db/catalog.json.
const path = require('path');
const catalog = require(path.resolve(__dirname, '../../../db/catalog.json'));

module.exports = {
  ...catalog,
  NICHES: catalog.niches,
  CITIES: catalog.cities,
  INDUSTRIES: catalog.industries,
  PLATFORMS: catalog.platforms,
  OBJECTIVES: catalog.objectives,
  OPTIMIZATION_GOALS: catalog.optimizationGoals,
};
