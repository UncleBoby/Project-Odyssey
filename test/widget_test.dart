import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:scheduler_app/data/repository.dart';
import 'package:scheduler_app/logic/app_info.dart';
import 'package:scheduler_app/main.dart';
import 'package:scheduler_app/models/routine_block.dart';
import 'package:scheduler_app/services/notification_service.dart';
import 'package:scheduler_app/state/app_state.dart';
import 'package:scheduler_app/ui/format.dart';
import 'package:scheduler_app/ui/screens/settings_screen.dart';

void main() {
  testWidgets('Routine tab flags overlapping routines; editor warns but allows saving', (tester) async {
    final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier());
    await state.load();
    await state.saveRoutine(const RoutineBlock(id: 'a', name: 'Gym', startMinute: 17 * 60 + 30, durationMinutes: 60));
    await state.saveRoutine(const RoutineBlock(id: 'b', name: 'Dinner', startMinute: 20 * 60, durationMinutes: 40));

    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const SchedulerApp()));
    await tester.pump();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Routine'));
    await tester.pump();
    expect(find.textContaining('overlap'), findsNothing);

    // No clash yet: the editor offers a plain "Save".
    await tester.tap(find.text('Dinner'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Move dinner to 18:00: it now clashes with the gym (17:30-18:30).
    await state.saveRoutine(const RoutineBlock(id: 'b', name: 'Dinner', startMinute: 18 * 60, durationMinutes: 40));
    await tester.pump();

    expect(find.text('2 routines overlap'), findsOneWidget);
    expect(find.textContaining('Overlaps with Gym'), findsOneWidget);
    expect(find.textContaining('Overlaps with Dinner'), findsOneWidget);

    // The editor shows the clash live and offers "Save anyway".
    await tester.tap(find.text('Dinner'));
    await tester.pumpAndSettle();
    expect(find.text('Save anyway'), findsOneWidget);
    expect(find.textContaining('This overlaps another routine'), findsOneWidget);
    await tester.tap(find.text('Save anyway'));
    await tester.pumpAndSettle();
    expect(state.routines.length, 2);
  });

  testWidgets('Schedule shows days beyond the first 3 (regression)', (tester) async {
    // Fixed "now": Friday 5 Dec 2025, 09:00.
    final now = DateTime(2025, 12, 5, 9);
    final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier(), clock: () => now);
    await state.load();
    // Ten full-day tasks that can't be split: one per day for the next 10 days.
    for (var i = 0; i < 10; i++) {
      await state.saveTask(state.newTaskDraft().copyWith(
          title: 'Full day $i',
          estimatedMinutes: 15 * 60,
          allowSplit: false,
          deadline: now.add(const Duration(days: 12))));
    }

    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const SchedulerApp()));
    await tester.pump();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Schedule'));
    await tester.pump();

    expect(state.plan.lastTaskDay, DateTime(2025, 12, 15));
    final end = DateTime(2025, 12, 5 + state.plan.days - 1);
    expect(find.textContaining('Planned through ${formatDayHeader(end, now)}'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Full day 9'), 400);
    expect(find.text('Full day 9'), findsOneWidget);

    // Day navigation: jump forward a day.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 20000));
    await tester.pump();
    await tester.tap(find.byTooltip('Next day'));
    await tester.pump();
    expect(find.textContaining('From ${formatDayHeader(DateTime(2025, 12, 6), now)}'), findsOneWidget);
  });

  testWidgets('light workload: Schedule still reaches a deadline 10 days out (regression)', (tester) async {
    // Fixed "now": Friday 5 Dec 2025, 09:00. One short task due in 10 days.
    // It gets planned today, but the Schedule must still show the later days.
    final now = DateTime(2025, 12, 5, 9);
    final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier(), clock: () => now);
    await state.load();
    await state.saveRoutine(const RoutineBlock(id: 'l', name: 'Lunch', startMinute: 13 * 60, durationMinutes: 45));
    await state.saveTask(state.newTaskDraft().copyWith(
        title: 'Essay outline', estimatedMinutes: 30, deadline: DateTime(2025, 12, 15, 17)));

    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const SchedulerApp()));
    await tester.pump();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Schedule'));
    await tester.pump();

    // The task itself is planned today...
    expect(state.plan.lastTaskDay, DateTime(2025, 12, 5));
    // ...but the window covers at least 14 days, through past the deadline.
    expect(state.plan.days, greaterThanOrEqualTo(14));
    final end = DateTime(2025, 12, 5 + state.plan.days - 1);
    expect(end.isAfter(DateTime(2025, 12, 15)), isTrue);
    expect(find.textContaining('Planned through ${formatDayHeader(end, now)}'), findsOneWidget);

    // Day 4 and later are in the list (routine-only days).
    final dec9 = formatDayHeader(DateTime(2025, 12, 9), now);
    await tester.scrollUntilVisible(find.text(dec9), 400);
    expect(find.text(dec9), findsOneWidget);

    // "Next day" goes all the way to day 10 (the deadline) and beyond.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 20000));
    await tester.pump();
    for (var i = 0; i < 11; i++) {
      await tester.tap(find.byTooltip('Next day'));
      await tester.pump();
    }
    expect(find.textContaining('From ${formatDayHeader(DateTime(2025, 12, 16), now)}'), findsOneWidget);
  });

  testWidgets('demo data: Schedule covers at least 14 days; Settings shows the build', (tester) async {
    final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier());
    await state.load();
    await state.loadDemoData();

    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const SchedulerApp()));
    await tester.pump();
    expect(state.plan.days, greaterThanOrEqualTo(14));
    // The demo has work 8 and 10 days out.
    final now = state.now;
    final today = DateTime(now.year, now.month, now.day);
    expect(state.plan.lastTaskDay.difference(today).inDays, greaterThanOrEqualTo(8));

    await tester.tap(find.widgetWithText(NavigationDestination, 'Schedule'));
    await tester.pump();
    for (var i = 0; i < 13; i++) {
      await tester.tap(find.byTooltip('Next day'));
      await tester.pump();
    }
    final day13 = DateTime(today.year, today.month, today.day + 13);
    expect(find.textContaining('From ${formatDayHeader(day13, now)}'), findsOneWidget);

    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: state, child: const MaterialApp(home: SettingsScreen())));
    await tester.pump();
    await tester.scrollUntilVisible(find.text(AppInfo.label), 300);
    expect(find.text(AppInfo.label), findsOneWidget);
  });

  testWidgets('app starts, shows demo tasks and all tabs open', (tester) async {
    final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier());
    await state.load();
    await state.loadDemoData();
    // A tall phone so the whole demo list is built.
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const SchedulerApp()));
    await tester.pump();

    expect(find.text('Hackathon: finish app demo'), findsOneWidget);

    // Overlap warnings for the demo's fixed-time tasks.
    expect(find.textContaining('Overlaps with'), findsWidgets);

    for (final tab in ['Schedule', 'Done', 'Routine', 'Reports', 'Tasks']) {
      await tester.tap(find.widgetWithText(NavigationDestination, tab));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
  });

  testWidgets('Done tab lists finished tasks by day/week/month', (tester) async {
    final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier());
    await state.load();
    await state.saveTask(state.newTaskDraft().copyWith(title: 'Finished thing'));
    await state.completeTask(state.allTasks.single.id, actualMinutes: 40);

    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const SchedulerApp()));
    await tester.pump();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Done'));
    await tester.pump();

    expect(find.text('Finished thing'), findsOneWidget);
    expect(find.textContaining('1 task done'), findsOneWidget);
    for (final p in ['Week', 'Month', 'Day']) {
      await tester.tap(find.text(p));
      await tester.pump();
      expect(find.text('Finished thing'), findsOneWidget, reason: p);
    }
  });

  testWidgets('score badge opens the explanation', (tester) async {
    final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier());
    await state.load();
    await state.saveTask(state.newTaskDraft().copyWith(title: 'Scored task', importance: 5));

    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const SchedulerApp()));
    await tester.pump();

    final score = state.scoreOf(state.allTasks.single);
    await tester.tap(find.text('$score'));
    await tester.pumpAndSettle();
    expect(find.text('Priority score: $score'), findsOneWidget);
    expect(find.text('How it works'), findsOneWidget);
  });

  testWidgets('marking a task done from the list shows a message', (tester) async {
    final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier());
    await state.load();
    await state.saveTask(state.newTaskDraft().copyWith(title: 'Write report'));

    await tester.pumpWidget(ChangeNotifierProvider.value(value: state, child: const SchedulerApp()));
    await tester.pump();

    await tester.tap(find.byTooltip('Mark done'));
    await tester.pumpAndSettle();
    expect(find.text('How long did it take?'), findsOneWidget);
    await tester.tap(find.text('+15'));
    await tester.tap(find.text('Mark done'));
    await tester.pumpAndSettle();

    expect(state.completedTasks.single.actualMinutes, 45);
    expect(find.textContaining('Done: Write report'), findsOneWidget);
  });
}
