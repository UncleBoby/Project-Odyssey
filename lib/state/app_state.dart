import 'package:flutter/foundation.dart';

import '../data/repository.dart';
import '../logic/demo_data.dart';
import '../logic/ids.dart';
import '../logic/overlaps.dart';
import '../logic/planner.dart';
import '../logic/priority_score.dart';
import '../logic/recurrence_logic.dart';
import '../logic/reports.dart';
import '../logic/sorting.dart';
import '../logic/suggestions.dart';
import '../models/app_settings.dart';
import '../models/routine_block.dart';
import '../models/task.dart';
import '../services/notification_service.dart';

/// What happened when a task was marked done.
class CompletionResult {
  /// The next copy of a recurring task, if one was created.
  final Task? next;

  /// Minutes over the estimate (0 if on time or faster).
  final int overrunMinutes;

  /// Tasks that were on time before this report but now won't be.
  final List<Task> newlyAtRisk;

  const CompletionResult({this.next, this.overrunMinutes = 0, this.newlyAtRisk = const []});
}

/// The single source of truth for the UI. Screens read from it and call its
/// methods; they never touch storage or notifications directly.
class AppState extends ChangeNotifier {
  final Repository _repo;
  final TaskNotifier _notifier;
  final DateTime Function() _clock;

  /// [clock] lets tests control "now".
  AppState({
    required Repository repository,
    required TaskNotifier notifier,
    DateTime Function()? clock,
  })  : _repo = repository,
        _notifier = notifier, // ignore: prefer_initializing_formals
        _clock = clock ?? DateTime.now;

  List<Task> _tasks = [];
  List<RoutineBlock> _routines = [];
  AppSettings _settings = const AppSettings();
  bool _loaded = false;
  Plan? _plan;
  DateTime? _planBuiltAt;

  DateTime get now => _clock();
  bool get loaded => _loaded;
  List<Task> get allTasks => List.unmodifiable(_tasks);
  List<RoutineBlock> get routines =>
      List.unmodifiable(List.of(_routines)..sort((a, b) => a.startMinute.compareTo(b.startMinute)));
  AppSettings get settings => _settings;

  /// The saved task-list sort: main key and "then by" key.
  TaskSort get sortPrimary => TaskSort.fromName(_settings.sortPrimary, TaskSort.time);
  TaskSort get sortSecondary => TaskSort.fromName(_settings.sortSecondary, TaskSort.priority);

  Future<void> setSort(TaskSort primary, TaskSort secondary) => updateSettings(
      _settings.copyWith(sortPrimary: primary.name, sortSecondary: secondary.name));

  /// Pending tasks sorted by [primary] (default: the saved sort), then by [secondary].
  List<Task> pendingTasks([TaskSort? primary, TaskSort? secondary]) => sortTasks(
        _tasks.where((t) => t.isPending).toList(),
        primary ?? sortPrimary,
        now,
        secondary: primary == null ? sortSecondary : secondary,
      );

  /// Priority score 0-100 (see logic/priority_score.dart).
  int scoreOf(Task t) => priorityScore(t, now);
  ScoreBreakdown scoreBreakdownOf(Task t) => scoreBreakdown(t, now);

  /// Overlapping fixed-time tasks and routines, by task id.
  Map<String, List<Overlap>> get overlaps => findOverlaps(_tasks, _routines);

  /// Routine blocks that overlap each other, by routine id.
  Map<String, List<RoutineOverlap>> get routineOverlaps => findRoutineOverlaps(_routines);

  /// Finished tasks in the day / week / month containing [anchor].
  CompletedHistory history(ReportPeriod period, DateTime anchor) =>
      completedHistory(_tasks, period, anchor);

  List<Task> get completedTasks => _tasks.where((t) => t.isDone).toList()
    ..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));

  Task? taskById(String id) {
    for (final t in _tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// The current schedule. Rebuilt when data changes or a minute has passed.
  Plan get plan {
    final n = now;
    if (_plan == null || _planBuiltAt == null || n.difference(_planBuiltAt!).inMinutes >= 1) {
      _plan = _buildPlan(_tasks, n);
      _planBuiltAt = n;
    }
    return _plan!;
  }

  List<DropSuggestion> get dropSuggestions =>
      suggestDrops(tasks: _tasks, routines: _routines, settings: _settings, now: now);

  PeriodReport report(ReportPeriod period, DateTime anchor) =>
      buildReport(_tasks, period, anchor, now);

  // ---------------------------------------------------------------- loading

  /// Loads saved data first so the UI appears quickly, then sets up
  /// notifications (timezone data is slow to load on some phones).
  Future<void> load() async {
    final data = await _repo.load();
    _tasks = List.of(data.tasks);
    _routines = List.of(data.routines);
    _settings = data.settings;
    _loaded = true;
    _plan = null;
    notifyListeners();
    try {
      await _notifier.init();
      await _notifier.syncAll(_tasks, now);
    } catch (e) {
      debugPrint('Notification setup failed: $e');
    }
  }

  /// Called every minute by the UI so times and the plan stay current.
  void refreshClock() {
    _plan = null;
    notifyListeners();
  }

  /// Ask for notification permission. [exactAlarms] also opens Android's
  /// "Alarms & reminders" page; only do that from a button the user tapped.
  /// Alerts are re-scheduled afterwards so they use the new permission.
  Future<bool> requestNotificationPermission({bool exactAlarms = false}) async {
    final ok = await _notifier.requestPermissions(exactAlarms: exactAlarms);
    await _notifier.syncAll(_tasks, now);
    return ok;
  }
  Future<void> sendTestNotification() => _notifier.showTest();

  // ------------------------------------------------------------------ tasks

  Task newTaskDraft() => Task(
        id: newId(),
        title: '',
        deadline: _defaultDeadline(),
        estimatedMinutes: 30,
        allowSplit: _settings.splitByDefault,
        reminderMinutesBefore: _settings.defaultReminderMinutes,
        createdAt: now,
        notificationId: newNotificationId(),
      );

  /// Insert or replace (matched by id).
  Future<void> saveTask(Task task) async {
    final i = _tasks.indexWhere((t) => t.id == task.id);
    if (i >= 0) {
      _tasks[i] = task;
    } else {
      _tasks.add(task);
    }
    await _changed();
  }

  Future<void> deleteTask(String id) async {
    _tasks.removeWhere((t) => t.id == id);
    await _changed();
  }

  /// Mark done. [actualMinutes] is how long it really took; if it took longer
  /// than planned, the schedule shifts and any task that now can't make its
  /// deadline is returned in [CompletionResult.newlyAtRisk].
  Future<CompletionResult> completeTask(String id, {int? actualMinutes}) async {
    final t = taskById(id);
    if (t == null) return const CompletionResult();
    final before = plan.atRisk.map((x) => x.id).toSet();

    final done = t.copyWith(
      status: TaskStatus.done,
      completedAt: now,
      actualMinutes: actualMinutes ?? t.plannedMinutes,
      scoreAtCompletion: priorityScore(t, now),
    );
    _replace(done);
    var next = nextOccurrence(done, now);
    // Learn from overruns: the next copy of a recurring task uses the real duration.
    if (next != null && done.overrunMinutes > 0) {
      next = next.copyWith(estimatedMinutes: done.actualMinutes);
    }
    if (next != null) _tasks.add(next);
    await _changed();

    // The plan always starts from "now", so the time lost to an overrun is
    // already reflected. After an overrun, report everything now at risk.
    final atRisk = plan.atRisk;
    final newly = done.overrunMinutes > 0
        ? atRisk
        : atRisk.where((x) => !before.contains(x.id)).toList();
    return CompletionResult(next: next, overrunMinutes: done.overrunMinutes, newlyAtRisk: newly);
  }

  /// "This is taking longer than expected": add [minutes] to a pending task.
  /// Later tasks shift; returns tasks that newly can't make their deadline.
  Future<List<Task>> addExtraTime(String id, int minutes) async {
    final t = taskById(id);
    if (t == null) return const [];
    final before = plan.atRisk.map((x) => x.id).toSet();
    _replace(t.copyWith(extraMinutes: t.extraMinutes + minutes));
    await _changed();
    return plan.atRisk.where((x) => !before.contains(x.id)).toList();
  }

  /// Turn "allow splitting into chunks" on or off for every pending task.
  /// Returns how many tasks changed.
  Future<int> setSplitForAll(bool allow) async {
    var n = 0;
    for (var i = 0; i < _tasks.length; i++) {
      final t = _tasks[i];
      if (t.isPending && t.allowSplit != allow) {
        _tasks[i] = t.copyWith(allowSplit: allow);
        n++;
      }
    }
    if (n > 0) await _changed();
    return n;
  }

  Future<void> postpone(String id, DateTime newDeadline) async {
    final t = taskById(id);
    if (t == null) return;
    _replace(t.copyWith(deadline: newDeadline, postponedAt: [...t.postponedAt, now]));
    await _changed();
  }

  /// Remove from the list but keep it for reports. For a recurring task only
  /// this occurrence is removed; the next one is created and returned.
  Future<Task?> dropTask(String id) async {
    final t = taskById(id);
    if (t == null) return null;
    final n = now;
    final dropped = t.copyWith(status: TaskStatus.dropped, droppedAt: n);
    _replace(dropped);
    // The next copy is created at the same instant as the drop, so
    // [restoreTask] can find it again.
    final next = nextOccurrence(dropped, n);
    if (next != null) _tasks.add(next);
    await _changed();
    return next;
  }

  /// Undo a drop: the task is pending again. For a recurring task, the copy
  /// that [dropTask] created is removed again (if it is still pending).
  Future<void> restoreTask(String id) async {
    final t = taskById(id);
    if (t == null || t.status != TaskStatus.dropped) return;
    final series = t.seriesId ?? t.id;
    if (t.recurrence.isRecurring && t.droppedAt != null) {
      _tasks.removeWhere((x) =>
          x.isPending && x.id != t.id && x.seriesId == series && x.createdAt == t.droppedAt);
    }
    _replace(t.copyWith(status: TaskStatus.pending, droppedAt: null));
    await _changed();
  }

  /// User chose "Keep" on a drop suggestion; don't ask again for a day.
  Future<void> keepTask(String id) async {
    final t = taskById(id);
    if (t == null) return;
    _replace(t.copyWith(keptAt: now));
    await _changed();
  }

  Future<void> reopenTask(String id) async {
    final t = taskById(id);
    if (t == null) return;
    _replace(t.copyWith(status: TaskStatus.pending, completedAt: null, actualMinutes: null, scoreAtCompletion: null));
    await _changed();
  }

  // --------------------------------------------------------------- routines

  Future<void> saveRoutine(RoutineBlock r) async {
    final i = _routines.indexWhere((x) => x.id == r.id);
    if (i >= 0) {
      _routines[i] = r;
    } else {
      _routines.add(r);
    }
    await _changed(saveTasks: false, saveRoutines: true);
  }

  Future<void> deleteRoutine(String id) async {
    _routines.removeWhere((r) => r.id == id);
    await _changed(saveTasks: false, saveRoutines: true);
  }

  /// Skip a routine for one date only: its occurrence disappears from that
  /// day (freeing the time for tasks) while every future day keeps its
  /// regular schedule. Idempotent — skipping twice is a no-op.
  Future<void> skipRoutineForDate(String routineId, DateTime date) async {
    final i = _routines.indexWhere((r) => r.id == routineId);
    if (i < 0) return;
    final r = _routines[i];
    final key = RoutineBlock.dateKey(date);
    if (r.skippedDates.contains(key)) return;
    _routines[i] = r.copyWith(skippedDates: [...r.skippedDates, key]);
    await _changed(saveTasks: false, saveRoutines: true);
  }

  /// Undo of [skipRoutineForDate]: the routine's occurrence on that date is
  /// back and the schedule is rebuilt around it.
  Future<void> unskipRoutineForDate(String routineId, DateTime date) async {
    final i = _routines.indexWhere((r) => r.id == routineId);
    if (i < 0) return;
    final r = _routines[i];
    final key = RoutineBlock.dateKey(date);
    if (!r.skippedDates.contains(key)) return;
    _routines[i] = r.copyWith(skippedDates: r.skippedDates.where((d) => d != key).toList());
    await _changed(saveTasks: false, saveRoutines: true);
  }

  // --------------------------------------------------------------- settings

  Future<void> updateSettings(AppSettings s) async {
    _settings = s;
    await _repo.saveSettings(s);
    await _changed(saveTasks: false);
  }

  // ------------------------------------------------------------------- demo

  Future<void> loadDemoData() async {
    _tasks = demoTasks(now);
    _routines = demoRoutines();
    await _changed(saveRoutines: true);
  }

  Future<void> clearAll() async {
    _tasks = [];
    _routines = [];
    await _changed(saveRoutines: true);
  }

  // ---------------------------------------------------------------- helpers

  Plan _buildPlan(List<Task> tasks, DateTime n) =>
      Planner.build(tasks: tasks, routines: _routines, settings: _settings, now: n);

  void _replace(Task t) {
    final i = _tasks.indexWhere((x) => x.id == t.id);
    if (i >= 0) _tasks[i] = t;
  }

  DateTime _defaultDeadline() {
    final n = now;
    return DateTime(n.year, n.month, n.day + 1, 17);
  }

  Future<void> _changed({bool saveTasks = true, bool saveRoutines = false}) async {
    _plan = null;
    notifyListeners();
    if (saveTasks) await _repo.saveTasks(_tasks);
    if (saveRoutines) await _repo.saveRoutines(_routines);
    try {
      await _notifier.syncAll(_tasks, now);
    } catch (e) {
      debugPrint('Notification sync failed: $e');
    }
  }
}