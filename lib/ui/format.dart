import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

String formatMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}

String formatTime(DateTime d) => DateFormat('h:mm a').format(d);

String formatMinuteOfDay(int minuteOfDay) =>
    formatTime(DateTime(2000, 1, 1).add(Duration(minutes: minuteOfDay)));

/// "Today 5:00 PM", "Tomorrow 9:00 AM", "Wed 3:00 PM", "12 Dec 3:00 PM".
String formatDeadline(DateTime d, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = day.difference(today).inDays;
  final time = formatTime(d);
  if (diff == 0) return 'Today $time';
  if (diff == 1) return 'Tomorrow $time';
  if (diff == -1) return 'Yesterday $time';
  if (diff > 1 && diff < 7) return '${DateFormat('EEE').format(d)} $time';
  return '${DateFormat('d MMM').format(d)} $time';
}

/// "in 3h", "in 2 days", "2h ago".
String formatRelative(DateTime d, DateTime now) {
  final diff = d.difference(now);
  final past = diff.isNegative;
  final m = diff.inMinutes.abs();
  final String s;
  if (m < 60) {
    s = '$m min';
  } else if (m < 48 * 60) {
    s = '${m ~/ 60}h';
  } else {
    s = '${m ~/ 1440} days';
  }
  return past ? '$s ago' : 'in $s';
}

String formatDayHeader(DateTime d, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final diff = DateTime(d.year, d.month, d.day).difference(today).inDays;
  final date = DateFormat('EEE, d MMM').format(d);
  if (diff == 0) return 'Today · $date';
  if (diff == 1) return 'Tomorrow · $date';
  return date;
}

TimeOfDay minuteToTimeOfDay(int m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);
int timeOfDayToMinute(TimeOfDay t) => t.hour * 60 + t.minute;

const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Reminder lead options shown in pickers (minutes; null = off).
const reminderOptions = <int?>[null, 0, 5, 15, 30, 60, 120, 1440];

String reminderLabel(int? m) {
  if (m == null) return 'No alert';
  if (m == 0) return 'At deadline';
  return '${m >= 1440 ? '1 day' : formatMinutes(m)} before';
}

/// "Every day", "Weekdays", "Weekends" or "Mon, Wed".
String formatWeekdays(Set<int> days) {
  if (days.length == 7) return 'Every day';
  if (days.length == 5 && days.containsAll({1, 2, 3, 4, 5})) return 'Weekdays';
  if (days.length == 2 && days.containsAll({6, 7})) return 'Weekends';
  final sorted = days.toList()..sort();
  return sorted.map((d) => weekdayShort[d - 1]).join(', ');
}
