import { after, before, describe, test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { env } from '../src/config/env.js';
import { waitForTextQueue } from '../src/services/material-text.js';
import { app, authed, db, registerUser, request, resetDb } from './helpers.js';

describe('demo accounts', () => {
  before(resetDb);
  after(async () => {
    await waitForTextQueue();
    await db.destroy();
  });

  test('POST /auth/demo creates a filled demo account with a group', async () => {
    const res = await request(app).post('/api/auth/demo');
    assert.equal(res.status, 201);
    assert.ok(res.body.token);
    assert.equal(res.body.user.is_demo, true);
    assert.equal(res.body.user.email, null);
    assert.ok(res.body.group?.invite_code);

    const pulled = await authed(res.body.token).post('/api/sync').send({ last_synced_at: 0, changes: {} });
    assert.equal(pulled.status, 200);
    const { changes } = pulled.body;
    assert.ok(changes.subjects.length >= 5);
    assert.ok(changes.lessons.length >= 10);
    assert.ok(changes.tasks.some((t) => t.is_group));
    assert.ok(changes.subtasks.length >= 1);
    assert.ok(changes.lms_courses.every((c) => c.register_midterm != null));
    assert.ok(changes.lms_events.length >= 1);

    const materials = await authed(res.body.token).get('/api/materials');
    assert.ok(materials.body.materials.length >= 1);
    const file = await authed(res.body.token).get(`/api/files/${materials.body.materials[0].file_path}`);
    assert.equal(file.status, 200);
  });

  test('demo data is a normal account: pushed rows are stored', async () => {
    const { body } = await request(app).post('/api/auth/demo');
    const id = crypto.randomUUID();
    const push = await authed(body.token).post('/api/sync').send({
      last_synced_at: 0,
      changes: { tasks: [{ id, title: 'My own task', priority: 2, status: 'inbox', updated_at: Date.now() }] },
    });
    assert.equal(push.status, 200);
    assert.ok(await db('tasks').where({ id, user_id: body.user.id }).first());
  });

  test('reset tombstones all demo rows and removes materials', async () => {
    const { body } = await request(app).post('/api/auth/demo');
    const reset = await authed(body.token).post('/api/auth/demo/reset');
    assert.equal(reset.status, 200);

    const pulled = await authed(body.token).post('/api/sync').send({ last_synced_at: 0, changes: {} });
    for (const table of ['subjects', 'lessons', 'tasks', 'lms_courses', 'lms_events']) {
      assert.ok(pulled.body.changes[table].every((r) => r.is_deleted), `${table} tombstoned`);
    }
    assert.deepEqual((await authed(body.token).get('/api/materials')).body.materials, []);
  });

  for (const edition of ['university', 'college']) {
    test(`${edition} demo has classmates, a poll and a project to try group features`, async () => {
      const { body } = await request(app).post('/api/auth/demo').send({ edition });
      const api = authed(body.token);

      const { members } = (await api.get('/api/groups/me')).body;
      assert.equal(members.length, 4);
      assert.ok(members.every((m) => m.skills.length > 0));
      const classmates = await db('users').where({ group_id: body.group.id }).whereNot({ id: body.user.id });
      assert.equal(classmates.length, 3);
      for (const mate of classmates) {
        assert.ok(mate.is_demo);
        assert.equal(mate.password_hash, null);
        assert.equal(mate.email, null);
        assert.equal(mate.edition, edition);
        // eslint-disable-next-line no-await-in-loop
        assert.ok((await db('lessons').where({ user_id: mate.id })).length > 0);
      }

      const { polls } = (await api.get('/api/polls')).body;
      assert.equal(polls.length, 1);
      assert.ok(polls[0].voters_count >= 2);
      assert.equal(polls[0].results_visible, false); // the visitor has not voted yet

      const { changes } = (await api.post('/api/sync').send({ last_synced_at: 0, changes: {} })).body;
      assert.equal(changes.projects.length, 1);
      assert.ok(JSON.parse(changes.projects[0].member_ids_json).includes(body.user.id));
      assert.ok(changes.project_cards.length >= 4);
      assert.ok(changes.project_cards.some((c) => c.status === 'done' && c.completed_at != null));

      const free = await api.post('/api/groups/free-time').send({ from: '2026-11-30', to: '2026-12-06' });
      assert.equal(free.status, 200);
      assert.ok(free.body.slots.length > 0);
      // The college visitor gets the timetable on the device (Excel import) and syncs it later.
      assert.ok(free.body.without_schedule.every((m) => m.id === body.user.id));
      assert.equal((await api.post('/api/groups/teams/suggest').send({ team_size: 2 })).status, 200);
    });
  }

  test('reset also removes the demo poll and project', async () => {
    const { body } = await request(app).post('/api/auth/demo');
    const api = authed(body.token);
    await api.post('/api/auth/demo/reset');
    assert.deepEqual((await api.get('/api/polls')).body.polls, []);
    const { changes } = (await api.post('/api/sync').send({ last_synced_at: 0, changes: {} })).body;
    assert.deepEqual(changes.projects, []);
    assert.deepEqual(changes.project_cards, []);
  });

  test('demo material has two versions and its text is searchable', async () => {
    const { body } = await request(app).post('/api/auth/demo');
    const api = authed(body.token);
    const { materials } = (await api.get('/api/materials')).body;
    const twice = materials.find((m) => m.version_count === 2);
    assert.ok(twice, 'one demo material has two versions');
    assert.equal(twice.current_version, 2);
    const { versions } = (await api.get(`/api/materials/${twice.id}/versions`)).body;
    assert.equal(versions.length, 2);
    assert.ok(versions[0].comment, 'the second version has a comment');
    for (const v of versions) assert.equal((await api.get(`/api/files/${v.file_path}`)).status, 200);

    await waitForTextQueue();
    const listed = (await api.get('/api/materials')).body.materials;
    assert.ok(listed.every((m) => m.text_status === 'ready'));
    const res = await api.get('/api/materials/search?q=left join');
    assert.equal(res.status, 200);
    assert.ok(res.body.results.some((r) => r.matched_in === 'content' && r.snippet));

    // Reset removes the files of every version.
    const files = versions.map((v) => v.file_path);
    await api.post('/api/auth/demo/reset');
    assert.ok(files.every((f) => !fs.existsSync(path.join(env.uploadDir, f))));
  });

  test('regular accounts cannot be reset', async () => {
    const user = await registerUser('Real');
    const res = await authed(user.token).post('/api/auth/demo/reset');
    assert.equal(res.status, 403);
  });
});
