import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:skilltrack/core/database/database_helper.dart';
import 'package:skilltrack/core/notifications/notification_service.dart';
import 'package:skilltrack/models/task_model.dart';
import 'package:skilltrack/models/planner_event.dart';
import 'package:skilltrack/repositories/tasks_repository.dart';
import 'package:skilltrack/services/task_reminder_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NotificationService & Reminder System Tests', () {
    test('NotificationService singleton initializes safely without crashing', () async {
      final service = NotificationService.instance;
      expect(service, isNotNull);
      await service.init();
    });

    test('scheduleTaskReminder rejects past reminder times gracefully', () async {
      final service = NotificationService.instance;
      await service.init();

      final pastDate = DateTime.now().subtract(const Duration(hours: 2));
      final scheduled = await service.scheduleTaskReminder(
        id: 1,
        title: 'Past Task',
        dueDateTime: pastDate,
        earlyMinutes: 15,
      );

      expect(scheduled, isFalse);
    });

    test('scheduleEventReminder rejects past event times gracefully', () async {
      final service = NotificationService.instance;
      await service.init();

      final pastDate = DateTime.now().subtract(const Duration(minutes: 30));
      final scheduled = await service.scheduleEventReminder(
        id: 2,
        title: 'Past Campus Drive',
        eventDateTime: pastDate,
        reminderMinutesBefore: 15,
        eventType: 'Campus Drive',
      );

      expect(scheduled, isFalse);
    });

    test('cancelTaskReminder and cancelEventReminder run safely without error', () async {
      final service = NotificationService.instance;
      await service.init();

      expect(() async => await service.cancelTaskReminder(123), returnsNormally);
      expect(() async => await service.cancelEventReminder(456), returnsNormally);
    });

    test('TaskModel early reminder labels format accurately', () {
      final t1 = TaskModel(
        title: 'Task 1',
        category: 'Study',
        dueDate: DateTime.now().toIso8601String(),
        earlyReminderMinutes: 0,
      );
      expect(t1.earlyReminderLabel, 'At due time');

      final t2 = TaskModel(
        title: 'Task 2',
        category: 'Assignment',
        dueDate: DateTime.now().toIso8601String(),
        earlyReminderMinutes: 15,
      );
      expect(t2.earlyReminderLabel, '15 mins early');

      final t3 = TaskModel(
        title: 'Task 3',
        category: 'Project Work',
        dueDate: DateTime.now().toIso8601String(),
        earlyReminderMinutes: 60,
      );
      expect(t3.earlyReminderLabel, '1 hour early');

      final t4 = TaskModel(
        title: 'Task 4',
        category: 'Call / Meeting',
        dueDate: DateTime.now().toIso8601String(),
        earlyReminderMinutes: 1440,
      );
      expect(t4.earlyReminderLabel, '1 day early');
    });

    test('PlannerEvent early reminder labels format accurately', () {
      final e1 = PlannerEvent(
        title: 'Interview Call',
        eventType: 'Call / Meeting',
        targetDate: '2026-11-20',
        reminderMinutesBefore: 15,
      );
      expect(e1.reminderLabel, '15 mins early');

      final e2 = PlannerEvent(
        title: 'Semester Exam',
        eventType: 'Exam / Test',
        targetDate: '2026-11-25',
        reminderMinutesBefore: 1440,
      );
      expect(e2.reminderLabel, '1 day early');
    });

    test('scheduleQuickAlarm persists upcoming alarm and processTriggeredReminders emits RealtimeAlarmEvent',
        () async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await DatabaseHelper.instance.clearAllData();

      final tasksRepo = TasksRepository();
      final reminderService = TaskReminderService(tasksRepo: tasksRepo);
      final alarmTime = DateTime.now().add(const Duration(minutes: 10));

      final taskId = await reminderService.scheduleQuickAlarm(
        title: 'DSA Live Mock',
        alarmTime: alarmTime,
        notes: 'Arrays & Trees',
      );
      expect(taskId, greaterThan(0));

      final upcoming = await tasksRepo.getUpcomingTaskReminders();
      expect(upcoming.any((r) => r['title'] == 'DSA Live Mock'), isTrue);

      // Update reminder to 10 seconds ago so real-time monitor fires it immediately
      final row = upcoming.firstWhere((r) => r['title'] == 'DSA Live Mock');
      final remId = (row['reminder_id'] as num).toInt();
      final notifId = (row['notification_id'] as num).toInt();
      await tasksRepo.updateTaskReminderTime(
        remId,
        reminderDateTime: DateTime.now().subtract(const Duration(seconds: 10)),
        notificationId: notifId,
      );

      final firedFuture = reminderService.alarmStream
          .firstWhere((e) => e.taskId == taskId);
      await reminderService.processTriggeredReminders();

      final fired = await firedFuture.timeout(const Duration(seconds: 3));
      expect(fired.title, equals('DSA Live Mock'));
      expect(fired.reminderId, equals(remId));

      // Verify Snooze re-queues into upcoming alarms
      await reminderService.snoozeReminder(
        taskId: taskId,
        reminderId: remId,
        minutes: 10,
      );
      final snoozed = await tasksRepo.getUpcomingTaskReminders();
      expect(snoozed.any((r) => r['reminder_id'] == remId), isTrue);

      // Clean up
      await reminderService.completeTaskFromAlarm(taskId);
      final afterDone = await tasksRepo.getUpcomingTaskReminders();
      expect(afterDone.any((r) => r['task_id'] == taskId), isFalse);
    });
  });
}
