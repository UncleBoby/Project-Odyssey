import 'package:flutter_test/flutter_test.dart';
import 'package:scheduler_app/data/repository.dart';
import 'package:scheduler_app/logic/overlaps.dart';
import 'package:scheduler_app/logic/planner.dart';
import 'package:scheduler_app/logic/priority_score.dart';
import 'package:scheduler_app/logic/recurrence_logic.dart';
import 'package:scheduler_app/logic/reports.dart';
import 'package:scheduler_app/logic/sorting.dart';
import 'package:scheduler_app/logic/suggestions.dart';
import 'package:scheduler_app/models/app_settings.dart';
import 'package:scheduler_app/models/importance.dart';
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
    int importance = Importance.normal,
    Recurrence recurrence = Recurrence.none,
    TaskStatus status = TaskStatus.pending,
    DateTime? completedAt,
    int? actual,
    List<DateTime> postponed = const [],
    DateTime? startAt}) {
  _n++;
  return Task(
    id: 't$_n',
    title: title,
    deadline: deadline,
    estimatedMinutes: minutes,
    importance: importance,
    startAt: startAt,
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
    final a = task('A', deadline: now.add(const Duration(days: 3)), minutes: 10, importance: 1);
    final b = task('B', deadline: now.add(const Duration(days: 1)), minutes: 120, importance: 5);
    final c = task('C', deadline: now.add(const Duration(days: 2)), minutes: 30, importance: 3);

    List<String> titles(TaskSort s) => sortTasks([a, b, c], s, now).map((t) => t.title).toList();

    test('by time', () => expect(titles(TaskSort.time), ['B', 'C', 'A']));
    test('by duration', () => expect(titles(TaskSort.duration), ['A', 'C', 'B']));
    test('by priority score', () => expect(titles(TaskSort.priority), ['B', 'C', 'A']));
    test('by importance', () => expect(titles(TaskSort.importance), ['B', 'C', 'A']));

    test('time, then priority: same day ordered by score', () {
      final day = DateTime(2025, 12, 6);
      final low = task('Low', deadline: day.add(const Duration(hours: 10)), importance: 1);
      final high = task('High', deadline: day.add(const Duration(hours: 20)), importance: 5);
      final tomorrow = task('Next day', deadline: day.add(const Duration(days: 1, hours: 9)), importance: 5);
      final today = task('Today', deadline: now.add(const Duration(hours: 5)), importance: 1);
      final r = sortTasks([tomorrow, low, today, high], TaskSort.time, now, secondary: TaskSort.priority)
          .map((t) => t.title)
          .toList();
      // Days in order; within 6 Dec the important task comes first even though it's due later.
      expect(r, ['Today', 'High', 'Low', 'Next day']);
      // Plain time sort keeps strict deadline order.
      expect(sortTasks([tomorrow, low, today, high], TaskSort.time, now).map((t) => t.title),
          ['Today', 'Low', 'High', 'Next day']);
    });

    test('priority, then time: same score band ordered by deadline', () {
      final x = task('X', deadline: now.add(const Duration(days: 9)), importance: 3);
      final y = task('Y', deadline: now.add(const Duration(days: 8)), importance: 3);
      final z = task('Z', deadline: now.add(const Duration(hours: 3)), importance: 5);
      expect(
          sortTasks([x, y, z], TaskSort.priority, now, secondary: TaskSort.time).map((t) => t.title),
          ['Z', 'Y', 'X']);
    });

    test('sort choice is saved in settings', () async {
      final repo = InMemoryRepository();
      final s = AppState(repository: repo, notifier: NoopNotifier(), clock: () => now);
      await s.load();
      expect(s.sortPrimary, TaskSort.time);
      expect(s.sortSecondary, TaskSort.priority);
      await s.setSort(TaskSort.priority, TaskSort.duration);
      final s2 = AppState(repository: repo, notifier: NoopNotifier(), clock: () => now);
      await s2.load();
      expect(s2.sortPrimary, TaskSort.priority);
      expect(s2.sortSecondary, TaskSort.duration);
    });
  });

  group('Priority score', () {
    test('importance 5, must start now, 60 min: importance 40 + urgency 45 = 85', () {
      final t = task('A', deadline: now.add(const Duration(minutes: 30)), minutes: 60, importance: 5);
      final b = scoreBreakdown(t, now);
      expect(b.importance, 40);
      expect(b.urgency, 45);
      expect(b.total, 85);
    });

    test('importance 3, 12 h slack: 20 + 45 x (1 - 12/168)^2 = 20 + 38.8 = 59', () {
      final t = task('A', deadline: now.add(const Duration(hours: 13)), minutes: 60, importance: 3);
      expect(scoreBreakdown(t, now).urgency, closeTo(38.8, 0.05));
      expect(priorityScore(t, now), 59);
    });

    test('urgency curve points', () {
      expect(urgencyFor(7 * 24), 0);
      expect(urgencyFor(3 * 24), closeTo(14.7, 0.05));
      expect(urgencyFor(24), closeTo(33.1, 0.05));
      expect(urgencyFor(0), 45);
      expect(urgencyFor(-5), 45);
    });

    test('importance 1, far away: 0', () {
      final t = task('A', deadline: now.add(const Duration(days: 60)), minutes: 60, importance: 1);
      expect(priorityScore(t, now), 0);
    });

    test('overdue, postponed and quick-win boosts; clamped to 100', () {
      final t = task('A',
          deadline: now.subtract(const Duration(hours: 1)),
          minutes: 10,
          importance: 5,
          postponed: [now, now, now, now]);
      final b = scoreBreakdown(t, now);
      expect(b.overdue, 5);
      expect(b.postponed, 6); // capped
      expect(b.quickWin, 4);
      expect(b.total, 100);
    });

    test('score rises as the deadline gets closer', () {
      final t = task('A', deadline: now.add(const Duration(days: 2)), importance: 3);
      expect(priorityScore(t, now.add(const Duration(days: 1))), greaterThan(priorityScore(t, now)));
    });

    test('score never drops while time passes, and rises every day of the last week', () {
      final deadline = now.add(const Duration(days: 10));
      final t = task('A', deadline: deadline, minutes: 60, importance: 2);
      var prevExact = -1.0;
      for (var h = 0; h <= 10 * 24 + 6; h++) {
        final b = scoreBreakdown(t, now.add(Duration(hours: h)));
        final exact = b.importance + b.urgency + b.overdue;
        expect(exact, greaterThanOrEqualTo(prevExact), reason: 'hour $h');
        prevExact = exact;
      }
      final latestStart = deadline.subtract(const Duration(hours: 1));
      for (var d = 7; d > 0; d--) {
        final earlier = priorityScore(t, latestStart.subtract(Duration(days: d)));
        final later = priorityScore(t, latestStart.subtract(Duration(days: d - 1)));
        expect(later, greaterThan(earlier), reason: '$d days before');
      }
    });

    test('a task due in 2 days gains clearly over one day', () {
      final t = task('A', deadline: now.add(const Duration(days: 2)), minutes: 60, importance: 3);
      final today = priorityScore(t, now);
      final tomorrow = priorityScore(t, now.add(const Duration(days: 1)));
      expect(tomorrow - today, greaterThanOrEqualTo(10)); // 43 -> 54
    });

    test('forecast lists rising scores up to the latest start', () {
      final t = task('A', deadline: now.add(const Duration(days: 5)), minutes: 60, importance: 3);
      final f = scoreForecast(t, now);
      expect(f.first.at, now);
      expect(f.last.isLatestStart, isTrue);
      expect(f.last.at, t.deadline.subtract(const Duration(hours: 1)));
      expect(f.length, 5); // now, -3 days, -1 day, -6 h, latest start
      for (var i = 1; i < f.length; i++) {
        expect(f[i].score, greaterThan(f[i - 1].score));
        expect(f[i].at.isAfter(f[i - 1].at), isTrue);
      }
      // Already past the latest start: only "now".
      final late = task('B', deadline: now.add(const Duration(minutes: 30)), minutes: 60);
      expect(scoreForecast(late, now).length, 1);
    });

    test('bands', () {
      expect(scoreBand(80), ScoreBand.critical);
      expect(scoreBand(50), ScoreBand.high);
      expect(scoreBand(25), ScoreBand.medium);
      expect(scoreBand(24), ScoreBand.low);
    });
  });

  group('Overlaps', () {
    final tomorrow = DateTime(2025, 12, 6);
    DateTime at(int h, [int m = 0]) => tomorrow.add(Duration(hours: h, minutes: m));

    test('two fixed tasks that overlap are flagged on both', () {
      final meet = task('Meeting', deadline: at(17), minutes: 60, startAt: at(15));
      final call = task('Call', deadline: at(17), minutes: 30, startAt: at(15, 30));
      final o = findOverlaps([meet, call], const []);
      expect(o[meet.id]!.single.otherName, 'Call');
      expect(o[call.id]!.single.otherName, 'Meeting');
      expect(o[meet.id]!.single.start, at(15, 30));
      expect(o[meet.id]!.single.end, at(16));
      expect(o[meet.id]!.single.minutes, 30);
    });

    test('back-to-back tasks do not overlap', () {
      final a = task('A', deadline: at(17), minutes: 60, startAt: at(14));
      final b = task('B', deadline: at(17), minutes: 60, startAt: at(15));
      expect(findOverlaps([a, b], const []), isEmpty);
    });

    test('fixed task overlapping a routine', () {
      final lunch = RoutineBlock(id: 'r', name: 'Lunch', startMinute: 13 * 60, durationMinutes: 60);
      final t = task('Sponsor', deadline: at(18), minutes: 60, startAt: at(13, 30));
      final o = findOverlaps([t], [lunch]);
      expect(o[t.id]!.single.otherName, 'Lunch');
      expect(o[t.id]!.single.routine, isNotNull);
      expect(o[t.id]!.single.minutes, 30);
    });

    test('routine on another weekday does not count', () {
      // 6 Dec 2025 is a Saturday (6); routine runs Mon-Fri.
      final r = RoutineBlock(
          id: 'r', name: 'Class', startMinute: 13 * 60, durationMinutes: 60, weekdays: const {1, 2, 3, 4, 5});
      final t = task('Sponsor', deadline: at(18), minutes: 60, startAt: at(13, 30));
      expect(findOverlaps([t], [r]), isEmpty);
    });

    test('flexible and finished tasks are ignored', () {
      final flex = task('Flex', deadline: at(17), minutes: 600);
      final done = task('Done', deadline: at(17), minutes: 60, startAt: at(15), status: TaskStatus.done);
      final fixed = task('Fixed', deadline: at(17), minutes: 60, startAt: at(15));
      expect(findOverlaps([flex, done, fixed], const []), isEmpty);
    });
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

    test('fixed-time tasks keep their slot and flexible tasks go around them', () {
      final meeting = task('Meeting',
          deadline: now.add(const Duration(hours: 3)), minutes: 60, startAt: DateTime(2025, 12, 5, 9, 30));
      final work = task('Work', deadline: now.add(const Duration(hours: 5)), minutes: 60);
      final plan = Planner.build(tasks: [meeting, work], routines: const [], settings: settings, now: now);
      final m = plan.slots.where((s) => s.task?.id == meeting.id).single;
      expect(m.start, DateTime(2025, 12, 5, 9, 30));
      expect(m.end, DateTime(2025, 12, 5, 10, 30));
      final w = plan.slots.where((s) => s.task?.id == work.id).toList();
      // 09:00-09:30 before the meeting, then 10:30-11:00 after it.
      expect(w.first.start, DateTime(2025, 12, 5, 9));
      expect(w.first.end, DateTime(2025, 12, 5, 9, 30));
      expect(plan.finishTimes[work.id], DateTime(2025, 12, 5, 11));
    });

    test('same deadline: higher score is placed first', () {
      final d = now.add(const Duration(hours: 6));
      final low = task('Low', deadline: d, minutes: 60, importance: 1);
      final high = task('High', deadline: d, minutes: 60, importance: 5);
      final plan = Planner.build(tasks: [low, high], routines: const [], settings: settings, now: now);
      expect(plan.slots.first.task!.title, 'High');
    });

    group('splitting into chunks', () {
      final lunch = RoutineBlock(id: 'r1', name: 'Lunch', startMinute: 9 * 60 + 30, durationMinutes: 60);

      test('split allowed: uses the gap before lunch, then continues after', () {
        final t = task('Report', deadline: now.add(const Duration(hours: 8)), minutes: 60);
        final plan = Planner.build(tasks: [t], routines: [lunch], settings: settings, now: now);
        final parts = plan.slots.where((s) => s.task?.id == t.id).toList();
        expect(parts.length, 2);
        expect(plan.finishTimes[t.id], DateTime(2025, 12, 5, 11));
      });

      test('split off: one continuous block in the first gap long enough', () {
        final t = task('Report', deadline: now.add(const Duration(hours: 8)), minutes: 60)
            .copyWith(allowSplit: false);
        final plan = Planner.build(tasks: [t], routines: [lunch], settings: settings, now: now);
        final parts = plan.slots.where((s) => s.task?.id == t.id).toList();
        expect(parts.length, 1);
        expect(parts.single.start, DateTime(2025, 12, 5, 10, 30));
        expect(parts.single.end, DateTime(2025, 12, 5, 11, 30));
        expect(plan.atRisk, isEmpty);
      });

      test('the gap a whole task skipped is still used by a later short task', () {
        final big = task('Big', deadline: now.add(const Duration(hours: 8)), minutes: 60)
            .copyWith(allowSplit: false);
        final small = task('Small', deadline: now.add(const Duration(hours: 9)), minutes: 30);
        final plan = Planner.build(tasks: [big, small], routines: [lunch], settings: settings, now: now);
        final s = plan.slots.where((x) => x.task?.id == small.id).single;
        expect(s.start, DateTime(2025, 12, 5, 9)); // 09:00-09:30, before lunch
      });

      test('split off and no block is long enough: reported as not fitting', () {
        // Day window is 8:00-22:00 (14 h); this task needs 15 h in one go.
        final t = task('Marathon', deadline: now.add(const Duration(days: 3)), minutes: 15 * 60)
            .copyWith(allowSplit: false);
        final plan = Planner.build(tasks: [t], routines: const [], settings: settings, now: now);
        expect(plan.slots.where((s) => s.task?.id == t.id), isEmpty);
        expect(plan.unscheduled.map((x) => x.id), [t.id]);
        expect(plan.isAtRisk(t.id), isTrue);
        // The same task with splitting allowed fits across two days.
        final split = Planner.build(
            tasks: [t.copyWith(allowSplit: true)], routines: const [], settings: settings, now: now);
        expect(split.unscheduled, isEmpty);
      });

      test('no piece is shorter than the smallest chunk (no 5-minute tails)', () {
        // Free 09:00-12:55 (235 min), then a routine. Task needs 240 min.
        final r = RoutineBlock(id: 'r', name: 'Zohor', startMinute: 12 * 60 + 55, durationMinutes: 20);
        final t = task('Demo', deadline: now.add(const Duration(hours: 10)), minutes: 240);
        final plan = Planner.build(tasks: [t], routines: [r], settings: settings, now: now);
        final parts = plan.slots.where((s) => s.task?.id == t.id).toList();
        expect(parts.map((p) => p.minutes), [225, 15]);
        for (final m in [15, 30, 45, 60]) {
          final p = Planner.build(
              tasks: [t], routines: [r], settings: settings.copyWith(minChunkMinutes: m), now: now);
          final pieces = p.slots.where((s) => s.task?.id == t.id).map((s) => s.minutes).toList();
          expect(pieces.every((x) => x >= m), isTrue, reason: 'chunk $m: $pieces');
          expect(pieces.fold(0, (a, b) => a + b), 240);
        }
      });

      test('smallest chunk setting is respected', () {
        // Free 09:00-09:20, then a routine until 10:00.
        final r = RoutineBlock(id: 'r', name: 'Class', startMinute: 9 * 60 + 20, durationMinutes: 40);
        final t = task('Work', deadline: now.add(const Duration(hours: 6)), minutes: 60);
        final p15 = Planner.build(tasks: [t], routines: [r], settings: settings, now: now);
        expect(p15.slots.firstWhere((s) => s.task != null).start, DateTime(2025, 12, 5, 9));
        final p30 = Planner.build(
            tasks: [t], routines: [r], settings: settings.copyWith(minChunkMinutes: 30), now: now);
        expect(p30.slots.firstWhere((s) => s.task != null).start, DateTime(2025, 12, 5, 10));
      });
    });

    group('planning window (was limited before build 3)', () {
      test('covers tasks due weeks ahead and schedules all of them', () {
        // 20 tasks of 14 h each (a full day window), all due in 25 days.
        final tasks = [
          for (var i = 0; i < 20; i++)
            task('Day job $i', deadline: now.add(const Duration(days: 25)), minutes: 14 * 60)
                .copyWith(allowSplit: false),
        ];
        final plan = Planner.build(tasks: tasks, routines: const [], settings: settings, now: now);
        expect(plan.days, greaterThanOrEqualTo(26));
        expect(plan.unscheduled, isEmpty);
        expect(plan.atRisk, isEmpty);
        expect(plan.lastTaskDay, DateTime(2025, 12, 25)); // today is full from 9:00, so day 1..20
      });

      test('window is at least 14 days and at most 60', () {
        final soon = task('Soon', deadline: now.add(const Duration(hours: 3)));
        expect(Planner.build(tasks: [soon], routines: const [], settings: settings, now: now).days, 14);
        final far = task('Far', deadline: now.add(const Duration(days: 200)));
        expect(Planner.build(tasks: [far], routines: const [], settings: settings, now: now).days, 60);
        final mid = task('Mid', deadline: now.add(const Duration(days: 30)));
        expect(Planner.build(tasks: [mid], routines: const [], settings: settings, now: now).days, 32);
      });

      test('recurring tasks are planned on every day of the window', () {
        final gym = task('Gym', deadline: DateTime(2025, 12, 5, 20), minutes: 60,
            recurrence: const Recurrence(type: RecurrenceType.daily));
        final plan = Planner.build(tasks: [gym], routines: const [], settings: settings, now: now);
        final days = plan.slots
            .where((s) => s.task?.title == 'Gym')
            .map((s) => DateTime(s.start.year, s.start.month, s.start.day))
            .toSet();
        // Each copy is planned after the previous one is due (20:00), so the
        // window holds 14 copies spread over 13+ days, not piled into today.
        expect(days.length, greaterThanOrEqualTo(13));
        final previews = plan.slots.where((s) => s.preview).toList();
        expect(previews.length, 13);
        for (final p in previews) {
          expect(p.task!.id.startsWith('${gym.id}@'), isTrue);
          final previousDeadline = p.task!.deadline.subtract(const Duration(days: 1));
          expect(p.start.isBefore(previousDeadline), isFalse, reason: p.task!.id);
          expect(p.end.isAfter(p.task!.deadline), isFalse, reason: p.task!.id);
        }
        // Previews only reserve time: they're not reported as tasks.
        expect(plan.finishTimes.keys, [gym.id]);
        expect(plan.atRisk, isEmpty);
      });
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
      final high = task('Exam prep', deadline: now.add(const Duration(hours: 3)), minutes: 120, importance: 5);
      final low = task('Laundry', deadline: now.add(const Duration(hours: 2)), minutes: 90, importance: 1);
      final s = suggestDrops(tasks: [high, low], routines: const [], settings: settings, now: now);
      expect(s.map((x) => x.task.title), ['Laundry']);
      expect(s.first.reason, contains('Exam prep'));
    });

    test('never suggests important (4-5) tasks', () {
      final a = task('A', deadline: now.add(const Duration(hours: 1)), minutes: 120, importance: 5);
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

    test('completed history for day, week and month', () {
      Task done(String t, DateTime at, {int est = 30, int act = 30}) => task(t,
          deadline: at.add(const Duration(hours: 1)),
          minutes: est,
          status: TaskStatus.done,
          completedAt: at,
          actual: act);
      final tasks = [
        done('today early', DateTime(2025, 12, 5, 8)),
        done('today late', DateTime(2025, 12, 5, 8, 30), est: 30, act: 45),
        done('tuesday', DateTime(2025, 12, 2, 10)),
        done('last month', DateTime(2025, 11, 28, 10)),
        task('pending', deadline: now),
      ];

      final day = completedHistory(tasks, ReportPeriod.day, now);
      expect(day.count, 2);
      expect(day.days.single.tasks.map((t) => t.title), ['today late', 'today early']); // newest first
      expect(day.estimatedMinutes, 60);
      expect(day.actualMinutes, 75);

      final week = completedHistory(tasks, ReportPeriod.week, now);
      expect(week.count, 3);
      expect(week.days.map((d) => d.day), [DateTime(2025, 12, 5), DateTime(2025, 12, 2)]);

      final month = completedHistory(tasks, ReportPeriod.month, now);
      expect(month.count, 3);
      final prevMonth = completedHistory(tasks, ReportPeriod.month, shiftPeriod(ReportPeriod.month, now, -1));
      expect(prevMonth.days.single.tasks.single.title, 'last month');

      final yesterday = completedHistory(tasks, ReportPeriod.day, shiftPeriod(ReportPeriod.day, now, -1));
      expect(yesterday.count, 0);
    });

    test('report averages the score at completion', () {
      final a = task('a', deadline: DateTime(2025, 12, 2, 12), status: TaskStatus.done,
              completedAt: DateTime(2025, 12, 2, 10))
          .copyWith(scoreAtCompletion: 80);
      final b = task('b', deadline: DateTime(2025, 12, 3, 12), status: TaskStatus.done,
              completedAt: DateTime(2025, 12, 3, 10))
          .copyWith(scoreAtCompletion: 40);
      final r = buildReport([a, b], ReportPeriod.week, now, now);
      expect(r.averageScore, 60);
      expect(r.highScoreDone, 1);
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
      expect(state.pendingTasks(TaskSort.time).single.deadline,
          now.add(const Duration(days: 1, hours: 2)));
    });

    test('overrun reports tasks that no longer fit', () async {
      await state.saveTask(task('Slides', deadline: now.add(const Duration(hours: 1)), minutes: 30));
      await state.saveTask(task('Email', deadline: now.add(const Duration(hours: 2)), minutes: 60));
      final slides = state.pendingTasks(TaskSort.time).first;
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
      final a = state.pendingTasks(TaskSort.time).first;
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
      expect(state.pendingTasks(TaskSort.priority), isEmpty);
      expect(state.report(ReportPeriod.week, now).dropped, 1);
    });

    test('demo data loads and shows overlaps', () async {
      await state.loadDemoData();
      expect(state.allTasks, isNotEmpty);
      expect(state.routines, isNotEmpty);
      expect(state.report(ReportPeriod.week, now).done, greaterThan(0));
      final names = state.overlaps.values.expand((l) => l).map((o) => o.otherName).toSet();
      expect(names, containsAll(['Team meeting', 'Call with mentor', 'Lunch']));
      expect(state.history(ReportPeriod.day, now).count, greaterThan(0));
    });

    test('completing stores the score; reopening clears it', () async {
      await state.saveTask(task('A', deadline: now.add(const Duration(hours: 1)), importance: 5));
      final id = state.allTasks.single.id;
      final expected = state.scoreOf(state.taskById(id)!);
      await state.completeTask(id);
      expect(state.taskById(id)!.scoreAtCompletion, expected);
      expect(state.history(ReportPeriod.day, now).count, 1);
      await state.reopenTask(id);
      expect(state.taskById(id)!.scoreAtCompletion, isNull);
      expect(state.history(ReportPeriod.day, now).count, 0);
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
    expect(back.importance, 3);
    expect(back.startAt, isNull);

    final fixed = Task.fromJson(t.copyWith(importance: 4, startAt: now).toJson());
    expect(fixed.importance, 4);
    expect(fixed.startAt, now);
  });

  test('build 1 tasks (high/medium/low priority) are migrated to importance', () {
    final old = task('Old', deadline: now).toJson()..remove('importance');
    expect(Task.fromJson({...old, 'priority': 'high'}).importance, 5);
    expect(Task.fromJson({...old, 'priority': 'medium'}).importance, 3);
    expect(Task.fromJson({...old, 'priority': 'low'}).importance, 1);
  });

  test('build 2 tasks (no allowSplit saved) can be split; the choice round-trips', () {
    final old = task('Old', deadline: now).toJson()..remove('allowSplit');
    expect(Task.fromJson(old).allowSplit, isTrue);
    final t = task('X', deadline: now).copyWith(allowSplit: false);
    expect(Task.fromJson(t.toJson()).allowSplit, isFalse);
  });

  test('settings: split default and smallest chunk are saved; old settings get defaults', () {
    const s = AppSettings(splitByDefault: false, minChunkMinutes: 45);
    final back = AppSettings.fromJson(s.toJson());
    expect(back.splitByDefault, isFalse);
    expect(back.minChunkMinutes, 45);
    final old = AppSettings.fromJson({'dayStartMinute': 480});
    expect(old.splitByDefault, isTrue);
    expect(old.minChunkMinutes, 15);
  });

  test('AppState: new tasks follow the split default; apply to all', () async {
    final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier(), clock: () => now);
    await state.load();
    expect(state.newTaskDraft().allowSplit, isTrue);
    await state.saveTask(task('A', deadline: now.add(const Duration(days: 1))));
    await state.saveTask(task('B', deadline: now.add(const Duration(days: 1))));
    await state.updateSettings(state.settings.copyWith(splitByDefault: false));
    expect(state.newTaskDraft().allowSplit, isFalse);
    expect(await state.setSplitForAll(false), 2);
    expect(state.allTasks.every((t) => !t.allowSplit), isTrue);
    expect(await state.setSplitForAll(false), 0);
  });

  group('Routine overlaps', () {
    RoutineBlock r(String name, int h, int m, int dur, [Set<int> days = const {1, 2, 3, 4, 5, 6, 7}]) =>
        RoutineBlock(id: name, name: name, startMinute: h * 60 + m, durationMinutes: dur, weekdays: days);

    test('two routines that overlap are flagged on both, with time and days', () {
      final gym = r('Gym', 17, 30, 60, {1, 3, 5});
      final tuition = r('Tuition', 18, 0, 60, {1, 3});
      final o = findRoutineOverlaps([gym, tuition]);
      final g = o['Gym']!.single;
      expect(g.other.name, 'Tuition');
      expect(g.startMinute, 18 * 60);
      expect(g.endMinute, 18 * 60 + 30);
      expect(g.minutes, 30);
      expect(g.weekdays, {1, 3}); // not Friday: no tuition then
      expect(o['Tuition']!.single.other.name, 'Gym');
    });

    test('back-to-back routines do not overlap', () {
      expect(findRoutineOverlaps([r('Zohor', 13, 15, 15), r('Lunch', 13, 30, 45)]), isEmpty);
    });

    test('same time on different days does not overlap', () {
      expect(findRoutineOverlaps([r('Class', 9, 0, 60, {1, 2}), r('Football', 9, 0, 60, {6, 7})]), isEmpty);
    });

    test('a routine running past midnight clashes with the next morning', () {
      // Monday 23:30-00:30 vs Tuesday 00:00-00:20.
      final late = r('Night shift', 23, 30, 60, {1});
      final early = r('Tahajjud', 0, 0, 20, {2});
      final o = findRoutineOverlaps([late, early]);
      final c = o['Night shift']!.single;
      expect(c.weekdays, {2});
      expect(c.startMinute, 0);
      expect(c.minutes, 20);
      // Sunday night into Monday wraps around the week.
      final sunday = r('Sunday late', 23, 0, 120, {7});
      final monday = r('Monday early', 0, 30, 30, {1});
      expect(findRoutineOverlaps([sunday, monday])['Monday early']!.single.weekdays, {1});
    });

    test('one routine inside another; several clashes are all listed', () {
      final block = r('Study block', 14, 0, 180);
      final asar = r('Asar', 16, 45, 15);
      final tea = r('Tea', 15, 0, 15);
      final o = findRoutineOverlaps([block, asar, tea]);
      expect(o['Study block']!.map((x) => x.other.name), ['Tea', 'Asar']); // by time
      expect(o['Asar']!.single.minutes, 15);
      expect(o.containsKey('Tea'), isTrue);
    });

    test('demo routine shows a clash (gym vs tuition)', () async {
      final state = AppState(repository: InMemoryRepository(), notifier: NoopNotifier(), clock: () => now);
      await state.load();
      await state.loadDemoData();
      final names = state.routineOverlaps.values.expand((l) => l).map((o) => o.other.name).toSet();
      expect(names, {'Gym', 'Tuition class'});
    });
  });
}
