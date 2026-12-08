import { db } from '../config/db.js';
import { badRequest } from '../utils/http-error.js';
import { isDateStr, isTimeStr, isUuid } from '../utils/validators.js';
import { userSkills } from '../db/schema.js';
import { busyIntervals, commonFreeMinutes, dateRange, findSlots, upcomingDates } from './free-time.js';
import { buildTeams, teamSkills } from './team-builder.js';

export const DEFAULT_DAY_START = '09:00';
export const DEFAULT_DAY_END = '20:00';
const MAX_RANGE_DAYS = 14;
/**
 * Fewer people would let the caller read a classmate's timetable off the result
 * ("me + one person" yields exactly that person's free time).
 */
const MIN_FREE_TIME_MEMBERS = 3;
/**
 * People without a timetable count as free, so windows are computed only when at least
 * this many people besides the caller have one: with a single such person the windows
 * would be exactly that person's free time.
 */
const MIN_OTHER_SCHEDULES = 2;

/**
 * Members of the caller's group selected by `memberIds` (default: everybody).
 * @returns {Promise<{id: string, name: string, skills_json: string|null}[]>}
 */
export async function selectMembers(user, memberIds) {
  if (!user.group_id) throw badRequest('You are not in a group');
  const all = await db('users')
    .where({ group_id: user.group_id })
    .orderBy([{ column: 'name' }, { column: 'id' }])
    .select('id', 'name', 'skills_json');
  if (memberIds === undefined || memberIds === null) return all;
  if (!Array.isArray(memberIds) || !memberIds.every(isUuid)) throw badRequest('member_ids must be an array of ids');
  if (new Set(memberIds).size !== memberIds.length) throw badRequest('member_ids must not repeat');
  const chosen = all.filter((m) => memberIds.includes(m.id));
  if (chosen.length !== memberIds.length) throw badRequest('member_ids must be members of your group');
  return chosen;
}

/**
 * Class time of the given users on the given dates.
 * @returns {Promise<{id: string, busyByDate: Record<string, number[][]>, hasSchedule: boolean}[]>}
 */
export async function loadBusy(userIds, dates, semesterStart) {
  const [lessons, lmsClasses] = await Promise.all([
    db('lessons').whereIn('user_id', userIds).andWhere({ is_deleted: false }),
    db('lms_events').whereIn('user_id', userIds).andWhere({ is_deleted: false, event_type: 'class' }),
  ]);
  return userIds.map((id) => {
    const own = {
      lessons: lessons.filter((l) => l.user_id === id),
      lmsClasses: lmsClasses.filter((e) => e.user_id === id),
    };
    const busyByDate = {};
    for (const date of dates) {
      const busy = busyIntervals(own, date, semesterStart);
      if (busy.length) busyByDate[date] = busy;
    }
    return { id, busyByDate, hasSchedule: own.lessons.length > 0 || own.lmsClasses.length > 0 };
  });
}

export async function semesterStartOf(groupId) {
  const group = await db('groups').where({ id: groupId }).first('semester_start');
  return group?.semester_start ?? null;
}

/**
 * POST /api/groups/free-time. Only windows and head counts leave the server: never
 * lessons, and never who exactly is busy in a window.
 */
export async function freeTime(user, body) {
  const members = await selectMembers(user, body.member_ids);
  if (members.length < MIN_FREE_TIME_MEMBERS) throw badRequest(`At least ${MIN_FREE_TIME_MEMBERS} members are required`);
  if (!members.some((m) => m.id === user.id)) throw badRequest('member_ids must include yourself');

  const { from, to } = body;
  if (!isDateStr(from) || !isDateStr(to) || Number.isNaN(Date.parse(from)) || Number.isNaN(Date.parse(to))) {
    throw badRequest('from/to must be YYYY-MM-DD');
  }
  if (to < from) throw badRequest('to must not be before from');
  const dates = dateRange(from, to);
  if (dates.length > MAX_RANGE_DAYS) throw badRequest(`The range must not exceed ${MAX_RANGE_DAYS} days`);

  const durationMin = body.duration_min ?? 90;
  if (!Number.isInteger(durationMin) || durationMin < 30 || durationMin > 240) throw badRequest('duration_min must be 30..240');
  const dayStart = body.day_start ?? DEFAULT_DAY_START;
  const dayEnd = body.day_end ?? DEFAULT_DAY_END;
  if (!isTimeStr(dayStart) || !isTimeStr(dayEnd) || dayStart >= dayEnd) throw badRequest('day_start must be before day_end (HH:mm)');

  const busy = await loadBusy(members.map((m) => m.id), dates, await semesterStartOf(user.group_id));
  const without = new Set(busy.filter((b) => !b.hasSchedule).map((b) => b.id));
  const otherSchedules = busy.filter((b) => b.hasSchedule && b.id !== user.id).length;
  const tooFewSchedules = otherSchedules < MIN_OTHER_SCHEDULES;
  return {
    slots: tooFewSchedules ? [] : findSlots({ members: busy, dates, durationMin, dayStart, dayEnd }),
    too_few_schedules: tooFewSchedules,
    without_schedule: members.filter((m) => without.has(m.id)).map((m) => ({ id: m.id, name: m.name })),
  };
}

const MAX_SEED = 2_147_483_647;

/**
 * POST /api/groups/teams/suggest. Nothing is saved: the app turns an accepted suggestion
 * into projects. Shared free time is reported as a number of hours only.
 */
export async function suggestTeams(user, body) {
  const members = await selectMembers(user, body.member_ids);
  const { team_size: teamSize, team_count: teamCountIn, seed: seedIn } = body;
  if ((teamSize === undefined) === (teamCountIn === undefined)) throw badRequest('Send either team_size or team_count');
  if (teamSize !== undefined && !(Number.isInteger(teamSize) && teamSize >= 2 && teamSize <= 10)) {
    throw badRequest('team_size must be 2..10');
  }
  const teamCount = teamSize !== undefined ? Math.ceil(members.length / teamSize) : teamCountIn;
  if (!Number.isInteger(teamCount) || teamCount < 2 || teamCount > members.length) {
    throw badRequest('There must be at least two teams and not more teams than people');
  }
  if (seedIn !== undefined && !(Number.isInteger(seedIn) && seedIn >= 0 && seedIn <= MAX_SEED)) {
    throw badRequest('seed must be a non-negative integer');
  }
  const seed = seedIn ?? Math.floor(Math.random() * MAX_SEED);

  const window = { dates: upcomingDates(Date.now(), 7), dayStart: DEFAULT_DAY_START, dayEnd: DEFAULT_DAY_END };
  const busy = await loadBusy(members.map((m) => m.id), window.dates, await semesterStartOf(user.group_id));
  const busyOf = new Map(busy.map((b) => [b.id, b]));
  const pairCache = new Map();
  const sharedMinutes = (aId, bId) => {
    const key = aId < bId ? `${aId}:${bId}` : `${bId}:${aId}`;
    if (!pairCache.has(key)) pairCache.set(key, commonFreeMinutes([busyOf.get(aId), busyOf.get(bId)], window));
    return pairCache.get(key);
  };

  const people = members.map((m) => ({ id: m.id, name: m.name, skills: userSkills(m.skills_json) }));
  const teams = buildTeams({ members: people, teamCount, seed, sharedMinutes }).map((team) => ({
    members: team,
    skills: teamSkills(team),
    // A single person's number would be their own free time, not something shared.
    shared_free_hours: team.length > 1
      ? Math.floor(commonFreeMinutes(team.map((m) => busyOf.get(m.id)), window) / 60)
      : null,
  }));
  return { teams, seed };
}
