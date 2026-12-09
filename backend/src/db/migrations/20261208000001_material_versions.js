import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { env } from '../../config/env.js';

/**
 * Group coordination, stage B: version history of group materials and their text
 * for content search. `course_materials` stays the material "card" whose file
 * columns always equal the current (latest) version, so old clients keep working.
 * Every existing material gets version 1 (`pending` when its file is really stored,
 * otherwise `unsupported`).
 * @param {import('knex').Knex} knex
 */
const NEW_TABLES = ['material_versions', 'material_chunks'];
const STORED_NAME_RE = /^[0-9a-f-]{36}(\.[a-z0-9]{1,8})?$/i;
const SUPPORTED = new Set(['pdf', 'docx', 'pptx', 'txt', 'md', 'csv']);

export async function up(knex) {
  await knex.schema.alterTable('course_materials', (t) => {
    t.integer('version_count').notNullable().defaultTo(1);
  });

  await knex.schema.createTable('material_versions', (t) => {
    t.uuid('id').primary();
    t.uuid('material_id').notNullable().references('id').inTable('course_materials').onDelete('CASCADE');
    t.integer('version_no').notNullable();
    t.string('file_name', 255).notNullable();
    t.string('file_path', 255).notNullable();
    t.integer('file_size').notNullable().defaultTo(0);
    t.string('file_type', 16).notNullable().defaultTo('bin');
    t.uuid('uploader_id').nullable().references('id').inTable('users').onDelete('SET NULL');
    t.string('uploader_name', 120).notNullable().defaultTo('');
    t.string('comment', 300).nullable();
    t.string('text_status', 16).notNullable().defaultTo('pending'); // pending | ready | failed | unsupported
    t.bigInteger('created_at').notNullable();
    t.unique(['material_id', 'version_no']);
    t.index(['text_status']);
    t.index(['file_path']);
  });

  await knex.schema.createTable('material_chunks', (t) => {
    t.increments('id');
    t.uuid('material_id').notNullable().references('id').inTable('course_materials').onDelete('CASCADE');
    t.uuid('version_id').notNullable().references('id').inTable('material_versions').onDelete('CASCADE');
    t.integer('position').notNullable().defaultTo(0);
    t.string('location_kind', 8).nullable(); // page | slide | null
    t.integer('location').nullable();
    t.text('text').notNullable();
    t.text('norm').notNullable();
    t.index(['material_id']);
    t.index(['version_id']);
  });

  const materials = await knex('course_materials').select(
    'id', 'uploader_id', 'uploader_name', 'file_name', 'file_path', 'file_size', 'file_type', 'created_at',
  );
  const rows = materials.map((m) => {
    const name = String(m.file_path ?? '');
    const stored = STORED_NAME_RE.test(name) && fs.existsSync(path.join(env.uploadDir, path.basename(name)));
    return {
      id: crypto.randomUUID(),
      material_id: m.id,
      version_no: 1,
      file_name: m.file_name,
      file_path: m.file_path,
      file_size: m.file_size ?? 0,
      file_type: m.file_type ?? 'bin',
      uploader_id: m.uploader_id,
      uploader_name: m.uploader_name ?? '',
      comment: null,
      text_status: stored && SUPPORTED.has(String(m.file_type).toLowerCase()) ? 'pending' : 'unsupported',
      created_at: m.created_at,
    };
  });
  for (let i = 0; i < rows.length; i += 100) {
    // eslint-disable-next-line no-await-in-loop
    await knex('material_versions').insert(rows.slice(i, i + 100));
  }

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
  await knex.schema.dropTableIfExists('material_chunks');
  await knex.schema.dropTableIfExists('material_versions');
  await knex.schema.alterTable('course_materials', (t) => {
    t.dropColumn('version_count');
  });
}
