import * as coordination from '../services/coordination.service.js';
import { asyncHandler } from '../utils/http-error.js';

export const freeTime = asyncHandler(async (req, res) => {
  res.json(await coordination.freeTime(req.user, req.body ?? {}));
});

export const suggestTeams = asyncHandler(async (req, res) => {
  res.json(await coordination.suggestTeams(req.user, req.body ?? {}));
});
