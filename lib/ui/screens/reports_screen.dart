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

    return ListView(padding: const EdgeInsets.all(16), children: [
      SegmentedButton<ReportPeriod>(
        segments: const [
          ButtonSegment(value: ReportPeriod.week, label: Text('Weekly')),
          ButtonSegment(value: ReportPeriod.month, label: Text('Monthly')),
        ],
        selected: {_period},
        onSelectionChanged: (s) => setState(() {
          _period = s.first;
          _offset = 0;
        }),
      ),
      const SizedBox(height: 8),
      Row(children: [
        IconButton(onPressed: () => setState(() => _offset--), icon: const Icon(Icons.chevron_left)),
        Expanded(child: Text(r.title, textAlign: TextAlign.center, style: theme.textTheme.titleMedium)),
        IconButton(
          onPressed: _offset < 0 ? () => setState(() => _offset++) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ]),
      const SizedBox(height: 8),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.25,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          _Stat('Done', '${r.done}', Icons.check_circle_outline),
          _Stat('On time', '${r.doneOnTime}', Icons.thumb_up_alt_outlined),
          _Stat('Overdue', '${r.overdue}', Icons.error_outline, warn: r.overdue > 0),
          _Stat('Postponed', '${r.postponed}', Icons.schedule),
          _Stat('Dropped', '${r.dropped}', Icons.remove_circle_outline),
          _Stat('Took longer', '${r.overrunTasks}', Icons.more_time),
        ],
      ),
      const SizedBox(height: 24),
      Text('Tasks finished', style: theme.textTheme.titleMedium),
      const SizedBox(height: 4),
      Row(children: const [
        _Legend(color: AppTheme.onTimeColor, label: 'On time'),
        SizedBox(width: 16),
        _Legend(color: AppTheme.lateColor, label: 'Late'),
      ]),
      const SizedBox(height: 12),
      SizedBox(height: 180, child: StackedBarChart(bars: r.bars)),
      const SizedBox(height: 24),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Time estimates', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (accuracy == null)
              const Text('Finish some tasks to see how accurate your estimates are.')
            else ...[
              Text('Planned ${formatMinutes(r.estimatedMinutes)}, actually took ${formatMinutes(r.actualMinutes)}.'),
              const SizedBox(height: 4),
              Text(
                accuracy > 1.05
                    ? 'Tasks took ${((accuracy - 1) * 100).round()}% longer than planned. '
                        'Try adding a buffer to your estimates.'
                    : accuracy < 0.95
                        ? 'Tasks took ${((1 - accuracy) * 100).round()}% less time than planned.'
                        : 'Your estimates are spot on.',
              ),
            ],
            if (r.done + r.overdue > 0) ...[
              const SizedBox(height: 8),
              Text('On-time rate: ${(r.onTimeRate * 100).round()}%'),
            ],
            if (r.averageScore != null) ...[
              const SizedBox(height: 8),
              Text('Average priority score of finished tasks: ${r.averageScore!.round()}/100 '
                  '(${r.highScoreDone} scored 50 or more).'),
            ],
            if (r.upcoming > 0) Text('${r.upcoming} more task${r.upcoming == 1 ? '' : 's'} due this period.'),
          ]),
        ),
      ),
    ]);
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final bool warn;
  const _Stat(this.label, this.value, this.icon, {this.warn = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = warn ? AppTheme.atRiskColor : theme.colorScheme.primary;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: color, size: 20),
          Text(value, style: theme.textTheme.headlineSmall?.copyWith(color: color)),
          Text(label, style: theme.textTheme.bodySmall),
        ]),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;
  const _Legend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(width: 12, height: 12, color: color),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ]);
}
