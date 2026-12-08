import * as pollsService from '../services/polls.service.js';
import { asyncHandler } from '../utils/http-error.js';

export const list = asyncHandler(async (req, res) => {
  res.json({ polls: await pollsService.listPolls(req.user) });
});

export const create = asyncHandler(async (req, res) => {
  res.status(201).json({ poll: await pollsService.createPoll(req.user, req.body ?? {}) });
});

export const vote = asyncHandler(async (req, res) => {
  res.json({ poll: await pollsService.votePoll(req.user, req.params.id, req.body?.option_ids) });
});

export const close = asyncHandler(async (req, res) => {
  res.json({ poll: await pollsService.closePoll(req.user, req.params.id) });
});

export const remove = asyncHandler(async (req, res) => {
  res.json(await pollsService.deletePoll(req.user, req.params.id));
});
