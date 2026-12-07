import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/reports.dart';
import '../../models/task.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';

/// All finished tasks in a day, week or month, grouped by day, then the
/// tasks dropped in that period.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  ReportPeriod _period = ReportPeriod.day;
  int _offset = 0; // 0 = today / this week / this month, -1 = previous, ...

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = state.now;
    final h = state.history(_period, shiftPeriod(_period, now, _offset));
    final theme = Theme.of(context);

    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: _SegmentedPill<ReportPeriod>(
          segments: const [
            (ReportPeriod.day, 'Day'),
            (ReportPeriod.week, 'Week'),
            (ReportPeriod.month, 'Month'),
          ],
          selected: _period,
          onChanged: (p) => setState(() {
            _period = p;
            _offset = 0;
          }),
        ),
      ),
      const SizedBox(height: 10),
      _PeriodNav(
        title: h.title,
        onPrev: () => setState(() => _offset--),
        onNext: _offset < 0 ? () => setState(() => _offset++) : null,
      ),
      const SizedBox(height: 12),
      LiquidGlassCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: h.count == 0
            ? Text(
                'No tasks finished in this period.'
                '${h.dropped.isEmpty ? '' : ' ${h.dropped.length} dropped (listed below).'}',
                style: theme.textTheme.bodyMedium?.copyWith(color: AppTheme.muted),
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  '${h.count} task${h.count == 1 ? '' : 's'} done'
                  '${h.lateCount > 0 ? ' · ${h.lateCount} late' : ' · all on time'}',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3),
                ),
                const SizedBox(height: 4),
                Text(
                  'Estimated ${formatMinutes(h.estimatedMinutes)} · '
                  'actually took ${formatMinutes(h.actualMinutes)}',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05),
                ),
                if (h.dropped.isNotEmpty)
                  Text('${h.dropped.length} dropped (listed below)',
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05)),
              ]),
      ),
    ];

    for (final d in h.days) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
        child: Row(children: [
          Expanded(
            child: Text(formatDayHeader(d.day, now),
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2)),
          ),
          Text('${d.tasks.length} done · ${formatMinutes(d.actualMinutes)}',
              style: theme.textTheme.bodySmall?.copyWith(color: AppTheme.muted)),
        ]),
      ));
      children.add(LiquidGlassCard(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(children: [
          for (var i = 0; i < d.tasks.length; i++) ...[
            if (i > 0) const Divider(indent: 58, endIndent: 16),
            _DoneTile(task: d.tasks[i]),
          ],
        ]),
      ));
    }

    if (h.dropped.isNotEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(0, 26, 0, 8),
        child: Row(children: [
          Expanded(
            child: Text('Dropped',
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2)),
          ),
          Text('${h.dropped.length} task${h.dropped.length == 1 ? '' : 's'}',
              style: theme.textTheme.bodySmall?.copyWith(color: AppTheme.muted)),
        ]),
      ));
      children.add(LiquidGlassCard(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(children: [
          for (var i = 0; i < h.dropped.length; i++) ...[
            if (i > 0) const Divider(indent: 58, endIndent: 16),
            _DroppedTile(task: h.dropped[i], now: now),
          ],
        ]),
      ));
    }

    // Keep the last cards scrolling clear of the frosted glass dock.
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 130), children: children);
  }
}

/// One finished task inside a day card: subtle green #16A34A checkmark badge
/// (soft rose when it was late), struck-through title, a clean completion
/// timestamp line and an undo action.
class _DoneTile extends StatelessWidget {
  final Task task;
  const _DoneTile({required this.task});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final late = task.finishedLate;
    final actual = task.actualMinutes ?? task.estimatedMinutes;
    final diff = actual - task.estimatedMinutes;
    final timing = diff == 0
        ? 'took ${formatMinutes(actual)} (as estimated)'
        : 'took ${formatMinutes(actual)} (est. ${formatMinutes(task.estimatedMinutes)}, '
            '${diff > 0 ? '+' : '−'}${formatMinutes(diff.abs())})';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _IconBadge(
          icon: Icons.check_rounded,
          fill: late ? const Color(0xFFFEF2F2) : const Color(0xFFF0FDF4),
          fg: late ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              task.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.lineThrough,
                decorationColor: theme.colorScheme.onSurface.withValues(alpha: 0.45),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              [
                'Done ${formatTime(task.completedAt!)}',
                timing,
                late ? 'late' : 'on time',
                if (task.scoreAtCompletion != null) 'score ${task.scoreAtCompletion}',
              ].join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05),
            ),
          ]),
        ),
        IconButton(
          tooltip: 'Mark not done',
          icon: const Icon(Icons.undo, size: 20),
          color: theme.colorScheme.onSurfaceVariant,
          visualDensity: VisualDensity.compact,
          onPressed: () => context.read<AppState>().reopenTask(task.id),
        ),
      ]),
    );
  }
}

/// One dropped task: muted slate #6B7280 badge, recessive title, when it was
/// dropped / was due, and a restore action.
class _DroppedTile extends StatelessWidget {
  final Task task;
  final DateTime now;
  const _DroppedTile({required this.task, required this.now});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _IconBadge(
          icon: Icons.remove_circle_outline,
          fill: Color(0xFFF3F4F6),
          fg: Color(0xFF6B7280),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              task.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600, color: AppTheme.muted),
            ),
            const SizedBox(height: 3),
            Text(
              'Dropped ${formatDeadline(task.droppedAt!, now)} · was due ${formatDeadline(task.deadline, now)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05),
            ),
          ]),
        ),
        IconButton(
          tooltip: 'Restore',
          icon: const Icon(Icons.undo, size: 20),
          color: theme.colorScheme.onSurfaceVariant,
          visualDensity: VisualDensity.compact,
          onPressed: () => context.read<AppState>().restoreTask(task.id),
        ),
      ]),
    );
  }
}

/// Soft pastel disc badge, 30px, with a crisp glyph of the same hue.
class _IconBadge extends StatelessWidget {
  final IconData icon;
  final Color fill;
  final Color fg;
  const _IconBadge({required this.icon, required this.fill, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(100)),
      child: Icon(icon, size: 17, color: fg),
    );
  }
}

/// Crisp white #FFFFFF iOS segmented control with a solid Apple Blue #007AFF
/// active thumb that slides smoothly between segments — used for the
/// Day / Week / Month switcher.
class _SegmentedPill<T> extends StatelessWidget {
  final List<(T, String)> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  const _SegmentedPill({required this.segments, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final borderColor = dark ? Colors.white.withValues(alpha: 0.08) : AppTheme.hairline;
    final shadowColor = dark ? Colors.black.withValues(alpha: 0.30) : Colors.black.withValues(alpha: 0.04);
    final selectedIndex = segments.indexWhere((s) => s.$1 == selected);

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dark ? AppTheme.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(width: 1, color: borderColor),
        boxShadow: [BoxShadow(color: shadowColor, blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final thumbWidth = constraints.maxWidth / segments.length;
        return Stack(children: [
          // The single Apple Blue thumb that slides to the active segment.
          if (selectedIndex >= 0)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              left: selectedIndex * thumbWidth,
              width: thumbWidth,
              top: 0,
              bottom: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.accent,
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
          Row(
            children: [
              for (final (value, label) in segments)
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(100),
                      onTap: () {
                        if (value != selected) HapticFeedback.lightImpact();
                        onChanged(value);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: value == selected
                                ? Colors.white
                                : dark
                                    ? Colors.white.withValues(alpha: 0.75)
                                    : AppTheme.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ]);
      }),
    );
  }
}

/// "‹ period title ›" white capsule header with a 1px hairline border and a
/// soft diffused shadow for stepping between periods.
class _PeriodNav extends StatelessWidget {
  final String title;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;

  const _PeriodNav({required this.title, required this.onPrev, required this.onNext});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final borderColor = dark ? Colors.white.withValues(alpha: 0.08) : AppTheme.hairline;
    final shadowColor = dark ? Colors.black.withValues(alpha: 0.30) : Colors.black.withValues(alpha: 0.04);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      decoration: BoxDecoration(
        color: dark ? AppTheme.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(width: 1, color: borderColor),
        boxShadow: [BoxShadow(color: shadowColor, blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: Row(children: [
        _NavIcon(icon: Icons.chevron_left, tooltip: 'Previous', onTap: onPrev),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
            ),
          ),
        ),
        _NavIcon(icon: Icons.chevron_right, tooltip: 'Next', onTap: onNext),
      ]),
    );
  }
}

/// Round inkless icon button for the period pill: transparent Material +
/// InkWell, so no grey highlight boxes appear on the white capsule.
class _NavIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  const _NavIcon({required this.icon, required this.tooltip, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    final color = disabled
        ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.35)
        : Theme.of(context).colorScheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(100),
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(8), child: Icon(icon, size: 22, color: color)),
        ),
      ),
    );
  }
}