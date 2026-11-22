import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../models/career_roadmap.dart';
import '../../../models/skill.dart';
import '../../../models/task_model.dart';
import '../../../services/roadmap_service.dart';
import '../../../repositories/skills_repository.dart';
import '../../../repositories/tasks_repository.dart';
import 'skill_detail_screen.dart';

/// The official Role-Based Skill Roadmap confirmation dialog.
class RoadmapImportDialog extends StatelessWidget {
  const RoadmapImportDialog({super.key});

  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const RoadmapImportDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.roadmapCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.border, width: 1),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.roadmapSecondaryCard,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.roadmapPrimary.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
            child: const Icon(
              Icons.alt_route_rounded,
              color: AppColors.roadmapPrimary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              'Import Roadmap',
              style: TextStyle(
                color: AppColors.roadmapText,
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
      content: const Text(
        'Would you like to add this recommended roadmap to your skills?',
        style: TextStyle(
          color: AppColors.roadmapSecondaryText,
          fontSize: 14,
          height: 1.45,
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.roadmapSecondaryText,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          ),
          child: const Text(
            'Cancel',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        ElevatedButton(
          onPressed: () => Navigator.of(context).pop(true),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.roadmapPrimary,
            foregroundColor: AppColors.roadmapText,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: 3,
          ),
          child: const Text(
            'Import Roadmap',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}

class RoadmapDetailScreen extends StatefulWidget {
  final CareerRoadmap roadmap;
  final RoadmapService? roadmapService;
  final Map<String, Skill>? initialExistingSkills;

  const RoadmapDetailScreen({
    super.key,
    required this.roadmap,
    this.roadmapService,
    this.initialExistingSkills,
  });

  @override
  State<RoadmapDetailScreen> createState() => _RoadmapDetailScreenState();
}

class _RoadmapDetailScreenState extends State<RoadmapDetailScreen> {
  late final RoadmapService _roadmapService;
  Map<String, Skill> _existingSkillsMap = {};
  bool _isLoading = true;
  bool _isImporting = false;
  String _selectedStageFilter = 'All';

  @override
  void initState() {
    super.initState();
    _roadmapService = widget.roadmapService ?? RoadmapService();
    if (widget.initialExistingSkills != null) {
      _existingSkillsMap = widget.initialExistingSkills!;
      _isLoading = false;
    } else {
      _loadExistingSkills();
    }
  }

  Future<void> _loadExistingSkills() async {
    setState(() => _isLoading = true);
    final map = await _roadmapService.getExistingSkillsMap();
    if (mounted) {
      setState(() {
        _existingSkillsMap = map;
        _isLoading = false;
      });
    }
  }

  Future<void> _promptImportRoadmap() async {
    final confirmed = await RoadmapImportDialog.show(context);
    if (confirmed == true && mounted) {
      await _executeImport();
    }
  }

  Future<void> _executeImport() async {
    setState(() => _isImporting = true);

    try {
      final result = await _roadmapService.importRoadmap(widget.roadmap);
      await _loadExistingSkills();

      if (!mounted) return;

      String message;
      if (result.addedCount > 0 && result.skippedCount > 0) {
        message =
            'Added ${result.addedCount} new skill(s) to your roadmap. ${result.skippedCount} already tracked skill(s) were preserved.';
      } else if (result.addedCount > 0) {
        message =
            'All ${result.addedCount} skills added successfully at 0% progress!';
      } else {
        message =
            'All ${result.totalSkills} skills from this roadmap are already in your skills module.';
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded,
                  color: AppColors.success, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                      color: AppColors.roadmapText, fontSize: 13),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.roadmapSecondaryCard,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border, width: 1),
          ),
          duration: const Duration(seconds: 4),
        ),
      );

      // Return true to indicate change to callers
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to import roadmap: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isImporting = false);
      }
    }
  }

  Future<void> _scheduleSingleTopic(String topicName) async {
    final now = DateTime.now();
    final todayStr = DateFormat('yyyy-MM-dd').format(now);
    final task = TaskModel(
      title: 'Study: $topicName',
      description:
          'Roadmap topic from ${widget.roadmap.title}. Review core theory, documentation, and write exercises.',
      category: 'Learning',
      priority: 'Medium',
      dueDate: todayStr,
      dueTime: '18:00',
      status: 'Not Started',
      associatedRoadmap: widget.roadmap.title,
    );
    await TasksRepository().addTask(task);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Added "$topicName" to your Central Planner for Today!'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _showSchedulePlannerDialog() async {
    DateTime startDate = DateTime.now();
    int daysPerTopic = 1;
    TimeOfDay reminderTime = const TimeOfDay(hour: 18, minute: 0);
    bool enableReminders = true;

    // Collect all topics from skills
    final allTopics = <String>[];
    for (final s in widget.roadmap.skills) {
      if (!allTopics.contains(s.name)) {
        allTopics.add(s.name);
      }
    }

    if (allTopics.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No topics available to schedule in this roadmap.')),
      );
      return;
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            left: 20,
            right: 20,
            top: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primaryPurple.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.calendar_month_rounded,
                        color: AppColors.primaryPurple, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Generate Study Schedule',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryText,
                          ),
                        ),
                        Text(
                          'Creates planner tasks for ${allTopics.length} topics in ${widget.roadmap.title}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              const Text(
                'Learning Pace',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryText,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('1 topic / day'),
                    selected: daysPerTopic == 1,
                    onSelected: (val) {
                      if (val) setSheetState(() => daysPerTopic = 1);
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('1 topic / 2 days'),
                    selected: daysPerTopic == 2,
                    onSelected: (val) {
                      if (val) setSheetState(() => daysPerTopic = 2);
                    },
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('1 topic / 3 days'),
                    selected: daysPerTopic == 3,
                    onSelected: (val) {
                      if (val) setSheetState(() => daysPerTopic = 3);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.event, size: 16),
                      label: Text(
                        'Start: ${DateFormat('MMM d').format(startDate)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: startDate,
                          firstDate: DateTime.now(),
                          lastDate:
                              DateTime.now().add(const Duration(days: 365)),
                        );
                        if (picked != null) {
                          setSheetState(() => startDate = picked);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.alarm, size: 16),
                      label: Text(
                        'Time: ${reminderTime.format(ctx)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () async {
                        final picked = await showTimePicker(
                          context: ctx,
                          initialTime: reminderTime,
                        );
                        if (picked != null) {
                          setSheetState(() => reminderTime = picked);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Daily Scheduled Reminders',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: const Text(
                    'Get notified when each topic study session begins',
                    style: TextStyle(fontSize: 11)),
                value: enableReminders,
                activeColor: AppColors.primaryPurple,
                onChanged: (val) => setSheetState(() => enableReminders = val),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryPurple,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: Text(
                    'Schedule ${allTopics.length} Tasks in Planner',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  onPressed: () async {
                    Navigator.pop(ctx);
                    await _executeGenerateSchedule(
                      allTopics: allTopics,
                      startDate: startDate,
                      daysPerTopic: daysPerTopic,
                      reminderTime: reminderTime,
                      enableReminders: enableReminders,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _executeGenerateSchedule({
    required List<String> allTopics,
    required DateTime startDate,
    required int daysPerTopic,
    required TimeOfDay reminderTime,
    required bool enableReminders,
  }) async {
    final tasksRepo = TasksRepository();
    final timeStr =
        '${reminderTime.hour.toString().padLeft(2, '0')}:${reminderTime.minute.toString().padLeft(2, '0')}';

    int count = 0;
    for (int i = 0; i < allTopics.length; i++) {
      final topic = allTopics[i];
      final targetDate = startDate.add(Duration(days: i * daysPerTopic));
      final dateStr = DateFormat('yyyy-MM-dd').format(targetDate);

      final task = TaskModel(
        title: 'Learn: $topic',
        description:
            'Roadmap milestone for ${widget.roadmap.title}. Study key patterns, practice examples, and build project features.',
        category: 'Learning',
        priority: 'Medium',
        dueDate: dateStr,
        dueTime: timeStr,
        associatedRoadmap: widget.roadmap.title,
        status: 'Not Started',
        earlyReminderMinutes: enableReminders ? 15 : null,
      );

      final taskId = await tasksRepo.addTask(task);
      if (enableReminders && taskId > 0) {
        final reminderDt = DateTime(
          targetDate.year,
          targetDate.month,
          targetDate.day,
          reminderTime.hour,
          reminderTime.minute,
        );
        if (reminderDt.isAfter(DateTime.now())) {
          try {
            await NotificationService.instance.scheduleTaskReminder(
              id: taskId,
              title: 'Study Reminder: $topic',
              description:
                  'Time to practice $topic for your ${widget.roadmap.title} goal.',
              dueDateTime: reminderDt,
              earlyMinutes: 15,
              category: 'Learning',
            );
          } catch (_) {}
        }
      }
      count++;
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Success! Scheduled $count study sessions for "${widget.roadmap.title}" in your Planner.',
          ),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  Future<void> _showAddCustomMilestoneDialog() async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String category = 'Programming Languages';
    String stage = 'Beginner';

    final categories = [
      'Programming Languages',
      'Mobile Development',
      'Web Development',
      'Databases',
      'Frameworks and Libraries',
      'Cloud and DevOps',
      'Data Structures and Algorithms',
      'Developer Tools',
      'Other',
    ];

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: AppColors.roadmapCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: AppColors.border),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.roadmapPrimary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.add_task_rounded,
                    color: AppColors.roadmapPrimary, size: 20),
              ),
              const SizedBox(width: 10),
              const Text(
                'Custom Milestone',
                style: TextStyle(
                  color: AppColors.roadmapText,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Add custom skills or topics to your career learning path.',
                  style: TextStyle(
                    color: AppColors.roadmapSecondaryText,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: AppColors.roadmapText),
                  decoration: const InputDecoration(
                    labelText: 'Milestone / Skill Name',
                    hintText: 'e.g. GraphQL, Kubernetes, LangChain',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: category,
                  dropdownColor: AppColors.roadmapCard,
                  style: const TextStyle(color: AppColors.roadmapText),
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setDlgState(() => category = val);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: stage,
                  dropdownColor: AppColors.roadmapCard,
                  style: const TextStyle(color: AppColors.roadmapText),
                  decoration: const InputDecoration(labelText: 'Stage'),
                  items: ['Beginner', 'Intermediate', 'Advanced']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setDlgState(() => stage = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 2,
                  style: const TextStyle(color: AppColors.roadmapText),
                  decoration: const InputDecoration(
                    labelText: 'Objectives & Notes',
                    hintText: 'Core concepts or project targets...',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel',
                  style: TextStyle(color: AppColors.roadmapSecondaryText)),
            ),
            ElevatedButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                final desc = descCtrl.text.trim();

                final newSkill = Skill(
                  name: name,
                  category: category,
                  proficiencyLevel: stage,
                  progressPercentage: 0.0,
                  notes: desc.isNotEmpty
                      ? desc
                      : 'Custom milestone added to ${widget.roadmap.roleName} roadmap.',
                  dateStarted:
                      DateTime.now().toIso8601String().split('T').first,
                );

                await SkillsRepository().addSkill(newSkill);
                Navigator.of(ctx).pop();
                await _loadExistingSkills();

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                          'Added milestone "$name" to your learning path!'),
                      backgroundColor: AppColors.roadmapSecondaryCard,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.roadmapPrimary,
                foregroundColor: Colors.white,
              ),
              child: const Text('Add Milestone'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openResourceUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not open link: $url')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final roadmap = widget.roadmap;
    final totalSkills = roadmap.skills.length;

    int alreadyAddedCount = 0;
    for (final item in roadmap.skills) {
      if (_existingSkillsMap.containsKey(item.name.trim().toLowerCase())) {
        alreadyAddedCount++;
      }
    }

    return Scaffold(
      backgroundColor: AppColors.roadmapBackground,
      appBar: AppBar(
        backgroundColor: AppColors.roadmapBackground,
        elevation: 0,
        title: Text(
          roadmap.roleName,
          style: const TextStyle(
            color: AppColors.roadmapText,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.roadmapText),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_month_rounded),
            tooltip: 'Generate Study Schedule in Planner',
            onPressed: _showSchedulePlannerDialog,
          ),
          IconButton(
            icon: const Icon(Icons.add_task_rounded),
            tooltip: 'Add Custom Milestone',
            onPressed: _showAddCustomMilestoneDialog,
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: BoxDecoration(
          color: AppColors.roadmapCard,
          border: const Border(
            top: BorderSide(color: AppColors.border, width: 1),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$alreadyAddedCount of $totalSkills Skills Tracked',
                      style: const TextStyle(
                        color: AppColors.roadmapSecondaryText,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      alreadyAddedCount == totalSkills
                          ? 'Roadmap fully in your skills'
                          : '${totalSkills - alreadyAddedCount} new skills ready to import',
                      style: const TextStyle(
                        color: AppColors.roadmapText,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed: _isImporting ? null : _promptImportRoadmap,
                icon: _isImporting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.roadmapText,
                        ),
                      )
                    : const Icon(Icons.download_rounded, size: 18),
                label: Text(
                  alreadyAddedCount == totalSkills
                      ? 'Re-Sync Roadmap'
                      : 'Import Roadmap',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.roadmapPrimary,
                  foregroundColor: AppColors.roadmapText,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 4,
                ),
              ),
            ],
          ),
        ),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: AppColors.roadmapPrimary,
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Role Overview Hero Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF7C3AED),
                          Color(0xFF6D28D9),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color:
                              const Color(0xFF7C3AED).withValues(alpha: 0.25),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                roadmap.icon,
                                color: Colors.white,
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    roadmap.roleName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    roadmap.tagline,
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.85),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          roadmap.description,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 16),
                        // Roadmap Stats Pills
                        Row(
                          children: [
                            _buildInfoPill(
                              icon: Icons.list_alt_rounded,
                              label: '$totalSkills Milestones',
                            ),
                            const SizedBox(width: 8),
                            _buildInfoPill(
                              icon: Icons.check_circle_outline_rounded,
                              label: '$alreadyAddedCount Tracked',
                              highlight: alreadyAddedCount > 0,
                            ),
                            const SizedBox(width: 8),
                            _buildInfoPill(
                              icon: Icons.auto_awesome_rounded,
                              label: 'Placement Ready',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),

                  // Section Title
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Career Learning Path',
                        style: TextStyle(
                          color: AppColors.roadmapText,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${roadmap.skills.length} Guided Steps',
                        style: TextStyle(
                          color: AppColors.roadmapSecondaryAccent
                              .withValues(alpha: 0.8),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Stage Filter Chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: ['All', 'Beginner', 'Intermediate', 'Advanced']
                          .map((stage) {
                        final isSelected = _selectedStageFilter == stage;
                        final count = stage == 'All'
                            ? roadmap.skills.length
                            : roadmap.skills
                                .where((s) => s.stage == stage)
                                .length;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FilterChip(
                            label: Text('$stage ($count)'),
                            selected: isSelected,
                            onSelected: (_) =>
                                setState(() => _selectedStageFilter = stage),
                            selectedColor: AppColors.roadmapPrimary
                                .withValues(alpha: 0.35),
                            backgroundColor: AppColors.roadmapCard,
                            labelStyle: TextStyle(
                              color: isSelected
                                  ? AppColors.roadmapPrimary
                                  : AppColors.roadmapSecondaryText,
                              fontSize: 11.5,
                              fontWeight: isSelected
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                            side: BorderSide(
                              color: isSelected
                                  ? AppColors.roadmapPrimary
                                  : AppColors.border,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Curated Roadmap Skills List (Filtered by Stage)
                  Builder(builder: (context) {
                    final displayedSkills = _selectedStageFilter == 'All'
                        ? roadmap.skills
                        : roadmap.skills
                            .where((s) => s.stage == _selectedStageFilter)
                            .toList();

                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: displayedSkills.length,
                      separatorBuilder: (context, index) =>
                          _buildPathConnector(index),
                      itemBuilder: (context, index) {
                        final item = displayedSkills[index];
                        final existingSkill =
                            _existingSkillsMap[item.name.trim().toLowerCase()];
                        return _buildSkillItemCard(item, existingSkill);
                      },
                    );
                  }),
                ],
              ),
            ),
    );
  }

  Widget _buildInfoPill({
    required IconData icon,
    required String label,
    bool highlight = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 13,
            color: Colors.white,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPathConnector(int index) {
    return Padding(
      padding: const EdgeInsets.only(left: 31),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          width: 2,
          height: 18,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppColors.roadmapPrimary.withValues(alpha: 0.6),
                AppColors.roadmapSecondaryAccent.withValues(alpha: 0.2),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSkillItemCard(RoadmapSkillItem item, Skill? existingSkill) {
    final bool isAdded = existingSkill != null;
    final double progress = existingSkill?.progressPercentage ?? 0.0;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _showMilestoneDetails(item, existingSkill),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.roadmapCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isAdded
                  ? AppColors.roadmapPrimary.withValues(alpha: 0.45)
                  : AppColors.border,
              width: isAdded ? 1.2 : 0.8,
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Step number badge
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      gradient: isAdded
                          ? const LinearGradient(
                              colors: [
                                AppColors.roadmapPrimary,
                                AppColors.roadmapSecondaryAccent,
                              ],
                            )
                          : LinearGradient(
                              colors: [
                                AppColors.roadmapSecondaryCard,
                                AppColors.roadmapBackground,
                              ],
                            ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isAdded
                            ? AppColors.roadmapSecondaryAccent
                            : AppColors.border,
                        width: 1,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        '${item.order}',
                        style: TextStyle(
                          color: isAdded
                              ? Colors.white
                              : AppColors.roadmapSecondaryText,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Title and category
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.name,
                                style: const TextStyle(
                                  color: AppColors.roadmapText,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            if (isAdded)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.roadmapPrimary
                                      .withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppColors.roadmapPrimary
                                        .withValues(alpha: 0.5),
                                    width: 0.8,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      color: AppColors.roadmapSecondaryAccent,
                                      size: 11,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${progress.toInt()}% Tracked',
                                      style: const TextStyle(
                                        color: AppColors.roadmapSecondaryAccent,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppColors.roadmapSecondaryCard,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppColors.border,
                                    width: 0.8,
                                  ),
                                ),
                                child: const Text(
                                  'Recommended',
                                  style: TextStyle(
                                    color: AppColors.roadmapSecondaryText,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Text(
                              item.category,
                              style: const TextStyle(
                                color: AppColors.roadmapSecondaryText,
                                fontSize: 11.5,
                              ),
                            ),
                            const Text(
                              '  •  ',
                              style: TextStyle(
                                color: AppColors.border,
                                fontSize: 11,
                              ),
                            ),
                            Text(
                              item.stage,
                              style: const TextStyle(
                                color: AppColors.roadmapSecondaryAccent,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Text(
                              '  •  ',
                              style: TextStyle(
                                color: AppColors.border,
                                fontSize: 11,
                              ),
                            ),
                            Text(
                              '⏱️ ${item.estimatedHours}h',
                              style: const TextStyle(
                                color: AppColors.roadmapSecondaryText,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(left: 44),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.description,
                      style: const TextStyle(
                        color: AppColors.roadmapSecondaryText,
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                    if (item.learningResourceUrl.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () => _openResourceUrl(item.learningResourceUrl),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.open_in_new_rounded,
                                size: 13,
                                color: AppColors.roadmapSecondaryAccent,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Learning Resource / Docs',
                                style: TextStyle(
                                  color: AppColors.roadmapSecondaryAccent,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  decoration: TextDecoration.underline,
                                  decorationColor: AppColors
                                      .roadmapSecondaryAccent
                                      .withValues(alpha: 0.7),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMilestoneDetails(RoadmapSkillItem item, Skill? existingSkill) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final isTracked = existingSkill != null;
        return Container(
          padding: const EdgeInsets.all(22),
          decoration: const BoxDecoration(
            color: AppColors.roadmapCard,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(color: AppColors.border, width: 1.2),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.roadmapPrimary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color:
                              AppColors.roadmapPrimary.withValues(alpha: 0.5)),
                    ),
                    child: Text(
                      'Milestone ${item.order} of 8',
                      style: const TextStyle(
                        color: AppColors.roadmapSecondaryAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close,
                        color: AppColors.roadmapSecondaryText),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                item.name,
                style: const TextStyle(
                  color: AppColors.roadmapText,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${item.category} • ${item.stage} (${item.proficiencyLevel}) • ⏱️ ${item.estimatedHours}h',
                style: const TextStyle(
                  color: AppColors.roadmapSecondaryAccent,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                item.description,
                style: const TextStyle(
                  color: AppColors.roadmapSecondaryText,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
              if (item.learningObjectives.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  '🎯 Learning Objectives',
                  style: TextStyle(
                    color: AppColors.roadmapText,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                ...item.learningObjectives.map((obj) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.check_circle_outline_rounded,
                              size: 14, color: AppColors.success),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              obj,
                              style: const TextStyle(
                                color: AppColors.roadmapSecondaryText,
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
              if (item.practicalExercises.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  '🛠️ Hands-on Exercises',
                  style: TextStyle(
                    color: AppColors.roadmapText,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                ...item.practicalExercises.map((ex) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.code_rounded,
                              size: 14, color: AppColors.roadmapSecondaryAccent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              ex,
                              style: const TextStyle(
                                color: AppColors.roadmapSecondaryText,
                                fontSize: 12,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
              const SizedBox(height: 14),
              // Hands-on Mini Project Idea
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.roadmapSecondaryCard,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.lightbulb_rounded,
                        color: Color(0xFFFBBF24), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Recommended Practice Project',
                            style: TextStyle(
                              color: AppColors.roadmapText,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.capstoneProjects.isNotEmpty
                                ? item.capstoneProjects.first
                                : 'Build a mini-application implementing ${item.name} to reinforce this concept for placement interview discussions.',
                            style: const TextStyle(
                              color: AppColors.roadmapSecondaryText,
                              fontSize: 12,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              // Resource Link & Actions
              if (item.learningResourceUrl.isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.roadmapSecondaryAccent,
                      side: const BorderSide(color: AppColors.roadmapPrimary),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Open Official Documentation'),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _openResourceUrl(item.learningResourceUrl);
                    },
                  ),
                ),
                const SizedBox(height: 10),
              ],
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.roadmapPrimary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: Icon(isTracked ? Icons.edit_rounded : Icons.add_rounded,
                      size: 18),
                  label: Text(
                    isTracked
                        ? 'Tracked (${existingSkill.progressPercentage.toInt()}%) — Open Details'
                        : 'Import Single Skill',
                  ),
                  onPressed: () async {
                    Navigator.of(ctx).pop();
                    if (isTracked) {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (c) =>
                              SkillDetailScreen(initialSkill: existingSkill),
                        ),
                      );
                      _loadExistingSkills();
                    } else {
                      final newSkill = item.toSkill();
                      await SkillsRepository().addSkill(newSkill);
                      _loadExistingSkills();
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content:
                                  Text('Added "${item.name}" to your skills!')),
                        );
                      }
                    }
                  },
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.roadmapPrimary,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.add_task_rounded, size: 18),
                  label: const Text('Schedule Topic in Central Planner'),
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    _scheduleSingleTopic(item.name);
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
