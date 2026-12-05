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

    // Task vs routine, on every day the task touches.
    var day = DateTime(a.startAt!.year, a.startAt!.month, a.startAt!.day);
    while (day.isBefore(aEnd)) {
      for (final r in routines.where((r) => r.occursOn(day))) {
        final rs = r.startOn(day), re = r.endOn(day);
        if (rs.isBefore(aEnd) && re.isAfter(a.startAt!)) {
          add(Overlap(
            task: a,
            routine: r,
            start: rs.isAfter(a.startAt!) ? rs : a.startAt!,
            end: re.isBefore(aEnd) ? re : aEnd,
          ));
        }
      }
      day = DateTime(day.year, day.month, day.day + 1);
    }
  }
  return result;
}
