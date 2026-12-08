const { test, describe, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { app, request, setupFakePortal, loginAs, cleanup, teardown } = require('./helpers/setup');

describe('Группа: участники, ДЗ, чат, материалы (без старосты)', () => {
  const suffix = String(Date.now()).slice(-5);
  const loginA = `9120001${suffix}`;
  const loginB = `9120002${suffix}`;
  const group = `ГР${suffix}`;
  let fake;
  let a;
  let b;
  let homeworkId;
  let materialId;

  const as = (user) => ({
    get: (url) => request(app).get(url).set('Authorization', `Bearer ${user.token}`),
    post: (url) => request(app).post(url).set('Authorization', `Bearer ${user.token}`),
    patch: (url) => request(app).patch(url).set('Authorization', `Bearer ${user.token}`),
    delete: (url) => request(app).delete(url).set('Authorization', `Bearer ${user.token}`),
  });

  before(async () => {
    fake = await setupFakePortal({ group });
    a = await loginAs(loginA, `pw-${loginA}`);
    b = await loginAs(loginB, `pw-${loginB}`);
  });
  after(async () => {
    await cleanup([loginA, loginB], group);
    await teardown(fake);
  });

  test('оба студента автоматически в одной группе', async () => {
    assert.equal(a.group.id, b.group.id);
    const res = await as(a).get('/api/groups/me');
    assert.equal(res.body.members_count, 2);
    assert.equal(res.body.role, undefined);
    assert.equal(res.body.group.invite_code.length, 6);
  });

  test('список участников с пометкой «вы»', async () => {
    const res = await as(a).get('/api/groups/me/members');
    assert.equal(res.body.members.length, 2);
    assert.equal(res.body.members.filter((m) => m.is_me).length, 1);
  });

  test('любой участник добавляет ДЗ → в чате появляется уведомление', async () => {
    const res = await as(b).post('/api/groups/me/homework').send({
      title: 'Лабораторная 3',
      subject_title: 'Разработка мобильных приложений',
      due_date: '2026-12-01T18:00:00.000Z',
    });
    assert.equal(res.status, 201);
    homeworkId = res.body.homework.id;
    assert.equal(res.body.message.kind, 'homework');

    const list = await as(a).get('/api/groups/me/homework');
    assert.ok(list.body.homework.some((h) => h.id === homeworkId && !h.is_mine));

    const chat = await as(a).get('/api/groups/me/messages');
    const note = chat.body.messages.find((m) => m.kind === 'homework');
    assert.equal(note.homework.id, homeworkId);
    assert.equal(note.homework.title, 'Лабораторная 3');
    assert.match(note.body, /добавил\(а\) домашнее задание/);
  });

  test('ДЗ без названия или срока → 400', async () => {
    assert.equal((await as(a).post('/api/groups/me/homework').send({ title: '' })).status, 400);
  });

  test('редактировать и удалять ДЗ может только автор', async () => {
    assert.equal((await as(a).patch(`/api/groups/me/homework/${homeworkId}`).send({ title: 'x' })).status, 403);
    const ok = await as(b).patch(`/api/groups/me/homework/${homeworkId}`).send({ title: 'Лабораторная 3 (обновлено)' });
    assert.equal(ok.body.homework.title, 'Лабораторная 3 (обновлено)');
    assert.equal((await as(a).delete(`/api/groups/me/homework/${homeworkId}`)).status, 403);
  });

  test('чат: сообщения и получение новых после id', async () => {
    const sent = await as(a).post('/api/groups/me/messages').send({ body: 'Привет!' });
    assert.equal(sent.status, 201);
    const after = await as(b).get(`/api/groups/me/messages?after=${sent.body.message.id - 1}`);
    assert.deepEqual(after.body.messages.map((m) => m.body), ['Привет!']);
  });

  test('материалы: загрузка, список, скачивание, удаление только автором', async () => {
    const up = await as(a)
      .post('/api/groups/me/materials')
      .attach('file', Buffer.from('hello'), 'Конспект.txt');
    assert.equal(up.status, 201);
    materialId = up.body.material.id;
    assert.equal(up.body.material.file_name, 'Конспект.txt');

    const list = await as(b).get('/api/groups/me/materials');
    assert.equal(list.body.materials[0].size, 5);

    const dl = await as(b).get(`/api/groups/me/materials/${materialId}/download`);
    assert.equal(dl.status, 200);
    assert.equal(dl.text ?? dl.body.toString(), 'hello');

    assert.equal((await as(b).delete(`/api/groups/me/materials/${materialId}`)).status, 403);
    assert.equal((await as(a).delete(`/api/groups/me/materials/${materialId}`)).status, 200);
  });

  test('выход из группы и вход обратно по коду приглашения', async () => {
    assert.equal((await as(b).post('/api/groups/leave')).status, 200);
    assert.equal((await as(b).get('/api/groups/me')).body.group, null);
    assert.equal((await as(b).get('/api/groups/me/homework')).status, 404);

    const join = await as(b).post('/api/groups/join').send({ invite_code: a.group.invite_code });
    assert.equal(join.status, 200);
    assert.equal((await as(b).post('/api/groups/join').send({ invite_code: 'XXXXXX' })).status, 409);
  });
});
