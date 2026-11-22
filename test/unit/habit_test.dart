import 'package:flutter_test/flutter_test.dart';
import 'package:skilltrack/models/habit.dart';

void main() {
  group('Habit Model Unit Tests', () {
    test('Habit serialization toMap and fromMap works correctly', () {
      final habit = Habit(
        id: 1,
        title: 'Daily Coding Practice',
        description: 'Solve at least 2 coding problems and commit to GitHub',
        category: 'Coding',
        colorHex: '#7C3AED',
        targetDaysPerWeek: 7,
        currentStreak: 5,
        longestStreak: 12,
        isCompletedToday: true,
        createdAt: '2026-11-22T10:00:00.000Z',
      );

      final map = habit.toMap();
      expect(map['title'], 'Daily Coding Practice');
      expect(map['category'], 'Coding');
      expect(map['target_days_per_week'], 7);
      expect(map['is_archived'], 0);

      final restored = Habit.fromMap(
        map,
        isCompletedToday: true,
        currentStreak: 5,
        longestStreak: 12,
      );
      expect(restored.id, 1);
      expect(restored.title, 'Daily Coding Practice');
      expect(restored.description, 'Solve at least 2 coding problems and commit to GitHub');
      expect(restored.category, 'Coding');
      expect(restored.targetDaysPerWeek, 7);
      expect(restored.currentStreak, 5);
      expect(restored.longestStreak, 12);
      expect(restored.isCompletedToday, isTrue);
    });

    test('Habit.copyWith correctly updates attributes while preserving others', () {
      final habit = Habit(
        id: 10,
        title: 'Morning DSA Review',
        category: 'DSA',
        colorHex: '#8B5CF6',
        currentStreak: 2,
        longestStreak: 4,
        isCompletedToday: false,
      );

      final updated = habit.copyWith(
        currentStreak: 3,
        longestStreak: 5,
        isCompletedToday: true,
      );

      expect(updated.id, 10);
      expect(updated.title, 'Morning DSA Review');
      expect(updated.category, 'DSA');
      expect(updated.currentStreak, 3);
      expect(updated.longestStreak, 5);
      expect(updated.isCompletedToday, isTrue);
    });

    test('HabitLog serialization toMap and fromMap works accurately', () {
      final log = HabitLog(
        id: 42,
        habitId: 7,
        completedDate: '2026-11-22',
        notes: 'Solved Two Sum & Valid Palindrome',
      );

      final map = log.toMap();
      expect(map['habit_id'], 7);
      expect(map['completed_date'], '2026-11-22');
      expect(map['notes'], 'Solved Two Sum & Valid Palindrome');

      final restored = HabitLog.fromMap(map);
      expect(restored.id, 42);
      expect(restored.habitId, 7);
      expect(restored.completedDate, '2026-11-22');
      expect(restored.notes, 'Solved Two Sum & Valid Palindrome');
    });
  });
}
