// Конфигурация Knex: окружения development / production.
require('dotenv').config();

const base = {
  client: 'pg',
  connection: process.env.DATABASE_URL,
  pool: { min: 2, max: 10 },
  migrations: {
    directory: './src/migrations',
    tableName: 'knex_migrations',
  },
};

module.exports = {
  development: base,
  production: {
    ...base,
    // На хостингах (Render, Railway, Neon) обычно нужен SSL
    connection: {
      connectionString: process.env.DATABASE_URL,
      ssl: { rejectUnauthorized: false },
    },
  },
};
