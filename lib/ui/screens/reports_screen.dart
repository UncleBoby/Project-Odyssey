import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/reports.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/bar_chart.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.week;
  int _offset = 0; // 0 = this week/month, -1 = last, ...

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final anchor = shiftPeriod(_period, state.now, _offset);
    final r = state.report(_period, anchor);
    final theme = Theme.of(context);
    final accuracy = r.estimateAccuracy;

    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 130), children: [
      _SegmentedPill<ReportPeriod>(
        segments: const [
          (ReportPeriod.week, 'Weekly'),
          (ReportPeriod.month, 'Monthly'),
        ],
        selected: _period,
        onChanged: (p) => setState(() {
          _period = p;
          _offset = 0;
        }),
      ),
      const SizedBox(height: 10),
      _PeriodNav(
        title: r.title,
        onPrev: () => setState(() => _offset--),
        onNext: _offset < 0 ? () => setState(() => _offset++) : null,
      ),
      const SizedBox(height: 14),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        // Slightly taller tiles so the badge + count + label never overflow
        // (1.15 overflowed by ~8px on small screens).
        childAspectRatio: 0.95,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        children: [
          _Stat('Done', '${r.done}', Icons.check_circle_outline,
              fill: const Color(0xFFF0FDF4), fg: const Color(0xFF16A34A)),
          _Stat('On time', '${r.doneOnTime}', Icons.thumb_up_alt_outlined,
              fill: const Color(0xFFEFF6FF), fg: const Color(0xFF2563EB)),
          _Stat('Overdue', '${r.overdue}', Icons.error_outline,
              fill: const Color(0xFFFEF2F2), fg: const Color(0xFFDC2626), warn: r.overdue > 0),
          _Stat('Postponed', '${r.postponed}', Icons.schedule,
              fill: const Color(0xFFFFFBEB), fg: const Color(0xFFD97706)),
          _Stat('Dropped', '${r.dropped}', Icons.remove_circle_outline,
              fill: const Color(0xFFF3F4F6), fg: const Color(0xFF6B7280)),
          _Stat('Took longer', '${r.overrunTasks}', Icons.more_time,
              fill: const Color(0xFFFFF7ED), fg: const Color(0xFFEA580C)),
        ],
      ),
      const SizedBox(height: 16),
      LiquidGlassCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tasks finished',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3)),
          const SizedBox(height: 6),
          Row(children: const [
            _Legend(color: AppTheme.onTimeColor, label: 'On time'),
            SizedBox(width: 16),
            _Legend(color: AppTheme.lateColor, label: 'Late'),
          ]),
          const SizedBox(height: 12),
          SizedBox(height: 180, child: StackedBarChart(bars: r.bars)),
        ]),
      ),
      const SizedBox(height: 14),
      LiquidGlassCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Time estimates',
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3)),
          const SizedBox(height: 8),
          if (accuracy == null)
            Text('Finish some tasks to see how accurate your estimates are.',
                style: theme.textTheme.bodyMedium?.copyWith(color: AppTheme.muted))
          else ...[
            Text(
              'Planned ${formatMinutes(r.estimatedMinutes)}, actually took ${formatMinutes(r.actualMinutes)}.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            Text(
              accuracy > 1.05
                  ? 'Tasks took ${((accuracy - 1) * 100).round()}% longer than planned. '
                      'Try adding a buffer to your estimates.'
                  : accuracy < 0.95
                      ? 'Tasks took ${((1 - accuracy) * 100).round()}% less time than planned.'
                      : 'Your estimates are spot on.',
              style: theme.textTheme.bodyMedium,
            ),
          ],
          if (r.done + r.overdue > 0) ...[
            const SizedBox(height: 8),
            Text('On-time rate: ${(r.onTimeRate * 100).round()}%',
                style: theme.textTheme.bodyMedium),
          ],
          if (r.averageScore != null) ...[
            const SizedBox(height: 8),
            Text('Average priority score of finished tasks: ${r.averageScore!.round()}/100 '
                '(${r.highScoreDone} scored 50 or more).',
                style: theme.textTheme.bodyMedium),
          ],
          if (r.upcoming > 0) ...[
            const SizedBox(height: 8),
            Text('${r.upcoming} more task${r.upcoming == 1 ? '' : 's'} due this period.',
                style: theme.textTheme.bodyMedium),
          ],
        ]),
      ),
    ]);
  }
}

/// One summary metric tile: a uniform white LiquidGlassCard with a soft
/// pastel icon badge, a bold tabular count and a muted label.
class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color fill;
  final Color fg;
  final bool warn;
  const _Stat(this.label, this.value, this.icon,
      {required this.fill, required this.fg, this.warn = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final valueColor = warn ? AppTheme.atRiskColor : fg;
    return LiquidGlassCard(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.all(10),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(100)),
          child: Icon(icon, size: 17, color: fg),
        ),
        const SizedBox(height: 7),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: valueColor,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(color: AppTheme.muted, letterSpacing: -0.05),
        ),
      ]),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  const _Legend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
        ),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ]);
}

/// Crisp white #FFFFFF iOS segmented control with a solid Apple Blue #007AFF
/// active thumb that slides smoothly between segments — used for the
/// Weekly / Monthly switcher.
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
        return Stack(children: [
          // The single Apple Blue thumb that glides left-to-right behind the
          // active label, one segment width at a time.
          if (selectedIndex >= 0)
            Positioned.fill(
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment(-1 + 2 * selectedIndex / (segments.length - 1), 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / segments.length,
                  child: Container(
                    height: double.infinity,
                    decoration: BoxDecoration(
                      color: AppTheme.accent,
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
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