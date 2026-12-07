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

  /// A future copy of a recurring task that doesn't exist yet (it is created
  /// when the current copy is done). Shown so the schedule is realistic, but
  /// it can't be edited or completed.
  final bool preview;

  const ScheduledSlot.task(Task this.task, this.start, this.end, {this.preview = false})
      : routine = null;
  const ScheduledSlot.routine(RoutineBlock this.routine, this.start, this.end)
      : task = null,
        preview = false;

  bool get isRoutine => routine != null;
  String get title => task?.title ?? routine!.name;
  int get minutes => end.difference(start).inMinutes;
}

/// The result of planning: when each pending task is expected to be worked on.
class Plan {
  final DateTime now;

  /// First day after the planning window (exclusive).
  final DateTime horizonEnd;

  /// Task parts and routines in time order.
  final List<ScheduledSlot> slots;

  /// When each task is expected to be finished, by task id.
  final Map<String, DateTime> finishTimes;

  /// Tasks whose deadline is still ahead but will not be finished in time.
  final List<Task> atRisk;

  /// Tasks whose deadline has already passed.
  final List<Task> overdue;

  /// Tasks that did not fit anywhere in the planning window. For a task that
  /// can't be split, this means no free block was long enough.
  final List<Task> unscheduled;

  const Plan({
    required this.now,
    required this.horizonEnd,
    required this.slots,
    required this.finishTimes,
    required this.atRisk,
    required this.overdue,
    required this.unscheduled,
  });

  bool isAtRisk(String taskId) => atRisk.any((t) => t.id == taskId);

  /// Number of days in the planning window, starting today.
  int get days {
    final today = DateTime(now.year, now.month, now.day);
    return DateTime.utc(horizonEnd.year, horizonEnd.month, horizonEnd.day)
        .difference(DateTime.utc(today.year, today.month, today.day))
        .inDays;
  }

  /// The last day that has any task planned (today if none).
  DateTime get lastTaskDay {
    DateTime? last;
    for (final s in slots) {
      if (!s.isRoutine && (last == null || s.start.isAfter(last))) last = s.start;
    }
    final d = last ?? now;
    return DateTime(d.year, d.month, d.day);
  }

  List<ScheduledSlot> slotsOn(DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    return slots.where((s) => s.start.isBefore(end) && s.end.isAfter(start)).toList();
  }

  /// Total task minutes planned for [day].
  int taskMinutesOn(DateTime day) =>
      slotsOn(day).where((s) => !s.isRoutine).fold(0, (sum, s) => sum + s.minutes);

  /// Number of different tasks with time planned on [day] (a task split into
  /// chunks counts once).
  int taskCountOn(DateTime day) =>
      slotsOn(day).where((s) => !s.isRoutine).map((s) => s.task!.id).toSet().length;
}

/// Places pending tasks into the free time between routine blocks.
///
/// Rules:
/// * The window runs from now to the latest pending deadline (at least
///   [minHorizonDays], at most [maxHorizonDays] days).
/// * Tasks with a fixed start time stay at that time (they may overlap;
///   see logic/overlaps.dart). Flexible tasks are planned around them.
/// * Only between the day start/end in [AppSettings].
/// * Routine blocks are never used for tasks, except routines marked
///   [RoutineBlock.allowTaskOverlap] (e.g. a prayer that can be done during
///   an outing): those don't block any time.
/// * A routine skipped for a date ([RoutineBlock.skippedDates]) does not
///   appear on that date and doesn't block its time there; future days are
///   unaffected.
/// * A task with an earliest start ([Task.earliestStart]) is only placed
///   between that time and its deadline window (never before it).
/// * Earliest deadline first (overdue first); ties go to the higher priority score.
///   Earliest-deadline-first is the textbook way to keep the most tasks on time.
/// * A task with [Task.allowSplit] may be split across gaps (e.g. 30 min before
///   lunch, 30 after), in pieces of at least [AppSettings.minChunkMinutes].
///   Otherwise it goes into the first free block long enough for all of it.
/// * Recurring tasks: future copies inside the window are planned too
///   (as preview slots), so the time they need is reserved.
///
/// The plan always starts from "now", so when a task takes longer than
/// expected, every later task shifts automatically on the next rebuild.
class Planner {
  static const minHorizonDays = 14;
  static const maxHorizonDays = 60;

  /// Upper limit on preview copies per recurring task (performance guard).
  static const _maxPreviewsPerTask = 120;

  static Plan build({
    required List<Task> tasks,
    required List<RoutineBlock> routines,
    required AppSettings settings,
    required DateTime now,
    int? horizonDays,
  }) {
    final start = _roundUp(now, 5);
    final today = DateTime(now.year, now.month, now.day);
    final dayStart = settings.dayStartMinute;
    final dayEnd = settings.dayEndMinute > dayStart ? settings.dayEndMinute : 24 * 60;
    final minChunk = math.max(5, settings.minChunkMinutes);

    final pending = tasks.where((t) => t.isPending).toList();
    final days = horizonDays ?? _horizonFor(pending, today);
    final horizonEnd = DateTime(today.year, today.month, today.day + days);

    // Future copies of recurring tasks inside the window.
    final previews = <Task>[];
    final availableFrom = <String, DateTime>{};
    for (final t in pending.where((t) => t.recurrence.isRecurring)) {
      var prev = t;
      for (var k = 1; k <= _maxPreviewsPerTask; k++) {
        final next = t.recurrence.next(prev.deadline);
        if (!next.isAfter(prev.deadline) || !next.isBefore(horizonEnd)) break;
        final shift = next.difference(prev.deadline);
        final windowStart = prev.earliestStart?.add(shift);
        // Not before the previous copy is due, nor before its own window.
        availableFrom['${t.id}@$k'] =
            windowStart != null && windowStart.isAfter(prev.deadline) ? windowStart : prev.deadline;
        prev = Task(
          id: '${t.id}@$k',
          title: t.title,
          deadline: next,
          estimatedMinutes: t.estimatedMinutes,
          importance: t.importance,
          startAt: prev.startAt?.add(shift),
          earliestStart: windowStart,
          allowSplit: t.allowSplit,
          recurrence: t.recurrence,
          createdAt: t.createdAt,
          notificationId: t.notificationId,
          seriesId: t.seriesId ?? t.id,
        );
        previews.add(prev);
      }
    }
    // Tasks limited to a window ("between 2 PM and 6 PM").
    for (final t in pending.where((t) => t.hasWindow)) {
      availableFrom[t.id] = t.earliestStart!;
    }
    final previewIds = {for (final p in previews) p.id};
    final all = [...pending, ...previews];

    final slots = <ScheduledSlot>[];
    final finishTimes = <String, DateTime>{};
    final atRisk = <Task>[], overdue = <Task>[], unscheduled = <Task>[];

    void report(Task t, int remaining, DateTime? finish) {
      if (previewIds.contains(t.id)) return; // previews only reserve time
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

    // Tasks with a fixed start time stay exactly where the user put them.
    final fixed = all.where((t) => t.hasFixedStart).toList();
    for (final t in fixed) {
      slots.add(ScheduledSlot.task(t, t.startAt!, t.fixedEnd!, preview: previewIds.contains(t.id)));
      report(t, 0, t.fixedEnd!);
    }

    // Free time, day by day: the window minus routines and fixed tasks.
    final free = <_Interval>[];
    for (var d = 0; d < days; d++) {
      final day = DateTime(today.year, today.month, today.day + d);
      final windowStart = day.add(Duration(minutes: dayStart));
      final windowEnd = day.add(Duration(minutes: dayEnd));

      // A routine skipped for this date is simply not there today.
      final routinesToday =
          routines.where((r) => r.occursOn(day) && !r.isSkippedOn(day));
      for (final r in routinesToday) {
        slots.add(ScheduledSlot.routine(r, r.startOn(day), r.endOn(day)));
      }

      final busy = <_Interval>[
        // Routines that can happen during a task don't block time.
        for (final r in routinesToday.where((r) => !r.allowTaskOverlap))
          _Interval(r.startOn(day), r.endOn(day)),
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

    final flexible = all.where((t) => !t.hasFixedStart).toList()
      ..sort((a, b) {
        final c = a.deadline.compareTo(b.deadline);
        if (c != 0) return c;
        final p = priorityScore(b, now).compareTo(priorityScore(a, now));
        return p != 0 ? p : a.createdAt.compareTo(b.createdAt);
      });

    /// Marks [from]..[to] inside free[i] as used. Returns the index of the
    /// first free interval after the used part.
    int use(int i, DateTime from, DateTime to) {
      final iv = free[i];
      if (from.isAfter(iv.start)) {
        // Used from the middle: keep the part before, and the part after.
        free[i] = _Interval(iv.start, from);
        if (iv.end.isAfter(to)) {
          free.insert(i + 1, _Interval(to, iv.end));
        }
        return i + 1;
      }
      iv.start = to;
      if (iv.minutes <= 0) {
        free.removeAt(i);
        return i;
      }
      return i;
    }

    for (final t in flexible) {
      final isPreview = previewIds.contains(t.id);
      // A future copy of a recurring task is not planned before the previous
      // copy is due (it doesn't exist until then). A task with a window is
      // not planned before its earliest start.
      final earliest = availableFrom[t.id];
      DateTime fromIn(_Interval iv) =>
          earliest != null && earliest.isAfter(iv.start) ? earliest : iv.start;
      int availableIn(_Interval iv) => iv.end.difference(fromIn(iv)).inMinutes;

      var remaining = math.max(5, t.plannedMinutes);
      DateTime? finish;

      if (t.allowSplit) {
        // Fill the earliest gaps, skipping ones shorter than a chunk
        // (unless the rest of the task fits in it).
        var i = 0;
        while (remaining > 0 && i < free.length) {
          final iv = free[i];
          final available = availableIn(iv);
          if (available <= 0 || available < math.min(minChunk, remaining)) {
            i++;
            continue;
          }
          final from = fromIn(iv);
          var take = math.min(available, remaining);
          // Don't leave a tail shorter than a chunk: stop earlier so the
          // last piece is a full chunk, or look for a gap that fits it all.
          final left = remaining - take;
          if (left > 0 && left < minChunk) {
            final shorter = remaining - minChunk;
            if (shorter < minChunk) {
              i++;
              continue;
            }
            take = shorter;
          }
          final to = from.add(Duration(minutes: take));
          slots.add(ScheduledSlot.task(t, from, to, preview: isPreview));
          remaining -= take;
          finish = to;
          i = use(i, from, to);
        }
      } else {
        // One continuous block: the first gap long enough for all of it.
        final i = free.indexWhere((iv) => availableIn(iv) >= remaining);
        if (i >= 0) {
          final from = fromIn(free[i]);
          final to = from.add(Duration(minutes: remaining));
          slots.add(ScheduledSlot.task(t, from, to, preview: isPreview));
          finish = to;
          remaining = 0;
          use(i, from, to);
        }
      }
      report(t, remaining, finish);
    }

    slots.sort((a, b) => a.start.compareTo(b.start));
    return Plan(
      now: now,
      horizonEnd: horizonEnd,
      slots: slots,
      finishTimes: finishTimes,
      atRisk: atRisk,
      overdue: overdue,
      unscheduled: unscheduled,
    );
  }

  /// Days from today through the latest deadline / fixed end, plus one spare
  /// day, kept between [minHorizonDays] and [maxHorizonDays].
  static int _horizonFor(List<Task> pending, DateTime today) {
    var latest = today;
    for (final t in pending) {
      if (t.deadline.isAfter(latest)) latest = t.deadline;
      final e = t.fixedEnd;
      if (e != null && e.isAfter(latest)) latest = e;
    }
    final d = DateTime.utc(latest.year, latest.month, latest.day)
            .difference(DateTime.utc(today.year, today.month, today.day))
            .inDays +
        2;
    return d.clamp(minHorizonDays, maxHorizonDays);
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
  DateTime start;
  final DateTime end;
  _Interval(this.start, this.end);
  int get minutes => end.difference(start).inMinutes;
}