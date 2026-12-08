import { db } from '../config/db.js';
import { projectMemberIds, userSkills } from '../db/schema.js';
import { badRequest, conflict, notFound } from '../utils/http-error.js';
import { generateInviteCode, isDateStr, isNonEmptyString, newId } from '../utils/validators.js';
import { buildSession, getUserById } from './auth.service.js';

async function uniqueInviteCode(trx) {
  for (let i = 0; i < 10; i += 1) {
    const code = generateInviteCode();
    // eslint-disable-next-line no-await-in-loop
    const taken = await trx('groups').where({ invite_code: code }).first();
    if (!taken) return code;
  }
  throw new Error('Could not generate a unique invite code');
}

/**
 * Takes a user out of the projects of the group they are leaving: removed from the member
 * lists, their cards become unassigned, a project left without members is tombstoned.
 * Rows get fresh timestamps so the change reaches the remaining members on their next sync.
 */
async function detachFromProjects(trx, userId, groupId, now) {
  if (!groupId) return;
  const projects = await trx('projects').where({ group_id: groupId, is_deleted: false });
  for (const project of projects) {
    const members = projectMemberIds(project.member_ids_json);
    if (!members.includes(userId)) continue;
    const rest = members.filter((id) => id !== userId);
    const stamp = { updated_at: Math.max(now, Number(project.updated_at) + 1), server_updated_at: now };
    // eslint-disable-next-line no-await-in-loop
    await trx('projects').where({ id: project.id }).update(
      rest.length ? { member_ids_json: JSON.stringify(rest), ...stamp } : { is_deleted: true, ...stamp },
    );
    // eslint-disable-next-line no-await-in-loop
    const cards = await trx('project_cards').where({ project_id: project.id, assignee_id: userId });
    for (const card of cards) {
      // eslint-disable-next-line no-await-in-loop
      await trx('project_cards').where({ id: card.id }).update({
        assignee_id: null,
        updated_at: Math.max(now, Number(card.updated_at) + 1),
        server_updated_at: now,
      });
    }
  }
}

/** Creates a group and makes the creator a member. All members are equal (no roles). */
export async function createGroup(userId, { title, semester, semester_start: semesterStart }) {
  if (!isNonEmptyString(title, 64)) throw badRequest('Group title is required (<=64 chars)');
  if (semesterStart != null && !isDateStr(semesterStart)) throw badRequest('semester_start must be YYYY-MM-DD');
  const sem = Number.isInteger(semester) && semester > 0 && semester <= 12 ? semester : 1;

  const user = await db.transaction(async (trx) => {
    const now = Date.now();
    const previous = await trx('users').where({ id: userId }).first('group_id');
    await detachFromProjects(trx, userId, previous?.group_id, now);
    const group = {
      id: newId(),
      title: title.trim(),
      invite_code: await uniqueInviteCode(trx),
      semester: sem,
      semester_start: semesterStart ?? null,
      created_by: userId,
      created_at: now,
      updated_at: now,
    };
    await trx('groups').insert(group);
    await trx('users').where({ id: userId }).update({ group_id: group.id, updated_at: now });
    return trx('users').where({ id: userId }).first();
  });
  return buildSession(user);
}

export async function joinGroup(userId, inviteCode) {
  if (!isNonEmptyString(inviteCode, 16)) throw badRequest('invite_code is required');
  const group = await db('groups').where({ invite_code: inviteCode.trim().toUpperCase() }).first();
  if (!group) throw notFound('Invite code not found');
  const user = await getUserById(userId);
  if (user.group_id === group.id) throw conflict('You are already a member of this group');
  await db.transaction(async (trx) => {
    const now = Date.now();
    await detachFromProjects(trx, userId, user.group_id, now);
    await trx('users').where({ id: userId }).update({ group_id: group.id, updated_at: now });
  });
  return buildSession(await getUserById(userId));
}

export async function leaveGroup(userId) {
  await db.transaction(async (trx) => {
    const now = Date.now();
    const user = await trx('users').where({ id: userId }).first('group_id');
    await detachFromProjects(trx, userId, user?.group_id, now);
    await trx('users').where({ id: userId }).update({ group_id: null, updated_at: now });
  });
  return buildSession(await getUserById(userId));
}

/** `{ group, members: [{ id, name, skills }] }`, members ordered by name; `{ group: null, members: [] }` without a group. */
export async function getMyGroup(user) {
  if (!user.group_id) return { group: null, members: [] };
  const group = await db('groups').where({ id: user.group_id }).first();
  const members = await db('users')
    .where({ group_id: user.group_id })
    .orderBy([{ column: 'name', order: 'asc' }, { column: 'id', order: 'asc' }])
    .select('id', 'name', 'skills_json');
  return {
    group: group ?? null,
    members: members.map((m) => ({ id: m.id, name: m.name, skills: userSkills(m.skills_json) })),
  };
}

/** Any member may edit the group's title / semester settings. */
export async function updateGroup(user, { title, semester, semester_start: semesterStart }) {
  if (!user.group_id) throw badRequest('You are not in a group');
  const patch = { updated_at: Date.now() };
  if (title !== undefined) {
    if (!isNonEmptyString(title, 64)) throw badRequest('Invalid title');
    patch.title = title.trim();
  }
  if (semester !== undefined) {
    if (!(Number.isInteger(semester) && semester > 0 && semester <= 12)) throw badRequest('Invalid semester');
    patch.semester = semester;
  }
  if (semesterStart !== undefined) {
    if (semesterStart !== null && !isDateStr(semesterStart)) throw badRequest('semester_start must be YYYY-MM-DD');
    patch.semester_start = semesterStart;
  }
  await db('groups').where({ id: user.group_id }).update(patch);
  return getMyGroup(user);
}
