require('dotenv').config();
const cron = require('node-cron');
const app = require('./app');
const db = require('./config/db');
const { refreshEvents } = require('./services/eventsScraper');
const { importAll } = require('./services/timetableImporter');

if (!process.env.JWT_SECRET) {
  console.error('JWT_SECRET не задан. Скопируйте .env.example в .env');
  process.exit(1);
}

const port = process.env.PORT || 3000;
app.listen(port, () => console.log(`StudyPlan API запущен: http://localhost:${port}/api/health`));

// Фоновые задачи: расписание (если таблица пуста) и мероприятия из Telegram.
async function bootstrap() {
  try {
    const [{ count }] = await db('timetable_lessons').count({ count: '*' });
    if (Number(count) === 0) console.log(`[timetable] импортировано занятий: ${await importAll(db)}`);
  } catch (e) {
    console.error('[timetable]', e.message);
  }
  // При старте читаем несколько страниц истории канала, дальше — только свежую.
  console.log(`[events] обновлено постов: ${await refreshEvents(db, { pages: 5 })}`);
}

if (process.env.NODE_ENV !== 'test') {
  bootstrap();
  cron.schedule('*/30 * * * *', () => refreshEvents(db, { pages: 1 }));
}
