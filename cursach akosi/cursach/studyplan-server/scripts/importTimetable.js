// npm run import:timetable — перечитать data/timetables/*.xlsx (см. manifest.json) в БД.
require('dotenv').config();
const db = require('../src/config/db');
const { importAll } = require('../src/services/timetableImporter');

importAll(db)
  .then((n) => console.log(`Импортировано занятий: ${n}`))
  .catch((e) => {
    console.error(e);
    process.exitCode = 1;
  })
  .finally(() => db.destroy());
