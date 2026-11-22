import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:skilltrack/core/theme/app_theme.dart';
import 'package:skilltrack/core/database/database_helper.dart';
import 'package:skilltrack/features/focus/screens/pomodoro_timer_screen.dart';
import 'package:skilltrack/features/notifications/screens/notification_center_screen.dart';
import 'package:skilltrack/features/calendar/screens/interactive_calendar_screen.dart';
import 'package:skilltrack/features/planner/screens/smart_daily_planner_screen.dart';
import 'package:skilltrack/features/analytics/screens/productivity_analytics_screen.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    await DatabaseHelper.instance.clearAllData();
  });

  group('Productivity Screens Widget Tests', () {
    testWidgets('PomodoroTimerScreen renders timer clock and preset chips',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const PomodoroTimerScreen(),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Pomodoro Focus Timer'), findsOneWidget);
      expect(find.text('25m Focus'), findsOneWidget);
      expect(find.text('50m Deep'), findsOneWidget);
      expect(find.text('5m Break'), findsOneWidget);
      expect(find.text('10m Break'), findsOneWidget);
      expect(find.text('Start Focus'), findsOneWidget);
    });

    testWidgets('NotificationCenterScreen renders category filters and action buttons',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const NotificationCenterScreen(),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Notification Center'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Assignment deadlines'), findsOneWidget);
      expect(find.text('Examination reminders'), findsOneWidget);
    });

    testWidgets('InteractiveCalendarScreen renders view modes and month headers',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const InteractiveCalendarScreen(),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Interactive Planner'), findsOneWidget);
      expect(find.text('Day'), findsOneWidget);
      expect(find.text('Week'), findsOneWidget);
      expect(find.text('Month'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });

    testWidgets('SmartDailyPlannerScreen renders header and title',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const SmartDailyPlannerScreen(),
        ),
      );

      await tester.pump();

      expect(find.text('Smart Daily Planner'), findsOneWidget);
      expect(find.byIcon(Icons.timer_outlined), findsOneWidget);
    });

    testWidgets('ProductivityAnalyticsScreen renders header and title',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ProductivityAnalyticsScreen(),
        ),
      );

      await tester.pump();

      expect(find.text('Productivity Analytics'), findsOneWidget);
      expect(find.byType(Scaffold), findsOneWidget);
    });
  });
}
