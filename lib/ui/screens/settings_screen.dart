import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/app_info.dart';
import '../../models/app_settings.dart';
import '../../state/app_state.dart';
import '../format.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.settings;

    Future<void> pickTime(int current, void Function(int) apply) async {
      final t = await showTimePicker(context: context, initialTime: minuteToTimeOfDay(current));
      if (t != null) apply(timeOfDayToMinute(t));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      // SafeArea keeps the last rows clear of Android's navigation bar.
      body: SafeArea(top: false, child: ListView(children: [
        const _Header('Planning'),
        ListTile(
          leading: const Icon(Icons.wb_sunny_outlined),
          title: const Text('Day starts'),
          subtitle: const Text('No tasks are planned before this'),
          trailing: Text(formatMinuteOfDay(s.dayStartMinute)),
          onTap: () => pickTime(s.dayStartMinute, (m) {
            if (m < s.dayEndMinute) state.updateSettings(s.copyWith(dayStartMinute: m));
          }),
        ),
        ListTile(
          leading: const Icon(Icons.nightlight_outlined),
          title: const Text('Day ends'),
          subtitle: const Text('No tasks are planned after this'),
          trailing: Text(formatMinuteOfDay(s.dayEndMinute)),
          onTap: () => pickTime(s.dayEndMinute, (m) {
            if (m > s.dayStartMinute) state.updateSettings(s.copyWith(dayEndMinute: m));
          }),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.call_split),
          title: const Text('Split new tasks into chunks'),
          subtitle: const Text('Default for new tasks. Each task can change it in its editor.'),
          value: s.splitByDefault,
          onChanged: (v) => state.updateSettings(s.copyWith(splitByDefault: v)),
        ),
        ListTile(
          leading: const Icon(Icons.view_week_outlined),
          title: const Text('Smallest chunk'),
          subtitle: const Text('Split tasks are never cut into pieces shorter than this'),
          trailing: DropdownButton<int>(
            value: AppSettings.chunkOptions.contains(s.minChunkMinutes) ? s.minChunkMinutes : 15,
            items: [
              for (final m in AppSettings.chunkOptions)
                DropdownMenuItem(value: m, child: Text(formatMinutes(m))),
            ],
            onChanged: (v) => state.updateSettings(s.copyWith(minChunkMinutes: v)),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.done_all),
          title: const Text('Apply to all current tasks'),
          subtitle: Text(s.splitByDefault
              ? 'Allow splitting for every pending task'
              : 'Turn off splitting for every pending task'),
          onTap: () async {
            final n = await state.setSplitForAll(s.splitByDefault);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text('Updated $n task${n == 1 ? '' : 's'}'),
            ));
          },
        ),
        const _Header('Alerts'),
        ListTile(
          leading: const Icon(Icons.notifications_none),
          title: const Text('Default alert for new tasks'),
          trailing: DropdownButton<int?>(
            value: s.defaultReminderMinutes,
            items: [
              for (final r in {...reminderOptions, s.defaultReminderMinutes})
                DropdownMenuItem(value: r, child: Text(reminderLabel(r))),
            ],
            onChanged: (v) => state.updateSettings(s.copyWith(defaultReminderMinutes: v)),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.verified_user_outlined),
          title: const Text('Allow notifications'),
          subtitle: const Text('Needed for deadline alerts. Also turn on "Alarms & reminders" for on-time alerts.'),
          onTap: () async {
            final ok = await state.requestNotificationPermission(exactAlarms: true);
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(ok ? 'Notifications allowed' : 'Notifications are off — enable them in Android settings'),
            ));
          },
        ),
        ListTile(
          leading: const Icon(Icons.notification_add_outlined),
          title: const Text('Send a test alert'),
          onTap: state.sendTestNotification,
        ),
        const _Header('Data'),
        ListTile(
          leading: const Icon(Icons.auto_awesome_outlined),
          title: const Text('Load demo data'),
          subtitle: const Text('Replaces your tasks and routine with sample data'),
          onTap: () => _confirm(context, 'Load demo data?', 'Your current tasks and routine will be replaced.',
              () => state.loadDemoData()),
        ),
        ListTile(
          leading: const Icon(Icons.delete_sweep_outlined),
          title: const Text('Delete everything'),
          onTap: () => _confirm(context, 'Delete everything?', 'All tasks and routines will be removed.',
              () => state.clearAll()),
        ),
        const _Header('About'),
        const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text(AppInfo.label),
          subtitle: Text('Scheduler · hackathon build'),
        ),
      ])),
    );
  }

  Future<void> _confirm(BuildContext context, String title, String body, Future<void> Function() action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('OK')),
        ],
      ),
    );
    if (ok == true) {
      await action();
      if (context.mounted) Navigator.pop(context);
    }
  }
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 4),
        child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
      );
}
