import 'package:basalt/basalt.dart';
import 'package:clocked/data/backup.dart';
import 'package:clocked/data/models.dart';
import 'package:clocked/ui/duration_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('exact limit input', () {
    test('hours and minutes become a total', () {
      expect(parseHoursMinutes('0', '7'), 7);
      expect(parseHoursMinutes('1', '20'), 80);
      expect(parseHoursMinutes('', '45'), 45);
      expect(parseHoursMinutes('23', '59'), 24 * 60 - 1);
    });

    test('impossible values are refused', () {
      expect(parseHoursMinutes('0', '0'), isNull);
      expect(parseHoursMinutes('1', '60'), isNull);
      expect(parseHoursMinutes('24', '0'), isNull);
      expect(parseHoursMinutes('x', '5'), isNull);
    });

    testWidgets('the stepper moves by one and five minutes and stays in range', (tester) async {
      var value = 3;
      await tester.pumpWidget(MaterialApp(
        theme: basaltTheme(Brightness.light, BasaltAccent.sky),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => DurationStepper(minutes: value, dialogTitle: 'Limit', onChanged: (v) => setState(() => value = v)),
          ),
        ),
      ));
      expect(find.text('3m'), findsOneWidget);
      await tester.tap(find.text('+5'));
      await tester.pump();
      expect(value, 8);
      await tester.tap(find.text('−5'));
      await tester.pump();
      await tester.tap(find.text('−5'));
      await tester.pump();
      expect(value, 1, reason: 'never below one minute');
      await tester.tap(find.text('Tap to type an exact time'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'exact input opens as a centred dialog');
      await tester.enterText(find.widgetWithText(TextField, 'Hours'), '1');
      await tester.enterText(find.widgetWithText(TextField, 'Minutes'), '20');
      await tester.tap(find.text('Set'));
      await tester.pumpAndSettle();
      expect(value, 80);
    });
  });

  group('weekend limits', () {
    const limit = AppLimit(package: 'com.instagram.android', minutes: 45, weekendMinutes: 120);

    test('Saturday and Sunday use the weekend limit', () {
      expect(limit.minutesOn(DateTime(2026, 12, 4)), 45, reason: 'Friday');
      expect(limit.minutesOn(DateTime(2026, 12, 5)), 120, reason: 'Saturday');
      expect(limit.minutesOn(DateTime(2026, 12, 6)), 120, reason: 'Sunday');
      expect(limit.minutesOn(DateTime(2026, 12, 7)), 45, reason: 'Monday');
      expect(const AppLimit(package: 'a', minutes: 30).minutesOn(DateTime(2026, 12, 5)), 30);
    });

    test('copyWith keeps or clears the weekend limit', () {
      expect(limit.copyWith(enabled: false).weekendMinutes, 120);
      expect(limit.copyWith(clearWeekend: true).weekendMinutes, isNull);
    });

    test('weekend limits survive a backup', () {
      final data = BackupData(
        exportedAt: DateTime(2026, 12, 7),
        appVersion: '2.6.0',
        days: const [],
        limits: const [limit],
        focus: const [],
        apps: const {},
        settings: const BackupSettings(goalMinutes: 0, weeklySummary: false, themeMode: 'system', downtime: Downtime(days: {1, 2, 3, 4, 5})),
      );
      final back = ClockedBackup.decode(ClockedBackup.encode(data));
      expect(back.limits.single.weekendMinutes, 120);
      expect(back.settings.downtime.days, {1, 2, 3, 4, 5});
    });
  });

  group('downtime days', () {
    const weekdays = Downtime(enabled: true, start: 23 * 60, end: 7 * 60, days: {1, 2, 3, 4, 5});

    test('a weekday window covers its night and the next early morning', () {
      expect(weekdays.activeAt(DateTime(2026, 12, 4, 23, 30)), isTrue, reason: 'Friday night');
      expect(weekdays.activeAt(DateTime(2026, 12, 5, 6, 0)), isTrue, reason: 'early Saturday belongs to Friday');
      expect(weekdays.activeAt(DateTime(2026, 12, 5, 23, 30)), isFalse, reason: 'Saturday night is off');
      expect(weekdays.activeAt(DateTime(2026, 12, 7, 6, 0)), isFalse, reason: 'early Monday belongs to Sunday');
      expect(weekdays.activeAt(DateTime(2026, 12, 7, 12, 0)), isFalse, reason: 'outside the window');
    });

    test('labels and JSON', () {
      expect(weekdays.daysLabel, 'Weekdays');
      expect(const Downtime().daysLabel, 'Every day');
      expect(const Downtime(days: {6, 7}).daysLabel, 'Weekends');
      expect(const Downtime(days: {1, 3, 5}).daysLabel, 'Mon, Wed, Fri');
      expect(Downtime.fromJson(weekdays.toJson()).days, {1, 2, 3, 4, 5});
      expect(Downtime.fromJson(const {'enabled': true}).days, Downtime.allDays, reason: 'older settings mean every day');
    });
  });
}
