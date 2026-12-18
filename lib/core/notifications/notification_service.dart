import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;
import '../../services/web_alarm.dart';

class NotificationActionEvent {
  final String actionId;
  final String? payload;

  const NotificationActionEvent({
    required this.actionId,
    this.payload,
  });
}

class NotificationPermissionStatus {
  final bool notificationsAllowed;
  final bool exactAlarmsAllowed;

  const NotificationPermissionStatus({
    required this.notificationsAllowed,
    required this.exactAlarmsAllowed,
  });

  bool get allGranted => notificationsAllowed && exactAlarmsAllowed;
}

class NotificationService {
  static final NotificationService instance = NotificationService._internal();
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();
  final StreamController<NotificationActionEvent> _actionController =
      StreamController<NotificationActionEvent>.broadcast();

  Stream<NotificationActionEvent> get actionStream => _actionController.stream;

  bool _isInitialized = false;
  Future<void>? _initFuture;

  Future<void> init() async {
    if (_isInitialized) return;
    if (_initFuture != null) {
      await _initFuture;
      return;
    }
    _initFuture = _doInit().whenComplete(() {
      _initFuture = null;
    });
    await _initFuture;
  }

  Future<void> _doInit() async {
    if (_isInitialized) return;

    // Yield briefly so timezone parsing does not stall first-frame rendering.
    await Future<void>.delayed(Duration.zero);

    // 1. Initialize timezone database and set tz.local to device timezone offset
    try {
      tz_data.initializeTimeZones();
      final now = DateTime.now();
      bool setLocation = false;
      try {
        final zoneKey =
            (now.timeZoneName == 'IST' && now.timeZoneOffset.inMinutes == 330)
                ? 'Asia/Kolkata'
                : now.timeZoneName;
        final loc = tz.getLocation(zoneKey);
        tz.setLocalLocation(loc);
        setLocation = true;
      } catch (_) {}

      if (!setLocation) {
        // Fallback: match by current device timezone offset
        for (final loc in tz.timeZoneDatabase.locations.values) {
          if (loc.currentTimeZone.offset == now.timeZoneOffset.inMilliseconds) {
            tz.setLocalLocation(loc);
            setLocation = true;
            break;
          }
        }
      }
    } catch (e) {
      debugPrint('Timezone initialization notice: $e');
    }

    // 2. Platform initialization settings
    const androidSettings = AndroidInitializationSettings('ic_stat_skilltrack');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    try {
      await _notificationsPlugin.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (response) {
          debugPrint(
              'Notification action=${response.actionId} payload=${response.payload}');
          _actionController.add(
            NotificationActionEvent(
              actionId: response.actionId ?? 'open',
              payload: response.payload,
            ),
          );
        },
      );

      // 3. Explicitly create notification & real-time alarm channels for Android 8.0+
      final androidPlugin =
          _notificationsPlugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'task_alarms_v2_channel',
            'Real-Time Alarms & Reminders',
            description:
                'Exact alarm-clock alerts with alarm audio and vibration for tasks & deadlines',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
            audioAttributesUsage: AudioAttributesUsage.alarm,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'task_reminders_channel',
            'Task & Call Reminders',
            description:
                'Scheduled reminders for student tasks, mentor calls, and study sessions',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'event_reminders_channel',
            'Planner & Meeting Reminders',
            description:
                'Advance reminders for campus drives, tests, and meetings',
            importance: Importance.max,
            playSound: true,
            enableVibration: true,
          ),
        );
      }

      _isInitialized = true;
    } catch (e) {
      debugPrint('Notification initialization notice: $e');
      _isInitialized = false;
    }
  }

  /// Requests notification and alarm permissions across Android & iOS
  Future<bool> requestPermissions() async {
    try {
      final androidPlugin =
          _notificationsPlugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        final notifGranted =
            await androidPlugin.requestNotificationsPermission() ?? false;
        try {
          await androidPlugin.requestExactAlarmsPermission();
        } catch (_) {}
        return notifGranted;
      }

      final iosPlugin =
          _notificationsPlugin.resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
      if (iosPlugin != null) {
        final granted = await iosPlugin.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? false;
      }
    } catch (_) {}
    return false;
  }

  /// Checks current Android notification & exact alarm permission status.
  Future<NotificationPermissionStatus> getPermissionStatus() async {
    if (kIsWeb) {
      return const NotificationPermissionStatus(
        notificationsAllowed: true,
        exactAlarmsAllowed: true,
      );
    }
    try {
      final androidPlugin =
          _notificationsPlugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        final notif = await androidPlugin.areNotificationsEnabled() ?? true;
        final exact = await androidPlugin.canScheduleExactNotifications() ?? true;
        return NotificationPermissionStatus(
          notificationsAllowed: notif,
          exactAlarmsAllowed: exact,
        );
      }
    } catch (_) {}
    return const NotificationPermissionStatus(
      notificationsAllowed: true,
      exactAlarmsAllowed: true,
    );
  }

  String? lastError;

  NotificationDetails _buildAlarmDetails({bool includeTaskActions = true}) {
    final androidDetails = AndroidNotificationDetails(
      'task_alarms_v2_channel',
      'Real-Time Alarms & Reminders',
      channelDescription:
          'Exact alarm-clock alerts with alarm audio and vibration for tasks & deadlines',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      icon: 'ic_stat_skilltrack',
      playSound: true,
      enableVibration: true,
      fullScreenIntent: true,
      actions: includeTaskActions
          ? const <AndroidNotificationAction>[
              AndroidNotificationAction(
                'snooze_10',
                'Snooze 10m',
                showsUserInterface: true,
              ),
              AndroidNotificationAction(
                'mark_done',
                'Mark Done',
                showsUserInterface: true,
              ),
            ]
          : null,
    );
    return NotificationDetails(
      android: androidDetails,
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );
  }

  Future<bool> _zonedScheduleWithAlarmFallback({
    required int notifId,
    required String title,
    required String body,
    required tz.TZDateTime scheduledTz,
    required NotificationDetails details,
    String? payload,
  }) async {
    lastError = null;
    for (final mode in const [
      AndroidScheduleMode.alarmClock,
      AndroidScheduleMode.exactAllowWhileIdle,
      AndroidScheduleMode.inexactAllowWhileIdle,
    ]) {
      try {
        await _notificationsPlugin.zonedSchedule(
          notifId,
          title,
          body,
          scheduledTz,
          details,
          androidScheduleMode: mode,
          payload: payload,
        );
        return true;
      } catch (e) {
        lastError = '$mode: $e';
        debugPrint('Schedule attempt failed ($mode): $e');
      }
    }
    return false;
  }

  static const String _enabledPrefsKey = 'notifications_enabled';

  Future<bool> areNotificationsEnabled() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_enabledPrefsKey) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> setNotificationsEnabled(bool enabled) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledPrefsKey, enabled);
      if (!enabled) {
        await _notificationsPlugin.cancelAll();
      }
    } catch (_) {}
  }

  /// Show an immediate notification (e.g. for instant alert)
  Future<bool> showTaskNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    if (kIsWeb) {
      requestWebNotificationPermission();
      return triggerWebAlarm(title, body);
    }
    if (!_isInitialized) await init();
    if (!await areNotificationsEnabled()) return false;

    const androidDetails = AndroidNotificationDetails(
      'task_alarms_v2_channel',
      'Real-Time Alarms & Reminders',
      channelDescription:
          'Exact alarm-clock alerts with alarm audio and vibration for tasks & deadlines',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      icon: 'ic_stat_skilltrack',
      playSound: true,
      enableVibration: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    try {
      await _notificationsPlugin.show(
        id,
        title,
        body,
        notificationDetails,
      );
      return true;
    } catch (e) {
      lastError = e.toString();
      debugPrint('Could not show task notification: $e');
      return false;
    }
  }

  /// Sends an immediate test notification to verify sounds, banners, and permissions
  Future<bool> sendTestNotification() async {
    if (kIsWeb) {
      requestWebNotificationPermission();
      return triggerWebAlarm(
        '🔔 SkillTrack Notification Active',
        'Your task and study reminders are ready to alert you on time!',
      );
    }
    await requestPermissions();
    return await showTaskNotification(
      id: 999999,
      title: '🔔 SkillTrack Notification Active',
      body: 'Your task and study reminders are ready to alert you on time!',
    );
  }

  /// Schedules a task or call reminder ahead of time
  Future<bool> scheduleTaskReminder({
    required int id,
    required String title,
    String? description,
    required DateTime dueDateTime,
    int? earlyMinutes,
    String? category,
  }) async {
    if (kIsWeb) return false;
    if (!_isInitialized) await init();

    final early = earlyMinutes ?? 0;
    final reminderTime = dueDateTime.subtract(Duration(minutes: early));
    return scheduleTaskReminderAt(
      id: id,
      title: title,
      description: description,
      reminderDateTime: reminderTime,
      minutesBefore: early,
      category: category,
    );
  }

  /// Schedules a task reminder at an exact timestamp.
  Future<bool> scheduleTaskReminderAt({
    required int id,
    required String title,
    String? description,
    required DateTime reminderDateTime,
    int? minutesBefore,
    String? category,
    int? notificationIdOverride,
  }) async {
    if (kIsWeb) return false;
    if (!_isInitialized) await init();
    if (!await areNotificationsEnabled()) return false;

    if (reminderDateTime.isBefore(DateTime.now())) {
      debugPrint('Reminder time is in the past: $reminderDateTime');
      return false;
    }

    final early = minutesBefore;
    final earlyText = early == null
        ? 'Reminder'
        : early == 0
            ? 'Due now!'
            : early < 60
                ? 'Starting in $early minutes'
                : early == 60
                    ? 'Starting in 1 hour'
                    : early < 1440
                        ? 'Starting in ${early ~/ 60} hours'
                        : 'Starting tomorrow';

    final notifId = notificationIdOverride ?? (100000 + (id % 100000));
    final isCall = category == 'Call / Meeting';
    final notifTitle =
        isCall ? '📞 Call/Meeting: $title' : '⏰ Alarm: $title';
    final notifBody = description != null && description.isNotEmpty
        ? '$earlyText • $description'
        : earlyText;

    final scheduledTz = tz.TZDateTime.from(reminderDateTime, tz.local);
    final notificationDetails = _buildAlarmDetails(includeTaskActions: id > 0);

    return _zonedScheduleWithAlarmFallback(
      notifId: notifId,
      title: notifTitle,
      body: notifBody,
      scheduledTz: scheduledTz,
      details: notificationDetails,
      payload: 'task_$id',
    );
  }

  /// Schedules a 5-second real-time test alarm to verify sound, lock-screen popup, and actions.
  Future<bool> scheduleQuickTestAlarm() async {
    if (kIsWeb) {
      requestWebNotificationPermission();
      Future<void>.delayed(const Duration(seconds: 5), () {
        triggerWebAlarm(
          '⏰ SkillTrack Real-Time Alarm',
          'Your 5-second alarm test fired cleanly!',
        );
      });
      return true;
    }
    if (!_isInitialized) await init();
    await requestPermissions();
    final target = DateTime.now().add(const Duration(seconds: 5));
    return _zonedScheduleWithAlarmFallback(
      notifId: 999998,
      title: '⏰ SkillTrack Real-Time Alarm',
      body: 'Your 5-second alarm test fired cleanly!',
      scheduledTz: tz.TZDateTime.from(target, tz.local),
      details: _buildAlarmDetails(includeTaskActions: false),
      payload: 'test_alarm',
    );
  }

  /// Cancels a scheduled task notification
  Future<void> cancelTaskReminder(int id) async {
    try {
      final notifId = 100000 + (id % 100000);
      await _notificationsPlugin.cancel(notifId);
    } catch (_) {}
  }

  /// Cancels a specific notification by its unique notificationId
  Future<void> cancelSpecificReminder(int notificationId) async {
    try {
      await _notificationsPlugin.cancel(notificationId);
    } catch (_) {}
  }

  /// Schedules multiple reminder alerts for a single task (e.g. at due, 15m, 30m, 1h, 1d)
  /// Returns the list of scheduled reminder records to persist in SQLite
  Future<List<Map<String, dynamic>>> scheduleMultipleTaskReminders({
    required int taskId,
    required String title,
    String? description,
    required DateTime dueDateTime,
    required List<int> reminderOffsetsMinutes,
    DateTime? customReminderDateTime,
    String? category,
  }) async {
    if (kIsWeb) return [];
    if (!_isInitialized) await init();
    if (!await areNotificationsEnabled()) return [];

    final List<Map<String, dynamic>> scheduled = [];
    final now = DateTime.now();

    for (final mins in reminderOffsetsMinutes) {
      final reminderTime = dueDateTime.subtract(Duration(minutes: mins));
      if (reminderTime.isBefore(now)) continue;

      final notifId = (taskId * 1000 + (mins % 1000)) % 100000000;
      final earlyText = mins == 0
          ? 'Due right now!'
          : mins < 60
              ? 'Due in $mins minutes'
              : mins == 60
                  ? 'Due in 1 hour'
                  : mins < 1440
                      ? 'Due in ${mins ~/ 60} hours'
                      : 'Due tomorrow';

      final notifTitle = '⏰ ${category ?? 'Task'}: $title';
      final notifBody = description != null && description.isNotEmpty
          ? '$earlyText • $description'
          : earlyText;

      final scheduledTz = tz.TZDateTime.from(reminderTime, tz.local);
      final notificationDetails = _buildAlarmDetails();

      final success = await _zonedScheduleWithAlarmFallback(
        notifId: notifId,
        title: notifTitle,
        body: notifBody,
        scheduledTz: scheduledTz,
        details: notificationDetails,
        payload: 'task_$taskId',
      );

      if (success) {
        scheduled.add({
          'notification_id': notifId,
          'reminder_date_time': reminderTime.toIso8601String(),
          'minutes_before': mins,
          'repeat_interval': 'None',
        });
      }
    }

    // Custom reminder date/time if provided and in future
    if (customReminderDateTime != null && customReminderDateTime.isAfter(now)) {
      final notifId = (taskId * 1000 + 999) % 100000000;
      final scheduledTz =
          tz.TZDateTime.from(customReminderDateTime, tz.local);
      final notificationDetails = _buildAlarmDetails();

      final success = await _zonedScheduleWithAlarmFallback(
        notifId: notifId,
        title: '⏰ Alarm: $title',
        body: description != null && description.isNotEmpty
            ? description
            : 'Scheduled task alarm',
        scheduledTz: scheduledTz,
        details: notificationDetails,
        payload: 'task_$taskId',
      );
      if (success) {
        scheduled.add({
          'notification_id': notifId,
          'reminder_date_time': customReminderDateTime.toIso8601String(),
          'minutes_before': 0,
          'repeat_interval': 'Custom',
        });
      }
    }

    return scheduled;
  }

  /// Cancels all scheduled notification IDs for a task
  Future<void> cancelMultipleTaskReminders(List<int> notificationIds) async {
    for (final notifId in notificationIds) {
      try {
        await _notificationsPlugin.cancel(notifId);
      } catch (_) {}
    }
  }

  /// Schedules a planner/calendar event reminder ahead of time
  Future<bool> scheduleEventReminder({
    required int id,
    required String title,
    String? description,
    required DateTime eventDateTime,
    int? reminderMinutesBefore,
    String? eventType,
  }) async {
    if (kIsWeb) return false;
    if (!_isInitialized) await init();
    if (!await areNotificationsEnabled()) return false;

    final mins = reminderMinutesBefore ?? 0;
    final reminderTime = eventDateTime.subtract(Duration(minutes: mins));
    if (reminderTime.isBefore(DateTime.now())) return false;

    final notifId = 200000 + (id % 100000);
    final isCall = eventType == 'Call / Meeting';
    final earlyText = mins == 0
        ? 'Happening now!'
        : mins < 60
            ? 'Starting in $mins minutes'
            : mins == 60
                ? 'Starting in 1 hour'
                : mins < 1440
                    ? 'Starting in ${mins ~/ 60} hours'
                    : 'Starting in 1 day';

    final icon = isCall ? '📞' : '📅';
    final notifTitle = '$icon $eventType: $title';
    final notifBody = description != null && description.isNotEmpty
        ? '$earlyText • $description'
        : earlyText;

    final scheduledTz = tz.TZDateTime.from(reminderTime, tz.local);
    const androidDetails = AndroidNotificationDetails(
      'event_reminders_channel',
      'Planner & Meeting Reminders',
      channelDescription:
          'Advance reminders for campus drives, tests, and meetings',
      importance: Importance.max,
      priority: Priority.high,
      icon: 'ic_stat_skilltrack',
      playSound: true,
      enableVibration: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );

    return _zonedScheduleWithAlarmFallback(
      notifId: notifId,
      title: notifTitle,
      body: notifBody,
      scheduledTz: scheduledTz,
      details: notificationDetails,
      payload: 'event_$id',
    );
  }

  /// Cancels a scheduled event notification
  Future<void> cancelEventReminder(int id) async {
    try {
      final notifId = 200000 + (id % 100000);
      await _notificationsPlugin.cancel(notifId);
    } catch (_) {}
  }
}
