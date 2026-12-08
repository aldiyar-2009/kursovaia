import './setup.js';
import crypto from 'node:crypto';
import request from 'supertest';
import { createApp } from '../src/app.js';
import { db } from '../src/config/db.js';

export const app = createApp();
export const uuid = () => crypto.randomUUID();

export async function resetDb() {
  await db.migrate.rollback(undefined, true);
  await db.migrate.latest();
}

let counter = 0;
export async function registerUser(name = 'User', extra = {}) {
  counter += 1;
  const res = await request(app)
    .post('/api/auth/register')
    .send({ email: `user${counter}_${Date.now()}@test.dev`, password: 'secret123', name, ...extra });
  if (res.status !== 201) throw new Error(`register failed: ${res.status} ${JSON.stringify(res.body)}`);
  return { token: res.body.token, user: res.body.user, group: res.body.group };
}

export const authed = (token) => ({
  get: (url) => request(app).get(url).set('Authorization', `Bearer ${token}`),
  post: (url) => request(app).post(url).set('Authorization', `Bearer ${token}`),
  patch: (url) => request(app).patch(url).set('Authorization', `Bearer ${token}`),
  del: (url) => request(app).delete(url).set('Authorization', `Bearer ${token}`),
  delete: (url) => request(app).delete(url).set('Authorization', `Bearer ${token}`),
});

/**
 * Registers `names.length` users in one new group (the first one creates it).
 * @returns {Promise<{ groupId: string, members: { token: string, user: object, api: ReturnType<typeof authed> }[] }>}
 */
export async function makeGroup(names = ['Aigerim', 'Daniyar', 'Timur'], title = 'SE-2401') {
  const members = [];
  for (const name of names) {
    // eslint-disable-next-line no-await-in-loop
    const m = await registerUser(name);
    members.push({ token: m.token, user: m.user, api: authed(m.token) });
  }
  const created = await members[0].api.post('/api/groups').send({ title });
  if (created.status !== 201) throw new Error(`group create failed: ${created.status}`);
  const groupId = created.body.group.id;
  const code = created.body.group.invite_code;
  for (const m of members.slice(1)) {
    // eslint-disable-next-line no-await-in-loop
    const joined = await m.api.post('/api/groups/join').send({ invite_code: code });
    if (joined.status !== 200) throw new Error(`join failed: ${joined.status}`);
  }
  return { groupId, members };
}

export { db, request };
