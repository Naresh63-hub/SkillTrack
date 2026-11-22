class FocusSession {
  final int? id;
  final int? taskId;
  final String? taskTitle;
  final int durationMinutes;
  final String startedAt;
  final String completedAt;
  final String sessionType; // 'focus', 'short_break', 'long_break'
  final String? notes;

  FocusSession({
    this.id,
    this.taskId,
    this.taskTitle,
    required this.durationMinutes,
    required this.startedAt,
    required this.completedAt,
    this.sessionType = 'focus',
    this.notes,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'task_id': taskId,
      'task_title': taskTitle,
      'duration_minutes': durationMinutes,
      'started_at': startedAt,
      'completed_at': completedAt,
      'session_type': sessionType,
      'notes': notes,
    };
  }

  factory FocusSession.fromMap(Map<String, dynamic> map) {
    return FocusSession(
      id: map['id'] as int?,
      taskId: map['task_id'] as int?,
      taskTitle: map['task_title'] as String?,
      durationMinutes: map['duration_minutes'] as int? ?? 25,
      startedAt: map['started_at'] as String? ?? DateTime.now().toIso8601String(),
      completedAt: map['completed_at'] as String? ?? DateTime.now().toIso8601String(),
      sessionType: map['session_type'] as String? ?? 'focus',
      notes: map['notes'] as String?,
    );
  }
}
