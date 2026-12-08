/**
 * Group content of a demo account: three made-up classmates, a poll they have voted in
 * and a project with a few cards, so polls, the project board, common free time and team
 * matching can be tried by a single visitor. Insert-only (safe on the production DB).
 * The classmates are `is_demo` users without email or password: nobody can sign in as them.
 */
import { newId } from '../utils/validators.js';

const DAY = 86_400_000;

const TEXTS = {
  university: {
    mySkills: ['Flutter', 'UI design'],
    mates: [
      { name: 'Aigerim S.', skills: ['SQL', 'Backend'], subject: 'Databases', slots: [[1, '09:00', '10:30'], [3, '11:00', '12:30'], [4, '14:00', '15:30']] },
      { name: 'Daniyar K.', skills: ['Flutter', 'Testing'], subject: 'Mobile development', slots: [[1, '11:00', '12:30'], [2, '09:00', '10:30'], [5, '13:00', '14:30']] },
      { name: 'Timur A.', skills: ['Presentations', 'Analytics'], subject: 'Statistics', slots: [[2, '13:00', '14:30'], [3, '09:00', '10:30'], [5, '09:00', '10:30']] },
    ],
    poll: { question: 'When do we meet to discuss the project?', options: ['Thursday 15:00', 'Friday 13:00', 'Saturday 10:00'] },
    project: {
      title: 'Database coursework',
      description: 'Shared project of the demo group.',
      cards: [
        ['Choose the topic', 'done', 1],
        ['Draw the ER diagram', 'done', 2],
        ['Write migrations', 'in_progress', 1],
        ['Build the screens', 'in_progress', 0],
        ['Prepare the report', 'review', 3],
        ['Make the slides', 'todo', 0],
        ['Rehearse the defence', 'todo', null],
      ],
    },
  },
  college: {
    mySkills: ['Flutter', 'Дизайн'],
    mates: [
      { name: 'Айгерим С.', skills: ['SQL', 'Бэкенд'], subject: 'Базы данных', slots: [[1, '09:00', '10:30'], [3, '11:00', '12:30'], [4, '14:00', '15:30']] },
      { name: 'Данияр К.', skills: ['Flutter', 'Тестирование'], subject: 'Мобильная разработка', slots: [[1, '11:00', '12:30'], [2, '09:00', '10:30'], [5, '13:00', '14:30']] },
      { name: 'Тимур А.', skills: ['Презентации', 'Аналитика'], subject: 'Статистика', slots: [[2, '13:00', '14:30'], [3, '09:00', '10:30'], [5, '09:00', '10:30']] },
    ],
    poll: { question: 'Когда собираемся обсудить проект?', options: ['Четверг, 15:00', 'Пятница, 13:00', 'Суббота, 10:00'] },
    project: {
      title: 'Курсовой проект по базам данных',
      description: 'Общий проект демо-группы.',
      cards: [
        ['Выбрать тему', 'done', 1],
        ['Нарисовать ER-диаграмму', 'done', 2],
        ['Написать миграции', 'in_progress', 1],
        ['Сделать экраны', 'in_progress', 0],
        ['Подготовить отчёт', 'review', 3],
        ['Сделать презентацию', 'todo', 0],
        ['Отрепетировать защиту', 'todo', null],
      ],
    },
  },
};

/**
 * @param {import('knex').Knex.Transaction} trx
 * @param {{userId: string, groupId: string, edition: 'university'|'college', now: number}} demo
 */
export async function fillDemoGroup(trx, { userId, groupId, edition, now }) {
  const texts = TEXTS[edition];
  const stamp = { is_deleted: false, updated_at: now, server_updated_at: now };

  await trx('users').where({ id: userId }).update({ skills_json: JSON.stringify(texts.mySkills) });

  const mateIds = [];
  for (const mate of texts.mates) {
    const mateId = newId();
    mateIds.push(mateId);
    // eslint-disable-next-line no-await-in-loop
    await trx('users').insert({
      id: mateId,
      email: null,
      password_hash: null,
      name: mate.name,
      role: 'user',
      is_blocked: false,
      is_demo: true,
      edition,
      skills_json: JSON.stringify(mate.skills),
      group_id: groupId,
      created_at: now,
      updated_at: now,
    });
    const subjectId = newId();
    // eslint-disable-next-line no-await-in-loop
    await trx('subjects').insert({ id: subjectId, user_id: mateId, title: mate.subject, teacher_name: null, color_hex: null, ...stamp });
    // eslint-disable-next-line no-await-in-loop
    await trx('lessons').insert(mate.slots.map(([day, start, end]) => ({
      id: newId(),
      subject_id: subjectId,
      user_id: mateId,
      day_of_week: day,
      start_time: start,
      end_time: end,
      lesson_type: 'lecture',
      is_cancelled: false,
      ...stamp,
    })));
  }

  // Poll: created by a classmate, two classmates have voted, the visitor has not.
  const pollId = newId();
  const optionIds = texts.poll.options.map(() => newId());
  await trx('polls').insert({
    id: pollId,
    group_id: groupId,
    author_id: mateIds[0],
    question: texts.poll.question,
    is_anonymous: false,
    is_multiple: false,
    closes_at: now + 7 * DAY,
    closed_at: null,
    created_at: now,
    is_deleted: false,
  });
  await trx('poll_options').insert(texts.poll.options.map((text, position) => ({
    id: optionIds[position], poll_id: pollId, text, position,
  })));
  await trx('poll_votes').insert([
    { poll_id: pollId, option_id: optionIds[0], user_id: mateIds[0], created_at: now },
    { poll_id: pollId, option_id: optionIds[1], user_id: mateIds[1], created_at: now },
    { poll_id: pollId, option_id: optionIds[1], user_id: mateIds[2], created_at: now },
  ]);

  // Project: the visitor is its creator and a member, so the demo reset tombstones it.
  const projectId = newId();
  const memberIds = [userId, ...mateIds];
  await trx('projects').insert({
    id: projectId,
    user_id: userId,
    group_id: groupId,
    title: texts.project.title,
    description: texts.project.description,
    due_date: now + 21 * DAY,
    member_ids_json: JSON.stringify(memberIds),
    ...stamp,
  });
  await trx('project_cards').insert(texts.project.cards.map(([title, status, assignee], position) => ({
    id: newId(),
    user_id: userId,
    project_id: projectId,
    title,
    description: null,
    status,
    assignee_id: assignee === null ? null : memberIds[assignee],
    due_date: now + (position + 2) * 2 * DAY,
    position,
    completed_at: status === 'done' ? now - (3 - position) * DAY : null,
    ...stamp,
  })));
}
