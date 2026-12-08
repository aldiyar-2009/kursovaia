const { test, describe, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('crypto');
const { app, db, request, setupFakePortal, loginAs, cleanup, teardown } = require('./helpers/setup');

describe('Двусторонняя синхронизация (offline-first)', () => {
  const suffix = String(Date.now()).slice(-6);
  const login = `913000${suffix}`;
  const group = `СН${suffix}`;
  let fake;
  let token;

  const subjectId = randomUUID();
  const lessonId = randomUUID();
  const deadlineId = randomUUID();
  const now = () => new Date().toISOString();
  const sync = (body) => request(app).post('/api/sync').set('Authorization', `Bearer ${token}`).send(body);

  before(async () => {
    fake = await setupFakePortal({ group });
    token = (await loginAs(login, `pw-${login}`)).token;
  });
  after(async () => {
    await cleanup([login], group);
    await teardown(fake);
  });

  test('push: предмет, занятие и дедлайн с категорией принимаются', async () => {
    const res = await sync({
      last_sync_at: null,
      changes: {
        subjects: { created: [{ id: subjectId, title: 'Базы данных', teacher_name: 'Иванов', color_hex: '#6366F1', updated_at: now() }] },
        lessons: {
          created: [{ id: lessonId, subject_id: subjectId, day_of_week: 1, start_time: '08:00', end_time: '09:35', lesson_type: 'lecture', valid_from: '2026-09-01', updated_at: now() }],
        },
        deadlines: {
          created: [{ id: deadlineId, subject_id: subjectId, title: 'Курс Coursera', due_date: '2026-12-01T10:00:00.000Z', category: 'course', is_group: true, updated_at: now() }],
        },
      },
    });
    assert.equal(res.status, 200);
    assert.equal(res.body.stats.accepted, 3);

    const row = await db('deadlines').where({ id: deadlineId }).first();
    assert.equal(row.category, 'course');
    assert.equal(row.is_group, false, 'групповых дедлайнов больше нет — флаг игнорируется');
  });

  test('неизвестная категория → 400', async () => {
    const res = await sync({
      changes: { deadlines: { created: [{ id: randomUUID(), title: 'x', due_date: now(), category: 'nope', updated_at: now() }] } },
    });
    assert.equal(res.status, 400);
  });

  test('pull с нуля возвращает свои записи без служебных полей', async () => {
    const res = await sync({ last_sync_at: null, changes: {} });
    const d = res.body.changes.deadlines.find((x) => x.id === deadlineId);
    assert.equal(d.category, 'course');
    assert.equal(d.is_group, undefined);
    assert.ok(res.body.changes.subjects.some((s) => s.id === subjectId));
  });

  test('LWW: более старая правка → конфликт', async () => {
    const res = await sync({
      changes: { deadlines: { updated: [{ id: deadlineId, title: 'старое', updated_at: '2020-01-01T00:00:00.000Z' }] } },
    });
    assert.deepEqual(res.body.conflicts.deadlines, [deadlineId]);
  });

  test('мягкое удаление', async () => {
    await sync({ changes: { deadlines: { deleted: [{ id: deadlineId, updated_at: now() }] } } });
    assert.equal((await db('deadlines').where({ id: deadlineId }).first()).is_deleted, true);
  });
});
