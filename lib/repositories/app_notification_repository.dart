import 'package:sqflite/sqflite.dart';
import '../core/database/database_helper.dart';
import '../models/app_notification.dart';

class AppNotificationRepository {
  final DatabaseHelper _dbHelper;

  AppNotificationRepository({DatabaseHelper? dbHelper})
      : _dbHelper = dbHelper ?? DatabaseHelper.instance;

  Future<List<AppNotification>> getAllNotifications({String? category}) async {
    final db = await _dbHelper.database;
    String? where;
    List<dynamic>? whereArgs;

    if (category != null && category.isNotEmpty && category != 'All') {
      where = 'category = ?';
      whereArgs = [category];
    }

    final results = await db.query(
      'notifications',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'created_at DESC',
    );
    return results.map((m) => AppNotification.fromMap(m)).toList();
  }

  Future<int> getUnreadCount() async {
    final db = await _dbHelper.database;
    final count = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM notifications WHERE is_read = 0',
          ),
        ) ??
        0;
    return count;
  }

  Future<int> addNotification(AppNotification notif) async {
    final db = await _dbHelper.database;
    final id = await db.insert('notifications', notif.toMap());
    await _dbHelper.recordRowChanged('notifications', id);
    return id;
  }

  Future<int> markAsRead(int id) async {
    final db = await _dbHelper.database;
    final res = await db.update(
      'notifications',
      {'is_read': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
    await _dbHelper.recordRowChanged('notifications', id);
    return res;
  }

  Future<int> markAllAsRead() async {
    final db = await _dbHelper.database;
    final res = await db.update(
      'notifications',
      {'is_read': 1},
      where: 'is_read = 0',
    );
    await _dbHelper.recordWhereChanged('notifications', where: 'is_read = 1');
    return res;
  }

  Future<int> deleteNotification(int id) async {
    final db = await _dbHelper.database;
    await _dbHelper.recordDeletesBeforeDelete(
      'notifications',
      where: 'id = ?',
      whereArgs: [id],
    );
    return await db.delete('notifications', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> clearAll() async {
    final db = await _dbHelper.database;
    await _dbHelper.recordDeletesBeforeDelete('notifications');
    return await db.delete('notifications');
  }
}
