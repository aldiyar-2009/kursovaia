// StudyPlan screens (light theme, 390 x 844) described with dsl.js.
// Sizes and paddings come from mobile/lib (app_theme.dart, core/widgets/ui,
// feature widgets) and were checked against the app's screenshots.

// ── Shared pieces ─────────────────────────────────────────────────────────
function screen(name, kids, opts) {
  opts = opts || {};
  return V({ name: name, w: 390, h: 844, fill: opts.fill || 'background', clip: true, main: opts.main, cross: opts.cross }, kids);
}
function body(kids, props) {
  var p = { name: 'Content', w: 'fill', h: 'fill', clip: true };
  for (var k in props || {}) p[k] = props[k];
  return V(p, kids);
}
/** Account banner: guest (with buttons) or demo. */
function banner(title, message, buttons) {
  var text = V({ name: 'Text', w: buttons ? 'fill' : 'fill' }, [T(title, 'labelL'), T(message, 'bodyS', 'textSecondary', { w: 'fill' })]);
  var kids = [text, SP(4)];
  if (buttons) {
    kids = [V({ w: 'fill', gap: 4 }, [text, H({ name: 'Actions', cross: 'center' }, [
      H({ name: 'Button / Text', h: 40, p: [0, 12], cross: 'center' }, [T(buttons[0], 'labelM', 'textPrimary')]),
      V({ name: 'Button / Filled small', p: [6, 0] }, [H({ name: 'Button', h: 28, p: [0, 12], cross: 'center', r: 8, fill: 'primary' }, [T(buttons[1], 'labelM', 'onPrimary')])]),
    ])])];
  }
  return V({ name: 'Account banner', comp: buttons ? 'Account banner / Guest' : 'Account banner / Demo', w: 'fill', fill: 'warningMuted', stroke: 'border', sides: 'b', p: [8, 8, 8, 16] }, kids);
}
/** 56 px app bar: optional back arrow, title, actions. */
function appBar(title, opts) {
  opts = opts || {};
  var kids = [];
  if (opts.back) kids.push(SP(1, 4), H({ name: 'Back', w: 48, h: 48, main: 'center', cross: 'center' }, [I('filled/arrow_back', 24)]), SP(1, 20));
  else kids.push(SP(1, 16));
  if (title) kids.push(typeof title === 'string' ? T(title, 'titleM', 'textPrimary', { w: 'fill', lines: 1 }) : title);
  else kids.push(GROW());
  (opts.actions || []).forEach(function (a) { kids.push(H({ name: 'Action', w: 48, h: 48, main: 'center', cross: 'center' }, [I(a, 24)])); });
  kids.push(SP(1, opts.actions && opts.actions.length ? 4 : 16));
  return H({ name: 'App bar', w: 'fill', h: 56, cross: 'center', fill: opts.fill }, kids);
}
function divider(indent) {
  return H({ name: 'Divider', w: 'fill', p: [0, 0, 0, indent == null ? 16 : indent] }, [R('fill', 1, 'border')]);
}
/** Bordered surface with rows separated by inset dividers. */
function group(rows, indent, props) {
  var kids = [];
  rows.forEach(function (r, i) { if (i) kids.push(divider(indent)); kids.push(r); });
  var p = { name: 'List group', w: 'fill', fill: 'surface', stroke: 'border', r: 8, clip: true };
  for (var k in props || {}) p[k] = props[k];
  return V(p, kids);
}
function chevron() { return I('filled/chevron_right', 20, 'textTertiary'); }
/** ListRow: 56 / 64 min height, 16 px sides, 10 px vertical. */
function row(title, subtitle, opts) {
  opts = opts || {};
  var kids = [];
  if (opts.icon) { kids.push(I(opts.icon, 22, 'textSecondary')); }
  var col = [T(title, 'bodyM', opts.titleColor || 'textPrimary', { w: 'fill', lines: 2 })];
  if (subtitle) { col.push(SP(2)); col.push(T(subtitle, 'bodyS', 'textSecondary', { w: 'fill', lines: 2 })); }
  kids.push(V({ name: 'Text', w: 'fill' }, col));
  if (opts.trailing) kids.push(opts.trailing);
  return H({ name: 'List row', comp: 'List row', w: 'fill', p: [10, 16], gap: 12, cross: 'center', minH: subtitle ? 64 : 56 }, kids);
}
function sectionHeader(title, link, side) {
  var kids = [T(title, 'labelM', 'textSecondary', { w: 'fill' })];
  if (link) kids.push(H({ name: 'Section link', h: 24, p: [0, 8], cross: 'center' }, [T(link, 'labelM', 'accent')]));
  return H({ name: 'Section header', w: 'fill', p: [24, side || 0, 8, side || 0], cross: 'center' }, kids);
}
function statusLabel(text, tone) {
  var map = { neutral: ['textSecondary', 'surfaceMuted'], success: ['success', 'successMuted'], warning: ['warning', 'warningMuted'], danger: ['danger', 'dangerMuted'] };
  var c = map[tone || 'neutral'];
  return H({ name: 'Status label', comp: 'Status label / ' + (tone || 'neutral'), p: [2, 6], r: 4, fill: c[1] }, [T(text, 'labelS', c[0])]);
}
/** Buttons are 44 px tall inside a 48 px tap target. */
function filledButton(label) {
  return V({ name: 'Button / Primary', comp: 'Button / Primary', w: 'fill', p: [2, 0] }, [H({ name: 'Button', w: 'fill', h: 44, main: 'center', cross: 'center', r: 8, fill: 'primary', p: [0, 16] }, [T(label, 'labelL', 'onPrimary')])]);
}
function outlinedButton(label) {
  return V({ name: 'Button / Outlined', comp: 'Button / Outlined', w: 'fill', p: [2, 0] }, [H({ name: 'Button', w: 'fill', h: 44, main: 'center', cross: 'center', r: 8, stroke: 'border', p: [0, 16] }, [T(label, 'labelL', 'textPrimary')])]);
}
function textButton(label, color, hug) {
  return V({ name: 'Button / Text', comp: 'Button / Text', w: hug ? undefined : 'fill', p: [2, 0], cross: 'center' }, [H({ name: 'Button', w: hug ? undefined : 'fill', h: 44, main: 'center', cross: 'center', r: 8, p: [0, 12] }, [T(label, 'labelL', color || 'accent')])]);
}
function textField(label, suffixIcon) {
  var field = H({ name: 'Field', w: 'fill', h: 48, r: 8, fill: 'surface', stroke: 'border', cross: 'center', p: [0, 0, 0, 12] }, [GROW()].concat(suffixIcon ? [H({ w: 48, h: 48, main: 'center', cross: 'center' }, [I(suffixIcon, 20, 'textTertiary')])] : []));
  return V({ name: 'Text field', comp: suffixIcon ? 'Text field / Password' : 'Text field', w: 'fill', gap: 6 }, [T(label, 'labelM', 'textSecondary'), field]);
}
/** SegmentedToggle (expand): muted track, raised selected segment. */
function segmented(labels, selected, height) {
  var segs = labels.map(function (l, i) {
    var on = i === selected;
    return H({ name: 'Segment', w: 'fill', h: 'fill', main: 'center', cross: 'center', r: 6, fill: on ? 'surface' : null, stroke: on ? 'border' : null, p: [0, 4] }, [T(l, on ? 'labelMs' : 'labelM', on ? 'textPrimary' : 'textSecondary')]);
  });
  return H({ name: 'Segmented toggle', comp: 'Segmented toggle', w: 'fill', h: height || 36, p: 2, r: 8, fill: 'surfaceMuted' }, segs);
}
function chips(labels, selected) {
  var kids = labels.map(function (l, i) {
    var on = i === selected;
    return H({ name: 'Filter chip', comp: on ? 'Filter chip / Selected' : 'Filter chip / Default', h: 32, p: [0, 12], cross: 'center', r: 8, fill: on ? 'primary' : 'surface', stroke: on ? 'primary' : 'border' }, [T(l, on ? 'labelMs' : 'labelM', on ? 'onPrimary' : 'textPrimary')]);
  });
  return V({ name: 'Filters', w: 'fill', stroke: 'border', sides: 'b' }, [H({ name: 'Chips', w: 'fill', gap: 8, p: [8, 16], clip: true }, kids)]);
}
var NAV = [['outlined/home', 'Главная'], ['outlined/calendar_today', 'Расписание'], ['filled/check_circle_outline', 'Задания'], ['outlined/school', 'Оценки'], ['filled/more_horiz', 'Ещё']];
function bottomNav(active) {
  var tabs = NAV.map(function (t, i) {
    var on = i === active;
    return V({ name: 'Tab', w: 'fill', h: 64, cross: 'center', p: [6, 0, 0, 0], gap: 4 }, [
      H({ name: on ? 'Indicator' : 'Icon', w: 64, h: 32, r: 8, fill: on ? 'surfaceMuted' : null, main: 'center', cross: 'center' }, [I(t[0], 24, on ? 'textPrimary' : 'textTertiary')]),
      T(t[1], on ? 'labelSs' : 'labelS', on ? 'textPrimary' : 'textTertiary'),
    ]);
  });
  return H({ name: 'Navigation bar', comp: 'Navigation bar / ' + NAV[active][1], w: 'fill', h: 65, fill: 'surface', stroke: 'border', sides: 't' }, tabs);
}
var DEMO = ['Демо-режим', 'Данные примерные: их можно удалить в профиле или добавить свои.'];

// ── Screens ───────────────────────────────────────────────────────────────
var SCREENS = [];

SCREENS.push({ id: '01', ref: '01_edition', root: screen('01 Выбор учебного заведения', [
  V({ name: 'Column', w: 358, p: [32, 0] }, [
    T('StudyPlan', 'titleL'), SP(4),
    T('Расписание, задания и оценки в одном месте', 'bodyM', 'textSecondary', { w: 'fill' }), SP(32),
    T('Где вы учитесь?', 'titleS'), SP(12),
    group([
      row('Студент университета', 'LMS AITU: курсы, оценки, кредиты и GPA', { icon: 'outlined/account_balance', trailing: chevron() }),
      row('Студент колледжа', 'SmartNation: оценки, задания и расписание группы', { icon: 'outlined/school', trailing: chevron() }),
    ]), SP(24),
    V({ w: 'fill', cross: 'center' }, [textButton('Настройки сервера', 'textSecondary', true)]),
  ]),
], { main: 'center', cross: 'center' }) });

function authScreen(id, ref, name, college) {
  var kids = [
    T(college ? 'Вход через SmartNation' : 'Студент университета', 'titleL'), SP(4),
    T(college ? 'Логин и пароль от college.smartnation.kz' : 'Расписание, задания и оценки в одном месте', 'bodyM', 'textSecondary', { w: 'fill' }), SP(32),
  ];
  if (!college) kids.push(segmented(['Вход', 'Регистрация'], 0, 44), SP(24));
  kids.push(textField(college ? 'ИИН или логин' : 'Email'), SP(16), textField('Пароль', 'outlined/visibility'), SP(24), filledButton('Войти'));
  if (college) kids.push(SP(8), T('Пароль хранится на сервере StudyPlan в зашифрованном виде: так оценки обновляются без повторного входа.', 'bodyS', 'textSecondary', { w: 'fill' }));
  kids.push(SP(16), outlinedButton('Попробовать демо-режим'), SP(6),
    T(college ? 'Готовый аккаунт колледжа с оценками, заданиями и расписанием' : 'Готовый аккаунт с примерами расписания, оценок и файлов', 'bodyS', 'textSecondary', { w: 'fill', ta: 'center' }), SP(8),
    textButton('Продолжить без входа'), textButton(college ? 'Я студент университета' : 'Я студент колледжа'), SP(8),
    V({ w: 'fill', cross: 'center' }, [textButton('Настройки сервера', 'textSecondary', true)]));
  return { id: id, ref: ref, root: screen(name, [
    appBar(null, { back: true }),
    body([V({ name: 'Column', w: 358, p: [32, 0] }, kids)], { main: 'center', cross: 'center' }),
  ]) };
}
SCREENS.push(authScreen('02', '02_auth_university', '02 Вход — университет', false));
SCREENS.push(authScreen('03', '03_auth_college', '03 Вход — SmartNation', true));

function dateTitle() {
  return H({ name: 'App bar', w: 'fill', h: 56, cross: 'center', p: [0, 16] }, [V({ w: 'fill', gap: 2 }, [T('Вторник, 3 ноября', 'titleM'), T('Чётная неделя', 'labelM', 'textSecondary')])]);
}
function deadlineRow(title, label, subject, due, dueColor) {
  var meta = [];
  if (label) meta.push(statusLabel(label));
  if (subject) meta.push(T(subject, 'bodyS', 'textSecondary', { w: 'fill', lines: 1 }));
  var col = [T(title, 'bodyM', 'textPrimary', { w: 'fill', lines: 2 })];
  if (meta.length) col.push(SP(4), H({ name: 'Meta', w: 'fill', gap: 8, cross: 'center' }, meta));
  return H({ name: 'Deadline row', w: 'fill', p: [10, 16], gap: 12, cross: 'center', minH: meta.length ? 64 : 56 }, [V({ w: 'fill' }, col), T(due, 'bodyS', dueColor || 'textSecondary')]);
}
function announcement() {
  return V({ name: 'Announcement row', w: 'fill', p: [12, 16], gap: 4 }, [
    H({ w: 'fill', gap: 12 }, [T('Неделя рубежного контроля', 'titleS', 'textPrimary', { w: 'fill', lines: 1 }), T('3 нояб.', 'labelS', 'textTertiary')]),
    T('С 10 ноября проходит Endterm. Проверьте расписание и дедлайны в приложении.', 'bodyM', 'textSecondary', { w: 'fill', lines: 2 }),
  ]);
}
SCREENS.push({ id: '05', ref: '05_home', root: screen('05 Главная', [
  banner(DEMO[0], DEMO[1]),
  dateTitle(),
  body([V({ name: 'List', w: 'fill', p: [0, 16] }, [
    SP(8),
    V({ name: 'Now block', w: 'fill', fill: 'surfaceMuted', r: 8, p: [14, 16, 16, 16] }, [
      H({ w: 'fill' }, [T('Сейчас', 'labelM', 'textSecondary', { w: 'fill' }), T('ещё 25 мин', 'labelM', 'textSecondary')]), SP(10),
      T('Web Technologies', 'titleL', 'textPrimary', { w: 'fill' }), SP(6),
      H({ gap: 12, cross: 'center' }, [T('10:00–11:20', 'bodyMm'), T('Лекция, C1.3.402', 'bodyM', 'textSecondary')]), SP(14),
      H({ name: 'Progress', w: 'fill', h: 2, r: 1, fill: 'border', clip: true }, [R(228, 2, 'textPrimary')]),
    ]),
    sectionHeader('Ещё сегодня'),
    group([H({ name: 'Lesson row', w: 'fill', p: [12, 16], minH: 64 }, [
      V({ w: 60 }, [T('11:30', 'bodyMm'), T('12:50', 'bodyS', 'textTertiary')]),
      V({ w: 'fill' }, [T('Professional English', 'bodyM', 'textPrimary', { w: 'fill' }), SP(2), T('Практика, C1.2.118', 'bodyS', 'textSecondary', { w: 'fill' })]),
    ])], 76),
    sectionHeader('Объявления', 'Все'),
    group([announcement()]),
    sectionHeader('Дедлайны', 'Все задания'),
    group([
      deadlineRow('Assignment 3: BLoC is due', 'LMS', 'Mobile Application Development', 'Завтра, 10:55'),
      deadlineRow('Lab 5: transactions', null, 'Databases', 'чт, 5 нояб.'),
      deadlineRow('Quiz 4: normal forms', 'LMS', 'Databases', 'пт, 6 нояб.'),
      deadlineRow('Group project: REST API documentation', 'Группа', 'Web Technologies', 'сб, 7 нояб.'),
    ]),
  ])]),
  bottomNav(0),
]) });
