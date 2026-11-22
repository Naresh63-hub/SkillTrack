class DailyGoal {
  final int? id;
  final String targetDate;
  final String goalText;
  final int targetMinutes;
  final int completedMinutes;
  final bool isCompleted;
  final int priority;

  DailyGoal({
    this.id,
    required this.targetDate,
    required this.goalText,
    this.targetMinutes = 0,
    this.completedMinutes = 0,
    this.isCompleted = false,
    this.priority = 1,
  });

  double get progressPercentage =>
      targetMinutes > 0 ? (completedMinutes / targetMinutes).clamp(0.0, 1.0) : (isCompleted ? 1.0 : 0.0);

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'target_date': targetDate,
      'goal_text': goalText,
      'target_minutes': targetMinutes,
      'completed_minutes': completedMinutes,
      'is_completed': isCompleted ? 1 : 0,
      'priority': priority,
    };
  }

  factory DailyGoal.fromMap(Map<String, dynamic> map) {
    return DailyGoal(
      id: map['id'] as int?,
      targetDate: map['target_date'] as String? ?? '',
      goalText: map['goal_text'] as String? ?? '',
      targetMinutes: map['target_minutes'] as int? ?? 0,
      completedMinutes: map['completed_minutes'] as int? ?? 0,
      isCompleted: (map['is_completed'] as int? ?? 0) == 1,
      priority: map['priority'] as int? ?? 1,
    );
  }

  DailyGoal copyWith({
    int? id,
    String? targetDate,
    String? goalText,
    int? targetMinutes,
    int? completedMinutes,
    bool? isCompleted,
    int? priority,
  }) {
    return DailyGoal(
      id: id ?? this.id,
      targetDate: targetDate ?? this.targetDate,
      goalText: goalText ?? this.goalText,
      targetMinutes: targetMinutes ?? this.targetMinutes,
      completedMinutes: completedMinutes ?? this.completedMinutes,
      isCompleted: isCompleted ?? this.isCompleted,
      priority: priority ?? this.priority,
    );
  }
}
