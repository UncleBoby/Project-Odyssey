import '../models/task.dart';

enum TaskSort {
  smart,
  deadline,
  duration,
  priority;

  String get label => switch (this) {
        TaskSort.smart => 'Smart',
        TaskSort.deadline => 'Deadline',
        TaskSort.duration => 'Duration',
        TaskSort.priority => 'Priority',
      };
}

/// Returns a new sorted list. Ties are broken by deadline, then title.
List<Task> sortTasks(List<Task> tasks, TaskSort sort, DateTime now) {
  int byDeadline(Task a, Task b) => a.deadline.compareTo(b.deadline);
  int byTitle(Task a, Task b) => a.title.toLowerCase().compareTo(b.title.toLowerCase());

  final Comparator<Task> primary = switch (sort) {
    TaskSort.deadline => byDeadline,
    // Shortest first: quick wins.
    TaskSort.duration => (a, b) => a.plannedMinutes.compareTo(b.plannedMinutes),
    // Highest first.
    TaskSort.priority => (a, b) => b.priority.index.compareTo(a.priority.index),
    TaskSort.smart => (a, b) => smartScore(a, now).compareTo(smartScore(b, now)),
  };

  return List.of(tasks)
    ..sort((a, b) {
      final c = primary(a, b);
      if (c != 0) return c;
      final d = byDeadline(a, b);
      return d != 0 ? d : byTitle(a, b);
    });
}

/// Lower = do sooner. Based on "slack": hours left before you must start,
/// shrunk for important tasks so they float up.
double smartScore(Task t, DateTime now) {
  final slackHours = t.deadline.difference(now).inMinutes / 60 - t.plannedMinutes / 60;
  final w = t.priority.weight.toDouble();
  return slackHours >= 0 ? slackHours / w : slackHours * w;
}
