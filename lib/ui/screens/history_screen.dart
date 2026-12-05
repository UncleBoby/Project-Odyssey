import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/reports.dart';
import '../../models/task.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';

/// All finished tasks in a day, week or month, grouped by day.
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
      SegmentedButton<ReportPeriod>(
        segments: const [
          ButtonSegment(value: ReportPeriod.day, label: Text('Day')),
          ButtonSegment(value: ReportPeriod.week, label: Text('Week')),
          ButtonSegment(value: ReportPeriod.month, label: Text('Month')),
        ],
        selected: {_period},
        onSelectionChanged: (s) => setState(() {
          _period = s.first;
          _offset = 0;
        }),
      ),
      const SizedBox(height: 8),
      Row(children: [
        IconButton(
          tooltip: 'Previous',
          onPressed: () => setState(() => _offset--),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(child: Text(h.title, textAlign: TextAlign.center, style: theme.textTheme.titleMedium)),
        IconButton(
          tooltip: 'Next',
          onPressed: _offset < 0 ? () => setState(() => _offset++) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ]),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: h.count == 0
              ? const Text('No tasks finished in this period.')
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${h.count} task${h.count == 1 ? '' : 's'} done'
                      '${h.lateCount > 0 ? ' · ${h.lateCount} late' : ' · all on time'}',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text('Estimated ${formatMinutes(h.estimatedMinutes)} · '
                      'actually took ${formatMinutes(h.actualMinutes)}'),
                ]),
        ),
      ),
    ];

    for (final d in h.days) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
        child: Row(children: [
          Expanded(child: Text(formatDayHeader(d.day, now), style: theme.textTheme.titleSmall)),
          Text('${d.tasks.length} done · ${formatMinutes(d.actualMinutes)}', style: theme.textTheme.bodySmall),
        ]),
      ));
      for (final t in d.tasks) {
        children.add(_DoneTile(task: t));
      }
    }

    return ListView(padding: const EdgeInsets.fromLTRB(12, 16, 12, 24), children: children);
  }
}

class _DoneTile extends StatelessWidget {
  final Task task;
  const _DoneTile({required this.task});

  @override
  Widget build(BuildContext context) {
    final late = task.finishedLate;
    final actual = task.actualMinutes ?? task.estimatedMinutes;
    final diff = actual - task.estimatedMinutes;
    final timing = diff == 0
        ? 'took ${formatMinutes(actual)} (as estimated)'
        : 'took ${formatMinutes(actual)} (est. ${formatMinutes(task.estimatedMinutes)}, '
            '${diff > 0 ? '+' : '−'}${formatMinutes(diff.abs())})';

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(Icons.check_circle, color: late ? AppTheme.lateColor : AppTheme.onTimeColor),
      title: Text(task.title, style: const TextStyle(decoration: TextDecoration.lineThrough)),
      subtitle: Text([
        'Done ${formatTime(task.completedAt!)}',
        timing,
        late ? 'late' : 'on time',
        if (task.scoreAtCompletion != null) 'score ${task.scoreAtCompletion}',
      ].join(' · ')),
      trailing: IconButton(
        tooltip: 'Mark not done',
        icon: const Icon(Icons.undo),
        onPressed: () => context.read<AppState>().reopenTask(task.id),
      ),
    );
  }
}
