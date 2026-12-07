
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/priority_score.dart';
import '../../logic/task_rules.dart';
import '../../models/importance.dart';
import '../../models/recurrence.dart';
import '../../models/task.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/badges.dart';
import '../widgets/task_actions.dart';

/// When a task can happen.
enum _Timing {
  /// The planner picks any time before the deadline.
  anyTime,

  /// The planner picks a time between an earliest start and the deadline.
  between,

  /// The user picks the exact start time.
  fixed,
}

/// Add a task (task == null) or edit one.
class TaskEditScreen extends StatefulWidget {
  final Task? task;
  const TaskEditScreen({super.key, this.task});

  @override
  State<TaskEditScreen> createState() => _TaskEditScreenState();
}

class _TaskEditScreenState extends State<TaskEditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final Task _original = widget.task ?? context.read<AppState>().newTaskDraft();
  late final _title = TextEditingController(text: _original.title);
  late final _notes = TextEditingController(text: _original.notes);
  late DateTime _deadline = _original.deadline;
  late int _minutes = _original.estimatedMinutes;
  late int _importance = _original.importance;
  late _Timing _timing = _original.hasFixedStart
      ? _Timing.fixed
      : _original.hasWindow
          ? _Timing.between
          : _Timing.anyTime;
  late DateTime? _startAt = _original.startAt;
  late DateTime? _earliest = _original.earliestStart;
  late bool _allowSplit = _original.allowSplit;
  late RecurrenceType _repeat = _original.recurrence.type;
  late int _interval = _original.recurrence.interval;
  late int? _reminder = _original.reminderMinutesBefore;

  bool get _isNew => widget.task == null;

  static const _durations = [5, 10, 15, 20, 30, 45, 60, 90, 120, 180, 240, 360, 480];

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  /// The task as currently filled in (used for the live score preview).
  Task get _draft => _original.copyWith(
        deadline: _deadline,
        estimatedMinutes: _minutes,
        importance: _importance,
        startAt: _timing == _Timing.fixed ? _startAt : null,
        earliestStart: _timing == _Timing.between ? _earliest : null,
        allowSplit: _allowSplit,
      );

  /// What's wrong with the "Between" window, as text (null if fine).
  String? get _windowError {
    if (_timing != _Timing.between || _earliest == null) return null;
    return switch (checkTimeWindow(_earliest!, _deadline, _minutes)) {
      WindowProblem.startNotBeforeDeadline => 'The earliest start must be before the deadline',
      WindowProblem.tooShort =>
        'Only ${formatMinutes(_deadline.difference(_earliest!).inMinutes)} between start and deadline, '
            'but the task takes ${formatMinutes(_minutes)}',
      null => null,
    };
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final problem = _windowError;
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    final task = _draft.copyWith(
      title: _title.text.trim(),
      notes: _notes.text.trim(),
      recurrence: Recurrence(type: _repeat, interval: _interval),
      reminderMinutesBefore: _reminder,
    );
    await context.read<AppState>().saveTask(task);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _setTiming(_Timing t) async {
    final now = DateTime.now();
    if (t == _Timing.fixed && _startAt == null) {
      final initial = _deadline.subtract(Duration(minutes: _minutes));
      final d = await pickDateTime(context, initial.isAfter(now) ? initial : now);
      if (d == null) return;
      _startAt = d;
    }
    if (!mounted) return;
    if (t == _Timing.between && _earliest == null) {
      // Suggest the next full hour, or the latest start that still fits.
      final nextHour = DateTime(now.year, now.month, now.day, now.hour + 1);
      final latest = _deadline.subtract(Duration(minutes: _minutes));
      final d = await pickDateTime(context, nextHour.isBefore(latest) ? nextHour : latest);
      if (d == null) return;
      _earliest = d;
    }
    setState(() => _timing = t);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final durations = {..._durations, _minutes}.toList()..sort();
    final reminders = {...reminderOptions, _reminder}.toList();
    final theme = Theme.of(context);
    final windowError = _windowError;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New task' : 'Edit task'),
        actions: [
          // Save sits at the top, where Android's navigation bar can't cover it.
          TextButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: const Text('Save')),
          if (!_isNew)
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) async {
                if (v == 'drop') {
                  final dropped = await dropTaskFlow(context, _original);
                  if (dropped && context.mounted) Navigator.pop(context);
                } else if (v == 'delete') {
                  await context.read<AppState>().deleteTask(_original.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'drop', child: Text('Drop (keep in reports)')),
                PopupMenuItem(value: 'delete', child: Text('Delete for good')),
              ],
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
            // --- The task ------------------------------------------------
            LiquidGlassCard(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                TextFormField(
                  controller: _title,
                  autofocus: _isNew,
                  textCapitalization: TextCapitalization.sentences,
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
                  decoration: InputDecoration(
                    labelText: 'Task',
                    filled: true,
                    fillColor: const Color(0xFFF3F4F6),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(width: 1.4, color: AppTheme.accent),
                    ),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Give the task a name' : null,
                ),
                _RowDivider(),
                _SettingRow(
                  icon: Icons.timer_outlined,
                  fill: const Color(0xFFFFF7ED),
                  fg: const Color(0xFFEA580C),
                  title: 'How long will it take?',
                  trailing: _CleanDropdown<int>(
                    value: _minutes,
                    items: [for (final m in durations) DropdownMenuItem(value: m, child: Text(formatMinutes(m)))],
                    onChanged: (v) => setState(() => _minutes = v!),
                  ),
                ),
                _RowDivider(),
                _SettingRow(
                  icon: Icons.event,
                  fill: const Color(0xFFEFF6FF),
                  fg: const Color(0xFF2563EB),
                  title: _timing == _Timing.between ? 'Deadline (end of the window)' : 'Deadline',
                  subtitle: formatDeadline(_deadline, now),
                  onTap: () async {
                    final d = await pickDateTime(context, _deadline);
                    if (d != null) setState(() => _deadline = d);
                  },
                ),
              ]),
            ),
            const _SectionHeader('When can you do it?'),
            LiquidGlassCard(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _SegmentedPill<_Timing>(
                  segments: const [
                    (_Timing.anyTime, 'Any time'),
                    (_Timing.between, 'Between'),
                    (_Timing.fixed, 'Fixed time'),
                  ],
                  selected: _timing,
                  onChanged: _setTiming,
                ),
                const SizedBox(height: 12),
                switch (_timing) {
                  _Timing.anyTime => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Text('The planner finds free time before the deadline.',
                          style: theme.textTheme.bodySmall
                              ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05)),
                    ),
                  _Timing.between => _SettingRow(
                      icon: Icons.start,
                      fill: const Color(0xFFF0FDF4),
                      fg: const Color(0xFF16A34A),
                      title: 'Earliest start',
                      subtitle: windowError ??
                          'Planned between ${formatDeadline(_earliest!, now)} and ${formatDeadline(_deadline, now)}',
                      subtitleColor: windowError == null ? null : AppTheme.atRiskColor,
                      onTap: () async {
                        final d = await pickDateTime(context, _earliest!);
                        if (d != null) setState(() => _earliest = d);
                      },
                    ),
                  _Timing.fixed => _SettingRow(
                      icon: Icons.schedule,
                      fill: const Color(0xFFFFFBEB),
                      fg: const Color(0xFFD97706),
                      title: 'Starts at',
                      subtitle: 'Ends ${formatDeadline(_startAt!.add(Duration(minutes: _minutes)), now)}'
                          ' · the planner won\'t move it',
                      onTap: () async {
                        final d = await pickDateTime(context, _startAt!);
                        if (d != null) setState(() => _startAt = d);
                      },
                    ),
                },
                if (_timing != _Timing.fixed) ...[
                  const _RowDivider(),
                  _SettingSwitch(
                    icon: Icons.call_split,
                    fill: const Color(0xFFF3F4F6),
                    fg: const Color(0xFF6B7280),
                    title: 'Allow splitting into chunks',
                    subtitle: _allowSplit
                        ? 'Can be done in parts across free gaps'
                        : 'Planned as one block of ${formatMinutes(_minutes)}',
                    value: _allowSplit,
                    onChanged: (v) => setState(() => _allowSplit = v),
                  ),
                ],
              ]),
            ),
            const _SectionHeader('Importance'),
            LiquidGlassCard(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  'Importance: ${Importance.label(_importance)} ($_importance/5)',
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
                ),
                const SizedBox(height: 10),
                _SegmentedPill<int>(
                  segments: [for (var i = Importance.min; i <= Importance.max; i++) (i, '$i')],
                  selected: _importance,
                  activeColor: AppTheme.importanceColor(_importance),
                  tooltips: [for (var i = Importance.min; i <= Importance.max; i++) Importance.label(i)],
                  onChanged: (v) => setState(() => _importance = v),
                ),
                const SizedBox(height: 12),
                Builder(builder: (context) {
                  final b = scoreBreakdown(_draft, now);
                  final color = AppTheme.scoreColor(b.total);
                  return LiquidGlassCard(
                    tint: color,
                    margin: EdgeInsets.zero,
                    padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
                    child: Row(children: [
                      Icon(Icons.speed, size: 22, color: color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Priority score: ${b.total}/100',
                              style: TextStyle(
                                  color: color, fontWeight: FontWeight.bold, fontSize: 15)),
                          const SizedBox(height: 2),
                          Text('From importance, deadline closeness and postpones',
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: AppTheme.muted, letterSpacing: -0.05)),
                        ]),
                      ),
                      IconButton(
                        tooltip: 'How the score works',
                        icon: const Icon(Icons.info_outline, size: 20),
                        color: theme.colorScheme.onSurfaceVariant,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => showScoreInfo(context, _draft, b),
                      ),
                    ]),
                  );
                }),
              ]),
            ),
            const _SectionHeader('Repeat & reminders'),
            LiquidGlassCard(
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
              child: Column(children: [
                _SettingRow(
                  icon: Icons.repeat,
                  fill: const Color(0xFFF3F4F6),
                  fg: const Color(0xFF6B7280),
                  title: 'Repeat',
                  trailing: _CleanDropdown<RecurrenceType>(
                    value: _repeat,
                    items: const [
                      DropdownMenuItem(value: RecurrenceType.none, child: Text('Never')),
                      DropdownMenuItem(value: RecurrenceType.daily, child: Text('Daily')),
                      DropdownMenuItem(value: RecurrenceType.weekly, child: Text('Weekly')),
                      DropdownMenuItem(value: RecurrenceType.monthly, child: Text('Monthly')),
                    ],
                    onChanged: (v) => setState(() => _repeat = v!),
                  ),
                ),
                if (_repeat != RecurrenceType.none) ...[
                  const _RowDivider(),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 6, 0, 6),
                    child: Row(children: [
                      Expanded(
                        child: Text(Recurrence(type: _repeat, interval: _interval).label,
                            style: theme.textTheme.bodyMedium),
                      ),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(
                          icon: const Icon(Icons.remove),
                          visualDensity: VisualDensity.compact,
                          onPressed: _interval > 1 ? () => setState(() => _interval--) : null,
                        ),
                        Text('$_interval',
                            style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                fontFeatures: const [FontFeature.tabularFigures()])),
                        IconButton(
                          icon: const Icon(Icons.add),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => _interval++),
                        ),
                      ]),
                    ]),
                  ),
                ],
                const _RowDivider(),
                _SettingRow(
                  icon: Icons.notifications_none,
                  fill: const Color(0xFFEFF6FF),
                  fg: const Color(0xFF2563EB),
                  title: 'Alert',
                  trailing: _CleanDropdown<int?>(
                    value: _reminder,
                    items: [for (final r in reminders) DropdownMenuItem(value: r, child: Text(reminderLabel(r)))],
                    onChanged: (v) => setState(() => _reminder = v),
                  ),
                ),
              ]),
            ),
            const _SectionHeader('Notes'),
            LiquidGlassCard(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: TextFormField(
                controller: _notes,
                maxLines: 3,
                style: theme.textTheme.bodyMedium,
                decoration: InputDecoration(
                  labelText: 'Notes (optional)',
                  alignLabelWithHint: true,
                  filled: true,
                  fillColor: const Color(0xFFF3F4F6),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(width: 1.4, color: AppTheme.accent),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
            _SaveButton(onPressed: _save),
          ]),
        ),
      ),
    );
  }
}

/// Full-width Apple Blue #007AFF Save pill.
class _SaveButton extends StatelessWidget {
  final VoidCallback onPressed;
  const _SaveButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final pill = BorderRadius.circular(100);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: pill,
        onTap: () {
          HapticFeedback.lightImpact();
          onPressed();
        },
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 15),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTheme.accent,
            borderRadius: pill,
            boxShadow: [
              BoxShadow(
                color: AppTheme.accent.withValues(alpha: 0.30),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Text(
            'Save',
            style: TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
        ),
      ),
    );
  }
}

/// iOS-style section header above each white group.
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
  final Color? subtitleColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  const _SettingRow({
    required this.icon,
    required this.fill,
    required this.fg,
    required this.title,
    this.subtitle,
    this.subtitleColor,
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
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: subtitleColor ?? AppTheme.muted, letterSpacing: -0.05)),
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
                maxLines: 2,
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

/// Crisp white #FFFFFF iOS segmented control with a solid Apple Blue active
/// thumb (or a custom colour, e.g. the importance hue) that slides smoothly
/// between segments.
class _SegmentedPill<T> extends StatelessWidget {
  final List<(T, String)> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final Color? activeColor;
  final List<String>? tooltips;

  const _SegmentedPill({
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.activeColor,
    this.tooltips,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final borderColor = dark ? Colors.white.withValues(alpha: 0.08) : AppTheme.hairline;
    final shadowColor = dark ? Colors.black.withValues(alpha: 0.30) : Colors.black.withValues(alpha: 0.04);
    final active = activeColor ?? AppTheme.accent;
    final selectedIndex = segments.indexWhere((s) => s.$1 == selected);

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dark ? AppTheme.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(width: 1, color: borderColor),
        boxShadow: [BoxShadow(color: shadowColor, blurRadius: 14, offset: const Offset(0, 4))],
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final thumbWidth = constraints.maxWidth / segments.length;
        return Stack(children: [
          // The single thumb that slides to the active segment.
          if (selectedIndex >= 0)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              left: selectedIndex * thumbWidth,
              width: thumbWidth,
              top: 0,
              bottom: 0,
              child: Container(
                decoration: BoxDecoration(
                  color: active,
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
          Row(
            children: [
              for (var i = 0; i < segments.length; i++)
                Expanded(child: _segmentTile(segments[i], tooltips?[i], dark)),
            ],
          ),
        ]);
      }),
    );
  }

  Widget _segmentTile((T, String) segment, String? tooltip, bool dark) {
    final (value, label) = segment;
    final tile = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(100),
        onTap: () {
          if (value != selected) HapticFeedback.lightImpact();
          onChanged(value);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: value == selected
                  ? Colors.white
                  : dark
                      ? Colors.white.withValues(alpha: 0.75)
                      : AppTheme.muted,
            ),
          ),
        ),
      ),
    );
    return tooltip == null ? tile : Tooltip(message: tooltip, child: tile);
  }
}

/// Dropdown with no underline and bold tabular-friendly text, for row
/// trailing values on the white cards.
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