import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';
import '../core/utils/streak_calculator.dart';
import '../models/habit.dart';

class HabitRepository {
  final DatabaseHelper _dbHelper;

  HabitRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  static String get _todayKey => DateFormat('yyyy-MM-dd').format(DateTime.now());

  Future<List<Habit>> getAllHabits({bool includeArchived = false}) async {
    final db = await _dbHelper.database;

    final whereClause = includeArchived ? null : 'is_archived = 0';
    final rows = await db.query(
      'habits',
      where: whereClause,
      orderBy: 'id ASC',
    );

    if (rows.isEmpty && !includeArchived) {
      await seedDefaultHabits();
      return getAllHabits(includeArchived: false);
    }

    final today = _todayKey;
    final allLogs = await db.query('habit_logs', orderBy: 'completed_date DESC');

    // Group logs by habit_id
    final Map<int, List<String>> logsByHabit = {};
    for (final log in allLogs) {
      final hId = log['habit_id'] as int;
      final date = log['completed_date'] as String;
      logsByHabit.putIfAbsent(hId, () => []).add(date);
    }

    final List<Habit> results = [];
    for (final row in rows) {
      final id = row['id'] as int;
      final dates = logsByHabit[id] ?? [];
      final isDoneToday = dates.contains(today);

      final currentStreak = _calculateCurrentStreak(dates);
      final longestStreak = _calculateLongestStreak(dates);

      results.add(Habit.fromMap(
        row,
        isCompletedToday: isDoneToday,
        currentStreak: currentStreak,
        longestStreak: longestStreak,
        recentCompletedDates: dates.take(14).toList(),
      ));
    }

    return results;
  }

  Future<bool> toggleHabitToday(int habitId) async {
    final db = await _dbHelper.database;
    final today = _todayKey;

    final existing = await db.query(
      'habit_logs',
      where: 'habit_id = ? AND completed_date = ?',
      whereArgs: [habitId, today],
    );

    if (existing.isNotEmpty) {
      // Un-check
      await _dbHelper.recordDeletesBeforeDelete(
        'habit_logs',
        where: 'habit_id = ? AND completed_date = ?',
        whereArgs: [habitId, today],
      );
      await db.delete(
        'habit_logs',
        where: 'habit_id = ? AND completed_date = ?',
        whereArgs: [habitId, today],
      );
      return false;
    } else {
      // Check-in
      await StreakCalculator.recordTodayActive();
      final logId = await db.insert('habit_logs', {
        'habit_id': habitId,
        'completed_date': today,
        'completed_at': DateTime.now().toIso8601String(),
      });
      await _dbHelper.recordRowChanged('habit_logs', logId);
      return true;
    }
  }

  Future<int> addHabit(Habit habit) async {
    final db = await _dbHelper.database;
    final id = await db.insert('habits', habit.toMap());
    await _dbHelper.recordRowChanged('habits', id);
    return id;
  }

  Future<int> updateHabit(Habit habit) async {
    final db = await _dbHelper.database;
    final res = await db.update(
      'habits',
      habit.toMap(),
      where: 'id = ?',
      whereArgs: [habit.id],
    );
    if (habit.id != null) {
      await _dbHelper.recordRowChanged('habits', habit.id!);
    }
    return res;
  }

  Future<int> deleteHabit(int habitId) async {
    final db = await _dbHelper.database;
    await _dbHelper.recordDeletesBeforeDelete(
      'habit_logs',
      where: 'habit_id = ?',
      whereArgs: [habitId],
    );
    await db.delete('habit_logs', where: 'habit_id = ?', whereArgs: [habitId]);
    await _dbHelper.recordDeletesBeforeDelete(
      'habits',
      where: 'id = ?',
      whereArgs: [habitId],
    );
    return await db.delete('habits', where: 'id = ?', whereArgs: [habitId]);
  }

  Future<int> archiveHabit(int habitId) async {
    final db = await _dbHelper.database;
    final res = await db.update(
      'habits',
      {'is_archived': 1},
      where: 'id = ?',
      whereArgs: [habitId],
    );
    await _dbHelper.recordRowChanged('habits', habitId);
    return res;
  }

  Future<void> seedDefaultHabits() async {
    final db = await _dbHelper.database;
    final count = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM habits'),
    ) ?? 0;

    if (count > 0) return;

    final defaults = [
      Habit(
        title: 'Daily Coding Practice',
        description: 'Solve coding exercises, commit to GitHub, or build project modules',
        category: 'Coding',
        colorHex: '#7C3AED',
        iconName: 'code',
      ),
      Habit(
        title: 'DSA Problem Solving',
        description: 'Complete at least 1 LeetCode / GFG problem from SDE sheet',
        category: 'DSA',
        colorHex: '#8B5CF6',
        iconName: 'data_object',
      ),
      Habit(
        title: 'Tech Article / Doc Reading',
        description: 'Read engineering documentation, RFCs, or architecture articles',
        category: 'Study',
        colorHex: '#0EA5E9',
        iconName: 'menu_book',
      ),
      Habit(
        title: 'Core Subject Revision',
        description: 'Quick 20-min revision of OS, DBMS, Networks, or System Design',
        category: 'Study',
        colorHex: '#10B981',
        iconName: 'autorenew',
      ),
      Habit(
        title: 'Communication & Mock Verbal',
        description: 'STAR explanation out loud, elevator pitch, or mock interview answering',
        category: 'Communication',
        colorHex: '#F59E0B',
        iconName: 'record_voice_over',
      ),
      Habit(
        title: 'Physical Exercise & Wellness',
        description: 'Stay healthy, stretch, workout, or take a refreshing walk',
        category: 'Health',
        colorHex: '#EC4899',
        iconName: 'fitness_center',
      ),
    ];

    for (final h in defaults) {
      final id = await db.insert('habits', h.toMap());
      await _dbHelper.recordRowChanged('habits', id);
    }
  }

  int _calculateCurrentStreak(List<String> sortedDescDates) {
    if (sortedDescDates.isEmpty) return 0;
    final now = DateTime.now();
    final todayStr = DateFormat('yyyy-MM-dd').format(now);
    final yesterdayStr = DateFormat('yyyy-MM-dd').format(now.subtract(const Duration(days: 1)));

    // Set of unique completed dates
    final dateSet = sortedDescDates.toSet();

    // Streak must include either today or yesterday to be active
    DateTime currentCheck;
    if (dateSet.contains(todayStr)) {
      currentCheck = now;
    } else if (dateSet.contains(yesterdayStr)) {
      currentCheck = now.subtract(const Duration(days: 1));
    } else {
      return 0;
    }

    int streak = 0;
    while (true) {
      final key = DateFormat('yyyy-MM-dd').format(currentCheck);
      if (dateSet.contains(key)) {
        streak++;
        currentCheck = currentCheck.subtract(const Duration(days: 1));
      } else {
        break;
      }
    }
    return streak;
  }

  int _calculateLongestStreak(List<String> sortedDescDates) {
    if (sortedDescDates.isEmpty) return 0;
    final dateSet = sortedDescDates.toSet().toList();
    dateSet.sort(); // ascending

    int maxStreak = 0;
    int currentRun = 0;
    DateTime? lastDate;

    for (final dateStr in dateSet) {
      final parsed = DateTime.tryParse(dateStr);
      if (parsed == null) continue;

      if (lastDate == null) {
        currentRun = 1;
      } else {
        final diff = parsed.difference(lastDate).inDays;
        if (diff == 1) {
          currentRun++;
        } else if (diff > 1) {
          currentRun = 1;
        }
      }
      lastDate = parsed;
      if (currentRun > maxStreak) {
        maxStreak = currentRun;
      }
    }

    return maxStreak;
  }
}
