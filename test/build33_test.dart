// Tests for build 3.3: time windows, routines that can overlap tasks,
// dropping tasks by hand, the Save button and collapsible days.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:scheduler_app/data/repository.dart';
import 'package:scheduler_app/logic/overlaps.dart';
import 'package:scheduler_app/logic/planner.dart';
import 'package:scheduler_app/logic/recurrence_logic.dart';
import 'package:scheduler_app/logic/reports.dart';
import 'package:scheduler_app/logic/task_rules.dart';
import 'package:scheduler_app/main.dart';
import 'package:scheduler_app/models/app_settings.dart';
import 'package:scheduler_app/models/recurrence.dart';
import 'package:scheduler_app/models/routine_block.dart';
import 'package:scheduler_app/models/task.dart';
import 'package:scheduler_app/services/notification_service.dart';
import 'package:scheduler_app/state/app_state.dart';
import 'package:scheduler_app/ui/format.dart';
import 'package:scheduler_app/ui/screens/task_edit_screen.dart';

// Friday 5 Dec 2025, 09:00.
final now = DateTime(2025, 12, 5, 9);
DateTime at(int h, [int m = 0, int day = 5]) => DateTime(2025, 12, day, h, m);
const settings = AppSettings(dayStartMinute: 8 * 60, dayEndMinute: 22 * 60);
var _n = 0;

Task task(String title,
    {required DateTime deadline,
    int minutes = 60,
    DateTime? earliestStart,
    DateTime? startAt,
    bool allowSplit = true,
    Recurrence recurrence = Recurrence.none}) {
  _n++;
  return Task(
    id: 'w$_n',
    title: title,
    deadline: deadline,
    estimatedMinutes: minutes,
    earliestStart: earliestStart,
    startAt: startAt,
    allowSplit: allowSplit,
    recurrence: recurrence,
    createdAt: now,
    notificationId: _n,
  );
}

RoutineBlock routine(String name, int h, int m, int dur, {bool duringTasks = false}) => RoutineBlock(
    id: name, name: name, startMinute: h * 60 + m, durationMinutes: dur, allowTaskOverlap: duringTasks);

Plan plan(List<Task> tasks, [List<RoutineBlock> routines = const []]) =>
    Planner.build(tasks: tasks, routines: routines, settings: settings, now: now);

Future<AppState> newState() async {
  final s = AppState(repository: InMemoryRepository(), notifier: NoopNotifier(), clock: () => now);
  await s.load();
  return s;
}

void main() {
  group('Time window: earliest start, deadline, duration', () {
    test('the task is planned inside its window, never before the start', () {
      final t = task('Buy snacks', earliestStart: at(14), deadline: at(18));
      final p = plan([t]);
      final slots = p.slots.where((s) => s.task?.id == t.id).toList();
      expect(slots.first.start, at(14)); // free all morning, but not allowed then
      expect(slots.last.end, at(15));
      expect(p.isAtRisk(t.id), isFalse);
    });

    test('a routine inside the window is planned around', () {
      final t = task('Errand', earliestStart: at(14), deadline: at(18), allowSplit: false);
      final p = plan([t], [routine('Asar', 14, 0, 45)]);
      final s = p.slots.singleWhere((s) => s.task?.id == t.id);
      expect(s.start, at(14, 45));
      expect(s.end, at(15, 45));
    });

    test('other tasks still use the time before the window', () {
      final later = task('Later', earliestStart: at(14), deadline: at(16), minutes: 60);
      final free = task('Anytime', deadline: at(20), minutes: 60);
      final p = plan([later, free]);
      // "Later" is due first, but can't start before 2 PM: "Anytime" takes the morning.
      expect(p.slots.firstWhere((s) => s.task?.id == free.id).start, at(9));
      expect(p.slots.firstWhere((s) => s.task?.id == later.id).start, at(14));
    });

    test('checkTimeWindow catches impossible windows', () {
      expect(checkTimeWindow(at(14), at(18), 60), isNull);
      expect(checkTimeWindow(at(14), at(14, 30), 60), WindowProblem.tooShort);
      expect(checkTimeWindow(at(18), at(14), 60), WindowProblem.startNotBeforeDeadline);
      expect(checkTimeWindow(at(14), at(14), 0), WindowProblem.startNotBeforeDeadline);
    });

    test('a fixed start time wins over a window', () {
      final t = task('Meeting', earliestStart: at(14), startAt: at(10), deadline: at(18));
      expect(t.hasWindow, isFalse);
      expect(plan([t]).slots.single.start, at(10));
    });

    test('recurring: the window moves with each copy, splitting setting is kept', () {
      final daily = task('Evening walk',
          earliestStart: at(18), deadline: at(20), minutes: 30, allowSplit: false,
          recurrence: const Recurrence(type: RecurrenceType.daily));
      final next = nextOccurrence(daily, now)!;
      expect(next.earliestStart, at(18, 0, 6));
      expect(next.deadline, at(20, 0, 6));
      expect(next.allowSplit, isFalse);

      // Upcoming copies in the plan also respect their window.
      final p = plan([daily]);
      final slots = p.slots.where((s) => s.task?.title == 'Evening walk').toList();
      expect(slots.length, greaterThan(5));
      for (final s in slots) {
        expect(s.start.hour, greaterThanOrEqualTo(18), reason: '${s.start}');
        expect(s.end.isAfter(DateTime(s.start.year, s.start.month, s.start.day, 20)), isFalse);
      }
    });

    test('JSON keeps the window; older saved tasks have none', () {
      final t = task('JSON', earliestStart: at(14), deadline: at(18));
      expect(Task.fromJson(t.toJson()).earliestStart, at(14));
      final old = t.toJson()..remove('earliestStart');
      expect(Task.fromJson(old).earliestStart, isNull);
    });
  });

  group('Routines that can overlap tasks', () {
    test('they do not block planning time; normal routines do', () {
      final t = task('Study', deadline: at(22), minutes: 60, allowSplit: false);
      final blocking = plan([t], [routine('Class', 9, 0, 480)]);
      expect(blocking.slots.singleWhere((s) => s.task != null).start, at(17));
      final shared = plan([t], [routine('Class', 9, 0, 480, duringTasks: true)]);
      expect(shared.slots.singleWhere((s) => s.task != null).start, at(9));
      // The routine still shows in the schedule.
      expect(shared.slots.where((s) => s.isRoutine).length, greaterThan(0));
    });

    test('a fixed task over such a routine gets no warning, but a note', () {
      final outing = task('Family outing', startAt: at(16), deadline: at(18, 30), minutes: 150);
      final asar = routine('Asar', 16, 45, 15, duringTasks: true);
      final lunch = routine('Late lunch', 16, 0, 30);
      final o = findOverlaps([outing], [asar, lunch]);
      expect(o[outing.id]!.map((x) => x.otherName), ['Late lunch']);

      final notes = routinesDuring(outing.startAt!, outing.fixedEnd!, [asar, lunch]);
      expect(notes.single.routine.name, 'Asar');
      expect(notes.single.start, at(16, 45));
      expect(notes.single.end, at(17));
    });

    test('routine-vs-routine overlaps are still flagged', () {
      final a = routine('Asar', 16, 45, 15, duringTasks: true);
      final b = routine('Tea', 16, 50, 20);
      expect(findRoutineOverlaps([a, b]), isNotEmpty);
    });

    test('JSON keeps the setting; older saved routines default to off', () {
      final r = routine('Asar', 16, 45, 15, duringTasks: true);
      expect(RoutineBlock.fromJson(r.toJson()).allowTaskOverlap, isTrue);
      final old = r.toJson()..remove('allowTaskOverlap');
      expect(RoutineBlock.fromJson(old).allowTaskOverlap, isFalse);
    });

    test('demo: prayers can overlap tasks; the outing shows Asar as a note', () async {
      final s = await newState();
      await s.loadDemoData();
      expect(s.routines.where((r) => r.allowTaskOverlap).map((r) => r.name).toSet(),
          {'Solat Zohor', 'Solat Asar', 'Solat Maghrib', 'Solat Isyak'});
      final outing = s.allTasks.singleWhere((t) => t.title == 'Family outing');
      expect((s.overlaps[outing.id] ?? const []).map((o) => o.otherName), isNot(contains('Solat Asar')));
      expect(routinesDuring(outing.startAt!, outing.fixedEnd!, s.routines).map((r) => r.routine.name),
          contains('Solat Asar'));
    });
  });

  group('Dropping a task by hand', () {
    test('drop: off the list, counted in reports, listed in the Done tab', () async {
      final s = await newState();
      await s.saveTask(task('Old idea', deadline: at(18)));
      final id = s.allTasks.single.id;
      await s.dropTask(id);
      expect(s.pendingTasks(), isEmpty);
      expect(s.report(ReportPeriod.week, now).dropped, 1);
      expect(s.history(ReportPeriod.day, now).dropped.single.title, 'Old idea');
      expect(s.plan.slots.where((x) => x.task != null), isEmpty);
    });

    test('restore (Undo) brings it back', () async {
      final s = await newState();
      await s.saveTask(task('Old idea', deadline: at(18)));
      final id = s.allTasks.single.id;
      await s.dropTask(id);
      await s.restoreTask(id);
      expect(s.taskById(id)!.isPending, isTrue);
      expect(s.taskById(id)!.droppedAt, isNull);
      expect(s.history(ReportPeriod.day, now).dropped, isEmpty);
      expect(s.report(ReportPeriod.week, now).dropped, 0);
    });

    test('recurring: dropping adds the next copy, restoring removes it again', () async {
      final s = await newState();
      await s.saveTask(task('Daily review',
          deadline: at(18), minutes: 15, recurrence: const Recurrence(type: RecurrenceType.daily)));
      final id = s.allTasks.single.id;
      final next = await s.dropTask(id);
      expect(next, isNotNull);
      expect(s.pendingTasks().single.id, next!.id);
      await s.restoreTask(id);
      expect(s.pendingTasks().map((t) => t.id), [id]);
    });
  });

  group('Screens', () {
    testWidgets('task editor: Save is in the top bar and saves', (tester) async {
      final s = await newState();
      await tester.pumpWidget(ChangeNotifierProvider.value(
          value: s, child: const MaterialApp(home: TaskEditScreen())));
      await tester.pump();
      final save = find.descendant(of: find.byType(AppBar), matching: find.text('Save'));
      expect(save, findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Write essay');
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(s.allTasks.single.title, 'Write essay');
    });

    testWidgets('task editor: a window shorter than the task is not saved', (tester) async {
      final s = await newState();
      final t = task('Short window', earliestStart: at(14), deadline: at(14, 30), minutes: 60);
      await tester.pumpWidget(ChangeNotifierProvider.value(
          value: s, child: MaterialApp(home: TaskEditScreen(task: t))));
      await tester.pump();
      expect(find.textContaining('Only 30 min between start and deadline'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.text('Save')));
      await tester.pump();
      expect(s.allTasks, isEmpty);
    });

    testWidgets('Schedule: tap a day to collapse it; Collapse all / Expand all', (tester) async {
      final s = await newState();
      await s.saveTask(task('Write report', deadline: at(18)));
      await tester.pumpWidget(ChangeNotifierProvider.value(value: s, child: const SchedulerApp()));
      await tester.pump();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Schedule'));
      await tester.pump();

      final today = formatDayHeader(at(0), now);
      expect(find.text('Write report'), findsOneWidget);
      expect(find.text('1 task · 1h'), findsOneWidget);
      await tester.tap(find.text(today));
      await tester.pump();
      expect(find.text('Write report'), findsNothing);
      expect(find.text('1 task · 1h'), findsOneWidget); // summary stays visible
      await tester.tap(find.text(today));
      await tester.pump();
      expect(find.text('Write report'), findsOneWidget);

      await tester.tap(find.text('Collapse all days'));
      await tester.pump();
      expect(find.text('Write report'), findsNothing);
      expect(find.text('No tasks. Routine only.'), findsNothing);
      await tester.tap(find.text('Expand all days'));
      await tester.pump();
      expect(find.text('Write report'), findsOneWidget);
    });

    testWidgets('drop from the task menu: Done tab lists it, Restore brings it back', (tester) async {
      final s = await newState();
      await s.saveTask(task('Old idea', deadline: at(18)));
      await tester.pumpWidget(ChangeNotifierProvider.value(value: s, child: const SchedulerApp()));
      await tester.pump();

      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Drop (keep in reports)'));
      await tester.pumpAndSettle();
      expect(find.text('Drop "Old idea"?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Drop'));
      await tester.pumpAndSettle();
      expect(find.text('Dropped: Old idea'), findsOneWidget);
      expect(s.pendingTasks(), isEmpty);

      await tester.tap(find.widgetWithText(NavigationDestination, 'Done'));
      await tester.pumpAndSettle();
      expect(find.text('Dropped'), findsOneWidget);
      expect(find.text('Old idea'), findsOneWidget);
      await tester.tap(find.byTooltip('Restore'));
      await tester.pumpAndSettle();
      expect(s.pendingTasks().single.title, 'Old idea');
    });
  });
}
