import { after, before, describe, test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { app, db, request, resetDb } from './helpers.js';
import {
  importAll, importIfChanged, importIfEmpty, normGroup, parseAll, parseTimeRange, TIMETABLE_DIR,
} from '../src/services/timetable.service.js';

describe('college timetable import from Excel', () => {
  let rows;
  before(async () => {
    rows = await parseAll();
  });

  test('parseTimeRange understands both halves of a pair and a single range', () => {
    assert.deepEqual(parseTimeRange('8.00-8.45 8.50-9.35 '), ['08:00', '09:35']);
    assert.deepEqual(parseTimeRange('13.30-15.00'), ['13:30', '15:00']);
    assert.equal(parseTimeRange(''), null);
  });

  test('normGroup drops «Группа» and spaces', () => {
    assert.equal(normGroup('Группа  ПО2406'), 'ПО2406');
    assert.equal(normGroup('по 2501'), 'ПО2501');
  });

  test('real files: ПО2501, Monday, pair 1', () => {
    const first = rows.find((r) => r.group_name === 'ПО2501' && r.day_of_week === 1 && r.pair_no === 1);
    assert.equal(first.subject, 'Администрирование баз данных');
    assert.equal(first.start_time, '08:00');
    assert.equal(first.end_time, '09:35');
    assert.equal(first.room, 'С1.3.240');
    assert.equal(first.valid_from, '2026-09-01');
  });

  test('empty time comes from the shift bells (pair IV in the morning, pair 0 in the afternoon)', () => {
    const fourth = rows.find((r) => r.group_name === 'ПО2501' && r.day_of_week === 1 && r.pair_no === 4);
    assert.deepEqual([fourth.start_time, fourth.end_time], ['13:30', '15:00']);
    const zero = rows.find((r) => r.group_name === 'ПО2506' && r.pair_no === 0);
    assert.deepEqual([zero.start_time, zero.end_time], ['11:40', '13:15']);
  });

  test('3rd year: theory, production training and the 2nd semester theory', () => {
    const own = rows.filter((r) => r.group_name === 'ПО2406');
    const periods = [...new Set(own.map((r) => `${r.valid_from}..${r.valid_to}`))].sort();
    // II семестр III курса: 22.12.2026–26.04.2027, производственное обучение с 02.02.2027.
    assert.deepEqual(periods, ['2026-09-01..2026-10-12', '2026-10-13..2026-11-09', '2026-12-22..2027-02-01']);
  });

  test('2nd semester of the 3rd year: every group of the sheet, regular pairs', () => {
    const s2 = rows.filter((r) => r.valid_from === '2026-12-22' && !/факульт/i.test(r.subject));
    const groups = [...new Set(s2.map((r) => r.group_name))].sort();
    assert.deepEqual(groups, ['БҚ2404', 'БҚ2405', 'БҚ2409', 'ПО2401', 'ПО2402', 'ПО2403', 'ПО2406', 'ПО2407', 'ПО2408', 'ПО2410']);
    for (const g of groups) assert.equal(s2.filter((r) => r.group_name === g).length, 18, g);
    const mon1 = s2.find((r) => r.group_name === 'ПО2403' && r.day_of_week === 1 && r.pair_no === 1);
    assert.equal(mon1.subject, 'Разработка мобильных приложений');
    assert.deepEqual([mon1.start_time, mon1.end_time, mon1.room], ['08:00', '09:35', 'С1.3.243']);
    assert.equal(mon1.valid_to, '2027-02-01');
  });

  test('electives: blocks stacked under each other, the last one without its own header', () => {
    const el = rows.filter((r) => /факульт/i.test(r.subject));
    const of = (g) => el.filter((r) => r.group_name === g).map((r) => [r.day_of_week, r.pair_no, r.start_time, r.end_time]);
    assert.deepEqual(of('ПО2406'), [[1, 4, '13:30', '15:00'], [2, 4, '13:30', '15:00']]);
    // Afternoon groups: pair «0» with the time written in the cell.
    assert.deepEqual(of('ПО2401'), [[1, 0, '13:30', '15:00'], [5, 0, '13:30', '15:00']]);
    assert.deepEqual(of('БҚ2405'), [[1, 0, '11:40', '13:15'], [5, 0, '11:40', '13:15']]);
    assert.deepEqual(of('ПО2511'), [[3, 0, '13:30', '15:00'], [4, 0, '13:30', '15:00']]);
    const one = el.find((r) => r.group_name === 'ПО2511');
    assert.equal(one.teacher, 'Мухамеджанқызы М.');
    assert.equal(one.room, null);
    assert.equal(one.valid_from, '2026-12-22');
    assert.equal(new Set(el.map((r) => r.group_name)).size, 11);
  });
});

describe('GET /api/timetable', () => {
  before(async () => {
    await resetDb();
    await importIfEmpty(db);
  });

  test('importIfEmpty does nothing when lessons exist; importAll replaces them', async () => {
    assert.equal(await importIfEmpty(db), 0);
    const n = await importAll(db);
    const { c } = await db('timetable_lessons').count({ c: '*' }).first();
    assert.equal(Number(c), n);
  });

  test('lessons of a group (public, group normalised)', async () => {
    const res = await request(app).get('/api/timetable').query({ group: 'по 2501' });
    assert.equal(res.status, 200);
    assert.equal(res.body.group, 'ПО2501');
    assert.ok(res.body.lessons.length > 0);
    const [first] = res.body.lessons;
    assert.deepEqual(Object.keys(first).sort(), [
      'day_of_week', 'end_time', 'pair_no', 'room', 'start_time', 'subject', 'teacher', 'valid_from', 'valid_to',
    ]);
    assert.match(first.start_time, /^\d{2}:\d{2}$/);
    assert.match(first.valid_from, /^\d{4}-\d{2}-\d{2}$/);
  });

  test('unknown group -> empty list; missing group -> 400', async () => {
    const unknown = await request(app).get('/api/timetable').query({ group: 'XX0000' });
    assert.equal(unknown.status, 200);
    assert.deepEqual(unknown.body.lessons, []);
    assert.equal((await request(app).get('/api/timetable')).status, 400);
  });

  test('GET /api/timetable/groups lists the imported groups', async () => {
    const res = await request(app).get('/api/timetable/groups');
    assert.equal(res.status, 200);
    assert.ok(res.body.groups.includes('ПО2501'));
    assert.ok(res.body.groups.includes('ПО2406'));
    assert.deepEqual(res.body.groups, [...res.body.groups].sort());
  });
});

describe('timetable re-import when the files change', () => {
  let dir;
  before(async () => {
    await resetDb();
    dir = fs.mkdtempSync(path.join(os.tmpdir(), 'studyplan-tt-'));
    for (const f of fs.readdirSync(TIMETABLE_DIR)) fs.copyFileSync(path.join(TIMETABLE_DIR, f), path.join(dir, f));
  });
  after(async () => {
    fs.rmSync(dir, { recursive: true, force: true });
    await db.destroy();
  });

  const count = async () => Number((await db('timetable_lessons').count({ c: '*' }).first()).c);
  const manifest = () => JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8'));
  const writeManifest = (m) => fs.writeFileSync(path.join(dir, 'manifest.json'), JSON.stringify(m));

  test('imports into an empty table, then does nothing while the files are the same', async () => {
    const first = await importIfChanged(db, dir);
    assert.ok(first > 0);
    assert.equal(await count(), first);
    assert.equal(await importIfChanged(db, dir), 0);
  });

  test('re-imports when a source is added or a period changes', async () => {
    const m = manifest();
    const removed = m.sources.pop();
    writeManifest(m);
    const fewer = await importIfChanged(db, dir);
    assert.ok(fewer > 0);
    assert.equal(await count(), fewer);

    m.sources.push(removed);
    writeManifest(m);
    const more = await importIfChanged(db, dir);
    assert.ok(more > fewer);

    m.sources[0].valid_to = '2026-11-30';
    writeManifest(m);
    assert.equal(await importIfChanged(db, dir), more);
    assert.equal(await importIfChanged(db, dir), 0);
  });
});
