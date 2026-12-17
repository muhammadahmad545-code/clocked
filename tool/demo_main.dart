// Clocked with made-up apps and usage, for README screenshots (scripts/screenshots.sh).
// The released app starts at lib/main.dart, so nothing here is part of it.
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:basalt/basalt.dart';
import 'package:clocked/app.dart';
import 'package:clocked/core/format.dart';
import 'package:clocked/data/db.dart';
import 'package:clocked/data/models.dart';
import 'package:clocked/data/native.dart';
import 'package:clocked/data/prefs.dart';
import 'package:clocked/data/repo.dart';
import 'package:clocked/state.dart';
import 'package:clocked/ui/app_detail.dart';
import 'package:clocked/ui/focus.dart';
import 'package:clocked/ui/limits.dart';
import 'package:clocked/ui/shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef _App = ({String name, int category, IconData icon, int color, int weight, int minutes});

/// Invented apps: no real product, name or logo.
const _apps = <String, _App>{
  'org.demo.chatter': (name: 'Chatter', category: 4, icon: Icons.forum_rounded, color: 0xFF16A34A, weight: 9, minutes: 5),
  'org.demo.clips': (name: 'Clips', category: 2, icon: Icons.play_arrow_rounded, color: 0xFFDC2626, weight: 4, minutes: 14),
  'org.demo.webbrowser': (name: 'Browser', category: -1, icon: Icons.public_rounded, color: 0xFF2563EB, weight: 6, minutes: 7),
  'org.demo.podcasts': (name: 'Podcasts', category: 1, icon: Icons.podcasts_rounded, color: 0xFF9333EA, weight: 2, minutes: 12),
  'org.demo.chess': (name: 'Chess', category: 0, icon: Icons.extension_rounded, color: 0xFFB45309, weight: 2, minutes: 11),
  'org.demo.mail': (name: 'Mail', category: -1, icon: Icons.mail_rounded, color: 0xFF0891B2, weight: 4, minutes: 4),
  'org.demo.maps': (name: 'City Maps', category: 6, icon: Icons.near_me_rounded, color: 0xFF0D9488, weight: 1, minutes: 8),
  'org.demo.camera': (name: 'Camera', category: 3, icon: Icons.photo_camera_rounded, color: 0xFF475569, weight: 1, minutes: 2),
  'org.demo.news': (name: 'Daily News', category: 5, icon: Icons.newspaper_rounded, color: 0xFFEA580C, weight: 2, minutes: 6),
  'org.demo.notes': (name: 'Notes', category: 7, icon: Icons.edit_note_rounded, color: 0xFFCA8A04, weight: 2, minutes: 3),
};

/// Answers for the Kotlin side, so the demo needs no usage access and shows only the invented apps.
class _DemoNative extends NativeApi {
  const _DemoNative();

  @override
  Future<bool> hasUsageAccess() async => true;
  @override
  Future<bool> notificationsEnabled() async => true;
  @override
  Future<bool> canDrawOverlays() async => true;
  @override
  Future<List<UsageEvent>> events(DateTime start, DateTime end) async => const [];
  @override
  Future<Set<String>> excludedPackages() async => const {};
  @override
  Future<NativeFocusState> focusState() async => const NativeFocusState(available: false);
  @override
  Future<void> updateWidget(Map<String, Object?> data) async {}
  @override
  Future<void> checkLimits() async {}
  @override
  Future<void> syncDowntime(Map<String, Object?> config) async {}
  @override
  Future<void> weeklySummary({required bool enabled, required Map<String, int> weeks}) async {}
  @override
  Future<void> syncLimits(List<({String package, String name, int minutes, int? weekendMinutes})> limits, {required bool overlay}) async {}

  @override
  Future<Uint8List?> icon(String package, {int size = 96}) async {
    final app = _apps[package];
    if (app == null) return null;
    final s = size * 2.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, s, s), Radius.circular(s * 0.26)), Paint()..color = Color(app.color));
    final glyph = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(app.icon.codePoint),
        style: TextStyle(fontFamily: app.icon.fontFamily, fontSize: s * 0.58, color: Colors.white),
      ),
    )..layout();
    glyph.paint(canvas, Offset((s - glyph.width) / 2, (s - glyph.height) / 2));
    final image = await recorder.endRecording().toImage(s.toInt(), s.toInt());
    return (await image.toByteData(format: ui.ImageByteFormat.png))?.buffer.asUint8List();
  }
}

/// The screen to open comes from `adb shell am start … --es route <name>`; `<name>-dark` uses the dark theme.
Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final route = binding.platformDispatcher.defaultRouteName.replaceAll('/', '');
  final dark = route.endsWith('-dark');
  final screen = dark ? route.substring(0, route.length - 5) : route;

  final prefs = await Prefs.load();
  prefs
    ..onboarded = true
    ..themeMode = dark ? ThemeMode.dark : ThemeMode.light
    ..goalMinutes = 180
    ..limitOverlay = true
    ..downtime = const Downtime(enabled: true, start: 23 * 60, end: 7 * 60, apps: {'org.demo.clips': 'Clips', 'org.demo.chatter': 'Chatter'});
  await BasaltAppearanceController.load();
  final db = await AppDb.open();
  await _seed(db);
  final repo = UsageRepo(db: db, prefs: prefs, native: const _DemoNative());
  runApp(ProviderScope(overrides: [repoProvider.overrideWithValue(repo)], child: const ClockedApp()));

  // The tab bar starts on Today, so switch only once it is on screen.
  final shell = await _waitForShell();
  if (!shell.mounted) return;
  Widget? page;
  switch (screen) {
    case 'apps':
      tabController.index = 1;
    case 'insights':
      tabController.index = 2;
    case 'limits':
      page = const LimitsScreen();
    case 'focus':
      page = const FocusScreen();
    case 'app':
      page = const AppDetailScreen(package: 'org.demo.chatter');
  }
  final open = page;
  if (open != null) unawaited(Navigator.of(shell).push(MaterialPageRoute<void>(builder: (_) => open)));
}

Future<BuildContext> _waitForShell() async {
  while (true) {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    BuildContext? found;
    void visit(Element e) {
      if (found != null) return;
      if (e.widget is HomeShell) {
        found = e;
      } else {
        e.visitChildren(visit);
      }
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
    final shell = found;
    if (shell != null) return shell;
  }
}

/// Thirty days of use, the same on every run.
Future<void> _seed(AppDb db) async {
  await db.clearHistory();
  final now = DateTime.now();
  final today = startOfDay(now);
  final pool = [for (final e in _apps.entries) for (var i = 0; i < e.value.weight; i++) e.key];

  final days = <({String day, int unlocks, List<Session> sessions})>[];
  for (var back = 29; back >= 0; back--) {
    final day = addDays(today, -back);
    final random = Random(400 + back);
    final weekend = isWeekend(day);
    final sleep = day.add(const Duration(hours: 23, minutes: 15));
    final until = now.isBefore(sleep) ? now : sleep;
    final sessions = <Session>[];
    var at = day.add(Duration(hours: weekend ? 8 : 7, minutes: random.nextInt(30)));
    while (true) {
      final package = pool[random.nextInt(pool.length)];
      final typical = _apps[package]!.minutes * 60;
      final end = at.add(Duration(seconds: typical ~/ 2 + random.nextInt(typical)));
      if (!end.isBefore(until)) break;
      sessions.add(Session(package, at, end));
      at = end.add(Duration(minutes: 8 + random.nextInt(weekend ? 45 : 60), seconds: random.nextInt(60)));
    }
    days.add((day: dayKey(day), unlocks: sessions.length * 2 + random.nextInt(9), sessions: sessions));
  }

  ({int start, int plannedEnd, int end, String status, int distractionMs, String? top}) focus(int back, int hour, int planned, int actual, int away, String? top) {
    final start = addDays(today, -back).add(Duration(hours: hour, minutes: 5));
    return (
      start: start.millisecondsSinceEpoch,
      plannedEnd: start.add(Duration(minutes: planned)).millisecondsSinceEpoch,
      end: start.add(Duration(minutes: actual)).millisecondsSinceEpoch,
      status: planned == actual ? 'completed' : 'stopped',
      distractionMs: away * 60000,
      top: top,
    );
  }

  await db.insertRestored(
    days: days,
    limits: const [
      AppLimit(package: 'org.demo.chatter', minutes: 45, weekendMinutes: 90),
      AppLimit(package: 'org.demo.clips', minutes: 60),
      AppLimit(package: 'org.demo.chess', minutes: 30),
    ],
    focus: [
      focus(0, 10, 45, 45, 0, null),
      focus(1, 15, 25, 25, 1, 'Mail'),
      focus(2, 11, 60, 38, 6, 'Chatter'),
      focus(4, 16, 25, 25, 0, null),
      focus(5, 9, 90, 90, 3, 'Browser'),
    ],
    apps: {for (final e in _apps.entries) e.key: (name: e.value.name, category: e.value.category, system: false)},
  );
}
