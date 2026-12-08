import 'dart:convert';
import 'dart:io';
import 'package:uuid/uuid.dart';
import '../../core/database/database_helper.dart';
import '../models/subject_model.dart';
import '../models/lesson_model.dart';

class ScheduleExchangeService {
  final DatabaseHelper _dbHelper;
  final Uuid _uuid = const Uuid();

  ScheduleExchangeService({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  /// Экспорт расписания в формат JSON
  Future<String> exportScheduleToJson({String? groupName}) async {
    final db = await _dbHelper.database;

    final subjectRows = await db.query('subjects', where: 'is_deleted = 0');
    final lessonRows = await db.query('lessons', where: 'is_deleted = 0');

    final subjects = subjectRows.map((m) {
      final s = SubjectModel.fromMap(m);
      return {
        'id': s.id,
        'title': s.title,
        'teacher_name': s.teacherName,
        'color_hex': s.colorHex,
      };
    }).toList();

    final lessons = lessonRows.map((m) {
      final l = LessonModel.fromMap(m);
      return {
        'id': l.id,
        'subject_id': l.subjectId,
        'day_of_week': l.dayOfWeek,
        'start_time': l.startTime,
        'end_time': l.endTime,
        'classroom': l.classroom,
        'lesson_type': l.lessonType,
        'is_cancelled': l.isCancelled,
        'specific_date': l.specificDate,
        'valid_from': l.validFrom,
        'valid_to': l.validTo,
      };
    }).toList();

    final payload = {
      'version': '1.0',
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'group_name': groupName ?? 'Общее расписание',
      'subjects': subjects,
      'lessons': lessons,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// Сохранить экспортированное расписание в файл
  Future<File> exportScheduleToFile(String filePath, {String? groupName}) async {
    final jsonStr = await exportScheduleToJson(groupName: groupName);
    final file = File(filePath);
    return await file.writeAsString(jsonStr, flush: true);
  }

  /// Импорт расписания из JSON строки с установкой периода действия (valid_from / valid_to)
  Future<int> importScheduleFromJson({
    required String jsonString,
    required String currentUserId,
    String? validFrom,
    String? validTo,
  }) async {
    final data = jsonDecode(jsonString) as Map<String, dynamic>;
    final rawSubjects = (data['subjects'] as List<dynamic>?) ?? [];
    final rawLessons = (data['lessons'] as List<dynamic>?) ?? [];

    final db = await _dbHelper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    final defaultValidFrom = validFrom ?? DateTime.now().toIso8601String().split('T').first;

    int importedLessonsCount = 0;

    // 1. Импортируем / связываем предметы
    final Map<String, String> subjectIdMapping = {};

    for (var s in rawSubjects) {
      final origId = s['id'] as String;
      final title = s['title'] as String;
      final teacher = s['teacher_name'] as String?;
      final colorHex = (s['color_hex'] as String?) ?? '#0F766E';

      // Проверяем, есть ли уже предмет с таким названием у пользователя
      final existing = await db.query(
        'subjects',
        where: 'title = ? AND is_deleted = 0',
        whereArgs: [title],
      );

      if (existing.isNotEmpty) {
        subjectIdMapping[origId] = existing.first['id'] as String;
      } else {
        final newSubjectId = _uuid.v4();
        subjectIdMapping[origId] = newSubjectId;
        await db.insert('subjects', {
          'id': newSubjectId,
          'user_id': currentUserId,
          'title': title,
          'teacher_name': teacher,
          'color_hex': colorHex,
          'sync_status': 'pending_create',
          'is_deleted': 0,
          'updated_at': now,
        });
      }
    }

    // 2. Импортируем занятия
    for (var l in rawLessons) {
      final origSubjectId = l['subject_id'] as String;
      final mappedSubjectId = subjectIdMapping[origSubjectId] ?? origSubjectId;

      final lessonId = _uuid.v4();
      await db.insert('lessons', {
        'id': lessonId,
        'subject_id': mappedSubjectId,
        'user_id': currentUserId,
        'day_of_week': (l['day_of_week'] as num).toInt(),
        'start_time': l['start_time'] as String,
        'end_time': l['end_time'] as String,
        'classroom': l['classroom'] as String?,
        'lesson_type': (l['lesson_type'] as String?) ?? 'lecture',
        'is_cancelled': (l['is_cancelled'] == true || l['is_cancelled'] == 1) ? 1 : 0,
        'specific_date': l['specific_date'] as String?,
        'valid_from': defaultValidFrom,
        'valid_to': validTo ?? l['valid_to'] as String?,
        'sync_status': 'pending_create',
        'is_deleted': 0,
        'updated_at': now,
      });
      importedLessonsCount++;
    }

    return importedLessonsCount;
  }
}
