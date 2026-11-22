class TaskModel {
  final int? id;
  final String title;
  final String? description;
  final String category;
  final String priority; // Low, Medium, High, Urgent
  final String creationDate;
  final String? startDate;
  final String dueDate;
  final String? startTime;
  final String? dueTime;
  final int estimatedDurationMinutes;
  final String repeatFrequency; // None, Daily, Weekly, Monthly, Custom
  final String status; // Not Started, In Progress, Completed, Cancelled
  final List<String> tags;
  final bool _isCompleted;
  final String? completedAt;
  final String? reminderDateTime;
  final int? earlyReminderMinutes;
  final int? relatedSkillId;
  final int? relatedProjectId;
  final String? associatedRoadmap;

  TaskModel({
    this.id,
    required this.title,
    this.description,
    required this.category,
    this.priority = 'Medium',
    String? creationDate,
    this.startDate,
    required this.dueDate,
    this.startTime,
    this.dueTime,
    this.estimatedDurationMinutes = 30,
    this.repeatFrequency = 'None',
    String? status,
    List<String>? tags,
    bool isCompleted = false,
    this.completedAt,
    this.reminderDateTime,
    this.earlyReminderMinutes,
    this.relatedSkillId,
    this.relatedProjectId,
    this.associatedRoadmap,
  })  : creationDate = creationDate ?? DateTime.now().toIso8601String(),
        status = status ?? (isCompleted ? 'Completed' : 'Not Started'),
        _isCompleted = isCompleted || (status == 'Completed'),
        tags = tags ?? const [];

  bool get isCompleted => _isCompleted || status == 'Completed';

  bool get isImportant => priority == 'High' || priority == 'Urgent';

  bool get isOverdue {
    if (isCompleted || status == 'Cancelled') return false;
    try {
      final due = DateTime.parse(dueDate);
      final now = DateTime.now();
      final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
      return due.isBefore(todayEnd) && !isToday;
    } catch (_) {
      return false;
    }
  }

  bool get isToday {
    try {
      final due = DateTime.parse(dueDate);
      final now = DateTime.now();
      return due.year == now.year &&
          due.month == now.month &&
          due.day == now.day;
    } catch (_) {
      return false;
    }
  }

  bool get isUpcoming {
    if (isCompleted || status == 'Cancelled') return false;
    try {
      final due = DateTime.parse(dueDate);
      final now = DateTime.now();
      final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
      return due.isAfter(todayEnd);
    } catch (_) {
      return false;
    }
  }

  /// Formatted string describing the early reminder (e.g. "15 mins early", "At due time")
  String? get earlyReminderLabel {
    if (earlyReminderMinutes == null && reminderDateTime == null) return null;
    final mins = earlyReminderMinutes ?? 0;
    if (mins == 0) return 'At due time';
    if (mins < 60) return '$mins mins early';
    if (mins == 60) return '1 hour early';
    if (mins < 1440) return '${mins ~/ 60} hours early';
    if (mins == 1440) return '1 day early';
    return '${mins ~/ 1440} days early';
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'description': description,
      'category': category,
      'priority': priority,
      'creation_date': creationDate,
      'start_date': startDate,
      'due_date': dueDate,
      'start_time': startTime,
      'due_time': dueTime,
      'estimated_duration_minutes': estimatedDurationMinutes,
      'repeat_frequency': repeatFrequency,
      'status': isCompleted ? 'Completed' : status,
      'tags': tags.join(','),
      'is_completed': isCompleted ? 1 : 0,
      'completed_at': completedAt,
      'reminder_date_time': reminderDateTime,
      'early_reminder_minutes': earlyReminderMinutes,
      'related_skill_id': relatedSkillId,
      'related_project_id': relatedProjectId,
      'associated_roadmap': associatedRoadmap,
    };
  }

  factory TaskModel.fromMap(Map<String, dynamic> map) {
    final rawTags = map['tags'] as String?;
    final tagList = rawTags != null && rawTags.isNotEmpty
        ? rawTags.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList()
        : <String>[];

    final isComp = (map['is_completed'] as int? ?? 0) == 1;
    final rawStatus = map['status'] as String?;
    final resolvedStatus = rawStatus ?? (isComp ? 'Completed' : 'Not Started');

    return TaskModel(
      id: map['id'] as int?,
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      category: map['category'] as String? ?? 'General',
      priority: map['priority'] as String? ?? 'Medium',
      creationDate: map['creation_date'] as String?,
      startDate: map['start_date'] as String?,
      dueDate: map['due_date'] as String? ?? DateTime.now().toIso8601String(),
      startTime: map['start_time'] as String?,
      dueTime: map['due_time'] as String?,
      estimatedDurationMinutes:
          map['estimated_duration_minutes'] as int? ?? 30,
      repeatFrequency: map['repeat_frequency'] as String? ?? 'None',
      status: resolvedStatus,
      tags: tagList,
      isCompleted: isComp || resolvedStatus == 'Completed',
      completedAt: map['completed_at'] as String?,
      reminderDateTime: map['reminder_date_time'] as String?,
      earlyReminderMinutes: map['early_reminder_minutes'] as int?,
      relatedSkillId: map['related_skill_id'] as int?,
      relatedProjectId: map['related_project_id'] as int?,
      associatedRoadmap: map['associated_roadmap'] as String?,
    );
  }

  TaskModel copyWith({
    int? id,
    String? title,
    String? description,
    String? category,
    String? priority,
    String? creationDate,
    String? startDate,
    String? dueDate,
    String? startTime,
    String? dueTime,
    int? estimatedDurationMinutes,
    String? repeatFrequency,
    String? status,
    List<String>? tags,
    bool? isCompleted,
    String? completedAt,
    String? reminderDateTime,
    int? earlyReminderMinutes,
    int? relatedSkillId,
    int? relatedProjectId,
    String? associatedRoadmap,
  }) {
    final newCompleted = isCompleted ?? (status != null ? status == 'Completed' : this.isCompleted);
    final newStatus = status ?? (isCompleted != null ? (isCompleted ? 'Completed' : 'In Progress') : this.status);

    return TaskModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      creationDate: creationDate ?? this.creationDate,
      startDate: startDate ?? this.startDate,
      dueDate: dueDate ?? this.dueDate,
      startTime: startTime ?? this.startTime,
      dueTime: dueTime ?? this.dueTime,
      estimatedDurationMinutes:
          estimatedDurationMinutes ?? this.estimatedDurationMinutes,
      repeatFrequency: repeatFrequency ?? this.repeatFrequency,
      status: newStatus,
      tags: tags ?? this.tags,
      isCompleted: newCompleted,
      completedAt: completedAt ?? this.completedAt,
      reminderDateTime: reminderDateTime ?? this.reminderDateTime,
      earlyReminderMinutes: earlyReminderMinutes ?? this.earlyReminderMinutes,
      relatedSkillId: relatedSkillId ?? this.relatedSkillId,
      relatedProjectId: relatedProjectId ?? this.relatedProjectId,
      associatedRoadmap: associatedRoadmap ?? this.associatedRoadmap,
    );
  }
}
