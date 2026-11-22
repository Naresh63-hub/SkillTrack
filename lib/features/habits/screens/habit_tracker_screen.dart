import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/custom_card.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../models/habit.dart';
import '../../../repositories/habit_repository.dart';

class HabitTrackerScreen extends StatefulWidget {
  const HabitTrackerScreen({super.key});

  @override
  State<HabitTrackerScreen> createState() => _HabitTrackerScreenState();
}

class _HabitTrackerScreenState extends State<HabitTrackerScreen> {
  final HabitRepository _repo = HabitRepository();
  List<Habit> _habits = [];
  bool _isLoading = true;
  String _selectedCategory = 'All';

  final List<String> _categories = [
    'All',
    'Coding',
    'DSA',
    'Study',
    'Communication',
    'Health',
  ];

  @override
  void initState() {
    super.initState();
    _loadHabits();
  }

  Future<void> _loadHabits() async {
    setState(() => _isLoading = true);
    final list = await _repo.getAllHabits();
    if (mounted) {
      setState(() {
        _habits = list;
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleHabit(Habit habit) async {
    final newStatus = await _repo.toggleHabitToday(habit.id!);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            newStatus
                ? 'Great job! "${habit.title}" logged for today.'
                : '"${habit.title}" unmarked for today.',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
      _loadHabits();
    }
  }

  Future<void> _addOrEditHabit([Habit? habit]) async {
    final titleController = TextEditingController(text: habit?.title ?? '');
    final descController = TextEditingController(text: habit?.description ?? '');
    String category = habit?.category ?? 'Coding';
    String frequency = habit?.frequency ?? 'daily';
    String colorHex = habit?.colorHex ?? '#7C3AED';

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: AppColors.cardBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.border, width: 1),
          ),
          title: Text(
            habit == null ? 'New Daily Habit' : 'Edit Habit',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryText,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleController,
                  style: const TextStyle(color: AppColors.primaryText),
                  decoration: const InputDecoration(
                    labelText: 'Habit Title *',
                    hintText: 'e.g. Solve 1 DSA Problem',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descController,
                  style: const TextStyle(color: AppColors.primaryText),
                  decoration: const InputDecoration(
                    labelText: 'Description (Optional)',
                    hintText: 'Target duration or specific topics',
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Category',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.secondaryText)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: category,
                  dropdownColor: AppColors.cardBackground,
                  decoration: const InputDecoration(),
                  items: ['Coding', 'DSA', 'Study', 'Communication', 'Health', 'General']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setDlgState(() => category = v ?? 'Coding'),
                ),
                const SizedBox(height: 14),
                const Text('Frequency',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.secondaryText)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: frequency,
                  dropdownColor: AppColors.cardBackground,
                  decoration: const InputDecoration(),
                  items: const [
                    DropdownMenuItem(value: 'daily', child: Text('Every Day (7 days/week)')),
                    DropdownMenuItem(value: 'weekdays', child: Text('Weekdays (Mon - Fri)')),
                  ],
                  onChanged: (v) => setDlgState(() => frequency = v ?? 'daily'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (titleController.text.trim().isEmpty) return;
                Navigator.pop(ctx, true);
              },
              child: Text(habit == null ? 'Create Habit' : 'Save Changes'),
            ),
          ],
        ),
      ),
    );

    if (result == true && titleController.text.trim().isNotEmpty) {
      if (habit == null) {
        await _repo.addHabit(Habit(
          title: titleController.text.trim(),
          description: descController.text.trim().isEmpty ? null : descController.text.trim(),
          category: category,
          frequency: frequency,
          colorHex: colorHex,
        ));
      } else {
        await _repo.updateHabit(habit.copyWith(
          title: titleController.text.trim(),
          description: descController.text.trim().isEmpty ? null : descController.text.trim(),
          category: category,
          frequency: frequency,
        ));
      }
      _loadHabits();
    }
  }

  Future<void> _deleteHabit(Habit habit) async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Delete Habit',
      content: 'Are you sure you want to delete "${habit.title}" and its history?',
      confirmText: 'Delete',
    );
    if (confirmed) {
      await _repo.deleteHabit(habit.id!);
      _loadHabits();
    }
  }

  IconData _getIconForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'coding':
        return Icons.code_rounded;
      case 'dsa':
        return Icons.data_object_rounded;
      case 'study':
        return Icons.menu_book_rounded;
      case 'communication':
        return Icons.record_voice_over_rounded;
      case 'health':
        return Icons.fitness_center_rounded;
      default:
        return Icons.check_circle_outline_rounded;
    }
  }

  Color _getColorForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'coding':
        return AppColors.primaryPurple;
      case 'dsa':
        return AppColors.lightPurple;
      case 'study':
        return const Color(0xFF0EA5E9);
      case 'communication':
        return const Color(0xFFF59E0B);
      case 'health':
        return const Color(0xFFEC4899);
      default:
        return AppColors.primaryPurple;
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _selectedCategory == 'All'
        ? _habits
        : _habits.where((h) => h.category == _selectedCategory).toList();

    final completedToday = _habits.where((h) => h.isCompletedToday).length;
    final total = _habits.length;
    final todayProgress = total > 0 ? (completedToday / total) : 0.0;

    return Scaffold(
      backgroundColor: AppColors.mainBackground,
      appBar: AppBar(
        title: const Text('Habit Tracker'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _loadHabits,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primaryPurple,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Habit'),
        onPressed: () => _addOrEditHabit(),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadHabits,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Summary Banner Card
                    CustomCard(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    DateFormat('EEEE, MMM d').format(DateTime.now()),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.secondaryText,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$completedToday of $total Completed',
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.primaryText,
                                    ),
                                  ),
                                ],
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: AppColors.secondaryCard,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.local_fire_department_rounded,
                                        size: 18, color: Colors.deepOrange),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${(todayProgress * 100).toInt()}%',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.primaryPurple,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: todayProgress,
                              minHeight: 10,
                              backgroundColor: AppColors.secondaryCard,
                              color: AppColors.primaryPurple,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Filter Chips
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _categories.map((c) {
                          final isSel = _selectedCategory == c;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text(c),
                              selected: isSel,
                              selectedColor: AppColors.primaryPurple,
                              labelStyle: TextStyle(
                                color: isSel ? Colors.white : AppColors.primaryText,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                              backgroundColor: AppColors.cardBackground,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: isSel ? AppColors.primaryPurple : AppColors.border,
                                ),
                              ),
                              onSelected: (_) => setState(() => _selectedCategory = c),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Habits List
                    if (filtered.isEmpty)
                      const EmptyStateWidget(
                        title: 'No Habits in this category',
                        description: 'Tap "+ New Habit" to create a custom habit.',
                        icon: Icons.check_circle_outline_rounded,
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final habit = filtered[index];
                          final color = _getColorForCategory(habit.category);
                          final icon = _getIconForCategory(habit.category);

                          return CustomCard(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                // Check-in button
                                InkWell(
                                  onTap: () => _toggleHabit(habit),
                                  borderRadius: BorderRadius.circular(14),
                                  child: Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: habit.isCompletedToday
                                          ? AppColors.primaryPurple
                                          : AppColors.secondaryCard,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: habit.isCompletedToday
                                            ? AppColors.primaryPurple
                                            : AppColors.border,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Icon(
                                      habit.isCompletedToday
                                          ? Icons.check_rounded
                                          : icon,
                                      color: habit.isCompletedToday
                                          ? Colors.white
                                          : color,
                                      size: 22,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),

                                // Title, description & streak
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        habit.title,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.bold,
                                          color: AppColors.primaryText,
                                          decoration: habit.isCompletedToday
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                      if (habit.description != null &&
                                          habit.description!.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          habit.description!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppColors.secondaryText,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 6),
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: color.withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              habit.category,
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: color,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          if (habit.currentStreak > 0) ...[
                                            const Icon(
                                              Icons.local_fire_department_rounded,
                                              size: 14,
                                              color: Colors.deepOrange,
                                            ),
                                            const SizedBox(width: 2),
                                            Text(
                                              '${habit.currentStreak}d streak',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.deepOrange,
                                              ),
                                            ),
                                          ],
                                          if (habit.longestStreak > 0) ...[
                                            const SizedBox(width: 8),
                                            Text(
                                              '• Best: ${habit.longestStreak}d',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: AppColors.mutedText,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),

                                // Actions popup menu
                                PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_vert_rounded,
                                      size: 18, color: AppColors.mutedText),
                                  onSelected: (val) {
                                    if (val == 'edit') {
                                      _addOrEditHabit(habit);
                                    } else if (val == 'delete') {
                                      _deleteHabit(habit);
                                    }
                                  },
                                  itemBuilder: (ctx) => [
                                    const PopupMenuItem(
                                      value: 'edit',
                                      child: Row(
                                        children: [
                                          Icon(Icons.edit_outlined, size: 16),
                                          SizedBox(width: 8),
                                          Text('Edit Habit'),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuItem(
                                      value: 'delete',
                                      child: Row(
                                        children: [
                                          Icon(Icons.delete_outline,
                                              size: 16, color: AppColors.error),
                                          SizedBox(width: 8),
                                          Text('Delete',
                                              style: TextStyle(
                                                  color: AppColors.error)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 80),
                  ],
                ),
              ),
            ),
    );
  }
}
