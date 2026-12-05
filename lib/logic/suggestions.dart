import 'package:intl/intl.dart';

import '../models/app_settings.dart';
import '../models/priority.dart';
import '../models/routine_block.dart';
import '../models/task.dart';
import 'planner.dart';

/// "You could drop this task" — shown in a Keep / Remove dialog.
class DropSuggestion {
  final Task task;
  final String reason;

  /// How many at-risk tasks would be back on time if this one is removed.
  final int fixes;

  const DropSuggestion(this.task, this.reason, {this.fixes = 0});
}

/// After the user taps "Keep", don't suggest that task again for this long.
const keepSnooze = Duration(hours: 24);

/// Suggests which tasks to drop when there is more work than free time.
///
/// 1. Build the plan. If some tasks will miss their deadline (at risk):
///    repeatedly pick the task whose removal puts the most tasks back on
///    time, preferring low priority, often-postponed and least urgent tasks.
///    High-priority tasks are never suggested.
/// 2. If nothing is at risk, suggest tasks that look abandoned:
///    postponed 3+ times, or overdue for more than 2 days.
List<DropSuggestion> suggestDrops({
  required List<Task> tasks,
  required List<RoutineBlock> routines,
  required AppSettings settings,
  required DateTime now,
  int max = 3,
}) {
  final pending = tasks.where((t) => t.isPending).toList();
  bool eligible(Task t) =>
      t.priority != Priority.high &&
      (t.keptAt == null || now.difference(t.keptAt!) > keepSnooze);

  Plan planFor(List<Task> ts) =>
      Planner.build(tasks: ts, routines: routines, settings: settings, now: now);

  final result = <DropSuggestion>[];
  var current = List.of(pending);
  var plan = planFor(current);

  while (result.length < max && plan.atRisk.isNotEmpty) {
    final latestRisk =
        plan.atRisk.map((t) => t.deadline).reduce((a, b) => a.isAfter(b) ? a : b);
    final candidates =
        current.where((t) => eligible(t) && !t.deadline.isAfter(latestRisk)).toList();

    _Option? best;
    for (final c in candidates) {
      final without = current.where((t) => t.id != c.id).toList();
      final p = planFor(without);
      final fixes = plan.atRisk.length - p.atRisk.length;
      if (fixes <= 0) continue;
      final option = _Option(c, fixes, without, p);
      if (best == null || option.betterThan(best)) best = option;
    }
    if (best == null) break;

    final c = best.task;
    final wasAtRisk = plan.isAtRisk(c.id);
    final saved = plan.atRisk.where((t) => t.id != c.id && !best!.plan.isAtRisk(t.id)).toList();
    final when = DateFormat('EEE h:mm a').format(c.deadline);
    final parts = <String>[
      if (wasAtRisk) "Won't fit before its deadline ($when).",
      if (saved.isNotEmpty)
        'Removing it frees ${c.plannedMinutes} min so '
            '${saved.length == 1 ? '"${saved.first.title}"' : '${saved.length} other tasks'} '
            'can finish on time.',
      '${c.priority.label} priority.',
      if (c.postponeCount > 0) 'Postponed ${c.postponeCount}×.',
    ];
    result.add(DropSuggestion(c, parts.join(' '), fixes: best.fixes));
    current = best.remaining;
    plan = best.plan;
  }

  if (result.isEmpty) {
    final stale = pending.where((t) =>
        eligible(t) &&
        (t.postponeCount >= 3 || now.difference(t.deadline) > const Duration(days: 2)));
    for (final t in stale.take(max)) {
      final reason = t.postponeCount >= 3
          ? 'Postponed ${t.postponeCount} times. Still worth keeping?'
          : 'Overdue for ${now.difference(t.deadline).inDays} days. Still worth keeping?';
      result.add(DropSuggestion(t, reason));
    }
  }
  return result;
}

class _Option {
  final Task task;
  final int fixes;
  final List<Task> remaining;
  final Plan plan;
  _Option(this.task, this.fixes, this.remaining, this.plan);

  /// Lowest priority first, then most tasks fixed, then most postponed,
  /// then least urgent (latest deadline).
  bool betterThan(_Option o) {
    if (task.priority != o.task.priority) return task.priority.index < o.task.priority.index;
    if (fixes != o.fixes) return fixes > o.fixes;
    if (task.postponeCount != o.task.postponeCount) {
      return task.postponeCount > o.task.postponeCount;
    }
    return task.deadline.isAfter(o.task.deadline);
  }
}
