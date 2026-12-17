import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/search_filter_bar.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/spring_checkbox.dart';
import '../../../core/widgets/confetti_overlay.dart';
import '../../../core/utils/date_formatter.dart';
import '../../../services/task_reminder_service.dart';
import '../../../models/task_model.dart';
import '../../../models/learning_goal.dart';
import '../../../models/recurring_task.dart';
import '../../../repositories/tasks_repository.dart';
import '../../../repositories/app_notification_repository.dart';
import '../../../repositories/recurring_task_repository.dart';
import 'add_edit_task_dialog.dart';
import 'add_edit_goal_dialog.dart';
import '../../focus/screens/pomodoro_timer_screen.dart';
import '../../calendar/screens/interactive_calendar_screen.dart';
import '../../notifications/screens/notification_center_screen.dart';
import '../../notifications/widgets/quick_alarm_dialog.dart';
import '../../profile/screens/profile_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => TasksScreenState();
}

class TasksScreenState extends State<TasksScreen>
    with SingleTickerProviderStateMixin {
  final TasksRepository _repository = TasksRepository();
  final AppNotificationRepository _notifRepo = AppNotificationRepository();
  final RecurringTaskRepository _recurringRepo = RecurringTaskRepository();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _quickTaskController = TextEditingController();

  late TabController _tabController;
  List<TaskModel> _allTasks = [];
  List<LearningGoal> _learningGoals = [];
  List<RecurringTask> _recurringTasks = [];
  bool _isLoading = true;

  // Filters & Sorting
  String _selectedCategory = 'All';
  String _selectedPriority = 'All';
  final String _selectedStatus = 'All';
  String _sortBy = 'due_date_asc';
  String _quickFilter = 'All'; // 'All', 'Overdue', 'Important'

  // Bulk Selection Mode
  bool _isSelectionMode = false;
  final Set<int> _selectedTaskIds = {};
  int _unreadNotifications = 0;
  bool _targetsExpanded = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
      }
    });
    _loadData();
  }

  void reload({bool silent = false}) {
    _loadData(silent: silent);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    _quickTaskController.dispose();
    super.dispose();
  }

  Future<void> _loadData({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }
    TaskReminderService().processTriggeredReminders().catchError((_) {});
    final results = await Future.wait([
      _repository.getAllTasks(
        category: _selectedCategory,
        priority: _selectedPriority,
        status: _selectedStatus,
        searchQuery: _searchController.text,
        sortBy: _sortBy,
      ),
      _repository.getLearningGoals(),
      _notifRepo.getUnreadCount(),
      _recurringRepo.getAllRecurringTasks(),
    ]);
    final tasks = results[0] as List<TaskModel>;
    final goals = results[1] as List<LearningGoal>;
    final unread = results[2] as int;
    final recurring = results[3] as List<RecurringTask>;

    if (mounted) {
      setState(() {
        _allTasks = tasks;
        _learningGoals = goals;
        _unreadNotifications = unread;
        _recurringTasks = recurring;
        _isLoading = false;
      });
    }
  }

  List<TaskModel> _getFilteredTasksForTab(int tabIndex) {
    List<TaskModel> baseList;
    switch (tabIndex) {
      case 0: // Today
        baseList = _allTasks.where((t) => t.isToday && !t.isCompleted).toList();
        break;
      case 1: // Upcoming
        baseList = _allTasks.where((t) => t.isUpcoming && !t.isCompleted).toList();
        break;
      case 2: // Completed
        baseList = _allTasks.where((t) => t.isCompleted).toList();
        break;
      default:
        baseList = _allTasks;
    }

    if (_quickFilter == 'Overdue') {
      return _allTasks.where((t) => t.isOverdue && !t.isCompleted).toList();
    } else if (_quickFilter == 'Important') {
      return baseList.where((t) => t.isImportant).toList();
    }
    return baseList;
  }

  Future<void> _quickAddTask(String text) async {
    final title = text.trim();
    if (title.isEmpty) return;
    _quickTaskController.clear();
    HapticFeedback.lightImpact();

    final now = DateTime.now();
    final todayStr = DateFormat('yyyy-MM-dd').format(now);
    final nextHour = now.add(const Duration(hours: 1));
    final dueTimeStr =
        '${nextHour.hour.toString().padLeft(2, '0')}:00';

    final task = TaskModel(
      title: title,
      category: 'College',
      priority: 'Medium',
      dueDate: todayStr,
      dueTime: dueTimeStr,
      status: 'Not Started',
    );

    await _repository.addTask(task);
    _loadData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Added "$title" to Today\'s tasks!'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _postponeTask(TaskModel task) async {
    final now = DateTime.now();
    DateTime currentDue;
    try {
      currentDue = task.dueDateTime ?? now;
    } catch (_) {
      currentDue = now;
    }

    final option = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.cardBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'Postpone: "${task.title}"',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryText,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.schedule_rounded,
                    color: AppColors.primaryPurple),
                title: const Text('Postpone by 1 Hour'),
                onTap: () => Navigator.pop(ctx, '1_hour'),
              ),
              ListTile(
                leading: const Icon(Icons.today_rounded,
                    color: AppColors.primaryPurple),
                title: const Text('Postpone to Tomorrow (same time)'),
                onTap: () => Navigator.pop(ctx, 'tomorrow'),
              ),
              ListTile(
                leading: const Icon(Icons.next_week_rounded,
                    color: AppColors.primaryPurple),
                title: const Text('Postpone to Next Week'),
                onTap: () => Navigator.pop(ctx, 'next_week'),
              ),
              ListTile(
                leading: const Icon(Icons.edit_calendar_rounded,
                    color: AppColors.primaryPurple),
                title: const Text('Pick Custom Date & Time'),
                onTap: () => Navigator.pop(ctx, 'custom'),
              ),
            ],
          ),
        ),
      ),
    );

    if (option == null) return;

    DateTime newDue = currentDue;
    if (option == '1_hour') {
      newDue = now.add(const Duration(hours: 1));
    } else if (option == 'tomorrow') {
      newDue = currentDue.add(const Duration(days: 1));
    } else if (option == 'next_week') {
      newDue = currentDue.add(const Duration(days: 7));
    } else if (option == 'custom') {
      final pickedDate = await showDatePicker(
        context: context,
        initialDate: currentDue.isAfter(now) ? currentDue : now,
        firstDate: now,
        lastDate: DateTime(2030),
      );
      if (pickedDate != null && mounted) {
        final pickedTime = await showTimePicker(
          context: context,
          initialTime:
              TimeOfDay(hour: currentDue.hour, minute: currentDue.minute),
        );
        newDue = DateTime(
          pickedDate.year,
          pickedDate.month,
          pickedDate.day,
          pickedTime?.hour ?? currentDue.hour,
          pickedTime?.minute ?? currentDue.minute,
        );
      } else {
        return;
      }
    }

    final newDueTimeStr =
        '${newDue.hour.toString().padLeft(2, '0')}:${newDue.minute.toString().padLeft(2, '0')}';
    final oldDue = task.dueDateTime;
    final oldReminder = task.reminderDateTimeValue;
    DateTime? shiftedReminder;
    if (oldDue != null && oldReminder != null) {
      shiftedReminder = newDue.add(oldReminder.difference(oldDue));
    } else if (task.earlyReminderMinutes != null) {
      shiftedReminder =
          newDue.subtract(Duration(minutes: task.earlyReminderMinutes!));
    }

    final updatedTask = task.copyWith(
      dueDate: newDue.toIso8601String(),
      dueTime: newDueTimeStr,
      status: 'In Progress',
      isCompleted: false,
      reminderDateTime: shiftedReminder?.toIso8601String(),
      clearReminderDateTime: shiftedReminder == null && task.reminderDateTime != null,
    );

    await _repository.updateTask(updatedTask);
    if (task.id != null) {
      await TaskReminderService().syncTaskReminders(updatedTask, task.id!);
    }

    _loadData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Postponed to ${DateFormat('MMM d, h:mm a').format(newDue)}'),
        ),
      );
    }
  }

  Future<void> _addTask() async {
    final newTask = await showDialog<TaskModel>(
      context: context,
      builder: (context) => const AddEditTaskDialog(),
    );

    if (newTask != null) {
      final id = await _repository.addTask(newTask);
      await TaskReminderService().syncTaskReminders(newTask, id);
      _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Task added successfully')),
        );
      }
    }
  }

  Future<void> _addRecurringRule() async {
    final res = await showDialog<TaskModel>(
      context: context,
      builder: (_) =>
          const AddEditTaskDialog(initialRepeatFrequency: 'Daily'),
    );
    if (res == null) return;

    final frequency =
        res.repeatFrequency == 'None' ? 'Daily' : res.repeatFrequency;
    final rt = RecurringTask(
      title: res.title,
      description: res.description,
      category: res.category,
      priority: res.priority,
      frequency: frequency,
      startDate: DateFormat('yyyy-MM-dd').format(DateTime.now()),
      dueTime: res.dueTime,
      tags: res.tags,
    );
    await _recurringRepo.addRecurringTask(rt);
    _loadData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Recurring rule added')),
      );
    }
  }

  Future<void> _editTask(TaskModel task) async {
    final updated = await showDialog<TaskModel>(
      context: context,
      builder: (context) => AddEditTaskDialog(task: task),
    );

    if (updated != null) {
      await _repository.updateTask(updated);
      if (updated.id != null) {
        await TaskReminderService().syncTaskReminders(updated, updated.id!);
      }
      _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Task updated')),
        );
      }
    }
  }

  Future<void> _duplicateTask(TaskModel task) async {
    if (task.id == null) return;
    await _repository.duplicateTask(task.id!);
    _loadData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Duplicated "${task.title}"')),
      );
    }
  }

  Future<void> _deleteTask(TaskModel task) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Delete Task',
      content: 'Are you sure you want to delete "${task.title}"?',
    );

    if (confirmed) {
      if (task.id != null) {
        await TaskReminderService().cancelTaskReminders(task.id!);
        await _repository.deleteTask(task.id!);
      }
      _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Task deleted')),
        );
      }
    }
  }

  Future<void> _toggleComplete(TaskModel task) async {
    HapticFeedback.mediumImpact();
    final newStatus = !task.isCompleted;
    if (task.id != null) {
      if (newStatus) {
        await TaskReminderService().cancelTaskReminders(task.id!);
      }
      await _repository.toggleTaskComplete(task.id!, task.isCompleted);
      if (!newStatus) {
        final restored =
            task.copyWith(isCompleted: false, status: 'In Progress');
        await TaskReminderService().syncTaskReminders(restored, task.id!);
      }
    }
    _loadData();

    if (mounted) {
      if (newStatus) {
        final remainingPending =
            _allTasks.where((t) => !t.isCompleted && t.id != task.id).length;
        if (remainingPending == 0 && _allTasks.isNotEmpty) {
          ConfettiOverlay.show(context);
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(newStatus
              ? 'Task marked completed 🎉'
              : 'Task restored to In Progress'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => _toggleComplete(task.copyWith(isCompleted: newStatus)),
          ),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  // --- Bulk Actions ---
  void _toggleSelectionMode() {
    setState(() {
      _isSelectionMode = !_isSelectionMode;
      _selectedTaskIds.clear();
    });
  }

  void _selectAllCurrent(List<TaskModel> currentTasks) {
    setState(() {
      if (_selectedTaskIds.length == currentTasks.length) {
        _selectedTaskIds.clear();
      } else {
        _selectedTaskIds.clear();
        for (final t in currentTasks) {
          if (t.id != null) _selectedTaskIds.add(t.id!);
        }
      }
    });
  }

  Future<void> _bulkComplete() async {
    if (_selectedTaskIds.isEmpty) return;
    HapticFeedback.mediumImpact();
    final reminderService = TaskReminderService();
    for (final id in _selectedTaskIds) {
      await reminderService.cancelTaskReminders(id);
    }
    await _repository.bulkCompleteTasks(_selectedTaskIds.toList());
    _loadData();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Marked ${_selectedTaskIds.length} tasks completed!'),
        ),
      );
      setState(() {
        _isSelectionMode = false;
        _selectedTaskIds.clear();
      });
    }
  }

  Future<void> _bulkDelete() async {
    if (_selectedTaskIds.isEmpty) return;
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Bulk Delete Tasks',
      content:
          'Are you sure you want to permanently delete ${_selectedTaskIds.length} selected tasks?',
    );

    if (confirmed) {
      final reminderService = TaskReminderService();
      for (final id in _selectedTaskIds) {
        await reminderService.cancelTaskReminders(id);
      }
      await _repository.bulkDeleteTasks(_selectedTaskIds.toList());
      _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Selected tasks deleted')),
        );
        setState(() {
          _isSelectionMode = false;
          _selectedTaskIds.clear();
        });
      }
    }
  }

  void _startFocusTimer([TaskModel? task]) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => PomodoroTimerScreen(linkedTask: task),
      ),
    ).then((_) => _loadData());
  }

  void _openInteractivePlanner() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => const InteractiveCalendarScreen(),
      ),
    ).then((_) => _loadData());
  }

  void _openNotificationCenter() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => const NotificationCenterScreen(),
      ),
    ).then((_) => _loadData());
  }

  void _openRecurringTasksSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.75,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.repeat_rounded,
                                color: AppColors.primaryPurple, size: 22),
                            const SizedBox(width: 8),
                            Text(
                              'Recurring Rules (${_recurringTasks.length})',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryText,
                              ),
                            ),
                          ],
                        ),
                        ElevatedButton.icon(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _addRecurringRule();
                          },
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Add Rule'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryPurple,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Recurring tasks auto-generate daily habits, study schedules, and interview drills.',
                      style: TextStyle(
                          fontSize: 12, color: AppColors.secondaryText),
                    ),
                    const SizedBox(height: 14),
                    if (_recurringTasks.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            'No recurring rules configured yet.\nTap "Add Rule" to automate daily habits.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: AppColors.mutedText, fontSize: 12.5),
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: _recurringTasks.length,
                          itemBuilder: (context, idx) {
                            final rt = _recurringTasks[idx];
                            return _buildRecurringCard(rt);
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ).then((_) => _loadData());
  }

  // --- Goal Actions ---
  Future<void> _addGoal() async {
    final newGoal = await showDialog<LearningGoal>(
      context: context,
      builder: (context) => const AddEditGoalDialog(),
    );

    if (newGoal != null) {
      await _repository.addLearningGoal(newGoal);
      _loadData();
    }
  }

  Future<void> _incrementGoal(LearningGoal goal) async {
    HapticFeedback.lightImpact();
    await _repository.incrementGoal(goal.id!);
    if (goal.currentCount + 1 >= goal.targetCount) {
      if (mounted) ConfettiOverlay.show(context);
    }
    _loadData();
  }

  Future<void> _deleteGoal(LearningGoal goal) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Delete Goal',
      content: 'Are you sure you want to delete "${goal.title}"?',
    );
    if (confirmed) {
      await _repository.deleteLearningGoal(goal.id!);
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentTasks = _getFilteredTasksForTab(_tabController.index);

    return Scaffold(
      appBar: AppBar(
        title: _isSelectionMode
            ? Text('${_selectedTaskIds.length} Selected')
            : const Text('Tasks & Productivity'),
        actions: [
          if (_isSelectionMode) ...[
            IconButton(
              icon: const Icon(Icons.select_all_rounded),
              tooltip: 'Select All',
              onPressed: () => _selectAllCurrent(currentTasks),
            ),
            IconButton(
              icon: const Icon(Icons.check_circle_outline, color: AppColors.success),
              tooltip: 'Bulk Complete',
              onPressed: _bulkComplete,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: AppColors.error),
              tooltip: 'Bulk Delete',
              onPressed: _bulkDelete,
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: _toggleSelectionMode,
            ),
          ] else ...[
            IconButton(
              icon: const Icon(Icons.alarm_add_rounded, size: 21),
              tooltip: 'Set Real-Time Alarm',
              onPressed: () async {
                final created = await QuickAlarmDialog.show(context);
                if (created) {
                  _loadData();
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.timer_outlined, size: 21),
              tooltip: 'Pomodoro Focus Timer',
              onPressed: () => _startFocusTimer(),
            ),
            IconButton(
              icon: const Icon(Icons.calendar_month_rounded, size: 21),
              tooltip: 'Interactive Calendar Planner',
              onPressed: _openInteractivePlanner,
            ),
            Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.notifications_outlined, size: 21),
                  tooltip: 'Notification Center',
                  onPressed: _openNotificationCenter,
                ),
                if (_unreadNotifications > 0)
                  Positioned(
                    right: 8,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: AppColors.primaryPurple,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$_unreadNotifications',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (val) {
                if (val == 'select') {
                  _toggleSelectionMode();
                } else if (val == 'recurring') {
                  _openRecurringTasksSheet();
                } else if (val == 'profile') {
                  Navigator.of(context).push(
                    MaterialPageRoute(builder: (ctx) => const ProfileScreen()),
                  );
                }
              },
              itemBuilder: (ctx) => [
                const PopupMenuItem(
                  value: 'select',
                  child: Row(
                    children: [
                      Icon(Icons.checklist_rounded, size: 16),
                      SizedBox(width: 8),
                      Text('Bulk Select Mode'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'recurring',
                  child: Row(
                    children: [
                      Icon(Icons.repeat_rounded, size: 16),
                      SizedBox(width: 8),
                      Text('Recurring Rules'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'profile',
                  child: Row(
                    children: [
                      Icon(Icons.account_circle_outlined, size: 16),
                      SizedBox(width: 8),
                      Text('Profile & Settings'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppColors.brightAccent,
          labelColor: AppColors.brightAccent,
          unselectedLabelColor: AppColors.mutedText,
          labelStyle:
              const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: [
            Tab(
                text:
                    'Today (${_allTasks.where((t) => t.isToday && !t.isCompleted).length})'),
            Tab(
                text:
                    'Upcoming (${_allTasks.where((t) => t.isUpcoming && !t.isCompleted).length})'),
            Tab(
                text:
                    'Completed (${_allTasks.where((t) => t.isCompleted).length})'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primaryPurple,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        onPressed: _addTask,
        icon: const Icon(Icons.add),
        label: const Text(
          'Add Task',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.brightAccent))
          : RefreshIndicator(
              color: AppColors.primaryPurple,
              backgroundColor: AppColors.cardBackground,
              onRefresh: () async {
                HapticFeedback.lightImpact();
                await _loadData();
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 90),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1-Tap Quick Task Bar (High above the fold for fast capture)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                      child: _buildQuickTaskBar(),
                    ),

                    // Learning Targets Carousel (Compact & Collapsible)
                    if (_learningGoals.isNotEmpty || _tabController.index == 0) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            InkWell(
                              onTap: () => setState(
                                  () => _targetsExpanded = !_targetsExpanded),
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      _learningGoals.isEmpty
                                          ? 'Daily & Weekly Targets'
                                          : 'Targets (${_learningGoals.length})',
                                      style: const TextStyle(
                                        color: AppColors.primaryText,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      _targetsExpanded
                                          ? Icons.keyboard_arrow_up_rounded
                                          : Icons.keyboard_arrow_down_rounded,
                                      size: 18,
                                      color: AppColors.mutedText,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                minimumSize: Size.zero,
                              ),
                              icon: const Icon(Icons.add_task, size: 15),
                              label: const Text('Add Target',
                                  style: TextStyle(fontSize: 12)),
                              onPressed: _addGoal,
                            ),
                          ],
                        ),
                      ),
                      if (_targetsExpanded) ...[
                        if (_learningGoals.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: CustomCard(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 10),
                              child: Row(
                                children: [
                                  const Icon(Icons.lightbulb_outline,
                                      color: AppColors.primaryPurple, size: 20),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Text(
                                      'Set targets like "Solve 5 DSA problems".',
                                      style: TextStyle(
                                          color: AppColors.secondaryText,
                                          fontSize: 12),
                                    ),
                                  ),
                                  ElevatedButton(
                                    onPressed: _addGoal,
                                    style: ElevatedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 6),
                                      minimumSize: Size.zero,
                                    ),
                                    child: const Text('Set Goal',
                                        style: TextStyle(fontSize: 11)),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          SizedBox(
                            height: 120,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: _learningGoals.length,
                              itemBuilder: (context, index) {
                                final goal = _learningGoals[index];
                                return _buildGoalCard(goal);
                              },
                            ),
                          ),
                        const SizedBox(height: 8),
                      ],
                    ],

                    // Search Bar
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                      child: SearchFilterBar(
                        controller: _searchController,
                        hintText: 'Search tasks, tags (#dsa), or descriptions...',
                        onChanged: (_) => _loadData(),
                      ),
                    ),

                    // Quick Filter Chips (All, Overdue, Important)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Row(
                        children: [
                          FilterChip(
                            label: const Text('All'),
                            selected: _quickFilter == 'All',
                            selectedColor: const Color(0xFFEDE9FE),
                            checkmarkColor: AppColors.primaryPurple,
                            labelStyle: TextStyle(
                              color: _quickFilter == 'All'
                                  ? AppColors.primaryPurple
                                  : AppColors.secondaryText,
                              fontWeight: _quickFilter == 'All'
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              fontSize: 12,
                            ),
                            onSelected: (_) =>
                                setState(() => _quickFilter = 'All'),
                          ),
                          const SizedBox(width: 8),
                          FilterChip(
                            avatar: _allTasks.any((t) => t.isOverdue && !t.isCompleted)
                                ? const Icon(Icons.warning_amber_rounded,
                                    size: 14, color: AppColors.error)
                                : null,
                            label: Text(
                                'Overdue (${_allTasks.where((t) => t.isOverdue && !t.isCompleted).length})'),
                            selected: _quickFilter == 'Overdue',
                            selectedColor: const Color(0xFFFEE2E2),
                            checkmarkColor: AppColors.error,
                            labelStyle: TextStyle(
                              color: _quickFilter == 'Overdue'
                                  ? AppColors.error
                                  : (_allTasks.any((t) => t.isOverdue && !t.isCompleted)
                                      ? AppColors.error
                                      : AppColors.secondaryText),
                              fontWeight: _quickFilter == 'Overdue'
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              fontSize: 12,
                            ),
                            onSelected: (_) => setState(() =>
                                _quickFilter = _quickFilter == 'Overdue'
                                    ? 'All'
                                    : 'Overdue'),
                          ),
                          const SizedBox(width: 8),
                          FilterChip(
                            avatar: const Icon(Icons.star_rounded,
                                size: 14, color: Color(0xFFF59E0B)),
                            label: Text(
                                'Important (${_allTasks.where((t) => t.isImportant && !t.isCompleted).length})'),
                            selected: _quickFilter == 'Important',
                            selectedColor: const Color(0xFFFEF3C7),
                            checkmarkColor: const Color(0xFFB45309),
                            labelStyle: TextStyle(
                              color: _quickFilter == 'Important'
                                  ? const Color(0xFFB45309)
                                  : AppColors.secondaryText,
                              fontWeight: _quickFilter == 'Important'
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                              fontSize: 12,
                            ),
                            onSelected: (_) => setState(() =>
                                _quickFilter = _quickFilter == 'Important'
                                    ? 'All'
                                    : 'Important'),
                          ),
                        ],
                      ),
                    ),

                    // Overdue Alert Callout on Today Tab
                    if (_tabController.index == 0 &&
                        _allTasks.any((t) => t.isOverdue && !t.isCompleted) &&
                        _quickFilter != 'Overdue')
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                        child: InkWell(
                          onTap: () => setState(() => _quickFilter = 'Overdue'),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: const Color(0xFFFCA5A5), width: 1),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.warning_amber_rounded,
                                    color: AppColors.error, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'You have ${_allTasks.where((t) => t.isOverdue && !t.isCompleted).length} overdue tasks! Tap to review.',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.error,
                                    ),
                                  ),
                                ),
                                const Icon(Icons.arrow_forward_ios_rounded,
                                    color: AppColors.error, size: 12),
                              ],
                            ),
                          ),
                        ),
                      ),

                    // Filter Chips Bar (Category, Priority, Sorting)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Row(
                        children: [
                          _buildFilterDropdown(
                            label: 'Category: $_selectedCategory',
                            items: ['All', ...AppStrings.taskCategories],
                            value: _selectedCategory,
                            onChanged: (v) {
                              setState(() => _selectedCategory = v);
                              _loadData();
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildFilterDropdown(
                            label: 'Priority: $_selectedPriority',
                            items: ['All', ...AppStrings.taskPriorities],
                            value: _selectedPriority,
                            onChanged: (v) {
                              setState(() => _selectedPriority = v);
                              _loadData();
                            },
                          ),
                          const SizedBox(width: 8),
                          _buildFilterDropdown(
                            label: 'Sort',
                            items: const [
                              'due_date_asc',
                              'due_date_desc',
                              'priority_desc',
                              'title_asc',
                            ],
                            value: _sortBy,
                            displayMap: const {
                              'due_date_asc': 'Deadline (Soonest)',
                              'due_date_desc': 'Deadline (Latest)',
                              'priority_desc': 'Priority (High to Low)',
                              'title_asc': 'Title (A-Z)',
                            },
                            onChanged: (v) {
                              setState(() => _sortBy = v);
                              _loadData();
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Task Items List
                    if (currentTasks.isEmpty)
                      EmptyStateWidget(
                        icon: Icons.checklist_rounded,
                        title: _quickFilter == 'Overdue'
                            ? 'No Overdue Tasks!'
                            : _quickFilter == 'Important'
                                ? 'No Important Tasks Here'
                                : 'No Tasks in this Tab',
                        description: _quickFilter == 'Overdue'
                            ? 'Awesome job staying on track! You have no delayed tasks.'
                            : 'Add daily study sessions, assignment deadlines, or interview practice to keep progressing.',
                        actionLabel: 'Add Task',
                        onAction: _addTask,
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: currentTasks.length,
                        itemBuilder: (context, index) {
                          final task = currentTasks[index];
                          return _buildTaskCard(task);
                        },
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildFilterDropdown({
    required String label,
    required List<String> items,
    required String value,
    required ValueChanged<String> onChanged,
    Map<String, String>? displayMap,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryText,
          ),
          items: items.map((it) {
            final disp = displayMap?[it] ?? it;
            return DropdownMenuItem(value: it, child: Text(disp));
          }).toList(),
          onChanged: (val) {
            if (val != null) onChanged(val);
          },
        ),
      ),
    );
  }

  Widget _buildGoalCard(LearningGoal goal) {
    final isDone = goal.isCompleted || goal.currentCount >= goal.targetCount;

    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Container(
        width: 205,
        decoration: BoxDecoration(
          color: AppColors.cardBackground,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDone
                ? AppColors.success.withValues(alpha: 0.35)
                : AppColors.border,
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: (isDone ? AppColors.success : AppColors.primaryPurple)
                  .withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: isDone
                        ? AppColors.success.withValues(alpha: 0.12)
                        : const Color(0xFFEDE9FE),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    goal.goalType,
                    style: TextStyle(
                      color: isDone ? AppColors.success : AppColors.primaryPurple,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close,
                      size: 14, color: AppColors.mutedText),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () => _deleteGoal(goal),
                ),
              ],
            ),
            Text(
              goal.title,
              style: TextStyle(
                color: isDone ? AppColors.mutedText : AppColors.primaryText,
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                decoration: isDone ? TextDecoration.lineThrough : null,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Row(
              children: [
                SizedBox(
                  width: 32,
                  height: 32,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: (goal.progressPercentage / 100.0).clamp(0.0, 1.0),
                        strokeWidth: 3.5,
                        backgroundColor: AppColors.surfaceVariant,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isDone ? AppColors.success : const Color(0xFF7C3AED),
                        ),
                      ),
                      if (isDone)
                        const Icon(Icons.check, size: 14, color: AppColors.success)
                      else
                        Text(
                          '${goal.currentCount}',
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryPurple,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${goal.currentCount}/${goal.targetCount} target',
                    style: TextStyle(
                      color: isDone ? AppColors.success : AppColors.secondaryText,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                InkWell(
                  onTap: isDone ? null : () => _incrementGoal(goal),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: isDone
                          ? AppColors.surfaceVariant
                          : AppColors.primaryPurple,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isDone ? 'Done' : '+1',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDone ? AppColors.mutedText : Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVisualPriorityBadge(String priority) {
    Color bg;
    Color text;
    Color border;
    String label;

    switch (priority) {
      case 'Urgent':
        bg = const Color(0xFFFEE2E2);
        text = const Color(0xFFB91C1C);
        border = const Color(0xFFEF4444);
        label = '🚨 Urgent';
        break;
      case 'High':
        bg = const Color(0xFFFEE2E2);
        text = const Color(0xFFB91C1C);
        border = const Color(0xFFFCA5A5);
        label = '🔥 High';
        break;
      case 'Medium':
        bg = const Color(0xFFFEF3C7);
        text = const Color(0xFFB45309);
        border = const Color(0xFFFCD34D);
        label = '⚡ Med';
        break;
      case 'Low':
      default:
        bg = const Color(0xFFD1FAE5);
        text = const Color(0xFF047857);
        border = const Color(0xFF6EE7B7);
        label = '☕ Low';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: border, width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: text,
          fontSize: 10,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildCategoryIconAvatar(String category, bool isCompleted) {
    IconData icon;
    Color color;
    switch (category.toLowerCase()) {
      case 'dsa':
      case 'coding':
        icon = Icons.terminal_rounded;
        color = const Color(0xFF6366F1);
        break;
      case 'project':
      case 'development':
        icon = Icons.code_rounded;
        color = AppColors.primaryPurple;
        break;
      case 'study':
      case 'academics':
        icon = Icons.school_rounded;
        color = const Color(0xFF0EA5E9);
        break;
      case 'interview':
      case 'placement':
        icon = Icons.work_rounded;
        color = const Color(0xFF10B981);
        break;
      default:
        icon = Icons.task_alt_rounded;
        color = AppColors.primaryPurple;
        break;
    }

    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: isCompleted
            ? AppColors.border.withValues(alpha: 0.5)
            : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        icon,
        size: 18,
        color: isCompleted ? AppColors.mutedText : color,
      ),
    );
  }

  Widget _buildTaskCard(TaskModel task) {
    final isOverdue = task.isOverdue;
    final isSelected = _selectedTaskIds.contains(task.id);

    final priorityAccentColor = isOverdue
        ? AppColors.error
        : (task.priority == 'Urgent'
            ? const Color(0xFFEF4444)
            : task.priority == 'High'
                ? const Color(0xFFF97316)
                : task.priority == 'Medium'
                    ? const Color(0xFFF59E0B)
                    : const Color(0xFF10B981));

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: task.isCompleted ? 0.65 : 1.0,
      child: CustomCard(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: Border(
          left: BorderSide(
            color: priorityAccentColor,
            width: 3.5,
          ),
          top: const BorderSide(color: AppColors.border, width: 1),
          right: const BorderSide(color: AppColors.border, width: 1),
          bottom: const BorderSide(color: AppColors.border, width: 1),
        ),
        onTap: () {
          if (_isSelectionMode && task.id != null) {
            setState(() {
              if (isSelected) {
                _selectedTaskIds.remove(task.id!);
              } else {
                _selectedTaskIds.add(task.id!);
              }
            });
          } else {
            _editTask(task);
          }
        },
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (_isSelectionMode)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Checkbox(
                  value: isSelected,
                  activeColor: AppColors.primaryPurple,
                  onChanged: (val) {
                    if (task.id == null) return;
                    setState(() {
                      if (val == true) {
                        _selectedTaskIds.add(task.id!);
                      } else {
                        _selectedTaskIds.remove(task.id!);
                      }
                    });
                  },
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: _buildCategoryIconAvatar(task.category, task.isCompleted),
              ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        task.title,
                        style: TextStyle(
                          color: task.isCompleted
                              ? AppColors.mutedText
                              : AppColors.primaryText,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          decoration:
                              task.isCompleted ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                    if (task.repeatFrequency != 'None')
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: AppColors.secondaryCard,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '🔁 ${task.repeatFrequency}',
                          style: const TextStyle(
                              fontSize: 9.5,
                              color: AppColors.primaryPurple,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                  ],
                ),
                if (task.description != null &&
                    task.description!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    task.description!,
                    style: const TextStyle(
                        color: AppColors.secondaryText, fontSize: 11.5),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (isOverdue && !task.isCompleted)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEE2E2),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                              color: const Color(0xFFEF4444), width: 0.8),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.warning_amber_rounded,
                                size: 11, color: AppColors.error),
                            SizedBox(width: 3),
                            Text(
                              'Overdue',
                              style: TextStyle(
                                color: AppColors.error,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    _buildVisualPriorityBadge(task.priority),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.secondaryCard,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        task.category,
                        style: const TextStyle(
                          color: AppColors.primaryPurple,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isOverdue && !task.isCompleted
                              ? Icons.schedule_rounded
                              : Icons.schedule_outlined,
                          size: 13,
                          color: isOverdue && !task.isCompleted
                              ? AppColors.error
                              : AppColors.mutedText,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          DateFormatter.formatSmartDue(task.dueDate),
                          style: TextStyle(
                            color: isOverdue && !task.isCompleted
                                ? AppColors.error
                                : AppColors.secondaryText,
                            fontSize: 11,
                            fontWeight: isOverdue && !task.isCompleted
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                    if (task.earlyReminderLabel != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color:
                              AppColors.primaryPurple.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color:
                                AppColors.primaryPurple.withValues(alpha: 0.4),
                            width: 0.7,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.notifications_active,
                                size: 9.5, color: AppColors.lightPurple),
                            const SizedBox(width: 3),
                            Text(
                              task.earlyReminderLabel!,
                              style: const TextStyle(
                                color: AppColors.lightPurple,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (task.tags.isNotEmpty)
                      ...task.tags.map(
                        (tag) => Text(
                          '#$tag',
                          style: const TextStyle(
                            fontSize: 10.5,
                            color: AppColors.mutedText,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_isSelectionMode)
                SpringCheckbox(
                  value: task.isCompleted,
                  onChanged: (_) => _toggleComplete(task),
                ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded,
                    size: 18, color: AppColors.mutedText),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                color: AppColors.cardBackground,
                onSelected: (action) {
                  if (action == 'focus') {
                    _startFocusTimer(task);
                  } else if (action == 'postpone') {
                    _postponeTask(task);
                  } else if (action == 'duplicate') {
                    _duplicateTask(task);
                  } else if (action == 'edit') {
                    _editTask(task);
                  } else if (action == 'delete') {
                    _deleteTask(task);
                  } else if (action == 'toggle') {
                    _toggleComplete(task);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'postpone',
                    child: Row(
                      children: [
                        Icon(Icons.schedule_send_rounded,
                            size: 16, color: AppColors.primaryPurple),
                        SizedBox(width: 8),
                        Text('Postpone Deadline', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'focus',
                    child: Row(
                      children: [
                        Icon(Icons.timer_outlined, size: 16, color: AppColors.primaryPurple),
                        SizedBox(width: 8),
                        Text('Start Focus Timer', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'duplicate',
                    child: Row(
                      children: [
                        Icon(Icons.copy_rounded, size: 16, color: AppColors.secondaryText),
                        SizedBox(width: 8),
                        Text('Duplicate Task', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        Icon(Icons.edit_rounded, size: 16, color: AppColors.secondaryText),
                        SizedBox(width: 8),
                        Text('Edit', style: TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: 'toggle',
                    child: Row(
                      children: [
                        Icon(
                          task.isCompleted
                              ? Icons.replay_rounded
                              : Icons.check_circle_rounded,
                          size: 16,
                          color: AppColors.success,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          task.isCompleted ? 'Restore to Pending' : 'Mark Completed',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_rounded, size: 16, color: AppColors.error),
                        SizedBox(width: 8),
                        Text('Delete',
                            style: TextStyle(color: AppColors.error, fontSize: 13)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  );
  }

  Widget _buildQuickTaskBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryPurple.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Row(
        children: [
          const Icon(Icons.bolt_rounded, size: 20, color: AppColors.primaryPurple),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _quickTaskController,
              decoration: const InputDecoration(
                hintText: 'Quick Add to Today... (e.g. Solve 2 LeetCode)',
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: AppColors.mutedText,
                ),
                border: InputBorder.none,
                isDense: true,
              ),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryText,
              ),
              onSubmitted: _quickAddTask,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add_circle, color: AppColors.primaryPurple, size: 24),
            tooltip: 'Add to My Day',
            onPressed: () => _quickAddTask(_quickTaskController.text),
          ),
        ],
      ),
    );
  }

  Widget _buildRecurringCard(RecurringTask rt) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: rt.isActive ? AppColors.border : AppColors.border.withValues(alpha: 0.4),
          width: 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: rt.isActive
                  ? AppColors.primaryPurple.withValues(alpha: 0.1)
                  : Colors.grey.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.repeat_rounded,
              color: rt.isActive ? AppColors.primaryPurple : AppColors.mutedText,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rt.title,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.bold,
                    color: rt.isActive ? AppColors.primaryText : AppColors.mutedText,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.secondaryCard,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Every ${rt.frequency}${rt.dueTime != null ? " at ${rt.dueTime}" : ""}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryPurple,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.secondaryCard,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        rt.category,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.secondaryText,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Switch(
            value: rt.isActive,
            activeColor: AppColors.primaryPurple,
            onChanged: (val) async {
              if (rt.id != null) {
                await _recurringRepo.toggleActive(rt.id!, rt.isActive);
                _loadData();
              }
            },
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, size: 18, color: AppColors.secondaryText),
            onSelected: (val) async {
              if (val == 'delete' && rt.id != null) {
                await _recurringRepo.deleteRecurringTask(rt.id!);
                _loadData();
              } else if (val == 'run_now') {
                final task = _recurringRepo.buildTaskForDate(rt, DateTime.now());
                await _repository.addTask(task);
                _loadData();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Created task for Today from "${rt.title}"')),
                  );
                }
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'run_now',
                child: Row(
                  children: [
                    Icon(Icons.play_arrow_rounded, size: 16, color: AppColors.primaryPurple),
                    SizedBox(width: 8),
                    Text('Generate for Today Now', style: TextStyle(fontSize: 13)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_rounded, size: 16, color: AppColors.error),
                    SizedBox(width: 8),
                    Text('Delete Rule', style: TextStyle(color: AppColors.error, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
