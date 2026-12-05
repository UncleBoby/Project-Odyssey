import 'dart:math' as math;

import '../models/importance.dart';
import '../models/task.dart';

/// Priority score, 0-100. Higher = do it sooner. It goes up as the deadline
/// gets closer.
///
///   score = importance (0-40)
///         + urgency    (0-45)
///         + overdue    (0 or 5)
///         + postponed  (0-6)
///         + quick win  (0-4)
///
/// * Importance: the user's 1-5 rating. 1 = 0, 2 = 10, 3 = 20, 4 = 30, 5 = 40.
/// * Urgency: based on "slack" = time left before the deadline minus the time
///   the task needs (i.e. how long until you must start).
///   urgency = 45 x (1 - slack / 7 days)^2, so it starts rising 7 days before
///   you must start and climbs faster near the end:
///   7 days = 0, 3 days = 14.7, 1 day = 33.1, 12 h = 38.8, 0 = 45.
/// * Overdue: +5 if the deadline has passed (urgency is already at its max).
/// * Postponed: +2 for each time it was postponed, at most +6.
/// * Quick win: +4 if it takes 15 min or less, +2 if 30 min or less.
///
/// All weights are in [ScoreWeights] so they are easy to tune.
class ScoreWeights {
  static const importance = 40.0;
  static const urgency = 45.0;

  /// Urgency starts rising this many hours before the latest start time.
  static const urgencyWindowHours = 7 * 24.0;
  static const overdue = 5.0;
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

  /// Hours until the task must be started to finish by the deadline
  /// (negative = already too late).
  final double slackHours;

  const ScoreBreakdown({
    required this.importance,
    required this.urgency,
    required this.overdue,
    required this.postponed,
    required this.quickWin,
    this.slackHours = 0,
  });

  int get total =>
      (importance + urgency + overdue + postponed + quickWin).round().clamp(0, 100);
}

/// Urgency points for a given slack (hours until the task must be started).
double urgencyFor(double slackHours) {
  if (slackHours <= 0) return ScoreWeights.urgency;
  if (slackHours >= ScoreWeights.urgencyWindowHours) return 0;
  final f = 1 - slackHours / ScoreWeights.urgencyWindowHours;
  return ScoreWeights.urgency * f * f;
}

ScoreBreakdown scoreBreakdown(Task t, DateTime now) {
  final importance =
      (Importance.clampValue(t.importance) - 1) / (Importance.max - 1) * ScoreWeights.importance;

  final slackHours = t.deadline.difference(now).inMinutes / 60 - t.plannedMinutes / 60;
  final urgency = urgencyFor(slackHours);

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
    slackHours: slackHours,
  );
}

/// The 0-100 priority score of [t] at time [now].
int priorityScore(Task t, DateTime now) => scoreBreakdown(t, now).total;

/// One point of "how the score will rise" (shown in the score dialog).
class ScorePoint {
  final DateTime at;
  final int score;

  /// true for the latest moment the task can start and still be on time.
  final bool isLatestStart;
  const ScorePoint(this.at, this.score, {this.isLatestStart = false});
}

/// The score now and at a few later moments before the deadline: in 1 day,
/// in 3 days (only if still before the latest start), and at the latest start.
List<ScorePoint> scoreForecast(Task t, DateTime now) {
  final latestStart = t.deadline.subtract(Duration(minutes: t.plannedMinutes));
  final points = <ScorePoint>[ScorePoint(now, priorityScore(t, now))];
  if (!latestStart.isAfter(now)) return points;
  for (final d in const [Duration(days: 3), Duration(days: 1), Duration(hours: 6)]) {
    final at = latestStart.subtract(d);
    if (at.isAfter(now)) points.add(ScorePoint(at, priorityScore(t, at)));
  }
  points.add(ScorePoint(latestStart, priorityScore(t, latestStart), isLatestStart: true));
  return points;
}

/// Score bands, used for colours and labels.
enum ScoreBand { low, medium, high, critical }

ScoreBand scoreBand(int score) => score >= 75
    ? ScoreBand.critical
    : score >= 50
        ? ScoreBand.high
        : score >= 25
            ? ScoreBand.medium
            : ScoreBand.low;
