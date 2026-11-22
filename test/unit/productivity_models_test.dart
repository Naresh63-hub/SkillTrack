import 'package:flutter_test/flutter_test.dart';
import 'package:skilltrack/models/task_model.dart';
import 'package:skilltrack/models/focus_session.dart';
import 'package:skilltrack/models/daily_goal.dart';
import 'package:skilltrack/models/app_notification.dart';
import 'package:skilltrack/models/recurring_task.dart';

void main() {
  group('Productivity Models Serialization & Deserialization Tests', () {
    test('TaskModel new fields serialize and deserialize accurately', () {
      final task = TaskModel(
        id: 42,
        title: 'Study Operating Systems Memory Management',
        description: 'Paging, segmentation, and virtual memory algorithms.',
        category: 'College',
        priority: 'Urgent',
        creationDate: '2026-11-22',
        dueDate: '2026-11-23',
        startDate: '2026-11-22',
        startTime: '14:00',
        dueTime: '17:30',
        estimatedDurationMinutes: 90,
        repeatFrequency: 'Daily',
        status: 'In Progress',
        tags: ['os', 'exam', 'gate'],
        isCompleted: false,
        reminderDateTime: '2026-11-22 13:45',
        earlyReminderMinutes: 15,
        relatedSkillId: 3,
        relatedProjectId: 7,
      );

      final map = task.toMap();
      expect(map['title'], 'Study Operating Systems Memory Management');
      expect(map['priority'], 'Urgent');
      expect(map['start_date'], '2026-11-22');
      expect(map['start_time'], '14:00');
      expect(map['due_time'], '17:30');
      expect(map['estimated_duration_minutes'], 90);
      expect(map['repeat_frequency'], 'Daily');
      expect(map['status'], 'In Progress');
      expect(map['tags'], 'os,exam,gate');
      expect(map['related_skill_id'], 3);
      expect(map['related_project_id'], 7);

      final reconstructed = TaskModel.fromMap(map);
      expect(reconstructed.id, 42);
      expect(reconstructed.title, task.title);
      expect(reconstructed.priority, 'Urgent');
      expect(reconstructed.status, 'In Progress');
      expect(reconstructed.tags, ['os', 'exam', 'gate']);
      expect(reconstructed.isImportant, isTrue); // 'Urgent' counts as important
    });

    test('FocusSession serialization and properties', () {
      final session = FocusSession(
        id: 10,
        taskId: 42,
        taskTitle: 'LeetCode Dynamic Programming',
        durationMinutes: 50,
        startedAt: '2026-11-22T10:00:00Z',
        completedAt: '2026-11-22T10:50:00Z',
        sessionType: 'deep_focus',
        notes: 'Solved 2 DP problems on coin change',
      );

      final map = session.toMap();
      expect(map['task_id'], 42);
      expect(map['task_title'], 'LeetCode Dynamic Programming');
      expect(map['duration_minutes'], 50);
      expect(map['session_type'], 'deep_focus');
      expect(map['notes'], 'Solved 2 DP problems on coin change');

      final fromMap = FocusSession.fromMap(map);
      expect(fromMap.id, 10);
      expect(fromMap.taskTitle, 'LeetCode Dynamic Programming');
      expect(fromMap.durationMinutes, 50);
      expect(fromMap.sessionType, 'deep_focus');
    });

    test('DailyGoal serialization and progress calculations', () {
      final goal = DailyGoal(
        id: 5,
        targetDate: '2026-11-22',
        goalText: 'Complete 3 Placement Aptitude Sets',
        targetMinutes: 120,
        completedMinutes: 60,
        isCompleted: false,
        priority: 1,
      );

      expect(goal.progressPercentage, 0.5);

      final map = goal.toMap();
      expect(map['goal_text'], 'Complete 3 Placement Aptitude Sets');
      expect(map['target_minutes'], 120);
      expect(map['completed_minutes'], 60);

      final fromMap = DailyGoal.fromMap(map);
      expect(fromMap.id, 5);
      expect(fromMap.progressPercentage, 0.5);
      expect(fromMap.isCompleted, isFalse);
    });

    test('AppNotification serialization and unread status', () {
      final notif = AppNotification(
        id: 8,
        title: 'Assignment Deadline Approaching',
        message: 'Complete your Computer Networks assignment before 6:00 PM.',
        category: 'Assignments',
        payload: '{"taskId": 12}',
        createdAt: '2026-11-22T17:00:00Z',
        isRead: false,
      );

      final map = notif.toMap();
      expect(map['title'], 'Assignment Deadline Approaching');
      expect(map['category'], 'Assignments');
      expect(map['is_read'], 0);

      final fromMap = AppNotification.fromMap(map);
      expect(fromMap.id, 8);
      expect(fromMap.title, notif.title);
      expect(fromMap.isRead, isFalse);
    });

    test('RecurringTask serialization and duplicate-safe frequency logic', () {
      final recurring = RecurringTask(
        id: 3,
        title: 'Daily DSA Practice',
        description: 'Solve one LeetCode medium problem',
        category: 'DSA',
        priority: 'High',
        frequency: 'Daily',
        customIntervalDays: 1,
        startDate: '2026-11-01',
        dueTime: '21:00',
        lastGeneratedDate: '2026-11-21',
        isActive: true,
        tags: ['dsa', 'leetcode'],
      );

      final map = recurring.toMap();
      expect(map['title'], 'Daily DSA Practice');
      expect(map['frequency'], 'Daily');
      expect(map['is_active'], 1);
      expect(map['tags'], 'dsa,leetcode');

      final fromMap = RecurringTask.fromMap(map);
      expect(fromMap.id, 3);
      expect(fromMap.title, recurring.title);
      expect(fromMap.tags, ['dsa', 'leetcode']);
      expect(fromMap.isActive, isTrue);
    });
  });
}
