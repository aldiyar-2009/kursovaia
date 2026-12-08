import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:studyplan/core/database/lms_dao.dart';

part 'app_database.g.dart';

// Sync status values: 'synced', 'pending_create', 'pending_update', 'pending_delete'

class Subjects extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get title => text().withLength(min: 1, max: 160)();
  TextColumn get teacherName => text().nullable().withLength(max: 160)();
  TextColumn get colorHex => text().nullable().withLength(max: 9)();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  Int64Column get updatedAt => int64()();
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  @override
  Set<Column> get primaryKey => {id};
}

class Lessons extends Table {
  TextColumn get id => text()();
  TextColumn get subjectId => text()();
  TextColumn get userId => text()();
  IntColumn get dayOfWeek => integer()(); // 1..7 (Monday..Sunday)
  TextColumn get startTime => text().withLength(min: 5, max: 5)(); // HH:mm
  TextColumn get endTime => text().withLength(min: 5, max: 5)(); // HH:mm
  TextColumn get classroom => text().nullable().withLength(max: 64)();
  TextColumn get lessonType => text().withDefault(const Constant('lecture'))(); // lecture | practice | lab
  TextColumn get topic => text().nullable().withLength(max: 255)();
  BoolColumn get isEvenWeek => boolean().nullable()();
  TextColumn get specificDate => text().nullable()(); // YYYY-MM-DD
  TextColumn get validFrom => text().nullable()();
  TextColumn get validTo => text().nullable()();
  BoolColumn get isCancelled => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  Int64Column get updatedAt => int64()();
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  @override
  Set<Column> get primaryKey => {id};
}

class Tasks extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get groupId => text().nullable()();
  TextColumn get subjectId => text().nullable()();
  TextColumn get subjectTitle => text().nullable()();
  TextColumn get title => text().withLength(min: 1, max: 255)();
  TextColumn get description => text().nullable()();
  Int64Column get dueDate => int64().nullable()(); // epoch ms
  IntColumn get priority => integer().withDefault(const Constant(3))(); // 1-P1, 2-P2, 3-P3
  TextColumn get status => text().withDefault(const Constant('inbox'))(); // inbox | in_progress | completed
  BoolColumn get isGroup => boolean().withDefault(const Constant(false))();
  TextColumn get sourceMessageId => text().nullable()();
  TextColumn get sourceTaskId => text().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  Int64Column get updatedAt => int64()();
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  @override
  Set<Column> get primaryKey => {id};
}

class Subtasks extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text()();
  TextColumn get userId => text()();
  TextColumn get title => text().withLength(min: 1, max: 255)();
  BoolColumn get isDone => boolean().withDefault(const Constant(false))();
  IntColumn get position => integer().withDefault(const Constant(0))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  Int64Column get updatedAt => int64()();
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Course imported from LMS or added manually. Mirrors server `lms_courses`.
class LmsCourses extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get source => text().withDefault(const Constant('manual'))(); // lms | manual
  IntColumn get lmsCourseId => integer().nullable()();
  TextColumn get subjectId => text().nullable()();
  TextColumn get classification => text().nullable()(); // inprogress | past | future
  TextColumn get title => text().withLength(min: 1, max: 255)();
  TextColumn get teacherName => text().nullable().withLength(max: 160)();
  IntColumn get credits => integer().withDefault(const Constant(5))(); // 1..30
  RealColumn get registerMidterm => real().nullable()();
  RealColumn get registerEndterm => real().nullable()();
  RealColumn get finalExam => real().nullable()();
  RealColumn get total => real().nullable()();
  TextColumn get gradeItemsJson => text().nullable()();
  Int64Column get importedAt => int64().nullable()(); // epoch ms
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  Int64Column get updatedAt => int64()();
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// LMS deadline / class / other calendar event. Mirrors server `lms_events`.
class LmsEvents extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  IntColumn get lmsEventId => integer().nullable()();
  IntColumn get lmsCourseId => integer().nullable()();
  TextColumn get title => text().withLength(min: 1, max: 255)();
  TextColumn get courseTitle => text().nullable().withLength(max: 255)();
  TextColumn get eventType => text().withDefault(const Constant('other'))(); // deadline | class | other
  TextColumn get moduleName => text().nullable().withLength(max: 64)();
  Int64Column get startsAt => int64()(); // epoch ms
  IntColumn get durationMin => integer().nullable()();
  TextColumn get location => text().nullable().withLength(max: 128)();
  TextColumn get url => text().nullable().withLength(max: 1024)();
  BoolColumn get isDone => boolean().withDefault(const Constant(false))();
  Int64Column get importedAt => int64().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  Int64Column get updatedAt => int64()();
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// LMS course material (file, folder, link, page). Mirrors server `lms_materials`.
class LmsMaterials extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  IntColumn get lmsModuleId => integer().nullable()();
  IntColumn get lmsCourseId => integer().nullable()();
  TextColumn get courseTitle => text().nullable().withLength(max: 255)();
  TextColumn get sectionTitle => text().nullable().withLength(max: 255)();
  TextColumn get title => text().withLength(min: 1, max: 255)();
  TextColumn get materialType => text().withDefault(const Constant('other'))(); // file | folder | url | page | other
  TextColumn get url => text().nullable().withLength(max: 1024)();
  Int64Column get importedAt => int64().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  Int64Column get updatedAt => int64()();
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  @override
  Set<Column> get primaryKey => {id};
}

class Attachments extends Table {
  TextColumn get id => text()();
  TextColumn get taskId => text().nullable()();
  TextColumn get messageId => text().nullable()();
  TextColumn get fileName => text().withLength(max: 255)();
  TextColumn get relativePath => text().withLength(max: 512)();
  Int64Column get fileSize => int64()();
  TextColumn get mimeType => text().nullable().withLength(max: 100)();
  Int64Column get createdAt => int64()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Group project with a kanban board. Mirrors server `projects`.
///
/// Shared by the whole group: [userId] is the account this local copy belongs
/// to (rows pulled from classmates get the signed-in user's id), not the author.
class Projects extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get groupId => text()();
  TextColumn get title => text().withLength(min: 1, max: 160)();
  TextColumn get description => text().nullable()();
  Int64Column get dueDate => int64().nullable()(); // epoch ms
  TextColumn get memberIdsJson => text()(); // JSON array of user ids
  /// Who created the project (server `projects.user_id`); null for rows stored
  /// before schema 4 until the next full pull. The creator may delete a
  /// project nobody has put a card on, even when not on the team.
  TextColumn get creatorId => text().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  Int64Column get updatedAt => int64()();
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Card on a project board. Mirrors server `project_cards`; [userId] as in [Projects].
class ProjectCards extends Table {
  TextColumn get id => text()();
  TextColumn get userId => text()();
  TextColumn get projectId => text()();
  TextColumn get title => text().withLength(min: 1, max: 255)();
  TextColumn get description => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('todo'))(); // todo | in_progress | review | done
  TextColumn get assigneeId => text().nullable()();
  Int64Column get dueDate => int64().nullable()(); // epoch ms
  IntColumn get position => integer().withDefault(const Constant(0))();
  Int64Column get completedAt => int64().nullable()(); // epoch ms, set while status is done
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  Int64Column get updatedAt => int64()();
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(
  tables: [
    Subjects, Lessons, Tasks, Subtasks, Attachments, LmsCourses, LmsEvents, LmsMaterials, Projects, ProjectCards,
  ],
  daos: [LmsDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  /// Opens the database on an explicit executor (e.g. `NativeDatabase.memory()` in tests).
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.createTable(lmsCourses);
            await m.createTable(lmsEvents);
            await m.createTable(lmsMaterials);
            await m.deleteTable('chat_messages');
          }
          if (from < 3) {
            await m.createTable(projects);
            await m.createTable(projectCards);
          } else if (from < 4) {
            await m.addColumn(projects, projects.creatorId);
          }
        },
      );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'studyplan_local',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
        onResult: (result) {
          if (result.missingFeatures.isNotEmpty) {
            debugPrint('Using ${result.chosenImplementation} due to missing browser features: ${result.missingFeatures}');
          }
        },
      ),
    );
  }
}
