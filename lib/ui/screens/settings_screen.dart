
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/app_info.dart';
import '../../models/app_settings.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';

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
      body: SafeArea(
        top: false,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
          const _SectionHeader('Planning'),
          LiquidGlassCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
            child: Column(children: [
              _SettingRow(
                icon: Icons.wb_sunny_outlined,
                fill: const Color(0xFFFFFBEB),
                fg: const Color(0xFFD97706),
                title: 'Day starts',
                subtitle: 'No tasks are planned before this',
                trailing: Text(formatMinuteOfDay(s.dayStartMinute), style: _valueStyle),
                onTap: () => pickTime(s.dayStartMinute, (m) {
                  if (m < s.dayEndMinute) state.updateSettings(s.copyWith(dayStartMinute: m));
                }),
              ),
              const _RowDivider(),
              _SettingRow(
                icon: Icons.nightlight_outlined,
                fill: const Color(0xFFEFF6FF),
                fg: const Color(0xFF2563EB),
                title: 'Day ends',
                subtitle: 'No tasks are planned after this',
                trailing: Text(formatMinuteOfDay(s.dayEndMinute), style: _valueStyle),
                onTap: () => pickTime(s.dayEndMinute, (m) {
                  if (m > s.dayStartMinute) state.updateSettings(s.copyWith(dayEndMinute: m));
                }),
              ),
              const _RowDivider(),
              _SettingSwitch(
                icon: Icons.call_split,
                fill: const Color(0xFFF3F4F6),
                fg: const Color(0xFF6B7280),
                title: 'Split new tasks into chunks',
                subtitle: 'Default for new tasks. Each task can change it in its editor.',
                value: s.splitByDefault,
                onChanged: (v) => state.updateSettings(s.copyWith(splitByDefault: v)),
              ),
              const _RowDivider(),
              _SettingRow(
                icon: Icons.view_week_outlined,
                fill: const Color(0xFFF0FDF4),
                fg: const Color(0xFF16A34A),
                title: 'Smallest chunk',
                subtitle: 'Split tasks are never cut into pieces shorter than this',
                trailing: _CleanDropdown<int>(
                  value: AppSettings.chunkOptions.contains(s.minChunkMinutes) ? s.minChunkMinutes : 15,
                  items: [
                    for (final m in AppSettings.chunkOptions)
                      DropdownMenuItem(value: m, child: Text(formatMinutes(m))),
                  ],
                  onChanged: (v) => state.updateSettings(s.copyWith(minChunkMinutes: v)),
                ),
              ),
              const _RowDivider(),
              _SettingRow(
                icon: Icons.done_all,
                fill: const Color(0xFFFFF7ED),
                fg: const Color(0xFFEA580C),
                title: 'Apply to all current tasks',
                subtitle: s.splitByDefault
                    ? 'Allow splitting for every pending task'
                    : 'Turn off splitting for every pending task',
                onTap: () async {
                  final n = await state.setSplitForAll(s.splitByDefault);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('Updated $n task${n == 1 ? '' : 's'}'),
                  ));
                },
              ),
            ]),
          ),
          const _SectionHeader('Alerts'),
          LiquidGlassCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
            child: Column(children: [
              _SettingRow(
                icon: Icons.notifications_none,
                fill: const Color(0xFFEFF6FF),
                fg: const Color(0xFF2563EB),
                title: 'Default alert for new tasks',
                trailing: _CleanDropdown<int?>(
                  value: s.defaultReminderMinutes,
                  items: [
                    for (final r in {...reminderOptions, s.defaultReminderMinutes})
                      DropdownMenuItem(value: r, child: Text(reminderLabel(r))),
                  ],
                  onChanged: (v) => state.updateSettings(s.copyWith(defaultReminderMinutes: v)),
                ),
              ),
              const _RowDivider(),
              _SettingRow(
                icon: Icons.verified_user_outlined,
                fill: const Color(0xFFF0FDF4),
                fg: const Color(0xFF16A34A),
                title: 'Allow notifications',
                subtitle: 'Needed for deadline alerts. Also turn on "Alarms & reminders" for on-time alerts.',
                onTap: () async {
                  final ok = await state.requestNotificationPermission(exactAlarms: true);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content:
                        Text(ok ? 'Notifications allowed' : 'Notifications are off — enable them in Android settings'),
                  ));
                },
              ),
              const _RowDivider(),
              _SettingRow(
                icon: Icons.notification_add_outlined,
                fill: const Color(0xFFFFFBEB),
                fg: const Color(0xFFD97706),
                title: 'Send a test alert',
                onTap: state.sendTestNotification,
              ),
            ]),
          ),
          const _SectionHeader('Data'),
          LiquidGlassCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
            child: Column(children: [
              _SettingRow(
                icon: Icons.auto_awesome_outlined,
                fill: const Color(0xFFF3F4F6),
                fg: const Color(0xFF6B7280),
                title: 'Load demo data',
                subtitle: 'Replaces your tasks and routine with sample data',
                onTap: () => _confirm(context, 'Load demo data?',
                    'Your current tasks and routine will be replaced.', () => state.loadDemoData()),
              ),
              const _RowDivider(),
              _SettingRow(
                icon: Icons.delete_sweep_outlined,
                fill: const Color(0xFFFEF2F2),
                fg: const Color(0xFFDC2626),
                title: 'Delete everything',
                onTap: () => _confirm(
                    context, 'Delete everything?', 'All tasks and routines will be removed.',
                    () => state.clearAll()),
              ),
            ]),
          ),
          const _SectionHeader('About'),
          LiquidGlassCard(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
            child: _SettingRow(
              icon: Icons.info_outline,
              fill: const Color(0xFFEFF6FF),
              fg: const Color(0xFF2563EB),
              title: AppInfo.label,
              subtitle: 'Scheduler · hackathon build',
            ),
          ),
        ]),
      ),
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

/// Bold tabular trailing value, aligned with the row title.
final _valueStyle = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w700,
  letterSpacing: -0.2,
  color: const Color(0xFF007AFF),
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// iOS-style small-caps section header above each white group.
class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: AppTheme.muted,
        ),
      ),
    );
  }
}

/// Hairline separator that lines up under the leading badge of a row.
class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) => const Divider(indent: 54, endIndent: 0, height: 1);
}

/// One row inside a white group card: pastel icon badge, bold title, muted
/// subtitle, and either a trailing widget or a tap action. Transparent
/// Material + InkWell, so no grey highlight boxes appear on the white card.
class _SettingRow extends StatelessWidget {
  final IconData icon;
  final Color fill;
  final Color fg;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingRow({
    required this.icon,
    required this.fill,
    required this.fg,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            _IconBadge(icon: icon, fill: fill, fg: fg),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.2)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05)),
                ],
              ]),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ]),
        ),
      ),
    );
  }
}

/// Toggle row inside a white group card: pastel icon badge and a blue switch.
class _SettingSwitch extends StatelessWidget {
  final IconData icon;
  final Color fill;
  final Color fg;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingSwitch({
    required this.icon,
    required this.fill,
    required this.fg,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        _IconBadge(icon: icon, fill: fill, fg: fg),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyLarge
                    ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.2)),
            const SizedBox(height: 2),
            Text(subtitle,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05)),
          ]),
        ),
        Switch(value: value, onChanged: onChanged),
      ]),
    );
  }
}

/// Soft pastel disc badge, 30px, with a crisp glyph of the same hue.
class _IconBadge extends StatelessWidget {
  final IconData icon;
  final Color fill;
  final Color fg;
  const _IconBadge({required this.icon, required this.fill, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(100)),
      child: Icon(icon, size: 17, color: fg),
    );
  }
}

/// Dropdown with no underline and bold text, for row trailing values.
class _CleanDropdown<T> extends StatelessWidget {
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  const _CleanDropdown({required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return DropdownButton<T>(
      value: value,
      isDense: true,
      underline: const SizedBox(),
      borderRadius: BorderRadius.circular(16),
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2),
      items: items,
      onChanged: onChanged,
    );
  }
}