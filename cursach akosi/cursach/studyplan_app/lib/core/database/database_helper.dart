import 'dart:async';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('studyplan_offline.db');
    return _database!;
  }

  // v2: вход через SmartNation (без ролей), категории дедлайнов, кэш данных колледжа/группы/мероприятий.
  static const int _version = 2;

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: _version,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute("ALTER TABLE user_session ADD COLUMN login TEXT");
      await db.execute("ALTER TABLE user_session ADD COLUMN sn_group TEXT");
      await db.execute("ALTER TABLE deadlines ADD COLUMN category TEXT NOT NULL DEFAULT 'study'");
      await db.execute("ALTER TABLE deadlines ADD COLUMN source_event_id INTEGER");
      await db.execute("ALTER TABLE deadlines ADD COLUMN source_homework_id TEXT");
      await _createCacheTable(db);
      // Старые гостевые сессии и групповые дедлайны старосты больше не используются.
      await db.delete('user_session', where: 'is_guest = 1');
      await db.update('deadlines', {'is_group': 0, 'category': 'homework'}, where: 'is_group = 1');
    }
  }

  /// Кэш JSON-ответов сервера: оценки, задания, расписание колледжа, мероприятия, группа.
  /// Благодаря ему без сети показываются сохранённые данные.
  Future<void> _createCacheTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cache (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _createDB(Database db, int version) async {
    // Таблица пользовательской сессии
    await db.execute('''
      CREATE TABLE user_session (
        id TEXT PRIMARY KEY,
        email TEXT,
        login TEXT,
        full_name TEXT,
        sn_group TEXT,
        role TEXT NOT NULL DEFAULT 'student',
        group_id TEXT,
        token TEXT,
        is_guest INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // Таблица групп
    await db.execute('''
      CREATE TABLE groups (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        invite_code TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // Таблица предметов (зеркально Knex PostgreSQL)
    await db.execute('''
      CREATE TABLE subjects (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        title TEXT NOT NULL,
        teacher_name TEXT,
        color_hex TEXT NOT NULL DEFAULT '#0F766E',
        sync_status TEXT NOT NULL DEFAULT 'pending_create',
        is_deleted INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');

    // Таблица занятий / пар (зеркально Knex PostgreSQL)
    await db.execute('''
      CREATE TABLE lessons (
        id TEXT PRIMARY KEY,
        subject_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        day_of_week INTEGER NOT NULL,
        start_time TEXT NOT NULL,
        end_time TEXT NOT NULL,
        classroom TEXT,
        lesson_type TEXT NOT NULL DEFAULT 'lecture',
        is_cancelled INTEGER NOT NULL DEFAULT 0,
        specific_date TEXT,
        valid_from TEXT NOT NULL,
        valid_to TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending_create',
        is_deleted INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (subject_id) REFERENCES subjects (id) ON DELETE CASCADE
      )
    ''');

    // Таблица дедлайнов (зеркально Knex PostgreSQL)
    await db.execute('''
      CREATE TABLE deadlines (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL,
        group_id TEXT,
        subject_id TEXT,
        title TEXT NOT NULL,
        description TEXT,
        due_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'in_progress',
        priority INTEGER NOT NULL DEFAULT 2,
        is_group INTEGER NOT NULL DEFAULT 0,
        category TEXT NOT NULL DEFAULT 'study',
        source_event_id INTEGER,
        source_homework_id TEXT,
        sync_status TEXT NOT NULL DEFAULT 'pending_create',
        is_deleted INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (subject_id) REFERENCES subjects (id) ON DELETE SET NULL
      )
    ''');

    // Таблица локальных вложений
    await db.execute('''
      CREATE TABLE attachments (
        id TEXT PRIMARY KEY,
        deadline_id TEXT,
        lesson_id TEXT,
        file_name TEXT NOT NULL,
        relative_path TEXT NOT NULL,
        file_type TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (deadline_id) REFERENCES deadlines (id) ON DELETE CASCADE,
        FOREIGN KEY (lesson_id) REFERENCES lessons (id) ON DELETE CASCADE
      )
    ''');

    // Метаданные синхронизации (last_sync_at)
    await db.execute('''
      CREATE TABLE sync_meta (
        key TEXT PRIMARY KEY,
        value TEXT
      )
    ''');

    await _createCacheTable(db);

    // Индексы для ускорения выборок
    await db.execute('CREATE INDEX idx_lessons_day ON lessons (day_of_week, is_deleted)');
    await db.execute('CREATE INDEX idx_deadlines_due ON deadlines (due_date, is_deleted)');
    await db.execute('CREATE INDEX idx_subjects_deleted ON subjects (is_deleted)');
  }

  Future<void> clearAll() async {
    final db = await database;
    await db.delete('attachments');
    await db.delete('deadlines');
    await db.delete('lessons');
    await db.delete('subjects');
    await db.delete('groups');
    await db.delete('user_session');
    await db.delete('sync_meta');
    await db.delete('cache');
  }

  Future<void> close() async {
    final db = await database;
    db.close();
  }
}
