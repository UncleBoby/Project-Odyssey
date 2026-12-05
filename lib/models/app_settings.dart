/// User preferences.
class AppSettings {
  /// The planner only places tasks between these times (minutes after midnight).
  final int dayStartMinute;
  final int dayEndMinute;

  /// Reminder lead time pre-filled for new tasks. null = no alert.
  final int? defaultReminderMinutes;

  const AppSettings({
    this.dayStartMinute = 8 * 60,
    this.dayEndMinute = 23 * 60,
    this.defaultReminderMinutes = 30,
  });

  static const _unset = Object();

  AppSettings copyWith({
    int? dayStartMinute,
    int? dayEndMinute,
    Object? defaultReminderMinutes = _unset,
  }) =>
      AppSettings(
        dayStartMinute: dayStartMinute ?? this.dayStartMinute,
        dayEndMinute: dayEndMinute ?? this.dayEndMinute,
        defaultReminderMinutes: identical(defaultReminderMinutes, _unset)
            ? this.defaultReminderMinutes
            : defaultReminderMinutes as int?,
      );

  Map<String, dynamic> toJson() => {
        'dayStartMinute': dayStartMinute,
        'dayEndMinute': dayEndMinute,
        'defaultReminderMinutes': defaultReminderMinutes,
      };

  factory AppSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const AppSettings();
    return AppSettings(
      dayStartMinute: (j['dayStartMinute'] as int?) ?? 8 * 60,
      dayEndMinute: (j['dayEndMinute'] as int?) ?? 23 * 60,
      defaultReminderMinutes: j.containsKey('defaultReminderMinutes')
          ? j['defaultReminderMinutes'] as int?
          : 30,
    );
  }
}
