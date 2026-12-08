const jwt = require('jsonwebtoken');
const { randomUUID } = require('crypto');
const db = require('../config/db');
const HttpError = require('../utils/httpError');
const asyncHandler = require('../utils/asyncHandler');
const { isUuid } = require('../utils/validators');
const { encrypt } = require('../utils/secretBox');
const sessions = require('../services/smartnationSessions');
const { fetchIdentity } = require('../services/smartnationSync');
const { DEFAULT_REGION } = require('../services/smartnationClient');
const { findOrCreateCollegeGroup } = require('./groupController');

const signToken = (user) =>
  jwt.sign({ sub: user.id }, process.env.JWT_SECRET, {
    expiresIn: process.env.JWT_EXPIRES_IN || '30d',
  });

// Что отдаём клиенту (без данных входа).
const publicUser = (u) => ({
  id: u.id,
  full_name: u.full_name,
  login: u.sn_iin,
  sn_group: u.sn_group,
  group_id: u.group_id,
  created_at: u.created_at,
});
exports.publicUser = publicUser;

/**
 * POST /api/auth/smartnation
 * body: { login, password, guest_id? }
 * Проверяет логин/пароль в SmartNation, находит или создаёт пользователя по ИИН/логину
 * и автоматически добавляет его в группу приложения с названием группы колледжа (ПО2406).
 * guest_id — локальный UUID клиента: если он свободен, он становится id аккаунта.
 */
exports.loginSmartNation = asyncHandler(async (req, res) => {
  const { login, password, guest_id } = req.body || {};
  const id = String(login || '').trim();
  if (!id || typeof password !== 'string' || !password)
    throw new HttpError(400, 'Введите логин (ИИН) и пароль SmartNation');

  const client = sessions.createClient({ region: DEFAULT_REGION });
  await client.login(id, password); // 401 при неверных данных
  const identity = await fetchIdentity(client);

  const { user, group } = await db.transaction(async (trx) => {
    let user = await trx('users').where({ sn_iin: id }).first();
    const fields = {
      sn_credentials_enc: encrypt({ login: id, password }),
      sn_region: DEFAULT_REGION,
      sn_group: identity.group,
      updated_at: trx.fn.now(),
    };

    if (user) {
      [user] = await trx('users')
        .where({ id: user.id })
        .update({ ...fields, full_name: user.full_name || identity.fullName })
        .returning('*');
    } else {
      let newId = isUuid(guest_id) ? guest_id : randomUUID();
      if (await trx('users').where({ id: newId }).first()) newId = randomUUID();
      [user] = await trx('users')
        .insert({ id: newId, sn_iin: id, full_name: identity.fullName, ...fields })
        .returning('*');
    }

    // Автоматически в группу колледжа (если студент ещё ни в какой не состоит).
    let group = user.group_id ? await trx('groups').where({ id: user.group_id }).first() : null;
    if (!group && identity.group) {
      group = await findOrCreateCollegeGroup(trx, identity.group);
      [user] = await trx('users').where({ id: user.id }).update({ group_id: group.id }).returning('*');
    }
    return { user, group };
  });

  sessions.remember(user.id, client);
  // Оценки и задания собираем в фоне — клиент заберёт их через /smartnation/snapshot.
  sessions.refreshSnapshot(user).catch((e) => console.error('[smartnation] snapshot:', e.message));

  res.json({ token: signToken(user), user: publicUser(user), group: group || null, reset_sync: true });
});

/** GET /api/auth/me */
exports.me = asyncHandler(async (req, res) => {
  res.json({ user: publicUser(req.user) });
});

/** PATCH /api/auth/me  body: { full_name } — редактирование профиля */
exports.updateMe = asyncHandler(async (req, res) => {
  const { full_name } = req.body || {};
  if (typeof full_name !== 'string' || !full_name.trim())
    throw new HttpError(400, 'Имя не может быть пустым');

  const [user] = await db('users')
    .where({ id: req.user.id })
    .update({ full_name: full_name.trim().slice(0, 120), updated_at: db.fn.now() })
    .returning('*');
  res.json({ user: publicUser(user) });
});
