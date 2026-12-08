const { test, describe } = require('node:test');
const assert = require('node:assert/strict');
const { parseAll, parseTimeRange, normGroup } = require('../src/services/timetableImporter');

describe('Импорт расписания из Excel', () => {
  test('parseTimeRange понимает две половины пары и одну', () => {
    assert.deepEqual(parseTimeRange('8.00-8.45 8.50-9.35 '), ['08:00', '09:35']);
    assert.deepEqual(parseTimeRange('13.30-15.00'), ['13:30', '15:00']);
    assert.equal(parseTimeRange(''), null);
  });

  test('normGroup убирает «Группа» и пробелы', () => {
    assert.equal(normGroup('Группа  ПО2406'), 'ПО2406');
  });

  test('реальные файлы: ПО2501, понедельник, 1 пара', async () => {
    const rows = await parseAll();
    const first = rows.find((r) => r.group_name === 'ПО2501' && r.day_of_week === 1 && r.pair_no === 1);
    assert.equal(first.subject, 'Администрирование баз данных');
    assert.equal(first.start_time, '08:00');
    assert.equal(first.end_time, '09:35');
    assert.equal(first.room, 'С1.3.240');
    assert.equal(first.valid_from, '2026-09-01');
  });

  test('пустое время берётся из звонков смены (IV пара утром, 0 пара днём)', async () => {
    const rows = await parseAll();
    const fourth = rows.find((r) => r.group_name === 'ПО2501' && r.day_of_week === 1 && r.pair_no === 4);
    assert.deepEqual([fourth.start_time, fourth.end_time], ['13:30', '15:00']);
    const zero = rows.find((r) => r.group_name === 'ПО2506' && r.pair_no === 0);
    assert.deepEqual([zero.start_time, zero.end_time], ['11:40', '13:15']);
  });

  test('у 3 курса два периода: теория и производственное обучение', async () => {
    const rows = (await parseAll()).filter((r) => r.group_name === 'ПО2406');
    const periods = [...new Set(rows.map((r) => `${r.valid_from}..${r.valid_to}`))].sort();
    assert.deepEqual(periods, ['2026-09-01..2026-10-12', '2026-10-13..2026-11-09']);
  });
});
