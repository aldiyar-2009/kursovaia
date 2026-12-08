const { test, describe } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const path = require('path');
const { extractEventInfo, parsePage, findDate, inferYear } = require('../src/services/eventsScraper');

const POSTED = '2026-10-30T10:00:00+00:00';

describe('Мероприятия из Telegram', () => {
  test('форматы дат: 01.11, «1 ноября», «1 қараша 2026», «Nov 4», «November 1, 2026»', () => {
    assert.deepEqual(findDate('📅 Дата: 01.11'), { d: 1, mo: 11, y: null });
    assert.deepEqual(findDate('🗓️ 5 ноября | 19:00'), { d: 5, mo: 11, y: null });
    assert.deepEqual(findDate('📅 Күні: 1 қараша 2026 жыл'), { d: 1, mo: 11, y: 2026 });
    assert.deepEqual(findDate('📍 Assembly Hall | 📅 Nov 4 | 🕓 16:00'), { d: 4, mo: 11, y: null });
    assert.deepEqual(findDate('📅 Date: November 1, 2026'), { d: 1, mo: 11, y: 2026 });
  });

  test('год без указания — ближайший к дате публикации', () => {
    assert.equal(inferYear(5, 1, '2026-12-28T10:00:00Z'), 2027);
    assert.equal(inferYear(5, 11, '2026-10-30T10:00:00Z'), 2026);
  });

  test('время в формате 12 часов', () => {
    const e = extractEventInfo('SUNDAY OPEN\n📅 Date: October 18, 2026\n🕜 Time: 1:30 PM\n📍 Venue: Atameken Space', [], POSTED);
    assert.equal(e.starts_at, '2026-10-18T08:30:00.000Z'); // 13:30 по Астане (UTC+5)
    assert.equal(e.place, 'Atameken Space');
  });

  test('пост без даты — не мероприятие', () => {
    assert.equal(extractEventInfo('🎙 Новый выпуск подкаста TYF Media', ['https://youtu.be/x'], POSTED), null);
  });

  test('ссылка на регистрацию и место', () => {
    const e = extractEventInfo(
      '🎬 Киноквиз!\n📅 Дата: 01.11\n⏰ Время: 11:00\n📍 Кабинет: С1.1.326\n👉 Ссылка на регистрацию',
      ['https://forms.gle/abc'],
      POSTED
    );
    assert.equal(e.title, 'Киноквиз!');
    assert.equal(e.starts_at, '2026-11-01T06:00:00.000Z');
    assert.equal(e.has_time, true);
    assert.equal(e.place, 'С1.1.326');
    assert.equal(e.link, 'https://forms.gle/abc');
  });

  test('сохранённая страница t.me/s/DSVR_News разбирается', () => {
    const html = fs.readFileSync(path.join(__dirname, 'fixtures', 'tme_dsvr_news.html'), 'utf8');
    const { events, before } = parsePage(html, 'DSVR_News');
    assert.ok(events.length >= 5, `мероприятий: ${events.length}`);
    assert.ok(before);
    const quiz = events.find((e) => /Киноквиз/.test(e.title));
    assert.equal(quiz.place, 'С1.1.326');
    assert.match(quiz.post_url, /^https:\/\/t\.me\/DSVR_News\/\d+$/);
  });
});
