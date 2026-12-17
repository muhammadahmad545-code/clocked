import 'package:basalt/basalt.dart';
import 'package:clocked/core/format.dart';
import 'package:clocked/data/db.dart';
import 'package:clocked/data/models.dart';
import 'package:clocked/data/repo.dart';
import 'package:clocked/reports/report.dart';
import 'package:clocked/ui/duration_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _app = 'com.example.chat';

Session _session(DateTime start, int minutes) => Session(_app, start, start.add(Duration(minutes: minutes)));

void main() {
  group('history when Android no longer has the first hours', () {
    late AppDb db;

    setUp(() async {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
      db = await AppDb.open();
      await db.clearHistory();
    });

    final day = DateTime(2026, 11, 3);

    test('what was stored before the first record stays', () async {
      await db.replaceSessionsFrom(day, [_session(DateTime(2026, 11, 3, 8), 20), _session(DateTime(2026, 11, 3, 14), 10)], {'2026-11-03': 30});
      // Ten days later Android only knows this day from 13:00 on.
      await db.replaceSessionsFrom(
        day,
        [_session(DateTime(2026, 11, 3, 14), 10), _session(DateTime(2026, 11, 3, 20), 5)],
        {'2026-11-03': 12, '2026-11-04': 7},
        recordsFrom: DateTime(2026, 11, 3, 13),
      );
      final sessions = await db.sessions(day, nextDay(day));
      expect([for (final s in sessions) s.start.hour], [8, 14, 20], reason: 'the morning stays, the afternoon is not doubled');
      final unlocks = await db.unlocks(day, addDays(day, 2));
      expect(unlocks, {'2026-11-03': 30, '2026-11-04': 7});
    });

    test('a normal sync still replaces the whole day', () async {
      await db.replaceSessionsFrom(day, [_session(DateTime(2026, 11, 3, 8), 20)], {'2026-11-03': 3});
      await db.replaceSessionsFrom(day, [_session(DateTime(2026, 11, 3, 8), 25)], {'2026-11-03': 4}, recordsFrom: DateTime(2026, 11, 2, 22));
      final sessions = await db.sessions(day, nextDay(day));
      expect(sessions.single.duration, const Duration(minutes: 25));
      expect(await db.unlocks(day, nextDay(day)), {'2026-11-03': 4});
    });
  });

  test('averages only count days with data', () {
    final range = RangeUsage(
      from: DateTime(2026, 11, 2),
      to: DateTime(2026, 11, 9),
      sessions: [_session(DateTime(2026, 11, 2, 9), 60), _session(DateTime(2026, 11, 7, 9), 120)],
      unlocks: const {'2026-11-08': 3},
      focus: const [],
      firstDay: DateTime(2026, 10, 1),
    );
    expect(range.trackedDays, 3, reason: 'two days with use and one with only unlocks');
    expect(range.dailyAverage, const Duration(minutes: 60));
  });

  group('reports', () {
    UsageReport report(String name) => buildReport(
          title: 'Test',
          range: RangeUsage(
            from: DateTime(2026, 11, 2),
            to: DateTime(2026, 11, 3),
            sessions: [_session(DateTime(2026, 11, 2, 9), 60)],
            unlocks: const {},
            focus: const [],
            firstDay: DateTime(2026, 11, 2),
          ),
          apps: {_app: AppInfo(package: _app, name: name)},
        );

    test('an app name never runs as a spreadsheet formula', () {
      expect(reportCsv(report('=HYPERLINK("http://x","y")')), contains('"\'=HYPERLINK('));
      expect(reportCsv(report('Chat')), contains('\nChat,$_app,'));
    });

    test('a name the PDF font lacks falls back to the package', () {
      expect(pdfName(report('پیغام').apps.single), _app);
      expect(pdfName(report('Café').apps.single), 'Café');
    });

    test('hundreds of apps fit in the PDF', () async {
      final many = RangeUsage(
        from: DateTime(2026, 11, 2),
        to: DateTime(2026, 11, 3),
        sessions: [
          for (var i = 0; i < 300; i++) Session('com.example.app$i', DateTime(2026, 11, 2, 9), DateTime(2026, 11, 2, 9, 1)),
        ],
        unlocks: const {},
        focus: const [],
        firstDay: DateTime(2026, 11, 2),
      );
      expect((await reportPdf(buildReport(title: 'Test', range: many, apps: const {}))).length, greaterThan(1000));
    });
  });

  test('times follow the 24-hour setting', () {
    addTearDown(() => use24HourClock = false);
    use24HourClock = true;
    expect(fmtTime(DateTime(2026, 11, 2, 21, 5)), '21:05');
    use24HourClock = false;
    expect(fmtTime(DateTime(2026, 11, 2, 21, 5)), contains('9:05'));
  });

  testWidgets('typing in the exact-time dialog replaces the old number', (tester) async {
    int? result;
    await tester.pumpWidget(MaterialApp(
      theme: basaltTheme(Brightness.light, BasaltAccent.sky),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(onPressed: () async => result = await showDurationInput(context, title: 'Limit', initial: 85), child: const Text('Open')),
        ),
      ),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    final minutes = tester.widget<TextField>(find.widgetWithText(TextField, 'Minutes')).controller!;
    expect(minutes.text, '25');
    expect(minutes.selection, const TextSelection(baseOffset: 0, extentOffset: 2));
    await tester.tap(find.text('Set'));
    await tester.pumpAndSettle();
    expect(result, 85);
  });
}
