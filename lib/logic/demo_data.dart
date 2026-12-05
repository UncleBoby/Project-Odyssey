import '../models/priority.dart';
import '../models/recurrence.dart';
import '../models/routine_block.dart';
import '../models/task.dart';
import 'ids.dart';

/// Sample routine for a demo (Malaysian student/office day).
List<RoutineBlock> demoRoutines() {
  RoutineBlock r(String name, int h, int m, int dur, [Set<int> days = const {1, 2, 3, 4, 5, 6, 7}]) =>
      RoutineBlock(id: newId(), name: name, startMinute: h * 60 + m, durationMinutes: dur, weekdays: days);
  return [
    r('Subuh + shower', 6, 0, 30),
    r('Breakfast', 7, 30, 30),
    r('Solat Zohor', 13, 15, 15),
    r('Lunch', 13, 30, 45),
    r('Solat Asar', 16, 45, 15),
    r('Solat Maghrib', 19, 20, 15),
    r('Dinner', 19, 40, 40),
    r('Solat Isyak', 20, 40, 15),
    r('Gym', 17, 30, 60, {1, 3, 5}),
  ];
}

/// Sample tasks, including some history so the reports have data.
List<Task> demoTasks(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime at(int dayOffset, int h, [int m = 0]) =>
      DateTime(today.year, today.month, today.day + dayOffset, h, m);

  Task t(String title, DateTime deadline, int minutes, Priority p,
          {Recurrence rec = Recurrence.none,
          TaskStatus status = TaskStatus.pending,
          DateTime? completedAt,
          int? actual,
          List<DateTime> postponed = const [],
          String notes = ''}) =>
      Task(
        id: newId(),
        title: title,
        notes: notes,
        deadline: deadline,
        estimatedMinutes: minutes,
        priority: p,
        recurrence: rec,
        reminderMinutesBefore: 30,
        status: status,
        createdAt: now.subtract(const Duration(days: 10)),
        completedAt: completedAt,
        actualMinutes: actual,
        postponedAt: postponed,
        notificationId: newNotificationId(),
      );

  return [
    // Upcoming work
    t('Hackathon: finish app demo', at(1, 18), 240, Priority.high,
        notes: 'Record a 2-minute video for the judges'),
    t('Pitch deck slides', at(2, 12), 120, Priority.high),
    t('Reply to team emails', at(0, 22), 20, Priority.medium,
        rec: const Recurrence(type: RecurrenceType.daily)),
    t('Laundry', at(1, 21), 45, Priority.low, postponed: [at(-3, 20), at(-1, 20)]),
    t('Read chapter 4 for class', at(1, 23), 90, Priority.low),
    t('Pay phone bill', at(3, 17), 10, Priority.medium,
        rec: const Recurrence(type: RecurrenceType.monthly)),
    t('Weekly grocery run', at(4, 20), 60, Priority.medium,
        rec: const Recurrence(type: RecurrenceType.weekly)),
    t('Clean room', at(0, 23), 60, Priority.low, postponed: [at(-6, 21), at(-4, 21), at(-2, 21)]),
    // Overdue
    t('Return library book', at(-3, 17), 20, Priority.low),
    // History for reports
    t('Team kickoff meeting', at(-6, 10), 60, Priority.high,
        status: TaskStatus.done, completedAt: at(-6, 10), actual: 60),
    t('Set up Flutter', at(-5, 18), 60, Priority.high,
        status: TaskStatus.done, completedAt: at(-5, 17), actual: 95),
    t('Draft feature list', at(-4, 12), 45, Priority.medium,
        status: TaskStatus.done, completedAt: at(-4, 14), actual: 50),
    t('Assignment 2', at(-3, 23, 59), 180, Priority.high,
        status: TaskStatus.done, completedAt: at(-3, 22), actual: 210),
    t('Gym bag prep', at(-2, 7), 10, Priority.low,
        status: TaskStatus.done, completedAt: at(-2, 6, 50), actual: 10),
    t('Design wireframes', at(-1, 16), 90, Priority.medium,
        status: TaskStatus.done, completedAt: at(-1, 18), actual: 120),
    t('Call mum', at(-1, 21), 20, Priority.medium,
        status: TaskStatus.done, completedAt: at(-1, 20, 30), actual: 25),
  ];
}
