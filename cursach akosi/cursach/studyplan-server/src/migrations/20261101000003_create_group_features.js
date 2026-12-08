/**
 * Общие ДЗ, чат и материалы группы. Добавлять ДЗ и материалы может любой участник.
 * deadlines получают категорию и ссылки на источник (ДЗ группы / мероприятие).
 * Старые групповые дедлайны старосты (is_group) переносятся в group_homework.
 */
exports.up = async (knex) => {
  await knex.schema.createTable('group_homework', (t) => {
    t.uuid('id').primary().defaultTo(knex.raw('gen_random_uuid()'));
    t.uuid('group_id').notNullable().references('id').inTable('groups').onDelete('CASCADE');
    t.uuid('author_id').nullable().references('id').inTable('users').onDelete('SET NULL');
    t.string('subject_title', 150).nullable();
    t.string('title', 200).notNullable();
    t.text('description').nullable();
    t.timestamp('due_date', { useTz: true }).notNullable();
    t.boolean('is_deleted').notNullable().defaultTo(false);
    t.timestamp('created_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());
    t.timestamp('updated_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());

    t.index(['group_id', 'due_date']);
  });

  await knex.schema.createTable('group_messages', (t) => {
    t.increments('id');
    t.uuid('group_id').notNullable().references('id').inTable('groups').onDelete('CASCADE');
    t.uuid('author_id').nullable().references('id').inTable('users').onDelete('SET NULL');
    t.enu('kind', ['text', 'homework', 'material', 'system'], {
      useNative: false,
      enumName: 'group_messages_kind_check',
    })
      .notNullable()
      .defaultTo('text');
    t.text('body').notNullable();
    t.uuid('homework_id').nullable().references('id').inTable('group_homework').onDelete('SET NULL');
    t.timestamp('created_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());

    t.index(['group_id', 'id']);
  });

  await knex.schema.createTable('group_materials', (t) => {
    t.uuid('id').primary().defaultTo(knex.raw('gen_random_uuid()'));
    t.uuid('group_id').notNullable().references('id').inTable('groups').onDelete('CASCADE');
    t.uuid('author_id').nullable().references('id').inTable('users').onDelete('SET NULL');
    t.string('file_name', 255).notNullable();
    t.string('mime', 120).nullable();
    t.bigInteger('size').notNullable().defaultTo(0);
    t.string('storage_path', 255).notNullable();
    t.timestamp('created_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());

    t.index(['group_id', 'created_at']);
  });

  await knex.schema.alterTable('deadlines', (t) => {
    t.enu('category', ['study', 'course', 'personal', 'project', 'event', 'homework'], {
      useNative: false,
      enumName: 'deadlines_category_check',
    })
      .notNullable()
      .defaultTo('study');
    t.integer('source_event_id').nullable();
    t.uuid('source_homework_id').nullable();
  });

  // Перенос старых групповых дедлайнов в общие ДЗ: автор оставляет себе личную копию.
  const old = await knex('deadlines').where({ is_group: true, is_deleted: false }).whereNotNull('group_id');
  for (const d of old) {
    const [hw] = await knex('group_homework')
      .insert({
        group_id: d.group_id,
        author_id: d.user_id,
        title: d.title,
        description: d.description,
        due_date: d.due_date,
      })
      .returning('id');
    await knex('deadlines').where({ id: d.id }).update({
      is_group: false,
      group_id: null,
      category: 'homework',
      source_homework_id: hw.id,
      server_updated_at: knex.fn.now(),
    });
  }
};

exports.down = async (knex) => {
  await knex.schema.alterTable('deadlines', (t) => {
    t.dropColumn('category');
    t.dropColumn('source_event_id');
    t.dropColumn('source_homework_id');
  });
  await knex.schema.dropTableIfExists('group_materials');
  await knex.schema.dropTableIfExists('group_messages');
  await knex.schema.dropTableIfExists('group_homework');
};
