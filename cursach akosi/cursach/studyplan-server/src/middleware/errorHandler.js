const HttpError = require('../utils/httpError');

exports.notFound = (_req, _res, next) => next(new HttpError(404, 'Маршрут не найден'));

// eslint-disable-next-line no-unused-vars
exports.errorHandler = (err, _req, res, _next) => {
  // Ошибки загрузки файлов (multer)
  if (err.code === 'LIMIT_FILE_SIZE') err = new HttpError(413, 'Файл больше 25 МБ');
  else if (err.name === 'MulterError') err = new HttpError(400, err.message);
  const status = err.status || 500;
  if (status === 500) console.error(err);
  res.status(status).json({
    error: status === 500 ? 'Внутренняя ошибка сервера' : err.message,
    ...(err.details ? { details: err.details } : {}),
  });
};
