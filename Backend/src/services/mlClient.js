// HTTP client for the Python ML service (ml-service/). Only the Node API calls it.
const { ApiError } = require('../lib/http');

const BASE = process.env.ML_SERVICE_URL || 'http://localhost:8000';

async function call(path, body, timeoutMs = 60_000) {
  let res;
  try {
    res = await fetch(`${BASE}${path}`, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        ...(process.env.ML_API_KEY ? { 'x-ml-key': process.env.ML_API_KEY } : {}),
      },
      body: JSON.stringify(body),
      signal: AbortSignal.timeout(timeoutMs),
    });
  } catch (e) {
    throw new ApiError(503, 'ML_UNAVAILABLE',
      'The AI service is not reachable. Start ml-service and try again.');
  }
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    const err = data.error || {};
    const status = res.status === 422 ? 422 : 502;
    throw new ApiError(status, err.code || 'ML_ERROR', err.message || 'The AI service failed');
  }
  return data;
}

module.exports = {
  analyzeCreator: (payload) => call('/ml/analyze-creator', payload),
  matchCreators: (payload) => call('/ml/match', payload),
  predictPerformance: (payload) => call('/ml/predict', payload),
  evaluateCampaign: (payload) => call('/ml/evaluate-campaign', payload, 120_000),
  // SRDS 4.1.3: up to 50 candidates within 15 s (the solver itself is capped at 10 s).
  optimizeCombination: (payload) => call('/ml/optimize', payload, 30_000),
};
