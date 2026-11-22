import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/confetti_overlay.dart';
import '../../../models/daily_goal.dart';
import '../../../models/task_model.dart';
import '../../../models/focus_session.dart';
import '../../../repositories/daily_goal_repository.dart';
import '../../../repositories/tasks_repository.dart';
import '../../../repositories/focus_repository.dart';
import '../../focus/screens/pomodoro_timer_screen.dart';

class SmartDailyPlannerScreen extends StatefulWidget {
  final DateTime? initialDate;

  const SmartDailyPlannerScreen({super.key, this.initialDate});

  @override
  State<SmartDailyPlannerScreen> createState() =>
      _SmartDailyPlannerScreenState();
}

class _SmartDailyPlannerScreenState extends State<SmartDailyPlannerScreen> {
  final DailyGoalRepository _goalsRepo = DailyGoalRepository();
  final TasksRepository _tasksRepo = TasksRepository();
  final FocusRepository _focusRepo = FocusRepository();

  late DateTime _selectedDate;
  List<DailyGoal> _dailyGoals = [];
  List<TaskModel> _dayTasks = [];
  List<FocusSession> _daySessions = [];
  int _totalFocusMinutesToday = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.initialDate ?? DateTime.now();
    _loadPlannerData();
  }

  String get _dateKey =>
      "${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}";

  Future<void> _loadPlannerData() async {
    setState(() => _isLoading = true);
    final goals = await _goalsRepo.getGoalsForDate(_dateKey);
    final allTasks = await _tasksRepo.getAllTasks();

    // Filter tasks for selected date
    final dayTasks = allTasks.where((t) {
      if (t.startDate != null && t.startDate!.startsWith(_dateKey)) return true;
      if (t.dueDate.startsWith(_dateKey)) return true;
      return false;
    }).toList();

    final sessions = await _focusRepo.getAllSessions(limit: 50);
    final daySessions = sessions
        .where((s) => s.startedAt.startsWith(_dateKey))
        .toList();

    int focusTotal = 0;
    for (final s in daySessions) {
      if (s.sessionType == 'focus') focusTotal += s.durationMinutes;
    }

    if (mounted) {
      setState(() {
        _dailyGoals = goals;
        _dayTasks = dayTasks;
        _daySessions = daySessions;
        _totalFocusMinutesToday = focusTotal;
        _isLoading = false;
      });
    }
  }

  void _changeDate(int offsetDays) {
    setState(() {
      _selectedDate = _selectedDate.add(Duration(days: offsetDays));
    });
    _loadPlannerData();
  }

  Future<void> _addDailyGoal() async {
    final titleController = TextEditingController();
    int targetMinutes = 45;
    int priority = 1;

    final result = await showDialog<DailyGoal>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          title: const Text('Add Daily Target Goal'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Goal / Study Focus *',
                  hintText: 'e.g., Revise Graph Algorithms',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: targetMinutes,
                      decoration: const InputDecoration(labelText: 'Allocated Time'),
                      items: const [
                        DropdownMenuItem(value: 15, child: Text('15 mins')),
                        DropdownMenuItem(value: 30, child: Text('30 mins')),
                        DropdownMenuItem(value: 45, child: Text('45 mins')),
                        DropdownMenuItem(value: 60, child: Text('1 hour')),
                        DropdownMenuItem(value: 90, child: Text('1.5 hours')),
                        DropdownMenuItem(value: 120, child: Text('2 hours')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDlgState(() => targetMinutes = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      value: priority,
                      decoration: const InputDecoration(labelText: 'Priority'),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('1 - High')),
                        DropdownMenuItem(value: 2, child: Text('2 - Med')),
                        DropdownMenuItem(value: 3, child: Text('3 - Low')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDlgState(() => priority = v);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (titleController.text.trim().isNotEmpty) {
                  final g = DailyGoal(
                    targetDate: _dateKey,
                    goalText: titleController.text.trim(),
                    targetMinutes: targetMinutes,
                    priority: priority,
                  );
                  Navigator.of(ctx).pop(g);
                }
              },
              child: const Text('Add Goal'),
            ),
          ],
        ),
      ),
    );

    if (result != null) {
      await _goalsRepo.addGoal(result);
      _loadPlannerData();
    }
  }

  Future<void> _toggleGoal(DailyGoal goal) async {
    HapticFeedback.mediumImpact();
    await _goalsRepo.toggleGoalCompleted(goal.id!, goal.isCompleted);
    if (!goal.isCompleted && mounted) {
      ConfettiOverlay.show(context);
    }
    _loadPlannerData();
  }

  Future<void> _deleteGoal(int id) async {
    await _goalsRepo.deleteGoal(id);
    _loadPlannerData();
  }

  void _startFocusSession([TaskModel? task]) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => PomodoroTimerScreen(linkedTask: task),
      ),
    ).then((_) => _loadPlannerData());
  }

  @override
  Widget build(BuildContext context) {
    final isToday = DateUtils.isSameDay(_selectedDate, DateTime.now());
    final completedGoals = _dailyGoals.where((g) => g.isCompleted).length;
    final totalGoals = _dailyGoals.length;
    final goalProgress =
        totalGoals > 0 ? (completedGoals / totalGoals).clamp(0.0, 1.0) : 0.0;

    return Scaffold(
      backgroundColor: AppColors.mainBackground,
      appBar: AppBar(
        title: const Text('Smart Daily Planner'),
        actions: [
          IconButton(
            icon: const Icon(Icons.timer_outlined),
            tooltip: 'Focus Timer',
            onPressed: () => _startFocusSession(),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadPlannerData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Date Navigation Banner
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.cardBackground,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border, width: 1.2),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.chevron_left_rounded),
                            onPressed: () => _changeDate(-1),
                          ),
                          Column(
                            children: [
                              Text(
                                isToday
                                    ? 'Today, ${DateFormat('MMM d, yyyy').format(_selectedDate)}'
                                    : DateFormat('EEEE, MMM d, yyyy').format(_selectedDate),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryText,
                                ),
                              ),
                              Text(
                                '${_dayTasks.where((t) => !t.isCompleted).length} pending tasks • ${_totalFocusMinutesToday}m focus recorded',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.secondaryText,
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.chevron_right_rounded),
                            onPressed: () => _changeDate(1),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Daily Progress Summary Card
                    CustomCard(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.flag_rounded,
                                      color: AppColors.primaryPurple, size: 20),
                                  SizedBox(width: 8),
                                  Text(
                                    'Daily Target Progress',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primaryText,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                '$completedGoals/$totalGoals Done (${(goalProgress * 100).toInt()}%)',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryPurple,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          LinearProgressIndicator(
                            value: goalProgress,
                            minHeight: 8,
                            borderRadius: BorderRadius.circular(6),
                            backgroundColor: AppColors.secondaryCard,
                            color: AppColors.primaryPurple,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Daily Goals Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Today's Priority Goals",
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryText,
                          ),
                        ),
                        TextButton.icon(
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Add Goal'),
                          onPressed: _addDailyGoal,
                        ),
                      ],
                    ),
                    if (_dailyGoals.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.secondaryCard.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.track_changes_rounded,
                                color: AppColors.primaryPurple, size: 20),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Set priority milestones and allocate study time for today.',
                                style: TextStyle(
                                    fontSize: 12, color: AppColors.secondaryText),
                              ),
                            ),
                            ElevatedButton(
                              onPressed: _addDailyGoal,
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 8),
                              ),
                              child: const Text('Add', style: TextStyle(fontSize: 11)),
                            ),
                          ],
                        ),
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _dailyGoals.length,
                        itemBuilder: (ctx, i) {
                          final goal = _dailyGoals[i];
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.cardBackground,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: goal.isCompleted
                                    ? AppColors.success.withValues(alpha: 0.4)
                                    : AppColors.border,
                                width: 1.2,
                              ),
                            ),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: goal.isCompleted,
                                  activeColor: AppColors.success,
                                  onChanged: (_) => _toggleGoal(goal),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        goal.goalText,
                                        style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.bold,
                                          color: goal.isCompleted
                                              ? AppColors.mutedText
                                              : AppColors.primaryText,
                                          decoration: goal.isCompleted
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '⏱ ${goal.targetMinutes}m target • Priority ${goal.priority}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.secondaryText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.timer_outlined,
                                      size: 18, color: AppColors.primaryPurple),
                                  tooltip: 'Start Focus on this Goal',
                                  onPressed: () => _startFocusSession(),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.close,
                                      size: 16, color: AppColors.mutedText),
                                  onPressed: () => _deleteGoal(goal.id!),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 20),

                    // Tasks Scheduled For Today
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Scheduled Tasks (${_dayTasks.length})',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryText,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_dayTasks.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.cardBackground,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border, width: 1),
                        ),
                        child: const Center(
                          child: Text(
                            'No specific deadlines or tasks scheduled on this day.',
                            style: TextStyle(
                                fontSize: 12.5, color: AppColors.mutedText),
                          ),
                        ),
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _dayTasks.length,
                        itemBuilder: (ctx, i) {
                          final t = _dayTasks[i];
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.cardBackground,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppColors.border, width: 1),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  t.isCompleted
                                      ? Icons.check_circle_rounded
                                      : Icons.schedule_rounded,
                                  color: t.isCompleted
                                      ? AppColors.success
                                      : AppColors.primaryPurple,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t.title,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: t.isCompleted
                                              ? AppColors.mutedText
                                              : AppColors.primaryText,
                                          decoration: t.isCompleted
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                      Text(
                                        '${t.category} • Due ${t.dueTime ?? 'EOD'}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.secondaryText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.play_circle_outline,
                                      size: 20, color: AppColors.primaryPurple),
                                  tooltip: 'Launch Focus Timer',
                                  onPressed: () => _startFocusSession(t),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 24),

                    // Daily Schedule Timeline (Hour-by-Hour)
                    const Text(
                      'Daily Schedule Timeline',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryText,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _buildHourTimeline(),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildHourTimeline() {
    final hours = [
      '08:00 AM',
      '10:00 AM',
      '12:00 PM',
      '02:00 PM',
      '04:00 PM',
      '06:00 PM',
      '08:00 PM',
      '10:00 PM',
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 1.2),
      ),
      child: Column(
        children: hours.map((hour) {
          final matchingSessions = _daySessions.where((s) {
            final dt = DateTime.tryParse(s.startedAt);
            if (dt == null) return false;
            final hr = DateFormat('hh:00 a').format(dt);
            return hr.toUpperCase() == hour.toUpperCase();
          }).toList();

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 72,
                  child: Text(
                    hour,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.secondaryText,
                    ),
                  ),
                ),
                Container(
                  width: 2,
                  height: 36,
                  color: matchingSessions.isNotEmpty
                      ? AppColors.primaryPurple
                      : AppColors.border,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: matchingSessions.isNotEmpty
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.secondaryCard,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '🎯 Focus: ${matchingSessions.first.taskTitle ?? 'Deep Work'} (${matchingSessions.first.durationMinutes}m)',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryPurple,
                            ),
                          ),
                        )
                      : Text(
                          'Open for study or project practice',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.mutedText.withValues(alpha: 0.6),
                          ),
                        ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}
