/**
 * timetable_lessons — расписание колледжа из Excel (npm run import:timetable).
 * events — мероприятия университета из Telegram-каналов (DSVR News и др.).
 */
exports.up = async (knex) => {
  await knex.schema.createTable('timetable_lessons', (t) => {
    t.increments('id');
    t.string('group_name', 32).notNullable();
    t.integer('day_of_week').notNullable(); // 1 = понедельник
    t.integer('pair_no').notNullable(); // 0 — «нулевая» пара дневной смены
    t.string('start_time', 5).notNullable();
    t.string('end_time', 5).notNullable();
    t.string('subject', 150).notNullable();
    t.string('teacher', 150).nullable();
    t.string('room', 50).nullable();
    t.date('valid_from').notNullable();
    t.date('valid_to').nullable();
    t.string('source', 100).nullable();

    t.index('group_name');
  });

  await knex.schema.createTable('events', (t) => {
    t.increments('id');
    t.string('source', 64).notNullable(); // имя канала
    t.string('external_id', 64).notNullable(); // id поста
    t.string('title', 200).notNullable();
    t.text('text').nullable();
    t.timestamp('starts_at', { useTz: true }).notNullable();
    t.boolean('has_time').notNullable().defaultTo(false);
    t.string('place', 200).nullable();
    t.text('link').nullable();
    t.text('image_url').nullable();
    t.text('post_url').nullable();
    t.timestamp('posted_at', { useTz: true }).notNullable();
    t.timestamp('updated_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());

    t.unique(['source', 'external_id']);
    t.index('starts_at');
  });
};

exports.down = async (knex) => {
  await knex.schema.dropTableIfExists('events');
  await knex.schema.dropTableIfExists('timetable_lessons');
};
