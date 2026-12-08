import 'package:uuid/uuid.dart';
import '../../core/database/database_helper.dart';
import '../models/subject_model.dart';
import '../models/lesson_model.dart';

class ScheduleRepository {
  final DatabaseHelper _dbHelper;
  final Uuid _uuid = const Uuid();

  ScheduleRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  // ------------------ SUBJECTS ------------------

  Future<List<SubjectModel>> getSubjects() async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> maps = await db.query(
      'subjects',
      where: 'is_deleted = 0',
      orderBy: 'title ASC',
    );
    return maps.map((m) => SubjectModel.fromMap(m)).toList();
  }

  Future<SubjectModel?> getSubjectById(String id) async {
    final db = await _dbHelper.database;
    final maps = await db.query('subjects', where: 'id = ?', whereArgs: [id]);
    if (maps.isEmpty) return null;
    return SubjectModel.fromMap(maps.first);
  }

  Future<SubjectModel> addSubject({
    required String userId,
    required String title,
    String? teacherName,
    String colorHex = '#0F766E',
  }) async {
    final db = await _dbHelper.database;
    final subject = SubjectModel(
      id: _uuid.v4(),
      userId: userId,
      title: title.trim(),
      teacherName: teacherName?.trim(),
      colorHex: colorHex,
      syncStatus: 'pending_create',
      isDeleted: false,
      updatedAt: DateTime.now().toUtc(),
    );

    await db.insert('subjects', subject.toMap());
    return subject;
  }

  Future<void> updateSubject(SubjectModel subject) async {
    final db = await _dbHelper.database;
    final newStatus = subject.syncStatus == 'synced' ? 'pending_update' : subject.syncStatus;
    final updated = subject.copyWith(
      syncStatus: newStatus,
      updatedAt: DateTime.now().toUtc(),
    );
    await db.update('subjects', updated.toMap(), where: 'id = ?', whereArgs: [subject.id]);
  }

  Future<void> deleteSubject(String id) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    // Soft delete
    await db.update(
      'subjects',
      {
        'is_deleted': 1,
        'sync_status': 'pending_delete',
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );

    // Удаляем связанные пары (soft delete)
    await db.update(
      'lessons',
      {
        'is_deleted': 1,
        'sync_status': 'pending_delete',
        'updated_at': now,
      },
      where: 'subject_id = ?',
      whereArgs: [id],
    );
  }

  // ------------------ LESSONS ------------------

  Future<List<LessonModel>> getLessons({int? dayOfWeek}) async {
    final db = await _dbHelper.database;
    final subjects = await getSubjects();
    final subjectMap = {for (var s in subjects) s.id: s};

    String where = 'is_deleted = 0';
    List<dynamic> whereArgs = [];

    if (dayOfWeek != null) {
      where += ' AND day_of_week = ?';
      whereArgs.add(dayOfWeek);
    }

    final List<Map<String, dynamic>> maps = await db.query(
      'lessons',
      where: where,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: 'start_time ASC',
    );

    return maps.map((m) {
      final subjectId = m['subject_id'] as String;
      return LessonModel.fromMap(m, subject: subjectMap[subjectId]);
    }).toList();
  }

  Future<LessonModel> addLesson({
    required String userId,
    required String subjectId,
    required int dayOfWeek,
    required String startTime,
    required String endTime,
    String? classroom,
    String lessonType = 'lecture',
    String? specificDate,
    String validFrom = '2026-09-01',
    String? validTo,
  }) async {
    final db = await _dbHelper.database;
    final lesson = LessonModel(
      id: _uuid.v4(),
      subjectId: subjectId,
      userId: userId,
      dayOfWeek: dayOfWeek,
      startTime: startTime,
      endTime: endTime,
      classroom: classroom?.trim(),
      lessonType: lessonType,
      isCancelled: false,
      specificDate: specificDate,
      validFrom: validFrom,
      validTo: validTo,
      syncStatus: 'pending_create',
      isDeleted: false,
      updatedAt: DateTime.now().toUtc(),
    );

    await db.insert('lessons', lesson.toMap());
    final subject = await getSubjectById(subjectId);
    return lesson.copyWith(subject: subject);
  }

  Future<void> updateLesson(LessonModel lesson) async {
    final db = await _dbHelper.database;
    final newStatus = lesson.syncStatus == 'synced' ? 'pending_update' : lesson.syncStatus;
    final updated = lesson.copyWith(
      syncStatus: newStatus,
      updatedAt: DateTime.now().toUtc(),
    );
    await db.update('lessons', updated.toMap(), where: 'id = ?', whereArgs: [lesson.id]);
  }

  Future<void> toggleLessonCancel(String lessonId, bool isCancelled) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'lessons',
      {
        'is_cancelled': isCancelled ? 1 : 0,
        'sync_status': 'pending_update',
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [lessonId],
    );
  }

  Future<void> deleteLesson(String id) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'lessons',
      {
        'is_deleted': 1,
        'sync_status': 'pending_delete',
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
