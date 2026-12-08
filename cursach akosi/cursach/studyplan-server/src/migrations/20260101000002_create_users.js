/**
 * users: id = UUID, который клиент сгенерировал при гостевом старте.
 * Так локальные данные сразу «привязываются» к аккаунту при регистрации.
 */
exports.up = async (knex) => {
  await knex.schema.createTable('users', (t) => {
    t.uuid('id').primary().defaultTo(knex.raw('gen_random_uuid()'));
    t.string('email', 255).nullable().unique(); // PostgreSQL допускает несколько NULL в UNIQUE
    t.string('password_hash', 255).nullable();
    t.string('full_name', 120).nullable(); // для экрана «Профиль»
    t.enu('role', ['student', 'headman'], {
      useNative: false, // CHECK-ограничение вместо PG ENUM — проще менять
      enumName: 'users_role_check',
    })
      .notNullable()
      .defaultTo('student');
    t.uuid('group_id').nullable().references('id').inTable('groups').onDelete('SET NULL');
    t.timestamp('created_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());
    t.timestamp('updated_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());

    t.index('group_id');
  });
};

exports.down = (knex) => knex.schema.dropTableIfExists('users');
