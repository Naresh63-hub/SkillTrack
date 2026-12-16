import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._internal();
  static Database? _database;
  static Future<Database>? _initializingDb;
  static const Uuid _uuid = Uuid();

  /// Optional callback registered by CloudSyncService to trigger background push
  /// whenever local data changes in any synced table.
  static VoidCallback? onOutboxQueued;

  /// Suppresses queueing outbox entries while applying incoming cloud deltas.
  static bool suppressOutboxRecording = false;

  DatabaseHelper._internal();

  static const String _dbName = 'skilltrack_app.db';
  static const int _dbVersion = 6;

  /// Topological parent-first list of all tables synchronized with Supabase.
  static const List<String> syncedTables = [
    'student_profile',
    'skills',
    'projects',
    'certificates',
    'tasks',
    'learning_goals',
    'placement_topics',
    'interview_questions',
    'job_applications',
    'education',
    'achievements',
    'ai_roadmaps',
    'ai_roadmap_nodes',
    'github_profile',
    'github_repositories',
    'github_commits_cache',
    'mock_interviews',
    'mock_interview_answers',
    'career_chat_sessions',
    'career_chat_messages',
    'notes',
    'planner_events',
    'task_reminders',
    'recurring_tasks',
    'focus_sessions',
    'daily_goals',
    'notifications',
    'habits',
    'habit_logs',
  ];

  /// Maps local integer FK columns to `(parentTable, remoteSyncIdKey)`.
  static const Map<String, Map<String, List<String>>> foreignKeyMappings = {
    'tasks': {
      'related_skill_id': ['skills', 'related_skill_sync_id'],
      'related_project_id': ['projects', 'related_project_sync_id'],
    },
    'ai_roadmap_nodes': {
      'roadmap_id': ['ai_roadmaps', 'roadmap_sync_id'],
    },
    'mock_interview_answers': {
      'interview_id': ['mock_interviews', 'interview_sync_id'],
    },
    'career_chat_messages': {
      'session_id': ['career_chat_sessions', 'session_sync_id'],
    },
    'task_reminders': {
      'task_id': ['tasks', 'task_sync_id'],
    },
    'focus_sessions': {
      'task_id': ['tasks', 'task_sync_id'],
    },
    'habit_logs': {
      'habit_id': ['habits', 'habit_sync_id'],
    },
  };

  Future<Database> get database async {
    if (_database != null) return _database!;
    _initializingDb ??= _initDatabase().whenComplete(() {
      _initializingDb = null;
    });
    _database = await _initializingDb!;
    return _database!;
  }

  Future<Database> _initDatabase() async {
    bool didCreateOrUpgrade = false;
    late final Database db;

    if (kIsWeb) {
      db = await openDatabase(
        _dbName,
        version: _dbVersion,
        onCreate: (db, version) async {
          didCreateOrUpgrade = true;
          await _onCreate(db, version);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          didCreateOrUpgrade = true;
          await _onUpgrade(db, oldVersion, newVersion);
        },
      );
    } else {
      final dbPath = await getDatabasesPath();
      final path = p.join(dbPath, _dbName);

      db = await openDatabase(
        path,
        version: _dbVersion,
        onCreate: (db, version) async {
          didCreateOrUpgrade = true;
          await _onCreate(db, version);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          didCreateOrUpgrade = true;
          await _onUpgrade(db, oldVersion, newVersion);
        },
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
          try {
            await db.execute('PRAGMA journal_mode = WAL');
            await db.execute('PRAGMA synchronous = NORMAL');
            await db.execute('PRAGMA busy_timeout = 5000');
          } catch (_) {}
        },
      );
    }

    await _ensureSchemaOnce(db, force: didCreateOrUpgrade);
    return db;
  }

  /// Verifies idempotent schema migrations only once per DB version instead of
  /// running 150+ DDL statements and full-table queries on every cold start.
  Future<void> _ensureSchemaOnce(Database db, {bool force = false}) async {
    const schemaKey = 'schema_version_verified';
    final expectedVal = '$_dbVersion';

    if (!force) {
      try {
        final rows = await db.query(
          'sync_metadata',
          columns: ['value'],
          where: 'key = ?',
          whereArgs: [schemaKey],
          limit: 1,
        );
        if (rows.isNotEmpty && rows.first['value'] == expectedVal) {
          return;
        }
      } catch (_) {
        // sync_metadata does not exist yet — proceed with full verification.
      }
    }

    await _ensureV2Tables(db);
    await _ensureV3Tables(db);
    await _ensureV4Tables(db);
    await _ensureV5Tables(db);
    await _ensureV6SyncSchema(db);

    try {
      await db.insert(
        'sync_metadata',
        {'key': schemaKey, 'value': expectedVal},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  Future<void> _onCreate(Database db, int version) async {
    // 1. student_profile table
    await db.execute('''
      CREATE TABLE student_profile (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        email TEXT,
        phone TEXT,
        city TEXT,
        college TEXT,
        degree TEXT,
        branch TEXT,
        current_semester TEXT,
        graduation_year TEXT,
        target_job_role TEXT,
        github_url TEXT,
        linkedin_url TEXT,
        portfolio_url TEXT,
        bio TEXT,
        updated_at TEXT NOT NULL
      )
    ''');

    // 2. skills table
    await db.execute('''
      CREATE TABLE skills (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        proficiency_level TEXT NOT NULL,
        progress_percentage REAL NOT NULL DEFAULT 0.0,
        date_started TEXT,
        target_completion_date TEXT,
        learning_resource_url TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // 3. certificates table
    await db.execute('''
      CREATE TABLE certificates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        issuing_organization TEXT NOT NULL,
        category TEXT NOT NULL,
        completion_date TEXT NOT NULL,
        expiration_date TEXT,
        credential_id TEXT,
        verification_url TEXT,
        description TEXT,
        local_file_path TEXT,
        preview_image_path TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // 4. projects table
    await db.execute('''
      CREATE TABLE projects (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        short_description TEXT NOT NULL,
        detailed_description TEXT,
        category TEXT NOT NULL,
        technologies TEXT NOT NULL,
        status TEXT NOT NULL,
        start_date TEXT,
        completion_date TEXT,
        github_url TEXT,
        live_demo_url TEXT,
        vercel_url TEXT,
        render_url TEXT,
        image_path TEXT,
        key_features TEXT,
        problems_solved TEXT,
        what_learned TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // 5. tasks table
    await db.execute('''
      CREATE TABLE tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT,
        category TEXT NOT NULL,
        priority TEXT NOT NULL,
        creation_date TEXT NOT NULL,
        due_date TEXT NOT NULL,
        start_date TEXT,
        start_time TEXT,
        due_time TEXT,
        estimated_duration_minutes INTEGER DEFAULT 30,
        repeat_frequency TEXT DEFAULT 'None',
        status TEXT NOT NULL DEFAULT 'Not Started',
        tags TEXT,
        is_completed INTEGER NOT NULL DEFAULT 0,
        completed_at TEXT,
        reminder_date_time TEXT,
        early_reminder_minutes INTEGER,
        related_skill_id INTEGER,
        related_project_id INTEGER,
        FOREIGN KEY (related_skill_id) REFERENCES skills (id) ON DELETE SET NULL,
        FOREIGN KEY (related_project_id) REFERENCES projects (id) ON DELETE SET NULL
      )
    ''');

    // 6. learning_goals table
    await db.execute('''
      CREATE TABLE learning_goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        goal_type TEXT NOT NULL,
        target_count INTEGER NOT NULL DEFAULT 1,
        current_count INTEGER NOT NULL DEFAULT 0,
        is_completed INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        target_date TEXT
      )
    ''');

    // 7. placement_topics table
    await db.execute('''
      CREATE TABLE placement_topics (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        track TEXT NOT NULL,
        topic_name TEXT NOT NULL,
        category TEXT,
        problems_solved INTEGER NOT NULL DEFAULT 0,
        problems_attempted INTEGER NOT NULL DEFAULT 0,
        practice_links TEXT,
        notes TEXT,
        difficulty_level TEXT NOT NULL DEFAULT 'Medium',
        completion_status TEXT NOT NULL DEFAULT 'Not Started',
        updated_at TEXT NOT NULL
      )
    ''');

    // 8. interview_questions table
    await db.execute('''
      CREATE TABLE interview_questions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        question TEXT NOT NULL,
        answer TEXT,
        status TEXT NOT NULL DEFAULT 'Not Started',
        updated_at TEXT NOT NULL
      )
    ''');

    // 9. job_applications table
    await db.execute('''
      CREATE TABLE job_applications (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_name TEXT NOT NULL,
        role TEXT NOT NULL,
        application_date TEXT NOT NULL,
        application_deadline TEXT,
        status TEXT NOT NULL DEFAULT 'Applied',
        job_description_url TEXT,
        required_skills TEXT,
        interview_date TEXT,
        notes TEXT,
        updated_at TEXT NOT NULL
      )
    ''');

    // 10. education table
    await db.execute('''
      CREATE TABLE education (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        institution TEXT NOT NULL,
        degree TEXT NOT NULL,
        field_of_study TEXT NOT NULL,
        start_year TEXT NOT NULL,
        end_year TEXT NOT NULL,
        grade_or_cgpa TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // 11. achievements table
    await db.execute('''
      CREATE TABLE achievements (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT,
        date_achieved TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    // Indexes for performance
    await db
        .execute('CREATE INDEX idx_skills_category ON skills (category);');
    await db.execute(
        'CREATE INDEX idx_skills_progress ON skills (progress_percentage);');
    await db
        .execute('CREATE INDEX idx_projects_status ON projects (status);');
    await db.execute('CREATE INDEX idx_tasks_due_date ON tasks (due_date);');
    await db.execute(
        'CREATE INDEX idx_tasks_is_completed ON tasks (is_completed);');
    await db.execute(
        'CREATE INDEX idx_placement_track ON placement_topics (track);');
    await db.execute(
        'CREATE INDEX idx_placement_status ON placement_topics (completion_status);');
    await db.execute(
        'CREATE INDEX idx_interview_status ON interview_questions (status);');
    await db
        .execute('CREATE INDEX idx_job_status ON job_applications (status);');

    // Create v2 tables (AI modules)
    await _executeCreateV2(db);

    // Create v3 tables (Notes & Study Planner)
    await _executeCreateV3(db);

    // Create v4 tables (Productivity, Focus, Recurring & Notifications)
    await _executeCreateV4(db);

    // Create v5 tables (Habits & Habit Tracking)
    await _executeCreateV5(db);

    // Create v6 sync metadata & columns
    await _ensureV6SyncSchema(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _ensureV2Tables(db);
    }
    if (oldVersion < 3) {
      await _ensureV3Tables(db);
    }
    if (oldVersion < 4) {
      await _ensureV4Tables(db);
    }
    if (oldVersion < 5) {
      await _ensureV5Tables(db);
    }
    if (oldVersion < 6) {
      await _ensureV6SyncSchema(db);
    }
  }

  static Future<void> _executeCreateV2(dynamic executor) async {
    // 12. ai_roadmaps table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS ai_roadmaps (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        target_role TEXT NOT NULL,
        skill_level TEXT NOT NULL DEFAULT 'Beginner',
        overall_progress REAL NOT NULL DEFAULT 0.0,
        summary TEXT,
        skill_gaps TEXT,
        is_ai_generated INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // 13. ai_roadmap_nodes table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS ai_roadmap_nodes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        roadmap_id INTEGER NOT NULL,
        level TEXT NOT NULL DEFAULT 'Beginner',
        topic_title TEXT NOT NULL,
        description TEXT,
        category TEXT,
        estimated_days INTEGER NOT NULL DEFAULT 3,
        resource_title TEXT,
        resource_url TEXT,
        is_completed INTEGER NOT NULL DEFAULT 0,
        completed_at TEXT,
        order_index INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        FOREIGN KEY (roadmap_id) REFERENCES ai_roadmaps (id) ON DELETE CASCADE
      )
    ''');

    // 14. github_profile table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS github_profile (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        name TEXT,
        avatar_url TEXT,
        bio TEXT,
        public_repos INTEGER NOT NULL DEFAULT 0,
        public_gists INTEGER NOT NULL DEFAULT 0,
        followers INTEGER NOT NULL DEFAULT 0,
        following INTEGER NOT NULL DEFAULT 0,
        html_url TEXT,
        connected_at TEXT NOT NULL,
        last_synced_at TEXT
      )
    ''');

    // 15. github_repositories table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS github_repositories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        repo_id INTEGER NOT NULL UNIQUE,
        name TEXT NOT NULL,
        full_name TEXT NOT NULL,
        description TEXT,
        html_url TEXT NOT NULL,
        language TEXT,
        stargazers_count INTEGER NOT NULL DEFAULT 0,
        forks_count INTEGER NOT NULL DEFAULT 0,
        open_issues_count INTEGER NOT NULL DEFAULT 0,
        is_fork INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT,
        is_imported_to_portfolio INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // 16. github_commits_cache table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS github_commits_cache (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        repo_name TEXT NOT NULL,
        message TEXT NOT NULL,
        commit_date TEXT NOT NULL,
        commit_url TEXT,
        author_name TEXT
      )
    ''');

    // 17. mock_interviews table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS mock_interviews (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        job_role TEXT NOT NULL,
        category TEXT NOT NULL,
        difficulty TEXT NOT NULL DEFAULT 'Intermediate',
        total_questions INTEGER NOT NULL DEFAULT 5,
        completed_questions INTEGER NOT NULL DEFAULT 0,
        overall_score REAL NOT NULL DEFAULT 0.0,
        status TEXT NOT NULL DEFAULT 'In Progress',
        feedback_summary TEXT,
        strengths TEXT,
        weaknesses TEXT,
        recommended_topics TEXT,
        is_ai_evaluated INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        completed_at TEXT
      )
    ''');

    // 18. mock_interview_answers table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS mock_interview_answers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        interview_id INTEGER NOT NULL,
        question_index INTEGER NOT NULL,
        question TEXT NOT NULL,
        user_answer TEXT,
        expected_points TEXT,
        score REAL NOT NULL DEFAULT 0.0,
        feedback TEXT,
        improvement_tips TEXT,
        rubrics_json TEXT,
        FOREIGN KEY (interview_id) REFERENCES mock_interviews (id) ON DELETE CASCADE
      )
    ''');

    // 19. career_chat_sessions table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS career_chat_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // 20. career_chat_messages table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS career_chat_messages (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_id INTEGER NOT NULL,
        sender TEXT NOT NULL,
        content TEXT NOT NULL,
        action_type TEXT,
        action_payload TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (session_id) REFERENCES career_chat_sessions (id) ON DELETE CASCADE
      )
    ''');

    // V2 Indexes
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_roadmap_role ON ai_roadmaps (target_role);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_roadmap_nodes_road ON ai_roadmap_nodes (roadmap_id);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_mock_interviews_role ON mock_interviews (job_role);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_mock_answers_interview ON mock_interview_answers (interview_id);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_chat_messages_session ON career_chat_messages (session_id);');
  }

  Future<void> _ensureV2Tables(Database db) async {
    await _executeCreateV2(db);
    try {
      await db.execute(
          'ALTER TABLE ai_roadmaps ADD COLUMN is_ai_generated INTEGER DEFAULT 0;');
    } catch (_) {}
    try {
      await db.execute(
          'ALTER TABLE mock_interviews ADD COLUMN is_ai_evaluated INTEGER DEFAULT 0;');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE projects ADD COLUMN vercel_url TEXT;');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE projects ADD COLUMN render_url TEXT;');
    } catch (_) {}
  }

  static Future<void> _executeCreateV3(dynamic executor) async {
    // 21. notes table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        content TEXT NOT NULL,
        category TEXT NOT NULL,
        linked_skill_name TEXT,
        is_pinned INTEGER NOT NULL DEFAULT 0,
        color_tag TEXT NOT NULL DEFAULT 'purple',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // 22. planner_events table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS planner_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT,
        event_type TEXT NOT NULL,
        target_date TEXT NOT NULL,
        start_time TEXT,
        end_time TEXT,
        is_completed INTEGER NOT NULL DEFAULT 0,
        priority TEXT NOT NULL DEFAULT 'Medium',
        reminder_minutes_before INTEGER,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // V3 Indexes
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_notes_category ON notes (category);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_notes_is_pinned ON notes (is_pinned);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_planner_target_date ON planner_events (target_date);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_planner_event_type ON planner_events (event_type);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_planner_is_completed ON planner_events (is_completed);');
  }

  Future<void> _ensureV3Tables(Database db) async {
    await _executeCreateV3(db);
    try {
      await db.execute(
          'ALTER TABLE planner_events ADD COLUMN reminder_minutes_before INTEGER;');
    } catch (_) {}
    try {
      await db.execute(
          'ALTER TABLE tasks ADD COLUMN early_reminder_minutes INTEGER;');
    } catch (_) {}
    try {
      await db.execute(
          'ALTER TABLE mock_interview_answers ADD COLUMN rubrics_json TEXT;');
    } catch (_) {}
  }

  static Future<void> _executeCreateV4(dynamic executor) async {
    // 23. task_reminders table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS task_reminders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER NOT NULL,
        notification_id INTEGER NOT NULL,
        reminder_date_time TEXT NOT NULL,
        minutes_before INTEGER,
        repeat_interval TEXT,
        is_triggered INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (task_id) REFERENCES tasks (id) ON DELETE CASCADE
      )
    ''');

    // 24. recurring_tasks table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS recurring_tasks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT,
        category TEXT NOT NULL,
        priority TEXT NOT NULL,
        frequency TEXT NOT NULL,
        custom_interval_days INTEGER DEFAULT 1,
        start_date TEXT NOT NULL,
        due_time TEXT,
        last_generated_date TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        tags TEXT
      )
    ''');

    // 25. focus_sessions table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS focus_sessions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        task_id INTEGER,
        task_title TEXT,
        duration_minutes INTEGER NOT NULL,
        started_at TEXT NOT NULL,
        completed_at TEXT NOT NULL,
        session_type TEXT NOT NULL,
        notes TEXT,
        FOREIGN KEY (task_id) REFERENCES tasks (id) ON DELETE SET NULL
      )
    ''');

    // 26. daily_goals table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS daily_goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        target_date TEXT NOT NULL,
        goal_text TEXT NOT NULL,
        target_minutes INTEGER NOT NULL DEFAULT 0,
        completed_minutes INTEGER NOT NULL DEFAULT 0,
        is_completed INTEGER NOT NULL DEFAULT 0,
        priority INTEGER NOT NULL DEFAULT 1
      )
    ''');

    // 27. notifications table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS notifications (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        message TEXT NOT NULL,
        category TEXT NOT NULL,
        payload TEXT,
        created_at TEXT NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // V4 Indexes
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_task_reminders_task ON task_reminders (task_id);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_task_reminders_notif ON task_reminders (notification_id);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_recurring_tasks_active ON recurring_tasks (is_active);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_focus_sessions_started ON focus_sessions (started_at);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_daily_goals_target ON daily_goals (target_date);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_notifications_created ON notifications (created_at);');
    await executor.execute(
        'CREATE INDEX IF NOT EXISTS idx_notifications_is_read ON notifications (is_read);');
    try {
      await executor.execute(
          'CREATE INDEX IF NOT EXISTS idx_tasks_status ON tasks (status);');
    } catch (_) {}
  }

  Future<void> _ensureV4Tables(Database db) async {
    try {
      await db.execute('ALTER TABLE tasks ADD COLUMN start_date TEXT;');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE tasks ADD COLUMN start_time TEXT;');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE tasks ADD COLUMN due_time TEXT;');
    } catch (_) {}
    try {
      await db.execute(
          'ALTER TABLE tasks ADD COLUMN estimated_duration_minutes INTEGER DEFAULT 30;');
    } catch (_) {}
    try {
      await db.execute(
          "ALTER TABLE tasks ADD COLUMN repeat_frequency TEXT DEFAULT 'None';");
    } catch (_) {}
    try {
      await db.execute(
          "ALTER TABLE tasks ADD COLUMN status TEXT DEFAULT 'Not Started';");
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE tasks ADD COLUMN tags TEXT;');
    } catch (_) {}
    await _executeCreateV4(db);
  }

  static Future<void> _executeCreateV5(dynamic executor) async {
    // 28. habits table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS habits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        description TEXT,
        category TEXT NOT NULL DEFAULT 'General',
        frequency TEXT NOT NULL DEFAULT 'daily',
        target_days_per_week INTEGER DEFAULT 7,
        color_hex TEXT DEFAULT '#7C3AED',
        icon_name TEXT DEFAULT 'check_circle',
        created_at TEXT NOT NULL,
        is_archived INTEGER NOT NULL DEFAULT 0
      )
    ''');

    // 29. habit_logs table
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS habit_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        habit_id INTEGER NOT NULL,
        completed_date TEXT NOT NULL,
        completed_at TEXT NOT NULL,
        notes TEXT,
        FOREIGN KEY (habit_id) REFERENCES habits (id) ON DELETE CASCADE
      )
    ''');

    // V5 Indexes
    try {
      await executor.execute(
          'CREATE INDEX IF NOT EXISTS idx_habit_logs_habit ON habit_logs (habit_id);');
      await executor.execute(
          'CREATE INDEX IF NOT EXISTS idx_habit_logs_date ON habit_logs (completed_date);');
      await executor.execute(
          'CREATE INDEX IF NOT EXISTS idx_habits_archived ON habits (is_archived);');
    } catch (_) {}
  }

  Future<void> _ensureV5Tables(Database db) async {
    try {
      await db.execute('ALTER TABLE tasks ADD COLUMN associated_roadmap TEXT;');
    } catch (_) {}
    await _executeCreateV5(db);
  }

  Future<void> _ensureV6SyncSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_outbox (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        table_name TEXT NOT NULL,
        sync_id TEXT NOT NULL,
        operation TEXT NOT NULL,
        payload_json TEXT,
        created_at TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        UNIQUE(table_name, sync_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_tombstones (
        sync_id TEXT PRIMARY KEY,
        table_name TEXT NOT NULL,
        deleted_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_metadata (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    for (final table in syncedTables) {
      try {
        await db.execute('ALTER TABLE $table ADD COLUMN sync_id TEXT;');
      } catch (_) {}
      try {
        await db.execute('ALTER TABLE $table ADD COLUMN updated_at TEXT;');
      } catch (_) {}
      try {
        await db.execute(
            "ALTER TABLE $table ADD COLUMN sync_status TEXT DEFAULT 'pending';");
      } catch (_) {}
      try {
        await db.execute(
            'CREATE UNIQUE INDEX IF NOT EXISTS idx_${table}_sync_id ON $table (sync_id);');
      } catch (_) {}

      // Backfill sync_id and updated_at for any pre-existing offline records
      try {
        final missing = await db.query(
          table,
          where: 'sync_id IS NULL OR sync_id = ?',
          whereArgs: [''],
        );
        final nowIso = DateTime.now().toUtc().toIso8601String();
        for (final row in missing) {
          final id = row['id'];
          if (id == null) continue;
          final syncId = _uuid.v4();
          final existingUpdatedAt = row['updated_at'] as String?;
          final updatedAt = (existingUpdatedAt != null &&
                  existingUpdatedAt.isNotEmpty)
              ? existingUpdatedAt
              : nowIso;
          await db.update(
            table,
            {
              'sync_id': syncId,
              'updated_at': updatedAt,
              'sync_status': 'pending',
            },
            where: 'id = ?',
            whereArgs: [id],
          );
          await _enqueueRowSnapshot(
            db,
            table,
            id as int,
            syncId: syncId,
            updatedAt: updatedAt,
          );
        }
      } catch (_) {}
    }
  }

  /// Records an insert or update on [tableName] row [rowId] into `sync_outbox`.
  Future<void> recordRowChanged(
    String tableName,
    int rowId, {
    DatabaseExecutor? executor,
  }) async {
    if (suppressOutboxRecording || rowId <= 0) return;
    final db = executor ?? await database;
    final rows =
        await db.query(tableName, where: 'id = ?', whereArgs: [rowId], limit: 1);
    if (rows.isEmpty) return;

    final row = rows.first;
    final existingSyncId = row['sync_id'] as String?;
    final syncId =
        (existingSyncId != null && existingSyncId.isNotEmpty)
            ? existingSyncId
            : _uuid.v4();
    final nowIso = DateTime.now().toUtc().toIso8601String();

    await db.update(
      tableName,
      {
        'sync_id': syncId,
        'updated_at': nowIso,
        'sync_status': 'pending',
      },
      where: 'id = ?',
      whereArgs: [rowId],
    );

    await _enqueueRowSnapshot(
      db,
      tableName,
      rowId,
      syncId: syncId,
      updatedAt: nowIso,
    );
    onOutboxQueued?.call();
  }

  /// Records updates on all rows matching [where] into `sync_outbox`.
  Future<void> recordWhereChanged(
    String tableName, {
    String? where,
    List<Object?>? whereArgs,
    DatabaseExecutor? executor,
  }) async {
    if (suppressOutboxRecording) return;
    final db = executor ?? await database;
    final rows = await db.query(
      tableName,
      columns: ['id'],
      where: where,
      whereArgs: whereArgs,
    );
    for (final r in rows) {
      final id = r['id'] as int?;
      if (id != null) {
        await recordRowChanged(tableName, id, executor: db);
      }
    }
  }

  /// Must be called BEFORE `delete` executes so deleted rows' `sync_id`s are
  /// captured as tombstones and queued for cloud deletion.
  Future<void> recordDeletesBeforeDelete(
    String tableName, {
    String? where,
    List<Object?>? whereArgs,
    DatabaseExecutor? executor,
  }) async {
    if (suppressOutboxRecording) return;
    final db = executor ?? await database;
    final rows = await db.query(
      tableName,
      columns: ['id', 'sync_id'],
      where: where,
      whereArgs: whereArgs,
    );
    if (rows.isEmpty) return;

    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final r in rows) {
      final syncId = r['sync_id'] as String?;
      if (syncId == null || syncId.isEmpty) continue;
      await db.insert(
        'sync_tombstones',
        {
          'sync_id': syncId,
          'table_name': tableName,
          'deleted_at': nowIso,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await db.insert(
        'sync_outbox',
        {
          'table_name': tableName,
          'sync_id': syncId,
          'operation': 'delete',
          'payload_json': jsonEncode({'sync_id': syncId, 'updated_at': nowIso}),
          'created_at': nowIso,
          'retry_count': 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    onOutboxQueued?.call();
  }

  Future<void> _enqueueRowSnapshot(
    DatabaseExecutor db,
    String tableName,
    int rowId, {
    required String syncId,
    required String updatedAt,
  }) async {
    final rows =
        await db.query(tableName, where: 'id = ?', whereArgs: [rowId], limit: 1);
    if (rows.isEmpty) return;

    final payload = Map<String, dynamic>.from(rows.first);
    payload.remove('id');
    payload.remove('sync_status');
    payload['sync_id'] = syncId;
    payload['updated_at'] = updatedAt;

    // Resolve parent integer FKs into portable parent sync_ids
    final fkSpec = foreignKeyMappings[tableName];
    if (fkSpec != null) {
      for (final entry in fkSpec.entries) {
        final localCol = entry.key;
        final parentTable = entry.value[0];
        final remoteKey = entry.value[1];
        final localParentId = payload[localCol];
        if (localParentId is int) {
          final parentRows = await db.query(
            parentTable,
            columns: ['sync_id'],
            where: 'id = ?',
            whereArgs: [localParentId],
            limit: 1,
          );
          if (parentRows.isNotEmpty) {
            payload[remoteKey] = parentRows.first['sync_id'];
          }
        }
        payload.remove(localCol);
      }
    }

    await db.insert(
      'sync_outbox',
      {
        'table_name': tableName,
        'sync_id': syncId,
        'operation': 'upsert',
        'payload_json': jsonEncode(payload),
        'created_at': updatedAt,
        'retry_count': 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Queues every existing local row without a synced status so initial sign-in
  /// uploads any pre-existing offline records to the cloud.
  Future<void> enqueueAllUnsyncedRows({bool force = false}) async {
    final db = await database;
    const backfillKey = 'initial_unsynced_backfill_done';
    if (!force) {
      try {
        final meta = await db.query(
          'sync_metadata',
          columns: ['value'],
          where: 'key = ?',
          whereArgs: [backfillKey],
          limit: 1,
        );
        if (meta.isNotEmpty && meta.first['value'] == '1') {
          return;
        }
      } catch (_) {}
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final table in syncedTables) {
      try {
        final rows = await db.query(
          table,
          where: 'sync_status IS NULL OR sync_status != ?',
          whereArgs: ['synced'],
        );
        for (final row in rows) {
          final id = row['id'] as int?;
          if (id == null) continue;
          var syncId = row['sync_id'] as String?;
          if (syncId == null || syncId.isEmpty) {
            syncId = _uuid.v4();
            await db.update(
              table,
              {'sync_id': syncId, 'updated_at': nowIso},
              where: 'id = ?',
              whereArgs: [id],
            );
          }
          await _enqueueRowSnapshot(
            db,
            table,
            id,
            syncId: syncId,
            updatedAt: (row['updated_at'] as String?) ?? nowIso,
          );
        }
      } catch (_) {}
    }

    try {
      await db.insert(
        'sync_metadata',
        {'key': backfillKey, 'value': '1'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  /// Clears all application data from the SQLite tables.
  Future<void> clearAllData() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('sync_outbox');
      await txn.delete('sync_tombstones');
      await txn.delete('sync_metadata');
      await txn.delete('habit_logs');
      await txn.delete('habits');
      await txn.delete('notifications');
      await txn.delete('daily_goals');
      await txn.delete('focus_sessions');
      await txn.delete('recurring_tasks');
      await txn.delete('task_reminders');
      await txn.delete('planner_events');
      await txn.delete('notes');
      await txn.delete('career_chat_messages');
      await txn.delete('career_chat_sessions');
      await txn.delete('mock_interview_answers');
      await txn.delete('mock_interviews');
      await txn.delete('github_commits_cache');
      await txn.delete('github_repositories');
      await txn.delete('github_profile');
      await txn.delete('ai_roadmap_nodes');
      await txn.delete('ai_roadmaps');
      await txn.delete('achievements');
      await txn.delete('education');
      await txn.delete('job_applications');
      await txn.delete('interview_questions');
      await txn.delete('placement_topics');
      await txn.delete('learning_goals');
      await txn.delete('tasks');
      await txn.delete('projects');
      await txn.delete('certificates');
      await txn.delete('skills');
      await txn.delete('student_profile');
    });
  }

  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }
}
