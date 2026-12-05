import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/overlaps.dart';
import '../../logic/planner.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/badges.dart';
import '../widgets/task_actions.dart';

/// The plan, day by day: routines plus tasks placed in the gaps. Shows every
/// day up to the last planned task (the planner looks up to 60 days ahead).
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  /// First day shown, as days after today (day navigation).
  int _from = 0;

  /// Always show at least this many days, even if they have no tasks.
  static const _minDays = 3;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = state.now;
    final plan = state.plan;
    final overlaps = state.overlaps;
    final routineOverlaps = state.routineOverlaps;
    final theme = Theme.of(context);
    final today = DateTime(now.year, now.month, now.day);
    DateTime dayAt(int d) => DateTime(today.year, today.month, today.day + d);

    final lastTask = plan.lastTaskDay;
    final lastIndex = (DateTime.utc(lastTask.year, lastTask.month, lastTask.day)
            .difference(DateTime.utc(today.year, today.month, today.day))
            .inDays)
        .clamp(_minDays - 1, plan.days - 1);
    final from = _from.clamp(0, lastIndex);

    // Build a flat list of rows lazily: only the rows on screen are built.
    final rows = <Widget Function()>[];
    rows.add(() => _DayNav(
          label: from == 0 ? 'From today' : 'From ${formatDayHeader(dayAt(from), now)}',
          subtitle: 'Planned through ${formatDayHeader(dayAt(lastIndex), now)}',
          onPrev: from > 0 ? () => setState(() => _from = from - 1) : null,
          onNext: from < lastIndex ? () => setState(() => _from = from + 1) : null,
          onToday: from > 0 ? () => setState(() => _from = 0) : null,
          onPick: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: dayAt(from),
              firstDate: today,
              lastDate: dayAt(lastIndex),
            );
            if (picked != null) {
              setState(() => _from = DateTime.utc(picked.year, picked.month, picked.day)
                  .difference(DateTime.utc(today.year, today.month, today.day))
                  .inDays);
            }
          },
        ));
    if (plan.overdue.isNotEmpty && from == 0) {
      rows.add(() => Card(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: ListTile(
              leading: const Icon(Icons.history, color: AppTheme.atRiskColor),
              title: Text('${plan.overdue.length} overdue task${plan.overdue.length == 1 ? '' : 's'}'),
              subtitle: const Text('Scheduled first below. Postpone or drop them if they no longer matter.'),
            ),
          ));
    }

    for (var d = from; d <= lastIndex; d++) {
      final day = dayAt(d);
      final slots = plan.slotsOn(day).where((s) => d > 0 || s.end.isAfter(now)).toList();
      final hasTasks = slots.any((s) => !s.isRoutine);
      final taskMinutes = plan.taskMinutesOn(day);
      rows.add(() => Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
            child: Row(children: [
              Expanded(child: Text(formatDayHeader(day, now), style: theme.textTheme.titleMedium)),
              Text('${formatMinutes(taskMinutes)} of tasks', style: theme.textTheme.bodySmall),
            ]),
          ));
      if (!hasTasks) {
        // Keep long plans short: days without tasks don't list the routine.
        rows.add(() => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text(slots.isEmpty ? 'Nothing planned.' : 'No tasks. Routine only.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ));
        continue;
      }
      for (final s in slots) {
        rows.add(() => _SlotTile(
              slot: s,
              plan: plan,
              now: now,
              score: s.task == null ? null : state.scoreOf(s.task!),
              overlaps: s.task == null || s.preview ? const [] : overlaps[s.task!.id] ?? const [],
              routineOverlaps: s.routine == null
                  ? const []
                  : (routineOverlaps[s.routine!.id] ?? const <RoutineOverlap>[])
                      .where((o) => o.occursOn(day))
                      .toList(),
            ));
      }
    }

    if (plan.unscheduled.isNotEmpty) {
      rows.add(() => Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
            child: Text("Doesn't fit in the plan", style: theme.textTheme.titleMedium),
          ));
      for (final t in plan.unscheduled) {
        rows.add(() => ListTile(
              leading: const Icon(Icons.block, color: AppTheme.atRiskColor),
              title: Text(t.title),
              subtitle: Text(t.allowSplit
                  ? '${formatMinutes(t.plannedMinutes)} · not enough free time before '
                      '${formatDayHeader(plan.horizonEnd, now)}'
                  : 'Needs one free block of ${formatMinutes(t.plannedMinutes)} · '
                      'allow splitting or shorten it'),
            ));
      }
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: rows.length,
      itemBuilder: (_, i) => rows[i](),
    );
  }
}

/// "‹ From today ›  [calendar] [Today]" row at the top of the Schedule.
class _DayNav extends StatelessWidget {
  final String label;
  final String subtitle;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback? onToday;
  final VoidCallback onPick;

  const _DayNav({
    required this.label,
    required this.subtitle,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Row(children: [
        IconButton(tooltip: 'Previous day', onPressed: onPrev, icon: const Icon(Icons.chevron_left)),
        Expanded(
          child: InkWell(
            onTap: onPick,
            child: Column(children: [
              Text(label, style: theme.textTheme.titleSmall, textAlign: TextAlign.center),
              Text(subtitle, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
            ]),
          ),
        ),
        IconButton(tooltip: 'Next day', onPressed: onNext, icon: const Icon(Icons.chevron_right)),
        IconButton(tooltip: 'Pick a day', onPressed: onPick, icon: const Icon(Icons.calendar_month)),
        IconButton(tooltip: 'Back to today', onPressed: onToday, icon: const Icon(Icons.today)),
      ]),
    );
  }
}

class _SlotTile extends StatelessWidget {
  final ScheduledSlot slot;
  final Plan plan;
  final DateTime now;
  final int? score;
  final List<Overlap> overlaps;
  final List<RoutineOverlap> routineOverlaps;
  const _SlotTile({
    required this.slot,
    required this.plan,
    required this.now,
    this.score,
    this.overlaps = const [],
    this.routineOverlaps = const [],
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final task = slot.task;
    final color = slot.isRoutine || slot.preview
        ? AppTheme.routineColor
        : AppTheme.scoreColor(score ?? 0);
    final atRisk = task != null && (plan.isAtRisk(task.id) || task.isOverdue(now));
    final isNow = !slot.start.isAfter(now) && slot.end.isAfter(now);

    return InkWell(
      onTap: task == null || slot.preview ? null : () => _showTaskActions(context),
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
                if (overlaps.isNotEmpty || routineOverlaps.isNotEmpty) ...[
                  const Icon(Icons.warning_amber_rounded, size: 18, color: AppTheme.overlapColor),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(slot.title,
                      style: slot.isRoutine || slot.preview
                          ? theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)
                          : theme.textTheme.bodyLarge),
                ),
              ]),
              Text(
                [
                  '${formatTime(slot.start)} – ${formatTime(slot.end)}',
                  if (slot.isRoutine) 'routine',
                  if (slot.preview) 'repeats · upcoming copy',
                  if (task != null && task.hasFixedStart) 'fixed',
                  if (score != null && !slot.preview) 'score $score',
                  if (task != null) 'due ${formatDeadline(task.deadline, now)}',
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(color: atRisk ? AppTheme.atRiskColor : null),
              ),
              if (overlaps.isNotEmpty) OverlapWarning(overlaps: overlaps),
              if (routineOverlaps.isNotEmpty)
                RoutineOverlapWarning(overlaps: routineOverlaps, day: slot.start),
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
