import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/priority_score.dart';
import '../../models/importance.dart';
import '../../models/recurrence.dart';
import '../../models/task.dart';
import '../../state/app_state.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/badges.dart';
import '../widgets/task_actions.dart';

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
  late DateTime? _startAt = _original.startAt;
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
        startAt: _startAt,
        allowSplit: _allowSplit,
      );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final task = _original.copyWith(
      title: _title.text.trim(),
      notes: _notes.text.trim(),
      deadline: _deadline,
      estimatedMinutes: _minutes,
      importance: _importance,
      startAt: _startAt,
      allowSplit: _allowSplit,
      recurrence: Recurrence(type: _repeat, interval: _interval),
      reminderMinutesBefore: _reminder,
    );
    await context.read<AppState>().saveTask(task);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final durations = {..._durations, _minutes}.toList()..sort();
    final reminders = {...reminderOptions, _reminder}.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'New task' : 'Edit task'),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                await context.read<AppState>().deleteTask(_original.id);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.all(16), children: [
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
            leading: const Icon(Icons.event),
            title: const Text('Deadline'),
            subtitle: Text(formatDeadline(_deadline, now)),
            onTap: () async {
              final d = await pickDateTime(context, _deadline);
              if (d != null) setState(() => _deadline = d);
            },
          ),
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
            leading: const Icon(Icons.schedule),
            title: const Text('Fixed start time'),
            subtitle: Text(_startAt == null
                ? 'Off: the planner picks a time'
                : 'Starts ${formatDeadline(_startAt!, now)}\nEnds ${formatDeadline(_startAt!.add(Duration(minutes: _minutes)), now)}'),
            trailing: Switch(
              value: _startAt != null,
              onChanged: (on) async {
                if (!on) {
                  setState(() => _startAt = null);
                  return;
                }
                final initial = _deadline.subtract(Duration(minutes: _minutes));
                final d = await pickDateTime(context, initial.isAfter(now) ? initial : now);
                if (d != null) setState(() => _startAt = d);
              },
            ),
            onTap: _startAt == null
                ? null
                : () async {
                    final d = await pickDateTime(context, _startAt!);
                    if (d != null) setState(() => _startAt = d);
                  },
          ),
          if (_startAt == null)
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
          const SizedBox(height: 24),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.check), label: const Text('Save')),
        ]),
      ),
    );
  }
}
