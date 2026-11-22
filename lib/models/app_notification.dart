class AppNotification {
  final int? id;
  final String title;
  final String message;
  final String category;
  final String? payload;
  final String createdAt;
  final bool isRead;

  AppNotification({
    this.id,
    required this.title,
    required this.message,
    required this.category,
    this.payload,
    String? createdAt,
    this.isRead = false,
  }) : createdAt = createdAt ?? DateTime.now().toIso8601String();

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'title': title,
      'message': message,
      'category': category,
      'payload': payload,
      'created_at': createdAt,
      'is_read': isRead ? 1 : 0,
    };
  }

  factory AppNotification.fromMap(Map<String, dynamic> map) {
    return AppNotification(
      id: map['id'] as int?,
      title: map['title'] as String? ?? '',
      message: map['message'] as String? ?? '',
      category: map['category'] as String? ?? 'General',
      payload: map['payload'] as String?,
      createdAt: map['created_at'] as String? ?? DateTime.now().toIso8601String(),
      isRead: (map['is_read'] as int? ?? 0) == 1,
    );
  }

  AppNotification copyWith({
    int? id,
    String? title,
    String? message,
    String? category,
    String? payload,
    String? createdAt,
    bool? isRead,
  }) {
    return AppNotification(
      id: id ?? this.id,
      title: title ?? this.title,
      message: message ?? this.message,
      category: category ?? this.category,
      payload: payload ?? this.payload,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
    );
  }
}
