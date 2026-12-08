const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

exports.isUuid = (v) => typeof v === 'string' && UUID_RE.test(v);
exports.isEmail = (v) => typeof v === 'string' && EMAIL_RE.test(v) && v.length <= 255;
exports.isValidDate = (v) => !Number.isNaN(new Date(v).getTime());
