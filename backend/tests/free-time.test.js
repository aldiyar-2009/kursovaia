import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import {
  busyIntervals, commonFreeMinutes, findSlots, isEvenWeek, lessonOccursOn,
} from '../src/services/free-time.js';
import { db, makeGroup, resetDb, uuid } from './helpers.js';

const lesson = (extra = {}) => ({
  day_of_week: 1,
  start_time: '09:00',
  end_time: '10:30',
  is_even_week: null,
  specific_date: null,
  valid_from: null,
  valid_to: null,
  is_cancelled: false,
  is_deleted: false,
  ...extra,
});

// 2026-11-30 is a Monday.
const MON = '2026-11-30';
const TUE = '2026-12-01';

describe('free-time rules', () => {
  it('numbers academic weeks from the semester start like the app does', () => {
    // Default start is 1 September 2026 (a Tuesday): its week is week 1 (odd).
    assert.equal(isEvenWeek('2026-09-01', null), false);
    assert.equal(isEvenWeek('2026-09-07', null), true);
    assert.equal(isEvenWeek('2026-09-06', null), false); // Sunday of week 1
    assert.equal(isEvenWeek('2026-01-12', '2026-01-12'), false);
    assert.equal(isEvenWeek('2026-01-19', '2026-01-12'), true);
    // January belongs to the academic year that started the previous September.
    assert.equal(isEvenWeek('2027-01-04', null), isEvenWeek('2027-01-05', null));
  });

  it('decides whether a lesson occurs on a date', () => {
    assert.equal(lessonOccursOn(lesson(), MON, null), true);
    assert.equal(lessonOccursOn(lesson(), TUE, null), false);
    assert.equal(lessonOccursOn(lesson({ is_cancelled: 1 }), MON, null), false);
    assert.equal(lessonOccursOn(lesson({ is_deleted: true }), MON, null), false);
    assert.equal(lessonOccursOn(lesson({ specific_date: TUE }), TUE, null), true);
    assert.equal(lessonOccursOn(lesson({ specific_date: TUE }), MON, null), false);
    assert.equal(lessonOccursOn(lesson({ valid_from: '2026-12-01' }), MON, null), false);
    assert.equal(lessonOccursOn(lesson({ valid_to: '2026-11-29' }), MON, null), false);
    const even = isEvenWeek(MON, null);
    assert.equal(lessonOccursOn(lesson({ is_even_week: even }), MON, null), true);
    assert.equal(lessonOccursOn(lesson({ is_even_week: !even }), MON, null), false);
    assert.equal(lessonOccursOn(lesson({ is_even_week: even ? 1 : 0 }), MON, null), true);
  });

  it('merges lessons and LMS classes into busy intervals', () => {
    const lessons = [lesson(), lesson({ start_time: '10:00', end_time: '11:00' }), lesson({ start_time: '14:00', end_time: '15:00' })];
    // 2026-11-30 16:00 Astana (+05:00) = 11:00 UTC.
    const lmsClasses = [
      { starts_at: Date.UTC(2026, 10, 30, 11, 0), duration_min: 60 },
      { starts_at: Date.UTC(2026, 10, 30, 13, 0), duration_min: null },
    ];
    assert.deepEqual(busyIntervals({ lessons, lmsClasses }, MON, null), [[540, 660], [840, 900], [960, 1020], [1080, 1170]]);
    assert.deepEqual(busyIntervals({ lessons, lmsClasses }, TUE, null), []);
  });

  const member = (id, byDate) => ({ id, busyByDate: byDate });
  const window = { dates: [MON], durationMin: 90, dayStart: '09:00', dayEnd: '14:00' };

  it('returns merged slots where everybody is free', () => {
    const members = [
      member('a', { [MON]: [[540, 630]] }), // 09:00-10:30
      member('b', { [MON]: [[720, 750]] }), // 12:00-12:30
      member('c', {}),
    ];
    assert.deepEqual(findSlots({ members, ...window }), [
      { date: MON, start: '10:30', end: '12:00', free_count: 3, total: 3 },
      { date: MON, start: '12:30', end: '14:00', free_count: 3, total: 3 },
    ]);
  });

  it('skips gaps shorter than the requested duration', () => {
    const members = [member('a', { [MON]: [[600, 690]] }), member('b', {}), member('c', {})];
    // Free: 09:00-10:00 (60 min, too short) and 11:30-14:00.
    assert.deepEqual(findSlots({ members, ...window }), [
      { date: MON, start: '11:30', end: '14:00', free_count: 3, total: 3 },
    ]);
  });

  it('falls back to the best partial slots when nobody-busy windows do not exist', () => {
    const members = [
      member('a', { [MON]: [[540, 840]] }), // busy all day
      member('b', {}),
      member('c', { [MON]: [[540, 660]] }), // 09:00-11:00
    ];
    assert.deepEqual(findSlots({ members, ...window }), [
      { date: MON, start: '11:00', end: '14:00', free_count: 2, total: 3 },
    ]);
  });

  it('caps the result at 20 slots ordered by date', () => {
    const dates = Array.from({ length: 14 }, (_, i) => `2026-12-${String(i + 1).padStart(2, '0')}`);
    const busy = Object.fromEntries(dates.map((d) => [d, [[660, 690]]])); // splits each day in two
    const members = [member('a', busy), member('b', {}), member('c', {})];
    const slots = findSlots({ members, dates, durationMin: 60, dayStart: '09:00', dayEnd: '14:00' });
    assert.equal(slots.length, 20);
    assert.equal(slots[0].date, '2026-12-01');
    assert.deepEqual(slots.map((s) => s.date), [...slots.map((s) => s.date)].sort());
  });

  it('counts minutes when all given members are free', () => {
    const a = member('a', { [MON]: [[540, 630]] });
    const b = member('b', { [MON]: [[600, 720]] });
    // 09:00-14:00 minus 09:00-12:00 = 120 minutes.
    assert.equal(commonFreeMinutes([a, b], { dates: [MON], dayStart: '09:00', dayEnd: '14:00' }), 120);
  });
});

describe('POST /api/groups/free-time', () => {
  let a; let b; let c; let d; let outsider;
  const body = (extra = {}) => ({ from: MON, to: MON, duration_min: 90, day_start: '09:00', day_end: '14:00', ...extra });

  async function addLesson(who, title, extra) {
    const subjectId = uuid();
    const now = Date.now();
    const res = await who.api.post('/api/sync').send({
      last_synced_at: 0,
      changes: {
        subjects: [{ id: subjectId, title, teacher_name: null, color_hex: null, is_deleted: false, updated_at: now }],
        lessons: [{
          id: uuid(), subject_id: subjectId, lesson_type: 'lecture', classroom: null, topic: null, updated_at: now,
          ...lesson(extra),
        }],
      },
    });
    assert.deepEqual(res.body.rejected, []);
  }

  before(async () => {
    await resetDb();
    ({ members: [a, b, c, d] } = await makeGroup(['Aigerim', 'Daniyar', 'Timur', 'Dana']));
    ({ members: [outsider] } = await makeGroup(['Stranger'], 'OTHER'));
    await addLesson(a, 'SecretAlgebra', { start_time: '09:00', end_time: '10:30' });
    await addLesson(b, 'SecretPhysics', { start_time: '12:00', end_time: '12:30' });
    await addLesson(c, 'SecretHistory', { day_of_week: 2 });
  });

  after(() => db.destroy());

  it('finds common windows for the whole group by default', async () => {
    const res = await a.api.post('/api/groups/free-time').send(body());
    assert.equal(res.status, 200, JSON.stringify(res.body));
    assert.deepEqual(res.body.slots, [
      { date: MON, start: '10:30', end: '12:00', free_count: 4, total: 4 },
      { date: MON, start: '12:30', end: '14:00', free_count: 4, total: 4 },
    ]);
    assert.deepEqual(res.body.without_schedule, [{ id: d.user.id, name: 'Dana' }]);
  });

  it('never returns lesson details or who is busy', async () => {
    const res = await a.api.post('/api/groups/free-time').send(body());
    const text = JSON.stringify(res.body);
    assert.ok(!text.includes('Secret'));
    assert.ok(!text.includes(b.user.id));
    assert.deepEqual(Object.keys(res.body.slots[0]).sort(), ['date', 'end', 'free_count', 'start', 'total']);
  });

  it('requires at least three members including the caller', async () => {
    const post = (ids) => a.api.post('/api/groups/free-time').send(body({ member_ids: ids }));
    assert.equal((await post([a.user.id, b.user.id])).status, 400);
    assert.equal((await post([b.user.id, c.user.id, d.user.id])).status, 400);
    assert.equal((await post([a.user.id, b.user.id, outsider.user.id])).status, 400);
    assert.equal((await post([a.user.id, a.user.id, b.user.id])).status, 400);
    const ok = await post([a.user.id, b.user.id, d.user.id, c.user.id]);
    assert.equal(ok.status, 200);
    assert.equal(ok.body.slots[0].total, 4);
    assert.equal(ok.body.slots[0].start, '10:30');
  });

  it('gives no windows when they would be one classmate\'s timetable', async () => {
    // Of the people besides the caller only c has a timetable: any window list would
    // be exactly c's free time, whatever day window the caller asks for.
    const res = await a.api.post('/api/groups/free-time').send(body({
      member_ids: [a.user.id, c.user.id, d.user.id], from: TUE, to: TUE, duration_min: 30, day_start: '00:00', day_end: '23:59',
    }));
    assert.equal(res.status, 200);
    assert.deepEqual(res.body.slots, []);
    assert.equal(res.body.too_few_schedules, true);
    assert.deepEqual(res.body.without_schedule, [{ id: d.user.id, name: 'Dana' }]);

    const normal = await a.api.post('/api/groups/free-time').send(body());
    assert.equal(normal.body.too_few_schedules, false);
  });

  it('validates the window', async () => {
    const post = (extra) => a.api.post('/api/groups/free-time').send(body(extra));
    assert.equal((await post({ to: '2026-12-14' })).status, 400); // 15 days
    assert.equal((await post({ to: '2026-12-13' })).status, 200); // 14 days
    assert.equal((await post({ from: '2026-12-02', to: '2026-12-01' })).status, 400);
    assert.equal((await post({ from: 'monday' })).status, 400);
    assert.equal((await post({ duration_min: 20 })).status, 400);
    assert.equal((await post({ duration_min: 300 })).status, 400);
    assert.equal((await post({ day_start: '15:00', day_end: '14:00' })).status, 400);
  });

  it('is unavailable to a group smaller than three and to users without a group', async () => {
    assert.equal((await outsider.api.post('/api/groups/free-time').send(body())).status, 400);
  });
});
