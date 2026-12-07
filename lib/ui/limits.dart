import 'package:basalt/basalt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/format.dart';
import '../data/models.dart';
import '../state.dart';
import 'downtime.dart';
import 'duration_input.dart';
import 'widgets.dart';

typedef _LimitChoice = ({int minutes, int? weekend, bool remove});

/// Bottom sheet to set, change or remove one app's daily limit.
Future<void> showLimitSheet(BuildContext context, WidgetRef ref, {required String package, required String name, AppLimit? existing}) async {
  final choice = await showModalBottomSheet<_LimitChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _LimitSheet(name: name, initial: existing?.minutes ?? 30, weekend: existing?.weekendMinutes, exists: existing != null),
  );
  if (choice == null || !context.mounted) return;
  final repo = ref.read(repoProvider);
  await withRepo(ref, (r) async {
    if (choice.remove) {
      await r.deleteLimit(package);
    } else {
      await r.saveLimit(AppLimit(package: package, minutes: choice.minutes, enabled: existing?.enabled ?? true, weekendMinutes: choice.weekend));
    }
  });
  if (!context.mounted) return;
  BToast.show(
    context,
    choice.remove
        ? 'Limit removed'
        : choice.weekend == null
            ? 'Limit saved: ${fmtMinutes(choice.minutes)} a day'
            : 'Limit saved: ${fmtMinutes(choice.minutes)} on weekdays, ${fmtMinutes(choice.weekend!)} on weekends',
  );
  if (!choice.remove && !await repo.native.notificationsEnabled()) {
    final granted = await repo.native.requestNotifications();
    if (!granted && context.mounted) {
      BToast.show(context, 'Notifications are off, so limit reminders can\'t be shown', actionLabel: 'Settings', onAction: repo.native.openNotificationSettings);
    }
  }
}

/// "45m a day" or "45m weekdays · 2h weekends".
String limitLabel(AppLimit l) =>
    l.weekendMinutes == null ? '${fmtMinutes(l.minutes)} a day' : '${fmtMinutes(l.minutes)} weekdays · ${fmtMinutes(l.weekendMinutes!)} weekends';

class _LimitSheet extends StatefulWidget {
  const _LimitSheet({required this.name, required this.initial, required this.weekend, required this.exists});

  final String name;
  final int initial;
  final int? weekend;
  final bool exists;

  @override
  State<_LimitSheet> createState() => _LimitSheetState();
}

class _LimitSheetState extends State<_LimitSheet> {
  static const presets = [15, 30, 45, 60, 90, 120, 180];
  late int _minutes = widget.initial.clamp(1, AppLimit.maxMinutes);
  late bool _split = widget.weekend != null;
  late int _weekend = (widget.weekend ?? widget.initial).clamp(1, AppLimit.maxMinutes);

  @override
  Widget build(BuildContext context) {
    final p = context.basalt;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.lg + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Daily limit for ${widget.name}', style: BasaltType.title.copyWith(color: p.text)),
            const SizedBox(height: Gap.xs),
            Text(
              _minutes >= 10
                  ? 'You get a reminder 5 minutes before and when you reach it. Any time from 1 minute to 23 h 59 min.'
                  : 'You get a reminder when you reach it. Any time from 1 minute to 23 h 59 min.',
              style: BasaltType.body.copyWith(color: p.textMuted),
            ),
            const SizedBox(height: Gap.lg),
            if (_split) Text('Monday to Friday', style: BasaltType.label.copyWith(color: p.textMuted), textAlign: TextAlign.center),
            DurationStepper(
              key: const Key('limit-weekday'),
              minutes: _minutes,
              dialogTitle: _split ? 'Weekday limit' : 'Daily limit',
              max: AppLimit.maxMinutes,
              onChanged: (v) => setState(() => _minutes = v),
            ),
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              children: [
                for (final m in presets) BChip(label: fmtMinutes(m), selected: m == _minutes, onTap: () => setState(() => _minutes = m)),
              ],
            ),
            const SizedBox(height: Gap.md),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Different limit on weekends'),
              subtitle: const Text('Saturday and Sunday'),
              value: _split,
              onChanged: (v) => setState(() => _split = v),
            ),
            if (_split) ...[
              Text('Saturday and Sunday', style: BasaltType.label.copyWith(color: p.textMuted), textAlign: TextAlign.center),
              DurationStepper(
                key: const Key('limit-weekend'),
                minutes: _weekend,
                dialogTitle: 'Weekend limit',
                max: AppLimit.maxMinutes,
                large: false,
                onChanged: (v) => setState(() => _weekend = v),
              ),
            ],
            const SizedBox(height: Gap.xl),
            BButton(label: 'Save limit', expand: true, onPressed: () => Navigator.pop(context, (minutes: _minutes, weekend: _split ? _weekend : null, remove: false))),
            if (widget.exists) ...[
              const SizedBox(height: Gap.sm),
              BButton(
                label: 'Remove limit',
                variant: BButtonVariant.ghost,
                expand: true,
                onPressed: () => Navigator.pop(context, (minutes: _minutes, weekend: null, remove: true)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class LimitsScreen extends ConsumerWidget {
  const LimitsScreen({super.key});

  Future<void> _toggleOverlay(BuildContext context, WidgetRef ref, bool on, bool allowed) async {
    final repo = ref.read(repoProvider);
    if (on && !allowed) {
      final ok = await bConfirm(
        context,
        title: 'Allow display over other apps',
        message: 'To put a reminder card on top of an app that is past its limit, Android needs the '
            '"Display over other apps" permission. Clocked uses it only for that card. '
            'Notifications work without it.',
        confirmLabel: 'Open settings',
      );
      if (!ok) return;
      repo.prefs.limitOverlay = true;
      await repo.native.openOverlaySettings();
      return;
    }
    repo.prefs.limitOverlay = on;
    // Flip the switch right away; the native side catches up in the background.
    bump(ref);
    if (!context.mounted) return;
    await withRepo(ref, (r) => r.pushLimits());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.basalt;
    final repo = ref.read(repoProvider);
    final apps = ref.watch(appInfosProvider).valueOrNull ?? const {};
    final today = ref.watch(dayProvider(dayKey(DateTime.now()))).valueOrNull;
    final notifications = ref.watch(notificationsProvider).valueOrNull ?? true;
    final overlayAllowed = ref.watch(overlayAllowedProvider).valueOrNull ?? false;
    final overlayOn = repo.prefs.limitOverlay && overlayAllowed;

    return Scaffold(
      appBar: AppBar(title: const Text('App limits')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final app = await Navigator.of(context).push(MaterialPageRoute<AppInfo>(builder: (_) => const AppPickerScreen()));
          if (app == null || !context.mounted) return;
          final limits = ref.read(limitsProvider).valueOrNull ?? const <AppLimit>[];
          await showLimitSheet(
            context,
            ref,
            package: app.package,
            name: app.name,
            existing: limits.where((l) => l.package == app.package).firstOrNull,
          );
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add limit'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, 96),
        children: [
          Text(
            'You get a notification 5 minutes before the limit and right when you reach it, and the optional card '
            'on top of the app. While limits are on, a silent "Watching your app limits" notification keeps these '
            'reminders on time; it only checks while the screen is on. Apps are never blocked, and limits reset at midnight.',
            style: BasaltType.body.copyWith(color: p.textMuted),
          ),
          if (!notifications) ...[
            const SizedBox(height: Gap.md),
            BCard(
              borderColor: p.warning.withValues(alpha: 0.4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Notifications are off', style: BasaltType.heading.copyWith(color: p.text)),
                  const SizedBox(height: Gap.xs),
                  Text('Limit reminders are sent as notifications.', style: BasaltType.body.copyWith(color: p.textMuted)),
                  const SizedBox(height: Gap.md),
                  BButton(
                    label: 'Allow notifications',
                    variant: BButtonVariant.secondary,
                    onPressed: () async {
                      final granted = await repo.native.requestNotifications();
                      if (!granted) await repo.native.openNotificationSettings();
                      if (context.mounted) bump(ref);
                    },
                  ),
                ],
              ),
            ),
          ],
          const BSectionTitle('Reminder style'),
          BGroup(
            children: [
              BListRow(
                icon: Icons.notifications_none_rounded,
                title: 'Notification',
                subtitle: 'Always on',
                trailing: StatusBadge(ok: notifications, offLabel: 'Blocked'),
              ),
              BListRow(
                icon: Icons.layers_outlined,
                title: 'Card on top of the app',
                subtitle: overlayAllowed
                    ? 'Shows a reminder over an app that is past its limit. Ignore today hides it until midnight'
                    : 'Optional. Needs "Display over other apps"',
                trailing: Switch(value: overlayOn, onChanged: (v) => _toggleOverlay(context, ref, v, overlayAllowed)),
                onTap: () => _toggleOverlay(context, ref, !overlayOn, overlayAllowed),
              ),
            ],
          ),
          const BSectionTitle('Downtime'),
          BGroup(
            children: [
              Builder(builder: (context) {
                final d = ref.watch(downtimeProvider);
                return BListRow(
                  icon: Icons.bedtime_outlined,
                  title: 'Downtime schedule',
                  subtitle: d.enabled ? '${d.daysLabel}, ${fmtWindow(context, d)} · ${d.apps.length} ${d.apps.length == 1 ? 'app' : 'apps'}' : 'A quiet window for chosen apps',
                  chevron: true,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DowntimeScreen())),
                );
              }),
            ],
          ),
          const BSectionTitle('Your limits'),
          asyncView(ref.watch(limitsProvider), (limits) {
            if (limits.isEmpty) {
              return const BCard(
                child: BEmptyState(
                  icon: Icons.timer_outlined,
                  title: 'No limits yet',
                  message: 'Tap Add limit to choose an app and a daily time.',
                ),
              );
            }
            return BGroup(
              children: [
                for (final l in limits)
                  Builder(builder: (context) {
                    final used = today?.totalFor(l.package) ?? Duration.zero;
                    final name = repo.infoFrom(apps, l.package).name;
                    final reached = used >= l.duration;
                    final todayLimit = l.minutesOn(DateTime.now());
                    return AppUsageRow(
                      package: l.package,
                      name: name,
                      duration: used,
                      subtitle: !l.enabled
                          ? 'Paused · ${limitLabel(l)}'
                          : '${fmtDuration(used)} of ${fmtMinutes(todayLimit)} today${reached ? ' · reached' : ''}${l.weekendMinutes == null ? '' : ' · ${isWeekend(DateTime.now()) ? 'weekend' : 'weekday'} limit'}',
                      share: l.enabled ? used.inSeconds / l.duration.inSeconds : null,
                      onTap: () => showLimitSheet(context, ref, package: l.package, name: name, existing: l),
                      trailing: Switch(
                        value: l.enabled,
                        onChanged: (v) => withRepo(ref, (r) => r.saveLimit(l.copyWith(enabled: v))),
                      ),
                    );
                  }),
              ],
            );
          }),
        ],
      ),
    );
  }
}

final _launchableProvider = FutureProvider.autoDispose<List<AppInfo>>((ref) => ref.read(repoProvider).launchableApps());

/// Pick an installed app (used to add a limit).
class AppPickerScreen extends ConsumerStatefulWidget {
  const AppPickerScreen({super.key});

  @override
  ConsumerState<AppPickerScreen> createState() => _AppPickerScreenState();
}

class _AppPickerScreenState extends ConsumerState<AppPickerScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Choose an app')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.sm, Gap.lg, Gap.md),
            child: BSearchField(hint: 'Search apps', autofocus: false, onChanged: (v) => setState(() => _query = v.trim().toLowerCase())),
          ),
          Expanded(
            child: asyncView(ref.watch(_launchableProvider), (apps) {
              final rows = apps.where((a) => _query.isEmpty || a.name.toLowerCase().contains(_query)).toList();
              if (rows.isEmpty) return const BEmptyState(icon: Icons.search_off_rounded, title: 'No apps found');
              return ListView.builder(
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final a = rows[i];
                  return BListRow(
                    leading: AppIcon(a.package),
                    title: a.name,
                    subtitle: a.categoryLabel,
                    onTap: () => Navigator.pop(context, a),
                  );
                },
              );
            }),
          ),
        ],
      ),
    );
  }
}
