import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { buildTeams } from '../src/services/team-builder.js';
import { db, makeGroup, resetDb } from './helpers.js';

const person = (id, skills = []) => ({ id, name: id.toUpperCase(), skills });
const noOverlap = () => 0;

describe('team builder', () => {
  const eight = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'].map((id) => person(id));

  it('is deterministic for a seed and uses every member exactly once', () => {
    const one = buildTeams({ members: eight, teamCount: 3, seed: 42, sharedMinutes: noOverlap });
    const two = buildTeams({ members: eight, teamCount: 3, seed: 42, sharedMinutes: noOverlap });
    assert.deepEqual(one, two);
    assert.deepEqual(one.flat().map((m) => m.id).sort(), eight.map((m) => m.id));
  });

  it('gives different line-ups for different seeds', () => {
    const key = (teams) => JSON.stringify(teams.map((t) => t.map((m) => m.id)));
    const variants = new Set([1, 2, 3, 4, 5].map((seed) => key(buildTeams({ members: eight, teamCount: 2, seed, sharedMinutes: noOverlap }))));
    assert.ok(variants.size > 1);
  });

  it('keeps team sizes within one of each other', () => {
    for (const teamCount of [2, 3, 5]) {
      const sizes = buildTeams({ members: eight, teamCount, seed: 7, sharedMinutes: noOverlap }).map((t) => t.length);
      assert.equal(sizes.length, teamCount);
      assert.ok(Math.max(...sizes) - Math.min(...sizes) <= 1, `sizes ${sizes}`);
    }
  });

  it('spreads people with the same skill across teams', () => {
    const members = [person('a', ['Flutter']), person('b', ['flutter']), person('c', ['SQL']), person('d', ['sql'])];
    for (const seed of [1, 2, 3, 4, 5, 6]) {
      const teams = buildTeams({ members, teamCount: 2, seed, sharedMinutes: noOverlap });
      for (const team of teams) {
        assert.deepEqual(team.map((m) => m.skills[0].toLowerCase()).sort(), ['flutter', 'sql'], `seed ${seed}`);
      }
    }
  });

  it('prefers the team with more shared free time when skills do not decide', () => {
    const members = [person('a'), person('b'), person('c'), person('d')];
    const friends = { a: 'c', c: 'a', b: 'd', d: 'b' };
    const sharedMinutes = (x, y) => (friends[x] === y ? 600 : 0);
    for (const seed of [1, 2, 3, 4, 5, 6]) {
      const teams = buildTeams({ members, teamCount: 2, seed, sharedMinutes });
      for (const team of teams) assert.equal(friends[team[0].id], team[1].id, `seed ${seed}`);
    }
  });
});

describe('skills and POST /api/groups/teams/suggest', () => {
  let a; let b; let c; let d; let e; let outsider;

  before(async () => {
    await resetDb();
    ({ members: [a, b, c, d, e] } = await makeGroup(['Aigerim', 'Daniyar', 'Timur', 'Dana', 'Erlan']));
    ({ members: [outsider] } = await makeGroup(['Stranger'], 'OTHER'));
  });

  after(() => db.destroy());

  it('saves trimmed, de-duplicated skills in the profile', async () => {
    const res = await a.api.patch('/api/auth/me').send({ skills: [' Flutter ', 'SQL', 'flutter'] });
    assert.equal(res.status, 200);
    assert.deepEqual(res.body.user.skills, ['Flutter', 'SQL']);
    assert.ok(!('skills_json' in res.body.user));
    assert.deepEqual((await a.api.get('/api/auth/me')).body.user.skills, ['Flutter', 'SQL']);
    // Changing only the name keeps the skills.
    assert.deepEqual((await a.api.patch('/api/auth/me').send({ name: 'Aigerim' })).body.user.skills, ['Flutter', 'SQL']);
  });

  it('rejects invalid skills', async () => {
    const patch = (skills) => a.api.patch('/api/auth/me').send({ skills });
    assert.equal((await patch('Flutter')).status, 400);
    assert.equal((await patch(Array.from({ length: 11 }, (_, i) => `s${i}`))).status, 400);
    assert.equal((await patch(['x'.repeat(33)])).status, 400);
    assert.equal((await patch(['ok', ' '])).status, 400);
    assert.equal((await patch([42])).status, 400);
    assert.equal((await patch([])).status, 200);
  });

  it('shows skills of group members', async () => {
    await a.api.patch('/api/auth/me').send({ skills: ['Flutter'] });
    const me = (await b.api.get('/api/groups/me')).body.members;
    assert.deepEqual(me.find((m) => m.id === a.user.id).skills, ['Flutter']);
    assert.deepEqual(me.find((m) => m.id === b.user.id).skills, []);
  });

  it('suggests balanced teams and repeats them for the same seed', async () => {
    const first = await a.api.post('/api/groups/teams/suggest').send({ team_size: 2, seed: 5 });
    assert.equal(first.status, 200, JSON.stringify(first.body));
    assert.equal(first.body.seed, 5);
    assert.deepEqual(first.body.teams.map((t) => t.members.length).sort(), [1, 2, 2]);
    const everyone = first.body.teams.flatMap((t) => t.members.map((m) => m.id)).sort();
    assert.deepEqual(everyone, [a, b, c, d, e].map((m) => m.user.id).sort());
    const withA = first.body.teams.find((t) => t.members.some((m) => m.id === a.user.id));
    assert.deepEqual(withA.skills, ['Flutter']);
    // Nobody has lessons: 7 days x 11 hours (09:00-20:00) are all shared. A team of one
    // gets no number: it would be that person's own free time.
    for (const team of first.body.teams) {
      assert.equal(team.shared_free_hours, team.members.length > 1 ? 77 : null);
    }
    const again = await b.api.post('/api/groups/teams/suggest').send({ team_size: 2, seed: 5 });
    assert.deepEqual(again.body.teams, first.body.teams);
  });

  it('picks a seed when none is given and accepts team_count', async () => {
    const res = await a.api.post('/api/groups/teams/suggest').send({ team_count: 2 });
    assert.equal(res.status, 200);
    assert.ok(Number.isInteger(res.body.seed));
    assert.deepEqual(res.body.teams.map((t) => t.members.length).sort(), [2, 3]);
  });

  it('validates the request', async () => {
    const post = (body) => a.api.post('/api/groups/teams/suggest').send(body);
    assert.equal((await post({})).status, 400);
    assert.equal((await post({ team_size: 2, team_count: 2 })).status, 400);
    assert.equal((await post({ team_size: 1 })).status, 400);
    assert.equal((await post({ team_size: 11 })).status, 400);
    assert.equal((await post({ team_size: 5 })).status, 400); // one team only
    assert.equal((await post({ team_count: 6 })).status, 400); // more teams than people
    assert.equal((await post({ team_size: 2, seed: 'x' })).status, 400);
    assert.equal((await post({ team_size: 2, member_ids: [a.user.id, outsider.user.id] })).status, 400);
    assert.equal((await outsider.api.post('/api/groups/teams/suggest').send({ team_size: 2 })).status, 400);
  });
});
