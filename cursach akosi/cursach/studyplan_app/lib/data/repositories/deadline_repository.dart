import 'package:uuid/uuid.dart';
import '../../core/database/database_helper.dart';
import '../../core/notifications/notification_service.dart';
import '../models/deadline_model.dart';
import '../models/attachment_model.dart';
import '../models/subject_model.dart';

class DeadlineRepository {
  final DatabaseHelper _dbHelper;
  final NotificationService _notificationService;
  final Uuid _uuid = const Uuid();

  DeadlineRepository({
    DatabaseHelper? dbHelper,
    NotificationService? notificationService,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _notificationService = notificationService ?? NotificationService.instance;

  Future<List<DeadlineModel>> getDeadlines({
    String? statusFilter, // null = all, 'in_progress', 'completed', 'failed', 'overdue'
    int? priorityFilter,
    String? categoryFilter,
  }) async {
    final db = await _dbHelper.database;

    // Справочник предметов для отображения тегов
    final List<Map<String, dynamic>> subjectMaps = await db.query('subjects');
    final subjectMap = {
      for (var s in subjectMaps) s['id'] as String: SubjectModel.fromMap(s)
    };

    // Справочник вложений
    final List<Map<String, dynamic>> attachmentMaps = await db.query('attachments');
    final Map<String, List<AttachmentModel>> attachmentMap = {};
    for (var a in attachmentMaps) {
      final dId = a['deadline_id'] as String?;
      if (dId != null) {
        attachmentMap.putIfAbsent(dId, () => []).add(AttachmentModel.fromMap(a));
      }
    }

    String where = 'is_deleted = 0';
    List<dynamic> whereArgs = [];

    if (priorityFilter != null) {
      where += ' AND priority = ?';
      whereArgs.add(priorityFilter);
    }

    if (categoryFilter != null) {
      where += ' AND category = ?';
      whereArgs.add(categoryFilter);
    }

    final List<Map<String, dynamic>> maps = await db.query(
      'deadlines',
      where: where,
      whereArgs: whereArgs.isNotEmpty ? whereArgs : null,
      orderBy: 'due_date ASC',
    );

    final now = DateTime.now();
    List<DeadlineModel> result = maps.map((m) {
      final dId = m['id'] as String;
      final sId = m['subject_id'] as String?;
      return DeadlineModel.fromMap(
        m,
        subject: sId != null ? subjectMap[sId] : null,
        attachments: attachmentMap[dId] ?? const [],
      );
    }).toList();

    // Фильтрация по статусу (включая виртуальный статус 'overdue')
    if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'all') {
      if (statusFilter == 'overdue') {
        result = result.where((d) => d.status == 'in_progress' && d.dueDate.isBefore(now)).toList();
      } else {
        result = result.where((d) => d.status == statusFilter).toList();
      }
    }

    return result;
  }

  Future<DeadlineModel> addDeadline({
    required String userId,
    String? groupId,
    String? subjectId,
    required String title,
    String? description,
    required DateTime dueDate,
    int priority = 2,
    String category = DeadlineCategory.study,
    int? sourceEventId,
    String? sourceHomeworkId,
    List<AttachmentModel> attachments = const [],
  }) async {
    final db = await _dbHelper.database;
    final deadlineId = _uuid.v4();
    final now = DateTime.now().toUtc();

    final deadline = DeadlineModel(
      id: deadlineId,
      userId: userId,
      groupId: groupId,
      subjectId: subjectId,
      title: title.trim(),
      description: description?.trim(),
      dueDate: dueDate,
      status: 'in_progress',
      priority: priority,
      category: category,
      sourceEventId: sourceEventId,
      sourceHomeworkId: sourceHomeworkId,
      syncStatus: 'pending_create',
      isDeleted: false,
      updatedAt: now,
      attachments: attachments,
    );

    await db.insert('deadlines', deadline.toMap());

    // Сохранение вложений
    for (var att in attachments) {
      final savedAtt = AttachmentModel(
        id: _uuid.v4(),
        deadlineId: deadlineId,
        fileName: att.fileName,
        relativePath: att.relativePath,
        fileType: att.fileType,
        createdAt: now,
      );
      await db.insert('attachments', savedAtt.toMap());
    }

    // Запланировать локальные уведомления
    await _notificationService.scheduleDeadlineReminders(
      deadlineId: deadlineId,
      title: deadline.title,
      dueDate: dueDate,
    );

    return deadline;
  }

  /// Уже есть в личных дедлайнах? (чтобы не добавить ДЗ / мероприятие дважды)
  Future<bool> existsFromSource({int? eventId, String? homeworkId}) async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'deadlines',
      columns: ['id'],
      where: eventId != null
          ? 'is_deleted = 0 AND source_event_id = ?'
          : 'is_deleted = 0 AND source_homework_id = ?',
      whereArgs: [eventId ?? homeworkId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// id мероприятий и ДЗ группы, уже добавленных в личный план.
  Future<({Set<int> events, Set<String> homework})> addedSources() async {
    final db = await _dbHelper.database;
    final rows = await db.query(
      'deadlines',
      columns: ['source_event_id', 'source_homework_id'],
      where: 'is_deleted = 0 AND (source_event_id IS NOT NULL OR source_homework_id IS NOT NULL)',
    );
    return (
      events: rows.map((r) => r['source_event_id']).whereType<int>().toSet(),
      homework: rows.map((r) => r['source_homework_id']).whereType<String>().toSet(),
    );
  }

  Future<void> updateDeadline(DeadlineModel deadline) async {
    final db = await _dbHelper.database;
    final newStatus = deadline.syncStatus == 'synced' ? 'pending_update' : deadline.syncStatus;
    final updated = deadline.copyWith(
      syncStatus: newStatus,
      updatedAt: DateTime.now().toUtc(),
    );
    await db.update('deadlines', updated.toMap(), where: 'id = ?', whereArgs: [deadline.id]);

    if (updated.status == 'in_progress') {
      await _notificationService.scheduleDeadlineReminders(
        deadlineId: deadline.id,
        title: deadline.title,
        dueDate: deadline.dueDate,
      );
    } else {
      await _notificationService.cancelDeadlineReminders(deadline.id);
    }
  }

  Future<void> toggleStatus(String deadlineId, String newStatus) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'deadlines',
      {
        'status': newStatus,
        'sync_status': 'pending_update',
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [deadlineId],
    );

    if (newStatus == 'completed') {
      await _notificationService.cancelDeadlineReminders(deadlineId);
    }
  }

  Future<void> deleteDeadline(String deadlineId) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'deadlines',
      {
        'is_deleted': 1,
        'sync_status': 'pending_delete',
        'updated_at': now,
      },
      where: 'id = ?',
      whereArgs: [deadlineId],
    );

    await _notificationService.cancelDeadlineReminders(deadlineId);
  }

  Future<void> addAttachment({
    required String deadlineId,
    required String fileName,
    required String relativePath,
    required String fileType,
  }) async {
    final db = await _dbHelper.database;
    final att = AttachmentModel(
      id: _uuid.v4(),
      deadlineId: deadlineId,
      fileName: fileName,
      relativePath: relativePath,
      fileType: fileType,
      createdAt: DateTime.now().toUtc(),
    );
    await db.insert('attachments', att.toMap());
  }

  Future<void> deleteAttachment(String attachmentId) async {
    final db = await _dbHelper.database;
    await db.delete('attachments', where: 'id = ?', whereArgs: [attachmentId]);
  }
}
