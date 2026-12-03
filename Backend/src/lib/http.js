// Small helpers shared by all routes.

/** Sends the standard error shape: { error: { code, message } }. */
function fail(res, status, code, message) {
  return res.status(status).json({ error: { code, message } });
}

/** Runs a zod schema on `data`; on failure sends 400 and returns null. */
function validate(schema, data, res) {
  const parsed = schema.safeParse(data);
  if (!parsed.success) {
    const issue = parsed.error.issues[0];
    fail(res, 400, 'VALIDATION', issue.message);
    return null;
  }
  return parsed.data;
}

/** Express error handler: anything thrown in a route becomes a 500 in the standard shape. */
function errorHandler(err, req, res, next) {
  if (res.headersSent) return next(err);
  if (err.type === 'entity.parse.failed') {
    return fail(res, 400, 'BAD_JSON', 'Request body is not valid JSON');
  }
  if (err.status && err.code) return fail(res, err.status, err.code, err.message);
  console.error(`[${req.method} ${req.originalUrl}]`, err);
  return fail(res, 500, 'SERVER_ERROR', 'Something went wrong');
}

/** Error with an HTTP status that errorHandler turns into a response. */
class ApiError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

module.exports = { fail, validate, errorHandler, ApiError };
