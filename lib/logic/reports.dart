import 'package:intl/intl.dart';

import '../models/task.dart';

enum ReportPeriod {
  day,
  week,
  month;

  String get label => switch (this) {
        ReportPeriod.day => 'Day',
        ReportPeriod.week => 'Week',
        ReportPeriod.month => 'Month',
      };
}

/// One bar in the report chart.
class ChartBar {
  final String label;
  final int onTime;
  final int late;
  const ChartBar(this.label, this.onTime, this.late);
  int get total => onTime + late;
}

/// Weekly or monthly summary.
class PeriodReport {
  final ReportPeriod period;
  final DateTime start; // inclusive
  final DateTime end; // exclusive

  final int done;
  final int doneOnTime;
  final int doneLate;

  /// Pending tasks whose deadline in this period has passed.
  final int overdue;

  /// Number of times tasks were postponed during this period.
  final int postponed;
  final int dropped;

  /// Tasks still pending with a deadline in this period (not yet due).
  final int upcoming;

  final int estimatedMinutes;
  final int actualMinutes;

  /// Finished tasks that took longer than estimated.
  final int overrunTasks;

  /// Average priority score (0-100) of finished tasks, at the time they were
  /// finished. null if none were scored.
  final double? averageScore;

  /// Finished tasks that scored 50 or more ("high" or "critical").
  final int highScoreDone;

  final List<ChartBar> bars;

  const PeriodReport({
    this.averageScore,
    this.highScoreDone = 0,
    required this.period,
    required this.start,
    required this.end,
    required this.done,
    required this.doneOnTime,
    required this.doneLate,
    required this.overdue,
    required this.postponed,
    required this.dropped,
    required this.upcoming,
    required this.estimatedMinutes,
    required this.actualMinutes,
    required this.overrunTasks,
    required this.bars,
  });

  String get title => periodTitle(period, start);

  /// Share of tasks due in this period that were finished on time (0..1).
  double get onTimeRate {
    final due = done + overdue;
    return due == 0 ? 0 : doneOnTime / due;
  }

  /// Actual / estimated time for finished tasks. 1.3 = 30% longer than planned.
  double? get estimateAccuracy => estimatedMinutes == 0 ? null : actualMinutes / estimatedMinutes;
}

/// Start of the day, week (Monday) or month containing [anchor].
DateTime periodStart(ReportPeriod p, DateTime anchor) => switch (p) {
      ReportPeriod.day => DateTime(anchor.year, anchor.month, anchor.day),
      ReportPeriod.week => DateTime(anchor.year, anchor.month, anchor.day - (anchor.weekday - 1)),
      ReportPeriod.month => DateTime(anchor.year, anchor.month, 1),
    };

DateTime periodEnd(ReportPeriod p, DateTime start) => switch (p) {
      ReportPeriod.day => DateTime(start.year, start.month, start.day + 1),
      ReportPeriod.week => DateTime(start.year, start.month, start.day + 7),
      ReportPeriod.month => DateTime(start.year, start.month + 1, 1),
    };

/// Moves [anchor] by [steps] days, weeks or months (negative = back).
DateTime shiftPeriod(ReportPeriod p, DateTime anchor, int steps) => switch (p) {
      ReportPeriod.day => DateTime(anchor.year, anchor.month, anchor.day + steps),
      ReportPeriod.week => DateTime(anchor.year, anchor.month, anchor.day + 7 * steps),
      ReportPeriod.month => DateTime(anchor.year, anchor.month + steps, 1),
    };

/// "Sat, 5 Dec 2026", "30 Nov – 6 Dec", "December 2026".
String periodTitle(ReportPeriod p, DateTime start) {
  final f = DateFormat('d MMM');
  return switch (p) {
    ReportPeriod.day => DateFormat('EEE, d MMM yyyy').format(start),
    ReportPeriod.week =>
      '${f.format(start)} – ${f.format(periodEnd(p, start).subtract(const Duration(days: 1)))}',
    ReportPeriod.month => DateFormat('MMMM yyyy').format(start),
  };
}

/// Finished tasks in one day / week / month, grouped by the day they were done.
class CompletedHistory {
  final ReportPeriod period;
  final DateTime start;
  final DateTime end;

  /// Days with at least one finished task, newest day first. Within a day,
  /// the most recently finished task comes first.
  final List<CompletedDay> days;

  /// Tasks the user dropped in this period, most recently dropped first.
  final List<Task> dropped;

  const CompletedHistory(this.period, this.start, this.end, this.days, [this.dropped = const []]);

  String get title => periodTitle(period, start);
  int get count => days.fold(0, (n, d) => n + d.tasks.length);
  int get lateCount => days.fold(0, (n, d) => n + d.tasks.where((t) => t.finishedLate).length);
  int get estimatedMinutes => days.fold(0, (n, d) => n + d.estimatedMinutes);
  int get actualMinutes => days.fold(0, (n, d) => n + d.actualMinutes);
}

class CompletedDay {
  final DateTime day;
  final List<Task> tasks;
  const CompletedDay(this.day, this.tasks);

  int get estimatedMinutes => tasks.fold(0, (n, t) => n + t.estimatedMinutes);
  int get actualMinutes => tasks.fold(0, (n, t) => n + (t.actualMinutes ?? t.estimatedMinutes));
}

CompletedHistory completedHistory(List<Task> tasks, ReportPeriod period, DateTime anchor) {
  final start = periodStart(period, anchor);
  final end = periodEnd(period, start);
  final done = tasks
      .where((t) => t.isDone && t.completedAt != null &&
          !t.completedAt!.isBefore(start) && t.completedAt!.isBefore(end))
      .toList()
    ..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));

  final byDay = <DateTime, List<Task>>{};
  for (final t in done) {
    final c = t.completedAt!;
    (byDay[DateTime(c.year, c.month, c.day)] ??= []).add(t);
  }
  final days = byDay.entries.map((e) => CompletedDay(e.key, e.value)).toList()
    ..sort((a, b) => b.day.compareTo(a.day));
  final dropped = tasks
      .where((t) => t.status == TaskStatus.dropped && t.droppedAt != null &&
          !t.droppedAt!.isBefore(start) && t.droppedAt!.isBefore(end))
      .toList()
    ..sort((a, b) => b.droppedAt!.compareTo(a.droppedAt!));
  return CompletedHistory(period, start, end, days, dropped);
}

PeriodReport buildReport(List<Task> tasks, ReportPeriod period, DateTime anchor, DateTime now) {
  final start = periodStart(period, anchor);
  final end = periodEnd(period, start);
  bool inRange(DateTime? d) => d != null && !d.isBefore(start) && d.isBefore(end);

  final done = tasks.where((t) => t.isDone && inRange(t.completedAt)).toList();
  final doneLate = done.where((t) => t.finishedLate).length;
  final overdue = tasks.where((t) => t.isPending && inRange(t.deadline) && t.deadline.isBefore(now));
  final upcoming = tasks.where((t) => t.isPending && inRange(t.deadline) && !t.deadline.isBefore(now));
  final postponed = tasks.fold<int>(0, (n, t) => n + t.postponedAt.where(inRange).length);
  final dropped = tasks.where((t) => t.status == TaskStatus.dropped && inRange(t.droppedAt));

  final timed = done.where((t) => t.actualMinutes != null);
  final estimated = timed.fold<int>(0, (n, t) => n + t.estimatedMinutes);
  final actual = timed.fold<int>(0, (n, t) => n + t.actualMinutes!);
  final overrun = timed.where((t) => t.actualMinutes! > t.estimatedMinutes).length;
  final scored = done.where((t) => t.scoreAtCompletion != null).toList();

  final bars = <ChartBar>[];
  if (period == ReportPeriod.week) {
    for (var i = 0; i < 7; i++) {
      final day = DateTime(start.year, start.month, start.day + i);
      final next = DateTime(day.year, day.month, day.day + 1);
      final ofDay = done.where((t) => !t.completedAt!.isBefore(day) && t.completedAt!.isBefore(next));
      final late = ofDay.where((t) => t.finishedLate).length;
      bars.add(ChartBar(DateFormat('E').format(day), ofDay.length - late, late));
    }
  } else if (period == ReportPeriod.month) {
    // One bar per week of the month (days 1-7, 8-14, ...).
    var weekStart = start;
    var i = 1;
    while (weekStart.isBefore(end)) {
      var weekEnd = DateTime(weekStart.year, weekStart.month, weekStart.day + 7);
      if (weekEnd.isAfter(end)) weekEnd = end;
      final ws = weekStart, we = weekEnd;
      final ofWeek = done.where((t) => !t.completedAt!.isBefore(ws) && t.completedAt!.isBefore(we));
      final late = ofWeek.where((t) => t.finishedLate).length;
      bars.add(ChartBar('W$i', ofWeek.length - late, late));
      weekStart = weekEnd;
      i++;
    }
  }

  return PeriodReport(
    period: period,
    start: start,
    end: end,
    done: done.length,
    doneOnTime: done.length - doneLate,
    doneLate: doneLate,
    overdue: overdue.length,
    postponed: postponed,
    dropped: dropped.length,
    upcoming: upcoming.length,
    estimatedMinutes: estimated,
    actualMinutes: actual,
    overrunTasks: overrun,
    averageScore: scored.isEmpty
        ? null
        : scored.fold<int>(0, (n, t) => n + t.scoreAtCompletion!) / scored.length,
    highScoreDone: scored.where((t) => t.scoreAtCompletion! >= 50).length,
    bars: bars,
  );
}
