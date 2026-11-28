import 'package:flutter_test/flutter_test.dart';
import 'package:skilltrack/models/recurring_task.dart';
import 'package:skilltrack/repositories/recurring_task_repository.dart';

void main() {
  test('buildTaskForDate combines recurring dueTime into dueDate', () {
    final rt = RecurringTask(
      title: 'Daily coding practice',
      category: 'Coding Practice',
      frequency: 'Daily',
      startDate: '2026-11-28',
      dueTime: '7:30 PM',
    );

    final task = RecurringTaskRepository().buildTaskForDate(
      rt,
      DateTime(2026, 11, 28),
    );

    expect(task.dueDateTime, DateTime(2026, 11, 28, 19, 30));
    expect(task.dueTime, '19:30');
    expect(task.repeatFrequency, 'Daily');
  });
}
