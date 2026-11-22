class RecurringTask {
  final int? id;
  final String title;
  final String? description;
  final String category;
  final String priority;
  final String frequency; // Daily, Weekly, Monthly, Custom
  final int customIntervalDays;
  final String startDate;
  final String? dueTime;
  final String? lastGeneratedDate;
  final bool isActive;
  final List<String> tags;

  RecurringTask({
    this.id,
    required this.title,
    this.description,
    required this.category,
    this.priority = 'Medium',
    required this.frequency,
    this.customIntervalDays = 1,
    required this.startDate,
    this.dueTime,
    this.lastGeneratedDate,
    this.isActive = true,
    List<String>? tags,
  }) : tags = tags ?? const [];

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'description': description,
      'category': category,
      'priority': priority,
      'frequency': frequency,
      'custom_interval_days': customIntervalDays,
      'start_date': startDate,
      'due_time': dueTime,
      'last_generated_date': lastGeneratedDate,
      'is_active': isActive ? 1 : 0,
      'tags': tags.join(','),
    };
  }

  factory RecurringTask.fromMap(Map<String, dynamic> map) {
    final rawTags = map['tags'] as String?;
    final tagList = rawTags != null && rawTags.isNotEmpty
        ? rawTags.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList()
        : <String>[];

    return RecurringTask(
      id: map['id'] as int?,
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      category: map['category'] as String? ?? 'College',
      priority: map['priority'] as String? ?? 'Medium',
      frequency: map['frequency'] as String? ?? 'Daily',
      customIntervalDays: map['custom_interval_days'] as int? ?? 1,
      startDate: map['start_date'] as String? ?? DateTime.now().toIso8601String().split('T').first,
      dueTime: map['due_time'] as String?,
      lastGeneratedDate: map['last_generated_date'] as String?,
      isActive: (map['is_active'] as int? ?? 1) == 1,
      tags: tagList,
    );
  }
}
