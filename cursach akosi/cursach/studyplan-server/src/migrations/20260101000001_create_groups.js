/**
 * groups: учебные группы. Староста создаёт группу, студенты вступают по invite_code.
 */
exports.up = async (knex) => {
  await knex.schema.createTable('groups', (t) => {
    t.uuid('id').primary().defaultTo(knex.raw('gen_random_uuid()'));
    t.string('name', 100).notNullable();
    t.string('invite_code', 16).notNullable().unique();
    t.timestamp('created_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());
    t.timestamp('updated_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());
  });
};

exports.down = (knex) => knex.schema.dropTableIfExists('groups');
