/**
 * subjects: предметы пользователя.
 * updated_at         — время правки НА КЛИЕНТЕ (по нему работает Last-Write-Wins).
 * server_updated_at  — время записи на сервер (по нему клиент забирает дельту;
 *                      защищает от неверных часов на телефоне).
 */
exports.up = async (knex) => {
  await knex.schema.createTable('subjects', (t) => {
    t.uuid('id').primary();
    t.uuid('user_id').notNullable().references('id').inTable('users').onDelete('CASCADE');
    t.string('title', 150).notNullable();
    t.string('teacher_name', 150).nullable();
    t.string('color_hex', 9).notNullable().defaultTo('#6366F1');
    t.boolean('is_deleted').notNullable().defaultTo(false);
    t.timestamp('updated_at', { useTz: true }).notNullable();
    t.timestamp('server_updated_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());

    t.index(['user_id', 'server_updated_at']);
  });
};

exports.down = (knex) => knex.schema.dropTableIfExists('subjects');
