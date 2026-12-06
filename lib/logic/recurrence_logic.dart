import '../models/task.dart';
import 'ids.dart';

/// When a recurring task is finished (or removed), create the next one.
/// Skips occurrences that are already in the past, so finishing a daily task
/// three days late does not create three overdue copies.
/// Returns null for non-recurring tasks.
Task? nextOccurrence(Task finished, DateTime now) {
  final r = finished.recurrence;
  if (!r.isRecurring) return null;

  var next = r.next(finished.deadline);
  var guard = 0;
  while (!next.isAfter(now) && guard++ < 1000) {
    next = r.next(next);
  }

  return Task(
    id: newId(),
    title: finished.title,
    notes: finished.notes,
    deadline: next,
    estimatedMinutes: finished.estimatedMinutes,
    importance: finished.importance,
    // A fixed start time, or the start of a time window, moves with the deadline.
    startAt: finished.startAt?.add(next.difference(finished.deadline)),
    earliestStart: finished.earliestStart?.add(next.difference(finished.deadline)),
    allowSplit: finished.allowSplit,
    recurrence: r,
    reminderMinutesBefore: finished.reminderMinutesBefore,
    createdAt: now,
    notificationId: newNotificationId(),
    seriesId: finished.seriesId ?? finished.id,
  );
}
