import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../repositories/tasks_repository.dart';
import '../../../repositories/focus_repository.dart';

class ProductivityAnalyticsScreen extends StatefulWidget {
  const ProductivityAnalyticsScreen({super.key});

  @override
  State<ProductivityAnalyticsScreen> createState() =>
      _ProductivityAnalyticsScreenState();
}

class _ProductivityAnalyticsScreenState
    extends State<ProductivityAnalyticsScreen> {
  final TasksRepository _tasksRepo = TasksRepository();
  final FocusRepository _focusRepo = FocusRepository();

  bool _isLoading = true;
  Map<String, int> _taskCounts = {};
  int _totalFocusMinutes = 0;
  int _weeklyFocusMinutes = 0;
  Map<String, int> _categoryBreakdown = {};
  Map<String, int> _priorityBreakdown = {};
  Map<String, int> _dailyFocusHistory = {};

  @override
  void initState() {
    super.initState();
    _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    setState(() => _isLoading = true);
    final counts = await _tasksRepo.getTaskCounts();
    final allTasks = await _tasksRepo.getAllTasks();
    final totalFocus = await _focusRepo.getTotalFocusMinutes();
    final weekFocus = await _focusRepo.getWeeklyFocusMinutes();
    final dailyHistory = await _focusRepo.getDailyFocusMinutesLast7Days();

    final catMap = <String, int>{};
    final prioMap = <String, int>{};

    for (final t in allTasks) {
      catMap[t.category] = (catMap[t.category] ?? 0) + 1;
      prioMap[t.priority] = (prioMap[t.priority] ?? 0) + 1;
    }

    if (mounted) {
      setState(() {
        _taskCounts = counts;
        _totalFocusMinutes = totalFocus;
        _weeklyFocusMinutes = weekFocus;
        _categoryBreakdown = catMap;
        _priorityBreakdown = prioMap;
        _dailyFocusHistory = dailyHistory;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _taskCounts['total'] ?? 0;
    final completed = _taskCounts['completed'] ?? 0;
    final pending = _taskCounts['pending'] ?? 0;
    final overdue = _taskCounts['overdue'] ?? 0;
    final completionRate =
        total > 0 ? ((completed / total) * 100).toInt() : 0;

    return Scaffold(
      backgroundColor: AppColors.mainBackground,
      appBar: AppBar(
        title: const Text('Productivity Analytics'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _loadAnalytics,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAnalytics,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Overview Metric Cards Grid
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricCard(
                            title: 'Completion Rate',
                            value: '$completionRate%',
                            subtitle: '$completed of $total done',
                            icon: Icons.pie_chart_rounded,
                            color: AppColors.primaryPurple,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildMetricCard(
                            title: 'Total Focus Time',
                            value: '${(_totalFocusMinutes / 60).toStringAsFixed(1)}h',
                            subtitle: '${_weeklyFocusMinutes}m this week',
                            icon: Icons.timer_rounded,
                            color: Colors.teal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _buildMetricCard(
                            title: 'Pending Tasks',
                            value: '$pending',
                            subtitle: 'In progress',
                            icon: Icons.pending_actions_rounded,
                            color: AppColors.lightPurple,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildMetricCard(
                            title: 'Overdue Alerts',
                            value: '$overdue',
                            subtitle: overdue > 0 ? 'Action needed' : 'All clear',
                            icon: Icons.warning_rounded,
                            color: overdue > 0 ? AppColors.error : AppColors.success,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Weekly Focus Bar Chart
                    CustomCard(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.bar_chart_rounded,
                                  color: AppColors.primaryPurple, size: 20),
                              SizedBox(width: 8),
                              Text(
                                'Daily Focus Minutes (Last 7 Days)',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            height: 160,
                            child: BarChart(
                              BarChartData(
                                alignment: BarChartAlignment.spaceAround,
                                maxY: _getMaxDailyFocus().toDouble(),
                                barTouchData: BarTouchData(enabled: true),
                                titlesData: FlTitlesData(
                                  show: true,
                                  bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      getTitlesWidget: (val, meta) {
                                        final keys = _dailyFocusHistory.keys.toList();
                                        final idx = val.toInt();
                                        if (idx >= 0 && idx < keys.length) {
                                          final dateStr = keys[idx];
                                          final parts = dateStr.split('-');
                                          return Padding(
                                            padding: const EdgeInsets.only(top: 6),
                                            child: Text(
                                              '${parts[1]}/${parts[2]}',
                                              style: const TextStyle(
                                                fontSize: 10,
                                                color: AppColors.secondaryText,
                                              ),
                                            ),
                                          );
                                        }
                                        return const SizedBox.shrink();
                                      },
                                    ),
                                  ),
                                  leftTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  topTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                  rightTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false),
                                  ),
                                ),
                                gridData: const FlGridData(show: false),
                                borderData: FlBorderData(show: false),
                                barGroups: _buildDailyBarGroups(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Category Distribution
                    CustomCard(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.category_rounded,
                                  color: AppColors.primaryPurple, size: 20),
                              SizedBox(width: 8),
                              Text(
                                'Task Categories Breakdown',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          if (_categoryBreakdown.isEmpty)
                            const Text(
                              'No tasks created yet.',
                              style: TextStyle(
                                  fontSize: 12.5, color: AppColors.mutedText),
                            )
                          else
                            ..._categoryBreakdown.entries.map((e) {
                              final pct = total > 0
                                  ? ((e.value / total) * 100).toInt()
                                  : 0;
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          e.key,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.primaryText,
                                          ),
                                        ),
                                        Text(
                                          '${e.value} tasks ($pct%)',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: AppColors.secondaryText,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    LinearProgressIndicator(
                                      value: total > 0 ? (e.value / total) : 0,
                                      minHeight: 6,
                                      borderRadius: BorderRadius.circular(4),
                                      backgroundColor: AppColors.secondaryCard,
                                      color: AppColors.primaryPurple,
                                    ),
                                  ],
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Priority Distribution
                    CustomCard(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.flag_rounded,
                                  color: AppColors.primaryPurple, size: 20),
                              SizedBox(width: 8),
                              Text(
                                'Priority Distribution',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryText,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              _buildPriorityPill(
                                  'Urgent', _priorityBreakdown['Urgent'] ?? 0, AppColors.error),
                              const SizedBox(width: 8),
                              _buildPriorityPill(
                                  'High', _priorityBreakdown['High'] ?? 0, Colors.orange),
                              const SizedBox(width: 8),
                              _buildPriorityPill(
                                  'Medium', _priorityBreakdown['Medium'] ?? 0, AppColors.primaryPurple),
                              const SizedBox(width: 8),
                              _buildPriorityPill(
                                  'Low', _priorityBreakdown['Low'] ?? 0, Colors.teal),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 18),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryText,
            ),
          ),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.secondaryText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriorityPill(String label, int count, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _getMaxDailyFocus() {
    int maxVal = 60;
    for (final v in _dailyFocusHistory.values) {
      if (v > maxVal) maxVal = v;
    }
    return maxVal + 15;
  }

  List<BarChartGroupData> _buildDailyBarGroups() {
    final groups = <BarChartGroupData>[];
    int idx = 0;
    for (final entry in _dailyFocusHistory.entries) {
      groups.add(
        BarChartGroupData(
          x: idx,
          barRods: [
            BarChartRodData(
              toY: entry.value.toDouble(),
              color: entry.value > 0
                  ? AppColors.primaryPurple
                  : AppColors.secondaryCard,
              width: 14,
              borderRadius: BorderRadius.circular(4),
            ),
          ],
        ),
      );
      idx++;
    }
    return groups;
  }
}
