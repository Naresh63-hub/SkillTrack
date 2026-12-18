import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../models/app_notification.dart';
import '../../../repositories/app_notification_repository.dart';
import '../../../repositories/tasks_repository.dart';
import '../../../services/sync_event_bus.dart';
import '../../../services/task_reminder_service.dart';
import '../widgets/quick_alarm_dialog.dart';

class NotificationCenterScreen extends StatefulWidget {
  const NotificationCenterScreen({super.key});

  @override
  State<NotificationCenterScreen> createState() =>
      _NotificationCenterScreenState();
}

class _NotificationCenterScreenState extends State<NotificationCenterScreen> {
  final AppNotificationRepository _repo = AppNotificationRepository();
  final TasksRepository _tasksRepo = TasksRepository();
  final TaskReminderService _reminderService = TaskReminderService();

  List<AppNotification> _notifications = [];
  List<Map<String, dynamic>> _upcomingAlarms = [];
  NotificationPermissionStatus _permissionStatus =
      const NotificationPermissionStatus(
    notificationsAllowed: true,
    exactAlarmsAllowed: true,
  );
  bool _isLoading = true;
  String _selectedCategory = 'All';
  StreamSubscription<Set<String>>? _syncSub;
  Timer? _countdownTimer;

  final List<String> _categories = [
    'All',
    'Task reminders',
    'Assignment deadlines',
    'Examination reminders',
    'Study reminders',
    'Learning streak alerts',
    'Roadmap milestones',
    'Certificate achievements',
    'Placement preparation goals',
  ];

  @override
  void initState() {
    super.initState();
    _loadNotifications();
    _syncSub = SyncEventBus.instance.onTablesChanged.listen((tables) {
      if (tables.contains('notifications') ||
          tables.contains('task_reminders') ||
          tables.contains('tasks')) {
        _loadNotifications();
      }
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _upcomingAlarms.isNotEmpty) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _syncSub?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadNotifications() async {
    if (_notifications.isEmpty && _upcomingAlarms.isEmpty) {
      setState(() => _isLoading = true);
    }
    final list = await _repo.getAllNotifications(
      category: _selectedCategory == 'All' ? null : _selectedCategory,
    );
    List<Map<String, dynamic>> upcoming = [];
    try {
      upcoming = await _tasksRepo.getUpcomingTaskReminders();
    } catch (_) {}
    final perms = await NotificationService.instance.getPermissionStatus();
    if (mounted) {
      setState(() {
        _notifications = list;
        _upcomingAlarms = upcoming;
        _permissionStatus = perms;
        _isLoading = false;
      });
    }
  }

  String _formatCountdown(String? iso) {
    final dt = iso != null ? DateTime.tryParse(iso) : null;
    if (dt == null) return '';
    final diff = dt.difference(DateTime.now());
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    if (diff.isNegative) return 'Due now ($hh:$mm)';
    if (diff.inMinutes < 1) return 'In <1 min ($hh:$mm)';
    if (diff.inMinutes < 60) return 'In ${diff.inMinutes}m ($hh:$mm)';
    if (diff.inHours < 24) {
      return 'In ${diff.inHours}h ${diff.inMinutes % 60}m ($hh:$mm)';
    }
    return 'In ${diff.inDays}d ($hh:$mm)';
  }

  Future<void> _openQuickAlarmDialog() async {
    final created = await QuickAlarmDialog.show(context);
    if (created && mounted) {
      await _loadNotifications();
    }
  }

  Future<void> _markRead(AppNotification notif) async {
    if (notif.id != null && !notif.isRead) {
      await _repo.markAsRead(notif.id!);
      _loadNotifications();
    }
  }

  Future<void> _markAllRead() async {
    await _repo.markAllAsRead();
    _loadNotifications();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All notifications marked as read')),
      );
    }
  }

  Future<void> _clearAll() async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Clear Notifications',
      content: 'Are you sure you want to clear all notification history?',
    );
    if (confirmed) {
      await _repo.clearAll();
      _loadNotifications();
    }
  }

  Future<void> _delete(AppNotification notif) async {
    if (notif.id != null) {
      await _repo.deleteNotification(notif.id!);
      _loadNotifications();
    }
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'Assignment deadlines':
        return Icons.assignment_late_rounded;
      case 'Examination reminders':
        return Icons.school_rounded;
      case 'Study reminders':
        return Icons.menu_book_rounded;
      case 'Learning streak alerts':
        return Icons.local_fire_department_rounded;
      case 'Roadmap milestones':
        return Icons.alt_route_rounded;
      case 'Certificate achievements':
        return Icons.workspace_premium_rounded;
      case 'Placement preparation goals':
        return Icons.business_center_rounded;
      case 'Task reminders':
      default:
        return Icons.alarm_rounded;
    }
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'Assignment deadlines':
      case 'Examination reminders':
        return Colors.orange;
      case 'Learning streak alerts':
        return const Color(0xFFEF4444);
      case 'Certificate achievements':
        return Colors.amber.shade700;
      case 'Roadmap milestones':
      case 'Study reminders':
        return AppColors.primaryPurple;
      case 'Placement preparation goals':
        return Colors.teal;
      default:
        return AppColors.lightPurple;
    }
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _notifications.where((n) => !n.isRead).length;

    return Scaffold(
      backgroundColor: AppColors.mainBackground,
      appBar: AppBar(
        title: Row(
          children: [
            const Text('Notification Center'),
            if (unreadCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryPurple,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$unreadCount',
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.white),
                ),
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.alarm_add_rounded),
            tooltip: 'Set Real-Time Alarm',
            onPressed: _openQuickAlarmDialog,
          ),
          IconButton(
            icon: const Icon(Icons.notifications_active_outlined),
            tooltip: 'Test 5s Alarm',
            onPressed: () async {
              final ok =
                  await NotificationService.instance.scheduleQuickTestAlarm();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'Test alarm will ring in 5 seconds!'
                          : (NotificationService.instance.lastError ??
                              'Allow notification & alarm permissions in Android Settings.'),
                    ),
                  ),
                );
              }
            },
          ),
          if (_notifications.isNotEmpty) ...[
            IconButton(
              icon: const Icon(Icons.done_all_rounded),
              tooltip: 'Mark all as read',
              onPressed: _markAllRead,
            ),
            IconButton(
              icon: const Icon(Icons.delete_sweep_rounded),
              tooltip: 'Clear all',
              onPressed: _clearAll,
            ),
          ],
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!kIsWeb && !_permissionStatus.allGranted)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 2),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCD34D)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: AppColors.warning, size: 20),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Enable Android notifications & exact alarms so reminders ring on time even when closed.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.primaryText,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await NotificationService.instance.requestPermissions();
                      await _loadNotifications();
                    },
                    child: const Text('Allow'),
                  ),
                ],
              ),
            ),

          if (_upcomingAlarms.isNotEmpty)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.alarm_on_rounded,
                              size: 16, color: AppColors.primaryPurple),
                          const SizedBox(width: 6),
                          Text(
                            'Active Real-Time Alarms (${_upcomingAlarms.length})',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryText,
                            ),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: _openQuickAlarmDialog,
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('+ Add',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._upcomingAlarms.take(4).map((row) {
                    final remId = (row['reminder_id'] as num).toInt();
                    final taskId = (row['task_id'] as num).toInt();
                    final notifId = (row['notification_id'] as num).toInt();
                    final title = row['title'] as String? ?? 'Task Alarm';
                    final countdown =
                        _formatCountdown(row['reminder_date_time'] as String?);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryText,
                                  ),
                                ),
                                Text(
                                  countdown,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.primaryPurple,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.snooze_rounded,
                                size: 18, color: AppColors.primaryPurple),
                            tooltip: 'Snooze +10m',
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            constraints: const BoxConstraints(),
                            onPressed: () => _reminderService.snoozeReminder(
                              taskId: taskId,
                              reminderId: remId,
                              minutes: 10,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded,
                                size: 18, color: AppColors.mutedText),
                            tooltip: 'Cancel alarm',
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            constraints: const BoxConstraints(),
                            onPressed: () =>
                                _reminderService.cancelSingleReminder(
                                    remId, notifId),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),

          // Category filter pills
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: _categories.map((c) {
                final isSelected = _selectedCategory == c;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(c),
                    selected: isSelected,
                    selectedColor: AppColors.primaryPurple,
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : AppColors.primaryText,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      fontSize: 12,
                    ),
                    backgroundColor: AppColors.cardBackground,
                    onSelected: (val) {
                      setState(() => _selectedCategory = c);
                      _loadNotifications();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _notifications.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.notifications_none_rounded,
                        title: 'No Notifications Yet',
                        description:
                            'Scheduled task reminders, streak updates, and placement milestones will appear here.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        itemCount: _notifications.length,
                        separatorBuilder: (ctx, i) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) {
                          final notif = _notifications[i];
                          final icon = _getCategoryIcon(notif.category);
                          final color = _getCategoryColor(notif.category);

                          return InkWell(
                            onTap: () => _markRead(notif),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: notif.isRead
                                    ? AppColors.cardBackground
                                    : AppColors.secondaryCard.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: notif.isRead
                                      ? AppColors.border
                                      : AppColors.primaryPurple.withValues(alpha: 0.4),
                                  width: notif.isRead ? 1 : 1.4,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.15),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(icon, color: color, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                notif.title,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: notif.isRead
                                                      ? FontWeight.w600
                                                      : FontWeight.bold,
                                                  color: AppColors.primaryText,
                                                ),
                                              ),
                                            ),
                                            if (!notif.isRead)
                                              Container(
                                                width: 8,
                                                height: 8,
                                                decoration: const BoxDecoration(
                                                  color: AppColors.primaryPurple,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          notif.message,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: AppColors.secondaryText,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              notif.category,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: color,
                                              ),
                                            ),
                                            Text(
                                              notif.createdAt.split('T').first,
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                color: AppColors.mutedText,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.close,
                                        size: 16, color: AppColors.mutedText),
                                    onPressed: () => _delete(notif),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
