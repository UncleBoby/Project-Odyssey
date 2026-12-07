import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../logic/reports.dart';
import '../theme.dart';

/// A small stacked bar chart (on time + late) with no chart library.
/// Bars are pill-rounded, capped at a sleek 26px width, and their heights
/// animate in on load and on period switch.
class StackedBarChart extends StatelessWidget {
  final List<ChartBar> bars;
  const StackedBarChart({super.key, required this.bars});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxValue = math.max(1, bars.fold<int>(0, (m, b) => math.max(m, b.total)));

    return LayoutBuilder(builder: (context, c) {
      const labelHeight = 20.0, valueHeight = 18.0;
      // Leave room for the 2px gap between stacked green/red segments.
      final barArea = c.maxHeight - labelHeight - valueHeight - _Bar._segmentGap * 2;
      return TweenAnimationBuilder<double>(
        // Replays the grow-in whenever the period switches (new bar list).
        key: ValueKey(bars.map((b) => '${b.label}:${b.total}').join('|')),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        builder: (context, t, _) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final b in bars)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      SizedBox(
                        height: valueHeight,
                        child: b.total > 0 ? Text('${b.total}', style: theme.textTheme.labelSmall) : null,
                      ),
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: _Bar(
                          onTime: barArea * b.onTime / maxValue,
                          late: barArea * b.late / maxValue,
                          progress: t,
                        ),
                      ),
                      Container(height: 1, color: theme.dividerColor),
                      SizedBox(
                        height: labelHeight - 1,
                        child: Text(b.label, style: theme.textTheme.labelSmall),
                      ),
                    ]),
                  ),
                ),
            ]),
      );
    });
  }
}

/// One day's column: a sleek 26px-wide stack of green ("on time") and red
/// ("late") pill segments with rounded corners and a clean 2px gap whenever
/// both segments are present.
class _Bar extends StatelessWidget {
  final double onTime;
  final double late;
  final double progress;

  const _Bar({required this.onTime, required this.late, required this.progress});

  static const _maxWidth = 26.0;
  static const _segmentGap = 2.0;

  @override
  Widget build(BuildContext context) {
    final stack = Column(mainAxisSize: MainAxisSize.min, children: [
      if (late > 0)
        Container(
          height: late * progress,
          width: _maxWidth,
          decoration: BoxDecoration(
            color: AppTheme.lateColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(8), bottom: Radius.circular(4)),
          ),
        ),
      if (late > 0 && onTime > 0) const SizedBox(height: _segmentGap),
      if (onTime > 0)
        Container(
          height: onTime * progress,
          width: _maxWidth,
          decoration: BoxDecoration(
            color: AppTheme.onTimeColor,
            // A single green segment is fully pill-rounded; when stacked
            // under a red one it keeps a softer bottom corner.
            borderRadius: late > 0
                ? BorderRadius.vertical(top: Radius.circular(4), bottom: Radius.circular(8))
                : BorderRadius.circular(8),
          ),
        ),
    ]);
    return SizedBox(width: _maxWidth, child: stack);
  }
}