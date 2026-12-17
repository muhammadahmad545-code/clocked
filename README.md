<p align="center"><img src="assets/logo.png" width="112" alt="Clocked icon"></p>

<h1 align="center">Clocked</h1>

<p align="center"><b>See where your phone time goes, without giving it away.</b><br>
A screen-time tracker for Android with limits, downtime, focus sessions and reports. Everything is measured and stored on the phone.</p>

<p align="center">
<a href="https://github.com/muhammadahmad545-code/clocked/releases/latest"><img src="https://img.shields.io/github/v/release/muhammadahmad545-code/clocked?label=Download%20APK&style=for-the-badge&color=0369a1" alt="Download the latest APK"></a>
<a href="https://github.com/muhammadahmad545-code/clocked/actions/workflows/build.yml"><img src="https://img.shields.io/github/actions/workflow/status/muhammadahmad545-code/clocked/build.yml?branch=main&style=for-the-badge&label=build%20and%20tests" alt="Build and test status"></a>
<a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-0369a1?style=for-the-badge" alt="MIT licence"></a>
</p>

<p align="center">
<img src="docs/screenshots/today.png" width="24%" alt="Today: screen time against the daily goal, unlocks, use by hour and the most used apps">
<img src="docs/screenshots/insights.png" width="24%" alt="Insights: total, average and busiest day with a daily chart and categories">
<img src="docs/screenshots/limits.png" width="24%" alt="App limits with today's use, and the downtime schedule">
<img src="docs/screenshots/today-dark.png" width="24%" alt="Today in the dark theme">
</p>
<p align="center"><sub>Real screens from an Android emulator, filled with made-up apps and usage.</sub></p>

## Why it is interesting

- **It rebuilds every session itself.** Android only hands out raw events, with pauses missing and screen-off in the middle. Clocked turns them into clean sessions, and an *Accuracy check* screen puts its numbers next to Android's own.
- **Reminders that come on time.** Background jobs on Android can be an hour late. While a limit is on, a small service watches app switches with the screen on and books a check for the moment the app in front reaches its limit.
- **The same rules in two languages.** The app (Dart) and the limit checker (Kotlin) share one set of session rules, with the same test cases on both sides, so a reminder fires at the total the app shows.
- **History that lasts.** Android forgets usage after about a week. Clocked keeps it, and can move it to a new phone in a backup file, optionally encrypted with AES-256-GCM.
- **Private by design.** No account and no analytics. The only network use is the update check, and usage history stays out of Android's cloud backup.
- **Tested like a person would use it.** Every code change runs 76 unit and widget tests, then installs the app on an emulator, uses other apps for real, and checks that limits, the card, focus sessions, the tile, backups and a real update download work.

## Install

1. Download **`clocked-<version>-arm64-v8a.apk`** from the [latest release](https://github.com/muhammadahmad545-code/clocked/releases/latest). It fits almost every phone from the last several years; `armeabi-v7a` is for older 32-bit phones.
2. Open it and allow the install.
3. Allow *usage access* when Clocked asks. The last few days appear straight away, because Android already has them.

New versions are offered inside the app. See the [changelog](CHANGELOG.md) for what changed.

## Features

- **Today**: screen time with a daily goal ring, the change from yesterday, unlocks, app opens, longest session, use by hour and the most used apps.
- **Apps**: every app you used today or in the last 7 or 30 days, with search and sorting. Each app has its own page with averages, charts, recent sessions and its limit.
- **Insights**: totals, daily average, busiest day, categories and top apps, and a day-by-day timeline of sessions.
- **App limits**: any time from 1 minute to 23 h 59 min, with a different one for weekends if you like. A notification comes 5 minutes before and when you reach it, and an optional card can appear on top of the app.
- **Downtime**: a daily window on the days you choose. Opening one of the chosen apps in it gets a gentle reminder.
- **Focus sessions**: any length up to 12 hours, with a countdown and a summary of the time you spent in other apps.
- **Weekly summary**: last week's total, average and top app, every Monday morning.
- **Reports**: CSV or PDF for a week, 7 days, 30 days or the month, shared through Android.
- **Quick access**: a home-screen widget, a Focus tile in Quick Settings and launcher shortcuts.
- **Backup and restore**: one file with history, limits, focus sessions and settings. Restoring never counts a day twice.
- **Appearance**: light and dark themes, accent colour, font, text size, density and more.

## How it works

- One app is in front at a time; screen off or lock ends a session, and sessions over midnight are split between the days. The home screen, System UI and Clocked itself are not counted.
- Clocked reads new events each time you open it and stores the sessions in SQLite.
- The limit watcher runs only while a limit or downtime is on, and does nothing with the screen off. A job every 15 minutes is the fallback and refreshes the widget.
- A focus session lives on the Android side, shared by the app and the Quick Settings tile, and ends with an exact alarm.

## Stack

Flutter, Riverpod, sqflite, cryptography (AES-GCM and PBKDF2), pdf, and Kotlin for usage records, the limit watcher, alarms, the widget, the tile and shortcuts. The design system and updater come from the shared [`basalt`](https://github.com/muhammadahmad545-code/basalt-flutter) package.

## Permissions, and why

| Permission | Why |
|---|---|
| Usage access | Reading Android's own app-usage records. You grant it in Settings |
| Notifications | Limit and downtime reminders, the focus timer and the weekly summary |
| Display over other apps (optional) | Only for the reminder card over an app that is past its limit |
| Exact alarms | Ending a focus session at its exact minute |
| Run at startup | Setting the alarms and the limit watcher again after a restart |
| Foreground service | The limit watcher, only while limits or downtime are on |
| Internet, install packages | Checking GitHub for updates and installing them; nothing else goes online |

## Honest limits

- Clocked never blocks an app. Limits and downtime are reminders; you decide.
- Open it at least once a week. Android keeps about a week of records, so days that pass without opening Clocked for longer than that are lost. Averages skip them.
- If you stop Clocked from the task manager, or a battery saver does, reminders fall back to a background job that Android may delay. Opening Clocked starts the watcher again.
- The widget can be up to about 15 minutes behind while the app is closed.
- The Focus tile always starts a 25-minute session; choose other lengths in the app.
- Without a password, a backup file is readable text that shows which apps you used and when. A forgotten password cannot be recovered.

## Updates

When Clocked opens (and again after 15 minutes in the background) it checks this repository's GitHub releases. When a newer version exists, it offers to download the APK for the phone's processor, verifies its SHA-256 and opens Android's installer.

## Build

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

CI (`.github/workflows/build.yml`) runs the tests, builds the APKs, and walks through the app on an emulator (`scripts/smoke.sh`, `scripts/e2e.sh`). Tags `v*` publish a release, signed with the suite key from repository secrets. The screenshots above come from `tool/demo_main.dart`, which is not part of the app.

Clocked was called **AppPulse** before 2.0.1, and its package name is still `dev.basalt.apppulse`.

## Part of Basalt

Clocked belongs to **Basalt**, a family of offline Android apps that share one design and one update system:
[Relay](https://github.com/muhammadahmad545-code/relay) ·
[Autopilot](https://github.com/muhammadahmad545-code/autopilot) ·
[Notivault](https://github.com/muhammadahmad545-code/notivault) ·
[Scanly](https://github.com/muhammadahmad545-code/scanly) ·
[Gymdesk](https://github.com/muhammadahmad545-code/gymdesk) ·
[Plania](https://github.com/muhammadahmad545-code/plania) ·
[Nearchat](https://github.com/muhammadahmad545-code/nearchat)

## Licence

[MIT](LICENSE)
