import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:skilltrack/app.dart';
import 'package:skilltrack/core/database/database_helper.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'last_active_tab_index': 0});
    await DatabaseHelper.instance.clearAllData();
  });

  testWidgets('Tapping Placement tab opens Placement Preparation screen',
      (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(700, 960));

    await tester.pumpWidget(
      const MaterialApp(
        home: MainNavigationShell(initialIndex: 0),
      ),
    );

    await tester.pump();
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 250)));
    await tester.pump();

    expect(find.text('Placement'), findsOneWidget);
    await tester.tap(find.text('Placement'));
    await tester.pump();
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 250)));
    await tester.pump();

    expect(find.text('Placement Preparation'), findsOneWidget);

    // Flush sqflite lock-warning timers created inside FakeAsync
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 11));
  });
}
