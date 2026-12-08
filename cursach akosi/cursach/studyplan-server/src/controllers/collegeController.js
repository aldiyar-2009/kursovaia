const db = require('../config/db');
const HttpError = require('../utils/httpError');
const asyncHandler = require('../utils/asyncHandler');
const sessions = require('../services/smartnationSessions');
const { normGroup } = require('../services/timetableImporter');

const MIN_REFRESH_MS = 60 * 1000;

/** GET /api/smartnation/snapshot — кэш оценок и заданий (строится при первом запросе). */
exports.snapshot = asyncHandler(async (req, res) => {
  let data = await sessions.getSnapshot(req.user.id);
  if (!data) data = await sessions.refreshSnapshot(req.user);
  res.json({ snapshot: data });
});

/** POST /api/smartnation/refresh — заново собрать данные (не чаще раза в минуту). */
exports.refresh = asyncHandler(async (req, res) => {
  const cached = await sessions.getSnapshot(req.user.id);
  if (cached && Date.now() - new Date(cached.synced_at).getTime() < MIN_REFRESH_MS)
    return res.json({ snapshot: cached });
  res.json({ snapshot: await sessions.refreshSnapshot(req.user) });
});

/**
 * GET /api/timetable?group=ПО2406
 * Расписание группы колледжа: по умолчанию — группа из SmartNation или название группы приложения.
 */
exports.timetable = asyncHandler(async (req, res) => {
  let groupName = req.query.group || req.user.sn_group;
  if (!groupName && req.user.group_id) {
    const g = await db('groups').where({ id: req.user.group_id }).first();
    groupName = g?.sn_group_name || g?.name;
  }
  if (!groupName) throw new HttpError(404, 'Не удалось определить группу');

  const group = normGroup(groupName);
  const lessons = await db('timetable_lessons')
    .where({ group_name: group })
    .orderBy(['valid_from', 'day_of_week', 'pair_no']);
  res.json({ group, lessons: lessons.map(({ id, group_name, ...l }) => l) });
});

/** GET /api/timetable/groups — список групп, для которых есть расписание. */
exports.timetableGroups = asyncHandler(async (_req, res) => {
  const rows = await db('timetable_lessons').distinct('group_name').orderBy('group_name');
  res.json({ groups: rows.map((r) => r.group_name) });
});

/**
 * GET /api/events?scope=upcoming|past&limit=50
 * upcoming — ещё не прошли (событие без времени считается идущим весь день).
 */
exports.events = asyncHandler(async (req, res) => {
  const scope = req.query.scope === 'past' ? 'past' : 'upcoming';
  const limit = Math.min(Number.parseInt(req.query.limit, 10) || 50, 200);
  const endsAt = db.raw(
    "starts_at + CASE WHEN has_time THEN interval '2 hours' ELSE interval '1 day' END"
  );

  const q = db('events').select('*').limit(limit);
  if (scope === 'upcoming') q.where(endsAt, '>', db.fn.now()).orderBy('starts_at', 'asc');
  else q.where(endsAt, '<=', db.fn.now()).orderBy('starts_at', 'desc');

  const rows = await q;
  res.json({ scope, events: rows.map(({ updated_at, ...e }) => e) });
});
