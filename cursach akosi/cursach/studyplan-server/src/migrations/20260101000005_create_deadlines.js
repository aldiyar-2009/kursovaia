/**
 * deadlines: дедлайны и To-Do.
 * subject_id = NULL  → независимая задача.
 * is_group = true    → групповой дедлайн от старосты, рассылается всем участникам group_id.
 */
exports.up = async (knex) => {
  await knex.schema.createTable('deadlines', (t) => {
    t.uuid('id').primary();
    t.uuid('user_id').notNullable().references('id').inTable('users').onDelete('CASCADE');
    t.uuid('group_id').nullable().references('id').inTable('groups').onDelete('SET NULL');
    t.uuid('subject_id').nullable().references('id').inTable('subjects').onDelete('SET NULL');
    t.string('title', 200).notNullable();
    t.text('description').nullable();
    t.timestamp('due_date', { useTz: true }).notNullable();
    t.enu('status', ['in_progress', 'completed', 'failed'], {
      useNative: false,
      enumName: 'deadlines_status_check',
    })
      .notNullable()
      .defaultTo('in_progress');
    t.integer('priority').notNullable().defaultTo(2); // 1 Low, 2 Medium, 3 High
    t.boolean('is_group').notNullable().defaultTo(false);
    t.boolean('is_deleted').notNullable().defaultTo(false);
    t.timestamp('updated_at', { useTz: true }).notNullable();
    t.timestamp('server_updated_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());

    t.index(['user_id', 'server_updated_at']);
    t.index(['group_id', 'is_group', 'server_updated_at']);
  });

  await knex.raw(
    'ALTER TABLE deadlines ADD CONSTRAINT deadlines_priority_check CHECK (priority BETWEEN 1 AND 3)'
  );
};

exports.down = (knex) => knex.schema.dropTableIfExists('deadlines');
