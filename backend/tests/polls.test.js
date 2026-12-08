import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { authed, db, makeGroup, registerUser, resetDb } from './helpers.js';

const draft = (extra = {}) => ({
  question: 'When is the consultation?',
  options: ['Thu 15:00', 'Fri 13:00', 'Sat 10:00'],
  ...extra,
});

describe('Group polls API', () => {
  let a; let b; let c; let outsider; let loner;

  before(async () => {
    await resetDb();
    ({ members: [a, b, c] } = await makeGroup(['Aigerim', 'Daniyar', 'Timur']));
    ({ members: [outsider] } = await makeGroup(['Stranger'], 'OTHER'));
    loner = authed((await registerUser('Loner')).token);
  });

  after(() => db.destroy());

  const create = async (who, extra) => {
    const res = await who.api.post('/api/polls').send(draft(extra));
    assert.equal(res.status, 201, JSON.stringify(res.body));
    return res.body.poll;
  };
  const vote = (who, poll, ids) => who.api.post(`/api/polls/${poll.id}/vote`).send({ option_ids: ids });

  it('creates a poll with ordered options and no visible results', async () => {
    const poll = await create(a);
    assert.equal(poll.question, 'When is the consultation?');
    assert.deepEqual(poll.options.map((o) => o.text), ['Thu 15:00', 'Fri 13:00', 'Sat 10:00']);
    assert.equal(poll.results_visible, false);
    assert.equal(poll.voters_count, 0);
    assert.equal(poll.members_count, 3);
    assert.equal(poll.author_name, 'Aigerim');
    assert.ok(poll.options.every((o) => !('votes' in o)));
  });

  it('rejects invalid drafts', async () => {
    const post = (extra) => a.api.post('/api/polls').send(draft(extra));
    assert.equal((await post({ options: ['only one'] })).status, 400);
    assert.equal((await post({ options: Array.from({ length: 11 }, (_, i) => `o${i}`) })).status, 400);
    assert.equal((await post({ options: ['a', '  '] })).status, 400);
    // The same answer twice is not a choice (compared without case and outer spaces).
    assert.equal((await post({ options: ['Chat bot', ' chat BOT ', 'Site'] })).status, 400);
    assert.equal((await post({ question: ' ' })).status, 400);
    assert.equal((await post({ closes_at: 'tomorrow' })).status, 400);
  });

  it('requires a group', async () => {
    assert.equal((await loner.post('/api/polls').send(draft())).status, 400);
    const list = await loner.get('/api/polls');
    assert.equal(list.status, 200);
    assert.deepEqual(list.body.polls, []);
  });

  it('lists only polls of the own group, newest first', async () => {
    const first = await create(a, { question: 'First' });
    const second = await create(b, { question: 'Second' });
    const mine = (await c.api.get('/api/polls')).body.polls.map((p) => p.id);
    assert.ok(mine.indexOf(second.id) < mine.indexOf(first.id));
    assert.deepEqual((await outsider.api.get('/api/polls')).body.polls, []);
  });

  it('answers 404 to another group for vote, close and delete', async () => {
    const poll = await create(a);
    assert.equal((await vote(outsider, poll, [poll.options[0].id])).status, 404);
    assert.equal((await outsider.api.post(`/api/polls/${poll.id}/close`)).status, 404);
    assert.equal((await outsider.api.del(`/api/polls/${poll.id}`)).status, 404);
  });

  it('shows counts and voter names after voting in an open poll', async () => {
    const poll = await create(a);
    const voted = await vote(b, poll, [poll.options[1].id]);
    assert.equal(voted.status, 200);
    const p = voted.body.poll;
    assert.equal(p.results_visible, true);
    assert.deepEqual(p.my_option_ids, [poll.options[1].id]);
    assert.deepEqual(p.options.map((o) => o.votes), [0, 1, 0]);
    assert.deepEqual(p.options[1].voters, [{ id: b.user.id, name: 'Daniyar' }]);
    assert.equal(p.voters_count, 1);

    // A member who has not voted yet still sees no results.
    const forC = (await c.api.get('/api/polls')).body.polls.find((x) => x.id === poll.id);
    assert.equal(forC.results_visible, false);
    assert.equal(forC.voters_count, 1);
    assert.ok(forC.options.every((o) => !('votes' in o) && !('voters' in o)));
  });

  it('never exposes who voted in an anonymous poll', async () => {
    const poll = await create(a, { is_anonymous: true, question: 'Anonymous one' });
    await vote(b, poll, [poll.options[0].id]);
    const p = (await vote(c, poll, [poll.options[0].id])).body.poll;
    assert.deepEqual(p.options.map((o) => o.votes), [2, 0, 0]);
    assert.ok(p.options.every((o) => !('voters' in o)));
    const text = JSON.stringify(p);
    assert.ok(!text.includes(b.user.id), 'another voter id leaked');
    assert.ok(!text.includes('Daniyar'), 'another voter name leaked');

    const listed = (await c.api.get('/api/polls')).body.polls.find((x) => x.id === poll.id);
    assert.ok(!JSON.stringify(listed).includes(b.user.id));
  });

  it('replaces the previous vote and enforces single choice', async () => {
    const poll = await create(a);
    const [o1, o2] = poll.options;
    assert.equal((await vote(b, poll, [o1.id, o2.id])).status, 400);
    assert.equal((await vote(b, poll, [])).status, 400);
    await vote(b, poll, [o1.id]);
    const again = await vote(b, poll, [o2.id]);
    assert.deepEqual(again.body.poll.options.map((o) => o.votes), [0, 1, 0]);
    assert.equal(again.body.poll.voters_count, 1);
  });

  it('accepts several options in a multiple-choice poll', async () => {
    const poll = await create(a, { is_multiple: true });
    const res = await vote(b, poll, [poll.options[0].id, poll.options[2].id]);
    assert.deepEqual(res.body.poll.options.map((o) => o.votes), [1, 0, 1]);
    assert.equal(res.body.poll.voters_count, 1);
  });

  it('rejects an option of another poll', async () => {
    const one = await create(a);
    const two = await create(a);
    assert.equal((await vote(b, one, [two.options[0].id])).status, 400);
  });

  it('treats a poll past closes_at as closed', async () => {
    const poll = await create(a, { closes_at: Date.now() + 60_000 });
    await db('polls').where({ id: poll.id }).update({ closes_at: Date.now() - 1000 });
    assert.equal((await vote(b, poll, [poll.options[0].id])).status, 409);
    const listed = (await b.api.get('/api/polls')).body.polls.find((x) => x.id === poll.id);
    assert.equal(listed.is_closed, true);
    assert.equal(listed.results_visible, true);
  });

  it('lets only the author close and delete', async () => {
    const poll = await create(a);
    assert.equal((await b.api.post(`/api/polls/${poll.id}/close`)).status, 403);
    assert.equal((await b.api.del(`/api/polls/${poll.id}`)).status, 403);
    const closed = await a.api.post(`/api/polls/${poll.id}/close`);
    assert.equal(closed.status, 200);
    assert.equal(closed.body.poll.is_closed, true);
    assert.equal((await vote(b, poll, [poll.options[0].id])).status, 409);
    assert.equal((await a.api.del(`/api/polls/${poll.id}`)).status, 200);
    assert.ok(!(await a.api.get('/api/polls')).body.polls.some((x) => x.id === poll.id));
  });
});
