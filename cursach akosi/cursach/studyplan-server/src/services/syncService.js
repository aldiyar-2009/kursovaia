/**
 * Сервис двусторонней синхронизации (offline-first).
 *
 * PUSH: клиент присылает created / updated / deleted по каждой сущности.
 * PULL: сервер возвращает всё, что изменилось на сервере после last_sync_at.
 *
 * Разрешение конфликтов — Last-Write-Wins по updated_at (время правки на клиенте):
 *   • если серверная запись новее входящей — входящая отклоняется, а клиент получает серверную версию;
 *   • иначе запись принимается.
 * Безопасность: user_id ВСЕГДА берётся из JWT, а не из тела запроса.
 */
const db = require('../config/db');
const HttpError = require('../utils/httpError');
const { isUuid, isValidDate } = require('../utils/validators');

// Белые списки полей (user_id и server_updated_at выставляет сервер).
const ENTITIES = {
  subjects: {
    table: 'subjects',
    fields: ['id', 'title', 'teacher_name', 'color_hex', 'is_deleted', 'updated_at'],
    required: ['title'],
  },
  lessons: {
    table: 'lessons',
    fields: [
      'id', 'subject_id', 'day_of_week', 'start_time', 'end_time', 'classroom', 'lesson_type',
      'is_cancelled', 'specific_date', 'valid_from', 'valid_to', 'is_deleted', 'updated_at',
    ],
    required: ['subject_id', 'day_of_week', 'start_time', 'end_time', 'valid_from'],
  },
  deadlines: {
    table: 'deadlines',
    fields: [
      'id', 'subject_id', 'title', 'description', 'due_date', 'status', 'priority', 'category',
      'source_event_id', 'source_homework_id', 'is_deleted', 'updated_at',
    ],
    required: ['title', 'due_date'],
  },
};
const CATEGORIES = ['study', 'course', 'personal', 'project', 'event', 'homework'];

// Порядок важен из-за внешних ключей: сначала subjects, потом lessons/deadlines.
const ORDER = ['subjects', 'lessons', 'deadlines'];

const pick = (obj, keys) =>
  keys.reduce((acc, k) => (obj[k] !== undefined ? { ...acc, [k]: obj[k] } : acc), {});

/** Принять одну запись от клиента. Возвращает 'accepted' | 'conflict' | 'skipped'. */
async function applyRecord(trx, name, user, raw, isDelete, serverTime) {
  const cfg = ENTITIES[name];
  if (!raw || !isUuid(raw.id)) throw new HttpError(400, `${name}: некорректный id`);
  if (!isValidDate(raw.updated_at)) throw new HttpError(400, `${name}: некорректный updated_at (${raw.id})`);

  const incomingTs = new Date(raw.updated_at);
  const existing = await trx(cfg.table).where({ id: raw.id }).first();

  // Чужую запись менять нельзя.
  if (existing && existing.user_id !== user.id) return { result: 'conflict', id: raw.id };

  // LWW: серверная версия новее — клиент проиграл.
  if (existing && new Date(existing.updated_at) > incomingTs) return { result: 'conflict', id: raw.id };

  // ---- Удаление (soft delete) ----
  if (isDelete) {
    if (!existing) return { result: 'skipped', id: raw.id }; // удалять нечего
    await trx(cfg.table)
      .where({ id: raw.id })
      .update({ is_deleted: true, updated_at: incomingTs, server_updated_at: serverTime });
    return { result: 'accepted', id: raw.id };
  }

  // ---- Создание / обновление ----
  const data = pick(raw, cfg.fields);
  for (const f of cfg.required) {
    if (!existing && (data[f] === undefined || data[f] === null || data[f] === ''))
      throw new HttpError(400, `${name}: поле ${f} обязательно (${raw.id})`);
  }
  data.updated_at = incomingTs;
  data.server_updated_at = serverTime;

  // Проверяем, что связанный предмет принадлежит пользователю.
  if (data.subject_id) {
    if (!isUuid(data.subject_id)) throw new HttpError(400, `${name}: некорректный subject_id`);
    const subj = await trx('subjects').where({ id: data.subject_id, user_id: user.id }).first();
    if (!subj) throw new HttpError(400, `${name}: предмет ${data.subject_id} не найден`);
  }

  if (name === 'deadlines') {
    // Дедлайны всегда личные. Общие ДЗ группы живут в group_homework,
    // а у личной копии есть ссылка source_homework_id.
    if (data.category !== undefined && !CATEGORIES.includes(data.category))
      throw new HttpError(400, `deadlines: неизвестная категория ${data.category}`);
    if (data.source_homework_id != null && !isUuid(data.source_homework_id))
      throw new HttpError(400, 'deadlines: некорректный source_homework_id');
    data.is_group = false;
    data.group_id = null;
  }

  if (existing) {
    await trx(cfg.table).where({ id: raw.id }).update(data);
  } else {
    await trx(cfg.table).insert({ ...data, user_id: user.id });
  }
  return { result: 'accepted', id: raw.id };
}

/** Забрать с сервера изменения для пользователя. */
async function pullChanges(user, since, acceptedIds, conflictIds) {
  const pulled = {};

  for (const name of ORDER) {
    const { table } = ENTITIES[name];
    const q = db(table).select('*');

    // Область видимости: только свои записи.
    q.where('user_id', user.id);

    // Дельта: новое после since ИЛИ запись, в которой клиент проиграл конфликт.
    q.where((d) => {
      d.where('server_updated_at', '>', since);
      if (conflictIds[name].length) d.orWhereIn('id', conflictIds[name]);
    });

    // То, что клиент сам только что прислал и сервер принял, обратно не отдаём.
    if (acceptedIds[name].length) q.whereNotIn('id', acceptedIds[name]);

    pulled[name] = await q;
  }

  // Служебные поля клиенту не нужны.
  for (const name of ORDER)
    pulled[name] = pulled[name].map(({ server_updated_at, is_group, group_id, ...rest }) => rest);

  return pulled;
}

/**
 * Главная функция: push + pull.
 * @param {object} user  — текущий пользователь (из JWT)
 * @param {object} body  — { last_sync_at, changes: { subjects: {created,updated,deleted}, ... } }
 */
async function sync(user, body) {
  const serverTime = new Date(); // фиксируем ДО обработки: клиент сохранит это как last_sync_at
  const changes = body?.changes || {};
  const since = body?.last_sync_at && isValidDate(body.last_sync_at) ? new Date(body.last_sync_at) : new Date(0);

  const acceptedIds = { subjects: [], lessons: [], deadlines: [] };
  const conflictIds = { subjects: [], lessons: [], deadlines: [] };
  const stats = { accepted: 0, conflicts: 0 };

  await db.transaction(async (trx) => {
    for (const name of ORDER) {
      const set = changes[name] || {};
      const batches = [
        [set.created, false],
        [set.updated, false],
        [set.deleted, true],
      ];
      for (const [list, isDelete] of batches) {
        if (!Array.isArray(list)) continue;
        for (const rec of list) {
          const { result, id } = await applyRecord(trx, name, user, rec, isDelete, serverTime);
          if (result === 'accepted') { acceptedIds[name].push(id); stats.accepted++; }
          if (result === 'conflict') { conflictIds[name].push(id); stats.conflicts++; }
        }
      }
    }
  });

  const pulled = await pullChanges(user, since, acceptedIds, conflictIds);

  return {
    server_time: serverTime.toISOString(),
    accepted: acceptedIds, // клиент помечает эти id как sync_status = synced
    conflicts: conflictIds, // у этих записей клиент проиграл — серверная версия лежит в changes
    changes: pulled,
    stats,
  };
}

module.exports = { sync };
