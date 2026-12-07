import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../models/task.dart';
import '../../models/routine_block.dart';

import '../../logic/overlaps.dart';
import '../../logic/planner.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/badges.dart';
import '../widgets/task_actions.dart';

/// The plan, one day at a time: the selected day's routines and tasks grouped
/// inside ONE unified LiquidGlassCard bubble, navigated with the day switcher.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  /// The day shown; null means today. Kept while the app is open.
  DateTime? _selectedDate;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = state.now;
    final plan = state.plan;
    final theme = Theme.of(context);
    final today = DateTime(now.year, now.month, now.day);

    // The whole planning window, not just up to the last task: tasks are
    // packed into the earliest free time, so later days often have only routines.
    final lastIndex = plan.days - 1;
    final last = DateTime(today.year, today.month, today.day + lastIndex);
    var selected = _selectedDate ?? today;
    if (selected.isBefore(today)) selected = today;
    if (selected.isAfter(last)) selected = last;
    final isToday = selected == today;

    final rows = <Widget>[
      _DayNav(
        label: formatDayHeader(selected, now),
        subtitle: 'Planned through ${formatDayHeader(last, now)}',
        onPrev: selected.isAfter(today)
            ? () => setState(() => _selectedDate =
                DateTime(selected.year, selected.month, selected.day - 1))
            : null,
        onNext: selected.isBefore(last)
            ? () => setState(() => _selectedDate =
                DateTime(selected.year, selected.month, selected.day + 1))
            : null,
        onToday: !isToday
            ? () => setState(() => _selectedDate = null)
            : null,
        onPick: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: selected,
            firstDate: today,
            lastDate: last,
          );
          if (picked != null) {
            setState(() => _selectedDate = DateTime(picked.year, picked.month, picked.day));
          }
        },
      ),
      if (plan.overdue.isNotEmpty && isToday)
        _PastelAlertCard(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          fill: AppTheme.dangerFill,
          textColor: AppTheme.dangerText,
          borderColor: AppTheme.dangerBorder,
          icon: Icons.history,
          title: '${plan.overdue.length} overdue task${plan.overdue.length == 1 ? '' : 's'}',
          subtitle: 'Scheduled first below. Postpone or drop them if they no longer matter.',
        ),
      _DayBubble(
        day: selected,
        plan: plan,
        now: now,
        theme: theme,
        slots: plan.slotsOn(selected).where((s) => !isToday || s.end.isAfter(now)).toList(),
        taskMinutes: plan.taskMinutesOn(selected),
        taskCount: plan.taskCountOn(selected),
        scoreOf: state.scoreOf,
        overlaps: state.overlaps,
        routineOverlaps: state.routineOverlaps,
        routines: state.routines,
      ),
      if (plan.unscheduled.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 16, 8),
          child: Text("Doesn't fit in the plan",
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3)),
        ),
        for (final t in plan.unscheduled)
          _UnscheduledCard(
            title: t.title,
            reason: !t.allowSplit
                ? 'Needs one free block of ${formatMinutes(t.plannedMinutes)} · '
                    'allow splitting or shorten it'
                : t.hasWindow
                    ? '${formatMinutes(t.plannedMinutes)} · not enough free time after '
                        '${formatDeadline(t.earliestStart!, now)}'
                    : '${formatMinutes(t.plannedMinutes)} · not enough free time before '
                        '${formatDayHeader(plan.horizonEnd, now)}',
          ),
      ],
    ];

    return ListView(
      // Keep the last cards scrolling clear of the frosted glass dock.
      padding: const EdgeInsets.only(bottom: 130),
      children: rows,
    );
  }
}

/// The whole selected day in ONE unified LiquidGlassCard bubble: day header on
/// top, a subtle divider, then every routine and task as a flat row separated
/// by thin dividers — no nested inner cards.
class _DayBubble extends StatelessWidget {
  final DateTime day;
  final Plan plan;
  final DateTime now;
  final ThemeData theme;
  final List<ScheduledSlot> slots;
  final int taskMinutes;
  final int taskCount;

  /// Lookups handed over from AppState so the bubble rows keep their scores,
  /// overlap warnings and shared-routine notes.
  final int Function(Task task) scoreOf;
  final Map<dynamic, List<Overlap>> overlaps;
  final Map<dynamic, List<RoutineOverlap>> routineOverlaps;
  final List<RoutineBlock> routines;

  const _DayBubble({
    required this.day,
    required this.plan,
    required this.now,
    required this.theme,
    required this.slots,
    required this.taskMinutes,
    required this.taskCount,
    required this.scoreOf,
    required this.overlaps,
    required this.routineOverlaps,
    required this.routines,
  });

  static const _radius = BorderRadius.all(Radius.circular(24));

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: LiquidGlassCard(
        borderRadius: _radius,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(formatDayHeader(day, now),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3)),
              ),
              Text(
                taskCount == 0
                    ? 'No tasks'
                    : '$taskCount task${taskCount == 1 ? '' : 's'} · ${formatMinutes(taskMinutes)}',
                style: theme.textTheme.bodySmall?.copyWith(color: AppTheme.muted),
              ),
            ]),
            const SizedBox(height: 4),
            const Divider(height: 20, thickness: 0.8),
            if (slots.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('Nothing planned.',
                    style: theme.textTheme.bodyMedium?.copyWith(color: AppTheme.muted)),
              )
            else
              for (final s in slots) ...[
                _SlotRow(
                  slot: s,
                  plan: plan,
                  now: now,
                  score: s.task == null ? null : scoreOf(s.task!),
                  overlaps:
                      s.task == null || s.preview ? const [] : overlaps[s.task!.id] ?? const [],
                  routineOverlaps: s.routine == null
                      ? const []
                      : (routineOverlaps[s.routine!.id] ?? const <RoutineOverlap>[])
                          .where((o) => o.occursOn(day))
                          .toList(),
                  sharedRoutines:
                      s.task == null ? const [] : routinesDuring(s.start, s.end, routines),
                ),
                if (s != slots.last) const Divider(height: 20, thickness: 0.8),
              ],
          ],
        ),
      ),
    );
  }
}

/// "‹ Today · Mon, 7 Dec ›  [calendar] [Today]" white pill header of the
/// Schedule: a clean #FFFFFF capsule with a 1px hairline border and a soft
/// diffused shadow.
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
    final dark = theme.brightness == Brightness.dark;
    final borderColor = dark ? Colors.white.withValues(alpha: 0.08) : AppTheme.hairline;
    final shadowColor = dark ? Colors.black.withValues(alpha: 0.30) : Colors.black.withValues(alpha: 0.04);
    final disabled = theme.colorScheme.onSurface.withValues(alpha: 0.35);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        decoration: BoxDecoration(
          color: dark ? AppTheme.cardDark : Colors.white,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(width: 1, color: borderColor),
          boxShadow: [
            BoxShadow(color: shadowColor, blurRadius: 14, offset: const Offset(0, 4)),
          ],
        ),
        child: Row(children: [
          _PillIcon(icon: Icons.chevron_left, tooltip: 'Previous day', onTap: onPrev, disabled: disabled),
          Expanded(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(100),
                onTap: onPick,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
                  child: Column(children: [
                    Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2)),
                    const SizedBox(height: 1),
                    Text(subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(color: AppTheme.muted)),
                  ]),
                ),
              ),
            ),
          ),
          _PillIcon(icon: Icons.chevron_right, tooltip: 'Next day', onTap: onNext, disabled: disabled),
          _PillIcon(icon: Icons.calendar_month, tooltip: 'Pick a day', onTap: onPick, disabled: disabled),
          _TodayButton(onTap: onToday),
        ]),
      ),
    );
  }
}

/// Round inkless icon button for the date pill: transparent Material + InkWell,
/// so no grey highlight boxes appear on the white capsule.
class _PillIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color disabled;

  const _PillIcon({required this.icon, required this.tooltip, required this.onTap, required this.disabled});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(100),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 22, color: onTap == null ? disabled : Theme.of(context).colorScheme.onSurface),
          ),
        ),
      ),
    );
  }
}

/// "Today" as a crisp Apple Blue mini pill; outlined and muted when already
/// on today.
class _TodayButton extends StatelessWidget {
  final VoidCallback? onTap;
  const _TodayButton({this.onTap});

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(100),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: enabled ? AppTheme.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(100),
              border: enabled ? null : Border.all(width: 1, color: AppTheme.hairline),
            ),
            child: Text(
              'Today',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                color: enabled ? Colors.white : AppTheme.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One scheduled item as a flat row inside the unified day bubble: a 4px
/// rounded priority/routine color bar on the left, bold title and a crisp
/// metadata line in muted slate. Tapping a task row opens its action sheet;
/// tapping a routine row offers to skip it for that day.
class _SlotRow extends StatelessWidget {
  final ScheduledSlot slot;
  final Plan plan;
  final DateTime now;
  final int? score;
  final List<Overlap> overlaps;
  final List<RoutineOverlap> routineOverlaps;

  /// Routines marked "can overlap with tasks" that fall inside this task slot.
  final List<SharedRoutine> sharedRoutines;
  const _SlotRow({
    required this.slot,
    required this.plan,
    required this.now,
    this.score,
    this.overlaps = const [],
    this.routineOverlaps = const [],
    this.sharedRoutines = const [],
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
    final clashing = overlaps.isNotEmpty || routineOverlaps.isNotEmpty;

    final titleStyle = slot.isRoutine || slot.preview
        ? theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600, color: theme.colorScheme.onSurfaceVariant, letterSpacing: -0.3)
        : theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3);

    final meta = [
      '${formatTime(slot.start)} – ${formatTime(slot.end)}',
      if (slot.isRoutine) 'routine',
      if (slot.routine?.allowTaskOverlap ?? false) 'can overlap tasks',
      if (task != null && task.hasWindow && !slot.preview)
        'from ${formatDeadline(task.earliestStart!, now)}',
      if (slot.preview) 'repeats · upcoming copy',
      if (task != null && task.hasFixedStart) 'fixed',
      if (score != null && !slot.preview) 'score $score',
      if (task != null) 'due ${formatDeadline(task.deadline, now)}',
    ].join(' · ');

    final row = IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          width: 4,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (clashing) ...[
                const Icon(Icons.warning_amber_rounded, size: 16, color: AppTheme.overlapColor),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(slot.title,
                    style: titleStyle, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
              if (isNow) ...[
                const SizedBox(width: 6),
                const _NowPill(),
              ],
            ]),
            const SizedBox(height: 4),
            Text(
              meta,
              style: theme.textTheme.bodySmall?.copyWith(
                  color: atRisk ? AppTheme.atRiskColor : AppTheme.muted, letterSpacing: -0.05),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (overlaps.isNotEmpty) ...[
              const SizedBox(height: 6),
              OverlapWarning(overlaps: overlaps),
            ],
            if (routineOverlaps.isNotEmpty) ...[
              const SizedBox(height: 6),
              RoutineOverlapWarning(overlaps: routineOverlaps, day: slot.start),
            ],
            for (final r in sharedRoutines.take(2)) ...[
              const SizedBox(height: 3),
              Row(children: [
                Icon(Icons.self_improvement, size: 14, color: theme.colorScheme.primary),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    '${r.routine.name} (${formatTime(r.start)}) can happen during this',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.primary, letterSpacing: -0.05),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ]),
            ],
          ]),
        ),
      ]),
    );

    if (slot.isRoutine && slot.routine != null) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => _showSkipRoutineDialog(context),
          child: row,
        ),
      );
    }
    if (task == null || slot.preview) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showTaskActions(context),
        child: row,
      ),
    );
  }

  /// iOS-style confirm dialog for skipping this routine on the shown day.
  void _showSkipRoutineDialog(BuildContext context) {
    final routine = slot.routine!;
    final day = DateTime(slot.start.year, slot.start.month, slot.start.day);
    final isToday = DateTime(now.year, now.month, now.day) == day;
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                routine.name,
                style: Theme.of(ctx).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
              ),
              const SizedBox(height: 4),
              Text(
                'Skip ${formatTime(slot.start)} – ${formatTime(slot.end)} on '
                '${formatDayHeader(day, now)}?',
                style: Theme.of(ctx).textTheme.bodySmall
                    ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05),
              ),
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accent,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      context.read<AppState>().skipRoutineForDate(routine.id, day);
                      _showSkippedSnackBar(context, routine.name, isToday);
                    },
                    child: Text(isToday ? 'Skip Today' : 'Skip This Day'),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  /// Confirmation toast shown after a routine is skipped.
  void _showSkippedSnackBar(BuildContext context, String name, bool isToday) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
        content: Text(
          isToday ? 'Skipped "$name" for today' : 'Skipped "$name" for this day',
        ),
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
          ListTile(
            leading: const Icon(Icons.remove_circle_outline),
            title: const Text('Drop task'),
            subtitle: const Text('Kept in the Done tab and reports'),
            onTap: () {
              Navigator.pop(ctx);
              dropTaskFlow(context, task);
            },
          ),
        ]),
      ),
    );
  }
}

/// Tiny Apple Blue "Now" pill marking the slot in progress.
class _NowPill extends StatelessWidget {
  const _NowPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppTheme.accent,
        borderRadius: BorderRadius.circular(100),
      ),
      child: const Text(
        'Now',
        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.1),
      ),
    );
  }
}

/// A task the planner could not fit anywhere: white card with a soft rose
/// "stuck" accent.
class _UnscheduledCard extends StatelessWidget {
  final String title;
  final String reason;

  const _UnscheduledCard({required this.title, required this.reason});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: LiquidGlassCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.block, size: 20, color: AppTheme.dangerText),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3)),
              const SizedBox(height: 4),
              Text(reason,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Crisp high-contrast pastel alert card: flat pastel fill, darker text of the
/// same hue, 1px pastel border and a soft diffused shadow.
class _PastelAlertCard extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  final Color fill;
  final Color textColor;
  final Color borderColor;
  final IconData icon;
  final String title;
  final String subtitle;

  const _PastelAlertCard({
    required this.margin,
    required this.fill,
    required this.textColor,
    required this.borderColor,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(width: 1, color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.only(left: 14, top: 12, bottom: 12, right: 10),
            child: Row(children: [
              Icon(icon, size: 22, color: textColor),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: textColor.withValues(alpha: 0.80),
                            letterSpacing: -0.05,
                          ),
                    ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}