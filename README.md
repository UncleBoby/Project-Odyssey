# Scheduler (hackathon v1)

An Android task scheduler built with Flutter. Version 1 is a working prototype.
The logic is finished and tested. The screens are plain Material 3, so they
can be fully redesigned.

## Features

| # | Feature | Where to see it |
|---|---------|-----------------|
| 1 | Tasks with deadline, estimated duration and priority. Sort by Smart / Deadline / Duration / Priority | **Tasks** tab, chips at the top |
| 2 | Weekly and monthly report: done, on time, overdue, postponed, dropped, took longer, chart, estimate accuracy | **Reports** tab |
| 3 | Recurring tasks: every N days / weeks / months. The next copy is created when one is done | Task editor → Repeat |
| 4 | Deadline alerts: a notification N minutes before the deadline (per task, default in Settings) | Task editor → Alert |
| 5 | Daily routine (shower, solat, meals…). Tasks are planned around it | **Routine** tab, and **Schedule** tab |
| 6 | "How long did it take?" when a task is marked done, plus "Taking longer…" while working. Later tasks are rescheduled, and the user is warned if some tasks no longer fit | Tap ○ on a task, or the ⋮ menu |
| 7 | Suggests which task to drop when overloaded (Keep / Postpone / Remove) | Red banner on Tasks tab |
| 8 | Postpone (+1h, +3h, +1 day, +1 week, or pick a date) | ⋮ menu → Postpone |

**Demo:** Settings (⚙) → *Load demo data* fills the app with sample tasks, a
routine and a week of history.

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
    task.dart                Task + TaskStatus
    priority.dart            low / medium / high
    recurrence.dart          none / daily / weekly / monthly, every N
    routine_block.dart       A fixed daily block (e.g. Lunch 13:30, 45 min)
    app_settings.dart        Day start/end, default alert
  data/
    repository.dart          Storage interface + SharedPreferences (JSON) implementation
  logic/                     Pure Dart, unit tested in test/logic_test.dart
    planner.dart             Builds the schedule: tasks placed around routines
    suggestions.dart         "What to drop" when overloaded
    reports.dart             Weekly / monthly statistics and chart data
    sorting.dart             Sort modes, including "Smart"
    recurrence_logic.dart    Creates the next copy of a recurring task
    demo_data.dart           Sample data
  services/
    notification_service.dart  Android notifications (flutter_local_notifications)
  state/
    app_state.dart           The one ChangeNotifier the UI talks to (via provider)
  ui/                        Everything visual: safe to redesign
    theme.dart               Colours, theme, priority colours  ← start restyling here
    format.dart              Date / duration text formatting
    home_shell.dart          Bottom navigation (4 tabs) + app bar
    screens/                 tasks, task_edit, today (Schedule tab), routine, reports, settings
    widgets/
      task_actions.dart      Shared dialogs: done/how long, taking longer, postpone, drop suggestions
      bar_chart.dart         Simple stacked bar chart (swap for fl_chart if you like)
```

## Rules for redesigning the UI

- **Screens only call `AppState`.** Read data with `context.watch<AppState>()`. Change data
  with its methods: `saveTask`, `completeTask`, `addExtraTime`, `postpone`, `dropTask`,
  `keepTask`, `saveRoutine`, `updateSettings`, and so on. Screens never touch storage or
  notifications directly.
- Useful getters: `pendingTasks(sort)`, `completedTasks`, `plan` (the schedule:
  `slots`, `atRisk`, `overdue`, `finishTimes`), `dropSuggestions`, `report(period, date)`.
- Keep using the flows in `ui/widgets/task_actions.dart` (or rebuild them with the same
  `AppState` calls). They contain the "took longer → reschedule → suggest drops" chain.
- This Flutter version (3.50) moved Material to the `material_ui` package. Import
  `package:material_ui/material_ui.dart`, not `package:flutter/material.dart`.

## How the logic works

- **Planner** (`logic/planner.dart`): starts from *now*. It takes the free time between
  the day start and day end, minus routine blocks. It places pending tasks
  earliest-deadline-first (higher priority wins ties) and may split a task across gaps.
  A task is *at risk* if it would finish after its deadline. Because the plan is rebuilt
  from "now" whenever anything changes, a task that runs long automatically pushes
  everything after it.
- **Took longer**: marking a task done asks for the real duration. If it ran over, the
  app lists the tasks that no longer fit and offers drop suggestions. A recurring task
  also uses the real duration as the estimate for its next copy. "Taking longer…" adds
  time to a task in progress.
- **Drop suggestions** (`logic/suggestions.dart`): when tasks are at risk, the app tries
  removing each low or medium priority task. It suggests the one that puts the most
  tasks back on time, preferring low priority, often-postponed and least urgent tasks.
  High priority is never suggested. If nothing is at risk, it suggests tasks postponed
  3+ times or overdue for more than 2 days. "Keep" hides a suggestion for 24 hours.
- **Removed tasks** are kept with status `dropped` so reports can count them.

## Android notes

- Notifications: permission is requested at start-up (Android 13+). Exact timing uses
  `SCHEDULE_EXACT_ALARM`. If the user refuses, alerts still arrive but may be a few
  minutes late. Alerts are re-created after a reboot.
- `android/app/build.gradle.kts`: `compileSdk = 37` and core library desugaring are both
  required by the notification plugin and the androidx libraries.
