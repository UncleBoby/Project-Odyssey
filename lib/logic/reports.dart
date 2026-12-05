import 'package:intl/intl.dart';

import '../models/task.dart';

enum ReportPeriod { week, month }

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

  final List<ChartBar> bars;

  const PeriodReport({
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

  String get title {
    final f = DateFormat('d MMM');
    return period == ReportPeriod.week
        ? '${f.format(start)} – ${f.format(end.subtract(const Duration(days: 1)))}'
        : DateFormat('MMMM yyyy').format(start);
  }

  /// Share of tasks due in this period that were finished on time (0..1).
  double get onTimeRate {
    final due = done + overdue;
    return due == 0 ? 0 : doneOnTime / due;
  }

  /// Actual / estimated time for finished tasks. 1.3 = 30% longer than planned.
  double? get estimateAccuracy => estimatedMinutes == 0 ? null : actualMinutes / estimatedMinutes;
}

/// First day of the week (Monday) or month containing [anchor].
DateTime periodStart(ReportPeriod p, DateTime anchor) => p == ReportPeriod.week
    ? DateTime(anchor.year, anchor.month, anchor.day - (anchor.weekday - 1))
    : DateTime(anchor.year, anchor.month, 1);

DateTime periodEnd(ReportPeriod p, DateTime start) => p == ReportPeriod.week
    ? DateTime(start.year, start.month, start.day + 7)
    : DateTime(start.year, start.month + 1, 1);

/// Moves [anchor] by [steps] weeks or months (negative = back).
DateTime shiftPeriod(ReportPeriod p, DateTime anchor, int steps) => p == ReportPeriod.week
    ? DateTime(anchor.year, anchor.month, anchor.day + 7 * steps)
    : DateTime(anchor.year, anchor.month + steps, 1);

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

  final bars = <ChartBar>[];
  if (period == ReportPeriod.week) {
    for (var i = 0; i < 7; i++) {
      final day = DateTime(start.year, start.month, start.day + i);
      final next = DateTime(day.year, day.month, day.day + 1);
      final ofDay = done.where((t) => !t.completedAt!.isBefore(day) && t.completedAt!.isBefore(next));
      final late = ofDay.where((t) => t.finishedLate).length;
      bars.add(ChartBar(DateFormat('E').format(day), ofDay.length - late, late));
    }
  } else {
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
    bars: bars,
  );
}
