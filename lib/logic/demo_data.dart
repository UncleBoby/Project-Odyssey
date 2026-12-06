import '../models/recurrence.dart';
import '../models/routine_block.dart';
import '../models/task.dart';
import 'ids.dart';
import 'priority_score.dart';

/// Sample routine for a demo (Malaysian student/office day).
List<RoutineBlock> demoRoutines() {
  RoutineBlock r(String name, int h, int m, int dur,
          [Set<int> days = const {1, 2, 3, 4, 5, 6, 7}, bool duringTasks = false]) =>
      RoutineBlock(
          id: newId(),
          name: name,
          startMinute: h * 60 + m,
          durationMinutes: dur,
          weekdays: days,
          allowTaskOverlap: duringTasks);
  const every = {1, 2, 3, 4, 5, 6, 7};
  return [
    r('Subuh + shower', 6, 0, 30),
    r('Breakfast', 7, 30, 30),
    // Prayers can be done during a task (e.g. an outing): they don't block time.
    r('Solat Zohor', 13, 15, 15, every, true),
    r('Lunch', 13, 30, 45),
    r('Solat Asar', 16, 45, 15, every, true),
    r('Solat Maghrib', 19, 20, 15, every, true),
    r('Dinner', 19, 40, 40),
    r('Solat Isyak', 20, 40, 15, every, true),
    r('Gym', 17, 30, 60, {1, 3, 5}),
    // Overlaps the gym on Mon and Wed (shows the routine overlap warning).
    r('Tuition class', 18, 0, 60, {1, 3}),
  ];
}

/// Sample tasks, including some history so the reports have data.
List<Task> demoTasks(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime at(int dayOffset, int h, [int m = 0]) =>
      DateTime(today.year, today.month, today.day + dayOffset, h, m);

  Task t(String title, DateTime deadline, int minutes, int p,
          {Recurrence rec = Recurrence.none,
          TaskStatus status = TaskStatus.pending,
          DateTime? completedAt,
          int? actual,
          List<DateTime> postponed = const [],
          DateTime? startAt,
          DateTime? earliestStart,
          DateTime? droppedAt,
          String notes = ''}) {
    final task =
      Task(
        id: newId(),
        title: title,
        notes: notes,
        deadline: deadline,
        estimatedMinutes: minutes,
        importance: p,
        startAt: startAt,
        earliestStart: earliestStart,
        droppedAt: droppedAt,
        recurrence: rec,
        reminderMinutesBefore: 30,
        status: status,
        createdAt: now.subtract(const Duration(days: 10)),
        completedAt: completedAt,
        actualMinutes: actual,
        postponedAt: postponed,
        notificationId: newNotificationId(),
      );
    // Remember the score at the time it was finished (used by reports).
    return completedAt == null
        ? task
        : task.copyWith(scoreAtCompletion: priorityScore(task.copyWith(status: TaskStatus.pending), completedAt));
  }

  return [
    // Upcoming work
    t('Hackathon: finish app demo', at(1, 18), 240, 5,
        notes: 'Record a 2-minute video for the judges'),
    t('Pitch deck slides', at(2, 12), 120, 5),
    t('Reply to team emails', at(0, 22), 20, 3,
        rec: const Recurrence(type: RecurrenceType.daily)),
    t('Read chapter 4 for class', at(1, 23), 90, 2),
    t('Pay phone bill', at(3, 17), 10, 3,
        rec: const Recurrence(type: RecurrenceType.monthly)),
    t('Weekly grocery run', at(4, 20), 60, 3,
        rec: const Recurrence(type: RecurrenceType.weekly)),
    t('Clean room', at(0, 23), 60, 1, postponed: [at(-6, 21), at(-4, 21), at(-2, 21)]),
    t('Laundry', at(1, 21), 45, 2, postponed: [at(-3, 20), at(-1, 20)]),
    // Later work, so the Schedule has tasks beyond the first few days
    t('Mentor review session', at(8, 11), 60, 3, startAt: at(8, 10)),
    t('Final project report', at(10, 17), 300, 4, notes: 'Due in 10 days'),
    // Fixed-time tasks (two overlap each other, one overlaps lunch)
    t('Team meeting', at(1, 16), 60, 4, startAt: at(1, 15)),
    t('Call with mentor', at(1, 16), 30, 4, startAt: at(1, 15, 30)),
    t('Lunch with sponsor', at(1, 14, 30), 60, 3, startAt: at(1, 13, 30)),
    // Fixed outing during Solat Asar: shown as a note, not a warning.
    t('Family outing', at(2, 18, 30), 150, 2, startAt: at(2, 16)),
    // Only between 9 AM and noon the day after tomorrow.
    t('Print pitch handouts', at(2, 12), 30, 3, earliestStart: at(2, 9)),
    // Overdue
    t('Return library book', at(-3, 17), 20, 1),
    // History for reports
    t('Design club poster', at(-1, 12), 30, 1, status: TaskStatus.dropped, droppedAt: at(-2, 10)),
    t('Team kickoff meeting', at(-6, 10), 60, 5,
        status: TaskStatus.done, completedAt: at(-6, 10), actual: 60),
    t('Set up Flutter', at(-5, 18), 60, 5,
        status: TaskStatus.done, completedAt: at(-5, 17), actual: 95),
    t('Draft feature list', at(-4, 12), 45, 3,
        status: TaskStatus.done, completedAt: at(-4, 14), actual: 50),
    t('Assignment 2', at(-3, 23, 59), 180, 5,
        status: TaskStatus.done, completedAt: at(-3, 22), actual: 210),
    t('Gym bag prep', at(-2, 7), 10, 1,
        status: TaskStatus.done, completedAt: at(-2, 6, 50), actual: 10),
    t('Design wireframes', at(-1, 16), 90, 3,
        status: TaskStatus.done, completedAt: at(-1, 18), actual: 120),
    t('Call mum', at(-1, 21), 20, 3,
        status: TaskStatus.done, completedAt: at(-1, 20, 30), actual: 25),
    t('Read hackathon rules', at(0, 23, 59), 20, 4,
        status: TaskStatus.done, completedAt: now.subtract(const Duration(hours: 1)), actual: 15),
  ];
}
