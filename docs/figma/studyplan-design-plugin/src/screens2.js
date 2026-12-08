// Screens 04, 06–13 (see screens.js for shared pieces).

function eventRow(day, mon, title, details, inPlan) {
  return H({ name: 'Event row', comp: 'Event row', w: 'fill', p: [10, 12, 10, 16], gap: 0, cross: 'center' }, [
    V({ name: 'Date', w: 44, p: [6, 0], r: 8, fill: 'surfaceMuted', cross: 'center' }, [T(day, 'titleS'), T(mon, 'labelS', 'textSecondary')]),
    SP(1, 12),
    V({ w: 'fill' }, details ? [T(title, 'bodyMm', 'textPrimary', { w: 'fill', lines: 2 }), SP(2), T(details, 'bodyS', 'textSecondary', { w: 'fill', lines: 1 })] : [T(title, 'bodyMm', 'textPrimary', { w: 'fill', lines: 2 })]),
    SP(1, 8),
    inPlan ? statusLabel('В плане', 'success') : H({ name: 'Add to plan', w: 48, h: 48, main: 'center', cross: 'center' }, [I('outlined/add_task', 20)]),
  ]);
}
var EVENTS = [
  ['4', 'нояб.', 'One Stage. Four Bands. One Winner.', '16:00 · Assembly Hall'],
  ['4', 'нояб.', 'Intellectual Games: one night, one winning team!', '18:30 · Atameken Space'],
  ['5', 'нояб.', '«Қазақконцерт» приглашает на концерт группы Saz&Soul.', '19:00 · «Қазақконцерт»'],
  ['8', 'нояб.', 'ДОЛГОЖДАННАЯ ПРОГРАММА ВОЗВРАЩАЕТСЯ!', '19:00 · Астана, Qazaqconcert · 8 ноября'],
  ['9', 'нояб.', 'AITU WINTER CARE', '09:00 · Коворкинг, 1-қабат'],
  ['1', 'март', 'Құрметті Astana IT University студенттері мен қызметкерлері!', ''],
];

SCREENS.push({ id: '04', ref: '04_home_guest', root: screen('04 Главная — гостевой режим', [
  banner('Вы не вошли в аккаунт', 'Войдите или откройте демо-режим, чтобы данные сохранялись на сервере.', ['Демо-режим', 'Войти']),
  dateTitle(),
  body([V({ name: 'List', w: 'fill', p: [0, 16] }, [
    sectionHeader('Объявления', 'Все'),
    group([announcement()]),
    sectionHeader('События', 'Все события'),
    group(EVENTS.slice(0, 3).map(function (e) { return eventRow(e[0], e[1], e[2], e[3]); })),
    V({ name: 'First steps', w: 'fill', p: [32, 0, 12, 0], gap: 4 }, [T('С чего начать', 'titleM'), T('Здесь появятся следующая пара, ближайшие дедлайны и последние оценки.', 'bodyM', 'textSecondary', { w: 'fill' })]),
    group([
      row('Добавить расписание', 'Пары по дням недели, с чётными и нечётными неделями', { icon: 'filled/radio_button_unchecked', trailing: chevron() }),
      row('Добавить оценки', 'Введите баллы по предметам вручную', { icon: 'filled/radio_button_unchecked', trailing: chevron() }),
    ]),
  ])]),
  bottomNav(0),
]) });

function dayCell(label, num, selected, today, busy) {
  var numColor = selected ? 'onPrimary' : today ? 'accent' : 'textPrimary';
  return H({ name: 'Day', w: 'fill', p: [0, 2] }, [V({ name: selected ? 'Day / Selected' : 'Day', w: 'fill', h: 60, r: 8, fill: selected ? 'primary' : null, main: 'center', cross: 'center' }, [
    T(label, 'labelS', selected ? 'onPrimary' : 'textTertiary'), SP(2),
    T(num, selected || today ? 'titleS' : 'labelL', numColor), SP(4),
    R(4, 4, busy ? (selected ? 'onPrimary' : 'textTertiary') : null, { round: true }),
  ])]);
}
function scheduleRow(start, end, title, details) {
  return H({ name: 'Lesson row', w: 'fill', p: [10, 16], gap: 12, cross: 'center', minH: 60 }, [
    V({ w: 52 }, [T(start, 'bodyMm'), T(end, 'bodyS', 'textTertiary')]),
    V({ w: 'fill' }, [T(title, 'bodyMm', 'textPrimary', { w: 'fill', lines: 2 }), SP(2), T(details, 'bodyS', 'textSecondary', { w: 'fill', lines: 2 })]),
  ]);
}
SCREENS.push({ id: '06', ref: '06_schedule', root: screen('06 Расписание', [
  banner(DEMO[0], DEMO[1]),
  appBar('Расписание', { actions: ['filled/add', 'filled/more_vert'] }),
  body([
    V({ w: 'fill', p: [0, 16, 8, 16] }, [segmented(['Пары', 'Календарь'], 0)]),
    H({ name: 'Week header', w: 'fill', p: [8, 4, 4, 16], cross: 'center' }, [
      V({ w: 'fill', gap: 2 }, [T('10 неделя · чётная', 'titleM'), T('2 ноября – 8 ноября', 'bodyS', 'textSecondary')]),
      H({ w: 40, h: 40, main: 'center', cross: 'center' }, [I('filled/chevron_left', 24)]),
      H({ w: 40, h: 40, main: 'center', cross: 'center' }, [I('filled/chevron_right', 24)]),
    ]),
    H({ name: 'Week strip', w: 'fill', p: [4, 14] }, [
      dayCell('Пн', '2', false, false, true), dayCell('Вт', '3', true, true, true), dayCell('Ср', '4', false, false, true),
      dayCell('Чт', '5', false, false, true), dayCell('Пт', '6', false, false, true), dayCell('Сб', '7', false, false, false), dayCell('Вс', '8', false, false, false),
    ]),
    V({ name: 'Day', w: 'fill', p: [16, 16, 24, 16] }, [
      V({ w: 'fill', p: [0, 0, 8, 0] }, [T('Вторник, 3 ноября', 'labelM', 'textSecondary')]),
      group([
        scheduleRow('10:00', '11:20', 'Web Technologies', 'Лекция, C1.3.402, Tanzharbaeva M.A.'),
        scheduleRow('11:30', '12:50', 'Professional English', 'Практика, C1.2.118, Language Centre'),
      ], 80),
    ]),
  ]),
  bottomNav(1),
]) });

function dot(color) { return R(6, 6, color, { round: true }); }
function taskRow(title, meta) {
  return H({ name: 'Task row', w: 'fill', p: [6, 16, 6, 4], minH: 56 }, [
    H({ name: 'Check', w: 44, h: 44, main: 'center', cross: 'center' }, [R(20, 20, null, { round: true, stroke: 'textTertiary', sw: 1.5 })]),
    V({ w: 'fill', p: [6, 0] }, [T(title, 'bodyM', 'textPrimary', { w: 'fill', lines: 2 }), SP(4), H({ name: 'Meta', w: 'fill', wrap: true, gap: 10, rowGap: 4, cross: 'center' }, meta)]),
  ]);
}
function bucket(title, count) {
  return H({ name: 'Section header', w: 'fill', p: [24, 0, 8, 0] }, [T(title, 'labelM', 'textSecondary', { w: 'fill' }), T(count, 'labelM', 'textSecondary')]);
}
SCREENS.push({ id: '07', ref: '07_tasks', root: screen('07 Задания', [
  banner(DEMO[0], DEMO[1]),
  appBar('Задания', { actions: ['filled/add'] }),
  chips(['Все', 'Мои', 'Группа', 'LMS', 'Выполненные'], 0),
  body([V({ name: 'List', w: 'fill', p: [0, 16] }, [
    bucket('Просрочено', '1'),
    group([taskRow('Essay "Technology in education"', [dot('warning'), T('Вчера, 10:55', 'bodyS', 'danger'), T('Professional English', 'bodyS', 'textSecondary')])], 48),
    bucket('На неделе', '6'),
    group([
      taskRow('Assignment 3: BLoC is due', [T('Завтра, 10:55', 'bodyS', 'textSecondary'), T('Mobile Application Development', 'bodyS', 'textSecondary'), statusLabel('LMS')]),
      taskRow('Lab 5: transactions', [dot('danger'), T('чт, 5 нояб.', 'bodyS', 'textSecondary'), T('Databases', 'bodyS', 'textSecondary')]),
      taskRow('Quiz 4: normal forms', [T('пт, 6 нояб.', 'bodyS', 'textSecondary'), T('Databases', 'bodyS', 'textSecondary'), statusLabel('LMS')]),
      taskRow('Group project: REST API documentation', [dot('warning'), T('сб, 7 нояб.', 'bodyS', 'textSecondary'), T('Web Technologies', 'bodyS', 'textSecondary'), statusLabel('Группа')]),
      taskRow('Course project: StudyPlan defence', [dot('danger'), T('вс, 8 нояб.', 'bodyS', 'textSecondary'), T('Mobile Application Development', 'bodyS', 'textSecondary'), T('2 из 4', 'bodyS', 'textSecondary')]),
      taskRow('Assignment 2: Express API is due', [T('вс, 8 нояб.', 'bodyS', 'textSecondary'), T('Web Technologies', 'bodyS', 'textSecondary'), statusLabel('LMS')]),
    ], 48),
  ])]),
  bottomNav(2),
]) });

function statCell(label, value, opts) {
  opts = opts || {};
  var kids = [T(label, 'labelS', 'textSecondary', { w: 'fill' }), SP(4)];
  if (opts.status) kids.push(V({ p: [4, 0, 0, 0] }, [statusLabel(value, opts.status)]));
  else kids.push(T(value, 'titleL'));
  return V({ name: 'Stat', w: 'fill', p: [12, 8, 12, 12] }, kids);
}
function statStrip(cells) {
  var kids = [];
  cells.forEach(function (c, i) { if (i) kids.push(R(1, 'fill', 'border', { name: 'Vertical divider' })); kids.push(c); });
  return H({ name: 'Stat strip', w: 'fill', fill: 'surface', stroke: 'border', r: 8 }, kids);
}
function courseRow(title, status, tone, score, sub) {
  return H({ name: 'Course row', comp: 'Course row', w: 'fill', p: [10, 12, 10, 16], cross: 'center' }, [
    V({ w: 'fill' }, [T(title, 'bodyM', 'textPrimary', { w: 'fill', lines: 2 }), SP(4), H({ gap: 8, cross: 'center' }, [statusLabel(status, tone), T('5 кредитов', 'bodyS', 'textSecondary')])]),
    SP(1, 12),
    V({ cross: 'end' }, [T(score, 'titleS'), SP(2), T(sub, 'bodyS', 'textSecondary')]),
    SP(1, 4), chevron(),
  ]);
}
SCREENS.push({ id: '08', ref: '08_grades', root: screen('08 Оценки', [
  banner(DEMO[0], DEMO[1]),
  appBar('Оценки', { actions: ['outlined/insights', 'filled/add'] }),
  body([V({ name: 'List', w: 'fill', p: [8, 16, 32, 16] }, [
    statStrip([statCell('Средний балл', '87.7'), statCell('GPA семестра', '3.33'), statCell('Стипендия', 'Обычная', { status: 'success' })]),
    V({ w: 'fill', p: [8, 12, 0, 12] }, [T('Последний импорт: 3 нояб. 2026 г. 10:55', 'bodyS', 'textSecondary', { w: 'fill' })]),
    sectionHeader('Текущий семестр', null, 16),
    group([
      courseRow('Databases', 'Идёт', 'neutral', '81.0', 'допуск'),
      courseRow('History of Kazakhstan', 'Сдано', 'success', '87.7', 'B+'),
      courseRow('Mobile Application Development', 'Идёт', 'neutral', '90.0', 'допуск'),
      courseRow('Professional English', 'Идёт', 'neutral', '67.0', 'допуск'),
      courseRow('Web Technologies', 'Идёт', 'neutral', '93.0', 'допуск'),
    ]),
  ])]),
  bottomNav(3),
]) });

function chartCard(title, subtitle, kids) {
  var head = [T(title, 'titleS')];
  if (subtitle) head.push(SP(2), T(subtitle, 'bodyS', 'textSecondary', { w: 'fill' }));
  return V({ name: 'Chart card', w: 'fill', p: 16, fill: 'surface', stroke: 'border', r: 8 }, head.concat([SP(12)]).concat(kids));
}
function barRow(label, value, frac, color) {
  return H({ name: 'Bar', w: 'fill', p: [5.5, 0], cross: 'center' }, [
    T(label, 'bodyS', 'textSecondary', { w: 120, lines: 1 }), SP(1, 8),
    H({ name: 'Track', w: 'fill', h: 8, r: 4, fill: 'surfaceMuted', clip: true }, [R(Math.round(124 * frac), 8, color || 'accent', { r: 4 })]),
    SP(1, 8), T(value, 'labelM', 'textPrimary', { w: 40, ta: 'right' }),
  ]);
}
function column(value, label, h, color) {
  return V({ name: 'Column', w: 'fill', p: [0, 4], cross: 'center', main: 'end', h: 'fill' }, [T(value, 'labelS', 'textSecondary'), SP(4), R('fill', h, color || 'accent', { r: 4 }), SP(4), T(label, 'labelS', 'textSecondary')]);
}
SCREENS.push({ id: '09', ref: '09_analytics', root: screen('09 Аналитика оценок', [
  appBar('Аналитика оценок', { back: true }),
  body([V({ name: 'List', w: 'fill', p: [0, 16], gap: 0 }, [
    segmented(['Текущий семестр', 'Все курсы'], 0), SP(16),
    statStrip([statCell('Средний балл', '87.7'), statCell('GPA семестра', '3.33'), statCell('Кредиты сданы', '5/25')]), SP(16),
    chartCard('Средний балл по этапам', 'После Midterm баллы снизились на 0.6', [
      barRow('Midterm', '84.0', 0.84), barRow('Endterm', '83.4', 0.834), barRow('Финальный экзамен', '88.0', 0.88),
    ]), SP(16),
    chartCard('Итог по курсам', null, [barRow('History of Kazakhstan', '87.7', 0.877, 'success')]), SP(16),
    chartCard('Буквенные оценки', null, [H({ name: 'Column chart', w: 'fill', h: 120 }, [column('1', 'B+', 80)])]),
    sectionHeader('Сколько нужно на финале', null, 16),
    V({ w: 'fill', p: [0, 16, 8, 16] }, [T('Балл финального экзамена, чтобы итог стал 50, 80 или 90', 'bodyS', 'textSecondary', { w: 'fill' })]),
    group([row('Databases', '50: 4   80: 79   90: недостижимо'), row('Mobile Application Development', '50: 0   80: 74   90: 99')]),
  ])]),
]) });

SCREENS.push({ id: '10', ref: '10_more', root: screen('10 Ещё', [
  banner(DEMO[0], DEMO[1]),
  appBar('Ещё'),
  body([V({ name: 'List', w: 'fill', p: [0, 16] }, [
    H({ name: 'Sync', w: 'fill', h: 56, cross: 'center' }, [V({ w: 'fill' }, [T('Синхронизация', 'labelM', 'textPrimary'), T('Синхронизировано в 10:55', 'bodyS', 'textSecondary')]), H({ name: 'Button / Text small', h: 48, p: [0, 8], cross: 'center' }, [T('Синхронизировать', 'labelM', 'textPrimary')])]),
    SP(8),
    group([row('Профиль и настройки', 'Demo Student', { trailing: chevron() })]), SP(16),
    group([
      row('Группа', 'Demo group', { trailing: chevron() }), row('Материалы', null, { trailing: chevron() }),
      row('Импорт из LMS', 'Доступно в приложении для Android, iOS и Windows'),
      row('События', null, { trailing: chevron() }), row('Объявления', null, { trailing: chevron() }), row('Карта AITU', null, { trailing: chevron() }),
    ]),
  ])]),
  bottomNav(4),
]) });

SCREENS.push({ id: '11', ref: '11_events', root: screen('11 События', [
  appBar('События', { back: true, actions: ['filled/refresh'] }),
  body([V({ name: 'List', w: 'fill', p: [0, 16] }, [
    segmented(['Скоро', 'Прошедшие'], 0), SP(16),
    group(EVENTS.map(function (e) { return eventRow(e[0], e[1], e[2], e[3]); })),
  ])]),
]) });

SCREENS.push({ id: '12', ref: '12_college_grades', root: screen('12 Оценки — колледж', [
  banner(DEMO[0], DEMO[1]),
  appBar('Оценки', { actions: ['outlined/sync'] }),
  body([V({ name: 'List', w: 'fill', p: [8, 16, 32, 16] }, [
    T('ПО2501 · 2 курс · Разработчик программного обеспечения', 'bodyS', 'textSecondary', { w: 'fill' }), SP(12),
    statStrip([statCell('Средний балл', '80.9'), statCell('Оценок 90+', '7'), statCell('Ниже 50', '1'), statCell('Пропуски', '2')]),
    V({ w: 'fill', p: [8, 12, 0, 12] }, [T('Обновлено 3 нояб. 2026 г. 10:56', 'bodyS', 'textSecondary', { w: 'fill' })]),
    sectionHeader('Под угрозой', null, 16),
    group([row('Составление алгоритма и создание блок-схемы на основе спецификации программного обеспечения', 'Средний балл ниже 70', { trailing: statusLabel('58.4', 'warning') })]), SP(16),
    chartCard('Средний балл по месяцам', 'За последний месяц −0.1', [H({ name: 'Column chart', w: 'fill', h: 160 }, [column('80', 'сент.', 96, 'success'), column('80', 'окт.', 96, 'success')])]), SP(16),
    chartCard('Распределение оценок', '23 оценки', []),
  ])]),
  bottomNav(3),
]) });

function collegeTask(title, sub, status, tone) {
  return H({ name: 'Assignment row', w: 'fill', p: [10, 16], gap: 12, cross: 'center' }, [
    V({ w: 'fill' }, [T(title, 'bodyM', 'textPrimary', { w: 'fill', lines: 2 }), SP(2), T(sub, 'bodyS', 'textSecondary', { w: 'fill', lines: 2 })]),
    statusLabel(status, tone),
  ]);
}
SCREENS.push({ id: '13', ref: '13_college_tasks', root: screen('13 Задания — колледж', [
  banner(DEMO[0], DEMO[1]),
  appBar('Задания', { actions: ['filled/add'] }),
  chips(['Все', 'Мои', 'Группа', 'Колледж', 'Выполненные'], 3),
  body([V({ name: 'List', w: 'fill', p: [12, 16] }, [
    segmented(['Текущие (3)', 'Прошлые (3)'], 0), SP(16),
    group([
      collegeTask('Прототип мобильного приложения', 'Графика и проектирование · чт, 5 нояб.', 'На проверке', 'neutral'),
      collegeTask('Практическая работа 7: резервное копирование', 'Администрирование баз данных · пт, 6 нояб.', 'В ожидании', 'warning'),
      collegeTask('Блок-схема алгоритма сортировки', 'Составление алгоритма и создание блок-схемы на основе спецификации', 'В ожидании', 'warning'),
    ]),
  ])]),
  bottomNav(2),
]) });
