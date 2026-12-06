/// Checks on what the user typed in the task editor.
library;

enum WindowProblem {
  /// The earliest start is at or after the deadline.
  startNotBeforeDeadline,

  /// The time between earliest start and deadline is shorter than the task.
  tooShort,
}

/// Is "between [earliestStart] and [deadline], taking [minutes]" possible?
/// Returns null if it is.
WindowProblem? checkTimeWindow(DateTime earliestStart, DateTime deadline, int minutes) {
  if (!deadline.isAfter(earliestStart)) return WindowProblem.startNotBeforeDeadline;
  if (deadline.difference(earliestStart).inMinutes < minutes) return WindowProblem.tooShort;
  return null;
}
