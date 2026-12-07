// GET /api/v1/business/dashboard — numbers and recent campaigns for the Business Dashboard.
const express = require('express');
const { requireAuth, requireRole } = require('../middleware/auth');
const campaigns = require('../services/campaigns');

const router = express.Router();

router.get('/dashboard', requireAuth, requireRole('business'), async (req, res) => {
  const businessId = await campaigns.businessIdForUser(req.user.id);
  res.json(await campaigns.viewDashboard(businessId));
});

module.exports = router;
