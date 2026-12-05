import 'dart:math' as math;

import '../models/importance.dart';
import '../models/task.dart';

/// Priority score, 0-100. Higher = do it sooner.
///
///   score = importance (0-45)
///         + urgency    (0-35)
///         + overdue    (0 or 10)
///         + postponed  (0-6)
///         + quick win  (0-4)
///
/// * Importance: the user's 1-5 rating. 1 = 0, 2 = 11, 3 = 22.5, 4 = 34, 5 = 45.
/// * Urgency: based on "slack" = time left before the deadline minus the time
///   the task needs. No slack left = 35. Then 35 / (1 + slack hours / 12),
///   so 12 h of slack = 17.5, 1 day = 11.7, 3 days = 5.
/// * Overdue: +10 if the deadline has passed.
/// * Postponed: +2 for each time it was postponed, at most +6.
/// * Quick win: +4 if it takes 15 min or less, +2 if 30 min or less.
///
/// All weights are in [ScoreWeights] so they are easy to tune.
class ScoreWeights {
  static const importance = 45.0;
  static const urgency = 35.0;
  static const urgencyHalfLifeHours = 12.0;
  static const overdue = 10.0;
  static const perPostpone = 2.0;
  static const maxPostpone = 6.0;
  static const quickWin15 = 4.0;
  static const quickWin30 = 2.0;
}

/// The score and how it was made (for the "why this score?" dialog).
class ScoreBreakdown {
  final double importance;
  final double urgency;
  final double overdue;
  final double postponed;
  final double quickWin;

  const ScoreBreakdown({
    required this.importance,
    required this.urgency,
    required this.overdue,
    required this.postponed,
    required this.quickWin,
  });

  int get total =>
      (importance + urgency + overdue + postponed + quickWin).round().clamp(0, 100);
}

ScoreBreakdown scoreBreakdown(Task t, DateTime now) {
  final importance =
      (Importance.clampValue(t.importance) - 1) / (Importance.max - 1) * ScoreWeights.importance;

  final slackHours = t.deadline.difference(now).inMinutes / 60 - t.plannedMinutes / 60;
  final urgency = slackHours <= 0
      ? ScoreWeights.urgency
      : ScoreWeights.urgency / (1 + slackHours / ScoreWeights.urgencyHalfLifeHours);

  final overdue = t.isOverdue(now) ? ScoreWeights.overdue : 0.0;
  final postponed =
      math.min(ScoreWeights.maxPostpone, t.postponeCount * ScoreWeights.perPostpone);
  final quickWin = t.plannedMinutes <= 15
      ? ScoreWeights.quickWin15
      : t.plannedMinutes <= 30
          ? ScoreWeights.quickWin30
          : 0.0;

  return ScoreBreakdown(
    importance: importance,
    urgency: urgency,
    overdue: overdue,
    postponed: postponed,
    quickWin: quickWin,
  );
}

/// The 0-100 priority score of [t] at time [now].
int priorityScore(Task t, DateTime now) => scoreBreakdown(t, now).total;

/// Score bands, used for colours and labels.
enum ScoreBand { low, medium, high, critical }

ScoreBand scoreBand(int score) => score >= 75
    ? ScoreBand.critical
    : score >= 50
        ? ScoreBand.high
        : score >= 25
            ? ScoreBand.medium
            : ScoreBand.low;
