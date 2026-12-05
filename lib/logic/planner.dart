import 'dart:math' as math;

import '../models/app_settings.dart';
import '../models/routine_block.dart';
import '../models/task.dart';
import 'priority_score.dart';

/// One block of time in the schedule: either part of a task or a routine.
class ScheduledSlot {
  final Task? task;
  final RoutineBlock? routine;
  final DateTime start;
  final DateTime end;

  const ScheduledSlot.task(Task this.task, this.start, this.end) : routine = null;
  const ScheduledSlot.routine(RoutineBlock this.routine, this.start, this.end) : task = null;

  bool get isRoutine => routine != null;
  String get title => task?.title ?? routine!.name;
  int get minutes => end.difference(start).inMinutes;
}

/// The result of planning: when each pending task is expected to be worked on.
class Plan {
  final DateTime now;

  /// Task parts and routines in time order.
  final List<ScheduledSlot> slots;

  /// When each task is expected to be finished, by task id.
  final Map<String, DateTime> finishTimes;

  /// Tasks whose deadline is still ahead but will not be finished in time.
  final List<Task> atRisk;

  /// Tasks whose deadline has already passed.
  final List<Task> overdue;

  /// Tasks that did not fit anywhere in the planning window.
  final List<Task> unscheduled;

  const Plan({
    required this.now,
    required this.slots,
    required this.finishTimes,
    required this.atRisk,
    required this.overdue,
    required this.unscheduled,
  });

  bool isAtRisk(String taskId) => atRisk.any((t) => t.id == taskId);

  List<ScheduledSlot> slotsOn(DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    return slots.where((s) => s.start.isBefore(end) && s.end.isAfter(start)).toList();
  }

  /// Total task minutes planned for [day].
  int taskMinutesOn(DateTime day) =>
      slotsOn(day).where((s) => !s.isRoutine).fold(0, (sum, s) => sum + s.minutes);
}

/// Places pending tasks into the free time between routine blocks.
///
/// Rules:
/// * Tasks with a fixed start time stay at that time (they may overlap;
///   see logic/overlaps.dart). Flexible tasks are planned around them.
/// * Only between the day start/end in [AppSettings], from "now" onward.
/// * Routine blocks are never used for tasks.
/// * Earliest deadline first (overdue first); ties go to the higher priority score.
///   Earliest-deadline-first is the textbook way to keep the most tasks on time.
/// * A task may be split across gaps (e.g. 30 min before lunch, 30 after).
///
/// The plan always starts from "now", so when a task takes longer than
/// expected, every later task shifts automatically on the next rebuild.
class Planner {
  /// Smallest piece a task is split into.
  static const minChunkMinutes = 15;

  static Plan build({
    required List<Task> tasks,
    required List<RoutineBlock> routines,
    required AppSettings settings,
    required DateTime now,
    int horizonDays = 14,
  }) {
    final start = _roundUp(now, 5);
    final today = DateTime(now.year, now.month, now.day);
    final dayStart = settings.dayStartMinute;
    final dayEnd = settings.dayEndMinute > dayStart ? settings.dayEndMinute : 24 * 60;

    final slots = <ScheduledSlot>[];
    final free = <_Interval>[];
    final finishTimes = <String, DateTime>{};
    final atRisk = <Task>[], overdue = <Task>[], unscheduled = <Task>[];

    // Tasks with a fixed start time stay exactly where the user put them.
    final fixed = tasks.where((t) => t.isPending && t.hasFixedStart).toList();
    for (final t in fixed) {
      slots.add(ScheduledSlot.task(t, t.startAt!, t.fixedEnd!));
      finishTimes[t.id] = t.fixedEnd!;
      if (t.deadline.isBefore(now)) {
        overdue.add(t);
      } else if (t.fixedEnd!.isAfter(t.deadline)) {
        atRisk.add(t);
      }
    }

    for (var d = 0; d < horizonDays; d++) {
      final day = DateTime(today.year, today.month, today.day + d);
      final windowStart = day.add(Duration(minutes: dayStart));
      final windowEnd = day.add(Duration(minutes: dayEnd));

      final routinesToday = routines.where((r) => r.occursOn(day));
      for (final r in routinesToday) {
        slots.add(ScheduledSlot.routine(r, r.startOn(day), r.endOn(day)));
      }

      // Busy time = routines + fixed-time tasks. Free time = the rest.
      final busy = <_Interval>[
        for (final r in routinesToday) _Interval(r.startOn(day), r.endOn(day)),
        for (final t in fixed)
          if (t.startAt!.isBefore(windowEnd) && t.fixedEnd!.isAfter(windowStart))
            _Interval(t.startAt!, t.fixedEnd!),
      ]..sort((a, b) => a.start.compareTo(b.start));

      var cursor = _max(windowStart, start);
      for (final b in busy) {
        if (b.start.isAfter(cursor)) free.add(_Interval(cursor, _min(b.start, windowEnd)));
        cursor = _max(cursor, b.end);
      }
      if (windowEnd.isAfter(cursor)) free.add(_Interval(cursor, windowEnd));
    }
    free.removeWhere((i) => !i.end.isAfter(i.start));

    final flexible = tasks.where((t) => t.isPending && !t.hasFixedStart).toList()
      ..sort((a, b) {
        final c = a.deadline.compareTo(b.deadline);
        if (c != 0) return c;
        final p = priorityScore(b, now).compareTo(priorityScore(a, now));
        return p != 0 ? p : a.createdAt.compareTo(b.createdAt);
      });

    var fi = 0; // index of the current free interval
    DateTime? cursor; // position inside it

    for (final t in flexible) {
      var remaining = math.max(5, t.plannedMinutes);
      DateTime? finish;
      while (remaining > 0 && fi < free.length) {
        final iv = free[fi];
        final from = cursor ?? iv.start;
        final available = iv.end.difference(from).inMinutes;
        // Skip gaps too short to be useful (< 15 min) unless the rest fits.
        if (available <= 0 || available < math.min(minChunkMinutes, remaining)) {
          fi++;
          cursor = null;
          continue;
        }
        final take = math.min(available, remaining);
        final to = from.add(Duration(minutes: take));
        slots.add(ScheduledSlot.task(t, from, to));
        remaining -= take;
        finish = to;
        if (to.isBefore(iv.end)) {
          cursor = to;
        } else {
          fi++;
          cursor = null;
        }
      }

      if (t.deadline.isBefore(now)) {
        overdue.add(t);
      } else if (remaining > 0 || finish == null || finish.isAfter(t.deadline)) {
        atRisk.add(t);
      }
      if (remaining > 0 || finish == null) {
        unscheduled.add(t);
      } else {
        finishTimes[t.id] = finish;
      }
    }

    slots.sort((a, b) => a.start.compareTo(b.start));
    return Plan(
      now: now,
      slots: slots,
      finishTimes: finishTimes,
      atRisk: atRisk,
      overdue: overdue,
      unscheduled: unscheduled,
    );
  }

  static DateTime _roundUp(DateTime t, int minutes) {
    final base = DateTime(t.year, t.month, t.day, t.hour, t.minute);
    final extra = (minutes - base.minute % minutes) % minutes;
    final bumped = (t.second > 0 || t.millisecond > 0) && extra == 0 ? minutes : extra;
    return base.add(Duration(minutes: bumped));
  }

  static DateTime _max(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
  static DateTime _min(DateTime a, DateTime b) => a.isBefore(b) ? a : b;
}

class _Interval {
  final DateTime start;
  final DateTime end;
  _Interval(this.start, this.end);
}
