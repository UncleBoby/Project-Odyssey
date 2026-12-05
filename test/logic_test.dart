import 'package:flutter_test/flutter_test.dart';
import 'package:scheduler_app/data/repository.dart';
import 'package:scheduler_app/logic/planner.dart';
import 'package:scheduler_app/logic/recurrence_logic.dart';
import 'package:scheduler_app/logic/reports.dart';
import 'package:scheduler_app/logic/sorting.dart';
import 'package:scheduler_app/logic/suggestions.dart';
import 'package:scheduler_app/models/app_settings.dart';
import 'package:scheduler_app/models/priority.dart';
import 'package:scheduler_app/models/recurrence.dart';
import 'package:scheduler_app/models/routine_block.dart';
import 'package:scheduler_app/models/task.dart';
import 'package:scheduler_app/services/notification_service.dart';
import 'package:scheduler_app/state/app_state.dart';

// Friday 5 Dec 2025, 09:00.
final now = DateTime(2025, 12, 5, 9);
var _n = 0;

Task task(String title,
    {required DateTime deadline,
    int minutes = 60,
    Priority priority = Priority.medium,
    Recurrence recurrence = Recurrence.none,
    TaskStatus status = TaskStatus.pending,
    DateTime? completedAt,
    int? actual,
    List<DateTime> postponed = const []}) {
  _n++;
  return Task(
    id: 't$_n',
    title: title,
    deadline: deadline,
    estimatedMinutes: minutes,
    priority: priority,
    recurrence: recurrence,
    status: status,
    createdAt: now.subtract(Duration(minutes: _n)),
    completedAt: completedAt,
    actualMinutes: actual,
    postponedAt: postponed,
    notificationId: _n,
  );
}

const settings = AppSettings(dayStartMinute: 8 * 60, dayEndMinute: 22 * 60);

void main() {
  group('Recurrence', () {
    test('daily, weekly, monthly steps', () {
      final d = DateTime(2025, 1, 31, 10);
      expect(const Recurrence(type: RecurrenceType.daily).next(d), DateTime(2025, 2, 1, 10));
      expect(const Recurrence(type: RecurrenceType.weekly, interval: 2).next(d), DateTime(2025, 2, 14, 10));
      // Jan 31 + 1 month -> Feb 28 (clamped)
      expect(const Recurrence(type: RecurrenceType.monthly).next(d), DateTime(2025, 2, 28, 10));
    });

    test('next occurrence skips the past', () {
      final t = task('Daily standup',
          deadline: now.subtract(const Duration(days: 3)),
          recurrence: const Recurrence(type: RecurrenceType.daily));
      final next = nextOccurrence(t, now)!;
      expect(next.deadline.isAfter(now), isTrue);
      expect(next.deadline.difference(now).inHours, lessThanOrEqualTo(24));
      expect(next.seriesId, t.id);
      expect(next.isPending, isTrue);
    });

    test('non-recurring has no next', () {
      expect(nextOccurrence(task('x', deadline: now), now), isNull);
    });
  });

  group('Sorting', () {
    final a = task('A', deadline: now.add(const Duration(days: 3)), minutes: 10, priority: Priority.low);
    final b = task('B', deadline: now.add(const Duration(days: 1)), minutes: 120, priority: Priority.high);
    final c = task('C', deadline: now.add(const Duration(days: 2)), minutes: 30, priority: Priority.medium);

    List<String> titles(TaskSort s) => sortTasks([a, b, c], s, now).map((t) => t.title).toList();

    test('by deadline', () => expect(titles(TaskSort.deadline), ['B', 'C', 'A']));
    test('by duration', () => expect(titles(TaskSort.duration), ['A', 'C', 'B']));
    test('by priority', () => expect(titles(TaskSort.priority), ['B', 'C', 'A']));
    test('smart puts urgent + important first', () => expect(titles(TaskSort.smart).first, 'B'));
  });

  group('Planner', () {
    test('places tasks around routine blocks', () {
      final lunch = RoutineBlock(id: 'r1', name: 'Lunch', startMinute: 9 * 60 + 30, durationMinutes: 60);
      final t = task('Report', deadline: now.add(const Duration(hours: 8)), minutes: 60);
      final plan = Planner.build(tasks: [t], routines: [lunch], settings: settings, now: now);
      final parts = plan.slots.where((s) => !s.isRoutine && s.start.day == now.day).toList();
      // 09:00-09:30, then lunch 09:30-10:30, then 10:30-11:00
      expect(parts.length, 2);
      expect(parts[0].start, DateTime(2025, 12, 5, 9));
      expect(parts[0].end, DateTime(2025, 12, 5, 9, 30));
      expect(parts[1].start, DateTime(2025, 12, 5, 10, 30));
      expect(plan.finishTimes[t.id], DateTime(2025, 12, 5, 11));
      expect(plan.atRisk, isEmpty);
    });

    test('earliest deadline goes first and overload is detected', () {
      final big = task('Big', deadline: now.add(const Duration(hours: 3)), minutes: 120);
      final urgent = task('Urgent', deadline: now.add(const Duration(hours: 2)), minutes: 90);
      final plan = Planner.build(tasks: [big, urgent], routines: const [], settings: settings, now: now);
      expect(plan.slots.first.task!.title, 'Urgent');
      expect(plan.isAtRisk(urgent.id), isFalse);
      expect(plan.isAtRisk(big.id), isTrue); // finishes 12:30, due 12:00
    });

    test('respects day end and continues next day', () {
      final late = DateTime(2025, 12, 5, 21);
      final t = task('Essay', deadline: late.add(const Duration(days: 1)), minutes: 120);
      final plan = Planner.build(tasks: [t], routines: const [], settings: settings, now: late);
      expect(plan.finishTimes[t.id], DateTime(2025, 12, 6, 9)); // 21-22 today, 08-09 tomorrow
    });

    test('does not use gaps shorter than 15 minutes', () {
      final r1 = RoutineBlock(id: 'r1', name: 'A', startMinute: 9 * 60 + 10, durationMinutes: 50);
      final t = task('Work', deadline: now.add(const Duration(hours: 5)), minutes: 30);
      final plan = Planner.build(tasks: [t], routines: [r1], settings: settings, now: now);
      // 09:00-09:10 is too short, so the task starts at 10:00.
      expect(plan.slots.firstWhere((s) => !s.isRoutine).start, DateTime(2025, 12, 5, 10));
    });

    test('overdue tasks are reported separately', () {
      final t = task('Old', deadline: now.subtract(const Duration(days: 1)));
      final plan = Planner.build(tasks: [t], routines: const [], settings: settings, now: now);
      expect(plan.overdue.map((t) => t.id), [t.id]);
      expect(plan.atRisk, isEmpty);
    });
  });

  group('Drop suggestions', () {
    test('suggests the low-priority task that frees enough time', () {
      final high = task('Exam prep', deadline: now.add(const Duration(hours: 3)), minutes: 120, priority: Priority.high);
      final low = task('Laundry', deadline: now.add(const Duration(hours: 2)), minutes: 90, priority: Priority.low);
      final s = suggestDrops(tasks: [high, low], routines: const [], settings: settings, now: now);
      expect(s.map((x) => x.task.title), ['Laundry']);
      expect(s.first.reason, contains('Exam prep'));
    });

    test('never suggests high priority tasks', () {
      final a = task('A', deadline: now.add(const Duration(hours: 1)), minutes: 120, priority: Priority.high);
      final s = suggestDrops(tasks: [a], routines: const [], settings: settings, now: now);
      expect(s, isEmpty);
    });

    test('suggests often-postponed tasks when nothing is at risk', () {
      final t = task('Clean garage',
          deadline: now.add(const Duration(days: 5)),
          postponed: [now, now, now]);
      final s = suggestDrops(tasks: [t], routines: const [], settings: settings, now: now);
      expect(s.single.reason, contains('Postponed 3 times'));
    });

    test('respects Keep for 24 hours', () {
      final t = task('Clean garage', deadline: now.add(const Duration(days: 5)), postponed: [now, now, now])
          .copyWith(keptAt: now.subtract(const Duration(hours: 1)));
      expect(suggestDrops(tasks: [t], routines: const [], settings: settings, now: now), isEmpty);
    });
  });

  group('Reports', () {
    test('weekly counts and chart', () {
      // Week of Mon 1 Dec - Sun 7 Dec 2025
      final tasks = [
        task('on time', deadline: DateTime(2025, 12, 2, 12), status: TaskStatus.done,
            completedAt: DateTime(2025, 12, 2, 10), minutes: 60, actual: 90),
        task('late', deadline: DateTime(2025, 12, 3, 12), status: TaskStatus.done,
            completedAt: DateTime(2025, 12, 3, 15), minutes: 30, actual: 30),
        task('missed', deadline: DateTime(2025, 12, 4, 12)),
        task('upcoming', deadline: DateTime(2025, 12, 6, 12), postponed: [DateTime(2025, 12, 4)]),
        task('last week', deadline: DateTime(2025, 11, 25), status: TaskStatus.done,
            completedAt: DateTime(2025, 11, 25)),
      ];
      final r = buildReport(tasks, ReportPeriod.week, now, now);
      expect(r.start, DateTime(2025, 12, 1));
      expect(r.done, 2);
      expect(r.doneOnTime, 1);
      expect(r.doneLate, 1);
      expect(r.overdue, 1);
      expect(r.upcoming, 1);
      expect(r.postponed, 1);
      expect(r.overrunTasks, 1);
      expect(r.estimatedMinutes, 90);
      expect(r.actualMinutes, 120);
      expect(r.bars.length, 7);
      expect(r.bars[1].onTime, 1); // Tuesday
      expect(r.bars[2].late, 1); // Wednesday
    });

    test('monthly has one bar per week', () {
      final r = buildReport(const [], ReportPeriod.month, now, now);
      expect(r.start, DateTime(2025, 12, 1));
      expect(r.end, DateTime(2026, 1, 1));
      expect(r.bars.length, 5); // 1-7, 8-14, 15-21, 22-28, 29-31
    });
  });

  group('AppState', () {
    late DateTime clock;
    late AppState state;

    setUp(() async {
      clock = now;
      state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier(), clock: () => clock);
      await state.load();
    });

    test('completing a recurring task creates the next one', () async {
      await state.saveTask(task('Gym',
          deadline: now.add(const Duration(hours: 2)),
          recurrence: const Recurrence(type: RecurrenceType.daily)));
      final id = state.allTasks.single.id;
      final result = await state.completeTask(id, actualMinutes: 60);
      expect(result.next, isNotNull);
      expect(state.pendingTasks(TaskSort.deadline).single.deadline,
          now.add(const Duration(days: 1, hours: 2)));
    });

    test('overrun reports tasks that no longer fit', () async {
      await state.saveTask(task('Slides', deadline: now.add(const Duration(hours: 1)), minutes: 30));
      await state.saveTask(task('Email', deadline: now.add(const Duration(hours: 2)), minutes: 60));
      final slides = state.pendingTasks(TaskSort.deadline).first;
      // Slides really took 90 min: it's now 10:30 and Email (60 min) is due at 11:00.
      clock = now.add(const Duration(minutes: 90));
      final result = await state.completeTask(slides.id, actualMinutes: 90);
      expect(result.overrunMinutes, 60);
      expect(result.newlyAtRisk.map((t) => t.title), ['Email']);
    });

    test('taking longer shifts later tasks', () async {
      await state.saveTask(task('A', deadline: now.add(const Duration(hours: 2)), minutes: 60));
      // B due 11:15. Before: A 9-10, B 10-11 (fine). A needs +30: B ends 11:30 (late).
      await state.saveTask(task('B', deadline: now.add(const Duration(hours: 2, minutes: 15)), minutes: 60));
      final a = state.pendingTasks(TaskSort.deadline).first;
      expect(state.plan.atRisk, isEmpty);
      final atRisk = await state.addExtraTime(a.id, 30);
      expect(atRisk.map((t) => t.title), ['B']);
    });

    test('postpone moves deadline and counts it', () async {
      await state.saveTask(task('A', deadline: now));
      final id = state.allTasks.single.id;
      await state.postpone(id, now.add(const Duration(days: 1)));
      final t = state.taskById(id)!;
      expect(t.deadline, now.add(const Duration(days: 1)));
      expect(t.postponeCount, 1);
    });

    test('drop keeps the task for reports but hides it', () async {
      await state.saveTask(task('A', deadline: now.add(const Duration(hours: 5))));
      final id = state.allTasks.single.id;
      await state.dropTask(id);
      expect(state.pendingTasks(TaskSort.smart), isEmpty);
      expect(state.report(ReportPeriod.week, now).dropped, 1);
    });

    test('demo data loads', () async {
      await state.loadDemoData();
      expect(state.allTasks, isNotEmpty);
      expect(state.routines, isNotEmpty);
      expect(state.report(ReportPeriod.week, now).done, greaterThan(0));
    });
  });

  test('task JSON round trip', () {
    final t = task('JSON', deadline: now, recurrence: const Recurrence(type: RecurrenceType.weekly, interval: 2),
        postponed: [now]);
    final back = Task.fromJson(t.toJson());
    expect(back.title, 'JSON');
    expect(back.recurrence, t.recurrence);
    expect(back.postponedAt, [now]);
    expect(back.deadline, now);
  });
}
