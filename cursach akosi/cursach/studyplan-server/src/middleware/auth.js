const jwt = require('jsonwebtoken');
const db = require('../config/db');
const HttpError = require('../utils/httpError');
const asyncHandler = require('../utils/asyncHandler');

/**
 * Проверяет заголовок Authorization: Bearer <JWT>.
 * Актуального пользователя (роль, группа) берём из БД, а не из токена,
 * чтобы смена группы/роли действовала сразу.
 */
module.exports = asyncHandler(async (req, _res, next) => {
  const header = req.headers.authorization || '';
  const [scheme, token] = header.split(' ');
  if (scheme !== 'Bearer' || !token) throw new HttpError(401, 'Требуется авторизация');

  let payload;
  try {
    payload = jwt.verify(token, process.env.JWT_SECRET);
  } catch {
    throw new HttpError(401, 'Недействительный или просроченный токен');
  }

  const user = await db('users').where({ id: payload.sub }).first();
  if (!user) throw new HttpError(401, 'Пользователь не найден');

  req.user = user;
  next();
});
