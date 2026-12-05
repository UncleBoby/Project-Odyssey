import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../logic/reports.dart';
import '../theme.dart';

/// A small stacked bar chart (on time + late) with no chart library.
/// Swap for a package like fl_chart if you want animations or touch.
class StackedBarChart extends StatelessWidget {
  final List<ChartBar> bars;
  const StackedBarChart({super.key, required this.bars});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxValue = math.max(1, bars.fold<int>(0, (m, b) => math.max(m, b.total)));

    return LayoutBuilder(builder: (context, c) {
      const labelHeight = 20.0, valueHeight = 18.0;
      final barArea = c.maxHeight - labelHeight - valueHeight;
      return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final b in bars)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                SizedBox(
                  height: valueHeight,
                  child: b.total > 0 ? Text('${b.total}', style: theme.textTheme.labelSmall) : null,
                ),
                Container(height: barArea * b.late / maxValue, color: AppTheme.lateColor),
                Container(height: barArea * b.onTime / maxValue, color: AppTheme.onTimeColor),
                Container(height: 1, color: theme.dividerColor),
                SizedBox(
                  height: labelHeight - 1,
                  child: Text(b.label, style: theme.textTheme.labelSmall),
                ),
              ]),
            ),
          ),
      ]);
    });
  }
}
