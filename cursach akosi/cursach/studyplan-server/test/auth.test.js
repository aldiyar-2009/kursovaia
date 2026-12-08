const { test, describe, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { randomUUID } = require('crypto');
const { app, db, request, setupFakePortal, loginAs, cleanup, teardown } = require('./helpers/setup');

describe('Вход через SmartNation', () => {
  const suffix = String(Date.now()).slice(-6);
  const login = `911000${suffix}`; // у каждого тестового файла свой префикс ИИН
  const group = `АУ${suffix}`;
  const guestId = randomUUID();
  let fake;

  before(async () => {
    fake = await setupFakePortal({ group });
  });
  after(async () => {
    await cleanup([login], group);
    await teardown(fake);
  });

  test('неверный пароль → 401', async () => {
    const res = await request(app).post('/api/auth/smartnation').send({ login, password: 'wrong' });
    assert.equal(res.status, 401);
  });

  test('пустые поля → 400', async () => {
    const res = await request(app).post('/api/auth/smartnation').send({});
    assert.equal(res.status, 400);
  });

  test('первый вход: создаётся аккаунт с guest_id, студент попадает в группу колледжа', async () => {
    const body = await loginAs(login, `pw-${login}`, { guest_id: guestId });
    assert.ok(body.token);
    assert.equal(body.user.id, guestId);
    assert.equal(body.user.full_name, `Студент ${login.slice(-4)}`);
    assert.equal(body.user.sn_group, group);
    assert.equal(body.group.name, group);
    assert.equal(body.user.role, undefined, 'ролей больше нет');

    const row = await db('users').where({ id: guestId }).first();
    assert.ok(row.sn_credentials_enc && !row.sn_credentials_enc.includes(`pw-${login}`), 'пароль зашифрован');
  });

  test('повторный вход — тот же пользователь', async () => {
    const body = await loginAs(login, `pw-${login}`, { guest_id: randomUUID() });
    assert.equal(body.user.id, guestId);
  });

  test('GET /api/auth/me и PATCH /api/auth/me', async () => {
    const { token } = await loginAs(login, `pw-${login}`);
    const me = await request(app).get('/api/auth/me').set('Authorization', `Bearer ${token}`);
    assert.equal(me.status, 200);
    assert.equal(me.body.user.login, login);

    const upd = await request(app)
      .patch('/api/auth/me')
      .set('Authorization', `Bearer ${token}`)
      .send({ full_name: 'Новое Имя' });
    assert.equal(upd.body.user.full_name, 'Новое Имя');
  });

  test('без токена → 401', async () => {
    assert.equal((await request(app).get('/api/auth/me')).status, 401);
  });
});
