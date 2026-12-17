import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/format.dart';
import 'models.dart';

/// Local SQLite store. Android only keeps about a week of usage events, so this is the long-term history.
class AppDb {
  AppDb._(this._db);

  final Database _db;

  static Future<AppDb> open() async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'apppulse.db'),
      version: 2,
      onUpgrade: (db, from, to) async {
        // 2.6: a separate weekend limit per app.
        if (from < 2) await db.execute('ALTER TABLE limits ADD COLUMN weekend_minutes INTEGER');
      },
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE sessions (id INTEGER PRIMARY KEY AUTOINCREMENT, package TEXT NOT NULL, '
          'start_ms INTEGER NOT NULL, end_ms INTEGER NOT NULL, day TEXT NOT NULL)',
        );
        await db.execute('CREATE INDEX idx_sessions_start ON sessions (start_ms)');
        await db.execute('CREATE INDEX idx_sessions_package ON sessions (package, start_ms)');
        await db.execute('CREATE TABLE days (day TEXT PRIMARY KEY, unlocks INTEGER NOT NULL DEFAULT 0)');
        await db.execute(
          'CREATE TABLE apps (package TEXT PRIMARY KEY, name TEXT NOT NULL, category INTEGER NOT NULL DEFAULT -1, '
          'system INTEGER NOT NULL DEFAULT 0, installed INTEGER NOT NULL DEFAULT 1, launchable INTEGER NOT NULL DEFAULT 1)',
        );
        await db.execute(
          'CREATE TABLE limits (package TEXT PRIMARY KEY, minutes INTEGER NOT NULL, '
          'enabled INTEGER NOT NULL DEFAULT 1, created_ms INTEGER NOT NULL, weekend_minutes INTEGER)',
        );
        await db.execute(
          'CREATE TABLE focus (id INTEGER PRIMARY KEY AUTOINCREMENT, start_ms INTEGER NOT NULL, '
          'planned_end_ms INTEGER NOT NULL, end_ms INTEGER, status TEXT NOT NULL, '
          'distraction_ms INTEGER NOT NULL DEFAULT 0, top_distraction TEXT)',
        );
      },
    );
    return AppDb._(db);
  }

  // Sessions ---------------------------------------------------------------

  /// Replaces every stored session that starts at or after [from] (sync rebuilds that window).
  ///
  /// [recordsFrom] is the first moment Android still has records for. After a week or more without
  /// opening Clocked it can be later than [from]; what was stored before it is the only copy left and stays.
  Future<void> replaceSessionsFrom(DateTime from, List<Session> sessions, Map<String, int> unlocks, {DateTime? recordsFrom}) async {
    final partial = recordsFrom != null && recordsFrom.isAfter(from);
    final cut = partial ? recordsFrom : from;
    await _db.transaction((txn) async {
      final kept = partial ? await txn.query('days', where: 'day = ?', whereArgs: [dayKey(cut)]) : const <Map<String, Object?>>[];
      await txn.delete('sessions', where: 'start_ms >= ?', whereArgs: [cut.millisecondsSinceEpoch]);
      await txn.delete('days', where: 'day >= ?', whereArgs: [dayKey(cut)]);
      final batch = txn.batch();
      for (final s in sessions) {
        batch.insert('sessions', {
          'package': s.package,
          'start_ms': s.start.millisecondsSinceEpoch,
          'end_ms': s.end.millisecondsSinceEpoch,
          'day': s.day,
        });
      }
      final counts = {...unlocks};
      for (final r in kept) {
        // Part of this day is gone from Android, so the higher count is the better one.
        final day = r['day']! as String;
        final before = r['unlocks']! as int;
        if (before > (counts[day] ?? 0)) counts[day] = before;
      }
      for (final e in counts.entries) {
        batch.insert('days', {'day': e.key, 'unlocks': e.value}, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  /// Sessions that start in [from, to).
  Future<List<Session>> sessions(DateTime from, DateTime to, {String? package}) async {
    final rows = await _db.query(
      'sessions',
      columns: ['package', 'start_ms', 'end_ms'],
      where: package == null ? 'start_ms >= ? AND start_ms < ?' : 'start_ms >= ? AND start_ms < ? AND package = ?',
      whereArgs: [from.millisecondsSinceEpoch, to.millisecondsSinceEpoch, ?package],
      orderBy: 'start_ms',
    );
    return [
      for (final r in rows)
        Session(
          r['package']! as String,
          DateTime.fromMillisecondsSinceEpoch(r['start_ms']! as int),
          DateTime.fromMillisecondsSinceEpoch(r['end_ms']! as int),
        ),
    ];
  }

  Future<int> sessionCount() async =>
      Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM sessions')) ?? 0;

  Future<DateTime?> firstDay() async {
    final v = Sqflite.firstIntValue(await _db.rawQuery('SELECT MIN(start_ms) FROM sessions'));
    return v == null ? null : startOfDay(DateTime.fromMillisecondsSinceEpoch(v));
  }

  Future<Map<String, int>> unlocks(DateTime from, DateTime to) async {
    final rows = await _db.query('days', where: 'day >= ? AND day < ?', whereArgs: [dayKey(from), dayKey(to)]);
    return {for (final r in rows) r['day']! as String: r['unlocks']! as int};
  }

  Future<void> clearHistory() async {
    await _db.delete('sessions');
    await _db.delete('days');
    await _db.delete('focus', where: 'status != ?', whereArgs: [FocusStatus.active.name]);
  }

  // Backup -----------------------------------------------------------------

  /// Every stored session and unlock count, grouped by day, oldest first.
  Future<List<({String day, int unlocks, List<Session> sessions})>> allDays() async {
    final rows = await _db.query('sessions', columns: ['package', 'start_ms', 'end_ms', 'day'], orderBy: 'start_ms');
    final unlockRows = await _db.query('days');
    final byDay = <String, List<Session>>{};
    for (final r in rows) {
      byDay.putIfAbsent(r['day']! as String, () => []).add(Session(
            r['package']! as String,
            DateTime.fromMillisecondsSinceEpoch(r['start_ms']! as int),
            DateTime.fromMillisecondsSinceEpoch(r['end_ms']! as int),
          ));
    }
    final unlocks = {for (final r in unlockRows) r['day']! as String: r['unlocks']! as int};
    final keys = {...byDay.keys, ...unlocks.keys}.toList()..sort();
    return [for (final k in keys) (day: k, unlocks: unlocks[k] ?? 0, sessions: byDay[k] ?? const <Session>[])];
  }

  /// Days that have any stored session or unlock count.
  Future<Set<String>> storedDays() async {
    final rows = await _db.rawQuery('SELECT day FROM sessions UNION SELECT day FROM days');
    return {for (final r in rows) r['day']! as String};
  }

  Future<Set<int>> focusStarts() async {
    final rows = await _db.query('focus', columns: ['start_ms']);
    return {for (final r in rows) r['start_ms']! as int};
  }

  /// Adds restored data in one transaction. The caller has already removed anything this phone has.
  Future<void> insertRestored({
    required List<({String day, int unlocks, List<Session> sessions})> days,
    required List<AppLimit> limits,
    required List<({int start, int plannedEnd, int end, String status, int distractionMs, String? top})> focus,
    required Map<String, ({String name, int category, bool system})> apps,
  }) async {
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final d in days) {
        for (final s in d.sessions) {
          batch.insert('sessions', {
            'package': s.package,
            'start_ms': s.start.millisecondsSinceEpoch,
            'end_ms': s.end.millisecondsSinceEpoch,
            'day': d.day,
          });
        }
        if (d.unlocks > 0) batch.insert('days', {'day': d.day, 'unlocks': d.unlocks}, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      final now = DateTime.now().millisecondsSinceEpoch;
      for (var i = 0; i < limits.length; i++) {
        final l = limits[i];
        batch.insert('limits', {'package': l.package, 'minutes': l.minutes, 'enabled': l.enabled ? 1 : 0, 'created_ms': now + i, 'weekend_minutes': l.weekendMinutes},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      for (final f in focus) {
        batch.insert('focus', {
          'start_ms': f.start,
          'planned_end_ms': f.plannedEnd,
          'end_ms': f.end,
          'status': f.status,
          'distraction_ms': f.distractionMs,
          'top_distraction': f.top,
        });
      }
      // Marked installed so the next sync checks each one on this phone and updates it.
      for (final e in apps.entries) {
        batch.insert('apps', {'package': e.key, 'name': e.value.name, 'category': e.value.category, 'system': e.value.system ? 1 : 0, 'installed': 1, 'launchable': 1},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      await batch.commit(noResult: true);
    });
  }

  // Apps -------------------------------------------------------------------

  Future<void> upsertApps(List<AppInfo> apps) async {
    final batch = _db.batch();
    for (final a in apps) {
      if (!a.installed) {
        // Keep the last known label of an uninstalled app; only flag it.
        batch.rawInsert('INSERT OR IGNORE INTO apps (package, name, installed, launchable) VALUES (?, ?, 0, 0)', [a.package, a.name]);
        batch.rawUpdate('UPDATE apps SET installed = 0 WHERE package = ?', [a.package]);
        continue;
      }
      batch.insert('apps', {
        'package': a.package,
        'name': a.name,
        'category': a.category,
        'system': a.system ? 1 : 0,
        'installed': 1,
        'launchable': a.launchable ? 1 : 0,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<Map<String, AppInfo>> apps() async {
    final rows = await _db.query('apps');
    return {
      for (final r in rows)
        r['package']! as String: AppInfo(
          package: r['package']! as String,
          name: r['name']! as String,
          category: r['category']! as int,
          system: r['system'] == 1,
          installed: r['installed'] == 1,
          launchable: r['launchable'] == 1,
        ),
    };
  }

  // Limits -----------------------------------------------------------------

  Future<List<AppLimit>> limits() async {
    final rows = await _db.query('limits', orderBy: 'created_ms');
    return [
      for (final r in rows)
        AppLimit(
          package: r['package']! as String,
          minutes: r['minutes']! as int,
          enabled: r['enabled'] == 1,
          weekendMinutes: r['weekend_minutes'] as int?,
        ),
    ];
  }

  Future<void> saveLimit(AppLimit limit) async {
    final existing = await _db.query('limits', where: 'package = ?', whereArgs: [limit.package]);
    if (existing.isEmpty) {
      await _db.insert('limits', {
        'package': limit.package,
        'minutes': limit.minutes,
        'enabled': limit.enabled ? 1 : 0,
        'created_ms': DateTime.now().millisecondsSinceEpoch,
        'weekend_minutes': limit.weekendMinutes,
      });
    } else {
      await _db.update(
        'limits',
        {'minutes': limit.minutes, 'enabled': limit.enabled ? 1 : 0, 'weekend_minutes': limit.weekendMinutes},
        where: 'package = ?',
        whereArgs: [limit.package],
      );
    }
  }

  Future<void> deleteLimit(String package) => _db.delete('limits', where: 'package = ?', whereArgs: [package]);

  // Focus ------------------------------------------------------------------

  FocusSession _focus(Map<String, Object?> r) => FocusSession(
        id: r['id']! as int,
        start: DateTime.fromMillisecondsSinceEpoch(r['start_ms']! as int),
        plannedEnd: DateTime.fromMillisecondsSinceEpoch(r['planned_end_ms']! as int),
        end: r['end_ms'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['end_ms']! as int),
        status: FocusStatus.values.firstWhere((s) => s.name == r['status'], orElse: () => FocusStatus.stopped),
        distraction: Duration(milliseconds: (r['distraction_ms'] as int?) ?? 0),
        topDistraction: r['top_distraction'] as String?,
      );

  Future<FocusSession?> activeFocus() async {
    final rows = await _db.query('focus', where: 'status = ?', whereArgs: [FocusStatus.active.name], limit: 1);
    return rows.isEmpty ? null : _focus(rows.first);
  }

  /// Finished focus sessions, oldest first.
  Future<List<FocusSession>> allFinishedFocus() async {
    final rows = await _db.query('focus', where: 'status != ?', whereArgs: [FocusStatus.active.name], orderBy: 'start_ms');
    return rows.map(_focus).toList();
  }

  Future<List<FocusSession>> focusHistory({int limit = 50}) async {
    final rows = await _db.query('focus', where: 'status != ?', whereArgs: [FocusStatus.active.name], orderBy: 'start_ms DESC', limit: limit);
    return rows.map(_focus).toList();
  }

  Future<List<FocusSession>> focusBetween(DateTime from, DateTime to) async {
    final rows = await _db.query(
      'focus',
      where: 'status != ? AND start_ms >= ? AND start_ms < ?',
      whereArgs: [FocusStatus.active.name, from.millisecondsSinceEpoch, to.millisecondsSinceEpoch],
    );
    return rows.map(_focus).toList();
  }

  /// The session that started at [start] (sessions are matched across the app and the tile by start time).
  Future<FocusSession?> focusByStart(DateTime start) async {
    final rows = await _db.query('focus', where: 'start_ms = ?', whereArgs: [start.millisecondsSinceEpoch], limit: 1);
    return rows.isEmpty ? null : _focus(rows.first);
  }

  Future<int> startFocus(DateTime start, DateTime plannedEnd) => _db.insert('focus', {
        'start_ms': start.millisecondsSinceEpoch,
        'planned_end_ms': plannedEnd.millisecondsSinceEpoch,
        'status': FocusStatus.active.name,
      });

  Future<void> finishFocus(int id, {required DateTime end, required FocusStatus status, required Duration distraction, String? top}) =>
      _db.update(
        'focus',
        {
          'end_ms': end.millisecondsSinceEpoch,
          'status': status.name,
          'distraction_ms': distraction.inMilliseconds,
          'top_distraction': top,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
}
