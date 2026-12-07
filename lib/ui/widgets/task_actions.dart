import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../logic/suggestions.dart';
import '../../models/task.dart';
import '../../state/app_state.dart';
import '../format.dart';

/// Dialogs and sheets for acting on a task. Every screen uses these, so the
/// behaviour stays the same wherever a task appears.

/// Shared shape for every toast: floats above the bottom dock and dismisses
/// itself after 5 seconds, even when it has an Undo action.
SnackBar _toast({required Widget content, SnackBarAction? action}) => SnackBar(
      content: content,
      action: action,
      duration: const Duration(seconds: 5),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 92),
    );

/// Ask how long it took, mark done, then explain any knock-on effects.
Future<void> completeTaskFlow(BuildContext context, Task task) async {
  context = _stable(context);
  final minutes = await showDialog<int>(
    context: context,
    builder: (_) => _HowLongDialog(task: task),
  );
  if (minutes == null || !context.mounted) return;
  final state = context.read<AppState>();
  final result = await state.completeTask(task.id, actualMinutes: minutes);
  if (!context.mounted) return;

  final msgs = <String>[
    'Done: ${task.title}',
    if (result.overrunMinutes > 0)
      'Took ${formatMinutes(result.overrunMinutes)} longer — schedule updated',
    if (result.next != null) 'Next: ${formatDeadline(result.next!.deadline, state.now)}',
  ];
  ScaffoldMessenger.of(context).showSnackBar(_toast(
    content: Text(msgs.join(' · ')),
    action: SnackBarAction(label: 'Undo', onPressed: () => state.reopenTask(task.id)),
  ));
  if (result.newlyAtRisk.isNotEmpty) await showOverloadFlow(context, result.newlyAtRisk);
}

/// "This is taking longer": add time to a task, then handle overload.
Future<void> addTimeFlow(BuildContext context, Task task) async {
  context = _stable(context);
  final minutes = await showModalBottomSheet<int>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(title: Text('How much more time do you need?')),
        for (final m in const [15, 30, 60, 120])
          ListTile(
            leading: const Icon(Icons.more_time),
            title: Text('+${formatMinutes(m)}'),
            onTap: () => Navigator.pop(ctx, m),
          ),
      ]),
    ),
  );
  if (minutes == null || !context.mounted) return;
  final newlyAtRisk = await context.read<AppState>().addExtraTime(task.id, minutes);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(_toast(
    content: Text('Added ${formatMinutes(minutes)} to "${task.title}". Later tasks shifted.'),
  ));
  if (newlyAtRisk.isNotEmpty) await showOverloadFlow(context, newlyAtRisk);
}

/// Pick a new deadline.
Future<void> postponeFlow(BuildContext context, Task task) async {
  context = _stable(context);
  final state = context.read<AppState>();
  final d = task.deadline;
  final base = d.isBefore(state.now) ? state.now : d;
  final choice = await showModalBottomSheet<Object>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          title: const Text('Postpone until…'),
          subtitle: Text('Currently ${formatDeadline(d, state.now)}'),
        ),
        for (final (label, delta) in const [
          ('1 hour later', Duration(hours: 1)),
          ('3 hours later', Duration(hours: 3)),
          ('1 day later', Duration(days: 1)),
          ('1 week later', Duration(days: 7)),
        ])
          ListTile(
            leading: const Icon(Icons.schedule),
            title: Text(label),
            subtitle: Text(formatDeadline(base.add(delta), state.now)),
            onTap: () => Navigator.pop(ctx, base.add(delta)),
          ),
        ListTile(
          leading: const Icon(Icons.edit_calendar),
          title: const Text('Pick date and time'),
          onTap: () => Navigator.pop(ctx, 'pick'),
        ),
      ]),
    ),
  );
  if (!context.mounted || choice == null) return;
  DateTime? newDeadline = choice is DateTime ? choice : null;
  if (choice == 'pick') newDeadline = await pickDateTime(context, base);
  if (newDeadline == null || !context.mounted) return;
  await state.postpone(task.id, newDeadline);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    _toast(content: Text('Postponed to ${formatDeadline(newDeadline, state.now)}')),
  );
}

/// Drop a task: it leaves the list and schedule but stays in the Done tab
/// and reports as "dropped". Asks first; the snackbar offers Undo.
/// Returns true if the task was dropped.
Future<bool> dropTaskFlow(BuildContext context, Task task) async {
  context = _stable(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.remove_circle_outline),
      title: Text('Drop "${task.title}"?'),
      content: Text(
        "It leaves your list and schedule, but it's kept in the Done tab and reports as dropped."
        '${task.recurrence.isRecurring ? ' The next repeat is still added.' : ''}',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Drop')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final state = context.read<AppState>();
  await state.dropTask(task.id);
  if (!context.mounted) return true;
  ScaffoldMessenger.of(context).showSnackBar(_toast(
    content: Text('Dropped: ${task.title}'),
    action: SnackBarAction(label: 'Undo', onPressed: () => state.restoreTask(task.id)),
  ));
  return true;
}

Future<DateTime?> pickDateTime(BuildContext context, DateTime initial) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(now.year - 1),
    lastDate: DateTime(now.year + 5),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Some tasks won't fit any more: say which, then offer drop suggestions.
Future<void> showOverloadFlow(BuildContext context, List<Task> atRisk) async {
  context = _stable(context);
  final review = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.warning_amber_rounded),
      title: const Text("Some tasks won't fit"),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('With the updated schedule these will miss their deadline:'),
        const SizedBox(height: 8),
        for (final t in atRisk.take(5)) Text('• ${t.title}'),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ignore')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('See suggestions')),
      ],
    ),
  );
  if (review == true && context.mounted) await showSuggestionsFlow(context);
}

/// Walk through drop suggestions one by one: Keep / Postpone / Remove.
Future<void> showSuggestionsFlow(BuildContext context) async {
  context = _stable(context);
  final state = context.read<AppState>();
  final suggestions = state.dropSuggestions;
  if (suggestions.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      _toast(content: const Text('Nothing to drop — your schedule fits.')),
    );
    return;
  }
  for (final s in suggestions) {
    if (!context.mounted) return;
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => _SuggestionDialog(suggestion: s),
    );
    if (!context.mounted || action == null) return;
    switch (action) {
      case 'remove':
        await state.dropTask(s.task.id);
      case 'keep':
        await state.keepTask(s.task.id);
      case 'postpone':
        await postponeFlow(context, s.task);
    }
  }
}

class _SuggestionDialog extends StatelessWidget {
  final DropSuggestion suggestion;
  const _SuggestionDialog({required this.suggestion});

  @override
  Widget build(BuildContext context) {
    final t = suggestion.task;
    return AlertDialog(
      icon: const Icon(Icons.lightbulb_outline),
      title: Text('Drop "${t.title}"?'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(suggestion.reason),
        const SizedBox(height: 12),
        Text('${formatMinutes(t.plannedMinutes)} · due ${formatDeadline(t.deadline, DateTime.now())}',
            style: Theme.of(context).textTheme.bodySmall),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, 'keep'), child: const Text('Keep')),
        TextButton(onPressed: () => Navigator.pop(context, 'postpone'), child: const Text('Postpone')),
        FilledButton(onPressed: () => Navigator.pop(context, 'remove'), child: const Text('Remove')),
      ],
    );
  }
}

class _HowLongDialog extends StatefulWidget {
  final Task task;
  const _HowLongDialog({required this.task});

  @override
  State<_HowLongDialog> createState() => _HowLongDialogState();
}

class _HowLongDialogState extends State<_HowLongDialog> {
  late int _minutes = widget.task.plannedMinutes;

  @override
  Widget build(BuildContext context) {
    final est = widget.task.estimatedMinutes;
    final diff = _minutes - est;
    return AlertDialog(
      title: const Text('How long did it take?'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Estimated ${formatMinutes(est)}'),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton.outlined(
            onPressed: _minutes > 5 ? () => setState(() => _minutes -= 5) : null,
            icon: const Icon(Icons.remove),
          ),
          SizedBox(
            width: 110,
            child: Text(formatMinutes(_minutes),
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineSmall),
          ),
          IconButton.outlined(
            onPressed: () => setState(() => _minutes += 5),
            icon: const Icon(Icons.add),
          ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final add in const [15, 30, 60])
            ActionChip(label: Text('+$add'), onPressed: () => setState(() => _minutes += add)),
        ]),
        const SizedBox(height: 8),
        Text(
          diff > 0
              ? '${formatMinutes(diff)} longer than expected — later tasks will be rescheduled'
              : diff < 0
                  ? '${formatMinutes(-diff)} faster than expected'
                  : 'Right on estimate',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, _minutes), child: const Text('Mark done')),
      ],
    );
  }
}

/// The widget that started a flow (e.g. a task row) may disappear part-way,
/// for example when the task is marked done and leaves the list. Flows run on
/// the Navigator's context instead, which lives as long as the app.
BuildContext _stable(BuildContext context) => Navigator.of(context).context;