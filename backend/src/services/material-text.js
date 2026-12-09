/**
 * Background text extraction for material versions (stage B). A single in-process
 * worker loop takes `pending` versions from the DB one by one, so the queue survives
 * a restart and needs no in-memory bookkeeping. Designed for ONE server process:
 * two processes would claim rows independently.
 *
 * Statuses of `material_versions.text_status`:
 *   pending → processing → ready | failed | unsupported
 *   superseded — a newer version was uploaded before this one was processed.
 *
 * Each file is parsed in a worker thread with a memory limit and a timeout, so a
 * hostile file cannot exhaust memory or block the event loop. A row is marked
 * `processing` (attempts + 1) before parsing; rows a stopped server left in
 * `processing` are retried once on start (`recoverTextQueue`), then `failed`.
 */
import fs from 'node:fs/promises';
import path from 'node:path';
import { Worker } from 'node:worker_threads';
import { db, isPg } from '../config/db.js';
import { env } from '../config/env.js';
import { SUPPORTED_TYPES } from './text-extract.js';

const STORED_NAME_RE = /^[0-9a-f-]{36}(\.[a-z0-9]{1,8})?$/i;
const MAX_FILE_BYTES = 50 * 1024 * 1024;
const INSERT_BATCH = 50;

const DEFAULTS = Object.freeze({
  timeoutMs: 60_000, // per file
  maxMemoryMb: 256, // old-generation heap of the worker
  maxAttempts: 2, // claims of one version before it is given up
  workerUrl: new URL('./text-extract-worker.js', import.meta.url),
  workerArgv: [],
});
let options = { ...DEFAULTS };

/** Test hook: overrides worker URL / timeout / memory limit; no argument restores defaults. */
export function configureTextQueue(overrides) {
  options = overrides ? { ...options, ...overrides } : { ...DEFAULTS };
}

let running = null;
let again = false;

const log = (msg) => { if (!env.isTest) console.warn(`[material-text] ${msg}`); };

/** Status a new version starts with: only supported formats wait for extraction. */
export const initialTextStatus = (fileType) => (SUPPORTED_TYPES.has(String(fileType ?? '').toLowerCase()) ? 'pending' : 'unsupported');

/** Locks the material card row for the rest of the transaction (PostgreSQL; SQLite has one writer). */
export function lockMaterial(trx, id) {
  const q = trx('course_materials').where({ id }).first('id', 'version_count');
  return isPg() ? q.forUpdate() : q;
}

/**
 * On server start: versions left `processing` (the process stopped while parsing)
 * go back to `pending` once; after `maxAttempts` claims they become `failed`.
 */
export async function recoverTextQueue() {
  await db('material_versions').where({ text_status: 'processing' })
    .andWhere('text_attempts', '<', options.maxAttempts)
    .update({ text_status: 'pending' });
  await db('material_versions').where({ text_status: 'processing' }).update({ text_status: 'failed' });
}

/** Starts the worker loop (no-op while it runs; it re-checks the DB before stopping). */
export function kickTextQueue() {
  if (running) {
    again = true;
    return running;
  }
  running = (async () => {
    try {
      do {
        again = false;
        // eslint-disable-next-line no-await-in-loop
        while (await processNext());
      } while (again);
    } catch (err) {
      log(`queue stopped: ${err.message}`);
    } finally {
      running = null;
    }
  })();
  return running;
}

/** Resolves when the loop has no pending versions left (tests, demo). */
export async function waitForTextQueue() {
  while (running) {
    // eslint-disable-next-line no-await-in-loop
    await running;
  }
}

/**
 * Marks `version` as processing, or as superseded when it is no longer the current
 * version. Returns true when it should be parsed.
 */
async function claim(version) {
  return db.transaction(async (trx) => {
    const material = await lockMaterial(trx, version.material_id);
    const row = await trx('material_versions').where({ id: version.id, text_status: 'pending' }).first('id', 'version_no', 'text_attempts');
    if (!material || !row) return false;
    if (Number(material.version_count) !== Number(row.version_no)) {
      await trx('material_versions').where({ id: row.id }).update({ text_status: 'superseded' });
      return false;
    }
    await trx('material_versions').where({ id: row.id })
      .update({ text_status: 'processing', text_attempts: Number(row.text_attempts ?? 0) + 1 });
    return true;
  });
}

/** Processes the oldest pending version; false when there is none. Throws only on DB failure. */
async function processNext() {
  const version = await db('material_versions').where({ text_status: 'pending' }).orderBy('created_at').first();
  if (!version) return false;
  if (!(await claim(version))) return true;
  let result;
  try {
    result = await extractVersion(version);
  } catch (err) {
    result = { status: 'failed', chunks: [], error: err.message };
  }
  if (result.error) log(`version ${version.id}: ${result.status} (${result.error})`);
  try {
    await storeResult(version, result);
  } catch (err) {
    log(`version ${version.id}: cannot store text: ${err.message}`);
    // Never leave it processing/pending, or it would be picked again.
    await db('material_versions').where({ id: version.id }).update({ text_status: 'failed' });
  }
  return true;
}

async function extractVersion(version) {
  if (!SUPPORTED_TYPES.has(String(version.file_type).toLowerCase())) return { status: 'unsupported', chunks: [] };
  const name = String(version.file_path ?? '');
  if (!STORED_NAME_RE.test(name)) return { status: 'unsupported', chunks: [] };
  const filePath = path.join(env.uploadDir, path.basename(name));
  let stat;
  try {
    stat = await fs.stat(filePath);
  } catch {
    return { status: 'unsupported', chunks: [], error: 'file is missing' };
  }
  if (stat.size > MAX_FILE_BYTES) return { status: 'failed', chunks: [], error: 'file too large' };
  return runWorker(filePath, String(version.file_type).toLowerCase());
}

/** Parses one file in a worker thread; never rejects. */
function runWorker(filePath, fileType) {
  return new Promise((resolve) => {
    let settled = false;
    let worker;
    let timer;
    const finish = (result) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      resolve(result);
      worker?.terminate().catch(() => {});
    };
    const failed = (error) => finish({ status: 'failed', chunks: [], error });
    try {
      worker = new Worker(options.workerUrl, {
        workerData: { filePath, fileType },
        argv: options.workerArgv,
        resourceLimits: { maxOldGenerationSizeMb: options.maxMemoryMb, maxYoungGenerationSizeMb: 32 },
      });
    } catch (err) {
      failed(err.message);
      return;
    }
    timer = setTimeout(() => failed('timeout'), options.timeoutMs);
    worker.once('message', (msg) => finish({
      status: ['ready', 'failed', 'unsupported'].includes(msg?.status) ? msg.status : 'failed',
      chunks: Array.isArray(msg?.chunks) ? msg.chunks : [],
      error: msg?.error,
    }));
    worker.once('error', (err) => failed(err?.code ?? err?.message ?? 'worker error'));
    worker.once('exit', (code) => failed(`worker exited (${code})`));
  });
}

/**
 * Saves the chunks of `version` if it is still the material's current version
 * (checked under the material row lock) and drops the text of every other version;
 * otherwise the version becomes `superseded`. Checks are explicit queries, nothing
 * is expected to fail inside the transaction.
 */
async function storeResult(version, result) {
  await db.transaction(async (trx) => {
    const material = await lockMaterial(trx, version.material_id);
    const current = await trx('material_versions').where({ id: version.id }).first('id', 'material_id', 'version_no');
    if (!material || !current) return; // material deleted meanwhile
    if (Number(material.version_count) !== Number(current.version_no)) {
      await trx('material_versions').where({ id: current.id }).update({ text_status: 'superseded' });
      return;
    }
    await trx('material_chunks').where({ material_id: current.material_id }).del();
    const rows = result.chunks.map((c) => ({
      material_id: current.material_id,
      version_id: current.id,
      position: c.position,
      location_kind: c.location_kind,
      location: c.location,
      text: c.text,
      norm: c.norm,
    }));
    for (let i = 0; i < rows.length; i += INSERT_BATCH) {
      // eslint-disable-next-line no-await-in-loop
      await trx('material_chunks').insert(rows.slice(i, i + INSERT_BATCH));
    }
    await trx('material_versions').where({ id: current.id }).update({ text_status: result.status });
  });
}
