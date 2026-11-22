import '../core/database/database_helper.dart';
import '../core/utils/streak_calculator.dart';
import '../models/daily_goal.dart';

class DailyGoalRepository {
  final DatabaseHelper _dbHelper;

  DailyGoalRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<DailyGoal>> getGoalsForDate(String targetDate) async {
    final db = await _dbHelper.database;
    final results = await db.query(
      'daily_goals',
      where: 'target_date = ?',
      whereArgs: [targetDate],
      orderBy: 'priority ASC, id ASC',
    );
    return results.map((m) => DailyGoal.fromMap(m)).toList();
  }

  Future<int> addGoal(DailyGoal goal) async {
    final db = await _dbHelper.database;
    await StreakCalculator.recordTodayActive();
    return await db.insert('daily_goals', goal.toMap());
  }

  Future<int> updateGoal(DailyGoal goal) async {
    final db = await _dbHelper.database;
    return await db.update(
      'daily_goals',
      goal.toMap(),
      where: 'id = ?',
      whereArgs: [goal.id],
    );
  }

  Future<int> toggleGoalCompleted(int id, bool currentStatus) async {
    final db = await _dbHelper.database;
    await StreakCalculator.recordTodayActive();
    return await db.update(
      'daily_goals',
      {'is_completed': currentStatus ? 0 : 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> addCompletedMinutes(int id, int minutes) async {
    final db = await _dbHelper.database;
    final res = await db.query('daily_goals', where: 'id = ?', whereArgs: [id]);
    if (res.isEmpty) return 0;
    final goal = DailyGoal.fromMap(res.first);
    final newMinutes = goal.completedMinutes + minutes;
    final isDone = goal.targetMinutes > 0 && newMinutes >= goal.targetMinutes;

    return await db.update(
      'daily_goals',
      {
        'completed_minutes': newMinutes,
        if (isDone) 'is_completed': 1,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteGoal(int id) async {
    final db = await _dbHelper.database;
    return await db.delete('daily_goals', where: 'id = ?', whereArgs: [id]);
  }
}
