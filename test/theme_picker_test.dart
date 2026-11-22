import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skilltrack/core/theme/app_theme.dart';

void main() {
  testWidgets('Test TimePickerDialog with lightTheme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () {
              showTimePicker(
                context: context,
                initialTime: const TimeOfDay(hour: 18, minute: 0),
              );
            },
            child: const Text('Open Time Picker'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Time Picker'));
    await tester.pumpAndSettle();

    expect(find.byType(TimePickerDialog), findsOneWidget);

    final textWidgets = tester.widgetList<Text>(find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(Text),
    ));

    for (final tw in textWidgets) {
      debugPrint('Light TimePicker Text: "${tw.data}" style: ${tw.style?.color}');
    }
  });

  testWidgets('Test TimePickerDialog with darkTheme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () {
              showTimePicker(
                context: context,
                initialTime: const TimeOfDay(hour: 18, minute: 0),
              );
            },
            child: const Text('Open Time Picker'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Time Picker'));
    await tester.pumpAndSettle();

    expect(find.byType(TimePickerDialog), findsOneWidget);

    final textWidgets = tester.widgetList<Text>(find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(Text),
    ));

    for (final tw in textWidgets) {
      debugPrint('Dark TimePicker Text: "${tw.data}" style: ${tw.style?.color}');
    }
  });

  testWidgets('Test DatePickerDialog with lightTheme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () {
              showDatePicker(
                context: context,
                initialDate: DateTime(2026, 11, 22),
                firstDate: DateTime(2025),
                lastDate: DateTime(2027),
              );
            },
            child: const Text('Open Date Picker'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Date Picker'));
    await tester.pumpAndSettle();

    expect(find.byType(DatePickerDialog), findsOneWidget);

    final textWidgets = tester.widgetList<Text>(find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.byType(Text),
    ));

    for (final tw in textWidgets) {
      debugPrint('Light DatePicker Text: "${tw.data}" style: ${tw.style?.color}');
    }
  });

  testWidgets('Test DatePickerDialog with darkTheme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () {
              showDatePicker(
                context: context,
                initialDate: DateTime(2026, 11, 22),
                firstDate: DateTime(2025),
                lastDate: DateTime(2027),
              );
            },
            child: const Text('Open Date Picker'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Date Picker'));
    await tester.pumpAndSettle();

    expect(find.byType(DatePickerDialog), findsOneWidget);

    final textWidgets = tester.widgetList<Text>(find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.byType(Text),
    ));

    for (final tw in textWidgets) {
      debugPrint('Dark DatePicker Text: "${tw.data}" style: ${tw.style?.color}');
    }
  });
}
