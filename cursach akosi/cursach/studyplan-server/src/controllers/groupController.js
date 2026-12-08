const fs = require('fs');
const path = require('path');
const { randomInt } = require('crypto');
const db = require('../config/db');
const HttpError = require('../utils/httpError');
const asyncHandler = require('../utils/asyncHandler');
const { isUuid, isValidDate } = require('../utils/validators');

// Без похожих символов (0/O, 1/I), чтобы код было легко диктовать.
const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const makeCode = () => Array.from({ length: 6 }, () => ALPHABET[randomInt(ALPHABET.length)]).join('');

const UPLOAD_DIR = path.resolve(process.env.UPLOAD_DIR || path.join(__dirname, '..', '..', 'uploads'));
exports.UPLOAD_DIR = UPLOAD_DIR;

/** Вставка группы с уникальным invite_code (повтор при коллизии). */
async function insertGroup(trx, data) {
  for (let i = 0; i < 5; i++) {
    try {
      const [group] = await trx('groups').insert({ ...data, invite_code: makeCode() }).returning('*');
      return group;
    } catch (e) {
      if (e.code !== '23505' || !String(e.constraint || e.detail).includes('invite_code')) throw e;
    }
  }
  throw new HttpError(500, 'Не удалось создать код приглашения');
}

/** Группа приложения для группы колледжа (ПО2406): находим или создаём. */
exports.findOrCreateCollegeGroup = async (trx, snGroup) => {
  const existing = await trx('groups').where({ sn_group_name: snGroup }).first();
  if (existing) return existing;
  return insertGroup(trx, { name: snGroup, sn_group_name: snGroup });
};

const requireGroup = (req) => {
  if (!req.user.group_id) throw new HttpError(404, 'Вы не состоите в группе');
  return req.user.group_id;
};

const authorName = (u) => u?.full_name || 'Участник';

/** POST /api/groups  body: { name } — создать группу вручную (все участники равны). */
exports.create = asyncHandler(async (req, res) => {
  const name = String(req.body?.name || '').trim();
  if (!name) throw new HttpError(400, 'Укажите название группы');
  if (req.user.group_id) throw new HttpError(409, 'Вы уже состоите в группе');

  const group = await db.transaction(async (trx) => {
    const g = await insertGroup(trx, { name: name.slice(0, 100) });
    await trx('users').where({ id: req.user.id }).update({ group_id: g.id, updated_at: trx.fn.now() });
    return g;
  });
  res.status(201).json({ group, reset_sync: true });
});

/** POST /api/groups/join  body: { invite_code } */
exports.join = asyncHandler(async (req, res) => {
  const code = String(req.body?.invite_code || '').trim().toUpperCase();
  if (!code) throw new HttpError(400, 'Введите код приглашения');
  if (req.user.group_id) throw new HttpError(409, 'Вы уже состоите в группе');

  const group = await db('groups').where({ invite_code: code }).first();
  if (!group) throw new HttpError(404, 'Группа с таким кодом не найдена');

  await db('users').where({ id: req.user.id }).update({ group_id: group.id, updated_at: db.fn.now() });
  res.json({ group, reset_sync: true });
});

/** GET /api/groups/me */
exports.mine = asyncHandler(async (req, res) => {
  if (!req.user.group_id) return res.json({ group: null });
  const group = await db('groups').where({ id: req.user.group_id }).first();
  const [{ count }] = await db('users').where({ group_id: group.id }).count({ count: '*' });
  res.json({ group, members_count: Number(count) });
});

/** GET /api/groups/me/members */
exports.members = asyncHandler(async (req, res) => {
  const groupId = requireGroup(req);
  const rows = await db('users').where({ group_id: groupId }).select('id', 'full_name').orderBy('full_name');
  res.json({
    members: rows.map((u) => ({ id: u.id, full_name: authorName(u), is_me: u.id === req.user.id })),
  });
});

/** POST /api/groups/leave */
exports.leave = asyncHandler(async (req, res) => {
  requireGroup(req);
  await db('users').where({ id: req.user.id }).update({ group_id: null, updated_at: db.fn.now() });
  res.json({ ok: true, reset_sync: true });
});

// ---------------------------------------------------------------- Домашние задания

const homeworkView = (hw, me) => ({
  id: hw.id,
  group_id: hw.group_id,
  author_id: hw.author_id,
  author_name: hw.author_name || 'Участник',
  subject_title: hw.subject_title,
  title: hw.title,
  description: hw.description,
  due_date: hw.due_date,
  is_deleted: hw.is_deleted,
  is_mine: hw.author_id === me.id,
  created_at: hw.created_at,
  updated_at: hw.updated_at,
});

const homeworkQuery = (groupId) =>
  db('group_homework as h')
    .leftJoin('users as u', 'u.id', 'h.author_id')
    .where('h.group_id', groupId)
    .select('h.*', 'u.full_name as author_name');

function validateHomework(body, partial = false) {
  const data = {};
  if (!partial || body.title !== undefined) {
    const title = String(body.title || '').trim();
    if (!title) throw new HttpError(400, 'Укажите название задания');
    data.title = title.slice(0, 200);
  }
  if (!partial || body.due_date !== undefined) {
    if (!isValidDate(body.due_date)) throw new HttpError(400, 'Укажите корректный срок сдачи');
    data.due_date = new Date(body.due_date);
  }
  if (body.description !== undefined) data.description = body.description ? String(body.description).slice(0, 5000) : null;
  if (body.subject_title !== undefined)
    data.subject_title = body.subject_title ? String(body.subject_title).trim().slice(0, 150) : null;
  return data;
}

/** GET /api/groups/me/homework?scope=upcoming|all */
exports.listHomework = asyncHandler(async (req, res) => {
  const groupId = requireGroup(req);
  const q = homeworkQuery(groupId).where('h.is_deleted', false).orderBy('h.due_date', 'asc');
  if (req.query.scope === 'upcoming') q.where('h.due_date', '>=', db.raw("now() - interval '1 day'"));
  const rows = await q;
  res.json({ homework: rows.map((h) => homeworkView(h, req.user)) });
});

/** POST /api/groups/me/homework — любой участник; в чат уходит уведомление. */
exports.createHomework = asyncHandler(async (req, res) => {
  const groupId = requireGroup(req);
  const data = validateHomework(req.body || {});

  const result = await db.transaction(async (trx) => {
    const [hw] = await trx('group_homework')
      .insert({ ...data, group_id: groupId, author_id: req.user.id })
      .returning('*');
    const [message] = await trx('group_messages')
      .insert({
        group_id: groupId,
        author_id: req.user.id,
        kind: 'homework',
        homework_id: hw.id,
        body: `${authorName(req.user)} добавил(а) домашнее задание «${hw.title}»`,
      })
      .returning('*');
    return { hw, message };
  });

  res.status(201).json({
    homework: homeworkView({ ...result.hw, author_name: req.user.full_name }, req.user),
    message: result.message,
  });
});

async function ownHomework(req) {
  const groupId = requireGroup(req);
  if (!isUuid(req.params.id)) throw new HttpError(400, 'Некорректный id');
  const hw = await db('group_homework').where({ id: req.params.id, group_id: groupId }).first();
  if (!hw || hw.is_deleted) throw new HttpError(404, 'Задание не найдено');
  if (hw.author_id !== req.user.id) throw new HttpError(403, 'Изменять задание может только его автор');
  return hw;
}

/** PATCH /api/groups/me/homework/:id — только автор */
exports.updateHomework = asyncHandler(async (req, res) => {
  const hw = await ownHomework(req);
  const data = validateHomework(req.body || {}, true);
  const [updated] = await db('group_homework')
    .where({ id: hw.id })
    .update({ ...data, updated_at: db.fn.now() })
    .returning('*');
  res.json({ homework: homeworkView({ ...updated, author_name: req.user.full_name }, req.user) });
});

/** DELETE /api/groups/me/homework/:id — только автор (мягкое удаление) */
exports.deleteHomework = asyncHandler(async (req, res) => {
  const hw = await ownHomework(req);
  await db('group_homework').where({ id: hw.id }).update({ is_deleted: true, updated_at: db.fn.now() });
  res.json({ ok: true });
});

// ---------------------------------------------------------------- Чат

/** GET /api/groups/me/messages?after=<id>&limit=100 — сообщения по возрастанию id */
exports.listMessages = asyncHandler(async (req, res) => {
  const groupId = requireGroup(req);
  const after = Number.parseInt(req.query.after, 10) || 0;
  const limit = Math.min(Number.parseInt(req.query.limit, 10) || 100, 200);

  const q = db('group_messages as m')
    .leftJoin('users as u', 'u.id', 'm.author_id')
    .leftJoin('group_homework as h', 'h.id', 'm.homework_id')
    .where('m.group_id', groupId)
    .select(
      'm.*',
      'u.full_name as author_name',
      'h.title as hw_title',
      'h.subject_title as hw_subject_title',
      'h.description as hw_description',
      'h.due_date as hw_due_date',
      'h.is_deleted as hw_is_deleted'
    );
  // Без after — последние limit сообщений; с after — новые после него.
  const rows = after
    ? await q.where('m.id', '>', after).orderBy('m.id', 'asc').limit(limit)
    : (await q.orderBy('m.id', 'desc').limit(limit)).reverse();

  res.json({
    messages: rows.map((m) => ({
      id: m.id,
      kind: m.kind,
      body: m.body,
      author_id: m.author_id,
      author_name: m.author_name || 'Участник',
      is_mine: m.author_id === req.user.id,
      created_at: m.created_at,
      homework: m.homework_id
        ? {
            id: m.homework_id,
            title: m.hw_title,
            subject_title: m.hw_subject_title,
            description: m.hw_description,
            due_date: m.hw_due_date,
            is_deleted: m.hw_is_deleted,
          }
        : null,
    })),
  });
});

/** POST /api/groups/me/messages  body: { body } */
exports.postMessage = asyncHandler(async (req, res) => {
  const groupId = requireGroup(req);
  const body = String(req.body?.body || '').trim();
  if (!body) throw new HttpError(400, 'Пустое сообщение');
  const [m] = await db('group_messages')
    .insert({ group_id: groupId, author_id: req.user.id, kind: 'text', body: body.slice(0, 2000) })
    .returning('*');
  res.status(201).json({
    message: { ...m, author_name: authorName(req.user), is_mine: true, homework: null },
  });
});

// ---------------------------------------------------------------- Материалы

const materialView = (m, me) => ({
  id: m.id,
  file_name: m.file_name,
  mime: m.mime,
  size: Number(m.size),
  author_id: m.author_id,
  author_name: m.author_name || 'Участник',
  is_mine: m.author_id === me.id,
  created_at: m.created_at,
});

/** GET /api/groups/me/materials */
exports.listMaterials = asyncHandler(async (req, res) => {
  const groupId = requireGroup(req);
  const rows = await db('group_materials as m')
    .leftJoin('users as u', 'u.id', 'm.author_id')
    .where('m.group_id', groupId)
    .select('m.*', 'u.full_name as author_name')
    .orderBy('m.created_at', 'desc');
  res.json({ materials: rows.map((m) => materialView(m, req.user)) });
});

/** POST /api/groups/me/materials (multipart, поле file) */
exports.uploadMaterial = asyncHandler(async (req, res) => {
  const groupId = requireGroup(req);
  if (!req.file) throw new HttpError(400, 'Файл не передан');
  // multer отдаёт имя в latin1 — возвращаем UTF-8 (кириллица в названиях).
  const fileName = Buffer.from(req.file.originalname, 'latin1').toString('utf8').slice(0, 255);

  const material = await db.transaction(async (trx) => {
    const [m] = await trx('group_materials')
      .insert({
        group_id: groupId,
        author_id: req.user.id,
        file_name: fileName,
        mime: req.file.mimetype,
        size: req.file.size,
        storage_path: path.relative(UPLOAD_DIR, req.file.path),
      })
      .returning('*');
    await trx('group_messages').insert({
      group_id: groupId,
      author_id: req.user.id,
      kind: 'material',
      body: `${authorName(req.user)} загрузил(а) материал «${fileName}»`,
    });
    return m;
  });
  res.status(201).json({ material: materialView({ ...material, author_name: req.user.full_name }, req.user) });
});

async function findMaterial(req) {
  const groupId = requireGroup(req);
  if (!isUuid(req.params.id)) throw new HttpError(400, 'Некорректный id');
  const m = await db('group_materials').where({ id: req.params.id, group_id: groupId }).first();
  if (!m) throw new HttpError(404, 'Материал не найден');
  return m;
}

/** GET /api/groups/me/materials/:id/download */
exports.downloadMaterial = asyncHandler(async (req, res) => {
  const m = await findMaterial(req);
  const full = path.join(UPLOAD_DIR, m.storage_path);
  if (!full.startsWith(UPLOAD_DIR) || !fs.existsSync(full)) throw new HttpError(404, 'Файл не найден');
  res.download(full, m.file_name);
});

/** DELETE /api/groups/me/materials/:id — только автор */
exports.deleteMaterial = asyncHandler(async (req, res) => {
  const m = await findMaterial(req);
  if (m.author_id !== req.user.id) throw new HttpError(403, 'Удалить материал может только автор');
  await db('group_materials').where({ id: m.id }).del();
  fs.promises.unlink(path.join(UPLOAD_DIR, m.storage_path)).catch(() => {});
  res.json({ ok: true });
});
