import 'dart:async';
import 'package:flutter/foundation.dart';
import '../core/notifications/notification_service.dart';
import '../models/app_notification.dart';
import '../models/task_model.dart';
import '../repositories/app_notification_repository.dart';
import '../repositories/tasks_repository.dart';
import 'sync_event_bus.dart';

class RealtimeAlarmEvent {
  final int reminderId;
  final int taskId;
  final int notificationId;
  final String title;
  final String? description;
  final String? category;
  final DateTime scheduledAt;

  const RealtimeAlarmEvent({
    required this.reminderId,
    required this.taskId,
    required this.notificationId,
    required this.title,
    this.description,
    this.category,
    required this.scheduledAt,
  });
}

class TaskReminderService {
  final TasksRepository _tasksRepo;
  final NotificationService _notifications;

  static final StreamController<RealtimeAlarmEvent> _alarmController =
      StreamController<RealtimeAlarmEvent>.broadcast();
  static Timer? _realtimeTimer;
  static StreamSubscription<NotificationActionEvent>? _actionSub;
  static bool _isCheckingDue = false;

  Stream<RealtimeAlarmEvent> get alarmStream => _alarmController.stream;

  TaskReminderService({
    TasksRepository? tasksRepo,
    NotificationService? notifications,
  })  : _tasksRepo = tasksRepo ?? TasksRepository(),
        _notifications = notifications ?? NotificationService.instance;

  /// Starts the real-time foreground watcher + Android notification action handler.
  void startRealtimeMonitor() {
    _realtimeTimer?.cancel();
    _realtimeTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => processTriggeredReminders(),
    );

    _actionSub?.cancel();
    _actionSub = _notifications.actionStream.listen(_handleNotificationAction);

    // Check immediately once on start.
    processTriggeredReminders();
  }

  void stopRealtimeMonitor() {
    _realtimeTimer?.cancel();
    _realtimeTimer = null;
    _actionSub?.cancel();
    _actionSub = null;
  }

  Future<void> _handleNotificationAction(NotificationActionEvent event) async {
    final payload = event.payload ?? '';
    if (!payload.startsWith('task_')) return;
    final taskId = int.tryParse(payload.substring(5));
    if (taskId == null || taskId <= 0) return;

    if (event.actionId == 'mark_done') {
      await completeTaskFromAlarm(taskId);
    } else if (event.actionId == 'snooze_10') {
      await snoozeTaskAlarm(taskId, minutes: 10);
    }
  }

  Future<void> syncTaskReminders(TaskModel task, int taskId) async {
    if (taskId <= 0) return;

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

    if (due == null && custom == null) {
      if (!wantsReminders) await _tasksRepo.deleteTaskReminders(taskId);
      return;
    }

    final now = DateTime.now();

    if (offsets.isEmpty && custom == null) {
      final at = task.reminderDateTimeValue;
      if ((hasExplicitReminder || early != null) && at != null && at.isAfter(now)) {
        if (!kIsWeb) {
          await _notifications.scheduleTaskReminderAt(
            id: taskId,
            title: task.title,
            description: task.description,
            reminderDateTime: at,
            minutesBefore: early,
            category: task.category,
          );
        }
        final notifId = 100000 + (taskId % 100000);
        await _tasksRepo.saveTaskReminders(taskId, [
          {
            'notification_id': notifId,
            'reminder_date_time': at.toIso8601String(),
            'minutes_before': early ?? 0,
            'repeat_interval': 'None',
          }
        ]);
        return;
      }
      await _tasksRepo.deleteTaskReminders(taskId);
      return;
    }

    final List<Map<String, dynamic>> computed = [];
    if (due != null) {
      for (final mins in offsets) {
        final reminderTime = due.subtract(Duration(minutes: mins));
        if (reminderTime.isBefore(now)) continue;
        computed.add({
          'notification_id': (taskId * 1000 + (mins % 1000)) % 100000000,
          'reminder_date_time': reminderTime.toIso8601String(),
          'minutes_before': mins,
          'repeat_interval': 'None',
        });
      }
    }
    if (custom != null && custom.isAfter(now)) {
      computed.add({
        'notification_id': (taskId * 1000 + 999) % 100000000,
        'reminder_date_time': custom.toIso8601String(),
        'minutes_before': 0,
        'repeat_interval': 'Custom',
      });
    }

    if (!kIsWeb && due != null) {
      final osScheduled = await _notifications.scheduleMultipleTaskReminders(
        taskId: taskId,
        title: task.title,
        description: task.description,
        dueDateTime: due,
        reminderOffsetsMinutes: offsets,
        customReminderDateTime: custom,
        category: task.category,
      );
      if (osScheduled.isNotEmpty) {
        await _tasksRepo.saveTaskReminders(taskId, osScheduled);
        return;
      }
    }

    if (computed.isNotEmpty) {
      await _tasksRepo.saveTaskReminders(taskId, computed);
    } else {
      await _tasksRepo.deleteTaskReminders(taskId);
    }
  }

  /// Creates a real-time alarm task & immediately schedules the OS + in-app alarm.
  Future<int> scheduleQuickAlarm({
    required String title,
    required DateTime alarmTime,
    String? notes,
    String category = 'Study',
  }) async {
    final dueHour = alarmTime.hour.toString().padLeft(2, '0');
    final dueMin = alarmTime.minute.toString().padLeft(2, '0');
    final dateOnly = DateTime(alarmTime.year, alarmTime.month, alarmTime.day);
    final resolvedTitle =
        title.trim().isNotEmpty ? title.trim() : 'SkillTrack Study Alarm';

    final task = TaskModel(
      title: resolvedTitle,
      description: notes?.trim().isNotEmpty == true ? notes!.trim() : null,
      category: category,
      priority: 'High',
      status: 'Not Started',
      dueDate: dateOnly.toIso8601String(),
      dueTime: '$dueHour:$dueMin',
      reminderDateTime: alarmTime.toIso8601String(),
      earlyReminderMinutes: 0,
      customReminderDateTime: alarmTime,
      reminderOffsetsMinutes: const [],
    );

    final taskId = await _tasksRepo.addTask(task);
    await syncTaskReminders(task.copyWith(id: taskId), taskId);
    SyncEventBus.instance.notifyTablesChanged(const {'tasks', 'task_reminders'});
    return taskId;
  }

  Future<void> snoozeReminder({
    required int taskId,
    required int reminderId,
    int minutes = 10,
  }) async {
    final task = await _tasksRepo.getTaskById(taskId);
    if (task == null) return;
    final snoozeUntil = DateTime.now().add(Duration(minutes: minutes));
    final notifId = 100000 + ((taskId * 13 + minutes) % 100000);

    if (!kIsWeb) {
      await _notifications.scheduleTaskReminderAt(
        id: taskId,
        title: task.title,
        description: task.description ?? 'Snoozed alarm',
        reminderDateTime: snoozeUntil,
        minutesBefore: 0,
        category: task.category,
      );
    }

    await _tasksRepo.updateTaskReminderTime(
      reminderId,
      reminderDateTime: snoozeUntil,
      notificationId: notifId,
    );
    SyncEventBus.instance.notifyTablesChanged(const {'task_reminders'});
  }

  Future<void> snoozeTaskAlarm(int taskId, {int minutes = 10}) async {
    final task = await _tasksRepo.getTaskById(taskId);
    if (task == null) return;
    final snoozeUntil = DateTime.now().add(Duration(minutes: minutes));
    await _tasksRepo.saveTaskReminders(taskId, [
      {
        'notification_id': 100000 + (taskId % 100000),
        'reminder_date_time': snoozeUntil.toIso8601String(),
        'minutes_before': 0,
        'repeat_interval': 'Custom',
      }
    ]);
    if (!kIsWeb) {
      await _notifications.scheduleTaskReminderAt(
        id: taskId,
        title: task.title,
        description: task.description ?? 'Snoozed alarm',
        reminderDateTime: snoozeUntil,
        minutesBefore: 0,
        category: task.category,
      );
    }
    SyncEventBus.instance.notifyTablesChanged(const {'task_reminders'});
  }

  Future<void> completeTaskFromAlarm(int taskId) async {
    final task = await _tasksRepo.getTaskById(taskId);
    if (task != null && !task.isCompleted) {
      await _tasksRepo.toggleTaskComplete(taskId, false);
    }
    await cancelTaskReminders(taskId);
    await _tasksRepo.deleteTaskReminders(taskId);
    SyncEventBus.instance.notifyTablesChanged(const {'tasks', 'task_reminders'});
  }

  Future<void> cancelSingleReminder(int reminderId, int notificationId) async {
    if (!kIsWeb) {
      await _notifications.cancelSpecificReminder(notificationId);
    }
    await _tasksRepo.deleteTaskReminderById(reminderId);
    SyncEventBus.instance.notifyTablesChanged(const {'task_reminders'});
  }

  Future<void> rescheduleAllPendingReminders() async {
    if (kIsWeb) return;
    try {
      final rows = await _tasksRepo.getUpcomingTaskReminders();
      final now = DateTime.now();
      for (final row in rows) {
        final at = DateTime.tryParse(row['reminder_date_time'] as String? ?? '');
        final taskId = (row['task_id'] as num?)?.toInt();
        if (at == null || taskId == null || !at.isAfter(now)) continue;

        await _notifications.scheduleTaskReminderAt(
          id: taskId,
          title: row['title'] as String? ?? 'Task Alarm',
          description: row['description'] as String?,
          reminderDateTime: at,
          minutesBefore: (row['minutes_before'] as num?)?.toInt(),
          category: row['category'] as String?,
          notificationIdOverride: (row['notification_id'] as num?)?.toInt(),
        );
      }
    } catch (_) {}
  }

  Future<void> processTriggeredReminders() async {
    if (_isCheckingDue) return;
    _isCheckingDue = true;
    try {
      final dueReminders = await _tasksRepo.getDueTaskReminders();
      if (dueReminders.isEmpty) return;
      final notifRepo = AppNotificationRepository();
      final now = DateTime.now();

      for (final row in dueReminders) {
        final reminderId = (row['reminder_id'] as num?)?.toInt() ?? 0;
        final taskId = (row['task_id'] as num?)?.toInt() ?? 0;
        final notificationId = (row['notification_id'] as num?)?.toInt() ?? 0;
        final title = row['title'] as String? ?? 'Task';
        final description = row['description'] as String?;
        final category = row['category'] as String?;
        final scheduledAt =
            DateTime.tryParse(row['reminder_date_time'] as String? ?? '') ??
                now;

        await notifRepo.addNotification(
          AppNotification(
            title: '⏰ Alarm: $title',
            message: description != null && description.isNotEmpty
                ? description
                : 'Scheduled reminder time reached',
            category: 'Task reminders',
            payload: 'task_$taskId',
          ),
        );
        if (reminderId > 0) {
          await _tasksRepo.markTaskReminderTriggered(reminderId);
        }

        // Emit real-time in-app ring if triggered within the last 3 minutes
        if (now.difference(scheduledAt).inMinutes.abs() <= 3) {
          _alarmController.add(
            RealtimeAlarmEvent(
              reminderId: reminderId,
              taskId: taskId,
              notificationId: notificationId,
              title: title,
              description: description,
              category: category,
              scheduledAt: scheduledAt,
            ),
          );
        }
      }

      SyncEventBus.instance
          .notifyTablesChanged(const {'notifications', 'task_reminders'});
    } catch (_) {
    } finally {
      _isCheckingDue = false;
    }
  }

  Future<void> cancelTaskReminders(int taskId) async {
    if (taskId <= 0) return;
    if (!kIsWeb) {
      await _notifications.cancelTaskReminder(taskId);
    }
    try {
      final rows = await _tasksRepo.getTaskReminders(taskId);
      final ids = rows
          .map((r) => (r['notification_id'] as num?)?.toInt())
          .whereType<int>()
          .toList();
      if (!kIsWeb) {
        await _notifications.cancelMultipleTaskReminders(ids);
      }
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
