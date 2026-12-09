import './setup.js';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { after, before, describe, it } from 'node:test';
import { env } from '../src/config/env.js';
import { waitForTextQueue, kickTextQueue } from '../src/services/material-text.js';
import { authed, db, makeGroup, resetDb, uuid } from './helpers.js';

const MIGRATION = '20261208000001_material_versions.js';

describe('migration: existing materials get version 1', () => {
  let group;
  const stored = `${uuid()}.txt`;
  const ids = { real: uuid(), virtual: uuid() };

  before(async () => {
    await resetDb();
    group = await makeGroup(['Asel', 'Bauyrzhan']);
    const names = await db.migrate.list().then(([done]) => done.slice(-2).map((m) => m.name ?? m.file ?? m));
    assert.deepEqual(names, [MIGRATION, '20261208000002_material_text_attempts.js'], 'stage B migrations are the latest');
    await db.migrate.down();
    await db.migrate.down();

    fs.writeFileSync(path.join(env.uploadDir, stored), 'Старый конспект про интегралы', 'utf8');
    const now = Date.now();
    const base = {
      group_id: group.groupId,
      uploader_id: group.members[0].user.id,
      uploader_name: 'Asel',
      subject_code: null,
      subject_title: null,
      description: null,
      file_size: 10,
      category: 'lecture',
      created_at: now,
      updated_at: now,
    };
    await db('course_materials').insert([
      { ...base, id: ids.real, title: 'Есть файл', file_name: 'old.txt', file_path: stored, file_type: 'txt' },
      { ...base, id: ids.virtual, title: 'Нет файла', file_name: 'ghost.pdf', file_path: 'ghost_seed.pdf', file_type: 'pdf' },
    ]);
    await db.migrate.latest();
  });

  after(async () => {
    await waitForTextQueue();
    fs.rmSync(path.join(env.uploadDir, stored), { force: true });
    await db.destroy();
  });

  it('creates version 1 with pending / unsupported status', async () => {
    const real = await db('material_versions').where({ material_id: ids.real });
    assert.equal(real.length, 1);
    assert.equal(real[0].version_no, 1);
    assert.equal(real[0].file_path, stored);
    assert.equal(real[0].file_name, 'old.txt');
    assert.equal(real[0].text_status, 'pending');
    const virtual = await db('material_versions').where({ material_id: ids.virtual }).first();
    assert.equal(virtual.text_status, 'unsupported');
    const card = await db('course_materials').where({ id: ids.real }).first();
    assert.equal(card.version_count, 1);
  });

  it('pending versions are processed on start and become searchable', async () => {
    kickTextQueue();
    await waitForTextQueue();
    const api = authed(group.members[1].token);
    const res = await api.get('/api/materials/search?q=интегралы');
    assert.equal(res.status, 200);
    assert.deepEqual(res.body.results.map((r) => r.material.id), [ids.real]);
    const versions = await api.get(`/api/materials/${ids.virtual}/versions`);
    assert.equal(versions.status, 200);
    assert.equal(versions.body.versions.length, 1);
  });
});
