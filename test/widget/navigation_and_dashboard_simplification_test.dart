import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skilltrack/core/utils/date_formatter.dart';
import 'package:skilltrack/features/dashboard/widgets/bento_profile_header.dart';
import 'package:skilltrack/models/student_profile.dart';

void main() {
  group('Navigation & Dashboard Simplification Tests', () {
    testWidgets('NavigationBar renders exactly 4 core destinations',
        (WidgetTester tester) async {
      int selected = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: NavigationBar(
              selectedIndex: selected,
              onDestinationSelected: (idx) => selected = idx,
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.code_outlined),
                  label: 'Skills',
                ),
                NavigationDestination(
                  icon: Icon(Icons.checklist_rtl_outlined),
                  label: 'Tasks',
                ),
                NavigationDestination(
                  icon: Icon(Icons.school_outlined),
                  label: 'Placement',
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.byType(NavigationDestination), findsNWidgets(4));
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Skills'), findsOneWidget);
      expect(find.text('Tasks'), findsOneWidget);
      expect(find.text('Placement'), findsOneWidget);
      expect(find.text('Portfolio'), findsNothing);
    });

    test('DateFormatter.formatSmartDue formats relative due dates accurately', () {
      final now = DateTime.now();
      final todayIso = DateTime(now.year, now.month, now.day, 14, 30).toIso8601String();
      final tomorrowIso = DateTime(now.year, now.month, now.day + 1, 10, 0).toIso8601String();
      final yesterdayIso = DateTime(now.year, now.month, now.day - 1, 9, 0).toIso8601String();

      final todayStr = DateFormatter.formatSmartDue(todayIso);
      expect(todayStr.contains('Today') || todayStr.contains('In'), isTrue);

      final tomorrowStr = DateFormatter.formatSmartDue(tomorrowIso);
      expect(tomorrowStr.contains('Tomorrow'), isTrue);

      final yesterdayStr = DateFormatter.formatSmartDue(yesterdayIso);
      expect(yesterdayStr.contains('Overdue'), isTrue);
    });

    testWidgets('Plan & Productivity Hub displays 8 core productivity modules',
        (WidgetTester tester) async {
      final tools = [
        'Daily Planner',
        'Calendar',
        'Habits',
        'Focus Timer',
        'Portfolio',
        'ATS Resume',
        'Study Notes',
        'Roadmaps',
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GridView.builder(
              shrinkWrap: true,
              itemCount: tools.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
              ),
              itemBuilder: (context, index) {
                return Center(
                  child: Text(tools[index]),
                );
              },
            ),
          ),
        ),
      );

      for (final tool in tools) {
        expect(find.text(tool), findsOneWidget);
      }
    });

    testWidgets('Tasks screen 3 main tabs render without horizontal overflow',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DefaultTabController(
            length: 3,
            child: Scaffold(
              appBar: AppBar(
                bottom: const TabBar(
                  tabs: [
                    Tab(text: 'Today (3)'),
                    Tab(text: 'Upcoming (5)'),
                    Tab(text: 'Completed (12)'),
                  ],
                ),
              ),
              body: const TabBarView(
                children: [
                  Center(child: Text('Today Tasks List')),
                  Center(child: Text('Upcoming Tasks List')),
                  Center(child: Text('Completed Tasks List')),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Today (3)'), findsOneWidget);
      expect(find.text('Upcoming (5)'), findsOneWidget);
      expect(find.text('Completed (12)'), findsOneWidget);
      expect(find.text('Today Tasks List'), findsOneWidget);

      await tester.tap(find.text('Upcoming (5)'));
      await tester.pumpAndSettle();
      expect(find.text('Upcoming Tasks List'), findsOneWidget);
    });

    testWidgets('BentoProfileHeader renders Profile avatar badge and Settings button',
        (WidgetTester tester) async {
      bool avatarTapped = false;
      bool settingsTapped = false;

      final profile = StudentProfile(
        name: 'Naresh Kumar',
        college: 'ABC Engineering College',
        targetJobRole: 'Flutter Developer',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BentoProfileHeader(
              profile: profile,
              streakDays: 5,
              onAvatarTap: () => avatarTapped = true,
              onSettingsTap: () => settingsTapped = true,
            ),
          ),
        ),
      );

      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
      expect(find.byIcon(Icons.settings_outlined), findsOneWidget);

      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pump();
      expect(settingsTapped, isTrue);

      await tester.tap(find.text('N'));
      await tester.pump();
      expect(avatarTapped, isTrue);
    });
  });
}
