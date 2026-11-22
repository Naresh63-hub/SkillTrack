import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/confetti_overlay.dart';
import '../../../models/focus_session.dart';
import '../../../models/task_model.dart';
import '../../../repositories/focus_repository.dart';
import '../../../repositories/tasks_repository.dart';

class PomodoroTimerScreen extends StatefulWidget {
  final TaskModel? linkedTask;

  const PomodoroTimerScreen({super.key, this.linkedTask});

  @override
  State<PomodoroTimerScreen> createState() => _PomodoroTimerScreenState();
}

class _PomodoroTimerScreenState extends State<PomodoroTimerScreen>
    with WidgetsBindingObserver {
  final FocusRepository _focusRepo = FocusRepository();
  final TasksRepository _tasksRepo = TasksRepository();

  // Timer states
  Timer? _ticker;
  bool _isRunning = false;
  bool _isBreak = false;
  int _targetSeconds = 25 * 60;
  int _remainingSeconds = 25 * 60;
  DateTime? _sessionStartWallClock;
  DateTime? _actualStartTime;

  // Selected preset label: '25m Focus', '5m Break', '50m Deep', '10m Break', 'Custom'
  String _selectedPreset = '25m Focus';

  // Task linking
  TaskModel? _selectedTask;
  List<TaskModel> _pendingTasks = [];

  // Focus Stats
  int _todayFocusMinutes = 0;
  int _weeklyFocusMinutes = 0;
  List<FocusSession> _recentSessions = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedTask = widget.linkedTask;
    _setPreset(25, isBreak: false, label: '25m Focus');
    _loadData();
  }

  Future<void> _loadData() async {
    final tasks = await _tasksRepo.getAllTasks(isCompleted: false);
    final todayMins = await _focusRepo.getTodayFocusMinutes();
    final weekMins = await _focusRepo.getWeeklyFocusMinutes();
    final sessions = await _focusRepo.getAllSessions(limit: 10);

    if (mounted) {
      setState(() {
        _pendingTasks = tasks;
        _todayFocusMinutes = todayMins;
        _weeklyFocusMinutes = weekMins;
        _recentSessions = sessions;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isRunning && _sessionStartWallClock != null) {
      // Re-synchronize timer using real wall-clock elapsed time
      final elapsed = DateTime.now().difference(_sessionStartWallClock!).inSeconds;
      final newRemaining = _targetSeconds - elapsed;
      if (newRemaining <= 0) {
        _onSessionComplete();
      } else {
        setState(() {
          _remainingSeconds = newRemaining;
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    super.dispose();
  }

  void _setPreset(int minutes, {required bool isBreak, required String label}) {
    if (_isRunning) _pauseTimer();
    setState(() {
      _isBreak = isBreak;
      _targetSeconds = minutes * 60;
      _remainingSeconds = _targetSeconds;
      _selectedPreset = label;
      _sessionStartWallClock = null;
    });
  }

  void _startTimer() {
    HapticFeedback.mediumImpact();
    setState(() {
      _isRunning = true;
      _actualStartTime ??= DateTime.now();
      _sessionStartWallClock = DateTime.now().subtract(
        Duration(seconds: _targetSeconds - _remainingSeconds),
      );
    });

    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 0) {
        setState(() {
          _remainingSeconds--;
        });
      } else {
        _onSessionComplete();
      }
    });
  }

  void _pauseTimer() {
    HapticFeedback.lightImpact();
    _ticker?.cancel();
    setState(() {
      _isRunning = false;
      _sessionStartWallClock = null;
    });
  }

  void _resetTimer() {
    HapticFeedback.lightImpact();
    _ticker?.cancel();
    setState(() {
      _isRunning = false;
      _remainingSeconds = _targetSeconds;
      _sessionStartWallClock = null;
      _actualStartTime = null;
    });
  }

  void _skipBreak() {
    HapticFeedback.mediumImpact();
    _setPreset(25, isBreak: false, label: '25m Focus');
  }

  Future<void> _onSessionComplete() async {
    _ticker?.cancel();
    HapticFeedback.heavyImpact();

    final completedDurationMinutes = (_targetSeconds / 60).round();
    final now = DateTime.now();
    final start = _actualStartTime ?? now.subtract(Duration(minutes: completedDurationMinutes));

    if (!_isBreak) {
      final session = FocusSession(
        taskId: _selectedTask?.id,
        taskTitle: _selectedTask?.title,
        durationMinutes: completedDurationMinutes,
        startedAt: start.toIso8601String(),
        completedAt: now.toIso8601String(),
        sessionType: 'focus',
      );
      await _focusRepo.addSession(session);
      await _loadData();

      if (mounted) {
        ConfettiOverlay.show(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '🎉 Great work! Completed $completedDurationMinutes mins focus session.',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      }
      // Auto transition to short break
      _setPreset(5, isBreak: true, label: '5m Break');
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Break finished! Ready to focus again?'),
          ),
        );
      }
      // Transition back to focus
      _setPreset(25, isBreak: false, label: '25m Focus');
    }

    setState(() {
      _isRunning = false;
      _sessionStartWallClock = null;
      _actualStartTime = null;
    });
  }

  Future<void> _openCustomDurationDialog() async {
    int customMins = 30;
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Custom Focus Duration'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Enter duration in minutes:'),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: '30',
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: const InputDecoration(suffixText: 'minutes'),
              onChanged: (v) {
                final val = int.tryParse(v);
                if (val != null && val > 0) customMins = val;
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(customMins),
            child: const Text('Set Duration'),
          ),
        ],
      ),
    );

    if (picked != null && picked > 0) {
      _setPreset(picked, isBreak: false, label: '${picked}m Custom');
    }
  }

  @override
  Widget build(BuildContext context) {
    final minutesStr = (_remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final secondsStr = (_remainingSeconds % 60).toString().padLeft(2, '0');
    final progress = _targetSeconds > 0
        ? (1.0 - (_remainingSeconds / _targetSeconds)).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      backgroundColor: AppColors.mainBackground,
      appBar: AppBar(
        title: const Text('Pomodoro Focus Timer'),
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Custom Duration',
            onPressed: _openCustomDurationDialog,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          children: [
            // Preset Pill Selector
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildPresetChip('25m Focus', 25, false),
                  const SizedBox(width: 8),
                  _buildPresetChip('5m Break', 5, true),
                  const SizedBox(width: 8),
                  _buildPresetChip('50m Deep', 50, false),
                  const SizedBox(width: 8),
                  _buildPresetChip('10m Break', 10, true),
                  const SizedBox(width: 8),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 14),
                    label: const Text('Custom'),
                    onPressed: _openCustomDurationDialog,
                    backgroundColor: AppColors.cardBackground,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Linked Task Selector Box
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.cardBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border, width: 1.2),
              ),
              child: Row(
                children: [
                  const Icon(Icons.link_rounded,
                      color: AppColors.primaryPurple, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<TaskModel?>(
                        value: _selectedTask,
                        hint: const Text(
                          'Link to an active task (Optional)',
                          style: TextStyle(
                              fontSize: 13, color: AppColors.mutedText),
                        ),
                        isExpanded: true,
                        items: [
                          const DropdownMenuItem<TaskModel?>(
                            value: null,
                            child: Text('General Focus (No linked task)',
                                style: TextStyle(fontSize: 13)),
                          ),
                          ..._pendingTasks.map((t) => DropdownMenuItem(
                                value: t,
                                child: Text(
                                  t.title,
                                  style: const TextStyle(fontSize: 13),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              )),
                        ],
                        onChanged: _isRunning
                            ? null
                            : (val) {
                                setState(() => _selectedTask = val);
                              },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 36),

            // Giant Circular Timer Dial
            Center(
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Outer Glow & Track
                  Container(
                    width: 250,
                    height: 250,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (_isBreak
                                  ? AppColors.success
                                  : AppColors.primaryPurple)
                              .withValues(alpha: 0.12),
                          blurRadius: 32,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                  ),
                  // Animated Progress Indicator Ring
                  SizedBox(
                    width: 240,
                    height: 240,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 10,
                      backgroundColor: AppColors.secondaryCard,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        _isBreak
                            ? AppColors.success
                            : AppColors.primaryPurple,
                      ),
                    ),
                  ),
                  // Center Time Display
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (_isBreak
                                  ? AppColors.success
                                  : AppColors.primaryPurple)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _isBreak ? '☕ RECHARGE BREAK' : '🎯 DEEP FOCUS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.8,
                            color: _isBreak
                                ? AppColors.success
                                : AppColors.primaryPurple,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '$minutesStr:$secondsStr',
                        style: const TextStyle(
                          fontSize: 52,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryText,
                          letterSpacing: 1.5,
                        ),
                      ),
                      if (_selectedTask != null) ...[
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            _selectedTask!.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 36),

            // Control Buttons (Start / Pause / Reset / Skip)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Reset'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 12),
                  ),
                  onPressed: _resetTimer,
                ),
                const SizedBox(width: 14),
                ElevatedButton.icon(
                  icon: Icon(_isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 24),
                  label: Text(
                    _isRunning ? 'Pause' : 'Start Focus',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _isBreak
                        ? AppColors.success
                        : AppColors.primaryPurple,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 28, vertical: 14),
                  ),
                  onPressed: _isRunning ? _pauseTimer : _startTimer,
                ),
                if (_isBreak) ...[
                  const SizedBox(width: 14),
                  TextButton.icon(
                    icon: const Icon(Icons.skip_next_rounded, size: 18),
                    label: const Text('Skip Break'),
                    onPressed: _skipBreak,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 36),

            // Daily & Weekly Statistics Card
            CustomCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.query_stats_rounded,
                          color: AppColors.primaryPurple, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Focus Analytics',
                        style: TextStyle(
                          color: AppColors.primaryText,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatTile(
                          label: "Today's Focus",
                          value: '${_todayFocusMinutes}m',
                          icon: Icons.timer,
                          color: AppColors.primaryPurple,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildStatTile(
                          label: 'This Week',
                          value: '${(_weeklyFocusMinutes / 60).toStringAsFixed(1)}h',
                          icon: Icons.calendar_today_rounded,
                          color: Colors.teal,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Recent Completed Sessions Log
            if (_recentSessions.isNotEmpty) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Recent Completed Sessions (${_recentSessions.length})',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryText,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _recentSessions.length,
                itemBuilder: (ctx, i) {
                  final s = _recentSessions[i];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.cardBackground,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border, width: 1),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: AppColors.primaryPurple
                                    .withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.check_circle_rounded,
                                  size: 16, color: AppColors.primaryPurple),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.taskTitle ?? 'General Focus Session',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryText,
                                  ),
                                ),
                                Text(
                                  '${s.durationMinutes} minutes • ${s.startedAt.split('T').first}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.secondaryCard,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '+${s.durationMinutes}m',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryPurple,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPresetChip(String label, int minutes, bool isBreak) {
    final isSelected = _selectedPreset == label;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: isBreak ? AppColors.success : AppColors.primaryPurple,
      labelStyle: TextStyle(
        color: isSelected
            ? Colors.white
            : (isBreak ? AppColors.success : AppColors.primaryText),
        fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
        fontSize: 12,
      ),
      backgroundColor: AppColors.cardBackground,
      onSelected: (_) =>
          _setPreset(minutes, isBreak: isBreak, label: label),
    );
  }

  Widget _buildStatTile({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.secondaryCard.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryText,
                ),
              ),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.secondaryText,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
