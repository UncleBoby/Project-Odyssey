import 'importance.dart';
import 'recurrence.dart';

enum TaskStatus { pending, done, dropped }

/// A to-do item. Immutable: change it with [copyWith].
class Task {
  final String id;
  final String title;
  final String notes;
  final DateTime deadline;

  /// How long the user thinks it will take.
  final int estimatedMinutes;

  /// 1 (low) to 5 (critical), chosen by the user. See [Importance].
  final int importance;

  /// Optional fixed start time (e.g. a meeting at 3 PM). Tasks with a start
  /// time are not moved by the planner and can overlap with other things.
  /// null = flexible: the planner picks when to do it.
  final DateTime? startAt;

  /// Optional "not before" time for a flexible task: the planner only uses
  /// the time between this and the deadline (e.g. "between 2 PM and 6 PM").
  /// Ignored when [startAt] is set. null = any time before the deadline.
  final DateTime? earliestStart;

  /// May the planner split this task into chunks across several free gaps?
  /// false = it must be done in one go (one continuous block).
  final bool allowSplit;

  final Recurrence recurrence;

  /// Alert this many minutes before the deadline. null = no alert.
  final int? reminderMinutesBefore;

  final TaskStatus status;
  final DateTime createdAt;
  final DateTime? completedAt;

  /// How long it really took (asked when the task is marked done).
  final int? actualMinutes;

  /// Priority score (0-100) at the moment the task was finished. For reports.
  final int? scoreAtCompletion;

  /// Minutes added while working ("this is taking longer").
  final int extraMinutes;

  /// Every time the user postponed this task.
  final List<DateTime> postponedAt;

  /// When the user last chose "Keep" on a drop suggestion for this task.
  final DateTime? keptAt;

  /// When the user removed the task (status = dropped).
  final DateTime? droppedAt;

  /// Stable integer id for the Android notification.
  final int notificationId;

  /// Links all instances of one recurring task together.
  final String? seriesId;

  const Task({
    required this.id,
    required this.title,
    this.notes = '',
    required this.deadline,
    required this.estimatedMinutes,
    this.importance = Importance.normal,
    this.startAt,
    this.earliestStart,
    this.allowSplit = true,
    this.recurrence = Recurrence.none,
    this.reminderMinutesBefore = 30,
    this.status = TaskStatus.pending,
    required this.createdAt,
    this.completedAt,
    this.actualMinutes,
    this.scoreAtCompletion,
    this.extraMinutes = 0,
    this.postponedAt = const [],
    this.keptAt,
    this.droppedAt,
    required this.notificationId,
    this.seriesId,
  });

  bool get isPending => status == TaskStatus.pending;
  bool get isDone => status == TaskStatus.done;
  bool get hasFixedStart => startAt != null;

  /// A flexible task limited to a time window (earliest start .. deadline).
  bool get hasWindow => earliestStart != null && startAt == null;

  /// Estimate plus any time added while working on it.
  int get plannedMinutes => estimatedMinutes + extraMinutes;

  /// End of a fixed-time task (null if flexible).
  DateTime? get fixedEnd => startAt?.add(Duration(minutes: plannedMinutes));

  int get postponeCount => postponedAt.length;

  bool isOverdue(DateTime now) => isPending && deadline.isBefore(now);

  /// Finished after the deadline.
  bool get finishedLate => isDone && completedAt != null && completedAt!.isAfter(deadline);

  /// Took longer than estimated (only known once done).
  int get overrunMinutes {
    if (actualMinutes == null) return extraMinutes;
    final diff = actualMinutes! - estimatedMinutes;
    return diff > 0 ? diff : 0;
  }

  DateTime? get reminderTime => reminderMinutesBefore == null
      ? null
      : deadline.subtract(Duration(minutes: reminderMinutesBefore!));

  static const _unset = Object();

  Task copyWith({
    String? title,
    String? notes,
    DateTime? deadline,
    int? estimatedMinutes,
    int? importance,
    Object? startAt = _unset,
    Object? earliestStart = _unset,
    bool? allowSplit,
    Recurrence? recurrence,
    Object? reminderMinutesBefore = _unset,
    TaskStatus? status,
    Object? completedAt = _unset,
    Object? actualMinutes = _unset,
    Object? scoreAtCompletion = _unset,
    int? extraMinutes,
    List<DateTime>? postponedAt,
    Object? keptAt = _unset,
    Object? droppedAt = _unset,
    String? seriesId,
  }) {
    return Task(
      id: id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      deadline: deadline ?? this.deadline,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      importance: importance ?? this.importance,
      startAt: identical(startAt, _unset) ? this.startAt : startAt as DateTime?,
      earliestStart:
          identical(earliestStart, _unset) ? this.earliestStart : earliestStart as DateTime?,
      allowSplit: allowSplit ?? this.allowSplit,
      recurrence: recurrence ?? this.recurrence,
      reminderMinutesBefore: identical(reminderMinutesBefore, _unset)
          ? this.reminderMinutesBefore
          : reminderMinutesBefore as int?,
      status: status ?? this.status,
      createdAt: createdAt,
      completedAt:
          identical(completedAt, _unset) ? this.completedAt : completedAt as DateTime?,
      actualMinutes:
          identical(actualMinutes, _unset) ? this.actualMinutes : actualMinutes as int?,
      scoreAtCompletion: identical(scoreAtCompletion, _unset)
          ? this.scoreAtCompletion
          : scoreAtCompletion as int?,
      extraMinutes: extraMinutes ?? this.extraMinutes,
      postponedAt: postponedAt ?? this.postponedAt,
      keptAt: identical(keptAt, _unset) ? this.keptAt : keptAt as DateTime?,
      droppedAt: identical(droppedAt, _unset) ? this.droppedAt : droppedAt as DateTime?,
      notificationId: notificationId,
      seriesId: seriesId ?? this.seriesId,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'notes': notes,
        'deadline': deadline.toIso8601String(),
        'estimatedMinutes': estimatedMinutes,
        'importance': importance,
        'startAt': startAt?.toIso8601String(),
        'earliestStart': earliestStart?.toIso8601String(),
        'allowSplit': allowSplit,
        'recurrence': recurrence.toJson(),
        'reminderMinutesBefore': reminderMinutesBefore,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'actualMinutes': actualMinutes,
        'scoreAtCompletion': scoreAtCompletion,
        'extraMinutes': extraMinutes,
        'postponedAt': postponedAt.map((d) => d.toIso8601String()).toList(),
        'keptAt': keptAt?.toIso8601String(),
        'droppedAt': droppedAt?.toIso8601String(),
        'notificationId': notificationId,
        'seriesId': seriesId,
      };

  factory Task.fromJson(Map<String, dynamic> j) {
    DateTime? d(String k) => j[k] == null ? null : DateTime.parse(j[k] as String);
    return Task(
      id: j['id'] as String,
      title: j['title'] as String,
      notes: (j['notes'] as String?) ?? '',
      deadline: DateTime.parse(j['deadline'] as String),
      estimatedMinutes: j['estimatedMinutes'] as int,
      // Build 1 saved 'priority' (high/medium/low); migrate to 5/3/1.
      importance: j['importance'] != null
          ? Importance.clampValue(j['importance'] as int)
          : Importance.fromLegacyPriority(j['priority'] as String?),
      startAt: d('startAt'),
      earliestStart: d('earliestStart'), // not saved before build 3.3
      allowSplit: (j['allowSplit'] as bool?) ?? true, // not saved before build 3
      recurrence: Recurrence.fromJson(j['recurrence'] as Map<String, dynamic>?),
      reminderMinutesBefore: j['reminderMinutesBefore'] as int?,
      status: TaskStatus.values.firstWhere((s) => s.name == j['status'],
          orElse: () => TaskStatus.pending),
      createdAt: DateTime.parse(j['createdAt'] as String),
      completedAt: d('completedAt'),
      actualMinutes: j['actualMinutes'] as int?,
      scoreAtCompletion: j['scoreAtCompletion'] as int?,
      extraMinutes: (j['extraMinutes'] as int?) ?? 0,
      postponedAt: ((j['postponedAt'] as List?) ?? const [])
          .map((e) => DateTime.parse(e as String))
          .toList(),
      keptAt: d('keptAt'),
      droppedAt: d('droppedAt'),
      notificationId: j['notificationId'] as int,
      seriesId: j['seriesId'] as String?,
    );
  }
}
