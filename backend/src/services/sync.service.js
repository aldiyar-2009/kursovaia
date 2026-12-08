import { db } from '../config/db.js';
import { env } from '../config/env.js';
import { normalizeRow, projectMemberIds, SHARED_SYNC_TABLES, SYNC_ORDER, SYNC_TABLES } from '../db/schema.js';
import { badRequest } from '../utils/http-error.js';
import { isEpochMs, isUuid, pick, toBool, toNullableBool } from '../utils/validators.js';

/**
 * Pull window overlap. A concurrent transaction may commit rows stamped slightly
 * before our `server_time`; re-reading a few seconds back guarantees nothing is
 * missed. Duplicates are harmless because clients apply rows idempotently (LWW).
 */
export const PULL_OVERLAP_MS = 5_000;

function coerce(table, data) {
  const spec = SYNC_TABLES[table];
  for (const b of spec.booleans ?? []) if (b in data) data[b] = toBool(data[b]);
  for (const b of spec.nullableBooleans ?? []) if (b in data) data[b] = toNullableBool(data[b]);
  return data;
}

/**
 * Referential + permission checks for a single record. Must never throw inside the
 * transaction: on PostgreSQL a failed statement aborts the whole transaction, so all
 * checks are explicit queries instead of relying on FK violations.
 * @returns {Promise<string|{reason: string, visible: boolean}|null>} rejection reason
 */
async function checkReferences(trx, table, user, data, existing) {
  if (table === 'projects') return checkProject(trx, user, data, existing);
  if (table === 'project_cards') return checkProjectCard(trx, user, data, existing);
  if (table === 'lessons') {
    const subject = await trx('subjects').where({ id: data.subject_id, user_id: user.id }).first('id');
    if (!subject) return 'subject_id not found';
  }
  if (table === 'lms_courses' && data.subject_id != null) {
    const subject = await trx('subjects').where({ id: data.subject_id, user_id: user.id }).first('id');
    if (!subject) return 'subject_id not found';
  }
  if (table === 'subtasks') {
    const task = await trx('tasks').where({ id: data.task_id, user_id: user.id }).first('id');
    if (!task) return 'task_id not found';
  }
  if (table === 'tasks') {
    // Any member may publish a task to their own group; anything else becomes a personal task.
    const canPublish = Boolean(data.is_group && user.group_id && data.group_id === user.group_id);
    data.is_group = canPublish;
    data.group_id = canPublish ? user.group_id : null;
  }
  return null;
}

/**
 * Projects are shared by a group: any group member may create one (in their own group,
 * with a non-empty member list from that group); only the members stored on the server
 * may change it afterwards. Nothing is corrected silently: a bad row is rejected.
 * @returns {Promise<{reason: string, visible: boolean}|null>} `visible`: the caller may
 *   read the server copy (it is then sent back so the client can drop its own edit).
 */
async function checkProject(trx, user, data, existing) {
  if (!user.group_id) return { reason: 'forbidden', visible: false };
  if (existing) {
    if (existing.group_id !== user.group_id) return { reason: 'forbidden', visible: false };
    if (!projectMemberIds(existing.member_ids_json).includes(user.id)) {
      // The one thing a creator who is not on the team may do: take back a project that
      // nobody has put a card on yet (e.g. teams turned into projects by mistake). The
      // delete carries no other change, so the "only members edit" rule is untouched.
      const mayTakeBack = existing.user_id === user.id && data.is_deleted === true
        && !(await trx('project_cards').where({ project_id: existing.id, is_deleted: false }).first('id'));
      if (!mayTakeBack) return { reason: 'forbidden', visible: true };
      Object.assign(data, pick(existing, ['group_id', 'title', 'description', 'due_date', 'member_ids_json']));
      return null;
    }
  } else if (data.group_id !== user.group_id) {
    return { reason: 'forbidden', visible: false };
  }
  data.group_id = user.group_id;

  const ids = [...new Set(projectMemberIds(data.member_ids_json))];
  const invalid = { reason: 'invalid_members', visible: Boolean(existing) };
  if (!ids.length || !ids.every(isUuid)) return invalid;
  const known = await trx('users').where({ group_id: user.group_id }).whereIn('id', ids).select('id');
  if (known.length !== ids.length) return invalid;
  data.member_ids_json = JSON.stringify(ids);
  return null;
}

/** Cards may be written only by members of their (live) project. */
async function checkProjectCard(trx, user, data, existing) {
  const projectId = existing ? existing.project_id : data.project_id;
  const project = await trx('projects').where({ id: projectId }).first();
  if (!user.group_id || !project || project.group_id !== user.group_id) return { reason: 'forbidden', visible: false };
  const visible = Boolean(existing);
  const members = projectMemberIds(project.member_ids_json);
  if (toBool(project.is_deleted) || !members.includes(user.id) || data.project_id !== projectId) {
    return { reason: 'forbidden', visible };
  }
  // An assignee outside the project is dropped rather than refused: a device that has not
  // yet pulled a narrowed member list must still be able to move or delete the card. The
  // corrected row is sent back (`forceBack`) so that device learns about it.
  if (data.assignee_id != null && !members.includes(data.assignee_id)) {
    data.assignee_id = null;
    return { forceBack: true };
  }
  return null;
}

/**
 * After a project's member list shrank: cards of the removed people become unassigned,
 * with fresh timestamps so every device pulls the change.
 */
async function unassignRemovedMembers(trx, project, newMemberIds, now) {
  const removed = projectMemberIds(project.member_ids_json).filter((id) => !newMemberIds.includes(id));
  if (!removed.length) return;
  const cards = await trx('project_cards').where({ project_id: project.id }).whereIn('assignee_id', removed);
  for (const card of cards) {
    // eslint-disable-next-line no-await-in-loop
    await trx('project_cards').where({ id: card.id }).update({
      assignee_id: null,
      updated_at: Math.max(now, Number(card.updated_at) + 1),
      server_updated_at: now,
    });
  }
}

/**
 * Push phase: applies client changes with Last-Write-Wins inside one transaction.
 * Tables outside SYNC_ORDER (e.g. `chat_messages` from old clients) are ignored.
 * @returns {Promise<{applied: Record<string,string[]>, rejected: object[], forced: Record<string,Set<string>>}>}
 */
async function applyChanges(user, changes, now) {
  const applied = {};
  const rejected = [];
  const forced = {};

  await db.transaction(async (trx) => {
    for (const table of SYNC_ORDER) {
      const spec = SYNC_TABLES[table];
      const incoming = changes[table] ?? [];
      applied[table] = [];
      forced[table] = new Set();

      for (const record of incoming) {
        const reject = (reason) => rejected.push({ table, id: record?.id ?? null, reason });

        if (!record || typeof record !== 'object' || !isUuid(record.id)) { reject('invalid id'); continue; }
        if (!isEpochMs(record.updated_at)) { reject('updated_at must be epoch ms'); continue; }
        const validationError = spec.validate(record);
        if (validationError) { reject(validationError); continue; }

        const data = coerce(table, pick(record, spec.columns));
        // eslint-disable-next-line no-await-in-loop
        const existing = await trx(table).where({ id: data.id }).first();

        const shared = SHARED_SYNC_TABLES.includes(table);
        if (!shared && existing && existing.user_id !== user.id) { reject('forbidden'); continue; }

        // eslint-disable-next-line no-await-in-loop
        const refError = await checkReferences(trx, table, user, data, existing);
        if (refError?.forceBack) {
          forced[table].add(data.id);
        } else if (refError) {
          // Shared tables: hand the server copy back so the client replaces its rejected edit.
          if (typeof refError === 'object' && refError.visible) forced[table].add(data.id);
          reject(typeof refError === 'object' ? refError.reason : refError);
          continue;
        }

        if (!existing) {
          // eslint-disable-next-line no-await-in-loop
          await trx(table).insert({ ...data, user_id: user.id, server_updated_at: now });
        } else if (Number(data.updated_at) > Number(existing.updated_at)) {
          const { id, ...patch } = data;
          // eslint-disable-next-line no-await-in-loop
          await trx(table).where({ id }).update({ ...patch, server_updated_at: now });
          if (table === 'projects') {
            // eslint-disable-next-line no-await-in-loop
            await unassignRemovedMembers(trx, existing, projectMemberIds(data.member_ids_json), now);
          }
        } else {
          // Server copy is newer (or equal): server wins, send it back to the client.
          forced[table].add(data.id);
          reject('stale');
          continue;
        }

        applied[table].push(data.id);
      }
    }
  });

  return { applied, rejected, forced };
}

/**
 * Pull phase: everything changed on the server since the client's cursor.
 * `fullGroupPull` additionally returns every live group task of the user's group
 * regardless of the cursor: the join time is not stored, so a member who joined after
 * their cursor would otherwise never receive tasks published before joining.
 * (A cursor of 0 already returns everything live.)
 */
async function collectChanges(user, lastSyncedAt, forced, applied, fullGroupPull = false) {
  const initial = lastSyncedAt <= 0;
  const since = Math.max(0, lastSyncedAt - PULL_OVERLAP_MS);
  const out = {};

  for (const table of SYNC_ORDER) {
    const q = db(table);
    if (table === 'tasks') {
      const ownOrGroup = (w) => {
        w.where('user_id', user.id);
        if (user.group_id) w.orWhere((g) => g.where('is_group', true).andWhere('group_id', user.group_id));
      };
      q.where((changed) => {
        changed.where('server_updated_at', '>', since).andWhere(ownOrGroup);
        if (initial) changed.andWhere('is_deleted', false);
      });
      if (fullGroupPull && user.group_id && !initial) {
        q.orWhere((g) => g.where({ is_group: true, group_id: user.group_id, is_deleted: false }));
      }
    } else if (SHARED_SYNC_TABLES.includes(table)) {
      // The whole group reads its projects and their cards; without a group there is nothing.
      const groupProjects = db('projects').where('group_id', user.group_id ?? null).select('id');
      const inGroup = (w) => (table === 'projects'
        ? w.where('group_id', user.group_id ?? null)
        : w.whereIn('project_id', groupProjects));
      q.where((changed) => {
        changed.where('server_updated_at', '>', since).andWhere(inGroup);
        if (initial) changed.andWhere('is_deleted', false);
      });
      if (fullGroupPull && user.group_id && !initial) {
        q.orWhere((g) => g.where('is_deleted', false).andWhere(inGroup));
      }
    } else {
      q.where('server_updated_at', '>', since).andWhere('user_id', user.id);
      if (initial) q.andWhere('is_deleted', false);
    }

    // eslint-disable-next-line no-await-in-loop
    const rows = await q;
    const echo = new Set(applied[table] ?? []);
    const byId = new Map(rows.filter((r) => !echo.has(r.id)).map((r) => [r.id, r]));

    const forcedIds = [...(forced[table] ?? [])].filter((id) => !byId.has(id));
    if (forcedIds.length) {
      // eslint-disable-next-line no-await-in-loop
      const extra = await db(table).whereIn('id', forcedIds);
      for (const r of extra) byId.set(r.id, r);
    }
    out[table] = [...byId.values()].map((r) => normalizeRow(table, r));
  }
  return out;
}

/**
 * Batch synchronisation entry point.
 * Request : { last_synced_at, changes: { <table in SYNC_ORDER>: rows[] }, full_group_pull?: boolean }
 * Response: { server_time, applied: { <table>: id[] }, rejected: [{ table, id, reason }], changes, group }
 * `reason === 'stale'` means the server copy won LWW (it is included in `changes`).
 */
export async function synchronize(user, body) {
  const lastSyncedAt = Number(body?.last_synced_at ?? 0);
  if (!Number.isFinite(lastSyncedAt) || lastSyncedAt < 0) throw badRequest('last_synced_at must be epoch ms');

  const changes = body?.changes ?? {};
  if (typeof changes !== 'object' || Array.isArray(changes)) throw badRequest('changes must be an object');
  for (const table of SYNC_ORDER) {
    const list = changes[table];
    if (list === undefined) continue;
    if (!Array.isArray(list)) throw badRequest(`changes.${table} must be an array`);
    if (list.length > env.syncMaxBatch) throw badRequest(`changes.${table} exceeds SYNC_MAX_BATCH (${env.syncMaxBatch})`);
  }

  const now = Date.now();
  const result = await applyChanges(user, changes, now);
  const fullGroupPull = body?.full_group_pull === true;
  const pulled = await collectChanges(user, lastSyncedAt, result.forced, result.applied, fullGroupPull);
  const group = user.group_id ? await db('groups').where({ id: user.group_id }).first() : null;

  return {
    server_time: now,
    applied: result.applied,
    rejected: result.rejected,
    changes: pulled,
    group: group ?? null,
  };
}
