import 'package:flutter/foundation.dart';
import '../core/notifications/notification_service.dart';
import '../models/app_notification.dart';
import '../models/task_model.dart';
import '../repositories/app_notification_repository.dart';
import '../repositories/tasks_repository.dart';

class TaskReminderService {
  final TasksRepository _tasksRepo;
  final NotificationService _notifications;

  TaskReminderService({
    TasksRepository? tasksRepo,
    NotificationService? notifications,
  })  : _tasksRepo = tasksRepo ?? TasksRepository(),
        _notifications = notifications ?? NotificationService.instance;

  Future<void> syncTaskReminders(TaskModel task, int taskId) async {
    if (kIsWeb || taskId <= 0) return;

    final existing = await _safeGetTaskReminders(taskId);
    await cancelTaskReminders(taskId);

    if (task.isCompleted || task.status == 'Cancelled') {
      await _tasksRepo.deleteTaskReminders(taskId);
      return;
    }

    final due = task.dueDateTime;
    var offsets = task.reminderOffsetsMinutes.toList()..sort();
    DateTime? custom = task.customReminderDateTime;
    final hasExplicitReminder =
        task.reminderDateTime != null && task.reminderDateTime!.isNotEmpty;
    final early = task.earlyReminderMinutes;
    final wantsReminders = offsets.isNotEmpty ||
        custom != null ||
        hasExplicitReminder ||
        early != null;

    if (offsets.isEmpty && custom == null && wantsReminders) {
      final derivedOffsets = <int>{};
      DateTime? derivedCustom;
      for (final row in existing) {
        final repeat = row['repeat_interval'] as String? ?? 'None';
        final mins = row['minutes_before'] as int?;
        if (repeat == 'Custom') {
          if (task.reminderDateTime == null) {
            derivedCustom =
                DateTime.tryParse(row['reminder_date_time'] as String? ?? '');
          }
        } else if (mins != null) {
          derivedOffsets.add(mins);
        }
      }
      if (derivedOffsets.isNotEmpty) {
        offsets = derivedOffsets.toList()..sort();
      }
      custom ??= derivedCustom;
    }

    if (due == null) {
      if (!wantsReminders) await _tasksRepo.deleteTaskReminders(taskId);
      return;
    }

    if (offsets.isEmpty && custom == null) {
      var scheduledExplicit = false;
      if (hasExplicitReminder || early != null) {
        final at = task.reminderDateTimeValue;
        if (at != null) {
          scheduledExplicit = await _notifications.scheduleTaskReminderAt(
            id: taskId,
            title: task.title,
            description: task.description,
            reminderDateTime: at,
            minutesBefore: early,
            category: task.category,
          );
        }
      }
      if (!scheduledExplicit || !wantsReminders) {
        await _tasksRepo.deleteTaskReminders(taskId);
      }
      return;
    }

    final scheduled = await _notifications.scheduleMultipleTaskReminders(
      taskId: taskId,
      title: task.title,
      description: task.description,
      dueDateTime: due,
      reminderOffsetsMinutes: offsets,
      customReminderDateTime: custom,
      category: task.category,
    );

    if (scheduled.isNotEmpty) {
      await _tasksRepo.saveTaskReminders(taskId, scheduled);
    } else {
      await _tasksRepo.deleteTaskReminders(taskId);
    }
  }

  Future<void> processTriggeredReminders() async {
    if (kIsWeb) return;
    try {
      final dueReminders = await _tasksRepo.getDueTaskReminders();
      if (dueReminders.isEmpty) return;
      final notifRepo = AppNotificationRepository();
      for (final row in dueReminders) {
        final title = row['title'] as String? ?? 'Task';
        final description = row['description'] as String?;
        await notifRepo.addNotification(
          AppNotification(
            title: '⏰ Reminder: $title',
            message: description != null && description.isNotEmpty
                ? description
                : 'Scheduled reminder time reached',
            category: 'Task reminders',
            payload: 'task_${row['task_id']}',
          ),
        );
        final reminderId = row['reminder_id'] as int?;
        if (reminderId != null) {
          await _tasksRepo.markTaskReminderTriggered(reminderId);
        }
      }
    } catch (_) {}
  }

  Future<void> cancelTaskReminders(int taskId) async {
    if (kIsWeb || taskId <= 0) return;
    await _notifications.cancelTaskReminder(taskId);
    try {
      final rows = await _tasksRepo.getTaskReminders(taskId);
      final ids = rows
          .map((r) => (r['notification_id'] as num?)?.toInt())
          .whereType<int>()
          .toList();
      await _notifications.cancelMultipleTaskReminders(ids);
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> _safeGetTaskReminders(int taskId) async {
    try {
      return await _tasksRepo.getTaskReminders(taskId);
    } catch (_) {
      return const [];
    }
  }
}
