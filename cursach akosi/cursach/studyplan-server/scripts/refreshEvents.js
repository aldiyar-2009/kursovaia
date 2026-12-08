// npm run events:refresh [страниц] — загрузить мероприятия из Telegram-каналов (EVENT_SOURCES).
require('dotenv').config();
const db = require('../src/config/db');
const { refreshEvents } = require('../src/services/eventsScraper');

refreshEvents(db, { pages: Number(process.argv[2]) || 5 })
  .then((n) => console.log(`Обработано мероприятий: ${n}`))
  .finally(() => db.destroy());
