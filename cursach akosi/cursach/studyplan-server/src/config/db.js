// Единый экземпляр Knex для всего приложения.
const pg = require('pg');
const knex = require('knex');
const knexfile = require('../../knexfile');

// DATE (OID 1082) отдаём строкой "YYYY-MM-DD", а не JS Date — иначе сдвиг часовых поясов.
pg.types.setTypeParser(1082, (v) => v);

const env = process.env.NODE_ENV === 'production' ? 'production' : 'development';
module.exports = knex(knexfile[env]);
