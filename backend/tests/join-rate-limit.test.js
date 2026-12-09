import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { db, makeGroup, registerUser, authed, resetDb } from './helpers.js';

describe('POST /api/groups/join is rate-limited (failed attempts only)', () => {
  let code;
  before(async () => {
    await resetDb();
    const { members: [owner] } = await makeGroup(['Owner'], 'RATE');
    code = (await owner.api.get('/api/groups/me')).body.group.invite_code;
  });
  after(() => db.destroy());

  it('stops guessing invite codes after 10 failed attempts, other users are not affected', async () => {
    const guesser = authed((await registerUser('Guesser')).token);
    for (let i = 0; i < 10; i += 1) {
      // eslint-disable-next-line no-await-in-loop
      assert.equal((await guesser.post('/api/groups/join').send({ invite_code: `ZZZZ${i}0` })).status, 404);
    }
    const blocked = await guesser.post('/api/groups/join').send({ invite_code: code });
    assert.equal(blocked.status, 429);

    const other = authed((await registerUser('Other')).token);
    assert.equal((await other.post('/api/groups/join').send({ invite_code: code })).status, 200);
  });

  it('successful joins do not count: a user may switch groups often', async () => {
    const mover = authed((await registerUser('Mover')).token);
    for (let i = 0; i < 15; i += 1) {
      // eslint-disable-next-line no-await-in-loop
      assert.equal((await mover.post('/api/groups/join').send({ invite_code: code })).status, 200);
      // eslint-disable-next-line no-await-in-loop
      assert.equal((await mover.post('/api/groups/leave')).status, 200);
    }
  });

  it('failed attempts from one IP are limited across users (60 per 15 min)', async () => {
    // The first test already spent 10 failures from this IP.
    let failures = 10;
    let blockedAt = null;
    for (let u = 0; u < 7 && blockedAt == null; u += 1) {
      // eslint-disable-next-line no-await-in-loop
      const api = authed((await registerUser(`Ip${u}`)).token);
      for (let i = 0; i < 9; i += 1) {
        // eslint-disable-next-line no-await-in-loop
        const res = await api.post('/api/groups/join').send({ invite_code: `YYYY${u}${i}` });
        if (res.status === 429) {
          blockedAt = failures;
          break;
        }
        assert.equal(res.status, 404);
        failures += 1;
      }
    }
    assert.equal(blockedAt, 60);
  });
});
