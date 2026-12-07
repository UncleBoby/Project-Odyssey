
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/overlaps.dart';
import '../../logic/priority_score.dart';
import '../../models/importance.dart';
import '../../models/task.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';

/// Small crisp pastel pill showing the priority score. Tap for the breakdown.
class ScoreBadge extends StatelessWidget {
  final Task task;
  final int score;
  final ScoreBreakdown breakdown;

  const ScoreBadge({super.key, required this.task, required this.score, required this.breakdown});

  /// Solid pastel fill + bold text of the same hue, per score band.
  static const _bands = <ScoreBand, (Color, Color)>{
    ScoreBand.critical: (Color(0xFFFEF2F2), Color(0xFFDC2626)),
    ScoreBand.high: (Color(0xFFFFF7ED), Color(0xFFEA580C)),
    ScoreBand.medium: (Color(0xFFEFF6FF), Color(0xFF2563EB)),
    ScoreBand.low: (Color(0xFFF0FDF4), Color(0xFF16A34A)),
  };

  @override
  Widget build(BuildContext context) {
    final (fill, fg) = _bands[scoreBand(score)]!;
    final pill = BorderRadius.circular(100);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: pill,
        onTap: () => showScoreInfo(context, task, breakdown),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: pill,
            border: Border.all(width: 1, color: fg.withValues(alpha: 0.25)),
          ),
          child: Text(
            '$score',
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w700,
              fontSize: 13,
              fontFeatures: const [FontFeature.tabularFigures()],
              letterSpacing: 0.2,
            ),
          ),
        ),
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? _litOverlap : AppTheme.overlapText;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: fg, letterSpacing: -0.05);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final o in overlaps.take(3))
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: _OverlapPill(
              leading: _OverlapIcon(dark: dark, fg: fg),
              text: 'Overlaps with ${o.otherName}${o.routine != null ? ' (routine)' : ''} · '
                  '${formatTime(o.start)}–${formatTime(o.end)}',
              fg: fg,
              dark: dark,
              style: style,
            ),
          ),
        if (overlaps.length > 3) Text('+${overlaps.length - 3} more overlaps', style: style),
      ],
    );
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? _litOverlap : AppTheme.overlapText;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: fg, letterSpacing: -0.05);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final o in shown.take(3))
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: _OverlapPill(
              leading: _OverlapIcon(dark: dark, fg: fg),
              text: 'Overlaps with ${o.other.name} · '
                  '${formatMinuteOfDay(o.startMinute % 1440)}–${formatMinuteOfDay(o.endMinute % 1440)}'
                  '${day == null ? ' · ${formatWeekdays(o.weekdays)}' : ''}',
              fg: fg,
              dark: dark,
              style: style,
            ),
          ),
        if (shown.length > 3) Text('+${shown.length - 3} more overlaps', style: style),
      ],
    );
  }

  List<RoutineOverlap> get shown => day == null ? overlaps : overlaps.where((o) => o.occursOn(day!)).toList();
}

/// Brightened amber used for warning text on dark obsidian glass.
const _litOverlap = Color(0xFFFFB172);

/// Clean flat amber warning pill: pastel fill, crisp text, no shadows.
class _OverlapPill extends StatelessWidget {
  final Widget leading;
  final String text;
  final Color fg;
  final bool dark;
  final TextStyle? style;

  const _OverlapPill({required this.leading, required this.text, required this.fg, required this.dark, this.style});

  @override
  Widget build(BuildContext context) {
    final pill = BorderRadius.circular(100);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: pill,
        color: dark ? fg.withValues(alpha: 0.14) : AppTheme.overlapFill,
        border: Border.all(
          width: 1,
          color: dark ? fg.withValues(alpha: 0.30) : AppTheme.overlapBorder,
        ),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        leading,
        const SizedBox(width: 5),
        Flexible(child: Text(text, style: style, overflow: TextOverflow.ellipsis)),
      ]),
    );
  }
}

/// SF-style rounded warning glyph inside a tiny tinted disc.
class _OverlapIcon extends StatelessWidget {
  final bool dark;
  final Color fg;
  const _OverlapIcon({required this.dark, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 15,
      height: 15,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fg.withValues(alpha: dark ? 0.28 : 0.20),
      ),
      child: Center(
        child: Icon(Icons.warning_amber_rounded, size: 10, color: fg),
      ),
    );
  }
}