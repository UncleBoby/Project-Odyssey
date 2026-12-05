import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/overlaps.dart';
import '../../logic/priority_score.dart';
import '../../models/importance.dart';
import '../../models/task.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';

/// Small coloured "82" pill showing the priority score. Tap for the breakdown.
class ScoreBadge extends StatelessWidget {
  final Task task;
  final int score;
  final ScoreBreakdown breakdown;

  const ScoreBadge({super.key, required this.task, required this.score, required this.breakdown});

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.scoreColor(score);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => showScoreInfo(context, task, breakdown),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text('$score',
            style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13)),
      ),
    );
  }
}

/// Explains how the priority score is calculated.
Future<void> showScoreInfo(BuildContext context, Task? task, ScoreBreakdown? b) {
  String pts(double v) => v.toStringAsFixed(v == v.roundToDouble() ? 0 : 1);
  Widget row(String label, String value, [String? hint]) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label),
              if (hint != null) Text(hint, style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ]),
      );

  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(task == null ? 'Priority score' : 'Priority score: ${b!.total}'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('0 to 100. Higher means do it sooner. It goes up as the deadline gets closer.'),
          const SizedBox(height: 12),
          if (task != null && b != null) ...[
            row('Importance', '${pts(b.importance)} / 40', 'You rated it ${task.importance}/5 (${Importance.label(task.importance)})'),
            row(
                'Urgency',
                '${pts(b.urgency)} / 45',
                b.slackHours <= 0
                    ? 'You must start now to finish on time'
                    : 'You must start within ${formatMinutes((b.slackHours * 60).round())}. Rises as that gets closer'),
            row('Overdue', '${pts(b.overdue)} / 5'),
            row('Postponed', '${pts(b.postponed)} / 6', '+2 each time, ${task.postponeCount}× so far'),
            row('Quick win', '${pts(b.quickWin)} / 4', '+4 if ≤ 15 min, +2 if ≤ 30 min'),
            ..._forecast(ctx, task),
            const Divider(),
          ],
          Text('How it works', style: Theme.of(ctx).textTheme.titleSmall),
          const SizedBox(height: 4),
          const Text(
            '• Importance (up to 40): your 1–5 rating. 1 = 0, 3 = 20, 5 = 40.\n'
            '• Urgency (up to 45): based on how long until you must start '
            '(time to deadline minus time needed). It starts rising 7 days before and climbs '
            'faster near the end: 3 days = 15, 1 day = 33, 12 h = 39, no time left = 45.\n'
            '• Overdue: +5.\n'
            '• Postponed: +2 per postpone, max +6.\n'
            '• Quick win: short tasks get a small boost.\n\n'
            '75+ critical · 50–74 high · 25–49 medium · under 25 low',
          ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
    ),
  );
}

/// "How it will rise": score now → … → at the latest start time.
List<Widget> _forecast(BuildContext context, Task task) {
  final now = context.read<AppState>().now;
  final points = scoreForecast(task, now);
  if (points.length < 2) return const [];
  final small = Theme.of(context).textTheme.bodySmall;
  return [
    const SizedBox(height: 8),
    Text('How it will rise', style: Theme.of(context).textTheme.titleSmall),
    const SizedBox(height: 4),
    for (final p in points)
      Row(children: [
        Expanded(
          child: Text(
            p == points.first
                ? 'Now'
                : p.isLatestStart
                    ? 'Latest start · ${formatDeadline(p.at, now)}'
                    : formatDeadline(p.at, now),
            style: small,
          ),
        ),
        Text('${p.score}',
            style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.scoreColor(p.score))),
      ]),
  ];
}

/// "⚠ Overlaps with Team meeting (3:30–4:00 PM)" line, one per clash.
class OverlapWarning extends StatelessWidget {
  final List<Overlap> overlaps;
  const OverlapWarning({super.key, required this.overlaps});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.overlapColor);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final o in overlaps.take(3))
        Row(children: [
          const Icon(Icons.warning_amber_rounded, size: 14, color: AppTheme.overlapColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Overlaps with ${o.otherName}${o.routine != null ? ' (routine)' : ''} · '
              '${formatTime(o.start)}–${formatTime(o.end)}',
              style: style,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ]),
      if (overlaps.length > 3) Text('+${overlaps.length - 3} more overlaps', style: style),
    ]);
  }
}

/// "⚠ Overlaps with Gym · 6:00–6:30 PM · Mon, Wed", one line per clash.
/// [day]: only show clashes on that day (used by the Schedule), and leave the
/// weekdays out.
class RoutineOverlapWarning extends StatelessWidget {
  final List<RoutineOverlap> overlaps;
  final DateTime? day;
  const RoutineOverlapWarning({super.key, required this.overlaps, this.day});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.overlapColor);
    final shown = day == null ? overlaps : overlaps.where((o) => o.occursOn(day!)).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final o in shown.take(3))
        Row(children: [
          const Icon(Icons.warning_amber_rounded, size: 14, color: AppTheme.overlapColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Overlaps with ${o.other.name} · '
              '${formatMinuteOfDay(o.startMinute % 1440)}–${formatMinuteOfDay(o.endMinute % 1440)}'
              '${day == null ? ' · ${formatWeekdays(o.weekdays)}' : ''}',
              style: style,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ]),
      if (shown.length > 3) Text('+${shown.length - 3} more overlaps', style: style),
    ]);
  }
}
