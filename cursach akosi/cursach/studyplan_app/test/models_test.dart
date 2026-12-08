import 'package:flutter_test/flutter_test.dart';
import 'package:studyplan_app/data/models/user_model.dart';
import 'package:studyplan_app/data/models/group_model.dart';
import 'package:studyplan_app/data/models/subject_model.dart';
import 'package:studyplan_app/data/models/lesson_model.dart';
import 'package:studyplan_app/data/models/deadline_model.dart';
import 'package:studyplan_app/data/models/attachment_model.dart';

void main() {
  group('UserModel Tests', () {
    test('ролей больше нет: студент SmartNation с группой колледжа', () {
      final now = DateTime.now();
      final user = UserModel(
        id: 'u-123',
        login: '090204551677',
        snGroup: 'ПО2406',
        createdAt: now,
        updatedAt: now,
      );

      expect(user.id, 'u-123');
      expect(user.login, '090204551677');
      expect(user.snGroup, 'ПО2406');
      expect(user.toMap().containsKey('role'), false);
    });

    test('should serialize and deserialize from/to Map for SQLite', () {
      final now = DateTime.utc(2026, 10, 11, 12, 0, 0);
      final user = UserModel(
        id: 'u-456',
        login: '090204551677',
        fullName: 'Алиса',
        snGroup: 'ПО2406',
        groupId: 'grp-1',
        token: 'jwt.token.here',
        createdAt: now,
        updatedAt: now,
      );

      final map = user.toMap();
      expect(map['id'], 'u-456');
      expect(map['login'], '090204551677');
      expect(map['is_guest'], 0);

      final fromMap = UserModel.fromMap(map);
      expect(fromMap, user);
    });

    test('copyWith: смена и сброс группы', () {
      final now = DateTime.now();
      final user = UserModel(id: 'u-1', groupId: 'g-1', createdAt: now, updatedAt: now);
      expect(user.copyWith(fullName: 'Иван').groupId, 'g-1');
      expect(user.copyWith(clearGroup: true).groupId, isNull);
    });
  });

  group('SubjectModel Tests', () {
    test('should serialize to sync JSON format expected by backend', () {
      final subject = SubjectModel(
        id: 'subj-1',
        userId: 'u-1',
        title: 'Базы данных',
        teacherName: 'Иванов И.И.',
        colorHex: '#0F766E',
        syncStatus: 'pending_create',
        isDeleted: false,
        updatedAt: DateTime.utc(2026, 10, 11, 10, 0, 0),
      );

      final syncJson = subject.toSyncJson();
      expect(syncJson['id'], 'subj-1');
      expect(syncJson['title'], 'Базы данных');
      expect(syncJson['teacher_name'], 'Иванов И.И.');
      expect(syncJson['color_hex'], '#0F766E');
      expect(syncJson['is_deleted'], false);
      expect(syncJson['updated_at'], '2026-10-11T10:00:00.000Z');

      // Десериализация из ответа синка
      final restored = SubjectModel.fromSyncJson(syncJson, defaultUserId: 'u-1');
      expect(restored.id, 'subj-1');
      expect(restored.syncStatus, 'synced');
      expect(restored.title, 'Базы данных');
    });
  });

  group('LessonModel Tests', () {
    test('should correctly translate lesson types to Russian', () {
      final now = DateTime.now();
      final lecture = LessonModel(
        id: 'l-1',
        subjectId: 's-1',
        userId: 'u-1',
        dayOfWeek: 1,
        startTime: '09:00',
        endTime: '10:30',
        lessonType: 'lecture',
        validFrom: '2026-09-01',
        updatedAt: now,
      );
      final lab = lecture.copyWith(lessonType: 'lab');
      final practice = lecture.copyWith(lessonType: 'practice');

      expect(lecture.lessonTypeRussian, 'Лекция');
      expect(lab.lessonTypeRussian, 'Лабораторная');
      expect(practice.lessonTypeRussian, 'Практика');
    });

    test('should serialize to sync JSON with day_of_week and times', () {
      final now = DateTime.utc(2026, 10, 11, 10, 0, 0);
      final lesson = LessonModel(
        id: 'l-1',
        subjectId: 's-1',
        userId: 'u-1',
        dayOfWeek: 3,
        startTime: '10:45',
        endTime: '12:15',
        classroom: '412',
        lessonType: 'practice',
        validFrom: '2026-09-01',
        updatedAt: now,
      );

      final syncJson = lesson.toSyncJson();
      expect(syncJson['id'], 'l-1');
      expect(syncJson['day_of_week'], 3);
      expect(syncJson['start_time'], '10:45');
      expect(syncJson['end_time'], '12:15');
      expect(syncJson['classroom'], '412');
    });
  });

  group('DeadlineModel Tests', () {
    test('should calculate status and overdue correctly', () {
      final now = DateTime.now();
      final pastDue = now.subtract(const Duration(hours: 2));
      final futureDue = now.add(const Duration(days: 3));

      final overdueDeadline = DeadlineModel(
        id: 'd-1',
        userId: 'u-1',
        title: 'Просроченная лаба',
        dueDate: pastDue,
        status: 'in_progress',
        updatedAt: now,
      );

      final activeDeadline = DeadlineModel(
        id: 'd-2',
        userId: 'u-1',
        title: 'Текущая задача',
        dueDate: futureDue,
        status: 'in_progress',
        updatedAt: now,
      );

      final completedDeadline = DeadlineModel(
        id: 'd-3',
        userId: 'u-1',
        title: 'Сданная задача',
        dueDate: pastDue,
        status: 'completed',
        updatedAt: now,
      );

      expect(overdueDeadline.isOverdue, true);
      expect(overdueDeadline.isCompleted, false);

      expect(activeDeadline.isOverdue, false);
      expect(activeDeadline.isCompleted, false);

      expect(completedDeadline.isCompleted, true);
      expect(completedDeadline.isOverdue, false); // сданная не считается просроченной
    });
  });

  group('GroupModel & AttachmentModel Tests', () {
    test('should serialize GroupModel properly', () {
      final group = GroupModel(
        id: 'g-1',
        name: 'ИВТ-21',
        inviteCode: 'ABC123',
        membersCount: 25,
        createdAt: DateTime.utc(2026, 10, 11, 10, 0, 0),
        updatedAt: DateTime.utc(2026, 10, 11, 10, 0, 0),
      );

      final map = group.toMap();
      expect(map['name'], 'ИВТ-21');
      expect(map['invite_code'], 'ABC123');

      final fromMap = GroupModel.fromMap(map, membersCount: 25);
      expect(fromMap.name, 'ИВТ-21');
      expect(fromMap.membersCount, 25);
    });

    test('should serialize AttachmentModel properly', () {
      final now = DateTime.utc(2026, 10, 11, 10, 0, 0);
      final att = AttachmentModel(
        id: 'att-1',
        deadlineId: 'd-1',
        fileName: 'report.pdf',
        relativePath: '1728639200_report.pdf',
        fileType: 'pdf',
        createdAt: now,
      );

      final map = att.toMap();
      expect(map['file_name'], 'report.pdf');
      expect(map['relative_path'], '1728639200_report.pdf');
      expect(map['file_type'], 'pdf');

      final fromMap = AttachmentModel.fromMap(map);
      expect(fromMap.id, 'att-1');
      expect(fromMap.fileName, 'report.pdf');
    });
  });
}
