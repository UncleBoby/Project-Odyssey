import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/task.dart';

/// What the app needs from a notifier. Tests use [NoopNotifier].
abstract class TaskNotifier {
  Future<void> init();

  /// Ask for notification permission (Android 13+). With [exactAlarms], also
  /// open the system "Alarms & reminders" page so alerts arrive on time.
  Future<bool> requestPermissions({bool exactAlarms = false});

  /// Replace all scheduled alerts with ones for [tasks].
  Future<void> syncAll(List<Task> tasks, DateTime now);

  Future<void> showTest();
}

class NoopNotifier implements TaskNotifier {
  @override
  Future<void> init() async {}
  @override
  Future<bool> requestPermissions({bool exactAlarms = false}) async => true;
  @override
  Future<void> syncAll(List<Task> tasks, DateTime now) async {}
  @override
  Future<void> showTest() async {}
}

/// Deadline alerts using Android notifications.
class LocalNotifier implements TaskNotifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _exactAllowed = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'deadlines',
      'Deadline alerts',
      channelDescription: 'Reminders before a task is due',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
    } catch (e) {
      debugPrint('Timezone setup failed, using UTC: $e');
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _exactAllowed = await _android?.canScheduleExactNotifications() ?? false;
    _ready = true;
  }

  @override
  Future<bool> requestPermissions({bool exactAlarms = false}) async {
    final granted = await _android?.requestNotificationsPermission() ?? true;
    _exactAllowed = await _android?.canScheduleExactNotifications() ?? false;
    if (exactAlarms && !_exactAllowed) {
      // Opens the system "Alarms & reminders" screen. If the user says no,
      // alerts still work but may arrive a few minutes late.
      await _android?.requestExactAlarmsPermission();
      _exactAllowed = await _android?.canScheduleExactNotifications() ?? false;
    }
    return granted;
  }

  @override
  Future<void> syncAll(List<Task> tasks, DateTime now) async {
    if (!_ready) return;
    await _plugin.cancelAllPendingNotifications();
    for (final t in tasks) {
      final at = t.reminderTime;
      if (!t.isPending || at == null || !at.isAfter(now)) continue;
      final lead = t.reminderMinutesBefore!;
      try {
        await _plugin.zonedSchedule(
          id: t.notificationId,
          title: t.title,
          body: lead == 0 ? 'Due now' : 'Due in ${_formatLead(lead)}',
          scheduledDate: tz.TZDateTime.from(at, tz.local),
          notificationDetails: _details,
          androidScheduleMode: _exactAllowed
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle,
          payload: t.id,
        );
      } catch (e) {
        debugPrint('Could not schedule alert for ${t.title}: $e');
      }
    }
  }

  @override
  Future<void> showTest() => _plugin.show(
        id: 0,
        title: 'Alerts are working',
        body: 'You will be reminded before deadlines.',
        notificationDetails: _details,
      );

  static String _formatLead(int minutes) {
    if (minutes % 1440 == 0) return '${minutes ~/ 1440} day${minutes == 1440 ? '' : 's'}';
    if (minutes % 60 == 0) return '${minutes ~/ 60} hour${minutes == 60 ? '' : 's'}';
    return '$minutes min';
  }
}
