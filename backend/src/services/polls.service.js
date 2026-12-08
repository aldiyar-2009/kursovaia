import { db } from '../config/db.js';
import { badRequest, conflict, forbidden, notFound } from '../utils/http-error.js';
import { isEpochMs, isNonEmptyString, isUuid, newId, toBool } from '../utils/validators.js';

const MIN_OPTIONS = 2;
const MAX_OPTIONS = 10;

const isClosed = (poll, now) => poll.closed_at != null || (poll.closes_at != null && Number(poll.closes_at) <= now);

/**
 * Builds the API shape of polls for one viewer. Counts appear only once the viewer has
 * voted or the poll is closed; voter names only for non-anonymous polls. Anonymous polls
 * never leave the server with anything that identifies a voter.
 */
async function present(user, polls) {
  if (!polls.length) return [];
  const ids = polls.map((p) => p.id);
  const now = Date.now();
  const [options, votes, members, authors] = await Promise.all([
    db('poll_options').whereIn('poll_id', ids).orderBy([{ column: 'position' }, { column: 'id' }]),
    db('poll_votes').whereIn('poll_id', ids),
    db('users').where({ group_id: user.group_id }).select('id', 'name'),
    db('users').whereIn('id', polls.map((p) => p.author_id).filter(Boolean)).select('id', 'name'),
  ]);
  const nameOf = new Map([...members, ...authors].map((u) => [u.id, u.name]));

  return polls.map((poll) => {
    const pollVotes = votes.filter((v) => v.poll_id === poll.id);
    const myOptionIds = pollVotes.filter((v) => v.user_id === user.id).map((v) => v.option_id);
    const closed = isClosed(poll, now);
    const anonymous = toBool(poll.is_anonymous);
    const visible = closed || myOptionIds.length > 0;

    return {
      id: poll.id,
      question: poll.question,
      author_id: poll.author_id,
      author_name: nameOf.get(poll.author_id) ?? null,
      is_anonymous: anonymous,
      is_multiple: toBool(poll.is_multiple),
      closes_at: poll.closes_at == null ? null : Number(poll.closes_at),
      closed_at: poll.closed_at == null ? null : Number(poll.closed_at),
      created_at: Number(poll.created_at),
      is_closed: closed,
      voters_count: new Set(pollVotes.map((v) => v.user_id)).size,
      members_count: members.length,
      my_option_ids: myOptionIds,
      results_visible: visible,
      options: options.filter((o) => o.poll_id === poll.id).map((o) => {
        const out = { id: o.id, text: o.text, position: o.position };
        if (!visible) return out;
        const optionVotes = pollVotes.filter((v) => v.option_id === o.id);
        out.votes = optionVotes.length;
        if (!anonymous) {
          out.voters = optionVotes
            .map((v) => ({ id: v.user_id, name: nameOf.get(v.user_id) ?? '' }))
            .sort((x, y) => x.name.localeCompare(y.name) || x.id.localeCompare(y.id));
        }
        return out;
      }),
    };
  });
}

/** The poll if it belongs to the viewer's group; otherwise 404 (no existence leak). */
async function findPoll(user, id) {
  if (!isUuid(id) || !user.group_id) throw notFound('Poll not found');
  const poll = await db('polls').where({ id, group_id: user.group_id, is_deleted: false }).first();
  if (!poll) throw notFound('Poll not found');
  return poll;
}

const presentOne = async (user, poll) => (await present(user, [poll]))[0];

export async function listPolls(user) {
  if (!user.group_id) return [];
  const polls = await db('polls')
    .where({ group_id: user.group_id, is_deleted: false })
    .orderBy([{ column: 'created_at', order: 'desc' }, { column: 'id', order: 'desc' }]);
  return present(user, polls);
}

export async function createPoll(user, body) {
  if (!user.group_id) throw badRequest('You are not in a group');
  const { question, options, closes_at: closesAt } = body;
  if (!isNonEmptyString(question, 255)) throw badRequest('question is required (<=255 chars)');
  if (!Array.isArray(options) || options.length < MIN_OPTIONS || options.length > MAX_OPTIONS) {
    throw badRequest(`options must contain ${MIN_OPTIONS}..${MAX_OPTIONS} items`);
  }
  if (!options.every((o) => isNonEmptyString(o, 160))) throw badRequest('each option must be non-empty (<=160 chars)');
  if (new Set(options.map((o) => o.trim().toLowerCase())).size !== options.length) {
    throw badRequest('options must not repeat');
  }
  if (closesAt != null && !isEpochMs(closesAt)) throw badRequest('closes_at must be epoch ms');
  const now = Date.now();
  if (closesAt != null && closesAt <= now) throw badRequest('closes_at must be in the future');

  const poll = {
    id: newId(),
    group_id: user.group_id,
    author_id: user.id,
    question: question.trim(),
    is_anonymous: body.is_anonymous === true,
    is_multiple: body.is_multiple === true,
    closes_at: closesAt ?? null,
    closed_at: null,
    created_at: now,
    is_deleted: false,
  };
  await db.transaction(async (trx) => {
    await trx('polls').insert(poll);
    await trx('poll_options').insert(
      options.map((text, position) => ({ id: newId(), poll_id: poll.id, text: text.trim(), position })),
    );
  });
  return presentOne(user, poll);
}

/** Casts or replaces the viewer's vote. */
export async function votePoll(user, id, optionIds) {
  const poll = await findPoll(user, id);
  if (isClosed(poll, Date.now())) throw conflict('The poll is closed');
  if (!Array.isArray(optionIds) || optionIds.length === 0 || !optionIds.every(isUuid)) {
    throw badRequest('option_ids must be a non-empty array of ids');
  }
  const unique = [...new Set(optionIds)];
  if (!toBool(poll.is_multiple) && unique.length > 1) throw badRequest('This poll accepts one option');
  const known = await db('poll_options').where({ poll_id: poll.id }).whereIn('id', unique).select('id');
  if (known.length !== unique.length) throw badRequest('Unknown option');

  const now = Date.now();
  await db.transaction(async (trx) => {
    await trx('poll_votes').where({ poll_id: poll.id, user_id: user.id }).del();
    await trx('poll_votes').insert(
      unique.map((optionId) => ({ poll_id: poll.id, option_id: optionId, user_id: user.id, created_at: now })),
    );
  });
  return presentOne(user, poll);
}

async function findOwnPoll(user, id) {
  const poll = await findPoll(user, id);
  if (poll.author_id !== user.id) throw forbidden('Only the author can do this');
  return poll;
}

export async function closePoll(user, id) {
  const poll = await findOwnPoll(user, id);
  if (poll.closed_at == null) {
    poll.closed_at = Date.now();
    await db('polls').where({ id: poll.id }).update({ closed_at: poll.closed_at });
  }
  return presentOne(user, poll);
}

export async function deletePoll(user, id) {
  const poll = await findOwnPoll(user, id);
  await db('polls').where({ id: poll.id }).update({ is_deleted: true });
  return { ok: true };
}
