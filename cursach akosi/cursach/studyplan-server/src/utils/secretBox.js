// Шифрование данных входа SmartNation (AES-256-GCM). Ключ — из SN_ENC_KEY (или JWT_SECRET).
const crypto = require('crypto');

const key = () =>
  crypto.createHash('sha256').update(process.env.SN_ENC_KEY || process.env.JWT_SECRET || '').digest();

exports.encrypt = (obj) => {
  const iv = crypto.randomBytes(12);
  const cipher = crypto.createCipheriv('aes-256-gcm', key(), iv);
  const data = Buffer.concat([cipher.update(JSON.stringify(obj), 'utf8'), cipher.final()]);
  return [iv, cipher.getAuthTag(), data].map((b) => b.toString('base64')).join('.');
};

exports.decrypt = (str) => {
  const [iv, tag, data] = String(str).split('.').map((s) => Buffer.from(s, 'base64'));
  const decipher = crypto.createDecipheriv('aes-256-gcm', key(), iv);
  decipher.setAuthTag(tag);
  return JSON.parse(Buffer.concat([decipher.update(data), decipher.final()]).toString('utf8'));
};
