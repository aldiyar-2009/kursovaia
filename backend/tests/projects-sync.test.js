import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { db, makeGroup, resetDb, uuid } from './helpers.js';

const sync = (who, changes = {}, lastSyncedAt = 0) =>
  who.api.post('/api/sync').send({ last_synced_at: lastSyncedAt, changes });

const project = (groupId, memberIds, extra = {}) => ({
  id: uuid(),
  group_id: groupId,
  title: 'DB coursework',
  description: null,
  due_date: null,
  member_ids_json: JSON.stringify(memberIds),
  is_deleted: false,
  updated_at: Date.now(),
  ...extra,
});

const card = (projectId, extra = {}) => ({
  id: uuid(),
  project_id: projectId,
  title: 'ER diagram',
  description: null,
  status: 'todo',
  assignee_id: null,
  due_date: null,
  position: 0,
  completed_at: null,
  is_deleted: false,
  updated_at: Date.now(),
  ...extra,
});

const reasonFor = (res, id) => res.body.rejected.find((r) => r.id === id)?.reason;

describe('Projects and cards sync', () => {
  let groupId; let a; let b; let c; let outsider; let otherGroupId;

  before(async () => {
    await resetDb();
    ({ groupId, members: [a, b, c] } = await makeGroup(['Aigerim', 'Daniyar', 'Timur']));
    ({ groupId: otherGroupId, members: [outsider] } = await makeGroup(['Stranger'], 'OTHER'));
  });

  after(() => db.destroy());

  /** A project with members [a, b] and one card, pushed by `a`. */
  async function seedProject(memberIds = [a.user.id, b.user.id]) {
    const p = project(groupId, memberIds);
    const k = card(p.id);
    const res = await sync(a, { projects: [p], project_cards: [k] });
    assert.equal(res.status, 200, JSON.stringify(res.body));
    assert.deepEqual(res.body.rejected, []);
    return { p, k };
  }

  it('shares a project and its cards with the whole group but not with other groups', async () => {
    const { p, k } = await seedProject();
    for (const member of [b, c]) {
      // eslint-disable-next-line no-await-in-loop
      const pulled = (await sync(member)).body.changes;
      assert.ok(pulled.projects.some((x) => x.id === p.id));
      assert.ok(pulled.project_cards.some((x) => x.id === k.id));
    }
    const foreign = (await sync(outsider)).body.changes;
    assert.ok(!foreign.projects.some((x) => x.id === p.id));
    assert.ok(!foreign.project_cards.some((x) => x.id === k.id));
  });

  it('lets another project member edit a card with LWW', async () => {
    const { k } = await seedProject();
    const newer = await sync(b, { project_cards: [{ ...k, status: 'in_progress', updated_at: k.updated_at + 10 }] });
    assert.deepEqual(newer.body.applied.project_cards, [k.id]);
    assert.equal((await db('project_cards').where({ id: k.id }).first()).status, 'in_progress');

    const older = await sync(a, { project_cards: [{ ...k, status: 'done', updated_at: k.updated_at + 5 }] });
    assert.equal(reasonFor(older, k.id), 'stale');
    assert.equal(older.body.changes.project_cards.find((x) => x.id === k.id).status, 'in_progress');
  });

  it('rejects edits from a group member outside the project and returns the server copy', async () => {
    const { p, k } = await seedProject();
    const res = await sync(c, {
      projects: [{ ...p, title: 'Hijacked', updated_at: p.updated_at + 10 }],
      project_cards: [{ ...k, title: 'Hijacked', updated_at: k.updated_at + 10 }, card(p.id)],
    });
    assert.equal(reasonFor(res, p.id), 'forbidden');
    assert.equal(reasonFor(res, k.id), 'forbidden');
    assert.equal(res.body.rejected.filter((r) => r.reason === 'forbidden').length, 3);
    assert.equal(res.body.changes.projects.find((x) => x.id === p.id).title, 'DB coursework');
    assert.equal(res.body.changes.project_cards.find((x) => x.id === k.id).title, 'ER diagram');
    assert.equal((await db('project_cards').where({ project_id: p.id })).length, 1);
  });

  it('drops the edit of a member who was removed from the project', async () => {
    const { p, k } = await seedProject();
    await sync(a, { projects: [{ ...p, member_ids_json: JSON.stringify([a.user.id]), updated_at: p.updated_at + 10 }] });
    const res = await sync(b, { project_cards: [{ ...k, status: 'done', updated_at: k.updated_at + 50 }] });
    assert.equal(reasonFor(res, k.id), 'forbidden');
    assert.equal(res.body.changes.project_cards.find((x) => x.id === k.id).status, 'todo');
  });

  it('rejects invalid member lists', async () => {
    const withOutsider = project(groupId, [a.user.id, outsider.user.id]);
    const empty = project(groupId, []);
    const broken = project(groupId, [a.user.id], { member_ids_json: 'not json' });
    const foreignGroup = project(otherGroupId, [a.user.id]);
    const res = await sync(a, { projects: [withOutsider, empty, broken, foreignGroup] });
    assert.deepEqual(
      [withOutsider, empty, broken].map((x) => reasonFor(res, x.id)),
      ['invalid_members', 'invalid_members', 'invalid_members'],
    );
    assert.equal(reasonFor(res, foreignGroup.id), 'forbidden');
    assert.equal(await db('projects').whereIn('id', [withOutsider.id, empty.id, broken.id, foreignGroup.id]).first(), undefined);
  });

  it('lets a group member create a project without joining it', async () => {
    const p = project(groupId, [b.user.id, c.user.id]);
    const res = await sync(a, { projects: [p] });
    assert.deepEqual(res.body.applied.projects, [p.id]);
    const later = await sync(a, { projects: [{ ...p, title: 'Renamed', updated_at: p.updated_at + 10 }] });
    assert.equal(reasonFor(later, p.id), 'forbidden');
  });

  it('lets the creator outside the project delete it while it has no cards, and nothing else', async () => {
    const p = project(groupId, [b.user.id, c.user.id]);
    assert.deepEqual((await sync(a, { projects: [p] })).body.rejected, []);

    // The delete may not smuggle in other changes.
    const res = await sync(a, {
      projects: [{
        ...p, title: 'Hijacked', member_ids_json: JSON.stringify([a.user.id]), is_deleted: true, updated_at: p.updated_at + 10,
      }],
    });
    assert.deepEqual(res.body.applied.projects, [p.id]);
    const row = await db('projects').where({ id: p.id }).first();
    assert.ok(Boolean(row.is_deleted));
    assert.equal(row.title, 'DB coursework');
    assert.deepEqual(JSON.parse(row.member_ids_json), [b.user.id, c.user.id]);
    // Members learn about the deletion on their next pull.
    const pulled = (await sync(b, {}, p.updated_at - 1)).body.changes;
    assert.ok(pulled.projects.some((x) => x.id === p.id && x.is_deleted === true));
  });

  it('refuses the creator outside the project once the team has cards', async () => {
    const p = project(groupId, [b.user.id, c.user.id]);
    await sync(a, { projects: [p] });
    const k = card(p.id);
    assert.deepEqual((await sync(b, { project_cards: [k] })).body.rejected, []);

    const res = await sync(a, { projects: [{ ...p, is_deleted: true, updated_at: p.updated_at + 10 }] });
    assert.equal(reasonFor(res, p.id), 'forbidden');
    assert.ok(!(await db('projects').where({ id: p.id }).first()).is_deleted);
    assert.ok(res.body.changes.projects.some((x) => x.id === p.id && x.is_deleted === false));

    // Once the team removed its cards the project is empty again.
    await sync(b, { project_cards: [{ ...k, is_deleted: true, updated_at: k.updated_at + 10 }] });
    const again = await sync(a, { projects: [{ ...p, is_deleted: true, updated_at: p.updated_at + 20 }] });
    assert.deepEqual(again.body.applied.projects, [p.id]);
  });

  it('does not let a non-creator outside the project delete an empty project', async () => {
    const p = project(groupId, [b.user.id]);
    await sync(a, { projects: [p] });
    const res = await sync(c, { projects: [{ ...p, is_deleted: true, updated_at: p.updated_at + 10 }] });
    assert.equal(reasonFor(res, p.id), 'forbidden');
    assert.ok(!(await db('projects').where({ id: p.id }).first()).is_deleted);
  });

  it('returns the creator of a project to the group', async () => {
    const p = project(groupId, [b.user.id]);
    await sync(a, { projects: [p] });
    const pulled = (await sync(c)).body.changes.projects.find((x) => x.id === p.id);
    assert.equal(pulled.user_id, a.user.id);
  });

  it('accepts an assignee only from the project members', async () => {
    const { p } = await seedProject();
    const good = card(p.id, { assignee_id: b.user.id });
    const bad = card(p.id, { assignee_id: c.user.id });
    const res = await sync(a, { project_cards: [good, bad] });
    // An outsider is dropped, not refused, and the corrected card is sent back.
    assert.deepEqual(res.body.applied.project_cards, [good.id, bad.id]);
    assert.equal((await db('project_cards').where({ id: bad.id }).first()).assignee_id, null);
    assert.equal(res.body.changes.project_cards.find((x) => x.id === bad.id).assignee_id, null);
    assert.ok(!res.body.changes.project_cards.some((x) => x.id === good.id));
  });

  it('keeps a card movable after its assignee is removed from the project', async () => {
    const { p } = await seedProject();
    const k = card(p.id, { assignee_id: b.user.id });
    assert.deepEqual((await sync(a, { project_cards: [k] })).body.rejected, []);
    const before = Date.now();

    // a narrows the project to themself: b's card becomes unassigned for everybody.
    const narrowed = await sync(a, { projects: [{ ...p, member_ids_json: JSON.stringify([a.user.id]), updated_at: p.updated_at + 10 }] });
    assert.deepEqual(narrowed.body.rejected, []);
    const row = await db('project_cards').where({ id: k.id }).first();
    assert.equal(row.assignee_id, null);
    assert.ok(Number(row.server_updated_at) >= before);
    assert.ok((await sync(c, {}, before - 1)).body.changes.project_cards.some((x) => x.id === k.id && x.assignee_id === null));

    // A device that has not pulled yet still sends the old assignee with its move.
    const moved = await sync(a, { project_cards: [{ ...k, status: 'done', updated_at: Number(row.updated_at) + 10 }] });
    assert.deepEqual(moved.body.rejected, []);
    const after = await db('project_cards').where({ id: k.id }).first();
    assert.equal(after.status, 'done');
    assert.equal(after.assignee_id, null);
  });

  it('validates card fields', async () => {
    const { p } = await seedProject();
    const res = await sync(a, { project_cards: [card(p.id, { status: 'archived' }), card(p.id, { title: ' ' })] });
    assert.equal(res.body.applied.project_cards.length, 0);
    assert.equal(res.body.rejected.length, 2);
  });

  it('keeps old clients working when the new tables are absent from the payload', async () => {
    const res = await a.api.post('/api/sync').send({ last_synced_at: 0, changes: { subjects: [] } });
    assert.equal(res.status, 200);
    assert.ok(Array.isArray(res.body.changes.projects));
  });

  it('cleans up after a member leaves the group', async () => {
    const { members: [x, y] } = await makeGroup(['Xenia', 'Yerlan'], 'LEAVE');
    const gid = x.user.group_id ?? (await db('users').where({ id: x.user.id }).first()).group_id;
    const shared = project(gid, [x.user.id, y.user.id]);
    const solo = project(gid, [y.user.id]);
    const mine = card(shared.id, { assignee_id: y.user.id });
    assert.deepEqual((await sync(x, { projects: [shared], project_cards: [mine] })).body.rejected, []);
    assert.deepEqual((await sync(y, { projects: [solo] })).body.rejected, []);
    const before = Date.now();

    assert.equal((await y.api.post('/api/groups/leave')).status, 200);

    const sharedRow = await db('projects').where({ id: shared.id }).first();
    assert.deepEqual(JSON.parse(sharedRow.member_ids_json), [x.user.id]);
    assert.ok(Number(sharedRow.server_updated_at) >= before);
    assert.equal((await db('project_cards').where({ id: mine.id }).first()).assignee_id, null);
    assert.ok(Boolean((await db('projects').where({ id: solo.id }).first()).is_deleted));

    const pulled = (await sync(x, {}, before - 1)).body.changes;
    assert.ok(pulled.projects.some((r) => r.id === shared.id));
    assert.ok(pulled.project_cards.some((r) => r.id === mine.id && r.assignee_id === null));
    const gone = (await sync(y)).body.changes;
    assert.deepEqual(gone.projects, []);
    assert.deepEqual(gone.project_cards, []);
  });
});
