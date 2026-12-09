import './setup.js';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { after, afterEach, before, beforeEach, describe, it } from 'node:test';
import { env } from '../src/config/env.js';
import {
  configureTextQueue,
  kickTextQueue,
  recoverTextQueue,
  waitForTextQueue,
} from '../src/services/material-text.js';
import { db, makeGroup, resetDb, uuid } from './helpers.js';

const BAD_WORKER = new URL('./fixtures/bad-workers.js', import.meta.url);

function upload(api, title, content, fileName) {
  return api.post('/api/materials/upload').field('title', title)
    .attach('file', Buffer.from(content, 'utf8'), fileName);
}

const versionOf = (materialId, no = 1) => db('material_versions').where({ material_id: materialId, version_no: no }).first();

describe('text extraction queue: isolation and recovery', () => {
  let member;

  before(resetDb);
  beforeEach(async () => {
    await waitForTextQueue();
    [member] = (await makeGroup(['Queue'])).members;
  });
  afterEach(async () => {
    await waitForTextQueue();
    configureTextQueue();
  });
  after(async () => {
    await waitForTextQueue();
    await db.destroy();
  });

  for (const [mode, extra] of [['hang', { timeoutMs: 300 }], ['crash', {}], ['oom', { maxMemoryMb: 16 }]]) {
    it(`a ${mode}ing parser -> failed, the queue goes on`, async () => {
      configureTextQueue({ workerUrl: BAD_WORKER, workerArgv: [mode], ...extra });
      const bad = await upload(member.api, `Плохой ${mode}`, 'текст', 'bad.txt');
      assert.equal(bad.status, 201, 'upload is not delayed by extraction');
      await waitForTextQueue();
      const row = await versionOf(bad.body.material.id);
      assert.equal(row.text_status, 'failed');
      assert.equal(row.text_attempts, 1);

      configureTextQueue();
      const good = await upload(member.api, 'Хороший', 'нормальный текст', 'good.txt');
      await waitForTextQueue();
      assert.equal((await versionOf(good.body.material.id)).text_status, 'ready');
    });
  }

  it('versions left processing are retried once on start, then failed', async () => {
    const a = await upload(member.api, 'Прерванный 1', 'первый текст', 'a.txt');
    const b = await upload(member.api, 'Прерванный 2', 'второй текст', 'b.txt');
    await waitForTextQueue();
    await db('material_versions').where({ material_id: a.body.material.id }).update({ text_status: 'processing', text_attempts: 1 });
    await db('material_versions').where({ material_id: b.body.material.id }).update({ text_status: 'processing', text_attempts: 2 });

    await recoverTextQueue();
    assert.equal((await versionOf(a.body.material.id)).text_status, 'pending');
    assert.equal((await versionOf(b.body.material.id)).text_status, 'failed');
    kickTextQueue();
    await waitForTextQueue();
    const retried = await versionOf(a.body.material.id);
    assert.equal(retried.text_status, 'ready');
    assert.equal(retried.text_attempts, 2);

    // A second interruption gives up: no endless loop.
    await db('material_versions').where({ id: retried.id }).update({ text_status: 'processing' });
    await recoverTextQueue();
    assert.equal((await versionOf(a.body.material.id)).text_status, 'failed');
  });

  it('pending versions that are no longer current are not parsed (superseded)', async () => {
    const up = await upload(member.api, 'Две версии', 'текст один', 'one.txt');
    await waitForTextQueue();
    const id = up.body.material.id;
    const name = `${uuid()}.txt`;
    fs.writeFileSync(path.join(env.uploadDir, name), 'текст два', 'utf8');
    // Simulate a backlog: version 1 back to pending, version 2 added after it.
    await db('material_versions').where({ material_id: id }).update({ text_status: 'pending', text_attempts: 0 });
    await db('material_versions').insert({
      id: uuid(), material_id: id, version_no: 2, file_name: 'two.txt', file_path: name,
      file_size: 9, file_type: 'txt', uploader_id: member.user.id, uploader_name: 'Queue',
      comment: null, text_status: 'pending', created_at: Date.now() + 1000,
    });
    await db('course_materials').where({ id }).update({ version_count: 2, file_path: name });
    kickTextQueue();
    await waitForTextQueue();
    const v1 = await versionOf(id, 1);
    const v2 = await versionOf(id, 2);
    assert.equal(v1.text_status, 'superseded');
    assert.equal(v1.text_attempts, 0, 'never parsed');
    assert.equal(v2.text_status, 'ready');
  });

  it('text of a version that stopped being current while parsing is not stored', async () => {
    configureTextQueue({ workerUrl: BAD_WORKER, workerArgv: ['slow'] });
    const up = await upload(member.api, 'Гонка', 'старый', 'v1.txt');
    const id = up.body.material.id;
    // Version 2 arrives while version 1 is still being parsed (the slow worker takes 400 ms).
    const v2 = await member.api.post(`/api/materials/${id}/versions`).attach('file', Buffer.from('новый'), 'v2.txt');
    assert.equal(v2.status, 201);
    await waitForTextQueue();
    assert.equal((await versionOf(id, 1)).text_status, 'superseded');
    assert.equal((await versionOf(id, 2)).text_status, 'ready');
    const current = await versionOf(id, 2);
    const chunks = await db('material_chunks').where({ material_id: id });
    assert.ok(chunks.length > 0);
    assert.ok(chunks.every((c) => c.version_id === current.id));
  });
});
