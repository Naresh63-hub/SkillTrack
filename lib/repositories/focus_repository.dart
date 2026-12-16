import '../core/database/database_helper.dart';
import '../core/utils/streak_calculator.dart';
import '../models/focus_session.dart';

class FocusRepository {
  final DatabaseHelper _dbHelper;

  FocusRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<int> addSession(FocusSession session) async {
    final db = await _dbHelper.database;
    await StreakCalculator.recordTodayActive();
    final id = await db.insert('focus_sessions', session.toMap());
    await _dbHelper.recordRowChanged('focus_sessions', id);
    return id;
  }

  Future<List<FocusSession>> getAllSessions({int limit = 50}) async {
    final db = await _dbHelper.database;
    final results = await db.query(
      'focus_sessions',
      orderBy: 'started_at DESC',
      limit: limit,
    );
    return results.map((m) => FocusSession.fromMap(m)).toList();
  }

  Future<int> getTodayFocusMinutes() async {
    final db = await _dbHelper.database;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day).toIso8601String();
    final todayEnd =
        DateTime(now.year, now.month, now.day, 23, 59, 59).toIso8601String();

    final results = await db.rawQuery(
      "SELECT SUM(duration_minutes) as total FROM focus_sessions WHERE session_type = 'focus' AND started_at >= ? AND started_at <= ?",
      [todayStart, todayEnd],
    );

    if (results.isEmpty || results.first['total'] == null) return 0;
    return (results.first['total'] as num).toInt();
  }

  Future<int> getWeeklyFocusMinutes() async {
    final db = await _dbHelper.database;
    final now = DateTime.now();
    final weekStart =
        now.subtract(Duration(days: now.weekday - 1)); // Monday
    final startStr = DateTime(weekStart.year, weekStart.month, weekStart.day)
        .toIso8601String();

    final results = await db.rawQuery(
      "SELECT SUM(duration_minutes) as total FROM focus_sessions WHERE session_type = 'focus' AND started_at >= ?",
      [startStr],
    );

    if (results.isEmpty || results.first['total'] == null) return 0;
    return (results.first['total'] as num).toInt();
  }

  Future<int> getTotalFocusMinutes() async {
    final db = await _dbHelper.database;
    final results = await db.rawQuery(
      "SELECT SUM(duration_minutes) as total FROM focus_sessions WHERE session_type = 'focus'",
    );
    if (results.isEmpty || results.first['total'] == null) return 0;
    return (results.first['total'] as num).toInt();
  }

  Future<Map<String, int>> getDailyFocusMinutesLast7Days() async {
    final db = await _dbHelper.database;
    final Map<String, int> daily = {};
    final now = DateTime.now();

    for (int i = 6; i >= 0; i--) {
      final day = now.subtract(Duration(days: i));
      final dateKey =
          "${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}";
      final dayStart = DateTime(day.year, day.month, day.day).toIso8601String();
      final dayEnd =
          DateTime(day.year, day.month, day.day, 23, 59, 59).toIso8601String();

      final results = await db.rawQuery(
        "SELECT SUM(duration_minutes) as total FROM focus_sessions WHERE session_type = 'focus' AND started_at >= ? AND started_at <= ?",
        [dayStart, dayEnd],
      );

      final mins = (results.isNotEmpty && results.first['total'] != null)
          ? (results.first['total'] as num).toInt()
          : 0;
      daily[dateKey] = mins;
    }
    return daily;
  }
}
