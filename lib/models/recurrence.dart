enum RecurrenceType { none, daily, weekly, monthly }

/// "Repeat every [interval] [type]", e.g. every 2 weeks.
class Recurrence {
  final RecurrenceType type;
  final int interval;

  const Recurrence({this.type = RecurrenceType.none, this.interval = 1})
      : assert(interval >= 1);

  static const none = Recurrence();

  bool get isRecurring => type != RecurrenceType.none;

  /// The next occurrence after [from]. Monthly keeps the day of month,
  /// clamped to the last day of shorter months (Jan 31 -> Feb 28).
  DateTime next(DateTime from) {
    switch (type) {
      case RecurrenceType.none:
        return from;
      case RecurrenceType.daily:
        return DateTime(from.year, from.month, from.day + interval, from.hour, from.minute);
      case RecurrenceType.weekly:
        return DateTime(from.year, from.month, from.day + 7 * interval, from.hour, from.minute);
      case RecurrenceType.monthly:
        final targetMonth = from.month + interval;
        final lastDay = DateTime(from.year, targetMonth + 1, 0).day;
        final day = from.day > lastDay ? lastDay : from.day;
        return DateTime(from.year, targetMonth, day, from.hour, from.minute);
    }
  }

  String get label {
    if (!isRecurring) return 'Does not repeat';
    final unit = switch (type) {
      RecurrenceType.daily => 'day',
      RecurrenceType.weekly => 'week',
      RecurrenceType.monthly => 'month',
      RecurrenceType.none => '',
    };
    return interval == 1 ? 'Every $unit' : 'Every $interval ${unit}s';
  }

  Map<String, dynamic> toJson() => {'type': type.name, 'interval': interval};

  factory Recurrence.fromJson(Map<String, dynamic>? json) {
    if (json == null) return Recurrence.none;
    return Recurrence(
      type: RecurrenceType.values.firstWhere((t) => t.name == json['type'],
          orElse: () => RecurrenceType.none),
      interval: (json['interval'] as int?) ?? 1,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Recurrence && other.type == type && other.interval == interval;

  @override
  int get hashCode => Object.hash(type, interval);
}
