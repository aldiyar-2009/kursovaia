/**
 * Group coordination, stage A: polls (REST), projects with a kanban board
 * (synced tables `projects` / `project_cards`) and member skills for team matching.
 * @param {import('knex').Knex} knex
 */
const NEW_TABLES = ['polls', 'poll_options', 'poll_votes', 'projects', 'project_cards'];

export async function up(knex) {
  await knex.schema.alterTable('users', (t) => {
    t.text('skills_json').nullable(); // JSON array of up to 10 short tags
  });

  await knex.schema.createTable('polls', (t) => {
    t.uuid('id').primary();
    t.uuid('group_id').notNullable().references('id').inTable('groups').onDelete('CASCADE');
    t.uuid('author_id').nullable().references('id').inTable('users').onDelete('SET NULL');
    t.string('question', 255).notNullable();
    t.boolean('is_anonymous').notNullable().defaultTo(false);
    t.boolean('is_multiple').notNullable().defaultTo(false);
    t.bigInteger('closes_at').nullable(); // epoch ms; the poll closes by itself at this time
    t.bigInteger('closed_at').nullable(); // closed by the author
    t.bigInteger('created_at').notNullable();
    t.boolean('is_deleted').notNullable().defaultTo(false);
    t.index(['group_id', 'created_at']);
  });

  await knex.schema.createTable('poll_options', (t) => {
    t.uuid('id').primary();
    t.uuid('poll_id').notNullable().references('id').inTable('polls').onDelete('CASCADE');
    t.string('text', 160).notNullable();
    t.integer('position').notNullable().defaultTo(0);
    t.index(['poll_id', 'position']);
  });

  await knex.schema.createTable('poll_votes', (t) => {
    t.uuid('poll_id').notNullable().references('id').inTable('polls').onDelete('CASCADE');
    t.uuid('option_id').notNullable().references('id').inTable('poll_options').onDelete('CASCADE');
    // Stored even for anonymous polls (one vote per member); never returned for them.
    t.uuid('user_id').notNullable().references('id').inTable('users').onDelete('CASCADE');
    t.bigInteger('created_at').notNullable();
    t.unique(['option_id', 'user_id']);
    t.index(['poll_id']);
  });

  await knex.schema.createTable('projects', (t) => {
    t.uuid('id').primary();
    t.uuid('user_id').notNullable().references('id').inTable('users').onDelete('CASCADE'); // creator
    t.uuid('group_id').notNullable().references('id').inTable('groups').onDelete('CASCADE');
    t.string('title', 160).notNullable();
    t.text('description').nullable();
    t.bigInteger('due_date').nullable();
    t.text('member_ids_json').notNullable(); // JSON array of user ids working on the project
    t.boolean('is_deleted').notNullable().defaultTo(false);
    t.bigInteger('updated_at').notNullable();
    t.bigInteger('server_updated_at').notNullable();
    t.index(['group_id', 'server_updated_at']);
  });

  await knex.schema.createTable('project_cards', (t) => {
    t.uuid('id').primary();
    t.uuid('user_id').notNullable().references('id').inTable('users').onDelete('CASCADE'); // creator
    t.uuid('project_id').notNullable().references('id').inTable('projects').onDelete('CASCADE');
    t.string('title', 255).notNullable();
    t.text('description').nullable();
    t.string('status', 16).notNullable().defaultTo('todo'); // todo | in_progress | review | done
    t.uuid('assignee_id').nullable();
    t.bigInteger('due_date').nullable();
    t.integer('position').notNullable().defaultTo(0);
    t.bigInteger('completed_at').nullable();
    t.boolean('is_deleted').notNullable().defaultTo(false);
    t.bigInteger('updated_at').notNullable();
    t.bigInteger('server_updated_at').notNullable();
    t.index(['project_id', 'server_updated_at']);
  });

  // Same reason as 20261026000002_enable_rls: hide the tables from Supabase's REST API.
  if (knex.client.config.client === 'pg') {
    for (const table of NEW_TABLES) {
      // eslint-disable-next-line no-await-in-loop
      await knex.raw('ALTER TABLE ?? ENABLE ROW LEVEL SECURITY', [`public.${table}`]);
    }
  }
}

/** @param {import('knex').Knex} knex */
export async function down(knex) {
  for (const table of [...NEW_TABLES].reverse()) {
    // eslint-disable-next-line no-await-in-loop
    await knex.schema.dropTableIfExists(table);
  }
  await knex.schema.alterTable('users', (t) => {
    t.dropColumn('skills_json');
  });
}
