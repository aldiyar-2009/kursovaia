/**
 * Общая подготовка API-тестов: подставной SmartNation вместо настоящего портала
 * и вход тестовых студентов через POST /api/auth/smartnation.
 */
const request = require('supertest');
const app = require('../../src/app');
const db = require('../../src/config/db');
const sessions = require('../../src/services/smartnationSessions');
const { SmartNationClient } = require('../../src/services/smartnationClient');
const { startFakeSmartNation } = require('./fakeSmartNation');

async function setupFakePortal({ group } = {}) {
  const fake = await startFakeSmartNation({ group });
  sessions.setClientFactory((opts) => new SmartNationClient({ ...opts, baseUrl: fake.baseUrl }));
  return fake;
}

async function loginAs(login, password, extra = {}) {
  const res = await request(app).post('/api/auth/smartnation').send({ login, password, ...extra });
  if (res.status !== 200) throw new Error(`login ${login}: ${res.status} ${JSON.stringify(res.body)}`);
  return res.body;
}

/** Удалить тестовых пользователей (по ИИН) и их группу колледжа. */
async function cleanup(logins, groupName) {
  await db('users').whereIn('sn_iin', logins).del();
  if (groupName) await db('groups').where({ sn_group_name: groupName }).del();
}

async function teardown(fake) {
  fake.server.closeAllConnections();
  fake.server.close();
  await db.destroy();
}

module.exports = { app, db, request, setupFakePortal, loginAs, cleanup, teardown };
