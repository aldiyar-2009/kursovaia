import 'package:flutter_test/flutter_test.dart';
import 'package:studyplan_app/data/models/college_models.dart';
import 'package:studyplan_app/data/models/deadline_model.dart';
import 'package:studyplan_app/data/models/event_model.dart';
import 'package:studyplan_app/data/models/group_models.dart';

void main() {
  group('CollegeLesson', () {
    const lesson = CollegeLesson(
      dayOfWeek: 1,
      pairNo: 1,
      startTime: '08:00',
      endTime: '09:35',
      subject: 'Разработка мобильных приложений',
      validFrom: '2026-10-13',
      validTo: '2026-11-09',
    );

    test('идёт только в свой день недели внутри периода', () {
      expect(lesson.occursOn(DateTime(2026, 10, 26)), true); // понедельник
      expect(lesson.occursOn(DateTime(2026, 10, 27)), false); // вторник
      expect(lesson.occursOn(DateTime(2026, 10, 6)), false); // до начала периода
      expect(lesson.occursOn(DateTime(2026, 11, 16)), false); // после окончания
      expect(lesson.occursOn(DateTime(2026, 11, 9)), true); // последний день включительно
    });
  });

  group('SnSnapshot', () {
    final snapshot = SnSnapshot.fromJson(const {
      'synced_at': '2026-11-01T10:00:00.000Z',
      'profile': {'group': 'ПО2406', 'course': 3},
      'stats': {'gpa': 89.9, 'grades_count': 86, 'excellent_count': 65, 'retakes_count': 0, 'absences': 4},
      'subjects': [
        {
          'id': '1',
          'name': 'ПМ07',
          'average': 91.3,
          'absences': 1,
          'grades': [
            {'date': '2026-10-13', 'value': 90, 'label': '90'},
            {'date': '2026-10-16', 'value': null, 'label': 'Н', 'absent': true},
          ],
        },
      ],
      'assignments': [
        {'id': 'a', 'title': 'Старое', 'subject': 'X', 'expires_at': '2026-10-01T10:00:00Z', 'is_current': false, 'result': 95},
        {'id': 'b', 'title': 'Позже', 'subject': 'X', 'expires_at': '2026-12-20T10:00:00Z', 'is_current': true},
        {'id': 'c', 'title': 'Раньше', 'subject': 'X', 'expires_at': '2026-11-05T10:00:00Z', 'is_current': true},
      ],
    });

    test('профиль, статистика и оценки', () {
      expect(snapshot.group, 'ПО2406');
      expect(snapshot.stats.gpa, 89.9);
      expect(snapshot.subjects.single.grades[1].absent, true);
    });

    test('текущие задания отсортированы по сроку, прошлые отдельно', () {
      expect(snapshot.currentAssignments.map((a) => a.title), ['Раньше', 'Позже']);
      expect(snapshot.pastAssignments.single.result, 95);
    });
  });

  test('EventModel: событие без времени попадает в план до конца дня', () {
    final e = EventModel.fromJson({
      'id': 7,
      'source': 'DSVR_News',
      'title': 'Турнир',
      'starts_at': DateTime(2026, 11, 5).toUtc().toIso8601String(),
      'has_time': false,
    });
    expect(e.planDate, DateTime(2026, 11, 5, 23, 59));
  });

  test('GroupMessage с ДЗ', () {
    final m = GroupMessage.fromJson(const {
      'id': 1,
      'kind': 'homework',
      'body': 'Анна добавил(а) домашнее задание «Лаба 3»',
      'author_name': 'Анна',
      'is_mine': false,
      'created_at': '2026-11-01T10:00:00Z',
      'homework': {'id': 'hw-1', 'title': 'Лаба 3', 'due_date': '2026-11-05T18:00:00Z', 'is_deleted': false},
    });
    expect(m.isHomework, true);
    expect(m.homework!.title, 'Лаба 3');
    expect(m.homework!.authorName, 'Анна');
  });

  test('GroupMaterial: размер файла по-русски', () {
    GroupMaterial mat(int size) =>
        GroupMaterial(id: '1', fileName: 'f', size: size, authorName: 'A', createdAt: DateTime(2026));
    expect(mat(4404019).sizeLabel, '4,2 МБ');
    expect(mat(2048).sizeLabel, '2 КБ');
  });

  test('DeadlineModel: категория и источник в sync JSON', () {
    final d = DeadlineModel(
      id: 'd1',
      userId: 'u1',
      title: 'Лаба 3',
      dueDate: DateTime.utc(2026, 11, 5),
      category: DeadlineCategory.homework,
      sourceHomeworkId: 'hw-1',
      updatedAt: DateTime.utc(2026, 11, 1),
    );
    final json = d.toSyncJson();
    expect(json['category'], 'homework');
    expect(json['source_homework_id'], 'hw-1');
    expect(json.containsKey('is_group'), false);
    expect(DeadlineModel.fromMap(d.toMap()).category, DeadlineCategory.homework);
    expect(DeadlineCategory.label(DeadlineCategory.course), 'Курсы');
  });
}
