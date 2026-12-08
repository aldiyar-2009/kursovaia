/**
 * Импорт расписания колледжа из Excel.
 *
 * Формат листа: строка «Группа ПО2501» над шапкой, шапка «Дни недели | Пара | Время | Дисциплина |
 * Преподаватель | аудитория». На каждую группу — свой блок колонок (обычно 6, бывает 4 — без
 * времени и аудитории). День недели — объединённая ячейка на несколько строк.
 *
 * Смены: утренняя — пары I–IV, дневная — пары 0, I–III. Если время в ячейке не указано,
 * берём его из таблицы звонков (BELLS).
 */
const path = require('path');
const fs = require('fs');
const ExcelJS = require('exceljs');

const DATA_DIR = path.join(__dirname, '..', '..', 'data', 'timetables');

// Звонки (по ячейкам с явным временем из расписания колледжа).
const BELLS = {
  morning: { I: ['08:00', '09:35'], II: ['09:45', '11:20'], III: ['11:40', '13:15'], IV: ['13:30', '15:00'] },
  afternoon: { 0: ['11:40', '13:15'], I: ['13:30', '15:00'], II: ['15:20', '16:50'], III: ['17:00', '18:30'] },
};
const PAIR_NO = { 0: 0, I: 1, II: 2, III: 3, IV: 4, V: 5 };

const DAYS = [
  [/понедельник|дүйсенбі/i, 1],
  [/вторник|сейсенбі/i, 2],
  [/среда|сәрсенбі/i, 3],
  [/четверг|бейсенбі/i, 4],
  [/пятница|жұма/i, 5],
  [/суббота|сенбі/i, 6],
];

const text = (cell) => String(cell?.text ?? '').replace(/\s+/g, ' ').trim();
const normGroup = (s) => String(s || '').replace(/^Группа/i, '').replace(/\s+/g, '').toUpperCase();
const pad = (t) => {
  const [h, m] = t.split(/[.:]/);
  return `${h.padStart(2, '0')}:${(m || '00').padEnd(2, '0')}`;
};

/** "8.00-8.45 8.50-9.35" → ["08:00","09:35"]; "13.30-15.00" → ["13:30","15:00"] */
function parseTimeRange(s) {
  const times = String(s || '').match(/\d{1,2}[.:]\d{2}/g);
  if (!times || times.length < 2) return null;
  return [pad(times[0]), pad(times[times.length - 1])];
}

function dayOfWeek(s) {
  for (const [re, n] of DAYS) if (re.test(s)) return n;
  return null;
}

/** Разобрать один лист. Возвращает [{group_name, day_of_week, pair_no, start_time, end_time, subject, teacher, room}] */
function parseWorksheet(ws) {
  // 1. Ищем строку шапки (там «Дни недели»).
  let headerRow = null;
  for (let r = 1; r <= Math.min(ws.rowCount, 10) && !headerRow; r++) {
    ws.getRow(r).eachCell((c) => {
      if (/^Дни недели/i.test(text(c))) headerRow = r;
    });
  }
  if (!headerRow) return [];

  // 2. Блоки колонок: каждый начинается с «Дни недели».
  const header = ws.getRow(headerRow);
  const starts = [];
  for (let c = 1; c <= ws.columnCount; c++) if (/^Дни недели/i.test(text(header.getCell(c)))) starts.push(c);

  const lessons = [];
  starts.forEach((start, i) => {
    const end = (starts[i + 1] || ws.columnCount + 1) - 1;
    const group = normGroup(text(ws.getRow(headerRow - 1).getCell(start)));
    if (!group) return;

    const cols = {};
    for (let c = start; c <= end; c++) {
      const h = text(header.getCell(c)).toLowerCase();
      if (h.startsWith('дни')) cols.day = c;
      else if (h.startsWith('пара')) cols.pair = c;
      else if (h.startsWith('время')) cols.time = c;
      else if (h.startsWith('название')) cols.subject = c;
      else if (h.startsWith('преподав')) cols.teacher = c;
      else if (h.startsWith('аудитор')) cols.room = c;
    }

    const rows = [];
    for (let r = headerRow + 1; r <= ws.rowCount; r++) {
      const row = ws.getRow(r);
      const day = dayOfWeek(text(row.getCell(cols.day)));
      if (!day) continue;
      rows.push({ row, day, pair: text(row.getCell(cols.pair)).toUpperCase() });
    }
    // Дневная смена — если в блоке есть «нулевая» пара.
    const shift = rows.some((x) => x.pair === '0') ? 'afternoon' : 'morning';

    for (const { row, day, pair } of rows) {
      const subject = cols.subject ? text(row.getCell(cols.subject)) : '';
      if (!subject || !(pair in PAIR_NO)) continue;
      const range = (cols.time && parseTimeRange(text(row.getCell(cols.time)))) || BELLS[shift][pair];
      if (!range) continue;
      lessons.push({
        group_name: group,
        day_of_week: day,
        pair_no: PAIR_NO[pair],
        start_time: range[0],
        end_time: range[1],
        subject: subject.slice(0, 150),
        teacher: (cols.teacher && text(row.getCell(cols.teacher))) || null,
        room: (cols.room && text(row.getCell(cols.room))) || null,
      });
    }
  });
  return lessons;
}

async function parseFile(file, sheetName) {
  const wb = new ExcelJS.Workbook();
  await wb.xlsx.readFile(file);
  const ws = wb.getWorksheet(sheetName);
  if (!ws) throw new Error(`Лист «${sheetName}» не найден в ${path.basename(file)}`);
  return parseWorksheet(ws);
}

/** Прочитать manifest.json и вернуть все занятия со сроками действия. */
async function parseAll(dir = DATA_DIR) {
  const manifest = JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8'));
  const all = [];
  for (const src of manifest.sources) {
    const lessons = await parseFile(path.join(dir, src.file), src.sheet);
    for (const l of lessons)
      all.push({ ...l, valid_from: src.valid_from, valid_to: src.valid_to, source: src.label });
  }
  return all;
}

/** Полностью перезаписать timetable_lessons. */
async function importAll(db, dir = DATA_DIR) {
  const rows = await parseAll(dir);
  await db.transaction(async (trx) => {
    await trx('timetable_lessons').del();
    for (let i = 0; i < rows.length; i += 500) await trx('timetable_lessons').insert(rows.slice(i, i + 500));
  });
  return rows.length;
}

module.exports = { parseWorksheet, parseFile, parseAll, importAll, parseTimeRange, normGroup, BELLS };
