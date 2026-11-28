import 'package:flutter_test/flutter_test.dart';
import 'package:skilltrack/models/task_model.dart';

void main() {
  group('Task Filtering & Deadline Logic Tests', () {
    final now = DateTime.now();

    test('Today task detection', () {
      final todayTask = TaskModel(
        title: 'Revise notes',
        category: 'Placement',
        dueDate:
            DateTime(now.year, now.month, now.day, 18, 0).toIso8601String(),
      );

      expect(todayTask.isToday, isTrue);
      expect(todayTask.isOverdue, isFalse);
    });

    test('Overdue task detection', () {
      final overdueTask = TaskModel(
        title: 'Submit assignment',
        category: 'College',
        dueDate: now.subtract(const Duration(days: 3)).toIso8601String(),
        isCompleted: false,
      );

      expect(overdueTask.isOverdue, isTrue);

      // Completed tasks should never be flagged as overdue
      final completedOverdueTask = overdueTask.copyWith(isCompleted: true);
      expect(completedOverdueTask.isOverdue, isFalse);
    });

    test('Upcoming task detection', () {
      final upcomingTask = TaskModel(
        title: 'Campus interview',
        category: 'Placement',
        dueDate: now.add(const Duration(days: 4)).toIso8601String(),
        isCompleted: false,
      );

      expect(upcomingTask.isUpcoming, isTrue);
      expect(upcomingTask.isToday, isFalse);
      expect(upcomingTask.isOverdue, isFalse);
    });

    test('dueDateTime combines date-only dueDate with dueTime', () {
      final task = TaskModel(
        title: 'Reminder timing',
        category: 'College',
        dueDate: '2026-11-28',
        dueTime: '18:30',
      );

      expect(task.dueDateTime, DateTime(2026, 11, 28, 18, 30));
    });

    test('dueDateTime parses 12-hour dueTime', () {
      final task = TaskModel(
        title: 'Reminder timing pm',
        category: 'College',
        dueDate: '2026-11-28',
        dueTime: '6:30 PM',
      );

      expect(task.dueDateTime, DateTime(2026, 11, 28, 18, 30));
    });

    test('reminderDateTimeValue prefers explicit reminder timestamp', () {
      final task = TaskModel(
        title: 'Explicit reminder',
        category: 'College',
        dueDate: DateTime(2026, 11, 28, 18, 0).toIso8601String(),
        earlyReminderMinutes: 15,
        reminderDateTime:
            DateTime(2026, 11, 28, 16, 45).toIso8601String(),
      );

      expect(
        task.reminderDateTimeValue,
        DateTime(2026, 11, 28, 16, 45),
      );
    });

    test('reminderDateTimeValue falls back to due minus early minutes', () {
      final task = TaskModel(
        title: 'Fallback reminder',
        category: 'College',
        dueDate: '2026-11-28',
        dueTime: '18:00',
        earlyReminderMinutes: 30,
      );

      expect(
        task.reminderDateTimeValue,
        DateTime(2026, 11, 28, 17, 30),
      );
    });
  });
}
