import './setup.js';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { after, before, beforeEach, describe, it } from 'node:test';
import { env } from '../src/config/env.js';
import { addMaterialVersion } from '../src/services/materials.service.js';
import { waitForTextQueue } from '../src/services/material-text.js';
import { makeDocx, makePdf, makePptx } from './fixtures/make-docs.js';
import { authed, db, makeGroup, registerUser, resetDb, uuid } from './helpers.js';

const exists = (name) => fs.existsSync(path.join(env.uploadDir, name));

function upload(api, fields, content, fileName) {
  const req = api.post('/api/materials/upload');
  for (const [k, v] of Object.entries(fields)) req.field(k, v);
  return req.attach('file', Buffer.isBuffer(content) ? content : Buffer.from(content, 'utf8'), fileName);
}

function newVersion(api, id, content, fileName, comment) {
  const req = api.post(`/api/materials/${id}/versions`);
  if (comment != null) req.field('comment', comment);
  return req.attach('file', Buffer.isBuffer(content) ? content : Buffer.from(content, 'utf8'), fileName);
}

const search = (api, q) => api.get(`/api/materials/search?q=${encodeURIComponent(q)}`);

describe('material versions and content search', () => {
  let a; let b; let outsider;

  before(async () => {
    await resetDb();
  });

  beforeEach(async () => {
    await waitForTextQueue();
    const g = await makeGroup(['Aigerim', 'Daniyar']);
    [a, b] = g.members;
    const other = await makeGroup(['Outsider'], 'OTHER');
    [outsider] = other.members;
  });

  after(async () => {
    await waitForTextQueue();
    await db.destroy();
  });

  it('upload creates version 1; list shows version fields', async () => {
    const up = await upload(a.api, { title: 'Конспект' }, 'Текст конспекта', 'notes.txt');
    assert.equal(up.status, 201);
    assert.equal(up.body.material.version_count, 1);
    assert.equal(up.body.material.current_version, 1);
    const versions = await db('material_versions').where({ material_id: up.body.material.id });
    assert.equal(versions.length, 1);
    assert.equal(versions[0].version_no, 1);
    assert.equal(versions[0].file_path, up.body.material.file_path);

    await waitForTextQueue();
    const list = await a.api.get('/api/materials');
    const m = list.body.materials.find((x) => x.id === up.body.material.id);
    assert.equal(m.version_count, 1);
    assert.equal(m.current_version, 1);
    assert.equal(m.text_status, 'ready');
  });

  it('any group member uploads a new version; the card follows the latest file', async () => {
    const up = await upload(a.api, { title: 'Лаба' }, 'v1 text', 'lab_v1.txt');
    const id = up.body.material.id;
    const v2 = await newVersion(b.api, id, 'v2 text', 'lab_v2.txt', '  исправлены формулы  ');
    assert.equal(v2.status, 201);
    assert.equal(v2.body.material.version_count, 2);
    assert.equal(v2.body.material.current_version, 2);
    assert.equal(v2.body.material.file_name, 'lab_v2.txt');
    assert.equal(v2.body.material.uploader_id, a.user.id, 'creator stays the owner');

    const list = await b.api.get(`/api/materials/${id}/versions`);
    assert.equal(list.status, 200);
    assert.deepEqual(list.body.versions.map((v) => v.version_no), [2, 1]);
    assert.equal(list.body.versions[0].is_current, true);
    assert.equal(list.body.versions[1].is_current, false);
    assert.equal(list.body.versions[0].comment, 'исправлены формулы');
    assert.equal(list.body.versions[0].uploader_name, 'Daniyar');
    assert.equal(list.body.versions[1].file_name, 'lab_v1.txt');

    // Old version is still downloadable with its own file name.
    const old = await a.api.get(`/api/files/${list.body.versions[1].file_path}`);
    assert.equal(old.status, 200);
    assert.match(old.headers['content-disposition'], /lab_v1\.txt/);
    // An old client downloading the card's file gets the latest one.
    const cur = await a.api.get(`/api/files/${up.body.material.file_path}`);
    assert.equal(cur.status, 200);
  });

  it('comment is limited to 300 chars', async () => {
    const up = await upload(a.api, { title: 'Комментарий' }, 'x', 'c.txt');
    const v2 = await newVersion(a.api, up.body.material.id, 'y', 'c.txt', 'к'.repeat(400));
    assert.equal(v2.status, 201);
    const row = await db('material_versions').where({ material_id: up.body.material.id, version_no: 2 }).first();
    assert.equal(row.comment.length, 300);
  });

  it('other group: 404 on versions list, new version, search and old-version download', async () => {
    const up = await upload(a.api, { title: 'Секрет' }, 'секретный текст alpha', 'secret_v1.txt');
    const id = up.body.material.id;
    await newVersion(a.api, id, 'секретный текст beta', 'secret_v2.txt');
    await waitForTextQueue();
    const oldFile = (await db('material_versions').where({ material_id: id, version_no: 1 }).first()).file_path;

    assert.equal((await outsider.api.get(`/api/materials/${id}/versions`)).status, 404);
    const before = new Set(fs.readdirSync(env.uploadDir));
    const foreign = await newVersion(outsider.api, id, 'hack', 'hack.txt');
    assert.equal(foreign.status, 404);
    assert.deepEqual(new Set(fs.readdirSync(env.uploadDir)), before, 'rejected upload removed from disk');
    assert.equal((await outsider.api.get(`/api/files/${oldFile}`)).status, 404);
    const s = await search(outsider.api, 'секретный');
    assert.equal(s.status, 200);
    assert.deepEqual(s.body.results, []);
    assert.equal((await outsider.api.get('/api/materials/not-a-uuid/versions')).status, 404);
  });

  it('a failed version upload removes the saved file and changes nothing', async () => {
    const up = await upload(a.api, { title: 'Откат' }, 'x', 'r.txt');
    const id = up.body.material.id;
    const tmpName = `${uuid()}.txt`;
    const tmpPath = path.join(env.uploadDir, tmpName);
    fs.writeFileSync(tmpPath, 'new');
    const file = { originalname: 'r2.txt', filename: tmpName, path: tmpPath, size: 3 };
    // Missing material -> 404, file removed.
    const { group_id: groupId } = await db('users').where({ id: a.user.id }).first();
    await assert.rejects(() => addMaterialVersion({ id: a.user.id, name: 'A', group_id: groupId }, uuid(), file, {}));
    assert.equal(fs.existsSync(tmpPath), false);
    // Without a file -> 400.
    const noFile = await a.api.post(`/api/materials/${id}/versions`).send({ comment: 'x' });
    assert.equal(noFile.status, 400);
    const card = await db('course_materials').where({ id }).first();
    assert.equal(card.version_count, 1);
  });

  it('only the creator deletes; deletion removes files of all versions', async () => {
    const up = await upload(a.api, { title: 'Удаляемый' }, 'one', 'd1.txt');
    const id = up.body.material.id;
    await newVersion(b.api, id, 'two', 'd2.txt');
    await waitForTextQueue();
    const files = (await db('material_versions').where({ material_id: id })).map((v) => v.file_path);
    assert.equal(files.length, 2);
    assert.ok(files.every(exists));

    assert.equal((await b.api.delete(`/api/materials/${id}`)).status, 403, 'version author is not the owner');
    assert.equal((await outsider.api.delete(`/api/materials/${id}`)).status, 404);
    const del = await a.api.delete(`/api/materials/${id}`);
    assert.equal(del.status, 200);
    assert.ok(files.every((f) => !exists(f)));
    assert.equal((await db('material_versions').where({ material_id: id })).length, 0);
    assert.equal((await db('material_chunks').where({ material_id: id })).length, 0);
  });

  it('search: page number of a PDF hit, snippet from original text', async () => {
    const pdf = makePdf(['Course overview and grading', 'Integral calculus: the Newton-Leibniz formula connects derivatives']);
    const up = await upload(a.api, { title: 'Calculus lectures' }, pdf, 'calc.pdf');
    await waitForTextQueue();
    const res = await search(b.api, 'newton leibniz');
    assert.equal(res.status, 200);
    const hit = res.body.results.find((r) => r.material.id === up.body.material.id);
    assert.ok(hit, 'found by content');
    assert.equal(hit.matched_in, 'content');
    assert.equal(hit.location_kind, 'page');
    assert.equal(hit.location, 2);
    assert.match(hit.snippet, /Newton-Leibniz formula/);
    assert.ok(hit.snippet.length <= 202);
    assert.equal(hit.material.text_status, 'ready');
  });

  it('search: slide number in PPTX, DOCX without location', async () => {
    const pptx = await makePptx([['Введение'], ['Индексы'], ['Третья нормальная форма']]);
    const p = await upload(a.api, { title: 'Слайды БД' }, pptx, 'db.pptx');
    const docx = await makeDocx(['Транзакции', 'Уровни изоляции: сериализуемость']);
    const d = await upload(a.api, { title: 'Документ' }, docx, 'tx.docx');
    await waitForTextQueue();

    const slide = (await search(a.api, 'нормальная форма')).body.results.find((r) => r.material.id === p.body.material.id);
    assert.equal(slide.location_kind, 'slide');
    assert.equal(slide.location, 3);
    const doc = (await search(a.api, 'сериализуемость')).body.results.find((r) => r.material.id === d.body.material.id);
    assert.equal(doc.location_kind, null);
    assert.equal(doc.location, null);
  });

  it('search normalizes case and ё, requires all query words', async () => {
    const up = await upload(a.api, { title: 'Физика' }, 'Ёмкость конденсатора и заряд пластин', 'phys.txt');
    await waitForTextQueue();
    const id = up.body.material.id;
    const ids = async (q) => (await search(a.api, q)).body.results.map((r) => r.material.id);
    assert.ok((await ids('ЕМКОСТЬ')).includes(id));
    assert.ok((await ids('ёмкость заряд')).includes(id));
    assert.ok((await ids('физика заряд')).includes(id), 'words may come from title and content');
    assert.ok(!(await ids('ёмкость индуктивность')).includes(id), 'all words required');
  });

  it('search ranks title matches first and limits to 20', async () => {
    const t = await upload(a.api, { title: 'Термодинамика: конспект' }, 'нет ключевого слова', 't.txt');
    const c = await upload(a.api, { title: 'Другое' }, 'тут есть термодинамика в тексте', 'c.txt');
    await waitForTextQueue();
    const res = (await search(a.api, 'термодинамика')).body.results;
    assert.equal(res[0].material.id, t.body.material.id);
    assert.equal(res[0].matched_in, 'title');
    assert.ok(res.some((r) => r.material.id === c.body.material.id && r.matched_in === 'content'));

    for (let i = 0; i < 22; i += 1) {
      // eslint-disable-next-line no-await-in-loop
      await upload(a.api, { title: `Квант ${i}` }, 'x', 'q.bin');
    }
    assert.equal((await search(a.api, 'квант')).body.results.length, 20);
  });

  it('search: q shorter than 2 or longer than 100 -> 400', async () => {
    assert.equal((await search(a.api, 'я')).status, 400);
    assert.equal((await search(a.api, '   ')).status, 400);
    assert.equal((await a.api.get('/api/materials/search')).status, 400);
    assert.equal((await search(a.api, 'я'.repeat(101))).status, 400);
    assert.equal((await search(a.api, ' Я ')).status, 400);
  });

  it('two parallel version uploads get numbers 2 and 3, no 500', async () => {
    const up = await upload(a.api, { title: 'Параллельно' }, 'v1', 'p1.txt');
    const id = up.body.material.id;
    const [r1, r2] = await Promise.all([
      newVersion(a.api, id, 'v2', 'p2.txt'),
      newVersion(b.api, id, 'v3', 'p3.txt'),
    ]);
    assert.deepEqual([r1.status, r2.status], [201, 201]);
    const nos = (await db('material_versions').where({ material_id: id })).map((v) => v.version_no).sort();
    assert.deepEqual(nos, [1, 2, 3]);
    assert.equal((await db('course_materials').where({ id }).first()).version_count, 3);
  });

  it('search: words shorter than 2 are dropped; none left or more than 8 words -> 400', async () => {
    const up = await upload(a.api, { title: 'Слова' }, 'ёмкость конденсатора', 'w.txt');
    await waitForTextQueue();
    assert.equal((await search(a.api, 'я б в')).status, 400);
    assert.equal((await search(a.api, 'aa bb cc dd ee ff gg hh ii')).status, 400);
    assert.equal((await search(a.api, 'aa bb cc dd ee ff gg hh')).status, 200);
    const res = await search(a.api, 'ёмкость я');
    assert.equal(res.status, 200);
    assert.ok(res.body.results.some((r) => r.material.id === up.body.material.id));
  });

  it('search is rate-limited per user', async () => {
    const solo = (await makeGroup(['Searcher'], 'RL')).members[0];
    for (let i = 0; i < 60; i += 1) {
      // eslint-disable-next-line no-await-in-loop
      assert.equal((await search(solo.api, 'тест')).status, 200);
    }
    assert.equal((await search(solo.api, 'тест')).status, 429);
    assert.equal((await search(a.api, 'тест')).status, 200, 'other users are not affected');
  });

  it('search returns the best chunk text only for the results', async () => {
    const long = Array.from({ length: 30 }, (_, i) => `Абзац номер ${i} про разное. ${'наполнитель '.repeat(100)}`).join('\n');
    const up = await upload(a.api, { title: 'Длинный' }, `${long}\nИтог: интеграл Римана и интеграл Лебега`, 'long.txt');
    await waitForTextQueue();
    const hit = (await search(a.api, 'интеграл лебега')).body.results.find((r) => r.material.id === up.body.material.id);
    assert.ok(hit);
    assert.match(hit.snippet, /интеграл Лебега/);
    assert.ok(!('norm' in hit.material));
  });

  it('search uses only the current version', async () => {
    const up = await upload(a.api, { title: 'Версии' }, 'старое слово ромашка', 'v1.txt');
    await waitForTextQueue();
    const id = up.body.material.id;
    const ids = async (q) => (await search(a.api, q)).body.results.map((r) => r.material.id);
    assert.ok((await ids('ромашка')).includes(id));
    await newVersion(a.api, id, 'новое слово василёк', 'v2.txt');
    await waitForTextQueue();
    assert.ok(!(await ids('ромашка')).includes(id));
    assert.ok((await ids('василек')).includes(id));
    const chunks = await db('material_chunks').where({ material_id: id });
    const current = await db('material_versions').where({ material_id: id, version_no: 2 }).first();
    assert.ok(chunks.every((ch) => ch.version_id === current.id), 'old text removed');
  });

  it('unsupported format: material works, text_status unsupported, found by title', async () => {
    const up = await upload(a.api, { title: 'Архив лабораторных' }, 'PK..', 'labs.zip');
    assert.equal(up.status, 201);
    await waitForTextQueue();
    const m = (await a.api.get('/api/materials')).body.materials.find((x) => x.id === up.body.material.id);
    assert.equal(m.text_status, 'unsupported');
    assert.equal((await a.api.get(`/api/files/${m.file_path}`)).status, 200);
    const hit = (await search(a.api, 'архив')).body.results.find((r) => r.material.id === m.id);
    assert.equal(hit.matched_in, 'title');
  });

  it('broken file: failed, material still works', async () => {
    const up = await upload(a.api, { title: 'Битый' }, '%PDF-1.4 demo', 'broken.pdf');
    await waitForTextQueue();
    const m = (await a.api.get('/api/materials')).body.materials.find((x) => x.id === up.body.material.id);
    assert.equal(m.text_status, 'failed');
    assert.equal((await a.api.get(`/api/files/${m.file_path}`)).status, 200);
  });

  it('old client: legacy upload/list/delete fields are unchanged', async () => {
    const lone = await registerUser('Solo');
    const api = authed(lone.token);
    await api.post('/api/groups').send({ title: 'SOLO' });
    const relogin = await db('users').where({ id: lone.user.id }).first();
    assert.ok(relogin.group_id);
    const up = await upload(api, { title: 'Старый клиент', subject_code: 'py', category: 'lab' }, 'x', 'old.txt');
    assert.equal(up.status, 201);
    for (const key of ['id', 'title', 'file_name', 'file_path', 'file_size', 'file_type', 'uploader_id', 'uploader_name', 'category', 'created_at']) {
      assert.ok(key in up.body.material, key);
    }
    assert.equal((await api.delete(`/api/materials/${up.body.material.id}`)).status, 200);
  });
});
