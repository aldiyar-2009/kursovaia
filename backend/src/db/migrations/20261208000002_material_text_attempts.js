/**
 * Stage B, review fixes: how many times text extraction of a version was started.
 * A version is marked `processing` (attempts + 1) before parsing; on start the
 * server retries versions left `processing` once, then marks them `failed`
 * (see services/material-text.js). New statuses: `processing`, `superseded`.
 * @param {import('knex').Knex} knex
 */
export async function up(knex) {
  await knex.schema.alterTable('material_versions', (t) => {
    t.integer('text_attempts').notNullable().defaultTo(0);
  });
}

/** @param {import('knex').Knex} knex */
export async function down(knex) {
  await knex('material_versions').whereIn('text_status', ['processing', 'superseded'])
    .update({ text_status: 'failed' });
  await knex.schema.alterTable('material_versions', (t) => {
    t.dropColumn('text_attempts');
  });
}
