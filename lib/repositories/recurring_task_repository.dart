import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';
import '../models/recurring_task.dart';
import '../models/task_model.dart';
import 'tasks_repository.dart';

class RecurringTaskRepository {
  final DatabaseHelper _dbHelper;
  final TasksRepository _tasksRepo;

  RecurringTaskRepository({
    DatabaseHelper? dbHelper,
    TasksRepository? tasksRepo,
  })  : _dbHelper = dbHelper ?? DatabaseHelper.instance,
        _tasksRepo = tasksRepo ?? TasksRepository();

  Future<List<RecurringTask>> getAllRecurringTasks() async {
    final db = await _dbHelper.database;
    final results = await db.query(
      'recurring_tasks',
      orderBy: 'id DESC',
    );
    return results.map((m) => RecurringTask.fromMap(m)).toList();
  }

  Future<int> addRecurringTask(RecurringTask rt) async {
    final db = await _dbHelper.database;
    final id = await db.insert('recurring_tasks', rt.toMap());
    await _dbHelper.recordRowChanged('recurring_tasks', id);
    await generatePendingTasks();
    return id;
  }

  Future<int> updateRecurringTask(RecurringTask rt) async {
    final db = await _dbHelper.database;
    final res = await db.update(
      'recurring_tasks',
      rt.toMap(),
      where: 'id = ?',
      whereArgs: [rt.id],
    );
    if (rt.id != null) {
      await _dbHelper.recordRowChanged('recurring_tasks', rt.id!);
    }
    return res;
  }

  Future<int> deleteRecurringTask(int id) async {
    final db = await _dbHelper.database;
    await _dbHelper.recordDeletesBeforeDelete(
      'recurring_tasks',
      where: 'id = ?',
      whereArgs: [id],
    );
    return await db.delete('recurring_tasks', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> toggleActive(int id, bool currentActive) async {
    final db = await _dbHelper.database;
    final res = await db.update(
      'recurring_tasks',
      {'is_active': currentActive ? 0 : 1},
      where: 'id = ?',
      whereArgs: [id],
    );
    await _dbHelper.recordRowChanged('recurring_tasks', id);
    return res;
  }

  TaskModel buildTaskForDate(RecurringTask rt, DateTime date) {
    final parts = TaskModel.parseTimeParts(rt.dueTime);
    final hour = parts?.$1 ?? 18;
    final minute = parts?.$2 ?? 0;
    final due = DateTime(date.year, date.month, date.day, hour, minute);
    return TaskModel(
      title: rt.title,
      description: rt.description,
      category: rt.category,
      priority: rt.priority,
      dueDate: due.toIso8601String(),
      dueTime:
          '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}',
      repeatFrequency: rt.frequency,
      status: 'Not Started',
      tags: rt.tags,
    );
  }

  /// Automatically generates tasks from active recurring definitions without duplicates
  Future<int> generatePendingTasks() async {
    final db = await _dbHelper.database;
    final activeRecurring = await db.query(
      'recurring_tasks',
      where: 'is_active = 1',
    );

    int generatedCount = 0;
    final now = DateTime.now();
    final todayStr =
        "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

    for (final map in activeRecurring) {
      final rt = RecurringTask.fromMap(map);
      bool shouldGenerate = false;

      if (rt.lastGeneratedDate == null) {
        shouldGenerate = true;
      } else {
        final last = DateTime.tryParse(rt.lastGeneratedDate!);
        if (last != null) {
          final diffDays = now.difference(last).inDays;
          if (rt.frequency == 'Daily' && diffDays >= 1) {
            shouldGenerate = true;
          } else if (rt.frequency == 'Weekly' && diffDays >= 7) {
            shouldGenerate = true;
          } else if (rt.frequency == 'Monthly' && diffDays >= 30) {
            shouldGenerate = true;
          } else if (rt.frequency == 'Custom' &&
              diffDays >= rt.customIntervalDays) {
            shouldGenerate = true;
          }
        }
      }

      if (shouldGenerate) {
        // Prevent duplicate task for today
        final existing = await db.rawQuery(
          'SELECT COUNT(*) FROM tasks WHERE title = ? AND due_date LIKE ?',
          [rt.title, '$todayStr%'],
        );
        final count = Sqflite.firstIntValue(existing) ?? 0;

        if (count == 0) {
          final newTask = buildTaskForDate(rt, now);
          await _tasksRepo.addTask(newTask);
          generatedCount++;
        }

        // Update last generated date
        await db.update(
          'recurring_tasks',
          {'last_generated_date': todayStr},
          where: 'id = ?',
          whereArgs: [rt.id],
        );
        if (rt.id != null) {
          await _dbHelper.recordRowChanged('recurring_tasks', rt.id!);
        }
      }
    }

    return generatedCount;
  }
}
