import fsSync from 'node:fs';
import fs from 'node:fs/promises';
import path from 'node:path';
import { db, isPg } from '../config/db.js';
import { env } from '../config/env.js';
import { badRequest, notFound, forbidden } from '../utils/http-error.js';
import { isUuid, newId } from '../utils/validators.js';
import { initialTextStatus, kickTextQueue } from './material-text.js';
import { makeSnippet, MAX_QUERY_WORDS, MIN_WORD_LENGTH, normalizeText, queryWords } from './text-extract.js';

/** Column sizes of `course_materials` (see migrations); PostgreSQL rejects longer values. */
const LIMITS = {
  subject_code: 32,
  subject_title: 120,
  title: 200,
  file_name: 255,
  file_type: 16,
  category: 32,
};

const COMMENT_MAX = 300;
const SEARCH_MIN = 2;
const SEARCH_MAX = 100;
const SEARCH_RESULTS = 20;

/** Card columns plus the current version's number and text status (left join). */
function materialsQuery(trx = db) {
  return trx('course_materials as m')
    .leftJoin('material_versions as v', function joinCurrent() {
      this.on('v.material_id', '=', 'm.id').andOn('v.version_no', '=', 'm.version_count');
    })
    .select('m.*', 'v.text_status as text_status');
}

/** API shape of a material: legacy columns + `version_count`, `current_version`, `text_status`. */
function presentMaterial(row) {
  const versionCount = Number(row.version_count ?? 1) || 1;
  return {
    ...row,
    version_count: versionCount,
    current_version: versionCount,
    // Rows without a version (seed, older data) have no searchable text.
    text_status: row.text_status ?? 'unsupported',
  };
}

export async function listMaterials(user, query = {}) {
  const q = materialsQuery()
    .where('m.group_id', user.group_id ?? null)
    .orderBy('m.created_at', 'desc');

  if (query.subject) {
    q.andWhere('m.subject_code', query.subject);
  }
  if (query.category) {
    q.andWhere('m.category', query.category);
  }

  return (await q).map(presentMaterial);
}

/**
 * Material of the user's group, or 404 (other groups' materials are never revealed).
 * `lock` takes a row lock inside `trx` on PostgreSQL (SQLite has a single writer).
 */
async function groupMaterial(user, id, trx = db, { lock = false } = {}) {
  if (!user.group_id || !isUuid(id)) throw notFound('Material not found');
  const q = trx('course_materials').where({ id, group_id: user.group_id }).first();
  if (lock && isPg()) q.forUpdate();
  const material = await q;
  if (!material) throw notFound('Material not found');
  return material;
}

/** Legacy client placeholders for "no subject". */
const NO_SUBJECT_PLACEHOLDERS = new Set(['none', '-']);

/** First `max` characters (code points, as PostgreSQL varchar counts them), re-trimmed. */
function truncate(value, max) {
  const chars = Array.from(value);
  return chars.length <= max ? value : chars.slice(0, max).join('').trim();
}

/** Trimmed string or null when missing / blank. */
function trimmed(value) {
  if (typeof value !== 'string') return null;
  const t = value.trim();
  return t || null;
}

/** Trimmed subject value, or null when missing, empty or a legacy placeholder. */
function optionalSubjectField(value) {
  const t = trimmed(value);
  if (!t || NO_SUBJECT_PLACEHOLDERS.has(t.toLowerCase())) return null;
  return t;
}

/** Original file name (multer gives latin1), truncated to the column size keeping the extension. */
function safeFileName(file) {
  const name = Buffer.from(file.originalname ?? '', 'latin1').toString('utf8').trim() || 'file';
  if (Array.from(name).length <= LIMITS.file_name) return name;
  const ext = path.extname(name).slice(0, LIMITS.file_type + 1);
  const base = name.slice(0, name.length - path.extname(name).length);
  return truncate(base, LIMITS.file_name - Array.from(ext).length) + ext;
}

function fileType(fileName) {
  const ext = path.extname(fileName).slice(1).toLowerCase().replace(/[^a-z0-9]/g, '');
  return ext.slice(0, LIMITS.file_type) || 'bin';
}

/** Removes a stored upload, ignoring files that are already gone. */
async function removeStoredFile(filePath) {
  if (!filePath) return;
  try {
    await fs.unlink(filePath);
  } catch (err) {
    if (err.code !== 'ENOENT') console.warn(`[materials] cannot remove ${filePath}: ${err.message}`);
  }
}

/** Names multer gives stored uploads: `<uuid><.ext>`. */
export const STORED_NAME_RE = /^[0-9a-f-]{36}(\.[a-z0-9]{1,8})?$/i;

/** Absolute path of a stored material file; basename() keeps it inside the upload dir. */
const storedPath = (fileName) => path.join(env.uploadDir, path.basename(String(fileName)));

/**
 * Creates a material for an uploaded file. On any error (validation or DB) the file
 * multer already saved is deleted, so failed uploads leave no orphans on disk.
 */
export async function createMaterial(user, file, body = {}) {
  try {
    return await insertMaterial(user, file, body);
  } catch (err) {
    if (file) await removeStoredFile(file.path ?? storedPath(file.filename));
    throw err;
  }
}


/** Version row for a stored upload (`file` from multer). */
function versionRecord(materialId, versionNo, user, file, fileName, comment, now) {
  const type = fileType(fileName);
  return {
    id: newId(),
    material_id: materialId,
    version_no: versionNo,
    file_name: fileName,
    file_path: file.filename,
    file_size: Number(file.size) || 0,
    file_type: type,
    uploader_id: user.id,
    uploader_name: truncate(String(user.name ?? ''), 120),
    comment,
    text_status: initialTextStatus(type),
    created_at: now,
  };
}

async function insertMaterial(user, file, body) {
  if (!user.group_id) {
    throw badRequest('You are not in a group');
  }
  if (!file) {
    throw badRequest('File is required');
  }
  const title = trimmed(body.title);
  if (!title) {
    throw badRequest('Title is required');
  }

  const subjectTitle = optionalSubjectField(body.subject_title);
  const subjectCode = optionalSubjectField(body.subject_code) ?? subjectTitle;
  const fileName = safeFileName(file);
  const now = Date.now();

  const record = {
    id: newId(),
    group_id: user.group_id,
    uploader_id: user.id,
    uploader_name: truncate(String(user.name ?? ''), 120),
    subject_code: subjectCode ? truncate(subjectCode, LIMITS.subject_code) : null,
    subject_title: subjectTitle ? truncate(subjectTitle, LIMITS.subject_title) : null,
    title: truncate(title, LIMITS.title),
    description: trimmed(body.description),
    file_name: fileName,
    file_path: file.filename,
    file_size: Number(file.size) || 0,
    file_type: fileType(fileName),
    category: truncate(trimmed(body.category) ?? 'lecture', LIMITS.category),
    version_count: 1,
    created_at: now,
    updated_at: now,
  };
  const version = versionRecord(record.id, 1, user, file, fileName, null, now);

  await db.transaction(async (trx) => {
    await trx('course_materials').insert(record);
    await trx('material_versions').insert(version);
  });
  if (version.text_status === 'pending') kickTextQueue();
  return presentMaterial({ ...record, text_status: version.text_status });
}

/**
 * Version 1 for a material that has none yet (seeded rows); its file may be virtual,
 * so it is `unsupported` unless the stored file exists.
 */
async function ensureFirstVersion(trx, material) {
  const any = await trx('material_versions').where({ material_id: material.id }).first('id');
  if (any) return;
  const name = String(material.file_path ?? '');
  const stored = STORED_NAME_RE.test(name) && fsSync.existsSync(storedPath(name));
  await trx('material_versions').insert({
    id: newId(),
    material_id: material.id,
    version_no: 1,
    file_name: material.file_name,
    file_path: material.file_path,
    file_size: material.file_size ?? 0,
    file_type: material.file_type ?? 'bin',
    uploader_id: material.uploader_id,
    uploader_name: material.uploader_name ?? '',
    comment: null,
    text_status: stored ? initialTextStatus(material.file_type) : 'unsupported',
    created_at: material.created_at,
  });
}

/**
 * POST /materials/:id/versions — any member of the material's group uploads a new
 * file; the card takes the new file. On any error the saved upload is deleted.
 */
export async function addMaterialVersion(user, id, file, body = {}) {
  try {
    return await insertVersion(user, id, file, body);
  } catch (err) {
    if (file) await removeStoredFile(file.path ?? storedPath(file.filename));
    throw err;
  }
}

async function insertVersion(user, id, file, body) {
  await groupMaterial(user, id);
  if (!file) throw badRequest('File is required');
  const comment = trimmed(body.comment);
  const fileName = safeFileName(file);
  const now = Date.now();

  let status;
  await db.transaction(async (trx) => {
    // Row lock (PostgreSQL): parallel uploads number their versions one after another.
    const material = await groupMaterial(user, id, trx, { lock: true });
    await ensureFirstVersion(trx, material);
    const last = await trx('material_versions').where({ material_id: id }).max({ n: 'version_no' }).first();
    const versionNo = Number(last?.n ?? 0) + 1;
    const version = versionRecord(id, versionNo, user, file, fileName, comment ? truncate(comment, COMMENT_MAX) : null, now);
    status = version.text_status;
    await trx('material_versions').insert(version);
    await trx('course_materials').where({ id }).update({
      file_name: version.file_name,
      file_path: version.file_path,
      file_size: version.file_size,
      file_type: version.file_type,
      version_count: versionNo,
      updated_at: now,
    });
    // Older versions still waiting for extraction are not worth parsing any more.
    await trx('material_versions').where({ material_id: id, text_status: 'pending' })
      .andWhere('version_no', '<', versionNo)
      .update({ text_status: 'superseded' });
    // Search covers only the current version: drop the old text unless new text is coming.
    if (status !== 'pending') await trx('material_chunks').where({ material_id: id }).del();
  });
  if (status === 'pending') kickTextQueue();
  const [row] = await materialsQuery().where('m.id', id);
  return presentMaterial(row);
}

/** GET /materials/:id/versions — newest first. */
export async function listVersions(user, id) {
  const material = await groupMaterial(user, id);
  if (!(await db('material_versions').where({ material_id: id }).first('id'))) {
    await db.transaction(async (trx) => {
      // Locked so two parallel first requests do not both insert version 1.
      await ensureFirstVersion(trx, await groupMaterial(user, id, trx, { lock: true }));
    });
  }
  const rows = await db('material_versions').where({ material_id: id }).orderBy('version_no', 'desc');
  const current = Number(material.version_count ?? 1);
  return rows.map((v) => ({
    id: v.id,
    version_no: v.version_no,
    file_name: v.file_name,
    file_path: v.file_path,
    file_size: v.file_size,
    file_type: v.file_type,
    uploader_id: v.uploader_id,
    uploader_name: v.uploader_name,
    comment: v.comment,
    text_status: v.text_status,
    created_at: v.created_at,
    is_current: Number(v.version_no) === current,
  }));
}

export async function deleteMaterial(user, id) {
  const material = await groupMaterial(user, id);

  if (material.uploader_id !== user.id) {
    throw forbidden('Only the uploader can delete this material');
  }

  const versionFiles = await db('material_versions').where({ material_id: id }).pluck('file_path');
  // Versions and chunks go with the card (ON DELETE CASCADE).
  await db('course_materials').where({ id }).del();
  await removeUnreferencedFiles([material.file_path, ...versionFiles]);
  return { success: true };
}

/**
 * Unlinks stored files no material card or version points at any more. Only names
 * multer generated are touched (legacy/seed rows may hold arbitrary names).
 */
export async function removeUnreferencedFiles(fileNames) {
  const names = [...new Set(fileNames.map(String))].filter((n) => STORED_NAME_RE.test(n));
  for (const name of names) {
    // eslint-disable-next-line no-await-in-loop
    const inCards = await db('course_materials').where({ file_path: name }).first('id');
    // eslint-disable-next-line no-await-in-loop
    const inVersions = inCards ? true : await db('material_versions').where({ file_path: name }).first('id');
    // eslint-disable-next-line no-await-in-loop
    if (!inCards && !inVersions) await removeStoredFile(storedPath(name));
  }
}

/**
 * Stored file `fileName` of a material (current file or any version) of the user's
 * group: `{ file_name }` to download it under, or null.
 */
export async function findGroupMaterialByFile(user, fileName) {
  if (!user.group_id) return null;
  const card = await db('course_materials').where({ file_path: fileName, group_id: user.group_id }).first('file_name');
  if (card) return card;
  return db('material_versions as v')
    .join('course_materials as m', 'm.id', 'v.material_id')
    .where({ 'v.file_path': fileName, 'm.group_id': user.group_id })
    .orderBy('v.version_no', 'desc')
    .first('v.file_name as file_name');
}

// ── search ─────────────────────────────────────────────────────────────────

const likePattern = (word) => `%${word.replace(/[\\%_]/g, (c) => `\\${c}`)}%`;

/** Chunks looked at per search: the best-matching ones first. */
const CHUNK_SCAN_LIMIT = 2000;
const LIKE_SQL = "c.norm LIKE ? ESCAPE '\\'";

/**
 * GET /materials/search?q= — every query word (at least 2 characters; at most 8
 * words) must occur in the material's metadata (title, subject, description, file
 * name) or in the text of its current version. Title hits first, then by the number
 * of words found in one chunk, then newest. Only ids and per-word flags of matching
 * chunks are read; the text is loaded for the best chunk of each returned result.
 */
export async function searchMaterials(user, rawQuery) {
  const normalized = normalizeText(typeof rawQuery === 'string' ? rawQuery : '');
  if (Array.from(normalized).length < SEARCH_MIN || Array.from(normalized).length > SEARCH_MAX) {
    throw badRequest(`q must be ${SEARCH_MIN}–${SEARCH_MAX} characters`);
  }
  const words = queryWords(normalized);
  if (!words.length) throw badRequest(`q needs a word of at least ${MIN_WORD_LENGTH} characters`);
  if (words.length > MAX_QUERY_WORDS) throw badRequest(`q may have at most ${MAX_QUERY_WORDS} words`);
  if (!user.group_id) return [];

  const materials = (await materialsQuery().where('m.group_id', user.group_id)).map(presentMaterial);
  if (!materials.length) return [];

  // Chunks of current versions of this group's materials containing any query word,
  // with a 0/1 flag per word; the most matching chunks first.
  const patterns = words.map(likePattern);
  const flags = words.map(() => `CASE WHEN ${LIKE_SQL} THEN 1 ELSE 0 END`);
  const chunks = await db('material_chunks as c')
    .join('course_materials as m', 'm.id', 'c.material_id')
    .join('material_versions as v', function joinCurrent() {
      this.on('v.id', '=', 'c.version_id').andOn('v.version_no', '=', 'm.version_count');
    })
    .where('m.group_id', user.group_id)
    .andWhere(function anyWord() {
      for (const p of patterns) this.orWhereRaw(LIKE_SQL, [p]);
    })
    .select(
      'c.id', 'c.material_id', 'c.position', 'c.location_kind', 'c.location',
      ...flags.map((sql, i) => db.raw(`${sql} as w${i}`, [patterns[i]])),
    )
    .orderByRaw(`(${flags.join(' + ')}) desc`, patterns)
    .orderBy('c.position')
    .limit(CHUNK_SCAN_LIMIT);

  const byMaterial = new Map();
  for (const c of chunks) {
    const matched = words.filter((_, i) => Number(c[`w${i}`]) === 1);
    let entry = byMaterial.get(c.material_id);
    if (!entry) {
      entry = { found: new Set(), best: null, bestCount: 0 };
      byMaterial.set(c.material_id, entry);
    }
    matched.forEach((w) => entry.found.add(w));
    if (matched.length > entry.bestCount) {
      entry.best = c;
      entry.bestCount = matched.length;
    }
  }

  const results = [];
  for (const material of materials) {
    const meta = normalizeText([material.title, material.subject_title, material.subject_code, material.description, material.file_name]
      .filter(Boolean).join(' \n '));
    const titleNorm = normalizeText(material.title);
    const entry = byMaterial.get(material.id);
    const found = new Set([...words.filter((w) => meta.includes(w)), ...(entry?.found ?? [])]);
    if (found.size < words.length) continue;
    const inTitle = words.every((w) => titleNorm.includes(w));
    const metaOnly = words.every((w) => meta.includes(w));
    const best = entry?.best ?? null;
    results.push({
      material,
      best,
      location_kind: best?.location_kind ?? null,
      location: best?.location ?? null,
      matched_in: inTitle || (metaOnly && !best) ? 'title' : 'content',
      rank: [inTitle ? 1 : 0, entry?.bestCount ?? 0, Number(material.updated_at) || 0],
    });
  }
  results.sort((a, b) => b.rank[0] - a.rank[0] || b.rank[1] - a.rank[1] || b.rank[2] - a.rank[2]);
  const top = results.slice(0, SEARCH_RESULTS);

  const bestIds = top.filter((r) => r.best).map((r) => r.best.id);
  const texts = new Map(bestIds.length
    ? (await db('material_chunks').whereIn('id', bestIds).select('id', 'text')).map((c) => [c.id, c.text])
    : []);
  return top.map(({ rank, best, ...r }) => {
    const text = best ? texts.get(best.id) : null;
    let snippet = null;
    if (text) snippet = makeSnippet(text, words);
    else if (r.material.description) snippet = makeSnippet(r.material.description, words);
    return { ...r, snippet };
  });
}
