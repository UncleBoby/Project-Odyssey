# Scheduler (hackathon, build 3.3)

An Android task scheduler built with Flutter. The logic is finished and tested.
The screens are plain Material 3, so they can be fully redesigned.

## Features

| # | Feature | Where to see it |
|---|---------|-----------------|
| 1 | Tasks with deadline, estimated duration and importance (1–5). **When**: *Any time* (before the deadline), *Between* (an earliest start and the deadline, e.g. 2–6 PM) or a *Fixed time*. Save is in the top bar | Task editor |
| 2 | **Priority score 0–100** on every task (formula below). Tap the coloured number to see how it was made | Tasks tab, Task editor |
| 3 | **Sort by two properties**: "Sort by [Time] then [Priority score]". Keys: Time, Priority score, Duration, Importance. The choice is saved | Tasks tab, top row |
| 4 | **Overlap warning**: fixed-time tasks that clash with each other or with a routine, and routines that clash with each other, get a ⚠ and "Overlaps with X" | Tasks, Schedule and Routine tabs, routine editor |
| 5 | **Done tab**: every finished task for a Day / Week / Month, with ‹ › to go back. Shows the completion time, how long it took against the estimate, and late or on time. Dropped tasks are listed below, with Restore | **Done** tab |
| 6 | Weekly and monthly report: done, on time, overdue, postponed, dropped, took longer, chart, estimate accuracy, average priority score | **Reports** tab |
| 7 | Recurring tasks: every N days / weeks / months. The next copy is created when one is done. Upcoming copies show in the Schedule | Task editor → Repeat |
| 8 | Deadline alerts: a notification N minutes before the deadline (per task, default in Settings) | Task editor → Alert |
| 9 | Daily routine (shower, solat, meals…). Tasks are planned around it, unless the routine is marked **Can overlap with tasks** (e.g. a prayer during an outing). The Schedule covers the whole planning window (at least 14 days, up to 60), with day navigation. Tap a day to collapse it, or Collapse all / Expand all | **Routine** tab, and **Schedule** tab |
| 13 | **Splitting into chunks** on/off per task (default and smallest chunk size in Settings). Off = done in one continuous block | Task editor, Settings |
| 10 | "How long did it take?" when a task is marked done, plus "Taking longer…" while working. Later tasks are rescheduled, and the user is warned if some tasks no longer fit | Tap ○ on a task, or the ⋮ menu |
| 11 | Suggests which task to drop when overloaded (Keep / Postpone / Remove). Uses the priority score | Red banner on Tasks tab |
| 12 | Postpone (+1h, +3h, +1 day, +1 week, or pick a date) | ⋮ menu → Postpone |
| 14 | **Drop a task** by hand: it leaves the list and schedule but is kept as "dropped" for the Done tab and reports (Undo in the snackbar). *Delete for good* removes it completely | ⋮ menu, task editor ⋮, Schedule task sheet |

**Demo:** Settings (⚙) → *Load demo data* fills the app with sample tasks, a
routine and a week of history. Tomorrow has three fixed-time tasks: *Team meeting*
and *Call with mentor* overlap each other, and *Lunch with sponsor* overlaps the
lunch routine. The day after tomorrow has a *Family outing* (4–6:30 PM) that Solat Asar
can happen during (a note, not a warning) and *Print pitch handouts*, allowed only between
9 AM and noon. The prayers are marked *Can overlap with tasks*, and the Done tab has one dropped task.

## Priority score (logic/priority_score.dart)

```
score = importance (0–40) + urgency (0–45) + overdue (0/5) + postponed (0–6) + quick win (0–4)
```

- **Importance**: (rating − 1) / 4 × 40. So 1 = 0, 3 = 20, 5 = 40.
- **Urgency**: slack = hours until the deadline − hours the task needs (= how long until
  you must start). urgency = 45 × (1 − slack / 168)², 0 when slack is 7 days or more,
  45 when no slack is left. So it starts rising a week before and climbs faster near the end:
  7 days = 0, 3 days = 14.7, 1 day = 33.1, 12 h = 38.8, 0 = 45.
  (Build 2 used 35 / (1 + slack / 12). That curve was almost flat until the last few hours,
  so the score barely moved from one day to the next. Build 3 fixed this.)
- **Overdue**: +5 when the deadline has passed (urgency is already at its maximum).
- **Postponed**: +2 per postpone, at most +6.
- **Quick win**: +4 if the task takes 15 min or less, +2 if 30 min or less.
- Rounded and clamped to 0–100. Bands: 75+ critical (red), 50–74 high (orange),
  25–49 medium (blue), under 25 low (green).

The score changes as time passes. It is recalculated every minute and whenever the app is
reopened. The score dialog shows "How it will rise": the score now, 3 days / 1 day / 6 h
before the latest start, and at the latest start (`scoreForecast`). The score at the moment a task is finished is saved
(`scoreAtCompletion`) for reports. All weights are in `ScoreWeights`, so they are easy to tune.

Build 1 tasks used High / Medium / Low. They are converted to importance 5 / 3 / 1 when loaded.

## Sorting (logic/sorting.dart)

`sortTasks(tasks, primary, now, secondary: …)`. When a second key is chosen, the first key
is compared in groups, so the second key has something to sort:
time by calendar day, priority score in bands of 10, duration in 15-minute steps.
"Time, then Priority score" = days in order, and inside each day the highest score first.
Remaining ties: deadline, then title.

## Overlaps (logic/overlaps.dart)

Only tasks with a fixed start time can overlap. Such a task takes up
`startAt … startAt + duration`. Flexible tasks are placed by the planner in free time,
so they never clash. `findOverlaps(tasks, routines)` returns the clashes per task id. A clash
between two tasks is listed under both. Routines are checked on every day the task covers,
and only on the routine's weekdays. Back-to-back slots (one ends 3:00, next starts 3:00)
do not count.

**Routine vs routine** (build 3.1): `findRoutineOverlaps(routines)` returns the clashes per routine id,
with the clash time and the weekdays it happens on (only days both routines run). Times are compared
across the week, so a routine that runs past midnight also clashes with an early one the next day.
The Routine tab shows a banner ("2 routines overlap") and a ⚠ line on each routine, the routine editor
warns while you edit and the button becomes *Save anyway* (saving is still allowed), and the Schedule
shows the ⚠ on routine slots on the days they clash. The demo has *Tuition class* (Mon, Wed 18:00)
overlapping *Gym* (Mon, Wed, Fri 17:30). The planner simply treats both as busy time.

**Routines that can overlap tasks** (build 3.3): a routine with `allowTaskOverlap` ("Can overlap with
tasks" in the routine editor, e.g. a prayer you can do during an outing) does not block planning time,
and `findOverlaps` does not flag tasks that cover it. Instead `routinesDuring(start, end, routines)`
lists those routines inside a task slot, and the Schedule shows a note ("Solat Asar (4:45 PM) can happen
during this"). Routine-vs-routine clashes are still flagged. Off by default; on for the demo prayers.

## Run it

```powershell
flutter emulators --launch Pixel_10_Pro_XL
flutter run
```

Run the tests with `flutter test` and lint with `flutter analyze`.

## Folder layout

```
lib/
  main.dart                  App start: creates AppState, sets the theme
  models/                    Plain data classes (no Flutter imports)
    task.dart                Task + TaskStatus (importance, startAt, scoreAtCompletion…)
    importance.dart          1–5 scale, labels, build 1 migration
    recurrence.dart          none / daily / weekly / monthly, every N
    routine_block.dart       A fixed daily block (e.g. Lunch 13:30, 45 min)
    app_settings.dart        Day start/end, default alert, saved sort keys
  data/
    repository.dart          Storage interface + SharedPreferences (JSON) implementation
  logic/                     Pure Dart, unit tested in test/logic_test.dart and test/build33_test.dart
    priority_score.dart      The 0–100 score and its breakdown
    sorting.dart             Two-level sort
    overlaps.dart            Clash detection: fixed-time tasks, routine vs routine, routines that
                             can happen during a task
    planner.dart             Builds the schedule: fixed tasks first, others around them and routines,
                             split or whole, time windows, recurring previews, 14-60 day window
    suggestions.dart         "What to drop" when overloaded
    reports.dart             Day / week / month statistics, chart data, completed-task history
    recurrence_logic.dart    Creates the next copy of a recurring task
    task_rules.dart          Checks on editor input (time window long enough)
    app_info.dart            Build name and number shown in Settings
    demo_data.dart           Sample data
  services/
    notification_service.dart  Android notifications (flutter_local_notifications)
  state/
    app_state.dart           The one ChangeNotifier the UI talks to (via provider)
  ui/                        Everything visual: safe to redesign
    theme.dart               Colours, theme, score colours  ← start restyling here
    format.dart              Date / duration text formatting
    home_shell.dart          Bottom navigation (5 tabs) + app bar
    screens/                 tasks, task_edit, today (Schedule tab), history (Done tab),
                             routine, reports, settings
    widgets/
      badges.dart            ScoreBadge, score explanation dialog, OverlapWarning
      task_actions.dart      Shared dialogs: done/how long, taking longer, postpone, drop suggestions
      bar_chart.dart         Simple stacked bar chart (swap for fl_chart if you like)
```

## Rules for redesigning the UI

- **Screens only call `AppState`.** Read data with `context.watch<AppState>()`. Change data
  with its methods: `saveTask`, `completeTask`, `addExtraTime`, `postpone`, `dropTask`,
  `keepTask`, `reopenTask`, `setSort`, `saveRoutine`, `updateSettings`, and so on. Screens
  never touch storage or notifications directly.
- Useful getters: `pendingTasks()` (uses the saved sort), `sortPrimary` / `sortSecondary`,
  `scoreOf(task)`, `scoreBreakdownOf(task)`, `overlaps` (map of task id → clashes),
  `history(period, date)` (Done tab), `plan` (the schedule: `slots`, `atRisk`, `overdue`,
  `finishTimes`), `dropSuggestions`, `report(period, date)`.
- Keep using the flows in `ui/widgets/task_actions.dart` (or rebuild them with the same
  `AppState` calls). They contain the "took longer → reschedule → suggest drops" chain.
- This Flutter version (3.50) moved Material to the `material_ui` package. Import
  `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`.

## How the logic works

- **Planner** (`logic/planner.dart`): starts from *now*. The window runs to the latest
  pending deadline plus one day (at least 14 days, at most 60). Fixed-time tasks keep their slot.
  The free time is the time between day start and day end, minus routines and fixed tasks.
  Other pending tasks go into it earliest-deadline-first (higher priority score wins ties).
  A task is *at risk* if it would finish after its deadline. Because the plan is rebuilt
  from "now" whenever anything changes, a task that runs long automatically pushes
  everything after it.
- **Splitting into chunks** (build 3): each task has *Allow splitting into chunks*
  (`Task.allowSplit`). On: the task may be split across gaps, never into pieces shorter
  than *Smallest chunk* (Settings, 15–60 min). Off: it goes into the first free block long
  enough for all of it; if there is none, it is listed as "doesn't fit" (it is never split).
  Settings has the default for new tasks and "Apply to all current tasks".
- **Recurring tasks in the schedule** (build 3): future copies inside the window are
  planned as *preview* slots (`ScheduledSlot.preview`), so their time is reserved. A copy is
  never planned before the previous copy's deadline. Previews can't be tapped and are not
  counted as at risk; the real copy is still created when the current one is done.
- **Schedule tab** (build 3.2): shows every day of the planning window (from today through
  the day after the latest deadline, at least 14 and at most 60 days), with ‹ › day
  navigation, a date picker and a Today button. Days without tasks show "Routine only".
  Build 3 stopped at the last day with a task (at least 3 days). Tasks are packed into the
  earliest free time, so with a light workload everything sat in the first 2–3 days and the
  list (and the › button and date picker) ended there. That looked like the old 3-day cap.
- **Time window** (build 3.3): `Task.earliestStart` limits a flexible task to "between earliest start
  and deadline". The planner never places it (or its chunks) before that time; recurring copies move
  the window with the deadline. The editor checks the window with `checkTimeWindow`
  (`logic/task_rules.dart`) and won't save one shorter than the task. A fixed start time ignores it.
- **Collapsible days** (build 3.3): tap a day header in the Schedule to fold it to one line
  ("3 tasks · 2h 10m", from `Plan.taskCountOn` / `taskMinutesOn`), or use Collapse all / Expand all.
  Folded days are remembered while the app is open.
- **Save button** (build 3.3): in the task editor's top bar, and the editor and Settings lists use
  `SafeArea`, so Android's navigation bar (edge-to-edge on Android 15+) never covers them.
- **Version**: `pubspec.yaml` is `1.3.3+6` (build 3.3, version code 6) and Settings → About
  shows it (`lib/logic/app_info.dart`). Bump both for every build you hand out, so Android
  installs it as an update and testers can tell builds apart.
- **Took longer**: marking a task done asks for the real duration. If it ran over, the
  app lists the tasks that no longer fit and offers drop suggestions. A recurring task
  also uses the real duration as the estimate for its next copy. "Taking longer…" adds
  time to a task in progress.
- **Drop suggestions** (`logic/suggestions.dart`): when tasks are at risk, the app tries
  removing each task with importance 1–3. It suggests the one with the lowest priority
  score, then the one that puts the most tasks back on time, then the one with the latest
  deadline. Importance 4–5 is never suggested. If nothing is at risk, it suggests tasks
  postponed 3+ times or overdue for more than 2 days. "Keep" hides a suggestion for 24 hours.
- **Dropped tasks** (build 3.3: also by hand, from the ⋮ menu) are kept with status `dropped` and a
  `droppedAt` time, so reports count them and the Done tab lists them (`CompletedHistory.dropped`).
  `AppState.restoreTask` undoes a drop; for a recurring task it also removes the next copy that the
  drop created (found by series and creation time). Recurring copies now also keep "allow splitting".

## Android notes

- Notifications: permission is requested at start-up (Android 13+). Exact timing uses
  `SCHEDULE_EXACT_ALARM`. If the user refuses, alerts still arrive but may be a few
  minutes late. Alerts are re-created after a reboot.
- `android/app/build.gradle.kts`: `compileSdk = 37` and core library desugaring are both
  required by the notification plugin and the androidx libraries.
- Installing a newer build over an older one keeps the data (it is converted automatically).
  Uninstalling removes it.
