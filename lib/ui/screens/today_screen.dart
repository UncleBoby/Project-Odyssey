import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/overlaps.dart';
import '../../logic/planner.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/badges.dart';
import '../widgets/task_actions.dart';

/// The day plan: routines plus tasks placed in the gaps, for the next few days.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  static const _daysShown = 3;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = state.now;
    final plan = state.plan;
    final overlaps = state.overlaps;
    final today = DateTime(now.year, now.month, now.day);

    final children = <Widget>[];
    if (plan.overdue.isNotEmpty) {
      children.add(Card(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: ListTile(
          leading: const Icon(Icons.history, color: AppTheme.atRiskColor),
          title: Text('${plan.overdue.length} overdue task${plan.overdue.length == 1 ? '' : 's'}'),
          subtitle: const Text('Scheduled first below. Postpone or drop them if they no longer matter.'),
        ),
      ));
    }

    for (var d = 0; d < _daysShown; d++) {
      final day = DateTime(today.year, today.month, today.day + d);
      final slots = plan.slotsOn(day).where((s) => d > 0 || s.end.isAfter(now)).toList();
      final taskMinutes = plan.taskMinutesOn(day);
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Row(children: [
          Expanded(child: Text(formatDayHeader(day, now), style: Theme.of(context).textTheme.titleMedium)),
          Text('${formatMinutes(taskMinutes)} of tasks', style: Theme.of(context).textTheme.bodySmall),
        ]),
      ));
      if (slots.isEmpty) {
        children.add(const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text('Nothing planned.'),
        ));
      }
      for (final s in slots) {
        children.add(_SlotTile(
          slot: s,
          plan: plan,
          now: now,
          score: s.task == null ? null : state.scoreOf(s.task!),
          overlaps: s.task == null ? const [] : overlaps[s.task!.id] ?? const [],
        ));
      }
    }

    if (plan.unscheduled.isNotEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text("Doesn't fit in the next 2 weeks", style: Theme.of(context).textTheme.titleMedium),
      ));
      for (final t in plan.unscheduled) {
        children.add(ListTile(title: Text(t.title), subtitle: Text(formatMinutes(t.plannedMinutes))));
      }
    }

    return ListView(padding: const EdgeInsets.only(bottom: 24), children: children);
  }
}

class _SlotTile extends StatelessWidget {
  final ScheduledSlot slot;
  final Plan plan;
  final DateTime now;
  final int? score;
  final List<Overlap> overlaps;
  const _SlotTile({
    required this.slot,
    required this.plan,
    required this.now,
    this.score,
    this.overlaps = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final task = slot.task;
    final color = slot.isRoutine ? AppTheme.routineColor : AppTheme.scoreColor(score ?? 0);
    final atRisk = task != null && (plan.isAtRisk(task.id) || task.isOverdue(now));
    final isNow = !slot.start.isAfter(now) && slot.end.isAfter(now);

    return InkWell(
      onTap: task == null ? null : () => _showTaskActions(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 72,
            child: Text(formatTime(slot.start),
                style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: isNow ? FontWeight.bold : null)),
          ),
          Container(width: 4, height: 40, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (overlaps.isNotEmpty) ...[
                  const Icon(Icons.warning_amber_rounded, size: 18, color: AppTheme.overlapColor),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(slot.title,
                      style: slot.isRoutine
                          ? theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)
                          : theme.textTheme.bodyLarge),
                ),
              ]),
              Text(
                [
                  '${formatTime(slot.start)} – ${formatTime(slot.end)}',
                  if (slot.isRoutine) 'routine',
                  if (task != null && task.hasFixedStart) 'fixed',
                  if (score != null) 'score $score',
                  if (task != null) 'due ${formatDeadline(task.deadline, now)}',
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(color: atRisk ? AppTheme.atRiskColor : null),
              ),
              if (overlaps.isNotEmpty) OverlapWarning(overlaps: overlaps),
            ]),
          ),
          if (isNow) Chip(label: const Text('Now'), visualDensity: VisualDensity.compact),
        ]),
      ),
    );
  }

  void _showTaskActions(BuildContext context) {
    final task = slot.task!;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(task.title), subtitle: Text('Estimated ${formatMinutes(task.plannedMinutes)}')),
          ListTile(
            leading: const Icon(Icons.check),
            title: const Text('Mark done'),
            onTap: () {
              Navigator.pop(ctx);
              completeTaskFlow(context, task);
            },
          ),
          ListTile(
            leading: const Icon(Icons.more_time),
            title: const Text('Taking longer than expected'),
            onTap: () {
              Navigator.pop(ctx);
              addTimeFlow(context, task);
            },
          ),
          ListTile(
            leading: const Icon(Icons.schedule),
            title: const Text('Postpone'),
            onTap: () {
              Navigator.pop(ctx);
              postponeFlow(context, task);
            },
          ),
        ]),
      ),
    );
  }
}
