import '../core/format.dart';

/// UsageEvents.Event types that the reconstruction understands.
abstract final class EventType {
  static const resumed = 1;
  static const paused = 2;
  // Android: SCREEN_INTERACTIVE = 15 (screen on), SCREEN_NON_INTERACTIVE = 16 (screen off).
  static const screenOn = 15;
  static const screenOff = 16;
  static const keyguardShown = 17;
  static const keyguardHidden = 18;
  static const shutdown = 26;
  static const startup = 27;
}

class UsageEvent {
  const UsageEvent(this.package, this.type, this.time, {this.className = ''});

  final String package;
  final int type;
  final DateTime time;
  final String className;

  @override
  String toString() => 'UsageEvent($package, $type, $time, $className)';
}

/// One continuous stretch of an app in the foreground.
class Session {
  const Session(this.package, this.start, this.end);

  final String package;
  final DateTime start;
  final DateTime end;

  Duration get duration => end.difference(start);
  String get day => dayKey(start);

  @override
  bool operator ==(Object other) =>
      other is Session && other.package == package && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(package, start, end);

  @override
  String toString() => 'Session($package, $start → $end)';
}

class AppInfo {
  const AppInfo({
    required this.package,
    required this.name,
    this.category = -1,
    this.system = false,
    this.installed = true,
    this.launchable = true,
  });

  final String package;
  final String name;

  /// ApplicationInfo.category (-1 when the app does not declare one).
  final int category;
  final bool system;
  final bool installed;
  final bool launchable;

  String get categoryLabel => categoryFor(package, category);

  static AppInfo fallback(String package) => AppInfo(package: package, name: prettyPackage(package));
}

/// A readable name for a package we have no label for, e.g. `com.foo.my_app` -> `My app`.
String prettyPackage(String package) {
  final parts = package.split('.').where((p) => p.isNotEmpty && p != 'com' && p != 'android' && p != 'app').toList();
  final last = parts.isEmpty ? package : parts.last;
  final words = last.replaceAll('_', ' ').replaceAll('-', ' ').trim();
  if (words.isEmpty) return package;
  return words[0].toUpperCase() + words.substring(1);
}

const _manifestCategories = {
  0: 'Games',
  1: 'Music & audio',
  2: 'Video',
  3: 'Photos',
  4: 'Social',
  5: 'News',
  6: 'Maps & travel',
  7: 'Productivity',
  8: 'Accessibility',
};

const _keywordCategories = <String, List<String>>{
  'Communication': ['whatsapp', 'telegram', 'signal', 'messag', 'mms', 'dialer', 'contacts', 'discord', 'viber', 'skype', 'mail', 'outlook'],
  'Social': ['instagram', 'facebook', 'twitter', 'tiktok', 'musically', 'snapchat', 'reddit', 'linkedin', 'pinterest', 'threads', 'mastodon', 'bluesky'],
  'Video': ['youtube', 'netflix', 'twitch', 'primevideo', 'disney', 'hulu', 'vlc', 'video'],
  'Music & audio': ['spotify', 'music', 'podcast', 'soundcloud', 'audible'],
  'Browsers': ['chrome', 'firefox', 'browser', 'opera', 'brave', 'duckduckgo', 'edge'],
  'Games': ['game', 'roblox', 'minecraft', 'pubg', 'candycrush', 'supercell'],
  'Maps & travel': ['maps', 'waze', 'uber', 'lyft', 'booking', 'airbnb', 'careem'],
  'Productivity': ['docs', 'sheets', 'slides', 'drive', 'notion', 'slack', 'teams', 'calendar', 'keep', 'todo', 'office', 'zoom'],
  'Shopping': ['amazon', 'ebay', 'aliexpress', 'daraz', 'shop', 'temu'],
  'Finance': ['bank', 'wallet', 'paypal', 'pay', 'finance'],
  'Photos': ['camera', 'photo', 'gallery'],
  'Tools': ['settings', 'clock', 'calculator', 'files', 'documentsui', 'deskclock'],
};

/// Category label: the app's own manifest category when it declares one, otherwise a keyword guess.
String categoryFor(String package, int manifestCategory) {
  final declared = _manifestCategories[manifestCategory];
  if (declared != null) return declared;
  final p = package.toLowerCase();
  for (final entry in _keywordCategories.entries) {
    if (entry.value.any(p.contains)) return entry.key;
  }
  return 'Other';
}

/// Saturday and Sunday count as the weekend for limits with a separate weekend time.
bool isWeekend(DateTime d) => d.weekday == DateTime.saturday || d.weekday == DateTime.sunday;

class AppLimit {
  const AppLimit({required this.package, required this.minutes, this.enabled = true, this.weekendMinutes});

  final String package;

  /// The daily limit (every day, or Monday to Friday when [weekendMinutes] is set).
  final int minutes;
  final bool enabled;

  /// A different limit for Saturday and Sunday; null means the same every day.
  final int? weekendMinutes;

  /// Longest limit a person can set: one minute short of a full day.
  static const maxMinutes = 24 * 60 - 1;

  /// The limit that applies on [day].
  int minutesOn(DateTime day) => weekendMinutes != null && isWeekend(day) ? weekendMinutes! : minutes;

  Duration durationOn(DateTime day) => Duration(minutes: minutesOn(day));

  /// Today's limit.
  Duration get duration => durationOn(DateTime.now());

  AppLimit copyWith({int? minutes, bool? enabled, int? weekendMinutes, bool clearWeekend = false}) => AppLimit(
        package: package,
        minutes: minutes ?? this.minutes,
        enabled: enabled ?? this.enabled,
        weekendMinutes: clearWeekend ? null : (weekendMinutes ?? this.weekendMinutes),
      );
}

enum FocusStatus { active, completed, stopped }

class FocusSession {
  const FocusSession({
    required this.id,
    required this.start,
    required this.plannedEnd,
    this.end,
    required this.status,
    this.distraction = Duration.zero,
    this.topDistraction,
  });

  final int id;
  final DateTime start;
  final DateTime plannedEnd;
  final DateTime? end;
  final FocusStatus status;

  /// Time spent in other apps while the session ran.
  final Duration distraction;
  final String? topDistraction;

  Duration get planned => plannedEnd.difference(start);
  Duration get actual => (end ?? DateTime.now()).difference(start);
}

/// A daily downtime window (minutes after midnight; it may cross midnight) and the apps it applies to.
/// Opening one of those apps inside the window gets a gentle notification. Nothing is blocked.
class Downtime {
  const Downtime({this.enabled = false, this.start = 23 * 60, this.end = 7 * 60, this.apps = const {}, this.days = allDays});

  static const allDays = {1, 2, 3, 4, 5, 6, 7};

  final bool enabled;
  final int start;
  final int end;

  /// Package -> app name.
  final Map<String, String> apps;

  /// Days the window starts on (1 = Monday … 7 = Sunday). A window that crosses midnight belongs to
  /// the day it started: "Mon–Fri 11 PM – 7 AM" also covers early Saturday morning.
  final Set<int> days;

  Downtime copyWith({bool? enabled, int? start, int? end, Map<String, String>? apps, Set<int>? days}) => Downtime(
        enabled: enabled ?? this.enabled,
        start: start ?? this.start,
        end: end ?? this.end,
        apps: apps ?? this.apps,
        days: days ?? this.days,
      );

  bool get everyDay => days.length == 7;

  /// True when the window is running at [at] (local time), taking the chosen days into account.
  bool activeAt(DateTime at) {
    final minute = at.hour * 60 + at.minute;
    if (!contains(minute)) return false;
    // After midnight in a window that crossed it, the window started yesterday.
    final startedYesterday = crossesMidnight && minute < end;
    final startDay = startedYesterday ? DateTime(at.year, at.month, at.day - 1) : at;
    return days.contains(startDay.weekday);
  }

  /// "Every day", "Weekdays", "Weekends" or "Mon, Wed, Fri".
  String get daysLabel {
    if (everyDay) return 'Every day';
    if (days.length == 5 && days.containsAll({1, 2, 3, 4, 5})) return 'Weekdays';
    if (days.length == 2 && days.containsAll({6, 7})) return 'Weekends';
    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return [for (final d in (days.toList()..sort())) names[d - 1]].join(', ');
  }

  /// Length of the window, wrapping past midnight.
  Duration get length => Duration(minutes: ((end - start) % (24 * 60) + 24 * 60) % (24 * 60));

  bool get crossesMidnight => end < start;

  /// True when [minute] (0-1439) is inside [start, end).
  bool contains(int minute) {
    if (start == end) return false;
    if (start < end) return minute >= start && minute < end;
    return minute >= start || minute < end;
  }

  Map<String, Object?> toJson() => {
        'enabled': enabled,
        'start': start,
        'end': end,
        'apps': [for (final e in apps.entries) {'package': e.key, 'name': e.value}],
        'days': days.toList()..sort(),
      };

  factory Downtime.fromJson(Map<String, Object?> j) => Downtime(
        enabled: j['enabled'] == true,
        start: (j['start'] as num?)?.toInt() ?? 23 * 60,
        end: (j['end'] as num?)?.toInt() ?? 7 * 60,
        apps: {
          for (final a in (j['apps'] as List? ?? const []))
            if (a is Map && a['package'] is String) a['package'] as String: (a['name'] ?? a['package']).toString(),
        },
        days: () {
          final raw = j['days'];
          if (raw is! List) return allDays;
          final set = {for (final d in raw) if (d is num && d >= 1 && d <= 7) d.toInt()};
          return set.isEmpty ? allDays : set;
        }(),
      );
}
