import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:skilltrack/core/theme/app_theme.dart';
import 'package:skilltrack/core/database/database_helper.dart';
import 'package:skilltrack/repositories/habit_repository.dart';
import 'package:skilltrack/features/habits/screens/habit_tracker_screen.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseHelper.instance.clearAllData();
    await HabitRepository().seedDefaultHabits();
  });

  group('HabitTrackerScreen Widget Tests', () {
    testWidgets('HabitTrackerScreen renders header, category filter chips, and add button',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const HabitTrackerScreen(),
        ),
      );

      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await tester.pump();

      expect(find.text('Habit Tracker'), findsOneWidget);
      expect(find.text('New Habit'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'All'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Coding'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'DSA'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Study'), findsOneWidget);
    });

    testWidgets('Tapping New Habit opens create habit dialog',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const HabitTrackerScreen(),
        ),
      );

      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await tester.pump();

      await tester.tap(find.text('New Habit'));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await tester.pump();

      expect(find.text('New Daily Habit'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Create Habit'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      expect(find.text('New Daily Habit'), findsNothing);
    });
  });
}
