import '../models/task.dart';
import 'priority_score.dart';

/// What a task list can be sorted by.
enum TaskSort {
  /// Deadline, earliest first.
  time,

  /// Priority score, highest first.
  priority,

  /// Duration, shortest first.
  duration,

  /// Importance (1-5) the user picked, highest first.
  importance;

  String get label => switch (this) {
        TaskSort.time => 'Time',
        TaskSort.priority => 'Priority score',
        TaskSort.duration => 'Duration',
        TaskSort.importance => 'Importance',
      };

  static TaskSort fromName(String? n, TaskSort fallback) =>
      TaskSort.values.firstWhere((s) => s.name == n, orElse: () => fallback);
}

/// Sort by [primary]; tasks that tie are ordered by [secondary]
/// (e.g. "by time, then by priority"). Remaining ties: title.
///
/// Ties on time are compared by calendar day when the secondary key is not
/// also time, so "time, then priority" groups tasks due the same day and
/// orders each day by priority. For the same reason, scores tie within the
/// same band of 10 (e.g. 70-79) and durations within 15 minutes.
List<Task> sortTasks(List<Task> tasks, TaskSort primary, DateTime now, {TaskSort? secondary}) {
  final second = secondary == null || secondary == primary ? null : secondary;
  final scores = {for (final t in tasks) t.id: priorityScore(t, now)};

  int compare(TaskSort key, Task a, Task b, {required bool coarse}) {
    switch (key) {
      case TaskSort.time:
        if (coarse) {
          final da = DateTime(a.deadline.year, a.deadline.month, a.deadline.day);
          final db = DateTime(b.deadline.year, b.deadline.month, b.deadline.day);
          return da.compareTo(db);
        }
        return a.deadline.compareTo(b.deadline);
      case TaskSort.priority:
        return coarse
            ? (scores[b.id]! ~/ 10).compareTo(scores[a.id]! ~/ 10)
            : scores[b.id]!.compareTo(scores[a.id]!);
      case TaskSort.duration:
        return coarse
            ? (a.plannedMinutes ~/ 15).compareTo(b.plannedMinutes ~/ 15)
            : a.plannedMinutes.compareTo(b.plannedMinutes);
      case TaskSort.importance:
        return b.importance.compareTo(a.importance);
    }
  }

  return List.of(tasks)
    ..sort((a, b) {
      var c = compare(primary, a, b, coarse: second != null);
      if (c != 0) return c;
      if (second != null) {
        c = compare(second, a, b, coarse: false);
        if (c != 0) return c;
      }
      c = a.deadline.compareTo(b.deadline);
      return c != 0 ? c : a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
}
