const { test, describe, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { SmartNationClient } = require('../src/services/smartnationClient');
const { buildSnapshot, fetchIdentity, cleanSubjectName } = require('../src/services/smartnationSync');
const { encrypt, decrypt } = require('../src/utils/secretBox');
const { startFakeSmartNation } = require('./helpers/fakeSmartNation');

describe('SmartNation (подставной портал)', () => {
  let fake;
  before(async () => {
    fake = await startFakeSmartNation();
  });
  after(() => {
    fake.server.closeAllConnections();
    fake.server.close();
  });

  const client = () => new SmartNationClient({ region: 'tko', baseUrl: fake.baseUrl });

  test('неверный пароль → 401', async () => {
    await assert.rejects(client().login('090204550001', 'wrong'), (e) => e.status === 401);
  });

  test('вход по ИИН и группа из профиля', async () => {
    const c = client();
    await c.login('090204550001', 'pw-090204550001');
    assert.deepEqual(await fetchIdentity(c), { group: 'ПО2406', course: 3, fullName: 'Студент 0001' });
  });

  test('снимок: только свои оценки, статистика, текущие и прошлые задания', async () => {
    const c = client();
    await c.login('090204550001', 'pw-090204550001');
    const s = await buildSnapshot(c);

    assert.equal(s.profile.group, 'ПО2406');
    const [subj] = s.subjects;
    assert.equal(subj.name, 'ПМ07-Разработка мобильных приложений');
    assert.deepEqual(subj.grades.map((g) => g.label), ['90', 'Н', '100']); // чужая «10» отброшена
    assert.equal(subj.average, 95);
    assert.equal(subj.absences, 1);
    assert.equal(s.stats.gpa, 95);
    assert.equal(s.stats.excellent_count, 2);

    const current = s.assignments.filter((a) => a.is_current);
    const past = s.assignments.filter((a) => !a.is_current);
    assert.deepEqual(current.map((a) => a.title), ['Практическая 5']);
    assert.deepEqual(past.map((a) => [a.title, a.result]), [['Практическая 1', 95]]);
  });

  test('cleanSubjectName', () => {
    assert.equal(cleanSubjectName('3 курс ПМ07-Разработка мобильных приложений(ПО)'), 'ПМ07-Разработка мобильных приложений');
  });

  test('данные входа шифруются и расшифровываются', () => {
    const enc = encrypt({ login: 'x', password: 'y' });
    assert.ok(!enc.includes('y"'));
    assert.deepEqual(decrypt(enc), { login: 'x', password: 'y' });
  });
});
