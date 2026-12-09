import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { authed, db, registerUser, resetDb } from './helpers.js';

// Own file (own process): the limiters keep their counters in memory for the whole run.
describe('POST /api/groups/join: concurrent guesses are limited too', () => {
  before(resetDb);
  after(() => db.destroy());

  it('a burst of parallel wrong codes gets at most 10 answers past the limiter', async () => {
    const guesser = authed((await registerUser('Burst')).token);
    const results = await Promise.all(
      Array.from({ length: 25 }, (_, i) => guesser.post('/api/groups/join').send({ invite_code: `QQQQ${String(i).padStart(2, '0')}` })),
    );
    const statuses = results.map((r) => r.status);
    assert.equal(statuses.filter((s) => s === 404).length, 10, statuses.join(','));
    assert.equal(statuses.filter((s) => s === 429).length, 15);
  });
});
