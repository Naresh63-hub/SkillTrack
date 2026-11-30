import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_strings.dart';
import '../../../core/notifications/notification_service.dart';
import '../../../core/utils/validators.dart';
import '../../../models/task_model.dart';
import '../../../models/skill.dart';
import '../../../models/project.dart';
import '../../../repositories/skills_repository.dart';
import '../../../repositories/projects_repository.dart';
import '../../../repositories/tasks_repository.dart';
import '../../../services/draft_service.dart';

class AddEditTaskDialog extends StatefulWidget {
  final TaskModel? task;
  final DateTime? initialDueDate;
  final String? initialRepeatFrequency;

  const AddEditTaskDialog({
    super.key,
    this.task,
    this.initialDueDate,
    this.initialRepeatFrequency,
  });

  @override
  State<AddEditTaskDialog> createState() => _AddEditTaskDialogState();
}

class _AddEditTaskDialogState extends State<AddEditTaskDialog>
    with WidgetsBindingObserver {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleController;
  late TextEditingController _descController;
  late TextEditingController _tagInputController;
  late TextEditingController _durationController;

  late String _category;
  late String _priority;
  late String _status;
  late String _repeatFrequency;

  DateTime? _startDate;
  TimeOfDay? _startTime;
  DateTime _dueDate = DateTime.now();
  TimeOfDay _dueTime = const TimeOfDay(hour: 18, minute: 0);

  bool _setReminder = false;
  final Set<int> _selectedReminderOffsets = {15}; // e.g. 0, 15, 30, 60, 1440
  DateTime? _customReminderDate;
  TimeOfDay? _customReminderTime;

  List<String> _tags = [];
  int? _relatedSkillId;
  int? _relatedProjectId;
  String? _associatedRoadmap;
  List<Skill> _availableSkills = [];
  List<Project> _availableProjects = [];

  bool _draftRestored = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final t = widget.task;
    _titleController = TextEditingController(text: t?.title ?? '');
    _descController = TextEditingController(text: t?.description ?? '');
    _tagInputController = TextEditingController();
    _durationController =
        TextEditingController(text: (t?.estimatedDurationMinutes ?? 30).toString());

    _category = t?.category ?? AppStrings.taskCategories.first;
    _priority = t?.priority ?? 'Medium';
    _status = t?.status ?? 'Not Started';
    _repeatFrequency =
        t?.repeatFrequency ?? widget.initialRepeatFrequency ?? 'None';
    _tags = t != null ? List<String>.from(t.tags) : [];
    _relatedSkillId = t?.relatedSkillId;
    _relatedProjectId = t?.relatedProjectId;
    _associatedRoadmap = t?.associatedRoadmap;

    if (t?.startDate != null && t!.startDate!.isNotEmpty) {
      try {
        _startDate = DateTime.parse(t.startDate!);
      } catch (_) {}
    }

    if (t?.startTime != null && t!.startTime!.isNotEmpty) {
      _startTime = _parseTime(t.startTime!);
    }

    if (t?.dueDate != null && t!.dueDate.isNotEmpty) {
      try {
        final dt = DateTime.parse(t.dueDate);
        _dueDate = dt;
        _dueTime = TimeOfDay(hour: dt.hour, minute: dt.minute);
      } catch (_) {}
    } else if (widget.initialDueDate != null) {
      _dueDate = widget.initialDueDate!;
      _dueTime = const TimeOfDay(hour: 18, minute: 0);
    } else {
      final now = DateTime.now();
      final nextHour = now.add(const Duration(hours: 1));
      if (now.hour >= 22) {
        _dueDate = now.add(const Duration(days: 1));
        _dueTime = const TimeOfDay(hour: 10, minute: 0);
      } else {
        _dueDate = now;
        _dueTime = TimeOfDay(hour: nextHour.hour, minute: 0);
      }
    }

    if (t?.dueTime != null && t!.dueTime!.isNotEmpty) {
      _dueTime = _parseTime(t.dueTime!) ?? _dueTime;
    }

    _setReminder = (t?.reminderDateTime != null && t!.reminderDateTime!.isNotEmpty) ||
        (t?.earlyReminderMinutes != null);
    if (t?.earlyReminderMinutes != null) {
      _selectedReminderOffsets.clear();
      _selectedReminderOffsets.add(t!.earlyReminderMinutes!);
    }

    _loadSkillsAndProjects();
    _loadExistingReminders();

    if (widget.task == null) {
      _restoreDraft();
      _titleController.addListener(_autoSaveDraft);
      _descController.addListener(_autoSaveDraft);
    }
  }

  TimeOfDay? _parseTime(String timeStr) {
    try {
      final parts = timeStr.trim().split(' ');
      final hm = parts[0].split(':');
      int h = int.parse(hm[0]);
      final m = int.parse(hm[1]);
      if (parts.length > 1 && parts[1].toUpperCase() == 'PM' && h < 12) {
        h += 12;
      } else if (parts.length > 1 && parts[1].toUpperCase() == 'AM' && h == 12) {
        h = 0;
      }
      return TimeOfDay(hour: h, minute: m);
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadSkillsAndProjects() async {
    try {
      final skills = await SkillsRepository().getAllSkills();
      final projects = await ProjectsRepository().getAllProjects();
      if (mounted) {
        setState(() {
          _availableSkills = skills;
          _availableProjects = projects;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadExistingReminders() async {
    final task = widget.task;
    if (task?.id == null) return;
    try {
      final rows = await TasksRepository().getTaskReminders(task!.id!);
      if (!mounted) return;

      final offsets = <int>{};
      DateTime? customDt;
      for (final row in rows) {
        final repeat = row['repeat_interval'] as String? ?? 'None';
        if (repeat == 'Custom') {
          customDt =
              DateTime.tryParse(row['reminder_date_time'] as String? ?? '');
        } else {
          final mins = row['minutes_before'] as int?;
          if (mins != null) offsets.add(mins);
        }
      }
      if (task.earlyReminderMinutes != null) {
        offsets.add(task.earlyReminderMinutes!);
      }

      if (offsets.isNotEmpty ||
          customDt != null ||
          (task.reminderDateTime != null &&
              task.reminderDateTime!.isNotEmpty)) {
        setState(() {
          _setReminder = true;
          _selectedReminderOffsets
            ..clear()
            ..addAll(offsets);
          if (_selectedReminderOffsets.isEmpty) {
            _selectedReminderOffsets.add(15);
          }
          if (customDt != null) {
            _customReminderDate = customDt;
            _customReminderTime = TimeOfDay(
              hour: customDt.hour,
              minute: customDt.minute,
            );
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _restoreDraft() async {
    final draft = await DraftService.instance.getDraft('add_task');
    if (draft != null && mounted) {
      setState(() {
        if (draft['title'] != null && _titleController.text.isEmpty) {
          _titleController.text = draft['title'];
        }
        if (draft['description'] != null && _descController.text.isEmpty) {
          _descController.text = draft['description'];
        }
        if (draft['category'] != null) {
          _category = draft['category'];
        }
        if (draft['priority'] != null) {
          _priority = draft['priority'];
        }
        if (draft['status'] != null) {
          _status = draft['status'];
        }
        if (draft['repeatFrequency'] != null) {
          _repeatFrequency = draft['repeatFrequency'];
        }
        if (_titleController.text.isNotEmpty ||
            _descController.text.isNotEmpty) {
          _draftRestored = true;
        }
      });
    }
  }

  void _autoSaveDraft() {
    if (widget.task != null) return;
    DraftService.instance.saveDraft('add_task', {
      'title': _titleController.text,
      'description': _descController.text,
      'category': _category,
      'priority': _priority,
      'status': _status,
      'repeatFrequency': _repeatFrequency,
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _autoSaveDraft();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _titleController.dispose();
    _descController.dispose();
    _tagInputController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  void _addTag(String rawTag) {
    final t = rawTag.trim();
    if (t.isNotEmpty && !_tags.contains(t)) {
      setState(() {
        _tags.add(t);
        _tagInputController.clear();
      });
    }
  }

  void _removeTag(String tag) {
    setState(() {
      _tags.remove(tag);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.task != null;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: AppColors.border, width: 1.2),
      ),
      child: Container(
        padding: const EdgeInsets.all(20),
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 720),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primaryPurple.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.assignment_turned_in_rounded,
                              color: AppColors.primaryPurple, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          isEditing ? 'Edit Task' : 'Create New Task',
                          style: const TextStyle(
                            color: AppColors.primaryText,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (_draftRestored) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primaryPurple
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Draft restored',
                              style: TextStyle(
                                color: AppColors.lightPurple,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: AppColors.mutedText),
                      onPressed: () => Navigator.of(context).pop(),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Title
                TextFormField(
                  controller: _titleController,
                  validator: (v) => Validators.requiredField(v, 'Task title'),
                  style: const TextStyle(
                      color: AppColors.primaryText, fontSize: 14),
                  decoration: const InputDecoration(
                    labelText: 'Task Title *',
                    hintText: 'e.g., Solve 5 Dynamic Programming problems',
                    prefixIcon:
                        Icon(Icons.title_rounded, size: 20, color: AppColors.mutedText),
                  ),
                ),
                const SizedBox(height: 12),

                // Description
                TextFormField(
                  controller: _descController,
                  maxLines: 2,
                  style: const TextStyle(
                      color: AppColors.primaryText, fontSize: 13.5),
                  decoration: const InputDecoration(
                    labelText: 'Description (Optional)',
                    hintText: 'Key steps, links, or resources...',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),

                // Category & Priority
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _category,
                        dropdownColor: AppColors.cardBackground,
                        style: const TextStyle(
                            color: AppColors.primaryText, fontSize: 12.5),
                        decoration: const InputDecoration(
                          labelText: 'Category *',
                          prefixIcon: Icon(Icons.category_rounded,
                              size: 18, color: AppColors.mutedText),
                        ),
                        items: AppStrings.taskCategories.map((c) {
                          return DropdownMenuItem(
                              value: c,
                              child: Text(c, overflow: TextOverflow.ellipsis));
                        }).toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setState(() {
                              _category = v;
                              if (v == 'Call / Meeting' && !_setReminder) {
                                _setReminder = true;
                                _selectedReminderOffsets.add(15);
                              }
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _priority,
                        dropdownColor: AppColors.cardBackground,
                        style: const TextStyle(
                            color: AppColors.primaryText, fontSize: 12.5),
                        decoration: const InputDecoration(
                          labelText: 'Priority *',
                          prefixIcon: Icon(Icons.flag_rounded,
                              size: 18, color: AppColors.mutedText),
                        ),
                        items: AppStrings.taskPriorities.map((p) {
                          return DropdownMenuItem(
                            value: p,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.circle,
                                  size: 10,
                                  color: p == 'Urgent'
                                      ? AppColors.error
                                      : p == 'High'
                                          ? Colors.orange
                                          : p == 'Medium'
                                              ? AppColors.primaryPurple
                                              : Colors.teal,
                                ),
                                const SizedBox(width: 6),
                                Text(p),
                              ],
                            ),
                          );
                        }).toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _priority = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Status & Repeat Frequency
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _status,
                        dropdownColor: AppColors.cardBackground,
                        style: const TextStyle(
                            color: AppColors.primaryText, fontSize: 12.5),
                        decoration: const InputDecoration(
                          labelText: 'Status *',
                          prefixIcon: Icon(Icons.incomplete_circle_rounded,
                              size: 18, color: AppColors.mutedText),
                        ),
                        items: AppStrings.taskStatuses.map((s) {
                          return DropdownMenuItem(value: s, child: Text(s));
                        }).toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _status = v);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _repeatFrequency,
                        dropdownColor: AppColors.cardBackground,
                        style: const TextStyle(
                            color: AppColors.primaryText, fontSize: 12.5),
                        decoration: const InputDecoration(
                          labelText: 'Repeat Frequency',
                          prefixIcon: Icon(Icons.repeat_rounded,
                              size: 18, color: AppColors.mutedText),
                        ),
                        items: AppStrings.taskRepeatFrequencies.map((r) {
                          return DropdownMenuItem(value: r, child: Text(r));
                        }).toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _repeatFrequency = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Start Date & Time (Optional)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.play_circle_outline, size: 15),
                        label: Text(
                          _startDate == null
                              ? 'Start Date'
                              : '${_startDate!.day}/${_startDate!.month}/${_startDate!.year}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _startDate ?? DateTime.now(),
                            firstDate: DateTime(2023),
                            lastDate: DateTime(2030),
                          );
                          if (picked != null) {
                            setState(() => _startDate = picked);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.access_time_outlined, size: 15),
                        label: Text(
                          _startTime == null
                              ? 'Start Time'
                              : _startTime!.format(context),
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: _startTime ?? TimeOfDay.now(),
                          );
                          if (picked != null) {
                            setState(() => _startTime = picked);
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Due Date & Due Time (Required)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.event_available_rounded, size: 15),
                        label: Text(
                          'Due: ${_dueDate.day}/${_dueDate.month}/${_dueDate.year}',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _dueDate,
                            firstDate: DateTime(2023),
                            lastDate: DateTime(2030),
                          );
                          if (picked != null) setState(() => _dueDate = picked);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.schedule_rounded, size: 15),
                        label: Text(
                          'Due: ${_dueTime.format(context)}',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: _dueTime,
                          );
                          if (picked != null) setState(() => _dueTime = picked);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Estimated Duration & Linked Skill
                Row(
                  children: [
                    Expanded(
                      flex: 1,
                      child: TextFormField(
                        controller: _durationController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(
                            color: AppColors.primaryText, fontSize: 13),
                        decoration: const InputDecoration(
                          labelText: 'Est. Min',
                          suffixText: 'mins',
                          prefixIcon: Icon(Icons.hourglass_bottom_rounded,
                              size: 16, color: AppColors.mutedText),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<int?>(
                        value: _relatedSkillId,
                        dropdownColor: AppColors.cardBackground,
                        isExpanded: true,
                        style: const TextStyle(
                            color: AppColors.primaryText, fontSize: 12),
                        decoration: const InputDecoration(
                          labelText: 'Link Skill (Optional)',
                          prefixIcon: Icon(Icons.bolt_rounded,
                              size: 16, color: AppColors.mutedText),
                        ),
                        items: [
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('None', overflow: TextOverflow.ellipsis),
                          ),
                          ..._availableSkills.map((s) => DropdownMenuItem<int?>(
                                value: s.id,
                                child: Text(s.name, overflow: TextOverflow.ellipsis),
                              )),
                        ],
                        onChanged: (v) => setState(() => _relatedSkillId = v),
                      ),
                    ),
                  ],
                ),
                if (_availableProjects.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int?>(
                    value: _relatedProjectId,
                    dropdownColor: AppColors.cardBackground,
                    isExpanded: true,
                    style: const TextStyle(
                        color: AppColors.primaryText, fontSize: 12),
                    decoration: const InputDecoration(
                      labelText: 'Link Project (Optional)',
                      prefixIcon: Icon(Icons.folder_outlined,
                          size: 16, color: AppColors.mutedText),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('None', overflow: TextOverflow.ellipsis),
                      ),
                      ..._availableProjects.map((p) => DropdownMenuItem<int?>(
                            value: p.id,
                            child: Text(p.name, overflow: TextOverflow.ellipsis),
                          )),
                    ],
                    onChanged: (v) => setState(() => _relatedProjectId = v),
                  ),
                ],
                const SizedBox(height: 10),

                // Associated Roadmap (Optional)
                DropdownButtonFormField<String?>(
                  value: _associatedRoadmap,
                  dropdownColor: AppColors.cardBackground,
                  isExpanded: true,
                  style: const TextStyle(
                      color: AppColors.primaryText, fontSize: 12),
                  decoration: const InputDecoration(
                    labelText: 'Associated Roadmap (Optional)',
                    prefixIcon: Icon(Icons.alt_route_rounded,
                        size: 16, color: AppColors.mutedText),
                  ),
                  items: const [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text('None', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'Python Developer',
                      child: Text('Python Developer', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'Java Developer',
                      child: Text('Java Developer', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'Flutter Developer',
                      child: Text('Flutter Developer', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'Full Stack Developer',
                      child: Text('Full Stack Developer', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'Data Analyst',
                      child: Text('Data Analyst', overflow: TextOverflow.ellipsis),
                    ),
                    DropdownMenuItem<String?>(
                      value: 'AI/ML Engineer',
                      child: Text('AI/ML Engineer', overflow: TextOverflow.ellipsis),
                    ),
                  ],
                  onChanged: (v) => setState(() => _associatedRoadmap = v),
                ),
                const SizedBox(height: 12),

                // Tags Input & Chips
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tagInputController,
                            style: const TextStyle(
                                color: AppColors.primaryText, fontSize: 13),
                            decoration: const InputDecoration(
                              labelText: 'Add Tag (e.g., #leetcode, #final-exam)',
                              prefixIcon: Icon(Icons.tag_rounded,
                                  size: 16, color: AppColors.mutedText),
                            ),
                            onSubmitted: _addTag,
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton.filled(
                          icon: const Icon(Icons.add, size: 18),
                          onPressed: () => _addTag(_tagInputController.text),
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.primaryPurple,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    if (_tags.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: _tags.map((tag) {
                          return Chip(
                            label: Text('#$tag',
                                style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.primaryPurple)),
                            backgroundColor: AppColors.secondaryCard,
                            deleteIcon: const Icon(Icons.close,
                                size: 13, color: AppColors.primaryPurple),
                            onDeleted: () => _removeTag(tag),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),

                // Smart Multi-Reminder System Box
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryCard.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: _setReminder
                          ? AppColors.primaryPurple.withValues(alpha: 0.4)
                          : AppColors.border,
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.notifications_active_rounded,
                                size: 18,
                                color: _setReminder
                                    ? AppColors.primaryPurple
                                    : AppColors.mutedText,
                              ),
                              const SizedBox(width: 8),
                              const Text(
                                'Scheduled Reminders',
                                style: TextStyle(
                                  color: AppColors.primaryText,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          Switch(
                            value: _setReminder,
                            activeColor: AppColors.primaryPurple,
                            onChanged: (v) async {
                              if (v) {
                                await NotificationService.instance
                                    .requestPermissions();
                              }
                              setState(() => _setReminder = v);
                            },
                          ),
                        ],
                      ),
                      if (_setReminder) ...[
                        const SizedBox(height: 10),
                        // Presets
                        const Text(
                          'Quick Presets:',
                          style: TextStyle(
                            color: AppColors.secondaryText,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _buildPresetChip('15m before (Recommended)', [15]),
                              const SizedBox(width: 6),
                              _buildPresetChip('At due time', [0]),
                              const SizedBox(width: 6),
                              _buildPresetChip('1h before', [60]),
                              const SizedBox(width: 6),
                              _buildPresetChip('1d before', [1440]),
                              const SizedBox(width: 6),
                              _buildPresetChip('Exam / Interview (1d + 1h + 15m)', [1440, 60, 15]),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Alert Timings (tap to toggle multiple):',
                          style: TextStyle(
                            color: AppColors.secondaryText,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _buildReminderChip(0, 'At due time'),
                            _buildReminderChip(15, '15m before'),
                            _buildReminderChip(30, '30m before'),
                            _buildReminderChip(60, '1h before'),
                            _buildReminderChip(1440, '1d before'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // Custom reminder trigger
                        Row(
                          children: [
                            OutlinedButton.icon(
                              icon: const Icon(Icons.alarm_add_rounded, size: 14),
                              label: Text(
                                _customReminderDate == null
                                    ? '+ Custom Date & Time'
                                    : 'Custom: ${DateFormat('MMM d, h:mm a').format(_getCustomReminderFull())}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              onPressed: () async {
                                final d = await showDatePicker(
                                  context: context,
                                  initialDate: DateTime.now(),
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime(2030),
                                );
                                if (d != null && context.mounted) {
                                  final t = await showTimePicker(
                                    context: context,
                                    initialTime: TimeOfDay.now(),
                                  );
                                  if (t != null) {
                                    setState(() {
                                      _customReminderDate = d;
                                      _customReminderTime = t;
                                    });
                                  }
                                }
                              },
                            ),
                            if (_customReminderDate != null)
                              IconButton(
                                icon: const Icon(Icons.close, size: 16),
                                onPressed: () {
                                  setState(() {
                                    _customReminderDate = null;
                                    _customReminderTime = null;
                                  });
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // Live Reminder Preview
                        _buildLiveReminderPreview(),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Action Buttons
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      onPressed: _saveTask,
                      child: Text(isEditing ? 'Save Changes' : 'Create Task'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  DateTime _getCustomReminderFull() {
    final d = _customReminderDate ?? DateTime.now();
    final t = _customReminderTime ?? TimeOfDay.now();
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Widget _buildPresetChip(String label, List<int> offsets) {
    final matches = offsets.length == _selectedReminderOffsets.length &&
        offsets.every(_selectedReminderOffsets.contains);
    return ActionChip(
      avatar: matches
          ? const Icon(Icons.check, size: 14, color: Colors.white)
          : null,
      label: Text(label, style: const TextStyle(fontSize: 11)),
      backgroundColor:
          matches ? AppColors.primaryPurple : AppColors.secondaryCard,
      labelStyle: TextStyle(
        color: matches ? Colors.white : AppColors.primaryText,
        fontWeight: matches ? FontWeight.bold : FontWeight.w500,
      ),
      side: BorderSide(
        color: matches ? AppColors.primaryPurple : AppColors.border,
        width: 1,
      ),
      onPressed: () {
        setState(() {
          _selectedReminderOffsets
            ..clear()
            ..addAll(offsets);
        });
      },
    );
  }

  Widget _buildLiveReminderPreview() {
    final fullDueDate = DateTime(
      _dueDate.year,
      _dueDate.month,
      _dueDate.day,
      _dueTime.hour,
      _dueTime.minute,
    );

    final now = DateTime.now();
    final alerts = <(DateTime, String)>[];

    for (final mins in (_selectedReminderOffsets.toList()..sort())) {
      final dt = fullDueDate.subtract(Duration(minutes: mins));
      final label = mins == 0
          ? 'at due time'
          : mins < 60
              ? '${mins}m early'
              : mins == 60
                  ? '1h early'
                  : '${mins ~/ 60}h early';
      alerts.add((dt, label));
    }

    if (_customReminderDate != null) {
      alerts.add((_getCustomReminderFull(), 'custom'));
    }

    alerts.sort((a, b) => a.$1.compareTo(b.$1));

    if (alerts.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.secondaryCard.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Row(
          children: [
            Icon(Icons.notifications_off_outlined,
                size: 16, color: AppColors.mutedText),
            SizedBox(width: 8),
            Text('No reminder times selected',
                style: TextStyle(fontSize: 11.5, color: AppColors.mutedText)),
          ],
        ),
      );
    }

    final hasFuture = alerts.any((a) => a.$1.isAfter(now));

    String formatAlertTime(DateTime dt) {
      final isToday = dt.year == now.year &&
          dt.month == now.month &&
          dt.day == now.day;
      final tomorrow = now.add(const Duration(days: 1));
      final isTomorrow = dt.year == tomorrow.year &&
          dt.month == tomorrow.month &&
          dt.day == tomorrow.day;

      final timeStr = DateFormat('h:mm a').format(dt);
      if (isToday) return 'Today at $timeStr';
      if (isTomorrow) return 'Tomorrow at $timeStr';
      return DateFormat('MMM d, h:mm a').format(dt);
    }

    final previewLines = alerts.map((a) {
      final isPast = a.$1.isBefore(now);
      final formatted = formatAlertTime(a.$1);
      final tag = a.$2;
      return '${isPast ? '⚠️ ' : '🔔 '}$formatted ($tag)';
    }).toList();

    final bgColor = hasFuture
        ? const Color(0xFFF5F3FF)
        : const Color(0xFFFFFBEB);
    final borderColor = hasFuture
        ? AppColors.border
        : const Color(0xFFFCD34D);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasFuture
                    ? Icons.notifications_active_rounded
                    : Icons.warning_amber_rounded,
                size: 16,
                color: hasFuture
                    ? AppColors.primaryPurple
                    : AppColors.warning,
              ),
              const SizedBox(width: 6),
              Text(
                hasFuture
                    ? (alerts.length == 1
                        ? 'Live Reminder Preview:'
                        : '${alerts.length} Scheduled Reminder Alerts:')
                    : 'Alerts Skipped (Times in Past):',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: hasFuture
                      ? AppColors.primaryPurple
                      : AppColors.warning,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final line in previewLines)
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 2),
              child: Text(
                line,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryText,
                ),
              ),
            ),
          if (!hasFuture)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Note: Reminders cannot trigger for past times. Set a future due date/time.',
                style: TextStyle(fontSize: 10.5, color: AppColors.mutedText),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildReminderChip(int mins, String label) {
    final isSelected = _selectedReminderOffsets.contains(mins);
    return FilterChip(
      label: Text(label, style: const TextStyle(fontSize: 11)),
      selected: isSelected,
      selectedColor: AppColors.primaryPurple,
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : AppColors.primaryText,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
      backgroundColor: AppColors.cardBackground,
      onSelected: (val) {
        setState(() {
          if (val) {
            _selectedReminderOffsets.add(mins);
          } else {
            if (_selectedReminderOffsets.length > 1) {
              _selectedReminderOffsets.remove(mins);
            }
          }
        });
      },
    );
  }

  void _saveTask() {
    if (!_formKey.currentState!.validate()) return;

    final fullDueDate = DateTime(
      _dueDate.year,
      _dueDate.month,
      _dueDate.day,
      _dueTime.hour,
      _dueTime.minute,
    );

    final startStr = _startDate != null
        ? "${_startDate!.year}-${_startDate!.month.toString().padLeft(2, '0')}-${_startDate!.day.toString().padLeft(2, '0')}"
        : null;

    final startTimeStr = _startTime?.format(context);
    final dueTimeStr = _dueTime.format(context);
    final duration = int.tryParse(_durationController.text.trim()) ?? 30;

    final reminderOffsets = _setReminder
        ? (_selectedReminderOffsets.toList()..sort())
        : <int>[];
    final customReminder = _setReminder && _customReminderDate != null
        ? _getCustomReminderFull()
        : null;
    final primaryEarlyMin =
        reminderOffsets.isNotEmpty ? reminderOffsets.first : null;

    final reminderDate = _setReminder
        ? (primaryEarlyMin != null
            ? fullDueDate
                .subtract(Duration(minutes: primaryEarlyMin))
                .toIso8601String()
            : customReminder?.toIso8601String())
        : null;

    final isComp = _status == 'Completed';

    final task = TaskModel(
      id: widget.task?.id,
      title: _titleController.text.trim(),
      description: _descController.text.trim().isEmpty
          ? null
          : _descController.text.trim(),
      category: _category,
      priority: _priority,
      startDate: startStr,
      dueDate: fullDueDate.toIso8601String(),
      startTime: startTimeStr,
      dueTime: dueTimeStr,
      estimatedDurationMinutes: duration,
      repeatFrequency: _repeatFrequency,
      status: _status,
      tags: _tags,
      isCompleted: isComp,
      completedAt: isComp
          ? (widget.task?.completedAt ?? DateTime.now().toIso8601String())
          : null,
      reminderDateTime: reminderDate,
      earlyReminderMinutes: primaryEarlyMin,
      relatedSkillId: _relatedSkillId,
      relatedProjectId: _relatedProjectId,
      associatedRoadmap: _associatedRoadmap,
      reminderOffsetsMinutes: reminderOffsets,
      customReminderDateTime: customReminder,
      creationDate: widget.task?.creationDate,
    );

    if (widget.task == null) {
      DraftService.instance.clearDraft('add_task');
    }
    Navigator.of(context).pop(task);
  }
}
