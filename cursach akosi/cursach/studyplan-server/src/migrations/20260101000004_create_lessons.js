/**
 * lessons: пары.
 * Регулярная пара: day_of_week + диапазон valid_from..valid_to.
 * Разовый перенос: specific_date заполнен. Отмена: is_cancelled = true.
 */
exports.up = async (knex) => {
  await knex.schema.createTable('lessons', (t) => {
    t.uuid('id').primary();
    t.uuid('subject_id').notNullable().references('id').inTable('subjects').onDelete('CASCADE');
    t.uuid('user_id').notNullable().references('id').inTable('users').onDelete('CASCADE');
    t.integer('day_of_week').notNullable(); // 1 (пн) .. 7 (вс)
    t.string('start_time', 5).notNullable(); // "HH:mm"
    t.string('end_time', 5).notNullable();
    t.string('classroom', 50).nullable();
    t.enu('lesson_type', ['lecture', 'practice', 'lab'], {
      useNative: false,
      enumName: 'lessons_type_check',
    })
      .notNullable()
      .defaultTo('lecture');
    t.boolean('is_cancelled').notNullable().defaultTo(false);
    t.date('specific_date').nullable();
    t.date('valid_from').notNullable();
    t.date('valid_to').nullable();
    t.boolean('is_deleted').notNullable().defaultTo(false);
    t.timestamp('updated_at', { useTz: true }).notNullable();
    t.timestamp('server_updated_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());

    t.index(['user_id', 'server_updated_at']);
    t.index('subject_id');
  });

  await knex.raw(
    'ALTER TABLE lessons ADD CONSTRAINT lessons_day_of_week_check CHECK (day_of_week BETWEEN 1 AND 7)'
  );
};

exports.down = (knex) => knex.schema.dropTableIfExists('lessons');
