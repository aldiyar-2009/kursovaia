const asyncHandler = require('../utils/asyncHandler');
const syncService = require('../services/syncService');

/** POST /api/sync */
exports.sync = asyncHandler(async (req, res) => {
  res.json(await syncService.sync(req.user, req.body));
});
