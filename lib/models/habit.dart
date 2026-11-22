class Habit {
  final int? id;
  final String title;
  final String? description;
  final String category;
  final String frequency; // 'daily', 'weekdays', 'custom'
  final int targetDaysPerWeek;
  final String colorHex;
  final String iconName;
  final String createdAt;
  final bool isArchived;
  final bool isCompletedToday;
  final int currentStreak;
  final int longestStreak;
  final List<String> recentCompletedDates;

  Habit({
    this.id,
    required this.title,
    this.description,
    this.category = 'General',
    this.frequency = 'daily',
    this.targetDaysPerWeek = 7,
    this.colorHex = '#7C3AED',
    this.iconName = 'check_circle',
    String? createdAt,
    this.isArchived = false,
    this.isCompletedToday = false,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.recentCompletedDates = const [],
  }) : createdAt = createdAt ?? DateTime.now().toIso8601String();

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'description': description,
      'category': category,
      'frequency': frequency,
      'target_days_per_week': targetDaysPerWeek,
      'color_hex': colorHex,
      'icon_name': iconName,
      'created_at': createdAt,
      'is_archived': isArchived ? 1 : 0,
    };
  }

  factory Habit.fromMap(Map<String, dynamic> map, {
    bool isCompletedToday = false,
    int currentStreak = 0,
    int longestStreak = 0,
    List<String> recentCompletedDates = const [],
  }) {
    return Habit(
      id: map['id'] as int?,
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      category: map['category'] as String? ?? 'General',
      frequency: map['frequency'] as String? ?? 'daily',
      targetDaysPerWeek: map['target_days_per_week'] as int? ?? 7,
      colorHex: map['color_hex'] as String? ?? '#7C3AED',
      iconName: map['icon_name'] as String? ?? 'check_circle',
      createdAt: map['created_at'] as String? ?? DateTime.now().toIso8601String(),
      isArchived: (map['is_archived'] as int? ?? 0) == 1,
      isCompletedToday: isCompletedToday,
      currentStreak: currentStreak,
      longestStreak: longestStreak,
      recentCompletedDates: recentCompletedDates,
    );
  }

  Habit copyWith({
    int? id,
    String? title,
    String? description,
    String? category,
    String? frequency,
    int? targetDaysPerWeek,
    String? colorHex,
    String? iconName,
    String? createdAt,
    bool? isArchived,
    bool? isCompletedToday,
    int? currentStreak,
    int? longestStreak,
    List<String>? recentCompletedDates,
  }) {
    return Habit(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      frequency: frequency ?? this.frequency,
      targetDaysPerWeek: targetDaysPerWeek ?? this.targetDaysPerWeek,
      colorHex: colorHex ?? this.colorHex,
      iconName: iconName ?? this.iconName,
      createdAt: createdAt ?? this.createdAt,
      isArchived: isArchived ?? this.isArchived,
      isCompletedToday: isCompletedToday ?? this.isCompletedToday,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      recentCompletedDates: recentCompletedDates ?? this.recentCompletedDates,
    );
  }
}

class HabitLog {
  final int? id;
  final int habitId;
  final String completedDate; // YYYY-MM-DD
  final String completedAt; // ISO-8601
  final String? notes;

  HabitLog({
    this.id,
    required this.habitId,
    required this.completedDate,
    String? completedAt,
    this.notes,
  }) : completedAt = completedAt ?? DateTime.now().toIso8601String();

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'habit_id': habitId,
      'completed_date': completedDate,
      'completed_at': completedAt,
      'notes': notes,
    };
  }

  factory HabitLog.fromMap(Map<String, dynamic> map) {
    return HabitLog(
      id: map['id'] as int?,
      habitId: map['habit_id'] as int? ?? 0,
      completedDate: map['completed_date'] as String? ?? '',
      completedAt: map['completed_at'] as String? ?? '',
      notes: map['notes'] as String?,
    );
  }
}
