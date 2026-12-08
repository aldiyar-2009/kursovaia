/**
 * Pure schedule arithmetic for "common free time" and team matching.
 * Mirrors the app's rules (`mobile/lib/core/utils/date_util.dart`,
 * `features/schedule/domain/schedule_rules.dart`): keep both in step.
 * Dates are `YYYY-MM-DD` strings, times are minutes since midnight.
 */
import { toBool, toNullableBool } from '../utils/validators.js';

const DAY_MS = 86_400_000;
/** LMS timestamps are converted to Astana wall-clock time, like university events. */
const TZ_OFFSET_MS = 5 * 60 * 60_000;
/** An LMS class without a duration is assumed to take one ordinary lesson. */
const DEFAULT_CLASS_MIN = 90;
const GRID_MIN = 30;
export const MAX_SLOTS = 20;

const utcDay = (dateStr) => {
  const [y, m, d] = dateStr.split('-').map(Number);
  return Date.UTC(y, m - 1, d);
};

/** ISO weekday 1..7 (Monday..Sunday). */
export const weekdayOf = (dateStr) => ((new Date(utcDay(dateStr)).getUTCDay() + 6) % 7) + 1;

const mondayOf = (dateStr) => utcDay(dateStr) - (weekdayOf(dateStr) - 1) * DAY_MS;

export const minutesOf = (hhmm) => {
  const [h, m] = hhmm.split(':').map(Number);
  return h * 60 + m;
};

const two = (n) => String(n).padStart(2, '0');
export const hhmm = (minutes) => `${two(Math.floor(minutes / 60))}:${two(minutes % 60)}`;

/** `YYYY-MM-DD` of a UTC-midnight timestamp. */
const dateStrOf = (ms) => new Date(ms).toISOString().slice(0, 10);

/** Every date from `from` to `to`, inclusive. */
export function dateRange(from, to) {
  const out = [];
  for (let t = utcDay(from); t <= utcDay(to); t += DAY_MS) out.push(dateStrOf(t));
  return out;
}

/** `count` dates starting at the Astana calendar day of `nowMs`. */
export function upcomingDates(nowMs, count) {
  const start = utcDay(dateStrOf(nowMs + TZ_OFFSET_MS));
  return Array.from({ length: count }, (_, i) => dateStrOf(start + i * DAY_MS));
}

/**
 * Week 1 is the Monday–Sunday week containing the semester start; without one the start
 * is 1 September of the academic year the date belongs to.
 */
export function isEvenWeek(dateStr, semesterStart) {
  const [year, month] = dateStr.split('-').map(Number);
  const start = semesterStart ?? `${month >= 9 ? year : year - 1}-09-01`;
  const weeks = Math.floor((mondayOf(dateStr) - mondayOf(start)) / (7 * DAY_MS));
  return (weeks + 1) % 2 === 0;
}

export function lessonOccursOn(lesson, dateStr, semesterStart) {
  if (toBool(lesson.is_deleted) || toBool(lesson.is_cancelled)) return false;
  if (lesson.specific_date) return lesson.specific_date === dateStr;
  if (lesson.day_of_week !== weekdayOf(dateStr)) return false;
  const parity = toNullableBool(lesson.is_even_week);
  if (parity !== null && isEvenWeek(dateStr, semesterStart) !== parity) return false;
  if (lesson.valid_from && dateStr < lesson.valid_from) return false;
  if (lesson.valid_to && dateStr > lesson.valid_to) return false;
  return true;
}

function mergeIntervals(intervals) {
  const sorted = intervals.filter(([s, e]) => e > s).sort((x, y) => x[0] - y[0]);
  const out = [];
  for (const [start, end] of sorted) {
    const last = out[out.length - 1];
    if (last && start <= last[1]) last[1] = Math.max(last[1], end);
    else out.push([start, end]);
  }
  return out;
}

/** Sorted, merged `[startMin, endMin]` intervals a person is in class on `dateStr`. */
export function busyIntervals({ lessons = [], lmsClasses = [] }, dateStr, semesterStart) {
  const intervals = lessons
    .filter((l) => lessonOccursOn(l, dateStr, semesterStart))
    .map((l) => [minutesOf(l.start_time), minutesOf(l.end_time)]);
  const dayStart = utcDay(dateStr);
  for (const cls of lmsClasses) {
    const local = Number(cls.starts_at) + TZ_OFFSET_MS;
    if (local < dayStart || local >= dayStart + DAY_MS) continue;
    const start = Math.floor((local - dayStart) / 60_000);
    const duration = Number(cls.duration_min) > 0 ? Number(cls.duration_min) : DEFAULT_CLASS_MIN;
    intervals.push([start, Math.min(start + duration, 24 * 60)]);
  }
  return mergeIntervals(intervals);
}

/** For each grid cell of the day window: the set of member indexes free during it. */
function freeSetsByCell(members, dateStr, startMin, endMin) {
  const cells = [];
  for (let t = startMin; t + GRID_MIN <= endMin; t += GRID_MIN) {
    const free = new Set();
    members.forEach((m, index) => {
      const busy = (m.busyByDate[dateStr] ?? []).some(([s, e]) => s < t + GRID_MIN && e > t);
      if (!busy) free.add(index);
    });
    cells.push(free);
  }
  return cells;
}

/** Windows of one day where the same `level`+ members stay free for the whole window. */
function slotsOfDay(cells, level, minCells) {
  const runs = [];
  let i = 0;
  while (i < cells.length) {
    let common = cells[i];
    if (common.size < level) { i += 1; continue; }
    let j = i + 1;
    while (j < cells.length) {
      const next = new Set([...common].filter((x) => cells[j].has(x)));
      if (next.size < level) break;
      common = next;
      j += 1;
    }
    if (j - i >= minCells) runs.push({ from: i, to: j, free: common.size });
    i = j;
  }
  return runs;
}

/**
 * Common free windows. Returns windows where everybody is free; when there are none,
 * the windows with the largest number of free people (at least two).
 * @param {{members: {id: string, busyByDate: Record<string, number[][]>}[], dates: string[],
 *   durationMin: number, dayStart: string, dayEnd: string}} input
 * @returns {{date: string, start: string, end: string, free_count: number, total: number}[]}
 */
export function findSlots({ members, dates, durationMin, dayStart, dayEnd }) {
  const startMin = minutesOf(dayStart);
  const endMin = minutesOf(dayEnd);
  const minCells = Math.ceil(durationMin / GRID_MIN);
  const total = members.length;
  const days = dates.map((date) => ({ date, cells: freeSetsByCell(members, date, startMin, endMin) }));

  for (let level = total; level >= Math.min(2, total); level -= 1) {
    const slots = [];
    for (const { date, cells } of days) {
      for (const run of slotsOfDay(cells, level, minCells)) {
        slots.push({
          date,
          start: hhmm(startMin + run.from * GRID_MIN),
          end: hhmm(startMin + run.to * GRID_MIN),
          free_count: run.free,
          total,
        });
      }
    }
    if (slots.length) return slots.slice(0, MAX_SLOTS);
  }
  return [];
}

/** Minutes within the daily window when every one of `members` is free. */
export function commonFreeMinutes(members, { dates, dayStart, dayEnd }) {
  const startMin = minutesOf(dayStart);
  const endMin = minutesOf(dayEnd);
  let cells = 0;
  for (const date of dates) {
    cells += freeSetsByCell(members, date, startMin, endMin).filter((free) => free.size === members.length).length;
  }
  return cells * GRID_MIN;
}
