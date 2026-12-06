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
    final small = Theme.of(context).textTheme.bodySmall;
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
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
            TextFormField(
              controller: _title,
              autofocus: _isNew,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Task', border: OutlineInputBorder()),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Give the task a name' : null,
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.timer_outlined),
              title: const Text('How long will it take?'),
              trailing: DropdownButton<int>(
                value: _minutes,
                items: [for (final m in durations) DropdownMenuItem(value: m, child: Text(formatMinutes(m)))],
                onChanged: (v) => setState(() => _minutes = v!),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(_timing == _Timing.between ? 'Deadline (end of the window)' : 'Deadline'),
              subtitle: Text(formatDeadline(_deadline, now)),
              onTap: () async {
                final d = await pickDateTime(context, _deadline);
                if (d != null) setState(() => _deadline = d);
              },
            ),
            const SizedBox(height: 4),
            Text('When can you do it?', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<_Timing>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _Timing.anyTime, label: Text('Any time')),
                ButtonSegment(value: _Timing.between, label: Text('Between')),
                ButtonSegment(value: _Timing.fixed, label: Text('Fixed time')),
              ],
              selected: {_timing},
              onSelectionChanged: (s) => _setTiming(s.first),
            ),
            const SizedBox(height: 4),
            switch (_timing) {
              _Timing.anyTime => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('The planner finds free time before the deadline.', style: small),
                ),
              _Timing.between => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.start),
                  title: const Text('Earliest start'),
                  subtitle: Text(
                    windowError ??
                        'Planned between ${formatDeadline(_earliest!, now)} and ${formatDeadline(_deadline, now)}',
                    style: windowError == null ? null : const TextStyle(color: AppTheme.atRiskColor),
                  ),
                  trailing: Text(formatDeadline(_earliest!, now)),
                  onTap: () async {
                    final d = await pickDateTime(context, _earliest!);
                    if (d != null) setState(() => _earliest = d);
                  },
                ),
              _Timing.fixed => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule),
                  title: const Text('Starts at'),
                  subtitle: Text('Ends ${formatDeadline(_startAt!.add(Duration(minutes: _minutes)), now)}'
                      ' · the planner won\'t move it'),
                  trailing: Text(formatDeadline(_startAt!, now)),
                  onTap: () async {
                    final d = await pickDateTime(context, _startAt!);
                    if (d != null) setState(() => _startAt = d);
                  },
                ),
            },
            if (_timing != _Timing.fixed)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                secondary: const Icon(Icons.call_split),
                title: const Text('Allow splitting into chunks'),
                subtitle: Text(_allowSplit
                    ? 'Can be done in parts across free gaps'
                    : 'Planned as one block of ${formatMinutes(_minutes)}'),
                value: _allowSplit,
                onChanged: (v) => setState(() => _allowSplit = v),
              ),
            const SizedBox(height: 8),
            Text('Importance: ${Importance.label(_importance)} ($_importance/5)',
                style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (var i = Importance.min; i <= Importance.max; i++)
                  ButtonSegment(value: i, label: Text('$i'), tooltip: Importance.label(i)),
              ],
              selected: {_importance},
              onSelectionChanged: (sel) => setState(() => _importance = sel.first),
            ),
            const SizedBox(height: 8),
            Builder(builder: (context) {
              final b = scoreBreakdown(_draft, now);
              final color = AppTheme.scoreColor(b.total);
              return Card(
                color: color.withValues(alpha: 0.08),
                child: ListTile(
                  leading: Icon(Icons.speed, color: color),
                  title: Text('Priority score: ${b.total}/100',
                      style: TextStyle(color: color, fontWeight: FontWeight.bold)),
                  subtitle: const Text('From importance, deadline closeness and postpones'),
                  trailing: IconButton(
                    tooltip: 'How the score works',
                    icon: const Icon(Icons.info_outline),
                    onPressed: () => showScoreInfo(context, _draft, b),
                  ),
                ),
              );
            }),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.repeat),
              title: const Text('Repeat'),
              trailing: DropdownButton<RecurrenceType>(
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
            if (_repeat != RecurrenceType.none)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const SizedBox(),
                title: Text(Recurrence(type: _repeat, interval: _interval).label),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    icon: const Icon(Icons.remove),
                    onPressed: _interval > 1 ? () => setState(() => _interval--) : null,
                  ),
                  Text('$_interval'),
                  IconButton(icon: const Icon(Icons.add), onPressed: () => setState(() => _interval++)),
                ]),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.notifications_none),
              title: const Text('Alert'),
              trailing: DropdownButton<int?>(
                value: _reminder,
                items: [for (final r in reminders) DropdownMenuItem(value: r, child: Text(reminderLabel(r)))],
                onChanged: (v) => setState(() => _reminder = v),
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _notes,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Notes (optional)', border: OutlineInputBorder()),
            ),
          ]),
        ),
      ),
    );
  }
}
