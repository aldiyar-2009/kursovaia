/**
 * Вход через SmartNation и отказ от ролей.
 *  • users.role (student/headman) удалён — в группе все участники равны;
 *  • users.sn_* — ИИН и зашифрованные (AES-256-GCM) данные входа SmartNation;
 *  • groups.sn_group_name — группа колледжа (ПО2406), по ней студент попадает в группу автоматически;
 *  • sn_snapshots — кэш оценок и заданий из SmartNation.
 */
exports.up = async (knex) => {
  await knex.schema.alterTable('users', (t) => {
    t.dropColumn('role');
    t.string('sn_iin', 32).nullable().unique();
    t.text('sn_credentials_enc').nullable();
    t.string('sn_region', 16).nullable();
    t.string('sn_group', 32).nullable();
  });

  await knex.schema.alterTable('groups', (t) => {
    t.string('sn_group_name', 32).nullable().unique();
  });

  await knex.schema.createTable('sn_snapshots', (t) => {
    t.uuid('user_id').primary().references('id').inTable('users').onDelete('CASCADE');
    t.jsonb('data').notNullable();
    t.timestamp('synced_at', { useTz: true }).notNullable().defaultTo(knex.fn.now());
  });
};

exports.down = async (knex) => {
  await knex.schema.dropTableIfExists('sn_snapshots');
  await knex.schema.alterTable('groups', (t) => t.dropColumn('sn_group_name'));
  await knex.schema.alterTable('users', (t) => {
    t.dropColumn('sn_iin');
    t.dropColumn('sn_credentials_enc');
    t.dropColumn('sn_region');
    t.dropColumn('sn_group');
    t.enu('role', ['student', 'headman'], { useNative: false, enumName: 'users_role_check' })
      .notNullable()
      .defaultTo('student');
  });
};
