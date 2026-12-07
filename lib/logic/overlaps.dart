import '../models/routine_block.dart';
import '../models/task.dart';

/// One clash: [task] overlaps either [otherTask] or [routine] during
/// [start]..[end].
class Overlap {
  final Task task;
  final Task? otherTask;
  final RoutineBlock? routine;
  final DateTime start;
  final DateTime end;

  const Overlap({
    required this.task,
    this.otherTask,
    this.routine,
    required this.start,
    required this.end,
  });

  String get otherName => otherTask?.title ?? routine!.name;
  int get minutes => end.difference(start).inMinutes;
}

/// Finds pending tasks whose time slots overlap each other or a routine block.
///
/// Only tasks with a fixed start time can overlap: flexible tasks are placed
/// by the planner into free time, so they never clash. A task occupies
/// startAt .. startAt + duration.
///
/// Routine occurrences skipped for a date ([RoutineBlock.skippedDates]) do
/// not count as a clash on that date.
///
/// Returns overlaps by task id. A clash between two tasks is listed under
/// both of them.
Map<String, List<Overlap>> findOverlaps(List<Task> tasks, List<RoutineBlock> routines) {
  final fixed = tasks.where((t) => t.isPending && t.hasFixedStart).toList()
    ..sort((a, b) => a.startAt!.compareTo(b.startAt!));
  final result = <String, List<Overlap>>{};
  void add(Overlap o) => (result[o.task.id] ??= []).add(o);

  for (var i = 0; i < fixed.length; i++) {
    final a = fixed[i];
    final aEnd = a.fixedEnd!;

    // Task vs task. The list is sorted by start, so stop at the first task
    // that starts after this one ends.
    for (var j = i + 1; j < fixed.length; j++) {
      final b = fixed[j];
      if (!b.startAt!.isBefore(aEnd)) break;
      final end = b.fixedEnd!.isBefore(aEnd) ? b.fixedEnd! : aEnd;
      add(Overlap(task: a, otherTask: b, start: b.startAt!, end: end));
      add(Overlap(task: b, otherTask: a, start: b.startAt!, end: end));
    }

    // Task vs routine. Routines that can happen during a task (e.g. a prayer
    // during an outing) are not a clash; see [routinesDuring].
    for (final s in _routinesIn(a.startAt!, aEnd, routines.where((r) => !r.allowTaskOverlap))) {
      add(Overlap(task: a, routine: s.routine, start: s.start, end: s.end));
    }
  }
  return result;
}

/// A routine that falls inside a task's time: [start]..[end] is the shared part.
class SharedRoutine {
  final RoutineBlock routine;
  final DateTime start;
  final DateTime end;
  const SharedRoutine(this.routine, this.start, this.end);
}

/// Routines marked "can overlap with tasks" that fall inside [start]..[end]
/// (e.g. Solat Asar during a 4–6 PM outing). Shown as a note, not a warning.
List<SharedRoutine> routinesDuring(DateTime start, DateTime end, List<RoutineBlock> routines) =>
    _routinesIn(start, end, routines.where((r) => r.allowTaskOverlap));

/// Every routine occurrence that overlaps [start]..[end], on every day it
/// touches. Occurrences skipped for a date don't appear on that date.
List<SharedRoutine> _routinesIn(DateTime start, DateTime end, Iterable<RoutineBlock> routines) {
  final out = <SharedRoutine>[];
  // Start a day early: a routine that runs past midnight can reach into today.
  var day = DateTime(start.year, start.month, start.day - 1);
  while (day.isBefore(end)) {
    for (final r in routines.where((r) => r.occursOn(day) && !r.isSkippedOn(day))) {
      final rs = r.startOn(day), re = r.endOn(day);
      if (rs.isBefore(end) && re.isAfter(start)) {
        out.add(SharedRoutine(r, rs.isAfter(start) ? rs : start, re.isBefore(end) ? re : end));
      }
    }
    day = DateTime(day.year, day.month, day.day + 1);
  }
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
}

/// One clash between two routine blocks: [routine] overlaps [other] from
/// [startMinute] to [endMinute] (minutes after midnight; [endMinute] can be
/// past 1440 if the clash runs past midnight) on [weekdays] (1 = Mon … 7 = Sun,
/// the day the clash starts).
class RoutineOverlap {
  final RoutineBlock routine;
  final RoutineBlock other;
  final int startMinute;
  final int endMinute;
  final Set<int> weekdays;

  const RoutineOverlap({
    required this.routine,
    required this.other,
    required this.startMinute,
    required this.endMinute,
    required this.weekdays,
  });

  int get minutes => endMinute - startMinute;

  /// True only on a weekday the clash happens AND neither routine is
  /// skipped for that date — skipping one routine for a day also silences
  /// the clash for that day.
  bool occursOn(DateTime day) =>
      weekdays.contains(day.weekday) && !routine.isSkippedOn(day) && !other.isSkippedOn(day);
}

/// Finds routine blocks that overlap each other on a day they both happen.
///
/// Times are compared across the whole week, so a block that runs past
/// midnight (e.g. 23:30 for 60 min on Monday) also clashes with an early
/// block on the next day. Back-to-back blocks (one ends 13:30, the next
/// starts 13:30) do not count. A clash is listed under both routines, with
/// the weekdays it happens on.
Map<String, List<RoutineOverlap>> findRoutineOverlaps(List<RoutineBlock> routines) {
  const day = 24 * 60, week = 7 * day;
  final result = <String, List<RoutineOverlap>>{};

  for (var i = 0; i < routines.length; i++) {
    for (var j = i + 1; j < routines.length; j++) {
      final a = routines[i], b = routines[j];
      if (a.durationMinutes <= 0 || b.durationMinutes <= 0) continue;
      // (start, end) minute-of-day of the clash -> weekdays it starts on.
      final clashes = <(int, int), Set<int>>{};
      for (final wa in a.weekdays) {
        final aStart = (wa - 1) * day + a.startMinute;
        final aEnd = aStart + a.durationMinutes;
        for (final wb in b.weekdays) {
          for (final shift in const [-week, 0, week]) {
            final bStart = (wb - 1) * day + b.startMinute + shift;
            final bEnd = bStart + b.durationMinutes;
            final s = aStart > bStart ? aStart : bStart;
            final e = aEnd < bEnd ? aEnd : bEnd;
            if (s >= e) continue;
            final startOfWeek = ((s % week) + week) % week;
            final weekday = startOfWeek ~/ day + 1;
            final startMin = startOfWeek % day;
            (clashes[(startMin, startMin + (e - s))] ??= <int>{}).add(weekday);
          }
        }
      }
      for (final entry in clashes.entries) {
        final (s, e) = entry.key;
        (result[a.id] ??= []).add(RoutineOverlap(
            routine: a, other: b, startMinute: s, endMinute: e, weekdays: entry.value));
        (result[b.id] ??= []).add(RoutineOverlap(
            routine: b, other: a, startMinute: s, endMinute: e, weekdays: entry.value));
      }
    }
  }
  for (final list in result.values) {
    list.sort((x, y) => x.startMinute.compareTo(y.startMinute));
  }
  return result;
}