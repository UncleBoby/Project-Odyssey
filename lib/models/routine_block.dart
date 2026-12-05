/// A fixed part of the day that tasks are scheduled around,
/// e.g. "Shower 07:00, 20 min" or "Solat Zohor 13:15, 15 min".
class RoutineBlock {
  final String id;
  final String name;

  /// Start time as minutes after midnight (e.g. 7:30 = 450).
  final int startMinute;
  final int durationMinutes;

  /// Days it happens on, using DateTime.weekday numbers (1 = Monday ... 7 = Sunday).
  final Set<int> weekdays;

  const RoutineBlock({
    required this.id,
    required this.name,
    required this.startMinute,
    required this.durationMinutes,
    this.weekdays = const {1, 2, 3, 4, 5, 6, 7},
  });

  int get endMinute => startMinute + durationMinutes;

  bool occursOn(DateTime day) => weekdays.contains(day.weekday);

  DateTime startOn(DateTime day) =>
      DateTime(day.year, day.month, day.day).add(Duration(minutes: startMinute));

  DateTime endOn(DateTime day) => startOn(day).add(Duration(minutes: durationMinutes));

  RoutineBlock copyWith({
    String? name,
    int? startMinute,
    int? durationMinutes,
    Set<int>? weekdays,
  }) =>
      RoutineBlock(
        id: id,
        name: name ?? this.name,
        startMinute: startMinute ?? this.startMinute,
        durationMinutes: durationMinutes ?? this.durationMinutes,
        weekdays: weekdays ?? this.weekdays,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'startMinute': startMinute,
        'durationMinutes': durationMinutes,
        'weekdays': weekdays.toList()..sort(),
      };

  factory RoutineBlock.fromJson(Map<String, dynamic> j) => RoutineBlock(
        id: j['id'] as String,
        name: j['name'] as String,
        startMinute: j['startMinute'] as int,
        durationMinutes: j['durationMinutes'] as int,
        weekdays: ((j['weekdays'] as List?) ?? const [1, 2, 3, 4, 5, 6, 7])
            .map((e) => e as int)
            .toSet(),
      );
}
