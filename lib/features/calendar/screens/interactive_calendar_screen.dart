import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../models/task_model.dart';
import '../../../repositories/tasks_repository.dart';
import '../../../services/task_reminder_service.dart';
import '../../tasks/screens/add_edit_task_dialog.dart';

class InteractiveCalendarScreen extends StatefulWidget {
  final DateTime? initialDate;

  const InteractiveCalendarScreen({super.key, this.initialDate});

  @override
  State<InteractiveCalendarScreen> createState() =>
      _InteractiveCalendarScreenState();
}

class _InteractiveCalendarScreenState extends State<InteractiveCalendarScreen> {
  final TasksRepository _tasksRepo = TasksRepository();

  late DateTime _selectedDate;
  late DateTime _displayedMonth;
  String _activeView = 'Monthly'; // 'Daily', 'Weekly', 'Monthly'
  List<TaskModel> _allTasks = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDate ?? DateTime.now();
    _displayedMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
    _loadTasks();
  }

  Future<void> _loadTasks() async {
    setState(() => _isLoading = true);
    final tasks = await _tasksRepo.getAllTasks();
    if (mounted) {
      setState(() {
        _allTasks = tasks;
        _isLoading = false;
      });
    }
  }

  List<TaskModel> _getTasksForDate(DateTime date) {
    final key =
        "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}";
    return _allTasks.where((t) {
      if (t.startDate != null && t.startDate!.startsWith(key)) return true;
      if (t.dueDate.startsWith(key)) return true;
      return false;
    }).toList();
  }

  Future<void> _addNewTaskOnDate(DateTime date) async {
    final newTask = await showDialog<TaskModel>(
      context: context,
      builder: (ctx) => AddEditTaskDialog(initialDueDate: date),
    );
    if (newTask != null) {
      final id = await _tasksRepo.addTask(newTask);
      await TaskReminderService().syncTaskReminders(newTask, id);
      _loadTasks();
    }
  }

  Future<void> _editTask(TaskModel task) async {
    final updated = await showDialog<TaskModel>(
      context: context,
      builder: (ctx) => AddEditTaskDialog(task: task),
    );
    if (updated != null) {
      await _tasksRepo.updateTask(updated);
      if (updated.id != null) {
        await TaskReminderService().syncTaskReminders(updated, updated.id!);
      }
      _loadTasks();
    }
  }

  void _changeMonth(int offset) {
    setState(() {
      _displayedMonth =
          DateTime(_displayedMonth.year, _displayedMonth.month + offset, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dayTasks = _getTasksForDate(_selectedDate);

    return Scaffold(
      backgroundColor: AppColors.mainBackground,
      appBar: AppBar(
        title: const Text('Interactive Planner'),
        actions: [
          // View Switcher (Daily, Weekly, Monthly)
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Daily', label: Text('Day')),
              ButtonSegment(value: 'Weekly', label: Text('Week')),
              ButtonSegment(value: 'Monthly', label: Text('Month')),
            ],
            selected: {_activeView},
            onSelectionChanged: (set) {
              setState(() => _activeView = set.first);
            },
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: AppColors.primaryPurple,
              selectedForegroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.primaryPurple,
        foregroundColor: Colors.white,
        tooltip: 'Add Task on Selected Date',
        onPressed: () => _addNewTaskOnDate(_selectedDate),
        child: const Icon(Icons.add_task_rounded),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadTasks,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_activeView == 'Monthly') _buildMonthlyView(),
                    if (_activeView == 'Weekly') _buildWeeklyView(),
                    if (_activeView == 'Daily') _buildDailyScheduleTimeline(),
                    const SizedBox(height: 20),

                    // Tasks for Selected Date Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Schedule for ${DateFormat('EEE, MMM d').format(_selectedDate)} (${dayTasks.length})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryText,
                          ),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Add Task'),
                          onPressed: () => _addNewTaskOnDate(_selectedDate),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (dayTasks.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: AppColors.cardBackground,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border, width: 1),
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              const Icon(Icons.event_available_rounded,
                                  color: AppColors.lightPurple, size: 28),
                              const SizedBox(height: 8),
                              const Text(
                                'No tasks or deadlines scheduled for this date.',
                                style: TextStyle(
                                    fontSize: 13, color: AppColors.mutedText),
                              ),
                              const SizedBox(height: 10),
                              ElevatedButton(
                                onPressed: () =>
                                    _addNewTaskOnDate(_selectedDate),
                                child: const Text('Schedule on This Date'),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: dayTasks.length,
                        itemBuilder: (ctx, i) {
                          final task = dayTasks[i];
                          final isExam = task.category == 'Examinations';
                          final isOverdue = task.isOverdue;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 12),
                            decoration: BoxDecoration(
                              color: AppColors.cardBackground,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isExam
                                    ? Colors.orange.withValues(alpha: 0.6)
                                    : (isOverdue
                                        ? AppColors.error
                                        : AppColors.border),
                                width: (isExam || isOverdue) ? 1.4 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  task.isCompleted
                                      ? Icons.check_circle_rounded
                                      : (isExam
                                          ? Icons.school_rounded
                                          : Icons.schedule_rounded),
                                  color: task.isCompleted
                                      ? AppColors.success
                                      : (isExam
                                          ? Colors.orange
                                          : AppColors.primaryPurple),
                                  size: 20,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        task.title,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.bold,
                                          color: task.isCompleted
                                              ? AppColors.mutedText
                                              : AppColors.primaryText,
                                          decoration: task.isCompleted
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${task.category} • Due ${task.dueTime ?? 'EOD'} • ${task.priority}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.secondaryText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.edit_outlined,
                                      size: 18, color: AppColors.mutedText),
                                  onPressed: () => _editTask(task),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 60),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildMonthlyView() {
    final daysInMonth = DateUtils.getDaysInMonth(
        _displayedMonth.year, _displayedMonth.month);
    final firstDayOffset =
        DateTime(_displayedMonth.year, _displayedMonth.month, 1).weekday - 1;

    return CustomCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Month navigation bar
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => _changeMonth(-1),
              ),
              Text(
                DateFormat('MMMM yyyy').format(_displayedMonth),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryText,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () => _changeMonth(1),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Day of week labels
          Row(
            children: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
                .map((d) => Expanded(
                      child: Center(
                        child: Text(
                          d,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.secondaryText,
                          ),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),

          // Calendar Grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: daysInMonth + firstDayOffset,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 1.1,
            ),
            itemBuilder: (ctx, i) {
              if (i < firstDayOffset) return const SizedBox.shrink();

              final dayNum = i - firstDayOffset + 1;
              final dayDate = DateTime(
                  _displayedMonth.year, _displayedMonth.month, dayNum);
              final isToday = DateUtils.isSameDay(dayDate, DateTime.now());
              final isSelected = DateUtils.isSameDay(dayDate, _selectedDate);

              final tasksOnDay = _getTasksForDate(dayDate);
              final hasExam =
                  tasksOnDay.any((t) => t.category == 'Examinations');
              final hasPending = tasksOnDay.any((t) => !t.isCompleted);

              return InkWell(
                onTap: () {
                  setState(() => _selectedDate = dayDate);
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primaryPurple
                        : (isToday
                            ? AppColors.secondaryCard
                            : Colors.transparent),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: hasExam
                          ? Colors.orange
                          : (isSelected
                              ? AppColors.primaryPurple
                              : (isToday
                                  ? AppColors.primaryPurple.withValues(alpha: 0.5)
                                  : Colors.transparent)),
                      width: hasExam ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNum',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: (isSelected || isToday)
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isSelected
                              ? Colors.white
                              : (isToday
                                  ? AppColors.primaryPurple
                                  : AppColors.primaryText),
                        ),
                      ),
                      if (tasksOnDay.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Colors.white
                                    : (hasExam
                                        ? Colors.orange
                                        : (hasPending
                                            ? AppColors.primaryPurple
                                            : AppColors.success)),
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyView() {
    final monday = _selectedDate.subtract(Duration(days: _selectedDate.weekday - 1));
    final weekDays = List.generate(7, (i) => monday.add(Duration(days: i)));

    return CustomCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () {
                  setState(() => _selectedDate = _selectedDate.subtract(const Duration(days: 7)));
                },
              ),
              Text(
                'Week of ${DateFormat('MMM d').format(monday)}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryText,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () {
                  setState(() => _selectedDate = _selectedDate.add(const Duration(days: 7)));
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: weekDays.map((d) {
              final isSelected = DateUtils.isSameDay(d, _selectedDate);
              final isToday = DateUtils.isSameDay(d, DateTime.now());
              final tasks = _getTasksForDate(d);

              return Expanded(
                child: InkWell(
                  onTap: () => setState(() => _selectedDate = d),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primaryPurple
                          : (isToday ? AppColors.secondaryCard : Colors.transparent),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Text(
                          DateFormat('E').format(d).substring(0, 1),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isSelected
                                ? Colors.white
                                : AppColors.secondaryText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${d.day}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: isSelected ? Colors.white : AppColors.primaryText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: tasks.isNotEmpty
                                ? (isSelected ? Colors.white : AppColors.primaryPurple)
                                : Colors.transparent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyScheduleTimeline() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Daily Timeline & Hourly Blocks',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryText,
            ),
          ),
          const SizedBox(height: 10),
          ...['09:00 AM', '11:00 AM', '01:00 PM', '03:00 PM', '05:00 PM', '07:00 PM', '09:00 PM'].map((h) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 70,
                    child: Text(
                      h,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.secondaryText,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Container(width: 2, height: 28, color: AppColors.border),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Study & Practice Slot',
                      style: TextStyle(
                          fontSize: 11.5, color: AppColors.mutedText),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
