import '../../core/database/database_helper.dart';
import '../../core/network/api_client.dart';
import '../../core/notifications/notification_service.dart';
import '../models/user_model.dart';
import '../models/subject_model.dart';
import '../models/lesson_model.dart';
import '../models/deadline_model.dart';

class SyncResult {
  final bool success;
  final String? error;
  final int acceptedCount;
  final int conflictsCount;
  final int pulledCount;
  final DateTime serverTime;

  SyncResult({
    required this.success,
    this.error,
    this.acceptedCount = 0,
    this.conflictsCount = 0,
    this.pulledCount = 0,
    required this.serverTime,
  });
}

class SyncRepository {
  final DatabaseHelper _dbHelper;
  final ApiClient _apiClient;
  final NotificationService _notificationService;

  SyncRepository({
    DatabaseHelper? dbHelper,
    ApiClient? apiClient,
    NotificationService? notificationService,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _apiClient = apiClient ?? ApiClient(),
        _notificationService = notificationService ?? NotificationService.instance;

  /// Получить метку последней успешной синхронизации
  Future<String?> getLastSyncAt() async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> res = await db.query(
      'sync_meta',
      where: 'key = ?',
      whereArgs: ['last_sync_at'],
    );
    if (res.isNotEmpty) {
      return res.first['value'] as String?;
    }
    return null;
  }

  /// Сохранить метку синхронизации
  Future<void> saveLastSyncAt(String serverTime) async {
    final db = await _dbHelper.database;
    // Только INSERT OR REPLACE: обычный insert падал на повторной синхронизации (ключ уже есть).
    await db.rawInsert(
      'INSERT OR REPLACE INTO sync_meta (key, value) VALUES (?, ?)',
      ['last_sync_at', serverTime],
    );
  }

  /// Выполнить двустороннюю синхронизацию
  Future<SyncResult> performSync(UserModel user) async {
    // Без токена (не вошёл через SmartNation) синхронизация невозможна
    if (user.token == null) {
      return SyncResult(
        success: false,
        error: 'Для синхронизации с сервером требуется войти в аккаунт',
        serverTime: DateTime.now(),
      );
    }

    final db = await _dbHelper.database;
    final lastSyncAt = await getLastSyncAt();

    // 1. Собираем локальные изменения
    final subjectsChanges = await _collectEntityChanges('subjects', (m) => SubjectModel.fromMap(m).toSyncJson());
    final lessonsChanges = await _collectEntityChanges('lessons', (m) => LessonModel.fromMap(m).toSyncJson());
    final deadlinesChanges = await _collectEntityChanges('deadlines', (m) => DeadlineModel.fromMap(m).toSyncJson());

    final requestBody = {
      'last_sync_at': lastSyncAt,
      'changes': {
        'subjects': subjectsChanges,
        'lessons': lessonsChanges,
        'deadlines': deadlinesChanges,
      },
    };

    // 2. Отправляем на бэкенд POST /api/sync
    try {
      final response = await _apiClient.post('/api/sync', requestBody);

      final serverTimeStr = response['server_time'] as String;
      final serverTime = DateTime.parse(serverTimeStr);
      final accepted = (response['accepted'] as Map<String, dynamic>?) ?? {};
      final pulledChanges = (response['changes'] as Map<String, dynamic>?) ?? {};
      final stats = (response['stats'] as Map<String, dynamic>?) ?? {};

      // 3. Помечаем принятые локальные записи как synced
      await _markAcceptedAsSynced('subjects', List<String>.from(accepted['subjects'] ?? []));
      await _markAcceptedAsSynced('lessons', List<String>.from(accepted['lessons'] ?? []));
      await _markAcceptedAsSynced('deadlines', List<String>.from(accepted['deadlines'] ?? []));

      int pulledTotal = 0;

      // 4. Применяем серверные изменения (PULL)
      // ВАЖНО: порядок важен: сначала subjects, потом lessons и deadlines
      final pulledSubjects = (pulledChanges['subjects'] as List<dynamic>?) ?? [];
      for (var item in pulledSubjects) {
        final map = item as Map<String, dynamic>;
        final subj = SubjectModel.fromSyncJson(map, defaultUserId: user.id);
        await db.rawInsert('''
          INSERT OR REPLACE INTO subjects (id, user_id, title, teacher_name, color_hex, sync_status, is_deleted, updated_at)
          VALUES (?, ?, ?, ?, ?, 'synced', ?, ?)
        ''', [
          subj.id,
          subj.userId,
          subj.title,
          subj.teacherName,
          subj.colorHex,
          subj.isDeleted ? 1 : 0,
          subj.updatedAt.toUtc().toIso8601String(),
        ]);
        pulledTotal++;
      }

      final pulledLessons = (pulledChanges['lessons'] as List<dynamic>?) ?? [];
      for (var item in pulledLessons) {
        final map = item as Map<String, dynamic>;
        final lsn = LessonModel.fromSyncJson(map, defaultUserId: user.id);
        await db.rawInsert('''
          INSERT OR REPLACE INTO lessons (id, subject_id, user_id, day_of_week, start_time, end_time, classroom, lesson_type, is_cancelled, specific_date, valid_from, valid_to, sync_status, is_deleted, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'synced', ?, ?)
        ''', [
          lsn.id,
          lsn.subjectId,
          lsn.userId,
          lsn.dayOfWeek,
          lsn.startTime,
          lsn.endTime,
          lsn.classroom,
          lsn.lessonType,
          lsn.isCancelled ? 1 : 0,
          lsn.specificDate,
          lsn.validFrom,
          lsn.validTo,
          lsn.isDeleted ? 1 : 0,
          lsn.updatedAt.toUtc().toIso8601String(),
        ]);
        pulledTotal++;
      }

      final pulledDeadlines = (pulledChanges['deadlines'] as List<dynamic>?) ?? [];
      for (var item in pulledDeadlines) {
        final map = item as Map<String, dynamic>;
        final ddl = DeadlineModel.fromSyncJson(map, defaultUserId: user.id);
        await db.rawInsert('''
          INSERT OR REPLACE INTO deadlines (id, user_id, group_id, subject_id, title, description, due_date, status, priority, is_group, category, source_event_id, source_homework_id, sync_status, is_deleted, updated_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?, ?, ?, 'synced', ?, ?)
        ''', [
          ddl.id,
          ddl.userId,
          ddl.groupId,
          ddl.subjectId,
          ddl.title,
          ddl.description,
          ddl.dueDate.toUtc().toIso8601String(),
          ddl.status,
          ddl.priority,
          ddl.category,
          ddl.sourceEventId,
          ddl.sourceHomeworkId,
          ddl.isDeleted ? 1 : 0,
          ddl.updatedAt.toUtc().toIso8601String(),
        ]);

        if (!ddl.isDeleted && ddl.status == 'in_progress') {
          await _notificationService.scheduleDeadlineReminders(
            deadlineId: ddl.id,
            title: ddl.title,
            dueDate: ddl.dueDate,
          );
        }
        pulledTotal++;
      }

      // 5. Фиксируем метку времени сервера
      await saveLastSyncAt(serverTimeStr);

      return SyncResult(
        success: true,
        acceptedCount: (stats['accepted'] as num?)?.toInt() ?? 0,
        conflictsCount: (stats['conflicts'] as num?)?.toInt() ?? 0,
        pulledCount: pulledTotal,
        serverTime: serverTime,
      );
    } catch (e) {
      return SyncResult(
        success: false,
        error: e.toString(),
        serverTime: DateTime.now(),
      );
    }
  }

  Future<Map<String, List<Map<String, dynamic>>>> _collectEntityChanges(
    String tableName,
    Map<String, dynamic> Function(Map<String, dynamic>) toJson,
  ) async {
    final db = await _dbHelper.database;
    final List<Map<String, dynamic>> pending = await db.query(
      tableName,
      where: "sync_status != 'synced'",
    );

    final created = <Map<String, dynamic>>[];
    final updated = <Map<String, dynamic>>[];
    final deleted = <Map<String, dynamic>>[];

    for (var row in pending) {
      final status = row['sync_status'] as String;
      if (status == 'pending_create') {
        created.add(toJson(row));
      } else if (status == 'pending_update') {
        updated.add(toJson(row));
      } else if (status == 'pending_delete') {
        deleted.add({
          'id': row['id'],
          'updated_at': row['updated_at'],
        });
      }
    }

    return {
      'created': created,
      'updated': updated,
      'deleted': deleted,
    };
  }

  Future<void> _markAcceptedAsSynced(String tableName, List<String> ids) async {
    if (ids.isEmpty) return;
    final db = await _dbHelper.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.update(
      tableName,
      {'sync_status': 'synced'},
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }
}
