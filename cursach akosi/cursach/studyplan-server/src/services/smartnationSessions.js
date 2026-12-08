/**
 * Залогиненные клиенты SmartNation в памяти (чтобы не входить заново на каждый запрос)
 * и кэш снимков в таблице sn_snapshots.
 */
const db = require('../config/db');
const HttpError = require('../utils/httpError');
const { decrypt } = require('../utils/secretBox');
const { SmartNationClient, DEFAULT_REGION } = require('./smartnationClient');
const { buildSnapshot } = require('./smartnationSync');

const TTL_MS = 20 * 60 * 1000;
const sessions = new Map(); // userId → { client, expires }
const inFlight = new Map(); // userId → Promise<snapshot> (не строим два снимка одновременно)

// Подмена фабрики клиента в тестах.
let createClient = (opts) => new SmartNationClient(opts);
exports.setClientFactory = (fn) => {
  createClient = fn;
  sessions.clear();
};
exports.createClient = (opts) => createClient(opts);

exports.remember = (userId, client) => sessions.set(userId, { client, expires: Date.now() + TTL_MS });

async function clientFor(user) {
  const cached = sessions.get(user.id);
  if (cached && cached.expires > Date.now()) return cached.client;
  if (!user.sn_credentials_enc) throw new HttpError(400, 'SmartNation не подключён');

  const { login, password } = decrypt(user.sn_credentials_enc);
  const client = createClient({ region: user.sn_region || DEFAULT_REGION });
  await client.login(login, password);
  exports.remember(user.id, client);
  return client;
}

/** Построить свежий снимок и сохранить его. */
exports.refreshSnapshot = (user) => {
  if (inFlight.has(user.id)) return inFlight.get(user.id);
  const job = (async () => {
    const client = await clientFor(user);
    const data = await buildSnapshot(client);
    await db('sn_snapshots')
      .insert({ user_id: user.id, data: JSON.stringify(data), synced_at: db.fn.now() })
      .onConflict('user_id')
      .merge();
    return data;
  })().finally(() => inFlight.delete(user.id));
  inFlight.set(user.id, job);
  return job;
};

exports.getSnapshot = async (userId) => {
  const row = await db('sn_snapshots').where({ user_id: userId }).first();
  return row ? row.data : null;
};
