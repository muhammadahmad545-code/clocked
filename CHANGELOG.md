# Changelog

The main changes in each version of Clocked, newest first. Signed APKs are on the [releases page](https://github.com/muhammadahmad545-code/clocked/releases).

## 2.6.1

- **Focus sessions end on time:** the "Focus session complete" notification now comes at the exact minute, also while the phone sleeps. Before, it could be many minutes late, or not come at all while Clocked was in the background. A running session continues after the phone restarts.
- **More private:** your usage history is now left out of Android's cloud backup. Moving to a new phone by cable or Wi-Fi still brings it along on Android 12 and newer.
- **Honest averages:** only days Clocked has data for count. An app used for 70 minutes on your first day shows 1h 10m a day, not 10m.
- **No lost hours:** after a week or more without opening Clocked, hours it had already saved stay even when Android no longer has them.
- **24-hour clock:** times follow the phone's own setting everywhere.
- **Typing an exact time** replaces the old number straight away.
- **Reports:** the PDF lists every app (it stopped at 60), an app named in a script the PDF font lacks shows its package name instead of "????", and app names can no longer run as formulas in a spreadsheet.
- **Timeline:** a very busy day says when only the latest 300 sessions are shown, and *Previous day* stops at the first day with data.
- **Clear history** also forgets the weekly totals kept for the Monday summary. The summary keeps its 9 AM time after you change time zones.
- A limit reminder can no longer replace the focus timer's notification.

## 2.6

- **Any limit you want:** type an exact time (7 minutes, 1 h 20 min, anything from 1 minute to 23 h 59 min) or nudge it with −5, −1, +1, +5. Before, limits moved in 5-minute steps and stopped at 5 hours.
- **A different limit on weekends:** for example 45 minutes on weekdays and 2 hours on Saturday and Sunday. Reminders and the card follow the right one each day.
- **"Ignore today" on the card:** the card on top of an app that is past its limit can now be put away until midnight. Dismiss still hides it for 10 minutes.
- **Downtime on chosen days:** every day, weekdays, weekends or any days you pick. A window that runs past midnight belongs to the day it starts.
- **Custom focus length and daily goal:** type any length instead of choosing only from the presets. Focus sessions over an hour count down as h:mm:ss.
- **Clearer wording:** the limit sheet only promises the 5-minute warning for limits of 10 minutes or more, the downtime help text describes how quickly reminders really arrive, report files are named clocked-…, and errors no longer show technical messages.
- Messages at the bottom of the screen go away after a few seconds and can be swiped away left or right.

## 2.5

- **Updates keep going in the background:** after you tap Update you can leave the app or let the phone sleep; the download continues (with progress in the notification shade) and the app shows **Install update** when you come back. A notification says when it is ready.
- **Simpler Updates section:** *Check for updates* shows your version and the app's size, with a proper Check button. The update card shows short release notes before you download and a clear Ready to install step.

## 2.4

- **Appearance, your way:** Settings → Appearance. Theme (system, light, dark), 12 accent colours or any colour from the picker, background tone (neutral, warm, cool, tinted, pure black), font (Inter, Manrope, Space Grotesk, Lora or the system font), text size and bold text, density, corner shape, depth (flat, soft shadows or glass), navigation bar style and animations.
- **Live preview:** the screen redraws itself with your choices before you press Apply; Reset to default is one tap away. Custom colours are adjusted just enough to stay readable in both themes.

## 2.3

- **Backup and restore for a new phone:** Settings → *Back up to a file* saves your screen-time history (Android itself keeps only about a week), app limits, focus sessions, downtime, goal and weekly-summary setting into one file, through Android's own "Save to" screen (Downloads, Drive, a USB stick…). On the new phone, install Clocked, allow usage access, then use *Restore from a backup*.
- **Optional password:** the file can be sealed with AES-256-GCM under a key derived from your password (PBKDF2-HMAC-SHA256, 210,000 rounds). A wrong password is caught before anything changes; without one, the file is readable JSON.
- **Nothing counted twice:** days this phone already has (from its own Android history or an earlier restore) are kept as they are, today is left to live tracking, limits you already set win, and focus sessions are matched by start time. Restoring the same file again adds nothing. Restored limits and downtime take effect at once.
- The limit card's "display over other apps" permission is per phone, so that switch is not part of a backup.

## 2.2

- **Limit reminders on time.** A 45-minute limit now notifies at 45 minutes, not an hour later. While any
  limit or downtime schedule is on, a silent "Watching your app limits" notification keeps a small
  watcher running that notices app switches within a few seconds (screen on only) and checks again at the
  exact minute the app in front reaches its limit. The card on top of the app appears at that moment and
  again each time you reopen the app after the limit.
- **Correct session times.** Android's "screen on" and "screen off" events were read the wrong way round,
  so on some phones (for example waking straight into an app without a lock screen) the time until the
  next screen-off was lost or a session ended at the wrong moment. Sessions, totals and open/close times
  are now right, and the last week Android still has is rebuilt once after the update.
- The background check and the app now share one set of session rules (with unit tests on both sides),
  so the reminder fires at the same total the app shows.
- Changing a limit during the day notifies again at the new limit.

## 2.1

- **New logo**: a stopwatch whose face is a donut of usage segments in sky tones.
- **Home-screen widget**: today's screen time, the change against yesterday and your top 3 apps with their
  minutes. Tap it to open Clocked. It refreshes whenever the app syncs and on the background check.
- **Focus tile** in Quick Settings: tap to start a 25-minute focus session, tap again to stop it. While a
  session runs the tile is lit and shows the minutes left. The app and the tile share one session, so the
  focus screen always shows what the tile started or stopped. Long-press the tile to open the focus screen.
- **Launcher shortcuts**: long-press the icon for *Start focus* (starts a 25-minute session) and *App limits*.
- **Downtime**: pick a daily window (for example 23:00–07:00, across midnight) and apps. Opening one of those
  apps in the window gets a gentle "It's downtime" notification, at most once per app every 10 minutes.
  Nothing is blocked. Settings → Downtime, or App limits → Downtime schedule.
- **Weekly summary**: every Monday morning (on by default) a notification with last week's total, the daily
  average, the change from the week before and the top app. Scheduled natively, so it arrives with the app
  closed. Settings → Weekly summary also has *Send a preview now*.
- Settings has a *Quick access* group that explains the widget, the tile and the shortcuts.

## Older versions

Clocked was called **AppPulse** before 2.0.1.
