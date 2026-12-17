import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';
import '../core/utils/streak_calculator.dart';
import '../models/task_model.dart';
import '../models/learning_goal.dart';

class TasksRepository {
  final DatabaseHelper _dbHelper;

  TasksRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<TaskModel>> getAllTasks({
    String? category,
    String? priority,
    bool? isCompleted,
    String? status,
    String? searchQuery,
    int? relatedProjectId,
    String? associatedRoadmap,
    String sortBy = 'due_date_asc',
  }) async {
    final db = await _dbHelper.database;
    String? whereClause;
    List<dynamic> whereArgs = [];

    if (category != null && category.isNotEmpty && category != 'All') {
      whereClause = 'category = ?';
      whereArgs.add(category);
    }

    if (priority != null && priority.isNotEmpty && priority != 'All') {
      final pCond = 'priority = ?';
      whereClause = whereClause == null ? pCond : '$whereClause AND $pCond';
      whereArgs.add(priority);
    }

    if (status != null && status.isNotEmpty && status != 'All') {
      final stCond = 'status = ?';
      whereClause = whereClause == null ? stCond : '$whereClause AND $stCond';
      whereArgs.add(status);
    }

    if (isCompleted != null) {
      final cCond = 'is_completed = ?';
      whereClause = whereClause == null ? cCond : '$whereClause AND $cCond';
      whereArgs.add(isCompleted ? 1 : 0);
    }

    if (relatedProjectId != null) {
      final prCond = 'related_project_id = ?';
      whereClause = whereClause == null ? prCond : '$whereClause AND $prCond';
      whereArgs.add(relatedProjectId);
    }

    if (associatedRoadmap != null && associatedRoadmap.isNotEmpty) {
      final rmCond = 'associated_roadmap = ?';
      whereClause = whereClause == null ? rmCond : '$whereClause AND $rmCond';
      whereArgs.add(associatedRoadmap);
    }

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final sCond = '(title LIKE ? OR description LIKE ? OR tags LIKE ?)';
      whereClause = whereClause == null ? sCond : '$whereClause AND $sCond';
      whereArgs.add('%${searchQuery.trim()}%');
      whereArgs.add('%${searchQuery.trim()}%');
      whereArgs.add('%${searchQuery.trim()}%');
    }

    String orderBy;
    switch (sortBy) {
      case 'due_date_desc':
        orderBy = 'due_date DESC';
        break;
      case 'priority_desc':
        orderBy =
            "CASE priority WHEN 'Urgent' THEN 1 WHEN 'High' THEN 2 WHEN 'Medium' THEN 3 WHEN 'Low' THEN 4 ELSE 5 END ASC, due_date ASC";
        break;
      case 'title_asc':
        orderBy = 'title ASC';
        break;
      case 'due_date_asc':
      default:
        orderBy = 'due_date ASC';
        break;
    }

    final results = await db.query(
      'tasks',
      where: whereClause,
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: orderBy,
    );

    return results.map((m) => TaskModel.fromMap(m)).toList();
  }

  Future<TaskModel?> getTaskById(int id) async {
    final db = await _dbHelper.database;
    final results = await db.query('tasks', where: 'id = ?', whereArgs: [id]);
    if (results.isEmpty) return null;
    return TaskModel.fromMap(results.first);
  }

  Future<int> addTask(TaskModel task) async {
    final db = await _dbHelper.database;
    await StreakCalculator.recordTodayActive();
    final id = await db.insert('tasks', task.toMap());
    await _dbHelper.recordRowChanged('tasks', id);
    return id;
  }

  Future<int> updateTask(TaskModel task) async {
    final db = await _dbHelper.database;
    await StreakCalculator.recordTodayActive();
    final res = await db.update(
      'tasks',
      task.toMap(),
      where: 'id = ?',
      whereArgs: [task.id],
    );
    if (task.id != null) {
      await _dbHelper.recordRowChanged('tasks', task.id!);
    }
    return res;
  }

  Future<int> toggleTaskComplete(int id, bool currentStatus) async {
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    await StreakCalculator.recordTodayActive();
    final newCompleted = !currentStatus;
    final newStatus = newCompleted ? 'Completed' : 'In Progress';

    final res = await db.update(
      'tasks',
      {
        'is_completed': newCompleted ? 1 : 0,
        'status': newStatus,
        'completed_at': newCompleted ? now : null,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await _dbHelper.recordRowChanged('tasks', id);

    if (newCompleted) {
      await _onTaskCompleted(id);
    }
    return res;
  }

  Future<int> restoreTask(int id) async {
    final db = await _dbHelper.database;
    final res = await db.update(
      'tasks',
      {
        'is_completed': 0,
        'status': 'In Progress',
        'completed_at': null,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await _dbHelper.recordRowChanged('tasks', id);
    return res;
  }

  Future<int> duplicateTask(int id) async {
    final task = await getTaskById(id);
    if (task == null) return -1;

    final copy = task.copyWith(
      id: null,
      title: '${task.title} (Copy)',
      isCompleted: false,
      status: 'Not Started',
      completedAt: null,
      creationDate: DateTime.now().toIso8601String(),
      clearReminderDateTime: true,
      clearEarlyReminderMinutes: true,
      clearCustomReminderDateTime: true,
      reminderOffsetsMinutes: const [],
    );
    return await addTask(copy);
  }

  Future<int> bulkCompleteTasks(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    final now = DateTime.now().toIso8601String();
    await StreakCalculator.recordTodayActive();

    int count = 0;
    for (final id in ids) {
      count += await db.update(
        'tasks',
        {
          'is_completed': 1,
          'status': 'Completed',
          'completed_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await _dbHelper.recordRowChanged('tasks', id);
      await _onTaskCompleted(id);
    }
    return count;
  }

  Future<int> bulkDeleteTasks(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final db = await _dbHelper.database;
    int count = 0;
    for (final id in ids) {
      await deleteTaskReminders(id);
      await _dbHelper.recordDeletesBeforeDelete(
        'tasks',
        where: 'id = ?',
        whereArgs: [id],
      );
      count += await db.delete('tasks', where: 'id = ?', whereArgs: [id]);
    }
    return count;
  }

  Future<int> deleteTask(int id) async {
    final db = await _dbHelper.database;
    await deleteTaskReminders(id);
    await _dbHelper.recordDeletesBeforeDelete(
      'tasks',
      where: 'id = ?',
      whereArgs: [id],
    );
    return await db.delete('tasks', where: 'id = ?', whereArgs: [id]);
  }

  /// Learning integration: completing a task updates linked Skill progress
  Future<void> _onTaskCompleted(int taskId) async {
    try {
      final task = await getTaskById(taskId);
      if (task == null) return;

      final db = await _dbHelper.database;
      // 1. Skill progress boost
      if (task.relatedSkillId != null) {
        final skillRes = await db.query(
          'skills',
          where: 'id = ?',
          whereArgs: [task.relatedSkillId],
        );
        if (skillRes.isNotEmpty) {
          final currentProg =
              (skillRes.first['progress_percentage'] as num?)?.toDouble() ?? 0.0;
          final updatedProg = (currentProg + 5.0).clamp(0.0, 100.0);
          await db.update(
            'skills',
            {
              'progress_percentage': updatedProg,
              'updated_at': DateTime.now().toIso8601String(),
            },
            where: 'id = ?',
            whereArgs: [task.relatedSkillId],
          );
          await _dbHelper.recordRowChanged('skills', task.relatedSkillId!);
        }
      }

      // 2. DSA practice integration
      if (task.category == 'DSA' || task.category == 'Coding Practice') {
        final topicRes = await db.query(
          'placement_topics',
          where: 'track = ?',
          whereArgs: ['DSA'],
          limit: 1,
        );
        if (topicRes.isNotEmpty) {
          final topicId = topicRes.first['id'] as int;
          final currentSolved =
              topicRes.first['problems_solved'] as int? ?? 0;
          await db.update(
            'placement_topics',
            {
              'problems_solved': currentSolved + 1,
              'updated_at': DateTime.now().toIso8601String(),
            },
            where: 'id = ?',
            whereArgs: [topicId],
          );
          await _dbHelper.recordRowChanged('placement_topics', topicId);
        }
      }
    } catch (_) {}
  }

  // --- Task Reminders in SQLite ---
  Future<void> saveTaskReminders(
      int taskId, List<Map<String, dynamic>> reminders) async {
    final db = await _dbHelper.database;
    await _dbHelper.recordDeletesBeforeDelete(
      'task_reminders',
      where: 'task_id = ?',
      whereArgs: [taskId],
    );
    await db.delete('task_reminders', where: 'task_id = ?', whereArgs: [taskId]);
    for (final r in reminders) {
      final remId = await db.insert('task_reminders', {
        'task_id': taskId,
        'notification_id': r['notification_id'],
        'reminder_date_time': r['reminder_date_time'],
        'minutes_before': r['minutes_before'],
        'repeat_interval': r['repeat_interval'] ?? 'None',
        'is_triggered': 0,
      });
      await _dbHelper.recordRowChanged('task_reminders', remId);
    }
  }

  Future<List<Map<String, dynamic>>> getTaskReminders(int taskId) async {
    final db = await _dbHelper.database;
    return await db.query(
      'task_reminders',
      where: 'task_id = ?',
      whereArgs: [taskId],
    );
  }

  Future<List<Map<String, dynamic>>> getAllPendingReminders() async {
    final db = await _dbHelper.database;
    return await db.query(
      'task_reminders',
      where: 'is_triggered = 0',
    );
  }

  Future<List<Map<String, dynamic>>> getUpcomingTaskReminders() async {
    final db = await _dbHelper.database;
    return await db.rawQuery(
      '''
      SELECT tr.id AS reminder_id,
             tr.task_id,
             tr.notification_id,
             tr.reminder_date_time,
             tr.minutes_before,
             tr.repeat_interval,
             t.title,
             t.description,
             t.category,
             t.due_date,
             t.due_time
      FROM task_reminders tr
      JOIN tasks t ON t.id = tr.task_id
      WHERE tr.is_triggered = 0
        AND t.is_completed = 0
        AND t.status != 'Cancelled'
      ORDER BY tr.reminder_date_time ASC
      ''',
    );
  }

  Future<void> updateTaskReminderTime(
    int reminderId, {
    required DateTime reminderDateTime,
    required int notificationId,
  }) async {
    final db = await _dbHelper.database;
    await db.update(
      'task_reminders',
      {
        'reminder_date_time': reminderDateTime.toIso8601String(),
        'notification_id': notificationId,
        'is_triggered': 0,
      },
      where: 'id = ?',
      whereArgs: [reminderId],
    );
    await _dbHelper.recordRowChanged('task_reminders', reminderId);
  }

  Future<int> deleteTaskReminderById(int reminderId) async {
    final db = await _dbHelper.database;
    await _dbHelper.recordDeletesBeforeDelete(
      'task_reminders',
      where: 'id = ?',
      whereArgs: [reminderId],
    );
    return await db.delete(
      'task_reminders',
      where: 'id = ?',
      whereArgs: [reminderId],
    );
  }

  Future<List<Map<String, dynamic>>> getDueTaskReminders() async {
    final db = await _dbHelper.database;
    return await db.rawQuery(
      '''
      SELECT tr.id AS reminder_id,
             tr.task_id,
             tr.notification_id,
             tr.reminder_date_time,
             tr.minutes_before,
             t.title,
             t.description,
             t.category
      FROM task_reminders tr
      JOIN tasks t ON t.id = tr.task_id
      WHERE tr.is_triggered = 0
        AND tr.reminder_date_time <= ?
        AND t.is_completed = 0
      ORDER BY tr.reminder_date_time ASC
      ''',
      [DateTime.now().toIso8601String()],
    );
  }

  Future<int> markTaskReminderTriggered(int reminderId) async {
    final db = await _dbHelper.database;
    final res = await db.update(
      'task_reminders',
      {'is_triggered': 1},
      where: 'id = ?',
      whereArgs: [reminderId],
    );
    await _dbHelper.recordRowChanged('task_reminders', reminderId);
    return res;
  }

  Future<int> deleteTaskReminders(int taskId) async {
    final db = await _dbHelper.database;
    await _dbHelper.recordDeletesBeforeDelete(
      'task_reminders',
      where: 'task_id = ?',
      whereArgs: [taskId],
    );
    return await db.delete(
      'task_reminders',
      where: 'task_id = ?',
      whereArgs: [taskId],
    );
  }

  Future<Map<String, int>> getTaskCounts() async {
    final db = await _dbHelper.database;
    final completedCount = Sqflite.firstIntValue(
          await db
              .rawQuery('SELECT COUNT(*) FROM tasks WHERE is_completed = 1'),
        ) ??
        0;
    final pendingCount = Sqflite.firstIntValue(
          await db
              .rawQuery('SELECT COUNT(*) FROM tasks WHERE is_completed = 0'),
        ) ??
        0;
    final totalCount = completedCount + pendingCount;

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day).toIso8601String();
    final todayEnd =
        DateTime(now.year, now.month, now.day, 23, 59, 59).toIso8601String();

    final todayCount = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM tasks WHERE is_completed = 0 AND due_date >= ? AND due_date <= ?',
            [todayStart, todayEnd],
          ),
        ) ??
        0;

    final overdueCount = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM tasks WHERE is_completed = 0 AND due_date < ?',
            [todayStart],
          ),
        ) ??
        0;

    final importantCount = Sqflite.firstIntValue(
          await db.rawQuery(
            "SELECT COUNT(*) FROM tasks WHERE is_completed = 0 AND (priority = 'High' OR priority = 'Urgent')",
          ),
        ) ??
        0;

    return {
      'completed': completedCount,
      'pending': pendingCount,
      'total': totalCount,
      'today': todayCount,
      'overdue': overdueCount,
      'important': importantCount,
    };
  }

  Future<List<TaskModel>> getUpcomingDeadlines({int limit = 4}) async {
    final db = await _dbHelper.database;
    final results = await db.query(
      'tasks',
      where: 'is_completed = 0',
      orderBy: 'due_date ASC',
      limit: limit,
    );
    return results.map((m) => TaskModel.fromMap(m)).toList();
  }

  // --- Learning Goals ---
  Future<List<LearningGoal>> getLearningGoals() async {
    final db = await _dbHelper.database;
    final results =
        await db.query('learning_goals', orderBy: 'created_at DESC');
    return results.map((m) => LearningGoal.fromMap(m)).toList();
  }

  Future<int> addLearningGoal(LearningGoal goal) async {
    final db = await _dbHelper.database;
    final id = await db.insert('learning_goals', goal.toMap());
    await _dbHelper.recordRowChanged('learning_goals', id);
    return id;
  }

  Future<int> updateLearningGoal(LearningGoal goal) async {
    final db = await _dbHelper.database;
    final res = await db.update(
      'learning_goals',
      goal.toMap(),
      where: 'id = ?',
      whereArgs: [goal.id],
    );
    if (goal.id != null) {
      await _dbHelper.recordRowChanged('learning_goals', goal.id!);
    }
    return res;
  }

  Future<int> incrementGoal(int id) async {
    final db = await _dbHelper.database;
    final goalRes =
        await db.query('learning_goals', where: 'id = ?', whereArgs: [id]);
    if (goalRes.isEmpty) return 0;
    final goal = LearningGoal.fromMap(goalRes.first);
    final newCount = goal.currentCount + 1;
    final isDone = newCount >= goal.targetCount;
    final res = await db.update(
      'learning_goals',
      {
        'current_count': newCount,
        'is_completed': isDone ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await _dbHelper.recordRowChanged('learning_goals', id);
    return res;
  }

  Future<int> deleteLearningGoal(int id) async {
    final db = await _dbHelper.database;
    await _dbHelper.recordDeletesBeforeDelete(
      'learning_goals',
      where: 'id = ?',
      whereArgs: [id],
    );
    return await db.delete('learning_goals', where: 'id = ?', whereArgs: [id]);
  }
}
